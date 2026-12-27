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
	world.set("environment_data_cache", load("res://scripts/world_environment_data_cache.gd").new())
	world.call("_configure_environment_lifecycle")
	world.call("_setup_crafting")

	var builder: CharacterProfile = ProfileScript.new()
	builder.character_id = "end_to_end_builder"
	builder.inventory = {"sticks": 5, "plant_fiber": 3, "stone": 2}
	builder.innate_traits = {"curiosity": 90, "creativity": 80, "learning": 75, "risk_tolerance": 60}
	world.call("initialize_meeple_crafting_knowledge", builder)
	var observer: CharacterProfile = ProfileScript.new()
	observer.character_id = "end_to_end_observer"
	world.call("initialize_meeple_crafting_knowledge", observer)

	_check(builder.known_recipes.has("primitive_campfire"), "world gives the builder innate primitive fire knowledge", failures)
	_check(observer.known_recipes.has("primitive_campfire"), "world gives every other Meeple the same innate recipe independently", failures)
	var interest: Dictionary = world.call("get_crafting_experimentation_interest", builder, {"goal_relevance": 80, "resource_surplus": 80})
	_check(bool(interest.get("should_experiment", false)), "world exposes trait- and circumstance-informed experimentation interest", failures)

	var placement := {"position": Vector3(1.0, 0.0, 1.0)}
	var started: Dictionary = world.call("request_crafting_job", builder, "primitive_campfire", {"placement": placement})
	_check(bool(started.get("success", false)), "Meeple can request the data-defined primitive campfire craft", failures)
	var job: CraftingJob = started.get("job") as CraftingJob
	_check(job != null and job.state == "in_progress", "requested craft enters the job lifecycle", failures)
	var manager: RefCounted = world.get("crafting_job_manager")
	_check(manager.call("get_reserved_materials", builder) == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "job reserves the exact reference recipe ingredients", failures)

	var advances: Array[Dictionary] = manager.call("advance_all", 15.0)
	_check(advances.size() == 1 and bool(advances[0].get("completed", false)), "world-owned job manager advances and completes the craft", failures)
	_check(job.state == "completed", "completed craft reaches its terminal state", failures)
	_check(builder.inventory.is_empty(), "completion consumes five sticks, three plant fibers, and two stones", failures)
	_check(job.output_result.get("destination", "") == "world_object", "completed recipe dispatches to the world-object output handler", failures)
	var object_id := str(job.output_result.get("world_object_id", ""))
	_check(not object_id.is_empty() and state_store.get("persistent_world_objects").has(object_id), "completed campfire is registered in world-state persistence", failures)
	var output_node := world.get_node_or_null(NodePath(object_id)) as Node3D
	_check(output_node != null and str(output_node.get_meta("crafting_output_id", "")) == "campfire", "world contains the created campfire object projection", failures)
	_check(output_node != null and output_node.get_meta("crafting_output_configuration", {}).get("initial_state", "") == "ignited", "campfire output retains its initial ignited state", failures)

	var snapshot: Dictionary = world.call("get_crafting_persistence_snapshot")
	_check(snapshot.get("jobs", []).size() == 1, "completed crafting job is available to the save snapshot interface", failures)
	_check(world.call("get_crafting_job", job.job_id).state == "completed", "world can retrieve the completed crafting job by ID", failures)

	if failures.is_empty():
		print("CRAFTING END-TO-END TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting end-to-end test(s) failed." % failures.size())


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
