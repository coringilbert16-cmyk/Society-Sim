extends SceneTree


class FakeThermalWorld extends Node:
	var temperature_c := 0.0
	var heat_sources: Array[Dictionary] = []

	func get_ambient_temperature_c() -> float:
		return temperature_c

	func get_thermal_heat_sources() -> Array[Dictionary]:
		return heat_sources


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var selection_source: String = load("res://scripts/meeple_selection_controller.gd").get_source_code()
	var state_source: String = load("res://scripts/characters/character_state.gd").get_source_code()
	_check(state_source.contains("body_temperature_c") and not state_source.contains("ambient_temperature_c") and not state_source.contains("local_temperature_c"), "CharacterState stores only one Meeple temperature", failures)
	_check(selection_source.contains("Body temperature: %.2f °C") and selection_source.contains("Cold stress: %.1f / 100") and selection_source.contains("Heat stress: %.1f / 100"), "the Health tab displays one internal body temperature and both thermal stress values", failures)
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
	var vision_source: String = load("res://scripts/characters/vision.gd").get_source_code()
	var world_vision_source: String = load("res://scripts/world.gd").get_source_code()
	var interest_source: String = load("res://scripts/world_interest_controller.gd").get_source_code()
	_check(vision_source.contains("get_effective_vision_range()") and vision_source.contains("get_active_perceivable_objects_near"), "object perception uses light-adjusted vision distance", failures)
	_check(world_vision_source.contains("func get_effective_vision_range") and world_vision_source.contains("get_ambient_light_energy()") and world_vision_source.contains("source.get(\"energy\", 0.0)"), "ambient and local light determine effective vision", failures)
	_check(world_vision_source.contains("get_effective_vision_range(meeple.global_position"), "terrain vision outline uses effective range", failures)
	_check(interest_source.contains('vision.call("get_effective_vision_range")'), "terrain discovery uses effective vision distance", failures)
	_check(not renderer_source.contains("_update_tree_illumination(sources)"), "trees no longer receive Meeple-specific brightness overrides", failures)

	var fire_source := FileAccess.get_file_as_string("res://blender/campfire/campfire.gd")
	var torch_source := FileAccess.get_file_as_string("res://blender/torch.gd")
	_check(fire_source.contains("_light.omni_range = 10.0"), "campfires use a ten-metre omni-light radius", failures)
	_check(torch_source.contains("_light.omni_range = 3.0"), "torches use a three-metre omni-light radius", failures)
	var world_source: String = load("res://scripts/world.gd").get_source_code()
	_check(world_source.contains("\"heat_output_c\": 36.0") and world_source.contains("\"heat_output_c\": 14.0") and world_source.contains("func get_thermal_heat_sources()"), "lit campfires and torches expose heat using their existing light positions and radii", failures)

	var thermal_controller: Node = load("res://scripts/characters/meeple_thermal_controller.gd").new()
	var fire_sources: Array = [{"position": Vector3.ZERO, "range": 10.0, "heat_output_c": 30.0}]
	var fire_center_temperature := float(thermal_controller.call("get_local_temperature_c", 0.0, Vector3.ZERO, fire_sources))
	var fire_edge_temperature := float(thermal_controller.call("get_local_temperature_c", 0.0, Vector3(10.0, 0.0, 0.0), fire_sources))
	var fire_mid_temperature := float(thermal_controller.call("get_local_temperature_c", 0.0, Vector3(5.0, 0.0, 0.0), fire_sources))
	_check(is_equal_approx(fire_center_temperature, 24.0), "campfire warmth brings a nearby Meeple into the safe comfortable range", failures)
	_check(is_equal_approx(fire_edge_temperature, 0.0), "campfire warmth reaches zero at the ten-metre light radius", failures)
	_check(fire_mid_temperature > fire_edge_temperature and fire_mid_temperature < fire_center_temperature, "campfire warmth follows a smooth radial gradient", failures)
	_check(fire_center_temperature < 26.0, "fire warmth cannot reach the heat-stress threshold", failures)
	var torch_sources: Array = [{"position": Vector3.ZERO, "range": 3.0, "heat_output_c": 14.0}]
	var torch_center_temperature := float(thermal_controller.call("get_local_temperature_c", 0.0, Vector3.ZERO, torch_sources))
	var torch_edge_temperature := float(thermal_controller.call("get_local_temperature_c", 0.0, Vector3(3.0, 0.0, 0.0), torch_sources))
	_check(is_equal_approx(torch_center_temperature, 14.0) and is_equal_approx(torch_edge_temperature, 0.0), "torch warmth uses its three-metre radius and a smaller safe heat output", failures)
	var hot_ambient_temperature := float(thermal_controller.call("get_local_temperature_c", 35.0, Vector3.ZERO, fire_sources))
	_check(is_equal_approx(hot_ambient_temperature, 35.0), "fire warmth does not mask dangerous ambient heat", failures)
	thermal_controller.free()

	var thermal_world := FakeThermalWorld.new()
	thermal_world.heat_sources = [{"position": Vector3.ZERO, "range": 10.0, "heat_output_c": 36.0}]
	root.add_child(thermal_world)
	var thermal_meeple := Node3D.new()
	root.add_child(thermal_meeple)
	var thermal_state: CharacterState = load("res://scripts/characters/character_state.gd").new()
	var thermal_profile: CharacterProfile = load("res://scripts/characters/character_profile.gd").new()
	var live_controller: Node = load("res://scripts/characters/meeple_thermal_controller.gd").new()
	thermal_meeple.add_child(live_controller)
	live_controller.call("configure", thermal_world, thermal_state, thermal_profile)
	live_controller.call("_process", 10.0)
	_check(is_equal_approx(thermal_state.body_temperature_c, 37.0), "nearby campfire warmth prevents the Meeple internal temperature from drifting", failures)
	_check(is_equal_approx(thermal_state.cold_stress, 0.0) and is_equal_approx(thermal_state.heat_stress, 0.0), "a Meeple warmed by a fire neither accumulates cold nor heat stress", failures)
	_check(is_equal_approx(thermal_state.health, 100.0), "safe fire warmth causes no health damage", failures)
	thermal_meeple.position = Vector3(10.0, 0.0, 0.0)
	live_controller.call("_process", 10.0)
	_check(thermal_state.body_temperature_c < 37.0, "a Meeple outside the fire radius gradually loses internal body temperature", failures)
	thermal_world.temperature_c = 35.0
	thermal_meeple.position = Vector3.ZERO
	var body_temperature_before_heat := thermal_state.body_temperature_c
	live_controller.call("_process", 10.0)
	_check(thermal_state.body_temperature_c > body_temperature_before_heat, "ambient extreme heat gradually raises internal body temperature even beside a fire", failures)
	thermal_meeple.queue_free()
	thermal_world.queue_free()

	var meeple_source: String = load("res://scripts/meeple.gd").get_source_code()
	_check(meeple_source.contains("var needs_rest := CharacterState.should_rest_by_fire(character_state.fatigue, resting_by_fire)") and meeple_source.contains("if needs_rest:") and meeple_source.contains("warming_by_fire = true"), "warmth-only fire behavior is separate from lying down to recover fatigue", failures)
	_check(meeple_source.contains("if resting_by_fire or warming_by_fire:") and meeple_source.contains("warming_by_fire = false"), "Meeples leave the fire once both rest and warmth needs are satisfied", failures)
	var profile_source: String = load("res://scripts/characters/character_profile.gd").get_source_code()
	_check(profile_source.contains("fire_provides_heat") and profile_source.contains("fire_provides_light"), "all Meeples start with innate knowledge that fire provides heat and light", failures)
	var handheld_source := FileAccess.get_file_as_string("res://scripts/characters/meeple_handheld_item_controller.gd")
	_check(handheld_source.contains("func should_hold_torch") and handheld_source.contains("TORCH_EQUIP_DAYLIGHT_THRESHOLD") and handheld_source.contains("TORCH_STOW_DAYLIGHT_THRESHOLD"), "torch behavior uses separate dusk-equip and dawn-stow thresholds", failures)
	var handheld_controller: Node = load("res://scripts/characters/meeple_handheld_item_controller.gd").new()
	_check(not bool(handheld_controller.call("should_hold_torch", 0.9, false)), "bright daylight does not require carrying a torch", failures)
	_check(bool(handheld_controller.call("should_hold_torch", 0.54, false)), "Meeples equip a torch before sunset as daylight fades", failures)
	_check(bool(handheld_controller.call("should_hold_torch", 0.7, true)), "Meeples keep a torch equipped through twilight instead of stowing it early", failures)
	_check(not bool(handheld_controller.call("should_hold_torch", 0.8, true)), "Meeples stow the torch only after strong daylight returns", failures)
	handheld_controller.free()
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
