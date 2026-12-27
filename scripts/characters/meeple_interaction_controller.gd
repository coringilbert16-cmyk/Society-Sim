extends Node

const STRENGTH_SCALE_TO_PROTOTYPE_FORCE := 25.0

var meeple: Node3D
var vision: Node3D
var world: Node3D
var character_state: CharacterState
var character_profile: CharacterProfile
var interaction_clock := 0.0
var attempted_interactions: Dictionary = {}
var last_processed_vision_scan: int = -1


func setup(meeple_node: Node3D, vision_node: Node3D, world_node: Node3D,
		profile: CharacterProfile, state: CharacterState) -> void:
	meeple = meeple_node
	vision = vision_node
	world = world_node
	character_profile = profile
	character_state = state


func update(delta: float) -> void:
	interaction_clock = maxf(0.0, interaction_clock - delta)
	_record_visible_discoveries()


## Converts the 0–100 Strength rating to the prototype's existing force units.
func _get_physical_strength() -> float:
	return float(character_profile.get_strength()) / STRENGTH_SCALE_TO_PROTOTYPE_FORCE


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
	if meeple.global_position.distance_to(target.meeple.global_position) > 2.2:
		wander_target = target.meeple.global_position
		meeple.set("wander_clock", 3.0)
		var observation: Dictionary = target.get_meta("observation_data", {})
		meeple.call("_record_activity", "Investigating " + str(observation.get("visible_form", "an unfamiliar object")))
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
			meeple.call("play_action_animation", "gather")
			meeple.call("_record_activity", "Gathered %d %s" % [gathered, material_id.replace("_", " ")])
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
			meeple.call("play_action_animation", "eat")
			var ate: bool = registry.attempt_eat(character_profile, character_state, object)
			meeple.call("_record_activity", "Ate " + object_name if ate else "Tried eating " + object_name)
		else:
			meeple.call("play_action_animation", "break")
			var broke: bool = registry.attempt_break(character_profile, object, _get_physical_strength())
			meeple.call("_record_activity", "Broke " + object_name if broke else "Tried breaking " + object_name)
		return true
	return false


## Converts the 0–100 Strength rating to the prototype's existing force units.

func _find_experiment_target(visible_objects: Array[Node3D]) -> Node3D:
	var nearest: Node3D
	var nearest_distance := INF
	var fruit_candidate: Node3D
	var fruit_distance := INF
	for object in visible_objects:
		if not is_instance_valid(object) or object == meeple:
			continue
		if str(object.get_meta("object_type_id", "")) == "meeple":
			continue
		var instance_id := str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		var eating_key := instance_id + ":eating"
		var breaking_key := instance_id + ":breaking:" + str(object.get_meta("break_stage", "intact"))
		if attempted_interactions.has(eating_key) and attempted_interactions.has(breaking_key):
			continue
		var distance := meeple.global_position.distance_to(object.meeple.global_position)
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
