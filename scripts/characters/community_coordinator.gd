extends RefCounted

const SocietyTrackerScript = preload("res://scripts/characters/society_tracker.gd")

const STAGE_ESTABLISH_SETTLEMENT := "establish_settlement"
const GOAL_FIRE := "establish_fire"
const GOAL_SHELTER := "provide_shelter_for_every_member"
const GOAL_WATER := "establish_water_source"

var community_id := ""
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
	var lit_fires := int(facts.get("lit_fire_count", 0))
	var shelter_count := int(facts.get("shelter_count", 0))
	var water_count := int(facts.get("usable_water_source_count", 0))
	var shelter_progress := 100.0 if population <= 0 else clampf(float(shelter_count) / float(population) * 100.0, 0.0, 100.0)

	var goals: Array[Dictionary] = [
		_build_goal(GOAL_FIRE, "Establish a dependable communal fire", lit_fires > 0, 100.0 if lit_fires > 0 else 0.0, 1, lit_fires),
		_build_goal(GOAL_SHELTER, "Provide one suitable shelter for every community member", population <= 0 or shelter_count >= population, shelter_progress, population, shelter_count),
		_build_goal(GOAL_WATER, "Establish reliable access to an environmental water source", water_count > 0, 100.0 if water_count > 0 else 0.0, 1, water_count)
	]
	var completed_count := 0
	for goal in goals:
		if str(goal.get("status", "")) == "completed":
			completed_count += 1
	latest_state = {
		"community_id": community_id,
		"stage_id": STAGE_ESTABLISH_SETTLEMENT,
		"stage_title": "Establish a settlement",
		"stage_status": "completed" if completed_count == goals.size() else "active",
		"completed_requirement_count": completed_count,
		"requirement_count": goals.size(),
		"facts": facts,
		"goals": goals
	}
	return get_state()


func _build_goal(goal_id: String, title: String, satisfied: bool, progress: float, required: int, current: int) -> Dictionary:
	return {
		"id": community_id + ":" + STAGE_ESTABLISH_SETTLEMENT + ":" + goal_id,
		"goal_key": goal_id,
		"owner_type": "community",
		"owner_id": community_id,
		"stage_id": STAGE_ESTABLISH_SETTLEMENT,
		"title": title,
		"status": "completed" if satisfied else "active",
		"progress": clampf(progress, 0.0, 100.0),
		"required_quantity": required,
		"current_quantity": current,
		"source_system": "society_development"
	}


func get_state() -> Dictionary:
	return latest_state.duplicate(true)


func get_goals() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for goal in latest_state.get("goals", []):
		result.append((goal as Dictionary).duplicate(true))
	return result
