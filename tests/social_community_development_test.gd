extends SceneTree

const Social = preload("res://scripts/characters/social_development.gd")
const CommunityManager = preload("res://scripts/characters/community_manager.gd")
const MeepleScript = preload("res://scripts/meeple.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var first := CharacterProfile.new()
	first.character_id = "meeple_01"
	var second := CharacterProfile.new()
	second.character_id = "meeple_02"
	Social.record_communication(first, second, "social.greeting", 1000)
	Social.record_communication(second, first, "social.greeting", 1000)
	_check(int(first.relationships["meeple_02"]["communication_count"]) == 1, "communication is recorded for the sender", failures)
	_check(int(second.relationships["meeple_01"]["communication_count"]) == 1, "communication is recorded for the recipient", failures)
	_check(str(first.relationships["meeple_02"]["relationship_stage"]) == "stranger", "one greeting does not create an instant friendship", failures)
	for index in range(30):
		Social.record_communication(first, second, "request.help", 1001 + index)
	_check(float(first.relationships["meeple_02"]["trust"]) > 0.0, "helpful interactions build trust", failures)
	_check(str(first.relationships["meeple_02"]["relationship_stage"]) in ["acquaintance", "friend"], "repeated contact develops relationship stage", failures)

	var world := Node3D.new()
	root.add_child(world)
	var manager := CommunityManager.new()
	manager.name = "CommunityManager"
	world.add_child(manager)
	manager.configure(world)
	var first_meeple: Variant = MeepleScript.new()
	var second_meeple: Variant = MeepleScript.new()
	first_meeple.set_process(false)
	second_meeple.set_process(false)
	first_meeple.character_profile = first
	second_meeple.character_profile = second
	first_meeple.position = Vector3.ZERO
	second_meeple.position = Vector3(3.0, 0.0, 0.0)
	first_meeple.add_to_group("meeple")
	second_meeple.add_to_group("meeple")
	world.add_child(first_meeple)
	world.add_child(second_meeple)
	manager.call("_reconcile_communities")
	_check(not first.community_id.is_empty() and first.community_id == second.community_id, "nearby Meeples form a shared community", failures)
	_check(manager.get_community_goals(first).size() >= 2, "communities receive canonical collective objectives", failures)
	_check(first.community_goals.is_empty() and second.community_goals.is_empty(), "collective objectives are no longer mirrored onto every member profile", failures)
	_check(manager.record_contribution(first, CommunityManager.GOAL_BONDING, 100.0), "one member can contribute to a collective objective", failures)
	var partial_community := manager.get_community_for_profile(first)
	var partial_goals: Array = partial_community.get("collective_goals", [])
	_check(not partial_goals.is_empty() and str(partial_goals[0].get("status", "")) == "active", "one individual cannot complete a collective objective alone", failures)
	_check(manager.record_contribution(second, CommunityManager.GOAL_BONDING, 1.0), "another member can contribute to the same objective", failures)
	var community := manager.get_community_for_profile(first)
	var goals: Array = community.get("collective_goals", [])
	_check(not goals.is_empty() and str(goals[0].get("status", "")) == "completed", "collective objective completes from multiple contributions", failures)
	world.remove_child(manager)
	manager.free()
	var restored_manager := CommunityManager.new()
	world.add_child(restored_manager)
	restored_manager.configure(world)
	restored_manager.call("_reconcile_communities")
	var restored_community := restored_manager.get_community_for_profile(first)
	var restored_goals: Array = restored_community.get("collective_goals", [])
	_check(not restored_goals.is_empty() and str(restored_goals[0].get("status", "")) == "completed", "collective progress is rehydrated from the canonical custodian profile", failures)
	world.free()

	if failures.is_empty():
		print("SOCIAL COMMUNITY DEVELOPMENT TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

