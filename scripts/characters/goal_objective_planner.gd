class_name GoalObjectivePlanner
extends RefCounted

## Persistent aspirational outcomes are decomposed into prerequisite-aware
## objectives. Immediate action execution remains in the Meeple controllers.

const STATUS_PENDING := "pending"
const STATUS_ACTIVE := "active"
const STATUS_COMPLETED := "completed"

const GOAL_TEMPLATES := {
	"comfort": {
		"title": "Become comfortable",
		"objectives": [
			{"id":"find_shelter_site","title":"Find a suitable shelter site","requires":[],"kind":"explore"},
			{"id":"gather_sticks","title":"Gather sticks for construction","requires":["find_shelter_site"],"kind":"gather","material_id":"sticks","quantity":25},
			{"id":"gather_fiber","title":"Gather plant fiber","requires":["find_shelter_site"],"kind":"gather","material_id":"plant_fiber","quantity":40},
			{"id":"gather_stone","title":"Gather stone","requires":["find_shelter_site"],"kind":"gather","material_id":"stone","quantity":2},
			{"id":"make_rope","title":"Make rope","requires":["gather_fiber"],"kind":"craft","recipe_id":"rope"},
			{"id":"make_hammer","title":"Make a stone hammer","requires":["gather_sticks","gather_stone","make_rope"],"kind":"craft","recipe_id":"stone_hammer"},
			{"id":"make_axe","title":"Make a stone axe","requires":["make_hammer"],"kind":"craft","recipe_id":"stone_axe"},
			{"id":"make_knife","title":"Make a stone knife","requires":["make_hammer"],"kind":"craft","recipe_id":"stone_knife"},
			{"id":"coordinate_builders","title":"Coordinate help from others","requires":["find_shelter_site"],"kind":"social","collective":true,"minimum_contributors":2},
			{"id":"make_bedding","title":"Make comfortable bedding","requires":["gather_fiber","gather_sticks","make_rope","make_knife"],"kind":"craft","recipe_id":"sleeping_pad"},
			{"id":"build_shelter","title":"Build a shelter","requires":["gather_sticks","gather_fiber","make_rope","make_hammer","make_axe","make_bedding","coordinate_builders"],"kind":"construct","recipe_id":"lean_to","collective":true},
			{"id":"establish_fire","title":"Establish a fire","requires":["build_shelter"],"kind":"craft","recipe_id":"primitive_campfire"}
		]
	},
	"security": {
		"title": "Become secure",
		"objectives": [
			{"id":"identify_danger","title":"Identify nearby threats","requires":[],"kind":"observe"},
			{"id":"choose_safe_site","title":"Choose a defensible location","requires":["identify_danger"],"kind":"explore"},
			{"id":"make_defensive_tool","title":"Make a defensive tool","requires":["choose_safe_site"],"kind":"craft","recipe_id":"stone_spear"},
			{"id":"improve_defenses","title":"Improve local defenses","requires":["make_defensive_tool"],"kind":"construct","recipe_id":"lean_to"}
		]
	},
	"knowledge": {
		"title": "Become knowledgeable",
		"objectives": [
			{"id":"find_unknown","title":"Find something unfamiliar","requires":[],"kind":"explore"},
			{"id":"observe_unknown","title":"Study the discovery","requires":["find_unknown"],"kind":"observe"},
			{"id":"share_discovery","title":"Share useful discoveries","requires":["observe_unknown"],"kind":"social","collective":true,"minimum_contributors":2}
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
		"id": goal_id, "title": str(template.get("title", goal_id.capitalize())),
		"priority": clampf(priority, 0.0, 100.0), "status": "active",
		"created_at_unix": now_unix if now_unix > 0 else int(Time.get_unix_time_from_system()),
		"objectives": objectives
	}


## Rebuilds the actionable portion of a goal from opportunities that exist
## now. Stable IDs retain progress; completed and interrupted work survives
## when an opportunity temporarily leaves perception.
static func refresh_situation_objectives(goal: Dictionary, opportunities: Array[Dictionary]) -> Dictionary:
	var updated := goal.duplicate(true)
	var existing_by_id: Dictionary = {}
	for existing in goal.get("objectives", []):
		if existing is Dictionary:
			existing_by_id[str(existing.get("id", ""))] = existing.duplicate(true)
	var generated: Array[Dictionary] = []
	var seen: Dictionary = {}
	for opportunity in opportunities:
		var category := str(opportunity.get("category", "")).strip_edges().to_lower().replace(" ", "_")
		var target_id := str(opportunity.get("target_id", "")).strip_edges()
		if category.is_empty() or target_id.is_empty():
			continue
		# Motivation-only placeholders are not actionable until a real target
		# or a concrete material/recipe requirement is available.
		if target_id.begins_with("personal:") and category in ["gathering", "crafting"]:
			continue
		var kind := str(opportunity.get("objective_kind", ""))
		if kind.is_empty():
			match category:
				"exploration":
					kind = "explore"
				"socializing":
					kind = "social"
				_:
					kind = "observe"
		if kind not in ["explore", "social", "observe", "gather", "craft", "construct"]:
			continue
		var objective_id := "situation_" + str(abs((category + ":" + target_id).hash()))
		if seen.has(objective_id):
			continue
		seen[objective_id] = true
		var objective := {
			"id": objective_id,
			"title": str(opportunity.get("title", category.replace("_", " ").capitalize())),
			"kind": kind,
			"category": category,
			"target_id": target_id,
			"requires": (opportunity.get("prerequisites", []) as Array).duplicate(true),
			"status": STATUS_PENDING,
			"progress": 0.0,
			"contributions": {}
		}
		for field in ["material_id", "quantity", "recipe_id", "collective", "minimum_contributors"]:
			if opportunity.has(field):
				objective[field] = opportunity[field]
		if existing_by_id.has(objective_id):
			var previous: Dictionary = existing_by_id[objective_id]
			objective["status"] = str(previous.get("status", STATUS_PENDING))
			objective["progress"] = float(previous.get("progress", 0.0))
			objective["contributions"] = (previous.get("contributions", {}) as Dictionary).duplicate(true)
		generated.append(objective)
	# Keep completed history and active work even while its target is out of
	# sight. Stale, never-started opportunities are safely discarded.
	for objective_id in existing_by_id:
		if seen.has(objective_id):
			continue
		var previous: Dictionary = existing_by_id[objective_id]
		if str(previous.get("status", "")) in [STATUS_ACTIVE, STATUS_COMPLETED]:
			generated.append(previous)
	updated["objectives"] = generated
	if not generated.is_empty() and str(updated.get("status", "")) == "completed":
		updated["status"] = "active"
	return updated


static func get_ready_objectives(goal: Dictionary) -> Array[Dictionary]:
	var completed: Dictionary = {}
	for objective in goal.get("objectives", []):
		if str(objective.get("status", "")) == STATUS_COMPLETED:
			completed[str(objective.get("id", ""))] = true
	var ready: Array[Dictionary] = []
	for objective in goal.get("objectives", []):
		if str(objective.get("status", "")) not in [STATUS_PENDING, STATUS_ACTIVE]:
			continue
		var unlocked := true
		for prerequisite in objective.get("requires", []):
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
		if str(objective.get("status", "")) == STATUS_ACTIVE:
			return updated
		if str(objective.get("status", "")) != STATUS_PENDING or not _prerequisites_complete(updated, objective):
			return {}
		objective["status"] = STATUS_ACTIVE
		updated["objectives"][index] = objective
		return updated
	return {}


static func record_contributions(goal: Dictionary, objective_id: String, contributor_ids: Array[String]) -> Dictionary:
	var updated := goal.duplicate(true)
	for index in range(updated.get("objectives", []).size()):
		var objective: Dictionary = updated["objectives"][index]
		if str(objective.get("id", "")) != objective_id:
			continue
		if str(objective.get("status", "")) not in [STATUS_PENDING, STATUS_ACTIVE] or not _prerequisites_complete(updated, objective):
			return {}
		objective["status"] = STATUS_ACTIVE
		var contributions: Dictionary = objective.get("contributions", {})
		for contributor_id in contributor_ids:
			if not contributor_id.is_empty():
				contributions[contributor_id] = true
		objective["contributions"] = contributions
		var required := int(objective.get("minimum_contributors", 1))
		if contributions.size() >= required:
			objective["status"] = STATUS_COMPLETED
			objective["progress"] = 100.0
		updated["objectives"][index] = objective
		updated["status"] = "completed" if _all_objectives_complete(updated) else "active"
		return updated
	return {}


static func complete_objective(goal: Dictionary, objective_id: String, contributor_id: String = "") -> Dictionary:
	var contributors: Array[String] = []
	if not contributor_id.is_empty():
		contributors.append(contributor_id)
	var updated := goal.duplicate(true)
	for index in range(updated.get("objectives", []).size()):
		var objective: Dictionary = updated["objectives"][index]
		if str(objective.get("id", "")) != objective_id:
			continue
		if bool(objective.get("collective", false)):
			return record_contributions(goal, objective_id, contributors)
		if str(objective.get("status", "")) not in [STATUS_PENDING, STATUS_ACTIVE] or not _prerequisites_complete(updated, objective):
			return {}
		objective["status"] = STATUS_COMPLETED
		objective["progress"] = 100.0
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
