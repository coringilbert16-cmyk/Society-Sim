class_name GoalObjectivePlanner
extends RefCounted

## Separates persistent desired outcomes (goals) from current plans
## (objectives). Objectives form a dependency graph, not a flat task list.

const STATUS_PENDING := "pending"
const STATUS_ACTIVE := "active"
const STATUS_COMPLETED := "completed"
const STATUS_BLOCKED := "blocked"

## Goal templates are intentionally aspirational. They describe outcomes;
## the planner translates them into actionable objective graphs.
const GOAL_TEMPLATES := {
	"comfort": {
		"title": "Become comfortable",
		"objectives": [
			{"id": "find_shelter_site", "title": "Find a suitable shelter site", "requires": [], "kind": "explore"},
			{"id": "gather_wood", "title": "Gather building wood", "requires": ["find_shelter_site"], "kind": "gather", "resource": "wood"},
			{"id": "gather_stone", "title": "Gather stone", "requires": ["find_shelter_site"], "kind": "gather", "resource": "stone"},
			{"id": "make_tools", "title": "Make construction tools", "requires": ["gather_wood", "gather_stone"], "kind": "craft"},
			{"id": "coordinate_builders", "title": "Coordinate help from others", "requires": ["find_shelter_site"], "kind": "social", "collective": true},
			{"id": "build_shelter", "title": "Build a shelter", "requires": ["gather_wood", "gather_stone", "make_tools", "coordinate_builders"], "kind": "construct", "collective": true},
			{"id": "gather_fire_fuel", "title": "Gather fire fuel", "requires": ["build_shelter"], "kind": "gather", "resource": "fuel"},
			{"id": "establish_fire", "title": "Establish a fire", "requires": ["gather_fire_fuel"], "kind": "craft"},
			{"id": "make_bedding", "title": "Make comfortable bedding", "requires": ["build_shelter"], "kind": "craft"}
		]
	},
	"security": {
		"title": "Become secure",
		"objectives": [
			{"id": "identify_danger", "title": "Identify nearby threats", "requires": [], "kind": "observe"},
			{"id": "choose_safe_site", "title": "Choose a defensible location", "requires": ["identify_danger"], "kind": "explore"},
			{"id": "gather_defensive_materials", "title": "Gather defensive materials", "requires": ["choose_safe_site"], "kind": "gather"},
			{"id": "improve_defenses", "title": "Improve local defenses", "requires": ["gather_defensive_materials"], "kind": "construct"}
		]
	},
	"knowledge": {
		"title": "Become knowledgeable",
		"objectives": [
			{"id": "find_unknown", "title": "Find something unfamiliar", "requires": [], "kind": "explore"},
			{"id": "observe_unknown", "title": "Study the discovery", "requires": ["find_unknown"], "kind": "observe"},
			{"id": "share_discovery", "title": "Share useful discoveries", "requires": ["observe_unknown"], "kind": "social", "collective": true}
		]
	}
}


static func create_goal(goal_id: String, priority: float = 50.0, now_unix: int = 0) -> Dictionary:
	if not GOAL_TEMPLATES.has(goal_id):
		return {}
	var template: Dictionary = GOAL_TEMPLATES[goal_id]
	var objectives: Array[Dictionary] = []
	for raw_objective in template.get("objectives", []):
		var objective: Dictionary = raw_objective.duplicate(true)
		objective["status"] = STATUS_PENDING
		objective["progress"] = 0.0
		objective["contributions"] = {}
		objectives.append(objective)
	return {
		"id": goal_id,
		"title": str(template.get("title", goal_id.capitalize())),
		"priority": clampf(priority, 0.0, 100.0),
		"status": "active",
		"created_at_unix": now_unix if now_unix > 0 else int(Time.get_unix_time_from_system()),
		"objectives": objectives
	}


## Returns every pending objective whose prerequisites are complete.
## Multiple ready objectives are allowed, enabling parallel work.
static func get_ready_objectives(goal: Dictionary) -> Array[Dictionary]:
	var objectives: Array = goal.get("objectives", [])
	var completed: Dictionary = {}
	for objective in objectives:
		if str(objective.get("status", "")) == STATUS_COMPLETED:
			completed[str(objective.get("id", ""))] = true
	var ready: Array[Dictionary] = []
	for objective in objectives:
		if str(objective.get("status", "")) != STATUS_PENDING:
			continue
		var prerequisites: Array = objective.get("requires", [])
		var unlocked := true
		for prerequisite in prerequisites:
			if not completed.has(str(prerequisite)):
				unlocked = false
				break
		if unlocked:
			ready.append(objective.duplicate(true))
	return ready


static func begin_objective(goal: Dictionary, objective_id: String) -> Dictionary:
	var updated := goal.duplicate(true)
	for index in range(updated.get("objectives", []).size()):
		var objective: Dictionary = updated["objectives"][index]
		if str(objective.get("id", "")) != objective_id:
			continue
		if not _prerequisites_complete(updated, objective):
			return {}
		if str(objective.get("status", "")) != STATUS_PENDING:
			return {}
		objective["status"] = STATUS_ACTIVE
		updated["objectives"][index] = objective
		return updated
	return {}


static func complete_objective(goal: Dictionary, objective_id: String, contributor_id: String = "") -> Dictionary:
	var updated := goal.duplicate(true)
	for index in range(updated.get("objectives", []).size()):
		var objective: Dictionary = updated["objectives"][index]
		if str(objective.get("id", "")) != objective_id:
			continue
		if str(objective.get("status", "")) not in [STATUS_ACTIVE, STATUS_PENDING]:
			return {}
		if not _prerequisites_complete(updated, objective):
			return {}
		objective["status"] = STATUS_COMPLETED
		objective["progress"] = 100.0
		if not contributor_id.is_empty():
			var contributions: Dictionary = objective.get("contributions", {})
			contributions[contributor_id] = int(contributions.get(contributor_id, 0)) + 1
			objective["contributions"] = contributions
		updated["objectives"][index] = objective
		updated["status"] = "completed" if _all_objectives_complete(updated) else "active"
		return updated
	return {}


static func _prerequisites_complete(goal: Dictionary, objective: Dictionary) -> bool:
	var completed: Dictionary = {}
	for candidate in goal.get("objectives", []):
		if str(candidate.get("status", "")) == STATUS_COMPLETED:
			completed[str(candidate.get("id", ""))] = true
	for prerequisite in objective.get("requires", []):
		if not completed.has(str(prerequisite)):
			return false
	return true


static func _all_objectives_complete(goal: Dictionary) -> bool:
	var objectives: Array = goal.get("objectives", [])
	if objectives.is_empty():
		return false
	for objective in objectives:
		if str(objective.get("status", "")) != STATUS_COMPLETED:
			return false
	return true
