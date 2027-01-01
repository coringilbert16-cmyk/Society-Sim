extends SceneTree

const Goals = preload("res://scripts/characters/goal_development.gd")
const CharacterProfileScript = preload("res://scripts/characters/character_profile.gd")
const MeepleScript = preload("res://scripts/meeple.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var opportunities: Array[Dictionary] = [
		{"category": "construction", "target_id": "shelter_1", "value": 80.0},
		{"category": "exploration", "target_id": "river_1", "value": 60.0},
		{"category": "socializing", "target_id": "meeple_2", "value": 50.0},
		{"category": "crafting", "target_id": "basket_recipe", "value": 90.0}
	]
	var drives := {"creativity": 90.0, "exploration": 70.0, "social_connection": 60.0}
	var interests := {"construction": {"strength": 85.0}, "crafting": {"strength": 80.0}}
	var goals := Goals.refresh_goals([], drives, interests, opportunities, 2_000_000)
	var active := _active_count(goals)
	_check(active == 3, "goal refresh maintains a bounded active goal set", failures)
	var construction: Dictionary = _find_goal(goals, "construction:shelter_1")
	_check(not construction.is_empty(), "opportunities generate persistent goals", failures)
	_check(construction.get("stages", []).size() == 3, "construction goal has hierarchical stages", failures)
	_check(construction.get("motivation_source", {}).get("interest", "") == "construction", "goal records its motivational source", failures)

	var goal_id := str(construction.get("id", ""))
	goals = Goals.advance_goal(goals, goal_id, 45.0)
	var progressed: Dictionary = _find_goal_by_id(goals, goal_id)
	_check(float(progressed.get("progress", 0.0)) == 45.0, "goal progress persists", failures)
	goals = Goals.advance_goal(goals, goal_id, 60.0)
	var completed: Dictionary = _find_goal_by_id(goals, goal_id)
	_check(str(completed.get("status", "")) == "completed", "goal completes at full progress", failures)
	var refreshed := Goals.refresh_goals(goals, drives, interests, opportunities, 2_000_100)
	var completed_again: Dictionary = _find_goal_by_id(refreshed, goal_id)
	_check(str(completed_again.get("status", "")) == "completed", "completed goals are not regenerated while the same opportunity remains", failures)

	var abandoned_id := str(_find_goal(refreshed, "exploration:river_1").get("id", ""))
	refreshed = Goals.abandon_goal(refreshed, abandoned_id, 2_000_200)
	_check(str(_find_goal_by_id(refreshed, abandoned_id).get("status", "")) == "abandoned", "goals can be deliberately abandoned", failures)
	var stale := Goals.refresh_goals(refreshed, drives, interests, [], 2_000_200 + 15 * 86400)
	_check(str(_find_goal_by_id(stale, abandoned_id).get("status", "")) == "abandoned", "abandoned goals remain terminal when opportunities disappear", failures)

	var activity_goals := Goals.refresh_goals(
		[], {"acquisition": 80.0}, {"gathering": {"strength": 50.0}},
		[{"category": "gathering", "target_id": "personal:gathering", "value": 60.0}], 3_000_000
	)
	var gathering_goal := _find_goal(activity_goals, "gathering:personal:gathering")
	_check(not gathering_goal.is_empty(), "intrinsic activity opportunities create personal goals", failures)
	_check(gathering_goal.get("stages", []).size() == 3, "gathering goal has meaningful action stages", failures)
	activity_goals = Goals.advance_category_goals(activity_goals, "gathering", 40.0, 3_000_100)
	gathering_goal = _find_goal(activity_goals, "gathering:personal:gathering")
	_check(float(gathering_goal.get("progress", 0.0)) == 40.0, "successful activity advances matching category goals", failures)
	_check(int(gathering_goal.get("current_stage", 0)) == 1, "goal stage advances with real activity progress", failures)
	activity_goals = Goals.advance_category_goals(activity_goals, "gathering", 60.0, 3_000_200)
	gathering_goal = _find_goal(activity_goals, "gathering:personal:gathering")
	_check(str(gathering_goal.get("status", "")) == "completed", "activity goals complete after sufficient progress", failures)

	var experience_profile: CharacterProfile = CharacterProfileScript.new()
	experience_profile.character_id = "goal_experience_test"
	experience_profile.long_term_goals = Goals.refresh_goals(
		[], {"acquisition": 80.0, "creativity": 80.0},
		{"gathering": {"strength": 20.0}, "crafting": {"strength": 20.0}},
		[
			{"category": "gathering", "target_id": "personal:gathering", "value": 60.0},
			{"category": "crafting", "target_id": "personal:crafting", "value": 60.0}
		], 4_000_000
	)
	var experience_meeple: Node3D = MeepleScript.new()
	experience_meeple.set("character_profile", experience_profile)
	var experience_recorded := bool(experience_meeple.call(
		"_record_experience", "Gathered sticks", ["gathering"],
		CharacterExperience.OutcomeType.SUCCESSFUL, ["sticks"]
	))
	_check(experience_recorded, "successful Meeple activity records experience", failures)
	var experience_goal := _find_goal(experience_profile.long_term_goals, "gathering:personal:gathering")
	_check(float(experience_goal.get("progress", 0.0)) == 8.0, "successful gathering experience advances the personal gathering goal", failures)
	var crafting_experience := CharacterExperience.new()
	crafting_experience.activity_description = "Crafted a stone knife"
	crafting_experience.interest_tags = ["crafting"]
	crafting_experience.outcome_type = CharacterExperience.OutcomeType.SUCCESSFUL
	_check(experience_profile.add_experience_record(crafting_experience), "successful crafting experience is recorded", failures)
	var crafting_goal := _find_goal(experience_profile.long_term_goals, "crafting:personal:crafting")
	_check(float(crafting_goal.get("progress", 0.0)) == 12.0, "crafting experience advances the personal crafting goal", failures)
	experience_meeple.free()

	if failures.is_empty():
		print("DYNAMIC GOAL DEVELOPMENT TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _active_count(goals: Array[Dictionary]) -> int:
	var count := 0
	for goal in goals:
		if str(goal.get("status", "")) == "active":
			count += 1
	return count


func _find_goal(goals: Array[Dictionary], key: String) -> Dictionary:
	for goal in goals:
		if str(goal.get("key", "")) == key:
			return goal
	return {}


func _find_goal_by_id(goals: Array[Dictionary], goal_id: String) -> Dictionary:
	for goal in goals:
		if str(goal.get("id", "")) == goal_id:
			return goal
	return {}


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
