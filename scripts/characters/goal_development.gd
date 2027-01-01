class_name GoalDevelopment
extends RefCounted

## Persistent long-term objectives. This layer proposes and maintains goals;
## the existing decision controller remains responsible for action execution.

const GOAL_TYPES := ["improvement", "development", "social", "maintenance"]
const ACTIVE_LIMIT := 3
const REPLACEMENT_MARGIN := 12.0
const ABANDONED_RETENTION_SECONDS := 86400.0 * 30.0

static func refresh_goals(
	goals: Array[Dictionary],
	drives: Dictionary,
	interests: Dictionary,
	opportunities: Array[Dictionary],
	now_unix: int = 0
) -> Array[Dictionary]:
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var updated: Array[Dictionary] = []
	var by_key: Dictionary = {}
	for existing in goals:
		if existing.is_empty():
			continue
		var goal := existing.duplicate(true)
		var status := str(goal.get("status", "potential"))
		if status == "active" or status == "suspended":
			var last_seen := int(goal.get("last_opportunity_at_unix", now))
			if now - last_seen > 86400 * 14:
				goal["status"] = "suspended"
				goal["suspension_reason"] = "opportunity_unavailable"
		by_key[str(goal.get("key", goal.get("id", "")))] = goal
		updated.append(goal)

	var candidates: Array[Dictionary] = []
	for opportunity in opportunities:
		var category := _normalize_category(str(opportunity.get("category", "")))
		var target := str(opportunity.get("target_id", opportunity.get("target", category)))
		if category.is_empty() or target.is_empty():
			continue
		var key := category + ":" + target
		var drive_id := _drive_for_category(category)
		var drive_score := clampf(float(drives.get(drive_id, 50.0)), 0.0, 100.0)
		var interest_entry: Dictionary = interests.get(category, {})
		var interest_score := clampf(float(interest_entry.get("strength", 0.0)), 0.0, 100.0)
		var opportunity_value := clampf(float(opportunity.get("value", 50.0)), 0.0, 100.0)
		var score := 0.45 * drive_score + 0.35 * interest_score + 0.20 * opportunity_value
		var goal_type := str(opportunity.get("goal_type", _goal_type_for_category(category)))
		if not GOAL_TYPES.has(goal_type):
			goal_type = "development"
		var stages: Array = opportunity.get("stages", _default_stages(category))
		var candidate := {
			"id": "goal_" + str(abs(key.hash())),
			"key": key,
			"type": goal_type,
			"category": category,
			"motivation_source": {"drive": drive_id, "interest": category},
			"target": target,
			"priority": score,
			"expected_benefit": opportunity_value,
			"requirements": (opportunity.get("requirements", []) as Array).duplicate(true),
			"world_tags": (opportunity.get("world_tags", {}) as Dictionary).duplicate(true),
			"goal_reason": str(opportunity.get("reason", "")),
			"stages": stages.duplicate(true),
			"progress": 0.0,
			"current_stage": 0,
			"persistence": clampf(float(opportunity.get("persistence", 50.0)), 0.0, 100.0),
			"status": "potential",
			"created_at_unix": now,
			"updated_at_unix": now,
			"last_opportunity_at_unix": now
		}
		candidates.append(candidate)

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("priority", 0.0)) > float(b.get("priority", 0.0))
	)
	var active_count := 0
	for goal in updated:
		if str(goal.get("status", "")) == "active":
			active_count += 1
	for candidate in candidates:
		var key := str(candidate["key"])
		if by_key.has(key):
			var existing: Dictionary = by_key[key]
			var status := str(existing.get("status", "potential"))
			if status in ["completed", "abandoned"]:
				continue
			var was_suspended := status == "suspended"
			existing["last_opportunity_at_unix"] = now
			existing["expected_benefit"] = candidate["expected_benefit"]
			existing["priority"] = candidate["priority"]
			if was_suspended:
				existing["status"] = "potential"
				existing.erase("suspension_reason")
			if status == "active" or was_suspended:
				existing["updated_at_unix"] = now
			continue
		if active_count >= ACTIVE_LIMIT:
			break
		var next_goal: Dictionary = candidate.duplicate(true)
		next_goal["status"] = "active"
		updated.append(next_goal)
		by_key[key] = next_goal
		active_count += 1

	var retained: Array[Dictionary] = []
	for goal in updated:
		var status := str(goal.get("status", "potential"))
		var terminal_at := int(goal.get("terminal_at_unix", now))
		if status in ["completed", "abandoned"] and now - terminal_at > ABANDONED_RETENTION_SECONDS:
			continue
		retained.append(goal)
	return retained


