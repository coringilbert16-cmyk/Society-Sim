extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const WorldScript = preload("res://scripts/world.gd")
const StateStoreScript = preload("res://scripts/world_state_store.gd")
const FactoryScript = preload("res://scripts/world_environment_factory.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var world: Node3D = WorldScript.new()
	var state_store: Node = StateStoreScript.new()
	world.add_child(state_store)
	world.set("world_state_store", state_store)
	var factory: RefCounted = FactoryScript.new()
	factory.set("world_state_store", state_store)
	world.set("environment_factory", factory)
	world.call("_setup_crafting")

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "persistent_output_meeple"
	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stones": 2}
	world.call("initialize_meeple_crafting_knowledge", profile)
	var placement := {"position": Vector3(2.0, 0.0, 3.0)}
	print("OUTPUT PERSISTENCE TEST: start craft")
	var started: Dictionary = world.call("request_crafting_job", profile, "primitive_campfire", {"placement": placement})
	_check(bool(started.get("success", false)), "world accepts a data-defined world-object craft", failures)
	var job: CraftingJob = started.get("job") as CraftingJob
	var manager: RefCounted = world.get("crafting_job_manager")
	print("OUTPUT PERSISTENCE TEST: complete craft")
	var completed: Dictionary = manager.call("advance_job", job.job_id, 15.0)
	_check(bool(completed.get("success", false)) and bool(completed.get("completed", false)), "crafting completion dispatches its world-object output handler", failures)
	_check(profile.inventory.is_empty(), "world-object output consumes recipe ingredients exactly once", failures)
	_check(job.output_result.get("destination", "") == "world_object", "completed job records the output destination", failures)

	var object_id := str(job.output_result.get("world_object_id", ""))
	_check(not object_id.is_empty(), "world-object handler returns a stable persistent object ID", failures)
	var stored_objects: Dictionary = state_store.get("persistent_world_objects")
	_check(stored_objects.has(object_id), "world-state store owns the completed crafted object record", failures)
	var created_object := world.get_node_or_null(NodePath(object_id)) as Node3D
	_check(created_object != null, "world factory creates the persistent object projection", failures)
	if created_object != null:
		_check(str(created_object.get_meta("crafting_output_id", "")) == "campfire", "world object retains its output identity", failures)
		_check(created_object.get_meta("crafting_output_configuration", {}).get("initial_state", "") == "ignited", "world object retains its configured initial state", failures)
		created_object.free()

	print("OUTPUT PERSISTENCE TEST: restore streamed object")
	var restored_objects: Array[Node3D] = []
	var chunk_coordinates: Array[Vector2i] = [Vector2i.ZERO]
	var restored_count: int = world.call("_restore_dynamic_objects_for_cell", Vector2i.ZERO, chunk_coordinates, restored_objects)
	_check(restored_count == 1 and restored_objects.size() == 1, "crafted world object is recreated when its streamed hex is restored", failures)
	print("OUTPUT PERSISTENCE TEST: restored object count ", restored_count)
	if not restored_objects.is_empty():
		_check(str(restored_objects[0].get_meta("discovery_instance_id", "")) == object_id, "stream restoration preserves the same object identity", failures)
		world.call("remove_world_object", restored_objects[0])
	print("OUTPUT PERSISTENCE TEST: remove object")
	_check(not state_store.get("persistent_world_objects").has(object_id), "removing a crafted object deletes its persistent record", failures)
	_check(bool(state_store.call("is_object_removed", object_id)), "removed crafted object is marked so streaming cannot duplicate it", failures)

	var duplicated_profile: CharacterProfile = profile.duplicate(true) as CharacterProfile
	_check(duplicated_profile.known_recipes.has("primitive_campfire"), "individual recipe knowledge survives profile resource duplication", failures)

	if failures.is_empty():
		print("CRAFTING WORLD OUTPUT PERSISTENCE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting world output persistence test(s) failed." % failures.size())
		quit(1)


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
