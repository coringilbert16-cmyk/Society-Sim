class_name GoalRecord
extends RefCounted

## Shared, owner-aware dictionary schema for every persistent goal.
## Legacy fields are deliberately retained during migration so existing HUD,
## planner, and community consumers continue to function until later stages.

const OWNER_INDIVIDUAL := "individual"
const OWNER_COMMUNITY := "community"
const SCHEMA_VERSION := 1


static func normalize_goal(
	source: Dictionary,
	owner_type: String = OWNER_INDIVIDUAL,
	owner_id: String = "",
	source_system: String = "legacy",
	now_unix: int = 0
) -> Dictionary:
	if source.is_empty():
		return {}
	var goal := source.duplicate(true)
	var goal_id := str(goal.get("id", goal.get("key", ""))).strip_edges()
	if goal_id.is_empty():
		return {}
	var normalized_owner := OWNER_COMMUNITY if owner_type == OWNER_COMMUNITY else OWNER_INDIVIDUAL
	var resolved_owner_id := owner_id.strip_edges()
	if resolved_owner_id.is_empty():
		resolved_owner_id = str(goal.get("owner_id", "")).strip_edges()
	if resolved_owner_id.is_empty():
		return {}
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var title := str(goal.get("title", goal.get("goal_reason", goal.get("category", goal_id.replace("_", " ").capitalize()))))
	var outcome := str(goal.get("desired_outcome", title)).strip_edges()
	if outcome.is_empty():
		outcome = title
	var motivation: Variant = goal.get("motivation_source", {})
	if typeof(motivation) != TYPE_DICTIONARY:
		motivation = {"source": str(motivation)}
	if (motivation as Dictionary).is_empty():
		motivation = {"source_system": source_system}
	goal["schema_version"] = SCHEMA_VERSION
	goal["id"] = goal_id
	goal["owner_type"] = normalized_owner
	goal["owner_id"] = resolved_owner_id
	goal["desired_outcome"] = outcome
	goal["motivation_source"] = (motivation as Dictionary).duplicate(true)
	goal["priority"] = clampf(float(goal.get("priority", 50.0)), 0.0, 100.0)
	goal["progress"] = clampf(float(goal.get("progress", 0.0)), 0.0, 100.0)
	goal["status"] = _normalize_status(str(goal.get("status", "active")))
	goal["created_at_unix"] = int(goal.get("created_at_unix", now))
	goal["updated_at_unix"] = int(goal.get("updated_at_unix", goal.get("created_at_unix", now)))
	goal["source_system"] = source_system if str(goal.get("source_system", "")).is_empty() else str(goal.get("source_system"))
	goal["objectives"] = (goal.get("objectives", []) as Array).duplicate(true)
	goal["requirements"] = (goal.get("requirements", []) as Array).duplicate(true)
	goal["contributions"] = (goal.get("contributions", {}) as Dictionary).duplicate(true)
	return goal


static func identity_key(goal: Dictionary) -> String:
	var owner_type := str(goal.get("owner_type", OWNER_INDIVIDUAL))
	var owner_id := str(goal.get("owner_id", ""))
	var goal_id := str(goal.get("id", ""))
	if owner_id.is_empty() or goal_id.is_empty():
		return ""
	return owner_type + ":" + owner_id + ":" + goal_id


static func _normalize_status(status: String) -> String:
	var normalized := status.strip_edges().to_lower()
	if normalized in ["potential", "pending", "active", "suspended", "paused", "completed", "abandoned"]:
		return normalized
	return "active"

