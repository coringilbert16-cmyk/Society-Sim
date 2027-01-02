extends RefCounted

const SocietyTrackerScript = preload("res://scripts/characters/society_tracker.gd")
const DevelopmentStageCatalogScript = preload("res://scripts/characters/development_stage_catalog.gd")

const INITIAL_STAGE_ID := "establish_settlement"

var community_id := ""
var current_stage_id := INITIAL_STAGE_ID
var tracker: RefCounted
var latest_state: Dictionary = {}


func configure(world: Node3D, owner_community_id: String) -> void:
	community_id = owner_community_id
	tracker = SocietyTrackerScript.new()
	tracker.call("configure", world)


func update(member_ids: Array) -> Dictionary:
	if tracker == null:
		return {}
	var facts: Dictionary = tracker.call("capture", member_ids)
	facts["community_id"] = community_id
	var population := int(facts.get("population", 0))
	var stage: Dictionary = DevelopmentStageCatalogScript.get_stage(current_stage_id)
	if stage.is_empty():
		latest_state = {"community_id": community_id, "stage_id": current_stage_id, "stage_status": "unavailable", "goals": [], "facts": facts}
		return get_state()

	var goals: Array[Dictionary] = []
	var completed_count := 0
	for requirement in stage.get("requirements", []):
		var evaluator := str(requirement.get("evaluator", ""))
		var current := int(facts.get(evaluator, 0))
		var target_value: Variant = requirement.get("target", 1)
		var required := population if str(target_value) == "population" else int(target_value)
		var progress := 100.0 if required <= 0 else clampf(float(current) / float(required) * 100.0, 0.0, 100.0)
		var satisfied := current >= required
		var goal := _build_goal(
			str(requirement.get("id", "")),
			str(requirement.get("title", "")),
			satisfied,
			progress,
			required,
			current
		)
		goals.append(goal)
		if satisfied:
			completed_count += 1

	latest_state = {
		"community_id": community_id,
		"stage_id": current_stage_id,
		"stage_title": str(stage.get("title", current_stage_id)),
		"stage_status": "completed" if completed_count == goals.size() else "active",
		"completed_requirement_count": completed_count,
		"requirement_count": goals.size(),
		"facts": facts,
		"goals": goals
	}
	return get_state()


func _build_goal(goal_id: String, title: String, satisfied: bool, progress: float, required: int, current: int) -> Dictionary:
	return {
		"id": community_id + ":" + current_stage_id + ":" + goal_id,
		"goal_key": goal_id,
		"owner_type": "community",
		"owner_id": community_id,
		"stage_id": current_stage_id,
		"title": title,
		"status": "completed" if satisfied else "active",
		"progress": clampf(progress, 0.0, 100.0),
		"required_quantity": required,
		"current_quantity": current,
		"source_system": "society_development"
	}


func get_diagnostics() -> Dictionary:
	if tracker == null:
		return {"tracker_timings": {}}
	var diagnostics: Dictionary = tracker.call("get_diagnostics")
	return {"tracker_timings": diagnostics.get("capture_timings_usec", {})}


func get_state() -> Dictionary:
	return latest_state.duplicate(true)


func get_goals() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for goal in latest_state.get("goals", []):
		result.append((goal as Dictionary).duplicate(true))
	return result

