extends SceneTree

const CommunityManagerScript = preload("res://scripts/characters/community_manager.gd")

class TestMeeple extends Node3D:
	var character_profile: CharacterProfile

class TestFireVisual extends Node:
	var lit := true

class TestShelter extends Node3D:
	var output_id := "lean_to"

class TestWaterSource extends Node3D:
	func is_usable_by_meeples() -> bool:
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var world := Node3D.new()
	root.add_child(world)
	var manager := CommunityManagerScript.new()
	world.add_child(manager)
	manager.configure(world)

	var first := TestMeeple.new()
	first.character_profile = CharacterProfile.new()
	first.character_profile.character_id = "coordinator_a"
	first.add_to_group("meeple")
	world.add_child(first)
	var second := TestMeeple.new()
	second.character_profile = CharacterProfile.new()
	second.character_profile.character_id = "coordinator_b"
	second.position = Vector3(30.0, 0.0, 0.0)
	second.add_to_group("meeple")
	world.add_child(second)

	manager._reconcile_communities()
	var community_id := first.character_profile.community_id
	var coordinator_before: RefCounted = manager.get_community_coordinator(first.character_profile)
	var state: Dictionary = manager.get_society_state(first.character_profile)
	_check(not community_id.is_empty(), "community membership is established before development coordination", failures)
	_check(second.character_profile.community_id == community_id, "Meeples beyond the former radius join the same community", failures)
	_check(int(state.get("facts", {}).get("population", 0)) == 2, "coordinator population includes every Meeple regardless of distance", failures)

	# Separate the Meeples further and reconcile again. Their community and
	# coordinator must remain unchanged rather than being recreated.
	first.position = Vector3(-100.0, 0.0, 0.0)
	second.position = Vector3(100.0, 0.0, 0.0)
	manager._reconcile_communities()
	var coordinator_after: RefCounted = manager.get_community_coordinator(second.character_profile)
	state = manager.get_society_state(second.character_profile)
	_check(first.character_profile.community_id == community_id and second.character_profile.community_id == community_id, "movement never splits the default community", failures)
	_check(coordinator_after == coordinator_before, "coordinator instance persists when Meeples move apart", failures)
	_check(int(state.get("facts", {}).get("population", 0)) == 2, "population remains complete after distant movement", failures)
	_check(str(state.get("stage_id", "")) == "establish_settlement", "new community begins at Establish a Settlement", failures)
	_check((state.get("goals", []) as Array).size() == 3, "Stage 1 creates exactly three foundational goals", failures)
	_check(str(state.get("stage_status", "")) == "active", "unmet requirements keep Stage 1 active", failures)

	var fire := Node3D.new()
	fire.add_to_group("campfire")
	var visual := TestFireVisual.new()
	visual.name = "CampfireVisual"
	fire.add_child(visual)
	world.add_child(fire)
	var shelter := TestShelter.new()
	shelter.add_to_group("crafting_world_object")
	world.add_child(shelter)
	var water := TestWaterSource.new()
	water.add_to_group("water_source")
	water.set_meta("water_source_id", "stream_test")
	world.add_child(water)

	manager._reconcile_communities()
	state = manager.get_society_state(first.character_profile)
	_check(str(state.get("stage_status", "")) == "active", "one shelter is insufficient for a two-member community", failures)
	var goals: Array = state.get("goals", [])
	var fire_completed := false
	var water_completed := false
	for goal in goals:
		if str(goal.get("goal_key", "")) == "establish_fire":
			fire_completed = str(goal.get("status", "")) == "completed"
		if str(goal.get("goal_key", "")) == "establish_water_source":
			water_completed = str(goal.get("status", "")) == "completed"
	_check(fire_completed, "lit campfire satisfies the fire requirement", failures)
	_check(water_completed, "usable environmental water satisfies the water requirement", failures)

	var second_shelter := TestShelter.new()
	second_shelter.add_to_group("crafting_world_object")
	world.add_child(second_shelter)
	manager._reconcile_communities()
	state = manager.get_society_state(first.character_profile)
	_check(str(state.get("stage_status", "")) == "completed", "all three verified requirements complete Stage 1", failures)

	visual.lit = false
	manager._reconcile_communities()
	state = manager.get_society_state(first.character_profile)
	_check(str(state.get("stage_status", "")) == "active", "lost fire capability reopens the foundational requirement", failures)

	if failures.is_empty():
		print("COMMUNITY COORDINATOR FOUNDATION TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	world.free()
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

