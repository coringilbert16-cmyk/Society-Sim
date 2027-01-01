extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const StateScript = preload("res://scripts/characters/character_state.gd")
const WorldInteractionsScript = preload("res://scripts/characters/world_interactions.gd")
const SocietyTrackerScript = preload("res://scripts/characters/society_tracker.gd")


class FakeWorld extends Node3D:
	var water_available := true
	var source_kind := "lake"
	var shoreline_position := Vector3.ZERO
	var usable_water_sources: Array[String] = []

	func sample_water_at_cell(_cell: Vector2i) -> Dictionary:
		return {"kind": source_kind} if water_available else {}

	func get_water_access_position(_cell: Vector2i, _origin: Vector3) -> Dictionary:
		return {"position": shoreline_position} if water_available else {}

	func get_usable_water_sources() -> Array[String]:
		return usable_water_sources.duplicate()


class FakeRegistry extends Node:
	var object_types: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var world := FakeWorld.new()
	root.add_child(world)
	var registry := FakeRegistry.new()
	world.add_child(registry)
	var interactions: Node = WorldInteractionsScript.new()
	root.add_child(interactions)
	interactions.set("knowledge_registry", registry)
	var profile: CharacterProfile = ProfileScript.new()
	var state: CharacterState = StateScript.new()
	state.thirst = 90.0

	var drank := bool(interactions.call(
		"attempt_drink_from_water", profile, state, Vector2i.ZERO, Vector3.ZERO
	))
	_check(drank, "a Meeple can drink while standing at a valid shoreline", failures)
	_check(is_equal_approx(state.thirst, 25.0), "drinking reduces thirst by the authored intake amount", failures)

	state.thirst = 90.0
	world.water_available = false
	drank = bool(interactions.call(
		"attempt_drink_from_water", profile, state, Vector2i.ZERO, Vector3.ZERO
	))
	_check(not drank, "a missing water source cannot be consumed", failures)
	_check(is_equal_approx(state.thirst, 90.0), "failed drinking does not reduce thirst", failures)

	world.water_available = true
	world.source_kind = "unsuitable"
	drank = bool(interactions.call(
		"attempt_drink_from_water", profile, state, Vector2i.ZERO, Vector3.ZERO
	))
	_check(not drank, "an unsupported water type cannot be consumed", failures)

	world.source_kind = "lake"
	world.shoreline_position = Vector3(5.0, 0.0, 0.0)
	drank = bool(interactions.call(
		"attempt_drink_from_water", profile, state, Vector2i.ZERO, Vector3.ZERO
	))
	_check(not drank, "a Meeple cannot drink from beyond shoreline interaction distance", failures)
	_check(is_equal_approx(state.thirst, 90.0), "rejected interactions leave thirst unchanged", failures)

	# The Society Tracker accepts stable IDs for procedural water bodies as
	# well as legacy scene-node water sources.
	world.usable_water_sources = ["water_body:0,0"]
	var tracker: RefCounted = SocietyTrackerScript.new()
	tracker.call("configure", world)
	var society_state: Dictionary = tracker.call("capture", [])
	_check(int(society_state.get("usable_water_source_count", 0)) == 1, "Society Tracker counts procedural water-body identifiers", failures)
	_check((society_state.get("water_source_ids", []) as Array).has("water_body:0,0"), "Society Tracker preserves the procedural water-body identifier", failures)

	if failures.is_empty():
		print("WORLD_WATER_INTERACTION_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
