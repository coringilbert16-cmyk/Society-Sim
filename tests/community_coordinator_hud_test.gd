extends SceneTree

const SocietyHudScript = preload("res://scripts/society_hud.gd")

class TestMeeple extends Node3D:
	var character_profile: Resource
	var character_state: Resource

class FakeCommunityManager extends Node:
	var society_state: Dictionary = {}

	func get_society_state(_profile: Resource) -> Dictionary:
		return society_state.duplicate(true)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var world := Node3D.new()
	root.add_child(world)
	var hud := Node.new()
	hud.set_script(SocietyHudScript)
	hud.call("configure", world)
	world.add_child(hud)
	await process_frame

	_check(hud.tab_buttons.has("community"), "Community Coordinator tab is always present", failures)
	_check(hud.tab_buttons.size() == 1, "unselected state shows only the permanent community tab", failures)
	hud.call("_select_tab", "community")
	_check(bool(hud.get("is_open")), "selecting the community tab opens the contextual popup", failures)
	_check(str(hud.get("popup_title").text) == "Community Coordinator", "community tab opens the coordinator panel", failures)

	var meeple := TestMeeple.new()
	meeple.character_profile = Resource.new()
	meeple.character_state = Resource.new()
	meeple.add_to_group("meeple")
	world.add_child(meeple)
	var community_manager := FakeCommunityManager.new()
	community_manager.name = "CommunityManager"
	community_manager.society_state = {"stage_title": "Establish a settlement", "stage_status": "active", "completed_requirement_count": 1, "requirement_count": 3, "facts": {"population": 2, "shelter_work": {"required": 2, "completed": 0, "remaining": 2, "assignments": [{"display_name": "Meeple 01", "stage": "Gathering", "detail": "Collecting sticks for the shelter"}], "blockers": ["No available source for plant fiber"]}}, "goals": [{"goal_key": "provide_shelter_for_every_member", "title": "Provide shelter", "status": "active", "current_quantity": 0, "required_quantity": 2, "progress": 0.0}]}
	world.add_child(community_manager)
	hud.call("set_selected_meeple", meeple)
	_check(hud.tab_buttons.size() == 9, "selecting a Meeple adds its eight contextual tabs to the same bar", failures)
	_check(hud.tab_buttons.has("health") and hud.tab_buttons.has("goals") and hud.tab_buttons.has("relationships"), "individual tabs expose health, goals, and relationships", failures)

	hud.call("_select_tab", "community")
	hud.call("_build_community_content")
	var shelter_count_visible := false
	var assignment_visible := false
	var blocker_visible := false
	for child in hud.popup_content.get_children():
		if child is Label:
			var line := (child as Label).text
			shelter_count_visible = shelter_count_visible or line.contains("Shelters: 0 / 2 built")
			assignment_visible = assignment_visible or line.contains("Meeple 01 — Gathering")
			blocker_visible = blocker_visible or line.contains("No available source for plant fiber")
	_check(shelter_count_visible, "coordinator HUD shows shelter count and remaining requirement", failures)
	_check(assignment_visible, "coordinator HUD identifies individual shelter contributors and work stage", failures)
	_check(blocker_visible, "coordinator HUD displays shelter construction blockers", failures)
	hud.call("_select_tab", "needs")
	_check(str(hud.get("popup_title").text) == "Meeple Needs", "individual tab replaces the existing popup content", failures)
	hud.call("set_selected_meeple", null)
	_check(hud.tab_buttons.size() == 1, "clearing selection removes individual tabs", failures)
	_check(str(hud.get("active_tab")) == "community", "clearing selection returns the panel context to community", failures)

	if failures.is_empty():
		print("COMMUNITY COORDINATOR HUD TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	world.free()
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

