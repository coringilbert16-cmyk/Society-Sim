extends SceneTree

const WorldScript = preload("res://scripts/world.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const StateScript = preload("res://scripts/characters/character_state.gd")
const MeepleScript = preload("res://scripts/meeple.gd")
const MovementControllerScript = preload("res://scripts/characters/meeple_movement_controller.gd")
const TraitGeneratorScript = preload("res://scripts/characters/trait_generator.gd")
const TraitCatalogScript = preload("res://scripts/characters/trait_catalog.gd")
const StateStoreScript = preload("res://scripts/world_state_store.gd")
const FactoryScript = preload("res://scripts/world_environment_factory.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var world := Node3D.new()
	root.add_child(world)
	world.set_script(WorldScript)

	var state_store: Node = StateStoreScript.new()
	state_store.name = "WorldStateStore"
	world.add_child(state_store)
	world.set("world_state_store", state_store)
	var factory: RefCounted = FactoryScript.new()
	factory.set("world_state_store", state_store)
	world.set("environment_factory", factory)
	world.call("_setup_crafting")

	var first_profile: CharacterProfile = ProfileScript.new()
	first_profile.character_id = "fire_loop_first"
	first_profile.inventory = {"sticks": 3, "plant_fiber": 1}
	var second_profile: CharacterProfile = ProfileScript.new()
	second_profile.character_id = "fire_loop_second"
	second_profile.inventory = {"sticks": 2, "plant_fiber": 2, "stone": 2}
	world.call("initialize_meeple_crafting_knowledge", first_profile)
	world.call("initialize_meeple_crafting_knowledge", second_profile)

	var first := _create_test_meeple(world, first_profile, Vector3.ZERO)
	var second := _create_test_meeple(world, second_profile, Vector3(2.0, 0.0, 0.0))
	first.call("_consider_fire_crafting", 2.1)

	var manager: RefCounted = world.get("crafting_job_manager")
	var active_ids: PackedStringArray = manager.call("get_active_job_ids")
	_check(active_ids.size() == 1, "nearby Meeples autonomously start one campfire job when their pooled materials are sufficient", failures)
	var job: CraftingJob = manager.call("get_job", str(active_ids[0])) as CraftingJob if not active_ids.is_empty() else null
	_check(job != null and job.state == "in_progress", "the autonomous campfire job enters progress", failures)
	_check(job != null and job.participant_ids.size() == 2, "both nearby Meeples participate in the shared campfire", failures)

	if job != null:
		var results: Array[Dictionary] = manager.call("advance_all", 15.0)
		_check(not results.is_empty() and bool(results[0].get("completed", false)), "the shared job completes after its required work", failures)
		_check(job.state == "completed", "campfire crafting reaches the completed state", failures)
		_check(first_profile.inventory.is_empty() and second_profile.inventory.is_empty(), "the pooled recipe materials are consumed only on completion", failures)
		var output_id := str(job.output_result.get("world_object_id", ""))
		var fire := world.get_node_or_null(NodePath(output_id)) as Node3D
		_check(fire != null and fire.is_in_group("campfire"), "completed output registers as a campfire in the world", failures)
		var visual := fire.find_child("CampfireVisual", true, false) if fire != null else null
		_check(visual != null, "the existing campfire GLB is instantiated for the crafted output", failures)
		_check(visual != null and bool(visual.get("lit")), "the crafted campfire starts ignited and animated", failures)

	var movement := MovementControllerScript.new()
	first.add_child(movement)
	first.set("movement_controller", movement)
	movement.call("setup", first, world, null, null, null, 1.4)
	first.call("stop_moving")
	_check(not bool(movement.get("movement_enabled")), "Meeple can explicitly stop moving", failures)
	first.call("resume_moving")
	_check(bool(movement.get("movement_enabled")), "Meeple can resume movement", failures)

	first.get("character_state").set("fatigue", 10.0)
	var rested: bool = first.call("_update_fire_rest", 10.0)
	_check(rested, "Meeple rests when close to a lit campfire", failures)
	_check(is_equal_approx(float(first.get("character_state").get("fatigue")), 8.5), "campfire rest relieves fatigue slowly at 0.15 points per second", failures)
	_check(not bool(movement.get("movement_enabled")), "fire-side resting keeps the Meeple stationary", failures)

	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 101
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 202
	var traits_a: Dictionary = TraitGeneratorScript.generate_trait_set(rng_a)
	var traits_b: Dictionary = TraitGeneratorScript.generate_trait_set(rng_b)
	_check(traits_a.size() == TraitCatalogScript.get_trait_ids().size(), "trait generation assigns every defined trait", failures)
	_check(traits_a != traits_b, "different Meeples receive different randomized innate traits", failures)
	_check(float(traits_a.get("speed", -1.0)) >= 1.0 and float(traits_a.get("speed", 99.0)) <= 2.0, "randomized movement speed stays within the initial human walking range", failures)

	if failures.is_empty():
		print("BASIC FIRE CRAFTING LOOP TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d basic fire loop test(s) failed." % failures.size())


func _create_test_meeple(world: Node3D, profile: CharacterProfile, at: Vector3) -> Node3D:
	var meeple: Node3D = MeepleScript.new()
	meeple.set("world", world)
	meeple.set("character_profile", profile)
	meeple.set("character_state", StateScript.new())
	meeple.position = at
	meeple.add_to_group("meeple")
	world.add_child(meeple)
	return meeple


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
