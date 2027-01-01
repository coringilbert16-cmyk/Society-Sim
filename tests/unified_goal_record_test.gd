extends SceneTree

const GoalRecordScript = preload("res://scripts/characters/goal_record.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "unified_goal_test"
	profile.community_id = "community_unified_goal_test"
	profile.long_term_goals = [{
		"id": "goal_opportunity_1", "key": "construction:shelter", "category": "construction",
		"title": "Improve shelter", "priority": 72.0, "progress": 25.0, "status": "active",
		"motivation_source": {"drive": "creativity", "interest": "construction"},
		"target": "shelter_1", "stages": ["gather", "build"], "created_at_unix": 100
	}]
	profile.aspirational_goals = [{
		"id": "comfort", "title": "Become comfortable", "priority": 80.0, "progress": 40.0,
		"status": "active", "objectives": [{"id": "make_bedding", "status": "completed"}],
		"created_at_unix": 200
	}]
	profile.community_goals = [{
		"id": "community_unified_goal_test:strengthen_community_bonds", "title": "Strengthen community bonds",
		"status": "active", "progress": 15.0, "contributions": {"meeple_a": 10.0, "meeple_b": 5.0},
		"minimum_contributors": 2, "created_at_unix": 300
	}]

	var imported := profile.migrate_legacy_goals(500)
	_check(imported == 3, "all three legacy goal stores migrate", failures)
	_check(profile.unified_goals.size() == 3, "canonical store contains each migrated goal once", failures)
	var opportunity := profile.get_unified_goal("goal_opportunity_1", GoalRecordScript.OWNER_INDIVIDUAL, profile.character_id)
	_check(opportunity.get("schema_version", 0) == GoalRecordScript.SCHEMA_VERSION, "migrated goal receives the canonical schema version", failures)
	_check(str(opportunity.get("desired_outcome", "")) == "Improve shelter", "goal title is preserved as its desired outcome", failures)
	_check(float(opportunity.get("progress", 0.0)) == 25.0, "existing progress is preserved", failures)
	_check(opportunity.get("target", "") == "shelter_1" and opportunity.get("stages", []).size() == 2, "opportunity target and stage data are retained", failures)
	var aspirational := profile.get_unified_goal("comfort", GoalRecordScript.OWNER_INDIVIDUAL, profile.character_id)
	_check(aspirational.get("objectives", []).size() == 1 and str(aspirational.objectives[0].get("status", "")) == "completed", "objective graph and completion state are preserved", failures)
	var collective_id := "community_unified_goal_test:strengthen_community_bonds"
	var collective := profile.get_unified_goal(collective_id, GoalRecordScript.OWNER_COMMUNITY, profile.community_id)
	_check(str(collective.get("owner_type", "")) == GoalRecordScript.OWNER_COMMUNITY, "collective goal retains community ownership", failures)
	_check(collective.get("contributions", {}).size() == 2, "collective contribution history is preserved", failures)
	_check(float(collective.get("progress", 0.0)) == 15.0, "collective progress is preserved", failures)
	_check(profile.migrate_legacy_goals(600) == 0, "migration is idempotent", failures)
	_check(profile.unified_goals.size() == 3, "repeated migration does not duplicate goals", failures)

	var copy := profile.get_unified_goals()
	copy[0]["progress"] = 99.0
	_check(float(profile.get_unified_goal(str(copy[0].get("id", ""))).get("progress", -1.0)) != 99.0, "goal reads return deep copies", failures)
	_check(not profile.upsert_unified_goal({"title": "Missing identifier"}), "invalid goal records are rejected", failures)
	var updated := opportunity.duplicate(true)
	updated["progress"] = 55.0
	_check(profile.upsert_unified_goal(updated), "canonical goal records can be updated", failures)
	_check(float(profile.get_unified_goal("goal_opportunity_1").get("progress", 0.0)) == 55.0, "canonical updates are retained", failures)

	if failures.is_empty():
		print("UNIFIED GOAL RECORD TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

