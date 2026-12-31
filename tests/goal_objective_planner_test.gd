extends SceneTree

const Planner = preload("res://scripts/characters/goal_objective_planner.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var goal := Planner.create_goal("comfort", 80.0, 2_000_000)
	_check(not goal.is_empty(), "aspirational comfort goal is created", failures)
	_check(str(goal.get("title", "")) == "Become comfortable", "goal describes a desired outcome, not an action", failures)

	var ready := Planner.get_ready_objectives(goal)
	_check(ready.size() == 1 and ready[0].get("id", "") == "find_shelter_site", "only prerequisite-free objectives are initially available", failures)

	var blocked := Planner.complete_objective(goal, "build_shelter", "meeple_a")
	_check(blocked.is_empty(), "dependent objectives cannot be completed before prerequisites", failures)

	goal = Planner.begin_objective(goal, "find_shelter_site")
	_check(not goal.is_empty(), "ready objective can become active", failures)
	goal = Planner.complete_objective(goal, "find_shelter_site", "meeple_a")
	ready = Planner.get_ready_objectives(goal)
	var ready_ids: Dictionary = {}
	for objective in ready:
		ready_ids[str(objective.get("id", ""))] = true
	_check(ready_ids.has("gather_wood") and ready_ids.has("gather_stone") and ready_ids.has("coordinate_builders"), "independent resource and cooperation objectives can proceed in parallel", failures)
	_check(not ready_ids.has("build_shelter"), "construction remains blocked until its dependencies are met", failures)

	goal = Planner.begin_objective(goal, "gather_wood")
	goal = Planner.complete_objective(goal, "gather_wood", "meeple_a")
	goal = Planner.complete_objective(goal, "gather_stone", "meeple_b")
	goal = Planner.complete_objective(goal, "coordinate_builders", "meeple_c")
	ready = Planner.get_ready_objectives(goal)
	ready_ids.clear()
	for objective in ready:
		ready_ids[str(objective.get("id", ""))] = true
	_check(ready_ids.has("make_tools") and ready_ids.has("build_shelter"), "tool-making and construction unlock when their own prerequisites are met", failures)

	goal = Planner.complete_objective(goal, "make_tools", "meeple_a")
	goal = Planner.complete_objective(goal, "build_shelter", "meeple_b")
	ready = Planner.get_ready_objectives(goal)
	ready_ids.clear()
	for objective in ready:
		ready_ids[str(objective.get("id", ""))] = true
	_check(ready_ids.has("gather_fire_fuel") and ready_ids.has("make_bedding"), "shelter completion unlocks multiple comfort improvements", failures)
	_check(str(goal.get("status", "")) == "active", "goal remains active while follow-up objectives remain", failures)

	var knowledge_goal := Planner.create_goal("knowledge")
	_check(not knowledge_goal.is_empty(), "other aspirational goal templates can be created", failures)
	_check(Planner.create_goal("not_a_goal").is_empty(), "unknown goal types are rejected", failures)

	if failures.is_empty():
		print("GOAL OBJECTIVE PLANNER TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
