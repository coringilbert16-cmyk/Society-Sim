extends Node
## Persistent bottom navigation and one contextual lower-left information panel.

const REFRESH_INTERVAL := 0.5
const POPUP_WIDTH := 410.0
const POPUP_HEIGHT := 300.0
const BAR_HEIGHT := 50.0

var world: Node3D
var selected_meeple: Node3D
var canvas: CanvasLayer
var popup: PanelContainer
var popup_title: Label
var popup_content: VBoxContainer
var tab_row: HBoxContainer
var tab_buttons: Dictionary = {}
var active_tab := "community"
var is_open := false
var refresh_clock := 0.0


func configure(world_node: Node3D) -> void:
	world = world_node


func _ready() -> void:
	canvas = CanvasLayer.new()
	canvas.name = "SocietyHudCanvas"
	canvas.layer = 30
	add_child(canvas)
	_build_popup()
	_build_bottom_bar()
	_rebuild_tabs()
	_update_popup()


func _process(delta: float) -> void:
	refresh_clock -= delta
	if refresh_clock > 0.0:
		return
	refresh_clock = REFRESH_INTERVAL
	if is_open:
		_update_popup()


func set_selected_meeple(meeple: Node3D) -> void:
	if meeple != null and not is_instance_valid(meeple):
		meeple = null
	selected_meeple = meeple
	if selected_meeple == null and active_tab != "community":
		active_tab = "community"
	_rebuild_tabs()
	if is_open:
		_update_popup()


func is_pointer_over_hud(screen_position: Vector2) -> bool:
	if popup != null and popup.visible and popup.get_global_rect().has_point(screen_position):
		return true
	var bar := canvas.get_node_or_null("HudTabBar") as Control if canvas != null else null
	return bar != null and bar.get_global_rect().has_point(screen_position)


func _build_popup() -> void:
	popup = PanelContainer.new()
	popup.name = "HudPopup"
	popup.custom_minimum_size = Vector2(POPUP_WIDTH, POPUP_HEIGHT)
	popup.anchor_left = 0.0
	popup.anchor_top = 1.0
	popup.anchor_right = 0.0
	popup.anchor_bottom = 1.0
	popup.offset_left = 16.0
	popup.offset_top = -POPUP_HEIGHT - BAR_HEIGHT - 14.0
	popup.offset_right = POPUP_WIDTH + 16.0
	popup.offset_bottom = -BAR_HEIGHT - 14.0
	popup.visible = false
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.115, 0.13, 0.97)))
	canvas.add_child(popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	popup.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	popup_title = Label.new()
	popup_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	popup_title.add_theme_font_size_override("font_size", 20)
	header.add_child(popup_title)
	var close_button := Button.new()
	close_button.text = "×"
	close_button.custom_minimum_size = Vector2(32.0, 28.0)
	close_button.pressed.connect(_toggle_popup)
	header.add_child(close_button)
	column.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	popup_content = VBoxContainer.new()
	popup_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	popup_content.add_theme_constant_override("separation", 7)
	scroll.add_child(popup_content)


func _build_bottom_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "HudTabBar"
	bar.anchor_left = 0.0
	bar.anchor_top = 1.0
	bar.anchor_right = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_top = -BAR_HEIGHT
	bar.offset_right = 0.0
	bar.offset_bottom = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.34, 0.36, 0.38, 0.98)))
	canvas.add_child(bar)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	bar.add_child(margin)
	tab_row = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	margin.add_child(tab_row)


