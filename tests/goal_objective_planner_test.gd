extends SceneTree

const Planner = preload("res://scripts/characters/goal_objective_planner.gd")
const Profile = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var goal := Planner.create_goal("comfort", 80.0, 2_000_000)
	_check(not goal.is_empty(), "comfort outcome goal is created", failures)
	_check(str(goal.get("title", "")) == "Become comfortable", "goal describes a desired life outcome", failures)

	var ready := Planner.get_ready_objectives(goal)
	_check(ready.size() == 1 and ready[0].get("id", "") == "find_shelter_site", "only prerequisite-free objectives are initially available", failures)
	_check(Planner.complete_objective(goal, "build_shelter", "meeple_a").is_empty(), "shelter cannot be built before its prerequisites", failures)

	goal = Planner.begin_objective(goal, "find_shelter_site")
	goal = Planner.complete_objective(goal, "find_shelter_site", "meeple_a")
	ready = Planner.get_ready_objectives(goal)
	var ready_ids: Dictionary = {}
	for objective in ready:
		ready_ids[str(objective.get("id", ""))] = true
	_check(ready_ids.has("gather_sticks") and ready_ids.has("gather_fiber") and ready_ids.has("gather_stone"), "independent material-gathering objectives unlock in parallel", failures)
	_check(ready_ids.has("coordinate_builders"), "cooperation can proceed alongside material gathering", failures)
	_check(not ready_ids.has("build_shelter"), "shelter construction remains blocked until its prerequisites are complete", failures)

	goal = Planner.begin_objective(goal, "gather_fiber")
	var recoverable_ids: Array[String] = []
	for objective in Planner.get_ready_objectives(goal):
		recoverable_ids.append(str(objective.get("id", "")))
	_check(recoverable_ids.has("gather_fiber"), "an interrupted active objective remains eligible for retry", failures)
	goal = Planner.complete_objective(goal, "gather_fiber", "meeple_a")
	ready = Planner.get_ready_objectives(goal)
	ready_ids.clear()
	for objective in ready:
		ready_ids[str(objective.get("id", ""))] = true
	_check(ready_ids.has("make_rope"), "rope-making unlocks after fiber gathering", failures)

	goal = Planner.begin_objective(goal, "coordinate_builders")
	var one_contributor: Array[String] = ["meeple_a"]
	goal = Planner.record_contributions(goal, "coordinate_builders", one_contributor)
	_check(str(goal.get("objectives", [])[8].get("status", "")) != Planner.STATUS_COMPLETED, "collective objective remains open after one contributor", failures)
	var two_contributors: Array[String] = ["meeple_a", "meeple_b"]
	goal = Planner.record_contributions(goal, "coordinate_builders", two_contributors)
	_check(str(goal.get("objectives", [])[8].get("status", "")) == Planner.STATUS_COMPLETED, "collective objective completes after two distinct contributors", failures)

	var knowledge_goal := Planner.create_goal("knowledge")
	_check(not knowledge_goal.is_empty(), "other aspirational goal templates can be created", failures)
	_check(Planner.create_goal("not_a_goal").is_empty(), "unknown goal types are rejected", failures)


	var live_opportunities: Array[Dictionary] = [
		{"category":"observation","target_id":"tree_17","title":"Study an unfamiliar tree"},
		{"category":"socializing","target_id":"meeple_2"},
		{"category":"gathering","target_id":"personal:gathering"}
	]
	var situation_goal := Planner.refresh_situation_objectives(goal, live_opportunities)
	var situation_objectives: Array = situation_goal.get("objectives", [])
	_check(situation_objectives.size() == 2, "only actionable current opportunities become objectives", failures)
	var observation_id := "situation_" + str(abs(("observation:tree_17").hash()))
	var observation := {}
	for objective in situation_objectives:
		if str(objective.get("id", "")) == observation_id:
			observation = objective
	_check(str(observation.get("kind", "")) == "observe", "object opportunity becomes a concrete observation objective", failures)
	situation_goal = Planner.begin_objective(situation_goal, observation_id)
	var refreshed := Planner.refresh_situation_objectives(situation_goal, [])
	var retained := false
	for objective in refreshed.get("objectives", []):
		if str(objective.get("id", "")) == observation_id and str(objective.get("status", "")) == Planner.STATUS_ACTIVE:
			retained = true
	_check(retained, "interrupted active objective persists when its target leaves perception", failures)
	var completed_situation := Planner.complete_objective(refreshed, observation_id, "planner_test")
	completed_situation = Planner.refresh_situation_objectives(completed_situation, [])
	_check(completed_situation.get("objectives", []).size() == 1 and str(completed_situation.get("objectives", [])[0].get("status", "")) == Planner.STATUS_COMPLETED, "completed objective history persists across situation refreshes", failures)

	var profile = Profile.new()
	profile.character_id = "planner_test"
	profile.set_innate_drives({"comfort":90,"security":10,"curiosity":75,"mastery":30})
	profile.refresh_aspirational_goals(2_000_000)
	_check(not profile.get_aspirational_goal("comfort").is_empty(), "high comfort drive creates a persistent aspirational goal", failures)
	_check(not profile.get_aspirational_goal("knowledge").is_empty(), "curiosity contributes to a knowledge goal", failures)
	_check(profile.get_aspirational_goal("security").is_empty(), "low security drive does not create an unrelated goal", failures)
	var persisted_goal := profile.get_aspirational_goal("comfort")
	profile.refresh_aspirational_goals(2_000_100)
	_check(profile.get_aspirational_goal("comfort").get("created_at_unix", 0) == persisted_goal.get("created_at_unix", -1), "goal refresh preserves the existing goal identity and creation time", failures)

	if failures.is_empty():
		print("GOAL OBJECTIVE PLANNER TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
