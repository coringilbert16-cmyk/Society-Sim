extends SceneTree

const SocietyHudScript = preload("res://scripts/society_hud.gd")

class TestMeeple extends Node3D:
	var character_profile: Resource
	var character_state: Resource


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
	hud.call("set_selected_meeple", meeple)
	_check(hud.tab_buttons.size() == 9, "selecting a Meeple adds its eight contextual tabs to the same bar", failures)
	_check(hud.tab_buttons.has("health") and hud.tab_buttons.has("goals") and hud.tab_buttons.has("relationships"), "individual tabs expose health, goals, and relationships", failures)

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

