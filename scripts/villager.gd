extends Node3D

const VisionScript = preload("res://scripts/characters/vision.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const MeepleArticulationScript = preload("res://scripts/characters/meeple_articulation.gd")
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
var meeple_visual: Node3D
var meeple_articulation: Node
var hop_count := 0
var action_animation_token := 0
var action_animation_active := false
const HOP_STRIDE_DISTANCE := 0.55
const HOP_FLIGHT_FRACTION := 0.77
var hop_duration := 0.30
var landing_pause := 0.09
var hop_height := 0.12
var hop_timer := 0.0
var hop_start := Vector3.ZERO
var hop_end := Vector3.ZERO
var is_landing := true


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
	_configure_hop_timing()
	# Start each individual at a different point in its movement cycle.
	hop_timer = randf_range(0.0, hop_duration + landing_pause)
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

	_update_hopping_movement(delta)

	_record_visible_discoveries()


## Keep the complete hop cycle's average travel speed equal to the individual's
## natural speed. A consistent stride means faster Meeples cycle through hops faster.
func _configure_hop_timing() -> void:
	if walk_speed <= 0.0:
		hop_duration = 0.30
		landing_pause = 0.09
		return
	var cycle_duration := HOP_STRIDE_DISTANCE / walk_speed
	hop_duration = cycle_duration * HOP_FLIGHT_FRACTION
	landing_pause = cycle_duration * (1.0 - HOP_FLIGHT_FRACTION)


func _update_hopping_movement(delta: float) -> void:
	if walk_speed <= 0.0:
		if meeple_visual != null:
			meeple_visual.position.y = 0.0
		return
	_update_facing(delta)
	if is_landing:
		hop_timer -= delta
		if hop_timer <= 0.0:
			_start_hop()
		return

	hop_timer += delta
	var progress := clampf(hop_timer / hop_duration, 0.0, 1.0)
	position.x = lerpf(hop_start.x, hop_end.x, progress)
	position.z = lerpf(hop_start.z, hop_end.z, progress)
	position.y = world.get_terrain_height(position.x, position.z)
	if meeple_visual != null:
		meeple_visual.position.y = sin(progress * PI) * hop_height

	if progress >= 1.0:
		position.x = hop_end.x
		position.z = hop_end.z
		position.y = world.get_terrain_height(position.x, position.z)
		if meeple_visual != null:
			meeple_visual.position.y = 0.0
		is_landing = true
		hop_timer = landing_pause


## Turning rate is a functional movement effect: hop direction follows current facing,
## so Agility changes how quickly a Meeple can redirect toward a new target.
func _update_facing(delta: float) -> void:
	if character_profile == null or delta <= 0.0:
		return
	var target_direction := Vector3(wander_target.x - position.x, 0.0, wander_target.z - position.z)
	if target_direction.length() <= 0.1:
		return
	var target_yaw := atan2(-target_direction.x, -target_direction.z)
	var turn_rate := deg_to_rad(character_profile.get_turn_rate_degrees_per_second())
	rotation.y = rotate_toward(rotation.y, target_yaw, turn_rate * delta)


func _start_hop() -> void:
	var direction := Vector3(wander_target.x - position.x, 0.0, wander_target.z - position.z)
	if direction.length() <= 0.1:
		hop_timer = landing_pause
		return
	direction = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)).normalized()
	hop_start = position
	var remaining_distance := Vector2(wander_target.x - position.x, wander_target.z - position.z).length()
	var hop_distance := minf(walk_speed * (hop_duration + landing_pause), remaining_distance)
	hop_end = position + direction * hop_distance
	hop_end.y = world.get_terrain_height(hop_end.x, hop_end.z)
	hop_timer = 0.0
	is_landing = false
	hop_count += 1
	if meeple_articulation != null and not action_animation_active:
		var swing := 20.0 if hop_count % 2 == 0 else -20.0
		meeple_articulation.call("shoulder_forward", 0, swing, 0.12)
		meeple_articulation.call("shoulder_forward", 1, -swing, 0.12)


