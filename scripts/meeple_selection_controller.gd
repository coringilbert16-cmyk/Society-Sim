extends Node

var world: Node3D
var world_camera: Camera3D
var selected_meeple: Node3D
var selection_beam: MeshInstance3D
var hud_layer: CanvasLayer
var hud_panel: PanelContainer
var hud_title: Label
var hud_content: Label
var camera_controller: Node
var society_hud: Node
var active_hud_tab: String = "health"

const TraitCatalogScript = preload("res://scripts/characters/trait_catalog.gd")
const PersonalityRadarChartScript = preload("res://scripts/ui/personality_radar_chart.gd")

var personality_chart: Control


func setup(world_node: Node3D, camera: Camera3D) -> void:
	world = world_node
	world_camera = camera
	camera_controller = world.get_node_or_null("WorldCameraController")
	society_hud = world.get_node_or_null("SocietyHud")
	_setup_selection_hud()
	hud_layer.visible = false


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_all_huds()
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if society_hud != null and society_hud.has_method("is_pointer_over_hud") and bool(society_hud.call("is_pointer_over_hud", mouse_button.position)):
				return
			if hud_layer == null or not hud_layer.visible or hud_panel == null or not hud_panel.get_global_rect().has_point(mouse_button.position):
				_select_meeple_at(mouse_button.position)

func _process(_delta: float) -> void:
	_update_selected_hud()

func _select_meeple_at(screen_position: Vector2) -> void:
	if world_camera == null:
		return
	# Each meeple owns a dedicated Area3D hit target. Raycasting against those
	# targets uses the same camera ray as the visible scene, independent of
	# projected screen-size estimates.
	var ray_origin := world_camera.project_ray_origin(screen_position)
	var ray_end := ray_origin + world_camera.project_ray_normal(screen_position) * 2000.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 2
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	var hit_object: Object = hit.get("collider")
	var meeple: Node3D
	if hit_object is Node:
		var node := hit_object as Node
		while node != null:
			if node.is_in_group("meeple"):
				meeple = node as Node3D
				break
			node = node.get_parent()
	_set_selected_meeple(meeple)

func _set_selected_meeple(meeple: Node3D) -> void:
	if selection_beam != null and is_instance_valid(selection_beam):
		selection_beam.queue_free()
	selection_beam = null
	selected_meeple = meeple
	if society_hud != null and is_instance_valid(society_hud):
		society_hud.call("set_selected_meeple", selected_meeple)
	if selected_meeple == null:
		hud_panel.visible = false
		if camera_controller != null and camera_controller.has_method("clear_follow_target"):
			camera_controller.call("clear_follow_target")
		return
	if camera_controller != null and camera_controller.has_method("follow_meeple"):
		camera_controller.call("follow_meeple", selected_meeple)
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.035
	beam_mesh.bottom_radius = 0.72
	beam_mesh.height = 18.0
	beam_mesh.radial_segments = 24
	selection_beam = MeshInstance3D.new()
	selection_beam.name = "SelectionLightBeam"
	selection_beam.mesh = beam_mesh
	selection_beam.position = Vector3(0.0, 9.0, 0.0)
	selection_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_material := StandardMaterial3D.new()
	beam_material.albedo_color = Color(1.0, 0.82, 0.28, 0.22)
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.emission_enabled = true
	beam_material.emission = Color(1.0, 0.72, 0.16)
	beam_material.emission_energy_multiplier = 0.7
	selection_beam.material_override = beam_material
	selected_meeple.add_child(selection_beam)
	hud_panel.visible = false

func _close_all_huds() -> void:
	if society_hud != null and society_hud.has_method("close_popup"):
		society_hud.call("close_popup")
	for hud in get_tree().get_nodes_in_group("hud_overlay"):
		if hud is CanvasLayer or hud is Control:
			hud.visible = false
	_set_selected_meeple(null)


