extends SceneTree

const TestWorldScript = preload("res://tests/basic_fire_test_world.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const StateScript = preload("res://scripts/characters/character_state.gd")
const MeepleScript = preload("res://scripts/meeple.gd")
const MovementControllerScript = preload("res://scripts/characters/meeple_movement_controller.gd")
const TraitGeneratorScript = preload("res://scripts/characters/trait_generator.gd")
const TraitCatalogScript = preload("res://scripts/characters/trait_catalog.gd")


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var failures: Array[String] = []
	var world: Node3D = TestWorldScript.new()
	root.add_child(world)
	world.call("configure")

	var first_profile: CharacterProfile = ProfileScript.new()
	first_profile.character_id = "fire_loop_first"
	first_profile.inventory = {"sticks": 5, "plant_fiber": 3, "stone": 2}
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
	_check(active_ids.size() == 1, "a Meeple starts a solo campfire job when its own materials are sufficient", failures)
	var job: CraftingJob = manager.call("get_job", str(active_ids[0])) as CraftingJob if not active_ids.is_empty() else null
	_check(job != null and job.state == "in_progress", "the autonomous campfire job enters progress", failures)
	_check(job != null and job.participant_ids.size() == 1 and job.participant_ids[0] == first_profile.character_id, "only the requesting Meeple participates in the solo campfire", failures)

	if job != null:
		var partial_results: Array[Dictionary] = manager.call("advance_all", 1.0)
		_check(not partial_results.is_empty() and not bool(partial_results[0].get("completed", true)), "campfire construction remains in progress after one second", failures)
		_check(job.state == "in_progress" and is_equal_approx(job.progress_seconds, 1.0), "solo construction progress accumulates at one work-second per elapsed second", failures)
		_check(world.get_tree().get_nodes_in_group("campfire").is_empty(), "no lit campfire appears before construction finishes", failures)
		var remaining_work := maxf(0.0, job.required_duration_seconds - job.progress_seconds)
		var results: Array[Dictionary] = manager.call("advance_all", remaining_work)
		_check(not results.is_empty() and bool(results[0].get("completed", false)), "the solo job completes only after its full required work duration", failures)
		_check(job.state == "completed", "campfire crafting reaches the completed state", failures)
		_check(first_profile.inventory.is_empty() and second_profile.inventory == {"sticks": 2, "plant_fiber": 2, "stone": 2}, "only the requesting Meeple’s recipe materials are consumed on completion", failures)
		var output_id := str(job.output_result.get("world_object_id", ""))
		var fire := world.get_node_or_null(NodePath(output_id)) as Node3D
		_check(fire != null and fire.is_in_group("campfire"), "completed output registers as a campfire in the world", failures)
		var visual := fire.find_child("CampfireVisual", true, false) if fire != null else null
		_check(visual != null, "the existing campfire GLB is instantiated for the crafted output", failures)
		_check(visual != null and bool(visual.get("lit")), "the crafted campfire starts ignited and animated", failures)
		var ember: Node3D = visual.find_child("Ember_01", true, false) as Node3D if visual != null else null
		_check(ember != null and not is_zero_approx(ember.scale.x) and not is_zero_approx(ember.scale.y) and not is_zero_approx(ember.scale.z), "campfire ember has a non-degenerate transform before animation playback", failures)

	var movement := MovementControllerScript.new()
	first.add_child(movement)
	first.set("movement_controller", movement)
	movement.call("setup", first, world, null, null, null, 1.4)
	first.call("stop_moving")
	_check(not bool(movement.get("movement_enabled")), "Meeple can explicitly stop moving", failures)
	first.call("resume_moving")
	_check(bool(movement.get("movement_enabled")), "Meeple can resume movement", failures)

	first.get("character_state").set("fatigue", 65.0)
	var rested: bool = first.call("_update_fire_rest", 10.0)
	_check(rested, "Meeple rests when close to a lit campfire", failures)
	var profile: CharacterProfile = first.get("character_profile")
	var recovery_multiplier := StateScript.get_fatigue_recovery_multiplier(
		profile.get_endurance(),
		profile.get_strength(),
		profile.get_constitution(),
		65.0
	)
	first.call("_update_fatigue", 10.0, false)
	var expected_fire_rest_fatigue := 65.0 - 0.15 * 1.5 * recovery_multiplier * 10.0
	_check(is_equal_approx(float(first.get("character_state").get("fatigue")), expected_fire_rest_fatigue), "campfire rest applies the fire multiplier on top of the Meeple's trait-based recovery rate", failures)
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
		quit(1)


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
