extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const StateScript = preload("res://scripts/characters/character_state.gd")
const DecisionControllerScript = preload("res://scripts/characters/meeple_decision_controller.gd")


class FakeKnowledge:
	extends Node

	var eat_attempts := 0

	func attempt_eat(_profile: CharacterProfile, state: CharacterState, object: Node3D) -> bool:
		eat_attempts += 1
		var effect: Dictionary = object.get_meta("consumption_effect", {})
		state.hunger = maxf(0.0, state.hunger - float(effect.get("nutrition", 0.0)))
		object.queue_free()
		return true


class FakeInterestController:
	extends RefCounted

	var discovered_cell_count := 0

	func get_discovered_cell_count() -> int:
		return discovered_cell_count

	func get_meeple_discovered_cell_count(_meeple_id: String) -> int:
		return discovered_cell_count


class FakeWorld:
	extends Node3D

	var interest_controller: RefCounted
	var world_knowledge: Node
	var shelter_protection_factor := 0.0

	func get_terrain_height(_x: float, _z: float) -> float:
		return 5.0

	func get_shelter_protection_factor(_position: Vector3) -> float:
		return shelter_protection_factor


class FakeVision:
	extends Node3D

	var visible_objects: Array[Node3D] = []
	var vision_range := 18.0

	func get_effective_vision_range() -> float:
		return vision_range

	func get_visible_objects() -> Array[Node3D]:
		return visible_objects.duplicate()


