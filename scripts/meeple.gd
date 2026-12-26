extends Node3D

const VisionScript = preload("res://scripts/characters/vision.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const MeepleArticulationScript = preload("res://scripts/characters/meeple_articulation.gd")
const MeepleActionAnimationScript = preload("res://scripts/characters/meeple_action_animation.gd")
const MeepleMovementControllerScript = preload("res://scripts/characters/meeple_movement_controller.gd")
const STRENGTH_SCALE_TO_PROTOTYPE_FORCE := 25.0

var vision: Node3D
var world: Node3D
var character_state: CharacterState
var character_profile: CharacterProfile
var wander_target := Vector3.ZERO
var wander_clock := 0.0
var interaction_clock := 0.0
var attempted_interactions: Dictionary = {}
var walk_speed := CharacterProfile.DEFAULT_SPEED_METRES_PER_SECOND
var meeple_id := 0
var current_activity: String = ""
var meeple_visual: Node3D
var meeple_model_source := "uninitialized"
var meeple_model_mesh_count := 0
var meeple_articulation: Node
var action_animation_controller: Node
var movement_controller: Node
var last_processed_vision_scan: int = -1
var active_crafting_job_id := ""
var crafting_decision_clock := 0.0
var resting_by_fire := false
var last_fire_crafting_failure := ""
const FIRE_FATIGUE_RECOVERY_PER_SECOND := 0.15
const FIRE_CRAFTING_PARTICIPATION_RADIUS_METRES := 30.0


## Optional initial_traits lets callers assign distinct innate values to each individual.
func setup(world_node: Node3D, spawn: Vector3, id: int, initial_traits: Dictionary = {}) -> void:
	add_to_group("perceivable")
	add_to_group("meeple")
	world = world_node
	meeple_id = id
	position = spawn
	character_state = CharacterState.new()
	character_profile = CharacterProfile.new()
	character_profile.character_id = "meeple_%02d" % (id + 1)
	character_profile.display_name = "Meeple %02d" % (id + 1)
	if world_node != null and world_node.has_method("initialize_meeple_crafting_knowledge"):
		world_node.call("initialize_meeple_crafting_knowledge", character_profile)
	var trait_rng := RandomNumberGenerator.new()
	trait_rng.randomize()
	var generated_traits: Dictionary = TraitGenerator.generate_trait_set(trait_rng)
	for trait_id in initial_traits:
		generated_traits[trait_id] = initial_traits[trait_id]
	if not character_profile.set_innate_traits(generated_traits):
		push_error("Invalid innate trait values supplied for %s" % character_profile.character_id)
	walk_speed = character_profile.get_speed()
	set_meta("object_type_id", "meeple")
	set_meta("discovery_instance_id", character_profile.character_id)
	set_meta("observation_data", {"visible_form": "A living individual"})
	_create_appearance()
	_create_click_target()
	vision = VisionScript.new() as Node3D
	vision.name = "Vision"
	add_child(vision)
	_choose_new_target()
	_record_activity("Entered the world")


func _process(delta: float) -> void:
	character_state.advance_time(delta)
	interaction_clock = maxf(0.0, interaction_clock - delta)
	var crafting_in_progress := _sync_active_crafting_job()
	if crafting_in_progress:
		set_movement_enabled(false)
	elif _update_fire_rest(delta):
		pass
	else:
		wander_clock -= delta
		if wander_clock <= 0.0 or Vector2(position.x, position.z).distance_to(Vector2(wander_target.x, wander_target.z)) < 1.5:
			_choose_new_target()
		if movement_controller != null:
			movement_controller.call("update_hopping_movement", delta, wander_target)
	_record_visible_discoveries()
	_consider_fire_crafting(delta)


func set_movement_enabled(enabled: bool) -> void:
	if movement_controller != null:
		movement_controller.call("set_movement_enabled", enabled)


func stop_moving() -> void:
	set_movement_enabled(false)
	wander_target = global_position


func resume_moving() -> void:
	set_movement_enabled(true)
	_choose_new_target()


func _sync_active_crafting_job() -> bool:
	if world == null or character_profile == null:
		return false
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	if manager == null:
		return false
	var profile_id := character_profile.character_id
	if not active_crafting_job_id.is_empty():
		var current_job: CraftingJob = manager.call("get_job", active_crafting_job_id) as CraftingJob
		if current_job != null and current_job.state in ["in_progress", "waiting_for_participants", "waiting_for_resources", "interrupted"]:
			return true
		active_crafting_job_id = ""
		set_movement_enabled(true)
	for job_id in manager.call("get_active_job_ids"):
		var job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if job == null or not job.participant_ids.has(profile_id):
			continue
		if job.state in ["in_progress", "waiting_for_participants", "waiting_for_resources", "interrupted"]:
			active_crafting_job_id = job.job_id
			_record_activity("Making a fire")
			return true
	return false


func _update_fire_rest(delta: float) -> bool:
	if character_state == null or movement_controller == null or get_tree() == null:
		return false
	var nearby_fire := false
	for fire in get_tree().get_nodes_in_group("campfire"):
		if not is_instance_valid(fire) or not fire is Node3D:
			continue
		if global_position.distance_to((fire as Node3D).global_position) > 4.5:
			continue
		var visual := fire.find_child("CampfireVisual", true, false)
		if visual == null or not bool(visual.get("lit")):
			continue
		nearby_fire = true
		break
	if nearby_fire and character_state.fatigue > 0.5:
		if not resting_by_fire:
			resting_by_fire = true
			stop_moving()
			_record_activity("Resting by the fire")
		character_state.fatigue = maxf(0.0, character_state.fatigue - FIRE_FATIGUE_RECOVERY_PER_SECOND * delta)
		if character_state.fatigue <= 0.5:
			resting_by_fire = false
			resume_moving()
			return false
		return true
	if resting_by_fire:
		resting_by_fire = false
		resume_moving()
	return false


func _consider_fire_crafting(delta: float) -> void:
	crafting_decision_clock -= delta
	if crafting_decision_clock > 0.0 or world == null or character_profile == null:
		return
	crafting_decision_clock = 2.0
	if not get_tree().get_nodes_in_group("campfire").is_empty():
		return
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if manager == null or registry == null:
		return
	for job_id in manager.call("get_active_job_ids"):
		var active_job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if active_job != null and active_job.recipe_id == "primitive_campfire":
			return
	var recipe: CraftingRecipe = registry.call("get_recipe", "primitive_campfire") as CraftingRecipe
	if recipe == null or not character_profile.known_recipes.has(recipe.required_knowledge_id):
		return
	var pooled_materials: Dictionary = {}
	for candidate in get_tree().get_nodes_in_group("meeple"):
		if not candidate is Node3D or not is_instance_valid(candidate):
			continue
		if global_position.distance_to((candidate as Node3D).global_position) > FIRE_CRAFTING_PARTICIPATION_RADIUS_METRES:
			continue
		var candidate_profile: CharacterProfile = candidate.get("character_profile") as CharacterProfile
		if candidate_profile == null or not candidate_profile.known_recipes.has(recipe.required_knowledge_id):
			continue
		for material_id in candidate_profile.inventory:
			pooled_materials[material_id] = int(pooled_materials.get(material_id, 0)) + int(candidate_profile.inventory[material_id])
	for ingredient in recipe.ingredients:
		if ingredient == null or int(pooled_materials.get(ingredient.material_id, 0)) < ingredient.quantity:
			return
	var result := request_crafting_job("primitive_campfire", {"auto_participate": true})
	if bool(result.get("success", false)):
		last_fire_crafting_failure = ""
		var job: CraftingJob = result.get("job") as CraftingJob
		if job != null:
			active_crafting_job_id = job.job_id
			stop_moving()
	else:
		var failure_reason := str(result.get("error", "Unknown crafting-start failure"))
		if failure_reason != last_fire_crafting_failure:
			last_fire_crafting_failure = failure_reason
			push_warning("%s could not start primitive campfire: %s" % [character_profile.character_id, failure_reason])


## Starts a deliberate crafting request through the world-owned crafting subsystem.
func request_crafting_job(recipe_id: String, context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("request_crafting_job"):
		return {"success": false, "error": "Crafting is unavailable in this world."}
	var result: Dictionary = world.call("request_crafting_job", character_profile, recipe_id, context)
	if bool(result.get("success", false)):
		_record_activity("Started crafting " + recipe_id.replace("_", " "))
	return result



func join_crafting_job(job_id: String, context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("join_crafting_job"):
		return {"success": false, "error": "Crafting participation is unavailable in this world."}
	var result: Dictionary = world.call("join_crafting_job", character_profile, job_id, context)
	if bool(result.get("success", false)):
		_record_activity("Joined crafting job")
	return result


func leave_crafting_job(job_id: String, reason: String = "Participant left") -> bool:
	if world == null or character_profile == null or not world.has_method("leave_crafting_job"):
		return false
	var left := bool(world.call("leave_crafting_job", character_profile, job_id, reason))
	if left:
		_record_activity("Left crafting job")
	return left


func interrupt_crafting_job(job_id: String, reason: String = "Participant interrupted") -> bool:
	if world == null or character_profile == null or not world.has_method("interrupt_crafting_job_participant"):
		return false
	var interrupted := bool(world.call("interrupt_crafting_job_participant", character_profile, job_id, reason))
	if interrupted:
		_record_activity("Interrupted crafting work")
	return interrupted


func resume_crafting_job_participation(job_id: String, context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("resume_crafting_job_participant"):
		return {"success": false, "error": "Crafting participation is unavailable in this world."}
	var result: Dictionary = world.call("resume_crafting_job_participant", character_profile, job_id, context)
	if bool(result.get("success", false)):
		_record_activity("Resumed crafting work")
	return result


func get_crafting_experimentation_interest(context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("get_crafting_experimentation_interest"):
		return {"score": 0.0, "should_experiment": false, "reason": "learning_service_unavailable"}
	return world.call("get_crafting_experimentation_interest", character_profile, context)


func record_crafting_experiment(ingredients: Dictionary, method_id: String, evidence: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("record_crafting_experiment"):
		return {"success": false, "error": "Crafting learning is unavailable in this world."}
	var result: Dictionary = world.call("record_crafting_experiment", character_profile, ingredients, method_id, evidence)
	if bool(result.get("success", false)):
		if bool(result.get("discovered", false)):
			_record_activity("Discovered " + str(result.get("recipe_id", "a crafting recipe")).replace("_", " "))
		else:
			_record_activity("Experimented with crafting materials")
	return result


func play_action_animation(action: String) -> void:
	if action_animation_controller != null:
		action_animation_controller.call("play", action)


func _record_visible_discoveries() -> void:
	if vision == null or character_profile == null:
		return
	var current_scan := int(vision.call("get_scan_count"))
	if current_scan == last_processed_vision_scan:
		return
	last_processed_vision_scan = current_scan
	var registry := world.get("world_knowledge") as Node
	if registry == null:
		return

	var visible_objects: Array[Node3D] = vision.call("get_visible_objects")
	for object in visible_objects:
		if is_instance_valid(object):
			registry.observe_object(character_profile, object)

	if interaction_clock > 0.0:
		return

	# Hungry meeple are drawn toward fruit-like visual cues; otherwise they
	# investigate the nearest unfamiliar object they have not experimented on.
	var target := _find_experiment_target(visible_objects)
	if target == null:
		return
	if global_position.distance_to(target.global_position) > 2.2:
		wander_target = target.global_position
		wander_clock = 3.0
		var observation: Dictionary = target.get_meta("observation_data", {})
		_record_activity("Investigating " + str(observation.get("visible_form", "an unfamiliar object")))
		return

	# Each individual tries each method at most once per object instance.
	if _attempt_experiment(target, registry):
		interaction_clock = 2.0


func _attempt_experiment(object: Node3D, registry: Node) -> bool:
	var instance_id := str(object.get_meta("discovery_instance_id", object.get_instance_id()))
	if object.has_meta("resource_material_id"):
		var gather_key := instance_id + ":gathering"
		if attempted_interactions.has(gather_key):
			return false
		attempted_interactions[gather_key] = true
		var material_id := str(object.get_meta("resource_material_id"))
		var pickup_batch := 1 + int(floor(maxf(0.0, _get_physical_strength() - 1.0)))
		var gathered: int = registry.attempt_pickup(character_profile, object, pickup_batch)
		if gathered > 0:
			play_action_animation("gather")
			_record_activity("Gathered %d %s" % [gathered, material_id.replace("_", " ")])
			return true
		return false
	var preferred_method := "eating" if character_state.hunger >= 10.0 else "breaking"
	var alternate_method := "breaking" if preferred_method == "eating" else "eating"
	var attempts := [preferred_method, alternate_method]

	for method in attempts:
		var attempt_key: String = instance_id + ":" + method
		if method == "breaking":
			attempt_key += ":" + str(object.get_meta("break_stage", "intact"))
		if attempted_interactions.has(attempt_key):
			continue
		attempted_interactions[attempt_key] = true
		var observation: Dictionary = object.get_meta("observation_data", {})
		var object_name := str(observation.get("visible_form", "an unfamiliar object"))
		if method == "eating":
			play_action_animation("eat")
			var ate: bool = registry.attempt_eat(character_profile, character_state, object)
			_record_activity("Ate " + object_name if ate else "Tried eating " + object_name)
		else:
			play_action_animation("break")
			var broke: bool = registry.attempt_break(character_profile, object, _get_physical_strength())
			_record_activity("Broke " + object_name if broke else "Tried breaking " + object_name)
		return true
	return false


## Converts the 0–100 Strength rating to the prototype's existing force units.
func _get_physical_strength() -> float:
	return float(character_profile.get_strength()) / STRENGTH_SCALE_TO_PROTOTYPE_FORCE


func _find_experiment_target(visible_objects: Array[Node3D]) -> Node3D:
	var nearest: Node3D
	var nearest_distance := INF
	var fruit_candidate: Node3D
	var fruit_distance := INF
	for object in visible_objects:
		if not is_instance_valid(object) or object == self:
			continue
		if str(object.get_meta("object_type_id", "")) == "meeple":
			continue
		var instance_id := str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		var eating_key := instance_id + ":eating"
		var breaking_key := instance_id + ":breaking:" + str(object.get_meta("break_stage", "intact"))
		if attempted_interactions.has(eating_key) and attempted_interactions.has(breaking_key):
			continue
		var distance := global_position.distance_to(object.global_position)
		if distance < nearest_distance:
			nearest = object
			nearest_distance = distance
		var observation: Dictionary = object.get_meta("observation_data", {})
		var visual_hints: Array = observation.get("visual_hints", [])
		if character_state.hunger >= 10.0 and visual_hints.has("fruit_like") and not attempted_interactions.has(eating_key):
			if distance < fruit_distance:
				fruit_candidate = object
				fruit_distance = distance
	return fruit_candidate if fruit_candidate != null else nearest


func _record_activity(activity: String) -> void:
	if character_profile == null or activity == current_activity:
		return
	current_activity = activity
	character_profile.activity_history.append({
		"activity": activity,
		"recorded_at_unix": int(Time.get_unix_time_from_system())
	})
	while character_profile.activity_history.size() > 100:
		character_profile.activity_history.pop_front()


func _choose_new_target() -> void:
	wander_clock = randf_range(3.0, 8.0)
	wander_target = Vector3(
		clampf(position.x + randf_range(-12.0, 12.0), -55.0, 55.0),
		0.0,
		clampf(position.z + randf_range(-10.0, 10.0), -27.0, 27.0)
	)
	_record_activity("Wandering")


func _create_click_target() -> void:
	var click_area := Area3D.new()
	click_area.name = "MeepleClickTarget"
	click_area.collision_layer = 2
	click_area.collision_mask = 0
	click_area.monitoring = false
	click_area.monitorable = true
	add_child(click_area)

	var hit_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.62
	capsule.height = 2.35
	hit_shape.shape = capsule
	hit_shape.position.y = 1.15
	click_area.add_child(hit_shape)


func _create_appearance() -> void:
	const MEEPLE_SCENE_PATH := "res://blender/Meeple/Meeple Base.glb"
	var visual: Node3D = _load_meeple_glb_directly(MEEPLE_SCENE_PATH)
	if visual == null and ResourceLoader.exists(MEEPLE_SCENE_PATH):
		var meeple_scene := load(MEEPLE_SCENE_PATH) as PackedScene
		if meeple_scene != null:
			visual = meeple_scene.instantiate() as Node3D
	if visual != null:
		meeple_model_mesh_count = _count_renderable_meshes(visual)
		if meeple_model_mesh_count == 0:
			push_error("Meeple GLB loaded but contains no MeshInstance3D geometry: %s" % MEEPLE_SCENE_PATH)
			visual.free()
			visual = null
	if visual == null:
		meeple_model_source = "fallback"
		visual = _create_fallback_appearance()
		if visual == null:
			push_error("Meeple fallback appearance could not be created.")
			return
		meeple_model_mesh_count = _count_renderable_meshes(visual)
		push_warning("Meeple GLB was not instantiated; using fallback. path=%s exists=%s" % [
			MEEPLE_SCENE_PATH,
			str(ResourceLoader.exists(MEEPLE_SCENE_PATH))
		])
	else:
		meeple_model_source = "blender_glb"
		visual.name = "MeepleVisual"
		visual.scale = Vector3.ONE * 0.7
		visual.position = Vector3.ZERO

	# Imported scenes can contain hidden nodes inherited from the source file.
	# Explicitly enable the complete visual hierarchy before adding it to the world.
	_force_visual_hierarchy_visible(visual)
	meeple_model_mesh_count = _count_renderable_meshes(visual)
	meeple_visual = visual
	add_child(visual)

	# The imported model has named skeleton bones. The fallback is a static
	# primitive model and intentionally does not create a skeleton controller.
	var has_skeleton := _find_skeleton(visual) != null
	if has_skeleton:
		meeple_articulation = MeepleArticulationScript.new()
		meeple_articulation.name = "MeepleArticulation"
		visual.add_child(meeple_articulation)
	action_animation_controller = MeepleActionAnimationScript.new()
	action_animation_controller.name = "MeepleActionAnimation"
	add_child(action_animation_controller)
	action_animation_controller.call("setup", meeple_articulation)
	movement_controller = MeepleMovementControllerScript.new()
	movement_controller.name = "MeepleMovementController"
	add_child(movement_controller)
	movement_controller.call("setup", self, world, meeple_visual, meeple_articulation, action_animation_controller, walk_speed)


func _load_meeple_glb_directly(path: String) -> Node3D:
	# Load the committed GLB through Godot's runtime glTF parser. This avoids
	# depending on an editor-generated .godot/imported cache being present.
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var parse_error: Error = gltf_document.append_from_file(path, gltf_state)
	if parse_error != OK:
		push_warning("Direct Meeple GLB parsing failed: %s (error %d)" % [path, parse_error])
		return null
	var generated_scene := gltf_document.generate_scene(gltf_state)
	if generated_scene == null:
		push_warning("Direct Meeple GLB parsing produced no scene: %s" % path)
		return null
	return generated_scene as Node3D


func _count_renderable_meshes(root: Node) -> int:
	var count := 0
	for candidate in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			count += 1
	return count


func _force_visual_hierarchy_visible(root: Node) -> void:
	if root is VisualInstance3D:
		(root as VisualInstance3D).visible = true
	for child in root.get_children():
		_force_visual_hierarchy_visible(child)


func get_model_diagnostics() -> Dictionary:
	var mesh_bounds := AABB()
	var has_mesh_bounds := false
	var visible_mesh_count := 0
	if meeple_visual != null and is_instance_valid(meeple_visual):
		for candidate in meeple_visual.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := candidate as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			if mesh_instance.is_visible_in_tree():
				visible_mesh_count += 1
			var world_bounds := _get_mesh_world_bounds(mesh_instance)
			if not has_mesh_bounds:
				mesh_bounds = world_bounds
				has_mesh_bounds = true
			else:
				mesh_bounds = mesh_bounds.merge(world_bounds)
	return {
		"source": meeple_model_source,
		"mesh_count": meeple_model_mesh_count,
		"visible_mesh_count": visible_mesh_count,
		"visual_valid": meeple_visual != null and is_instance_valid(meeple_visual),
		"visual_visible_in_tree": meeple_visual != null and is_instance_valid(meeple_visual) and meeple_visual.is_visible_in_tree(),
		"has_world_bounds": has_mesh_bounds,
		"world_bounds_position": mesh_bounds.position if has_mesh_bounds else Vector3.ZERO,
		"world_bounds_size": mesh_bounds.size if has_mesh_bounds else Vector3.ZERO,
		"world_bounds_center": mesh_bounds.get_center() if has_mesh_bounds else Vector3.ZERO
	}


func _get_mesh_world_bounds(mesh_instance: MeshInstance3D) -> AABB:
	var local_bounds: AABB = mesh_instance.get_aabb()
	var world_transform: Transform3D = mesh_instance.global_transform
	var first_corner := world_transform * local_bounds.position
	var world_bounds := AABB(first_corner, Vector3.ZERO)
	for x in [0, 1]:
		for y in [0, 1]:
			for z in [0, 1]:
				var corner := local_bounds.position + Vector3(
					local_bounds.size.x * float(x),
					local_bounds.size.y * float(y),
					local_bounds.size.z * float(z)
				)
				world_bounds = world_bounds.expand(world_transform * corner)
	return world_bounds


func _create_fallback_appearance() -> Node3D:
	var visual := Node3D.new()
	visual.name = "MeepleVisual"

	var body := MeshInstance3D.new()
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.34
	body_mesh.bottom_radius = 0.22
	body_mesh.height = 1.25
	body_mesh.radial_segments = 8
	body.mesh = body_mesh
	body.position.y = 0.92
	body.material_override = _material(Color(0.22, 0.48, 0.72))
	visual.add_child(body)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.43
	head_mesh.height = 0.78
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	head.mesh = head_mesh
	head.position.y = 1.86
	head.material_override = _material(Color(0.86, 0.68, 0.49))
	visual.add_child(head)

	for side in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var arm_mesh := CylinderMesh.new()
		arm_mesh.top_radius = 0.11
		arm_mesh.bottom_radius = 0.13
		arm_mesh.height = 0.78
		arm_mesh.radial_segments = 6
		arm.mesh = arm_mesh
		arm.position = Vector3(side * 0.43, 1.12, 0.0)
		arm.rotation.z = side * deg_to_rad(-18.0)
		arm.material_override = _material(Color(0.86, 0.68, 0.49))
		visual.add_child(arm)

	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.045
		eye_mesh.height = 0.09
		eye_mesh.radial_segments = 6
		eye_mesh.rings = 3
		eye.mesh = eye_mesh
		eye.position = Vector3(side * 0.15, 1.94, -0.365)
		eye.material_override = _material(Color(0.08, 0.07, 0.06))
		visual.add_child(eye)

	return visual


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
