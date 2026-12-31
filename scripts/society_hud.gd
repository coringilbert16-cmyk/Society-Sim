extends Node
## Bottom-edge HUD navigation with a compact lower-left contextual popup.

const REFRESH_INTERVAL := 0.5
const PANEL_WIDTH := 360.0
const PANEL_HEIGHT := 300.0

var world: Node
var canvas: CanvasLayer
var popup: PanelContainer
var popup_content: VBoxContainer
var tab_buttons: Dictionary = {}
var selected_tab := "goals"
var refresh_clock := 0.0
var is_open := true


func configure(world_node: Node) -> void:
	world = world_node


func _ready() -> void:
	canvas = CanvasLayer.new()
	canvas.name = "SocietyHudCanvas"
	canvas.layer = 30
	add_child(canvas)
	_build_popup()
	_build_bottom_tabs()
	_update_popup()


func _process(delta: float) -> void:
	refresh_clock -= delta
	if refresh_clock > 0.0:
		return
	refresh_clock = REFRESH_INTERVAL
	if is_open:
		_update_popup()


func _build_popup() -> void:
	popup = PanelContainer.new()
	popup.name = "HudPopup"
	popup.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	popup.anchor_left = 0.0
	popup.anchor_top = 1.0
	popup.anchor_right = 0.0
	popup.anchor_bottom = 1.0
	popup.offset_left = 16.0
	popup.offset_top = -PANEL_HEIGHT - 62.0
	popup.offset_right = PANEL_WIDTH + 16.0
	popup.offset_bottom = -62.0
	canvas.add_child(popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	popup.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	popup_content = VBoxContainer.new()
	popup_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	popup_content.add_theme_constant_override("separation", 8)
	scroll.add_child(popup_content)


func _build_bottom_tabs() -> void:
	var bar := PanelContainer.new()
	bar.name = "HudTabBar"
	bar.anchor_left = 0.0
	bar.anchor_top = 1.0
	bar.anchor_right = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_top = -48.0
	bar.offset_right = 0.0
	bar.offset_bottom = 0.0
	canvas.add_child(bar)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)
	var tabs := [
		{"id": "overview", "label": "Overview"},
		{"id": "goals", "label": "Goals"},
		{"id": "needs", "label": "Needs"},
		{"id": "inventory", "label": "Inventory"}
	]
	for tab in tabs:
		var button := Button.new()
		button.text = str(tab["label"])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 42.0
		button.pressed.connect(_select_tab.bind(str(tab["id"])))
		row.add_child(button)
		tab_buttons[str(tab["id"])] = button


func _select_tab(tab_id: String) -> void:
	if selected_tab == tab_id:
		is_open = not is_open
	else:
		selected_tab = tab_id
		is_open = true
	popup.visible = is_open
	_update_popup()


func _update_popup() -> void:
	if popup == null or popup_content == null:
		return
	popup.visible = is_open
	for tab_id in tab_buttons:
		var button := tab_buttons[tab_id] as Button
		button.disabled = is_open and tab_id == selected_tab
	for child in popup_content.get_children():
		child.queue_free()
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 20)
	title.text = _tab_title()
	popup_content.add_child(title)
	var divider := HSeparator.new()
	popup_content.add_child(divider)
	match selected_tab:
		"goals":
			_build_goals_content()
		"overview":
			_build_overview_content()
		"needs":
			_build_needs_content()
		"inventory":
			_build_inventory_content()


func _tab_title() -> String:
	match selected_tab:
		"goals": return "Personal Goals"
		"needs": return "Needs"
		"inventory": return "Inventory"
		_: return "Society Overview"


func _get_meeples() -> Array:
	if world == null or not is_instance_valid(world) or world.get_tree() == null:
		return []
	return world.get_tree().get_nodes_in_group("meeple")


func _build_goals_content() -> void:
	var meeples := _get_meeples()
	if meeples.is_empty():
		_add_message("No Meeples are currently available.")
		return
	for meeple in meeples:
		if not is_instance_valid(meeple):
			continue
		var profile: Variant = meeple.get("character_profile")
		if profile == null:
			continue
		var name := str(profile.get("display_name"))
		if name.is_empty():
			name = str(profile.get("character_id"))
		var header := Label.new()
		header.text = name
		header.add_theme_font_size_override("font_size", 16)
		popup_content.add_child(header)
		var goals: Array = profile.get("long_term_goals")
		var visible_count := 0
		for goal in goals:
			if not goal is Dictionary:
				continue
			var status := str(goal.get("status", "potential"))
			if status in ["completed", "abandoned"]:
				continue
			var label := Label.new()
			label.text = "%s  ·  %s  ·  %.0f%%" % [
				str(goal.get("category", "Goal")).capitalize(),
				status.capitalize(),
				float(goal.get("progress", 0.0))
			]
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			popup_content.add_child(label)
			var progress := ProgressBar.new()
			progress.custom_minimum_size.y = 8.0
			progress.show_percentage = false
			progress.value = float(goal.get("progress", 0.0))
			popup_content.add_child(progress)
			visible_count += 1
			if visible_count >= 3:
				break
		if visible_count == 0:
			_add_message("No active goals yet.")
		if popup_content.get_child_count() > 15:
			break


func _build_overview_content() -> void:
	var meeples := _get_meeples()
	_add_message("Meeples: %d" % meeples.size())
	if world != null and world.has_method("get_world_clock_diagnostics"):
		var data: Dictionary = world.call("get_world_clock_diagnostics")
		_add_message("Day %s  ·  %s" % [str(data.get("day", "?")), str(data.get("time", "--:--"))])
		_add_message("Ambient temperature: %.1f °C" % float(data.get("ambient_temperature_c", 0.0)))


func _build_needs_content() -> void:
	var meeples := _get_meeples()
	if meeples.is_empty():
		_add_message("No Meeples are currently available.")
		return
	for meeple in meeples:
		if not is_instance_valid(meeple):
			continue
		var state: Variant = meeple.get("character_state")
		if state == null:
			continue
		var name := str(meeple.get("name"))
		_add_message("%s  ·  Fatigue %.0f  Hunger %.0f  Thirst %.0f" % [
			name, float(state.get("fatigue")), float(state.get("hunger")), float(state.get("thirst"))
		])


func _build_inventory_content() -> void:
	var meeples := _get_meeples()
	if meeples.is_empty():
		_add_message("No Meeples are currently available.")
		return
	for meeple in meeples:
		if not is_instance_valid(meeple):
			continue
		var profile: Variant = meeple.get("character_profile")
		if profile == null:
			continue
		var inventory: Dictionary = profile.get("inventory")
		var parts: PackedStringArray = []
		for item_id in inventory:
			parts.append("%s ×%d" % [str(item_id).replace("_", " "), int(inventory[item_id])])
		_add_message("%s: %s" % [str(meeple.name), ", ".join(parts) if not parts.is_empty() else "Empty"])


func _add_message(message: String) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	popup_content.add_child(label)