static func advance_goal(goals: Array[Dictionary], goal_id: String, progress_delta: float) -> Array[Dictionary]:
	var updated := goals.duplicate(true)
	for i in range(updated.size()):
		var goal: Dictionary = updated[i]
		if str(goal.get("id", "")) != goal_id or str(goal.get("status", "")) != "active":
			continue
		goal["progress"] = clampf(float(goal.get("progress", 0.0)) + progress_delta, 0.0, 100.0)
		_update_goal_stage(goal)
		goal["updated_at_unix"] = int(Time.get_unix_time_from_system())
		if float(goal["progress"]) >= 100.0:
			goal["status"] = "completed"
			goal["terminal_at_unix"] = int(Time.get_unix_time_from_system())
		updated[i] = goal
		break
	return updated


static func advance_category_goals(
	goals: Array[Dictionary],
	category: String,
	progress_delta: float,
	now_unix: int = 0
) -> Array[Dictionary]:
	if progress_delta <= 0.0:
		return goals.duplicate(true)
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var normalized_category := _normalize_category(category)
	var updated := goals.duplicate(true)
	for index in range(updated.size()):
		var goal: Dictionary = updated[index]
		if str(goal.get("category", "")) != normalized_category or str(goal.get("status", "")) != "active":
			continue
		goal["progress"] = clampf(float(goal.get("progress", 0.0)) + progress_delta, 0.0, 100.0)
		_update_goal_stage(goal)
		goal["updated_at_unix"] = now
		if float(goal["progress"]) >= 100.0:
			goal["status"] = "completed"
			goal["terminal_at_unix"] = now
		updated[index] = goal
	return updated


static func _update_goal_stage(goal: Dictionary) -> void:
	var stages: Array = goal.get("stages", [])
	if stages.is_empty():
		goal["current_stage"] = 0
		return
	var progress := clampf(float(goal.get("progress", 0.0)), 0.0, 100.0)
	goal["current_stage"] = mini(stages.size() - 1, int(floor(progress / 100.0 * float(stages.size()))))


static func abandon_goal(goals: Array[Dictionary], goal_id: String, now_unix: int = 0) -> Array[Dictionary]:
	var updated := goals.duplicate(true)
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	for i in range(updated.size()):
		var goal: Dictionary = updated[i]
		if str(goal.get("id", "")) == goal_id and str(goal.get("status", "")) not in ["completed", "abandoned"]:
			goal["status"] = "abandoned"
			goal["terminal_at_unix"] = now
			updated[i] = goal
			break
	return updated


static func _normalize_category(category: String) -> String:
	return category.strip_edges().to_lower().replace(" ", "_").replace("-", "_")


static func _drive_for_category(category: String) -> String:
	match category:
		"gathering", "hunting", "fishing": return "acquisition"
		"crafting", "construction", "agriculture": return "creativity"
		"exploration", "observation": return "exploration"
		"socializing": return "social_connection"
		"community": return "community"
		_: return "curiosity"


static func _goal_type_for_category(category: String) -> String:
	match category:
		"socializing": return "social"
		"community": return "maintenance"
		"exploration", "crafting", "construction", "agriculture": return "development"
		_: return "improvement"


static func _default_stages(category: String) -> Array:
	match category:
		"gathering": return ["identify_resource", "gather_resources", "use_or_store_resources"]
		"crafting": return ["identify_recipe", "gather_materials", "craft"]
		"construction": return ["gather_materials", "transport_materials", "construct"]
		"agriculture": return ["prepare_site", "plant", "tend"]
		"socializing": return ["find_companion", "communicate", "build_relationship"]
		"community": return ["identify_shared_need", "coordinate", "contribute"]
		_: return ["identify_opportunity", "pursue_opportunity"]
