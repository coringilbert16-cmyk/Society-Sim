extends SceneTree

const Planner = preload("res://scripts/characters/goal_objective_planner.gd")
const Profile = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var goal := Planner.create_goal("comfort", 80.0, 2_000_000)
	_check(not goal.is_empty(), "persistent life outcome is created", failures)
	_check(str(goal.get("title", "")) == "Live comfortably", "goal describes a broad desired outcome", failures)
	_check((goal.get("objectives", []) as Array).is_empty(), "goal creation does not inject a universal task tree", failures)
	_check(Planner.create_goal("not_a_goal").is_empty(), "unknown goal identities are rejected", failures)

	var opportunities: Array[Dictionary] = [
		{"category":"observation","target_id":"tree_17","title":"Study an unfamiliar tree"},
		{"category":"socializing","target_id":"meeple_2"},
		{"category":"gathering","target_id":"personal:gathering"},
		{"category":"construction","target_id":"shelter_site","objective_kind":"construct","prerequisites":["situation_" + str(abs(("preparation:materials_ready").hash()))]},
		{"category":"gathering","target_id":"sticks_patch","objective_kind":"gather","material_id":"sticks","quantity":5},
		{"category":"preparation","target_id":"materials_ready","objective_kind":"observe"}
	]
	var situation_goal := Planner.refresh_situation_objectives(goal, opportunities)
	var objectives: Array = situation_goal.get("objectives", [])
	_check(objectives.size() == 5, "only concrete opportunities become actionable objectives", failures)
	var ids: Dictionary = {}
	for objective in objectives:
		ids[str(objective.get("id", ""))] = objective
	var observation_id := "situation_" + str(abs(("observation:tree_17").hash()))
	_check(str(ids[observation_id].get("kind", "")) == "observe", "object opportunity becomes an observation objective", failures)
	_check(str(ids[observation_id].get("title", "")) == "Study an unfamiliar tree", "objective retains its situation-specific description", failures)
	var shelter_id := "situation_" + str(abs(("construction:shelter_site").hash()))
	var shelter_unlocked_early := false
	for objective in Planner.get_ready_objectives(situation_goal):
		if str(objective.get("id", "")) == shelter_id:
			shelter_unlocked_early = true
	_check(not shelter_unlocked_early, "prerequisites block objectives until evidence is complete", failures)
	var materials_id := "situation_" + str(abs(("preparation:materials_ready").hash()))
	situation_goal = Planner.complete_objective(situation_goal, materials_id, "planner_test")
	var ready_ids: Dictionary = {}
	for objective in Planner.get_ready_objectives(situation_goal):
		ready_ids[str(objective.get("id", ""))] = true
	_check(ready_ids.has(shelter_id), "dependent objective unlocks when its prerequisite is completed", failures)

	var active := Planner.begin_objective(situation_goal, observation_id)
	var refreshed := Planner.refresh_situation_objectives(active, [])
	var retained_active := false
	for objective in refreshed.get("objectives", []):
		if str(objective.get("id", "")) == observation_id and str(objective.get("status", "")) == Planner.STATUS_ACTIVE:
			retained_active = true
	_check(retained_active, "interrupted active objective persists when its target leaves perception", failures)
	var completed := Planner.complete_objective(refreshed, observation_id, "planner_test")
	completed = Planner.refresh_situation_objectives(completed, [])
	var retained_completed := false
	for objective in completed.get("objectives", []):
		if str(objective.get("id", "")) == observation_id and str(objective.get("status", "")) == Planner.STATUS_COMPLETED:
			retained_completed = true
	_check(retained_completed, "completed objective history persists across situation refreshes", failures)

	var profile = Profile.new()
	profile.character_id = "planner_test"
	profile.set_innate_drives({"comfort":90,"security":10,"curiosity":75,"mastery":30})
	profile.refresh_aspirational_goals(2_000_000)
	_check(not profile.get_aspirational_goal("comfort").is_empty(), "strong comfort drive creates a persistent comfort outcome", failures)
	_check(not profile.get_aspirational_goal("knowledge").is_empty(), "curiosity contributes to a knowledge outcome", failures)
	_check(profile.get_aspirational_goal("security").is_empty(), "low security drive does not create an unrelated outcome", failures)
	var persisted_goal := profile.get_aspirational_goal("comfort")
	profile.refresh_aspirational_goals(2_000_100)
	_check(profile.get_aspirational_goal("comfort").get("created_at_unix", 0) == persisted_goal.get("created_at_unix", -1), "goal refresh preserves identity and creation time", failures)

	if failures.is_empty():
		print("GOAL OBJECTIVE PLANNER TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