func _setup_selection_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "MeepleHUD"
	hud_layer.add_to_group("hud_overlay")
	add_child(hud_layer)
	var root := Control.new()
	# Assign anchors/offsets directly. Preset helpers invert the canvas
	# transform internally and can encounter a singular transform during
	# early CanvasLayer setup with canvas_items stretch.
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 0.0
	root.offset_top = 0.0
	root.offset_right = 0.0
	root.offset_bottom = 0.0
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)
	hud_panel = PanelContainer.new()
	hud_panel.name = "MeepleInfoPanel"
	hud_panel.anchor_left = 1.0
	hud_panel.anchor_right = 1.0
	hud_panel.offset_left = -370.0
	hud_panel.offset_top = 18.0
	hud_panel.offset_right = -20.0
	hud_panel.offset_bottom = 518.0
	hud_panel.visible = false
	hud_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(hud_panel)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.085, 0.095, 0.96)
	panel_style.border_color = Color(0.55, 0.58, 0.62, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 14.0
	panel_style.content_margin_right = 14.0
	panel_style.content_margin_top = 12.0
	panel_style.content_margin_bottom = 12.0
	hud_panel.add_theme_stylebox_override("panel", panel_style)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	hud_panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	hud_title = Label.new()
	hud_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_title.add_theme_font_size_override("font_size", 20)
	header.add_child(hud_title)
	var close_button := Button.new()
	close_button.text = "×"
	close_button.custom_minimum_size = Vector2(32.0, 30.0)
	close_button.pressed.connect(_set_selected_meeple.bind(null))
	header.add_child(close_button)
	var tabs := GridContainer.new()
	tabs.columns = 4
	tabs.add_theme_constant_override("h_separation", 5)
	tabs.add_theme_constant_override("v_separation", 5)
	layout.add_child(tabs)
	var tab_names := PackedStringArray(["health", "needs", "goals", "relationships", "stats", "activity", "inventory", "equipment"])
	for tab_name in tab_names:
		var tab_button := Button.new()
		tab_button.text = {"health": "Health", "needs": "Needs", "goals": "Goals", "relationships": "Relations", "stats": "Bio", "activity": "Activity", "inventory": "Inventory", "equipment": "Equipment"}[tab_name]
		tab_button.add_theme_font_size_override("font_size", 12)
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.pressed.connect(_change_hud_tab.bind(tab_name))
		tabs.add_child(tab_button)
	layout.add_child(HSeparator.new())
	personality_chart = PersonalityRadarChartScript.new()
	personality_chart.visible = false
	layout.add_child(personality_chart)
	hud_content = Label.new()
	hud_content.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_content.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hud_content.add_theme_font_size_override("font_size", 15)
	layout.add_child(hud_content)

func _change_hud_tab(tab: String) -> void:
	active_hud_tab = tab
	_refresh_meeple_hud()

func _refresh_meeple_hud() -> void:
	if personality_chart != null:
		personality_chart.visible = active_hud_tab == "stats"
	if selected_meeple == null or not is_instance_valid(selected_meeple):
		hud_panel.visible = false
		return
	var profile: Resource = selected_meeple.get("character_profile")
	var state: Resource = selected_meeple.get("character_state")
	if profile == null or state == null:
		return
	hud_title.text = str(profile.get("display_name"))
	if active_hud_tab == "health":
		var injuries: Array = state.get("injuries")
		var injury_text := "None"
		if not injuries.is_empty():
			var injury_names := PackedStringArray()
			for injury in injuries:
				var injury_name: Variant = injury.get("name")
				if str(injury_name).is_empty():
					injury_name = injury.get("type")
				if str(injury_name).is_empty():
					injury_name = "Injury"
				injury_names.append(str(injury_name))
			injury_text = ", ".join(injury_names)
		var thermal_condition_value: Variant = state.get("thermal_condition")
		if thermal_condition_value == null:
			thermal_condition_value = "comfortable"
		var thermal_condition := str(thermal_condition_value)
		var thermal_label := thermal_condition.replace("_", " ").capitalize()
		var thermal_status := "Comfortable"
		if thermal_condition in ["slightly_cold", "cold", "very_cold", "hypothermic"]:
			thermal_status = "Cold — " + thermal_label
		elif thermal_condition in ["slightly_warm", "hot", "very_hot", "heatstroke"]:
			thermal_status = "Heat — " + thermal_label
		hud_content.text = "HEALTH\n%.1f / 100\n\nBody temperature: %.2f °C\nStatus: %s\nCold stress: %.1f / 100\nHeat stress: %.1f / 100\nExposure: %.1f / 100\nStress: %.1f / 100\n\nInjuries: %s" % [
			float(state.get("health")), float(state.get("body_temperature_c")), thermal_status,
			float(state.get("cold_stress")), float(state.get("heat_stress")),
			float(state.get("exposure")), float(state.get("stress")), injury_text
		]
	elif active_hud_tab == "needs":
		var fatigue := float(state.get("fatigue"))
		var hunger := float(state.get("hunger"))
		var thirst := float(state.get("thirst"))
		var waking_hours := float(state.get("waking_hours_since_sleep"))
		var sleep_hours := float(state.get("sleep_hours_accumulated"))
		var required_sleep := float(state.get("required_sleep_hours"))
		var sleep_floor := float(state.get("sleep_deprivation_fatigue_floor"))
		var sleeping := bool(selected_meeple.get("sleeping"))
		var resting_by_fire := bool(selected_meeple.get("resting_by_fire"))
		var decision_controller := selected_meeple.get("decision_controller") as Node
		var resting := resting_by_fire or (decision_controller != null and bool(decision_controller.get("resting")))
		var rest_status := "Awake and active"
		if sleeping:
			rest_status = "Sleeping"
		elif resting:
			rest_status = "Resting" + (" by a fire" if resting_by_fire else "")
		var sleep_status := "Requirement met" if bool(state.get("sleep_requirement_satisfied")) else ("Sleep required" if waking_hours >= 16.0 or sleep_floor > 0.0 or fatigue >= 80.0 else "Not yet due")
		var pad_status := "Deployed" if profile.call("is_item_equipped", "sleeping_pad") else "Not in use"
		hud_content.text = "NEEDS\n\nHUNGER\n%.1f / 100\n\nTHIRST\n%.1f / 100\n\nREST\nFatigue: %.1f / 100\nCurrent state: %s\nSleeping mat: %s\n\nSLEEP\n%s\nSleep accumulated: %.1f / %.1f hours\nTime awake: %.1f hours\nSleep-deprivation floor: %.1f" % [hunger, thirst, fatigue, rest_status, pad_status, sleep_status, sleep_hours, required_sleep, waking_hours, sleep_floor]
	elif active_hud_tab == "goals":
		var aspirational_goals: Array = profile.get("aspirational_goals")
		var lines := PackedStringArray(["LIFE GOALS", ""])
		var aspirational_count := 0
		for aspirational_variant in aspirational_goals:
			if not aspirational_variant is Dictionary:
				continue
			var aspirational: Dictionary = aspirational_variant
			if str(aspirational.get("status", "active")) != "active":
				continue
			aspirational_count += 1
			lines.append(str(aspirational.get("title", aspirational.get("id", "Goal"))))
			lines.append("Priority: %.0f / 100" % float(aspirational.get("priority", 0.0)))
			for objective_variant in aspirational.get("objectives", []):
				if not objective_variant is Dictionary:
					continue
				var objective: Dictionary = objective_variant
				var objective_status := str(objective.get("status", "pending"))
				if objective_status == "completed":
					continue
				var marker := "▶ " if objective_status == "active" else "• "
				lines.append("%s%s [%s]" % [marker, str(objective.get("title", objective.get("id", "Objective"))), objective_status])
				if bool(objective.get("collective", false)):
					lines.append("  Contributors: %d / %d" % [
						(objective.get("contributions", {}) as Dictionary).size(),
						int(objective.get("minimum_contributors", 2))
					])
			lines.append("")
		if aspirational_count == 0:
			lines.append("No persistent life goals yet.")
		lines.append("CURRENT OPPORTUNITY GOALS")
		var goals: Array = profile.get("long_term_goals")
		var active_count := 0
		for goal_variant in goals:
			if not goal_variant is Dictionary:
				continue
			var goal: Dictionary = goal_variant
			var status := str(goal.get("status", "potential"))
			if status in ["completed", "abandoned"]:
				continue
			active_count += 1
			var category := str(goal.get("category", goal.get("goal_type", "Goal"))).replace("_", " ").capitalize()
			var target := str(goal.get("target", goal.get("target_id", ""))).replace("_", " ")
			var progress := clampf(float(goal.get("progress", 0.0)), 0.0, 100.0)
			lines.append("%s" % category)
			if not target.is_empty():
				lines.append("Target: %s" % target.capitalize())
			lines.append("Status: %s    Progress: %.0f%%" % [status.capitalize(), progress])
			var motivation_source: Dictionary = goal.get("motivation_source", {})
			var motivation_labels := PackedStringArray()
			var drive_label := str(motivation_source.get("drive", ""))
			var interest_label := str(motivation_source.get("interest", ""))
			if not drive_label.is_empty():
				motivation_labels.append("Drive: " + drive_label.replace("_", " "))
			if not interest_label.is_empty():
				motivation_labels.append("Interest: " + interest_label.replace("_", " "))
			if not motivation_labels.is_empty():
				lines.append("Motivation: " + " / ".join(motivation_labels))
			var goal_reason := str(goal.get("goal_reason", ""))
			if not goal_reason.is_empty():
				lines.append("Opportunity: " + goal_reason.replace("capability:", "").replace("_", " ").capitalize())
			var stages: Array = goal.get("stages", [])
			if not stages.is_empty():
				var stage_index := clampi(int(goal.get("current_stage", 0)), 0, stages.size() - 1)
				var stage: Variant = stages[stage_index]
				if stage is Dictionary:
					lines.append("Current step: %s" % str(stage.get("label", stage.get("id", "In progress"))).replace("_", " ").capitalize())
			lines.append("")
		if active_count == 0:
			lines.append("No active goals yet.")
		var community_goals: Array = []
		var community_manager: Node = world.get("community_manager") as Node if world != null else null
		if community_manager != null and community_manager.has_method("get_community_goals"):
			community_goals = community_manager.call("get_community_goals", profile)
		if not community_goals.is_empty():
			lines.append("COMMUNITY OBJECTIVES")
			for community_goal_variant in community_goals:
				if not community_goal_variant is Dictionary:
					continue
				var community_goal: Dictionary = community_goal_variant
				var community_status := str(community_goal.get("status", "active"))
				if community_status == "completed":
					continue
				lines.append(str(community_goal.get("title", community_goal.get("id", "Community goal"))))
				lines.append("Progress: %.0f%%" % float(community_goal.get("progress", 0.0)))
				var contributions: Dictionary = community_goal.get("contributions", {})
				lines.append("Contributors: %d    Your contribution: %.1f" % [
					contributions.size(), float(contributions.get(str(profile.get("character_id")), 0.0))
				])
				lines.append("")
		hud_content.text = "\n".join(lines)
	elif active_hud_tab == "relationships":
		hud_content.text = _format_relationships_text(profile)
	elif active_hud_tab == "stats":
		var traits: Dictionary = profile.get("innate_traits")
		personality_chart.set_traits(traits)
		var lines := PackedStringArray(["PHYSICAL"])
		for trait_id in ["strength", "endurance", "agility", "constitution", "speed"]:
			var default_value: Variant = 50
			if trait_id == "speed":
				default_value = 1.4
			var value: Variant = traits.get(trait_id, default_value)
			if trait_id == "speed":
				lines.append("Speed: %.2f m/s" % float(value))
			else:
				lines.append("%s: %s / 100" % [trait_id.capitalize(), str(value)])
		hud_content.text = "\n".join(lines)
	elif active_hud_tab == "inventory":
		var inventory: Dictionary = profile.get("inventory")
		hud_content.text = _format_inventory_text(inventory)
	elif active_hud_tab == "equipment":
		hud_content.text = _format_equipment_text(selected_meeple, profile)
	else:
		var history: Array = profile.get("activity_history")
		var lines := PackedStringArray(["RECENT ACTIVITY"])
		if history.is_empty():
			lines.append("No recorded activities yet.")
		else:
			for index in range(history.size() - 1, maxi(-1, history.size() - 16), -1):
				var entry: Dictionary = history[index]
				lines.append("• " + str(entry.get("activity", "Activity")))
				var stamp := int(entry.get("recorded_at_unix", 0))
				if stamp > 0:
					lines.append("  " + Time.get_datetime_string_from_unix_time(stamp, true))
		hud_content.text = "\n".join(lines)

func _update_selected_hud() -> void:
	if selected_meeple != null and is_instance_valid(selected_meeple) and hud_panel.visible:
		_refresh_meeple_hud()



## Shows physical hand presentation without changing authoritative inventory.
## Two-handed items appear in both slots; quantities remain inventory counts.
func _format_equipment_text(meeple: Node3D, profile: Resource) -> String:
	var lines := PackedStringArray(["EQUIPMENT", ""])
	var inventory: Dictionary = profile.get("inventory")
	var controller := meeple.get("handheld_item_controller") as Node
	var held_items: Dictionary = {}
	if controller != null:
		held_items = controller.get("held_items")
	var left_item := ""
	var right_item := ""
	for item_id_variant in held_items:
		var item_id := str(item_id_variant)
		var record: Dictionary = held_items[item_id_variant]
		var hand := str(record.get("hand", ""))
		if hand == "left" or hand == "both":
			left_item = item_id
		if hand == "right" or hand == "both":
			right_item = item_id
	lines.append("LEFT HAND")
	lines.append(_format_equipped_item(left_item, inventory))
	lines.append("")
	lines.append("RIGHT HAND")
	lines.append(_format_equipped_item(right_item, inventory))
	lines.append("")
	lines.append("Items shown here remain in inventory.")
	return "\n".join(lines)


func _format_equipped_item(item_id: String, inventory: Dictionary) -> String:
	if item_id.is_empty():
		return "Empty"
	var display_name := item_id.replace("_", " ").capitalize()
	var quantity := int(inventory.get(item_id, 0))
	return "%s  (Inventory: %d)" % [display_name, quantity]


## Formats only items stored in the individual's inventory. Large world objects
## such as logs and rocks are not represented unless converted into materials.
func _format_inventory_text(inventory: Dictionary) -> String:
	var lines := PackedStringArray(["INVENTORY"])
	var material_ids: Array = inventory.keys()
	material_ids.sort()
	var item_count := 0
	for material_id_variant in material_ids:
		var material_id := str(material_id_variant)
		var quantity := int(inventory.get(material_id_variant, 0))
		if quantity <= 0:
			continue
		var display_name := material_id.replace("_", " ").capitalize()
		match material_id:
			"plant_fiber": display_name = "Plant Fiber"
			"berries": display_name = "Berries"
			"sticks": display_name = "Sticks"
			"wood": display_name = "Wood"
		lines.append("%s: %d" % [display_name, quantity])
		item_count += 1
	if item_count == 0:
		lines.append("No items currently carried.")
	return "\n".join(lines)


## Shows this Meeple's perspective on each established relationship.
## Relationship values are directional; they are not assumed to be reciprocal.
func _format_relationships_text(profile: Resource) -> String:
	var lines := PackedStringArray(["RELATIONSHIPS", ""])
	var relationships: Dictionary = profile.get("relationships")
	var community_id := str(profile.get("community_id"))
	if not community_id.is_empty():
		var attachment: Dictionary = profile.get("community_attachment")
		lines.append("COMMUNITY")
		lines.append(community_id.replace("_", " ").capitalize())
		lines.append("Attachment: %.0f / 100" % float(attachment.get(community_id, 0.0)))
		lines.append("")
	if relationships.is_empty():
		lines.append("No relationships established yet.")
		return "\n".join(lines)
	var entries: Array[Dictionary] = []
	for other_id_variant in relationships:
		var other_id := str(other_id_variant)
		var relationship: Dictionary = relationships[other_id_variant]
		var other_name := _get_meeple_display_name(other_id)
		entries.append({
			"id": other_id,
			"name": other_name,
			"relationship": relationship,
			"score": float(relationship.get("familiarity", 0.0)) * 0.5 + maxf(0.0, float(relationship.get("affinity", 0.0))) * 0.25 + maxf(0.0, float(relationship.get("trust", 0.0))) * 0.25
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) > float(b["score"])
		return str(a["name"]).naturalcasecmp_to(str(b["name"])) < 0
	)
	for entry in entries:
		var relationship: Dictionary = entry["relationship"]
		lines.append(str(entry["name"]))
		lines.append("  %s  •  %d interactions" % [str(relationship.get("relationship_stage", "stranger")).capitalize(), int(relationship.get("communication_count", 0))])
		lines.append("  Familiarity: %.0f   Affinity: %+.1f   Trust: %+.1f" % [float(relationship.get("familiarity", 0.0)), float(relationship.get("affinity", 0.0)), float(relationship.get("trust", 0.0))])
		lines.append("")
	return "\n".join(lines)


func _get_meeple_display_name(character_id: String) -> String:
	if world != null and world.is_inside_tree():
		for candidate in world.get_tree().get_nodes_in_group("meeple"):
			if not is_instance_valid(candidate):
				continue
			var other_profile: Resource = candidate.get("character_profile")
			if other_profile != null and str(other_profile.get("character_id")) == character_id:
				var display_name := str(other_profile.get("display_name"))
				return display_name if not display_name.is_empty() else character_id
	return character_id