func play_action_animation(action: String) -> void:
	if meeple_articulation == null or not is_instance_valid(meeple_articulation):
		return
	action_animation_token += 1
	var token := action_animation_token
	action_animation_active = true
	match action:
		"move":
			meeple_articulation.call("shoulder_forward", 0, 20.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, -20.0, 0.16)
		"change_direction":
			meeple_articulation.call("shoulder_forward", 0, -10.0, 0.12)
			meeple_articulation.call("shoulder_forward", 1, 10.0, 0.12)
		"navigate_terrain":
			meeple_articulation.call("bend_waist_forward", 15.0, 0.18)
			meeple_articulation.call("shoulder_outward", 0, 12.0, 0.18)
			meeple_articulation.call("shoulder_outward", 1, 12.0, 0.18)
		"jump":
			meeple_articulation.call("bend_waist_forward", 10.0, 0.12)
			meeple_articulation.call("shoulder_outward", 0, 35.0, 0.12)
			meeple_articulation.call("shoulder_outward", 1, 35.0, 0.12)
		"climb":
			meeple_articulation.call("bend_waist_forward", 20.0, 0.18)
			meeple_articulation.call("shoulder_forward", 0, 55.0, 0.18)
			meeple_articulation.call("shoulder_forward", 1, 25.0, 0.18)
		"pick_up":
			meeple_articulation.call("bend_waist_forward", 60.0, 0.2)
			meeple_articulation.call("shoulder_forward", 0, 45.0, 0.2)
			meeple_articulation.call("shoulder_forward", 1, 45.0, 0.2)
		"carry":
			meeple_articulation.call("bend_waist_forward", 5.0, 0.18)
			meeple_articulation.call("shoulder_forward", 0, 30.0, 0.18)
			meeple_articulation.call("shoulder_forward", 1, 30.0, 0.18)
			meeple_articulation.call("shoulder_outward", 0, 8.0, 0.18)
			meeple_articulation.call("shoulder_outward", 1, 8.0, 0.18)
		"put_down":
			meeple_articulation.call("bend_waist_forward", 60.0, 0.2)
			meeple_articulation.call("shoulder_forward", 0, 35.0, 0.2)
			meeple_articulation.call("shoulder_forward", 1, 35.0, 0.2)
		"push":
			meeple_articulation.call("bend_waist_forward", 20.0, 0.16)
			meeple_articulation.call("shoulder_forward", 0, 70.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 70.0, 0.16)
		"pull":
			meeple_articulation.call("bend_waist_backward", 8.0, 0.16)
			meeple_articulation.call("shoulder_backward", 0, 50.0, 0.16)
			meeple_articulation.call("shoulder_backward", 1, 50.0, 0.16)
		"break":
			meeple_articulation.call("bend_waist_forward", 10.0, 0.12)
			meeple_articulation.call("shoulder_outward", 1, 25.0, 0.12)
			meeple_articulation.call("shoulder_forward", 1, 65.0, 0.12)
		"gather":
			meeple_articulation.call("bend_waist_forward", 25.0, 0.18)
			meeple_articulation.call("shoulder_forward", 0, 40.0, 0.18)
			meeple_articulation.call("shoulder_forward", 1, 30.0, 0.18)
		"harvest":
			meeple_articulation.call("bend_waist_forward", 20.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 55.0, 0.16)
		"eat", "drink":
			meeple_articulation.call("bend_waist_forward", 5.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 35.0, 0.16)
			meeple_articulation.call("shoulder_outward", 1, 8.0, 0.16)
		"rest":
			meeple_articulation.call("return_to_neutral", 0.2)
		"withstand_stress", "withstand_physical_stress":
			meeple_articulation.call("bend_waist_forward", 8.0, 0.16)
			meeple_articulation.call("shoulder_outward", 0, 30.0, 0.16)
			meeple_articulation.call("shoulder_outward", 1, 30.0, 0.16)
		"strike":
			meeple_articulation.call("bend_waist_forward", 8.0, 0.1)
			meeple_articulation.call("shoulder_forward", 1, 80.0, 0.1)
		"block":
			meeple_articulation.call("shoulder_forward", 0, 25.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 25.0, 0.16)
			meeple_articulation.call("shoulder_outward", 0, 45.0, 0.16)
			meeple_articulation.call("shoulder_outward", 1, 45.0, 0.16)
		"struggle":
			meeple_articulation.call("shoulder_forward", 0, 45.0, 0.12)
			meeple_articulation.call("shoulder_backward", 1, 35.0, 0.12)
			meeple_articulation.call("shoulder_outward", 0, 15.0, 0.12)
			meeple_articulation.call("shoulder_outward", 1, 15.0, 0.12)
		_:
			action_animation_active = false
			return
	await get_tree().create_timer(0.38).timeout
	if token != action_animation_token or not is_instance_valid(meeple_articulation):
		return
	meeple_articulation.call("return_to_neutral", 0.2)
	await get_tree().create_timer(0.2).timeout
	if token == action_animation_token:
		action_animation_active = false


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
			var pickup_batch := 1
			var gathered: int = registry.attempt_pickup(character_profile, object, pickup_batch)
			if gathered > 0:
				_apply_physical_exertion(0.15 * float(gathered))
				play_action_animation("gather")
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
			play_action_animation("eat")
			var ate: bool = registry.attempt_eat(character_profile, character_state, object)
			_record_activity("Ate " + object_name if ate else "Tried eating " + object_name)
		else:
			play_action_animation("break")
			_apply_physical_exertion(1.0)
			var broke: bool = registry.attempt_break(character_profile, object, _get_physical_strength())
			_record_activity("Broke " + object_name if broke else "Tried breaking " + object_name)
		return true
	return false


## Physical actions add fatigue according to the Meeple's innate Endurance.
func _apply_physical_exertion(base_fatigue: float) -> void:
	if character_state == null or character_profile == null:
		return
	character_state.apply_exertion(base_fatigue, character_profile.get_endurance())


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
		position.x + randf_range(-12.0, 12.0),
		0.0,
		position.z + randf_range(-10.0, 10.0)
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
	var meeple_scene := load(MEEPLE_SCENE_PATH) as PackedScene
	if meeple_scene == null:
		push_error("Could not load meeple model at %s. Confirm the GLB is committed at this path." % MEEPLE_SCENE_PATH)
		return

	var visual := meeple_scene.instantiate() as Node3D
	if visual == null:
		push_error("The imported meeple GLB root is not a Node3D.")
		return

	visual.name = "MeepleVisual"
	visual.scale = Vector3.ONE * 0.7
	visual.position = Vector3.ZERO
	meeple_visual = visual
	add_child(visual)
	meeple_articulation = MeepleArticulationScript.new()
	meeple_articulation.name = "MeepleArticulation"
	visual.add_child(meeple_articulation)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
