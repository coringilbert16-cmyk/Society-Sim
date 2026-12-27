extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const ControllerScript = preload("res://scripts/characters/meeple_interaction_controller.gd")


class FakeRegistry:
	extends Node

	var observations := 0
	var eating_attempts := 0
	var breaking_attempts := 0
	var pickup_attempts := 0

	func observe_object(_profile: CharacterProfile, _object: Node3D) -> void:
		observations += 1

	func attempt_eat(_profile: CharacterProfile, _state: CharacterState, _object: Node3D) -> bool:
		eating_attempts += 1
		return false

	func attempt_break(_profile: CharacterProfile, _object: Node3D, _strength: float) -> bool:
		breaking_attempts += 1
		return false

	func attempt_pickup(_profile: CharacterProfile, _object: Node3D, _maximum_items: int) -> int:
		pickup_attempts += 1
		return 0


class FakeWorld:
	extends Node3D

	var world_knowledge: Node


class FakeVision:
	extends Node3D

	var scan_count := 1
	var visible_objects: Array[Node3D] = []

	func get_scan_count() -> int:
		return scan_count

	func get_visible_objects() -> Array[Node3D]:
		return visible_objects.duplicate()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var world := FakeWorld.new()
	root.add_child(world)
	var registry := FakeRegistry.new()
	world.world_knowledge = registry
	world.add_child(registry)

	var vision := FakeVision.new()
	root.add_child(vision)
	for object_type in ["stick", "rock", "berry_bush"]:
		var object := Node3D.new()
		object.set_meta("object_type_id", object_type)
		object.set_meta("observation_data", {"visible_form": object_type})
		vision.visible_objects.append(object)

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "eligibility_test"
	var controller: Node = ControllerScript.new()
	root.add_child(controller)
	controller.call("setup", null, vision, world, profile, CharacterState.new())

	controller.call("update", 0.1)
	controller.call("update", 0.1)
	_check(registry.observations == 3, "each visible object is observed once per vision scan", failures)
	_check(registry.eating_attempts == 0, "unfamiliar objects are never automatically tested for eating", failures)
	_check(registry.breaking_attempts == 0, "unfamiliar objects are never automatically tested for breaking", failures)
	_check(registry.pickup_attempts == 0, "object observation does not trigger unrelated pickup attempts", failures)

	vision.scan_count += 1
	controller.call("update", 0.1)
	_check(registry.observations == 6, "a new scan records newly visible observations", failures)
	_check(registry.eating_attempts == 0 and registry.breaking_attempts == 0 and registry.pickup_attempts == 0, "repeated scans do not reintroduce purposeless physical experiments", failures)

	if failures.is_empty():
		print("AUTONOMOUS_INTERACTION_ELIGIBILITY_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
