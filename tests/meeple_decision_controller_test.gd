extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const StateScript = preload("res://scripts/characters/character_state.gd")
const DecisionControllerScript = preload("res://scripts/characters/meeple_decision_controller.gd")


class FakeKnowledge:
	extends Node

	var eat_attempts := 0
	var drink_attempts := 0

	func attempt_eat(_profile: CharacterProfile, state: CharacterState, object: Node3D) -> bool:
		eat_attempts += 1
		var effect: Dictionary = object.get_meta("consumption_effect", {})
		state.hunger = maxf(0.0, state.hunger - float(effect.get("nutrition", 0.0)))
		object.queue_free()
		return true

	func attempt_drink_from_water(_profile: CharacterProfile, state: CharacterState, _cell: Vector2i, _position: Vector3) -> bool:
		drink_attempts += 1
		state.thirst = maxf(0.0, state.thirst - 65.0)
		return true


class FakeInterestController:
	extends RefCounted

	var discovered_cell_count := 0
	var last_meeple_vision_footprints: Dictionary = {}
	var last_meeple_signatures: Dictionary = {}

	func get_discovered_cell_count() -> int:
		return discovered_cell_count

	func get_meeple_discovered_cell_count(_meeple_id: String) -> int:
		return discovered_cell_count



class FakeCommunityManager:
	extends Node

	var development_goals: Array[Dictionary] = []
	var society_state: Dictionary = {}

	func get_development_goals(_profile: CharacterProfile) -> Array[Dictionary]:
		return development_goals.duplicate(true)

	func get_society_state(_profile: CharacterProfile) -> Dictionary:
		return society_state.duplicate(true)


class FakeProjectCraftingController:
	extends Node

	var can_pursue := true
	var sleeping_pad_available := true
	var requested_recipe_id := ""
	var requested_quantity := 1

	func recipe_output_available(recipe_id: String) -> bool:
		return sleeping_pad_available if recipe_id == "sleeping_pad" else false

	func prepare_sleeping_pad_for_shelter() -> bool:
		return true

	func can_pursue_recipe_for_objective(_recipe_id: String, _requested_quantity: int = 1) -> bool:
		return can_pursue

	func pursue_recipe_for_objective(recipe_id: String, quantity: int = 1) -> bool:
		requested_recipe_id = recipe_id
		requested_quantity = quantity
		return false


class FakeShelter:
	extends Node3D

	var output_id := "lean_to"

class FakeWorld:
	extends Node3D

	var interest_controller: RefCounted
	var world_knowledge: Node
	var community_manager: Node
	var crafting_job_manager: RefCounted
	var shelter_protection_factor := 0.0
	var water_sources: Dictionary = {}

	func get_terrain_height(_x: float, _z: float) -> float:
		return 5.0

	func sample_water_at_cell(cell: Vector2i) -> Dictionary:
		return water_sources.get(cell, {})

	func get_water_access_position(cell: Vector2i, _origin: Vector3) -> Dictionary:
		if not water_sources.has(cell):
			return {}
		return {"position": Vector3.ZERO, "cell": Vector2i(1, 0)}

	func get_shelter_protection_factor(_position: Vector3) -> float:
		return shelter_protection_factor


class FakeCraftingManager:
	extends RefCounted

	var interrupt_calls := 0
	var last_job_id := ""
	var last_profile_id := ""
	var last_reason := ""

	func interrupt_participant(job_id: String, profile_id: String, reason: String) -> bool:
		interrupt_calls += 1
		last_job_id = job_id
		last_profile_id = profile_id
		last_reason = reason
		return true