class FakeMeeple:
	extends Node3D

	var active_crafting_job_id := ""
	var is_pursuing_need := false
	var is_pursuing_objective := false
	var wander_target := Vector3.ZERO
	var wander_clock := 0.0
	var movement_enabled := true
	var activities: Array[String] = []
	var sleeping := false

	func set_movement_enabled(enabled: bool) -> void:
		movement_enabled = enabled

	func stop_moving() -> void:
		movement_enabled = false

	func resume_moving() -> void:
		movement_enabled = true

	func start_sleeping() -> void:
		sleeping = true
		movement_enabled = false

	func play_action_animation(_action: String) -> void:
		pass

	func _record_activity(activity: String) -> void:
		activities.append(activity)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var world := FakeWorld.new()
	root.add_child(world)
	var knowledge := FakeKnowledge.new()
	world.world_knowledge = knowledge
	world.add_child(knowledge)
	var vision := FakeVision.new()
	root.add_child(vision)
	var meeple := FakeMeeple.new()
	root.add_child(meeple)
	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "decision_test"
	var state: CharacterState = StateScript.new()
	state.hunger = 50.0
	var berry := Node3D.new()
	berry.set_meta("object_type_id", "berry")
	berry.set_meta("discovery_instance_id", "berry_cluster_1")
	berry.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	berry.position = Vector3(4.0, 0.0, 0.0)
	root.add_child(berry)
	vision.visible_objects.append(berry)
	profile.knowledge["berry"] = {"observed_instances": ["berry_cluster_1"]}
	var controller: Node = DecisionControllerScript.new()
	root.add_child(controller)
	controller.call("setup", meeple, world, vision, profile, state)
	_check(float(controller.get("decision_interval_seconds")) >= 1.5 and float(controller.get("decision_interval_seconds")) <= 2.5, "decision checks use a slower per-Meeple cadence", failures)
	_check(float(controller.get("decision_clock")) >= 0.0 and float(controller.get("decision_clock")) <= float(controller.get("decision_interval_seconds")), "initial decision phase is staggered", failures)
	var other_profile: CharacterProfile = ProfileScript.new()
	other_profile.character_id = "decision_test_other"
	var other_state: CharacterState = StateScript.new()
	var other_meeple := FakeMeeple.new()
	root.add_child(other_meeple)
	var other_controller: Node = DecisionControllerScript.new()
	root.add_child(other_controller)
	other_controller.call("setup", other_meeple, world, vision, other_profile, other_state)
	_check(not is_equal_approx(float(controller.get("decision_interval_seconds")), float(other_controller.get("decision_interval_seconds"))), "different Meeples receive different decision cadences", failures)
	_check(not is_equal_approx(float(controller.get("decision_clock")), float(other_controller.get("decision_clock"))), "different Meeples receive different initial decision phases", failures)
	# Force the first evaluation here so the functional objective tests remain deterministic.
	controller.set("decision_clock", 0.0)

	var candidates: Array[Dictionary] = controller.call("generate_candidates")
	_check(candidates.size() == 1 and candidates[0].get("kind", "") == "eat", "hunger generates a feasible food objective from a known edible source", failures)
	_check(is_equal_approx(float(candidates[0].get("score", 0.0)), 42.5), "need severity uses the approved nonlinear priority curve", failures)
	controller.call("update", 0.1)
	_check(bool(meeple.is_pursuing_need) and meeple.movement_enabled, "selected food objective starts movement toward its target", failures)
	_check(meeple.wander_target.distance_to(berry.global_position) < 0.01, "food objective targets the actual edible object", failures)
	meeple.global_position = berry.global_position
	controller.call("update", 0.1)
	_check(knowledge.eat_attempts == 1, "food is consumed through the existing world interaction API", failures)
	_check(is_equal_approx(state.hunger, 35.0), "successful eating reduces hunger by the authored nutrition value", failures)
	_check(not bool(meeple.is_pursuing_need) and meeple.movement_enabled, "Meeple resumes ordinary movement after completing the food objective", failures)

	# Exploration must create a waypoint beyond current sight, lock that
	# waypoint against ambient wandering, and compare arrival on the ground plane.
	var exploration_goal := {"id": "exploration:personal", "progress": 0.0}
	var exploration_waypoint: Vector3 = controller.call("_get_exploration_waypoint", exploration_goal)
	var waypoint_distance := Vector2(exploration_waypoint.x - meeple.global_position.x, exploration_waypoint.z - meeple.global_position.z).length()
	_check(waypoint_distance > vision.vision_range, "exploration waypoint lies beyond current vision range", failures)
	_check(is_equal_approx(exploration_waypoint.y, 5.0), "exploration waypoint uses destination terrain height", failures)
	meeple.global_position = Vector3(exploration_waypoint.x, 0.0, exploration_waypoint.z)
	_check(bool(controller.call("_has_reached_exploration_waypoint", exploration_waypoint)), "exploration arrival uses horizontal distance rather than terrain elevation", failures)
	meeple.global_position = Vector3.ZERO
	controller.call("_begin_objective", {
		"id": "exploration_test",
		"objective": {"action": "pursue_exploration", "target_position": exploration_waypoint}
	})
	_check(bool(meeple.is_pursuing_objective), "active exploration locks its waypoint against ordinary wandering", failures)
	controller.call("_clear_objective")
	_check(not bool(meeple.is_pursuing_objective), "completed or cancelled exploration releases the waypoint lock", failures)

	var fake_interest := FakeInterestController.new()
	world.interest_controller = fake_interest
	profile.long_term_goals = [{
		"id": "exploration:personal:exploration",
		"category": "exploration",
		"status": "active",
		"progress": 0.0
	}]
	var exploration_candidate := {
		"id": "exploration_test",
		"objective": {
			"action": "pursue_exploration",
			"target_position": exploration_waypoint,
			"goal_id": "exploration:personal:exploration"
		}
	}
	controller.call("_begin_objective", exploration_candidate)
	meeple.global_position = Vector3(exploration_waypoint.x, 0.0, exploration_waypoint.z)
	controller.call("_update_active_objective")
	_check(not controller.get("active_objective").is_empty(), "reaching already-known land selects another exploration waypoint", failures)
	_check(is_equal_approx(float(profile.long_term_goals[0].get("progress", 0.0)), 0.0), "exploration does not progress without revealing new cells", failures)
	fake_interest.discovered_cell_count = 1
	var next_waypoint: Vector3 = controller.get("active_objective").get("target_position")
	meeple.global_position = Vector3(next_waypoint.x, 0.0, next_waypoint.z)
	controller.call("_update_active_objective")
	_check(is_equal_approx(float(profile.long_term_goals[0].get("progress", 0.0)), 25.0), "newly discovered land advances the exploration goal meter", failures)

	var second_berry := Node3D.new()
	second_berry.set_meta("object_type_id", "berry")
	second_berry.set_meta("discovery_instance_id", "berry_cluster_2")
	second_berry.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	second_berry.position = Vector3(3.0, 0.0, 0.0)
	root.add_child(second_berry)
	vision.visible_objects = [second_berry]
	profile.knowledge["berry"]["observed_instances"].append("berry_cluster_2")
	state.hunger = 50.0
	state.fatigue = 70.0
	var competing := controller.call("generate_candidates") as Array[Dictionary]
	var selected: Dictionary = controller.call("select_candidate", competing)
	_check(selected.get("kind", "") == "rest", "higher same-tier fatigue score outranks routine hunger", failures)
	state.hunger = 90.0
	var critical_competition := controller.call("generate_candidates") as Array[Dictionary]
	selected = controller.call("select_candidate", critical_competition)
	_check(selected.get("kind", "") == "eat" and int(selected.get("tier", 0)) == 2, "critical hunger outranks routine fatigue", failures)
	controller.call("_begin_objective", selected)
	second_berry.free()
	controller.call("update", 0.1)
	_check(not bool(controller.call("has_active_need_objective")) and meeple.movement_enabled, "freed food target safely cancels its objective and resumes movement", failures)


	# Recovery is owned by CharacterState.advance_fatigue, not duplicated by the decision loop.
	profile.inventory["sleeping_pad"] = 1
	state.fatigue = 20.0
	controller.set("resting", true)
	controller.call("_update_rest", 2.0)
	_check(is_equal_approx(state.fatigue, 20.0), "rest controller does not double-apply fatigue recovery", failures)
	_check(bool(controller.get("resting")), "rest continues until the central fatigue system reports recovery", failures)
	state.fatigue = 5.0
	controller.call("_update_rest", 2.0)
	_check(not bool(controller.get("resting")), "rest ends after fatigue falls below its finish threshold", failures)

	# Sleep-deprivation fatigue floor can prevent ordinary rest from reaching 10.
	state.fatigue = 54.0
	state.waking_hours_since_sleep = 16.0
	controller.set("resting", true)
	controller.call("_update_rest", 2.0)
	_check(not bool(controller.get("resting")), "rest escalates when the sleep deadline is reached", failures)
	_check(bool(meeple.sleeping), "Meeple starts sleeping instead of remaining stuck in the resting pose", failures)
	_check(str(controller.get("active_objective").get("action", "")) == "sleep", "sleep replaces the completed rest objective", failures)

	if failures.is_empty():
		print("MEEPLE_DECISION_CONTROLLER_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
