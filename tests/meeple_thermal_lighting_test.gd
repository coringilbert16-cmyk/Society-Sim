extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var selection_source: String = load("res://scripts/meeple_selection_controller.gd").get_source_code()
	_check(selection_source.contains("Temperature: %.1f °C") and selection_source.contains("Cold stress: %.1f / 100") and selection_source.contains("Heat stress: %.1f / 100"), "the Health tab exposes ambient temperature and both thermal stress values", failures)
	_check(selection_source.contains("thermal_label") and selection_source.contains("thermal_condition in ["), "thermal conditions are formatted from the live CharacterState condition", failures)

	var visual_source: String = load("res://scripts/characters/meeple_visual_factory.gd").get_source_code()
	_check(not visual_source.contains("_force_visual_hierarchy_unshaded(visual)"), "Meeple models use shared world lighting instead of personal full-bright illumination", failures)

	var renderer_source: String = load("res://scripts/world_hex_terrain_renderer.gd").get_source_code()
	_check(renderer_source.contains("vision_outline") and renderer_source.contains("abs(distance_to_meeple - vision_range)"), "the original vision cone receives a white perimeter outline", failures)
	_check(renderer_source.contains("render_mode unshaded, cull_disabled;") and renderer_source.contains("uniform float ambient_energy") and renderer_source.contains("uniform float sun_energy") and renderer_source.contains("float direct_sun = max(dot(normalize(world_normal), normalize(sun_direction)), 0.0) * sun_energy"), "terrain explicitly applies ambient and directional daylight", failures)
	_check(not renderer_source.contains("ambient_brightness") and not renderer_source.contains("MEEPLE_LIGHT_RADIUS") and not renderer_source.contains("vision_brightness"), "terrain has no duplicate manual brightness or Meeple halo lighting", failures)
	_check(renderer_source.contains("world_position.xz - meeple_positions[i].xy") and renderer_source.contains("meeple_positions[meeple_count] = Vector4(source_position.x, source_position.z"), "vision outline reads the configured Meeple vision position", failures)
	_check(renderer_source.contains("local_light_positions") and renderer_source.contains("smoothstep(0.0, 1.0, normalized_distance)"), "terrain local lights use a smooth spherical falloff", failures)
	_check(renderer_source.contains("ALBEDO = vision_outline ? vec3(1.0)"), "vision boundaries render white without changing the illuminated interior", failures)
	_check(not renderer_source.contains("_update_tree_illumination(sources)"), "trees no longer receive Meeple-specific brightness overrides", failures)

	var fire_source := FileAccess.get_file_as_string("res://blender/campfire/campfire.gd")
	var torch_source := FileAccess.get_file_as_string("res://blender/torch.gd")
	_check(fire_source.contains("_light.omni_range = 10.0"), "campfires use a ten-metre omni-light radius", failures)
	_check(torch_source.contains("_light.omni_range = 3.0"), "torches use a three-metre omni-light radius", failures)
	var handheld_source := FileAccess.get_file_as_string("res://scripts/characters/meeple_handheld_item_controller.gd")
	_check(handheld_source.contains("add_to_group(\"torch_light_source\")") and handheld_source.contains("light.omni_range = 3.0"), "carried torches register a three-metre flame light with the world", failures)

	if failures.is_empty():
		print("MEEPLE_THERMAL_LIGHTING_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