class FakeFireVisual:
	extends Node

	var lit := true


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
	var crafting_behavior_controller: Node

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

	# Water becomes personal knowledge only when a wet cell enters this
	# Meeple's own visual-discovery footprint.
	fake_interest.last_meeple_vision_footprints = {
		"decision_test": {Vector2i.ZERO: Vector2i.ZERO}
	}
	fake_interest.last_meeple_signatures = {"decision_test": "water-test-vision"}
	world.water_sources[Vector2i.ZERO] = {"source_id": "lake:0,0", "kind": "lake"}
	controller.call("_refresh_known_water_sources")
	var water_knowledge: Dictionary = profile.knowledge.get("water_source", {})
	var observed_water_ids: Array = water_knowledge.get("observed_instances", [])
	_check(observed_water_ids.has("lake:0,0"), "Meeple recognizes water in its own visual discovery footprint", failures)
	state.thirst = 50.0
	var water_candidates: Array[Dictionary] = controller.call("generate_candidates")
	var drink_candidate: Dictionary = {}
	for candidate in water_candidates:
		if str(candidate.get("kind", "")) == "drink":
			drink_candidate = candidate
			break
	_check(not drink_candidate.is_empty() and str(drink_candidate.get("objective", {}).get("action", "")) == "drink", "thirst selects a known reachable water source", failures)
	controller.call("_begin_objective", drink_candidate)
	_check(bool(meeple.is_pursuing_need) and meeple.wander_target == Vector3.ZERO, "drinking objective approaches the shoreline access point", failures)
	meeple.global_position = Vector3.ZERO
	controller.call("_update_active_objective")
	_check(knowledge.drink_attempts == 1, "Meeple drinks through the world interaction API", failures)
	_check(is_equal_approx(state.thirst, 0.0), "successful drinking reduces thirst", failures)
	_check(not bool(controller.call("has_active_need_objective")), "drinking completes and releases the need objective", failures)


	# Coordinator projects now supply deliberate work to the same decision loop.
	# They outrank personal ambitions and routine needs, but not critical needs.
	profile.community_id = "community_decision_test"
	var community_manager := FakeCommunityManager.new()
	world.community_manager = community_manager
	world.add_child(community_manager)
	var project_crafting := FakeProjectCraftingController.new()
	meeple.crafting_behavior_controller = project_crafting
	community_manager.development_goals = [{
		"goal_key": "establish_fire",
		"title": "Establish a dependable communal fire",
		"status": "active"
	}]
	community_manager.society_state = {
		"facts": {"population": 2, "lit_fire_count": 0, "shelter_count": 0}
	}
	var fire_project: Dictionary = controller.call("_get_best_community_development_candidate")
	_check(str(fire_project.get("kind", "")) == "community_development_project", "active coordinator fire requirement creates a community work candidate", failures)
	_check(str(fire_project.get("objective", {}).get("recipe_id", "")) == "primitive_campfire", "fire requirement resolves to the existing campfire recipe", failures)
	var routine_need: Dictionary = controller.call("_need_candidate", "fatigue", 75.0, {"action": "rest"})
	var project_competition: Array[Dictionary] = [routine_need, fire_project]
	var project_selection: Dictionary = controller.call("select_candidate", project_competition)
	_check(str(project_selection.get("kind", "")) == "community_development_project", "settlement work outranks routine personal needs", failures)
	var critical_need: Dictionary = controller.call("_need_candidate", "eat", 85.0, {"action": "eat"})
	project_competition = [fire_project, critical_need]
	project_selection = controller.call("select_candidate", project_competition)
	_check(str(project_selection.get("kind", "")) == "eat", "critical personal needs interrupt community work", failures)
	controller.call("_begin_objective", fire_project)
	_check(bool(meeple.is_pursuing_objective), "selected community project locks the Meeple into its current task", failures)
	_check(project_crafting.requested_recipe_id == "primitive_campfire", "community project delegates execution to the existing crafting controller", failures)
	controller.call("_clear_objective")

	community_manager.development_goals = [{
		"goal_key": "provide_shelter_for_every_member",
		"title": "Provide shelter for every community member",
		"status": "active"
	}]
	project_crafting.sleeping_pad_available = false
	var shelter_project: Dictionary = controller.call("_get_best_community_development_candidate")
	_check(str(shelter_project.get("objective", {}).get("recipe_id", "")) == "sleeping_pad", "Coordinator assigns Sleeping Pad crafting before lean-to construction", failures)
	_check(int(shelter_project.get("objective", {}).get("requested_quantity", 0)) == 1, "Sleeping Pad prerequisite remains an individual one-item requirement", failures)
	controller.call("_begin_objective", shelter_project)
	_check(project_crafting.requested_recipe_id == "sleeping_pad", "community shelter assignment starts with the Sleeping Pad recipe", failures)
	project_crafting.sleeping_pad_available = true
	controller.call("_update_active_objective")
	_check(str(controller.get("active_objective").get("recipe_id", "")) == "lean_to" and project_crafting.requested_recipe_id == "lean_to", "active shelter assignment advances to lean-to once the Sleeping Pad is available", failures)
	_check(int(controller.get("active_objective").get("requested_quantity", 0)) == 2, "Sleeping Pad transition carries the full community shelter target forward", failures)
	controller.call("_clear_objective")
	shelter_project = controller.call("_get_best_community_development_candidate")
	_check(str(shelter_project.get("objective", {}).get("recipe_id", "")) == "lean_to", "Coordinator selects lean-to once a Sleeping Pad is available", failures)
	_check(int(shelter_project.get("objective", {}).get("requested_quantity", 0)) == 2, "Coordinator requests one Lean-to per community member", failures)
	var first_shelter := FakeShelter.new()
	first_shelter.add_to_group("crafting_world_object")
	root.add_child(first_shelter)
	var second_shelter := FakeShelter.new()
	second_shelter.add_to_group("crafting_world_object")
	root.add_child(second_shelter)
	shelter_project = controller.call("_get_best_community_development_candidate")
	_check(shelter_project.is_empty(), "shelter project stops requesting construction when every member has a shelter", failures)
	first_shelter.free()
	second_shelter.free()
	community_manager.development_goals = [{
		"goal_key": "establish_water_source",
		"title": "Establish reliable access to environmental water",
		"status": "active"
	}]
	community_manager.society_state = {
		"facts": {"population": 2, "usable_water_source_count": 0}
	}
	var water_project: Dictionary = controller.call("_get_best_community_development_candidate")
	_check(str(water_project.get("objective", {}).get("action", "")) == "pursue_community_water_search", "missing environmental water creates a coordinator-directed exploration task", failures)
	controller.call("_begin_objective", water_project)
	_check(bool(meeple.is_pursuing_objective) and meeple.movement_enabled, "water search sends the Meeple toward unexplored surroundings", failures)
	controller.call("_clear_objective")
	community_manager.society_state = {
		"facts": {"population": 2, "usable_water_source_count": 1}
	}
	water_project = controller.call("_get_best_community_development_candidate")
	_check(water_project.is_empty(), "water search stops once a usable environmental source is recorded", failures)
	community_manager.development_goals.clear()
	world.community_manager = null
	meeple.crafting_behavior_controller = null
	community_manager.free()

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
	state.thirst = 90.0
	controller.call("_update_rest", 2.0)
	_check(not bool(controller.get("resting")), "critical thirst interrupts ordinary rest when its priority exceeds low fatigue", failures)

	# Sleep-deprivation fatigue floor can prevent ordinary rest from reaching 10.
	state.fatigue = 54.0
	state.waking_hours_since_sleep = 16.0
	controller.set("resting", true)
	controller.call("_update_rest", 2.0)
	_check(not bool(controller.get("resting")), "rest escalates when the sleep deadline is reached", failures)
	_check(bool(meeple.sleeping), "Meeple starts sleeping instead of remaining stuck in the resting pose", failures)
	_check(str(controller.get("active_objective").get("action", "")) == "sleep", "sleep replaces the completed rest objective", failures)

	# Survival needs must interrupt active work and route a Meeple to an existing fire.
	var fire := Node3D.new()
	fire.add_to_group("campfire")
	var fire_visual := FakeFireVisual.new()
	fire_visual.name = "CampfireVisual"
	fire.add_child(fire_visual)
	fire.position = Vector3(8.0, 0.0, 0.0)
	root.add_child(fire)
	state.hunger = 0.0
	state.thirst = 0.0
	state.fatigue = 0.0
	state.waking_hours_since_sleep = 0.0
	state.exposure = 30.0
	controller.set("active_objective", {"action": "pursue_planner_gather", "material_id": "wood"})
	controller.set("suspended_objective", {})
	controller.set("survival_override_clock", 0.0)
	meeple.is_pursuing_objective = true
	controller.call("update_survival_override", 0.5)
	_check(str(controller.get("active_objective").get("action", "")) == "seek_fire", "rising exposure interrupts active gathering and selects a known lit fire", failures)
	_check(controller.get("active_objective").get("target") == fire, "warmth objective targets the existing lit campfire", failures)
	_check(not bool(meeple.is_pursuing_objective) and bool(meeple.is_pursuing_need), "survival need takes control from the ordinary objective", failures)

	# The same override runs before crafting-job synchronization, preserving
	# job progress by interrupting this Meeple's participation rather than cancelling the job.
	var fake_manager := FakeCraftingManager.new()
	world.crafting_job_manager = fake_manager
	meeple.active_crafting_job_id = "craft_job_survival_test"
	controller.set("active_objective", {})
	controller.set("suspended_objective", {})
	controller.set("survival_override_clock", 0.0)
	meeple.is_pursuing_need = false
	meeple.is_pursuing_objective = false
	controller.call("update_survival_override", 0.5)
	_check(fake_manager.interrupt_calls == 1, "active crafting participation is interrupted for urgent warmth", failures)
	_check(fake_manager.last_job_id == "craft_job_survival_test" and fake_manager.last_profile_id == profile.character_id, "craft interruption targets the correct job participant", failures)
	_check(str(controller.get("active_objective").get("action", "")) == "seek_fire", "crafting Meeple immediately begins seeking the existing fire", failures)
	fire.free()

	if failures.is_empty():
		print("MEEPLE_DECISION_CONTROLLER_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
