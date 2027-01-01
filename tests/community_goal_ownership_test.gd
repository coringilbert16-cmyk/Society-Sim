extends SceneTree

const CommunityManagerScript = preload("res://scripts/characters/community_manager.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const GoalRecordScript = preload("res://scripts/characters/goal_record.gd")

class TestMeeple extends Node3D:
	var character_profile: CharacterProfile


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var test_world := Node3D.new()
	root.add_child(test_world)
	var manager := CommunityManagerScript.new()
	test_world.add_child(manager)
	manager.configure(test_world)

	var profile_a: CharacterProfile = ProfileScript.new()
	profile_a.character_id = "meeple_a"
	profile_a.community_goals = [{
		"id": "community_meeple_a:strengthen_community_bonds",
		"title": "Strengthen community bonds",
		"status": "active",
		"progress": 20.0,
		"contributions": {"meeple_a": 10.0}
	}]
	var profile_b: CharacterProfile = ProfileScript.new()
	profile_b.character_id = "meeple_b"
	profile_b.community_goals = [{
		"id": "community_meeple_a:strengthen_community_bonds",
		"title": "Strengthen community bonds",
		"status": "active",
		"progress": 30.0,
		"contributions": {"meeple_b": 15.0}
	}]

	var meeple_a := TestMeeple.new()
	meeple_a.character_profile = profile_a
	meeple_a.add_to_group("meeple")
	test_world.add_child(meeple_a)
	var meeple_b := TestMeeple.new()
	meeple_b.character_profile = profile_b
	meeple_b.position = Vector3(2.0, 0.0, 0.0)
	meeple_b.add_to_group("meeple")
	test_world.add_child(meeple_b)

	manager._reconcile_communities()
	var community_id := profile_a.community_id
	_check(community_id == "community_meeple_a" and profile_b.community_id == community_id, "nearby Meeples form the expected stable community", failures)

	var custodian_goals: Array[Dictionary] = []
	for goal in profile_a.unified_goals:
		if str(goal.get("owner_type", "")) == GoalRecordScript.OWNER_COMMUNITY:
			custodian_goals.append(goal)
	var secondary_goal_count := 0
	for goal in profile_b.unified_goals:
		if str(goal.get("owner_type", "")) == GoalRecordScript.OWNER_COMMUNITY:
			secondary_goal_count += 1
	_check(custodian_goals.size() == 2, "community goals are stored once in the custodian's unified goal records", failures)
	_check(secondary_goal_count == 0, "non-custodian profiles do not retain mirrored community goals", failures)
	_check(profile_a.community_goals.is_empty() and profile_b.community_goals.is_empty(), "legacy per-member community goal arrays are cleared after migration", failures)

	var bonding_goal: Dictionary = {}
	for goal in manager.get_community_goals(profile_b):
		if str(goal.get("id", "")) == community_id + ":strengthen_community_bonds":
			bonding_goal = goal
	_check(str(bonding_goal.get("owner_type", "")) == GoalRecordScript.OWNER_COMMUNITY, "community manager exposes the shared canonical goal type", failures)
	_check(float(bonding_goal.get("progress", 0.0)) == 30.0, "migration retains the highest previously saved progress", failures)
	_check(bonding_goal.get("contributions", {}).size() == 2, "migration merges contributor records from member profiles", failures)

	_check(manager.record_contribution(profile_a, "strengthen_community_bonds", 10.0), "community contributions update the authoritative goal", failures)
	var updated_goal: Dictionary = profile_a.get_unified_goal(
		community_id + ":strengthen_community_bonds",
		GoalRecordScript.OWNER_COMMUNITY,
		community_id
	)
	_check(float(updated_goal.get("progress", 0.0)) == 35.0, "updated collective progress persists to the single canonical record", failures)

	if failures.is_empty():
		print("COMMUNITY GOAL OWNERSHIP TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

