extends Node3D

const VisionScript = preload("res://scripts/characters/vision.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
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
var villager_id := 0
var current_activity: String = ""


## Optional initial_traits lets callers assign distinct innate values to each individual.
func setup(world_node: Node3D, spawn: Vector3, id: int, initial_traits: Dictionary = {}) -> void:
	add_to_group("perceivable")
	add_to_group("meeple")
	world = world_node
	villager_id = id
	position = spawn
	character_state = CharacterState.new()
	character_profile = CharacterProfile.new()
	character_profile.character_id = "meeple_%02d" % (id + 1)
	character_profile.display_name = "Meeple %02d" % (id + 1)
	if not initial_traits.is_empty() and not character_profile.set_innate_traits(initial_traits):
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
	wander_clock -= delta
	interaction_clock = maxf(0.0, interaction_clock - delta)
	if wander_clock <= 0.0 or Vector2(position.x, position.z).distance_to(Vector2(wander_target.x, wander_target.z)) < 1.5:
		_choose_new_target()

	var direction := Vector3(wander_target.x - position.x, 0.0, wander_target.z - position.z)
	if direction.length() > 0.1:
		direction = direction.normalized()
		position.x += direction.x * walk_speed * delta
		position.z += direction.z * walk_speed * delta
		position.y = world.get_terrain_height(position.x, position.z)
		rotation.y = atan2(-direction.x, -direction.z)

	_record_visible_discoveries()


func _record_visible_discoveries() -> void:
	if vision == null or character_profile == null:
		return
	var registry := world.get("world_knowledge") as Node
	if registry == null:
		return

	var visible_objects: Array[Node3D] = vision.call("get_visible_objects")
	for object in visible_objects:
		if is_instance_valid(object):
			registry.observe_object(character_profile, object)

	# Collect loose materials only when close enough. Hungry meeple try eating
	# berries first; otherwise berries can also be gathered for later.
	for object in visible_objects:
		if not is_instance_valid(object) or not object.has_meta("resource_material_id"):
			continue
		var material_id := str(object.get_meta("resource_material_id"))
		if material_id == "berries" and character_state.hunger >= 10.0:
			continue
		if global_position.distance_to(object.global_position) <= 2.2:
			var pickup_batch := 1 + int(floor(maxf(0.0, _get_physical_strength() - 1.0)))
			var gathered: int = registry.attempt_pickup(character_profile, object, pickup_batch)
			if gathered > 0:
				_record_activity("Gathered %d %s" % [gathered, material_id.replace("_", " ")])
				interaction_clock = 0.8
				return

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
			var ate: bool = registry.attempt_eat(character_profile, character_state, object)
			_record_activity("Ate " + object_name if ate else "Tried eating " + object_name)
		else:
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
	var clothing_colors := [
		Color(0.48, 0.24, 0.17),
		Color(0.25, 0.34, 0.48),
		Color(0.55, 0.43, 0.22),
		Color(0.32, 0.42, 0.31),
		Color(0.48, 0.36, 0.43),
		Color(0.62, 0.49, 0.34)
	]
	var clothing := _material(clothing_colors[villager_id % clothing_colors.size()])
	var skin := _material(Color(0.72, 0.53, 0.39).lerp(Color(0.36, 0.23, 0.17), float(villager_id % 4) / 5.0))
	var hair := _material(Color(0.16, 0.12, 0.09))

	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.38
	body_mesh.height = 1.35
	body.mesh = body_mesh
	body.material_override = clothing
	body.position.y = 0.88
	add_child(body)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.29
	head_mesh.height = 0.58
	head.mesh = head_mesh
	head.material_override = skin
	head.position.y = 1.78
	add_child(head)

	var hair_cap := MeshInstance3D.new()
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.30
	hair_mesh.height = 0.30
	hair_cap.mesh = hair_mesh
	hair_cap.material_override = hair
	hair_cap.position = Vector3(0.0, 1.99, -0.025)
	add_child(hair_cap)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