func _make_panel_style(background: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = Color(0.55, 0.58, 0.61, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


func _rebuild_tabs() -> void:
	if tab_row == null:
		return
	for child in tab_row.get_children():
		child.queue_free()
	tab_buttons.clear()
	_add_tab("community", "Community Coordinator")
	if selected_meeple != null and is_instance_valid(selected_meeple):
		for definition in [
			["health", "Health"], ["needs", "Needs"], ["goals", "Goals"],
			["relationships", "Relations"], ["stats", "Bio"],
			["activity", "Activity"], ["inventory", "Inventory"], ["equipment", "Equipment"]
		]:
			_add_tab(str(definition[0]), str(definition[1]))


func _add_tab(tab_id: String, label_text: String) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0.0, 40.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(_select_tab.bind(tab_id))
	tab_row.add_child(button)
	tab_buttons[tab_id] = button


func _select_tab(tab_id: String) -> void:
	if not tab_buttons.has(tab_id):
		return
	if active_tab == tab_id and is_open:
		is_open = false
	else:
		active_tab = tab_id
		is_open = true
	popup.visible = is_open
	_update_popup()


func close_popup() -> void:
	is_open = false
	if popup != null:
		popup.visible = false


func _toggle_popup() -> void:
	close_popup()


func _update_popup() -> void:
	if popup == null or popup_content == null:
		return
	popup.visible = is_open
	for tab_id in tab_buttons:
		var button := tab_buttons[tab_id] as Button
		button.disabled = is_open and tab_id == active_tab
	for child in popup_content.get_children():
		child.queue_free()
	popup_title.text = _tab_title()
	match active_tab:
		"community": _build_community_content()
		"health": _build_health_content()
		"needs": _build_needs_content()
		"goals": _build_goals_content()
		"relationships": _build_relationships_content()
		"stats": _build_stats_content()
		"activity": _build_activity_content()
		"inventory": _build_inventory_content()
		"equipment": _build_equipment_content()


func _tab_title() -> String:
	match active_tab:
		"health": return "Meeple Health"
		"needs": return "Meeple Needs"
		"goals": return "Meeple Goals"
		"relationships": return "Relationships"
		"stats": return "Meeple Profile"
		"activity": return "Recent Activity"
		"inventory": return "Inventory"
		"equipment": return "Equipment"
		_: return "Community Coordinator"


func _get_meeples() -> Array:
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return []
	return world.get_tree().get_nodes_in_group("meeple")


func _get_selected_data() -> Dictionary:
	if selected_meeple == null or not is_instance_valid(selected_meeple):
		return {}
	var profile: Resource = selected_meeple.get("character_profile")
	var state: Resource = selected_meeple.get("character_state")
	if profile == null or state == null:
		return {}
	return {"profile": profile, "state": state}


func _build_community_content() -> void:
	var meeples := _get_meeples()
	if meeples.is_empty():
		_add_text("No community members are currently available.")
		return
	var profile: Resource = meeples[0].get("character_profile")
	if profile == null:
		_add_text("Community information is not available yet.")
		return
	var manager := world.get_node_or_null("CommunityManager")
	if manager == null or not manager.has_method("get_society_state"):
		_add_text("Community Coordinator is initializing.")
		return
	var state: Dictionary = manager.call("get_society_state", profile)
	if state.is_empty():
		_add_text("Community Coordinator is initializing.")
		return
	_add_text(str(state.get("stage_title", "Establish a settlement")), 17)
	_add_text("%s  ·  %d of %d requirements complete" % [
		"Complete" if str(state.get("stage_status", "")) == "completed" else "In progress",
		int(state.get("completed_requirement_count", 0)), int(state.get("requirement_count", 0))
	])
	var facts: Dictionary = state.get("facts", {})
	_add_text("Community population: %d" % int(facts.get("population", 0)))
	_add_text("Settlement requirements", 15)
	for goal in state.get("goals", []):
		if not goal is Dictionary:
			continue
		_add_text("%s — %s (%d / %d)" % [
			str(goal.get("title", "Requirement")),
			"Complete" if str(goal.get("status", "")) == "completed" else "In progress",
			int(goal.get("current_quantity", 0)), int(goal.get("required_quantity", 0))
		])
		var progress := ProgressBar.new()
		progress.custom_minimum_size.y = 9.0
		progress.show_percentage = false
		progress.value = float(goal.get("progress", 0.0))
		popup_content.add_child(progress)
		if str(goal.get("goal_key", "")) == "provide_shelter_for_every_member":
			var shelter_work: Dictionary = facts.get("shelter_work", {})
			_add_text("Shelters: %d / %d built · %d remaining" % [int(shelter_work.get("completed", goal.get("current_quantity", 0))), int(shelter_work.get("required", goal.get("required_quantity", 0))), int(shelter_work.get("remaining", 0))])
			_add_text("Construction work", 14)
			var assignments: Array = shelter_work.get("assignments", [])
			if assignments.is_empty():
				_add_text("No Meeples currently assigned to shelter construction.")
			else:
				for assignment in assignments:
					_add_text("%s — %s: %s" % [str(assignment.get("display_name", assignment.get("meeple_id", "Meeple"))), str(assignment.get("stage", "Working")), str(assignment.get("detail", ""))])
			var blockers: Array = shelter_work.get("blockers", [])
			if not blockers.is_empty():
				_add_text("Blockers: " + "; ".join(PackedStringArray(blockers)))


func _build_health_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var state: Resource = data.state
	var injuries: Array = state.get("injuries")
	var names := PackedStringArray()
	for injury in injuries:
		names.append(str(injury.get("name", injury.get("type", "Injury"))))
	_add_text("Health: %.1f / 100" % float(state.get("health")))
	_add_text("Body temperature: %.1f °C" % float(state.get("body_temperature_c")))
	_add_text("Exposure: %.1f  ·  Stress: %.1f" % [float(state.get("exposure")), float(state.get("stress"))])
	_add_text("Injuries: %s" % (", ".join(names) if not names.is_empty() else "None"))


func _build_needs_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var state: Resource = data.state
	_add_text("Hunger: %.1f / 100" % float(state.get("hunger")))
	_add_text("Thirst: %.1f / 100" % float(state.get("thirst")))
	_add_text("Fatigue: %.1f / 100" % float(state.get("fatigue")))
	_add_text("Sleep accumulated: %.1f / %.1f hours" % [float(state.get("sleep_hours_accumulated")), float(state.get("required_sleep_hours"))])
	_add_text("Time awake: %.1f hours" % float(state.get("waking_hours_since_sleep")))


func _build_goals_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var profile: Resource = data.profile
	var goals: Array = profile.get("unified_goals")
	if goals.is_empty(): goals = profile.get("aspirational_goals")
	if goals.is_empty(): goals = profile.get("long_term_goals")
	var visible := 0
	for goal in goals:
		if not goal is Dictionary or str(goal.get("status", "active")) in ["completed", "abandoned"]:
			continue
		_add_text(str(goal.get("title", goal.get("desired_outcome", goal.get("category", "Goal")))), 15)
		_add_text("%s  ·  %.0f%%" % [str(goal.get("status", "active")).capitalize(), float(goal.get("progress", 0.0))])
		visible += 1
		if visible >= 8: break
	if visible == 0: _add_text("No active personal goals.")


func _build_relationships_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var relationships: Dictionary = data.profile.get("relationships")
	if relationships.is_empty():
		_add_text("No relationships established yet.")
		return
	for other_id in relationships:
		var relation: Dictionary = relationships[other_id]
		_add_text("%s — %s" % [str(other_id), str(relation.get("relationship_stage", "acquaintance")).capitalize()])
		_add_text("Familiarity %.0f  ·  Affinity %+.1f  ·  Trust %+.1f" % [
			float(relation.get("familiarity", 0.0)), float(relation.get("affinity", 0.0)), float(relation.get("trust", 0.0))
		])


func _build_stats_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var traits: Dictionary = data.profile.get("innate_traits")
	for trait_id in ["strength", "endurance", "agility", "constitution", "speed"]:
		var value := float(traits.get(trait_id, 1.4 if trait_id == "speed" else 50.0))
		_add_text("%s: %s" % [trait_id.capitalize(), ("%.2f m/s" % value) if trait_id == "speed" else ("%.0f / 100" % value)])


func _build_activity_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var history: Array = data.profile.get("activity_history")
	if history.is_empty():
		_add_text("No recorded activities yet.")
		return
	for index in range(history.size() - 1, maxi(-1, history.size() - 13), -1):
		var entry: Dictionary = history[index]
		_add_text(str(entry.get("activity", "Activity")))
		var stamp := int(entry.get("recorded_at_unix", 0))
		if stamp > 0: _add_text(Time.get_datetime_string_from_unix_time(stamp, true))


func _build_inventory_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var inventory: Dictionary = data.profile.get("inventory")
	var ids: Array = inventory.keys()
	ids.sort()
	if ids.is_empty():
		_add_text("No items currently carried.")
		return
	for item_id in ids:
		var quantity := int(inventory[item_id])
		if quantity > 0: _add_text("%s: %d" % [str(item_id).replace("_", " ").capitalize(), quantity])


func _build_equipment_content() -> void:
	var data := _get_selected_data()
	if data.is_empty(): return
	var controller := selected_meeple.get("handheld_item_controller") as Node
	var held_items: Dictionary = controller.get("held_items") if controller != null else {}
	var left_item := "Empty"
	var right_item := "Empty"
	for item_id in held_items:
		var record: Dictionary = held_items[item_id]
		var hand := str(record.get("hand", ""))
		if hand in ["left", "both"]: left_item = str(item_id).replace("_", " ").capitalize()
		if hand in ["right", "both"]: right_item = str(item_id).replace("_", " ").capitalize()
	_add_text("Left hand: " + left_item)
	_add_text("Right hand: " + right_item)
	_add_text("Held items remain in inventory.")


func _add_text(message: String, font_size: int = 14) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font_size != 14: label.add_theme_font_size_override("font_size", font_size)
	popup_content.add_child(label)
