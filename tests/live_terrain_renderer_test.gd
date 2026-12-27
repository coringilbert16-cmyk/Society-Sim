extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := MAIN_SCENE.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var diagnostic_overlay := world.get_node_or_null("WorldRuntimeDiagnosticOverlay")
	if diagnostic_overlay == null:
		_fail("The world did not create its dedicated runtime diagnostics component.")
		return
	var diagnostic_label := diagnostic_overlay.get_node_or_null("RuntimeDiagnosticOverlay/RuntimeDiagnosticText") as Label
	if diagnostic_label == null:
		_fail("The dedicated runtime diagnostics component did not create its label.")
		return

	var meeples := get_nodes_in_group("meeple")
	if meeples.size() != 5:
		_fail("Expected 5 Meeples in the live main scene; found %d." % meeples.size())
		return

	var camera := world.get("world_camera") as Camera3D
	if camera == null or not is_instance_valid(camera) or not camera.current:
		_fail("The live world has no active shared camera.")
		return
	if camera.global_position.distance_to(Vector3(0.0, 78.0, 105.0)) > 0.001:
		_fail("The shared camera is not at its elevated rig position; it may be below the terrain.")
		return
	var expected_view_direction := (Vector3(0.0, 12.0, 0.0) - camera.global_position).normalized()
	var actual_view_direction := -camera.global_basis.z
	if actual_view_direction.dot(expected_view_direction) < 0.999:
		_fail("The shared camera is not aimed from its elevated position toward the world target.")
		return
	var any_meeple_in_frustum := false

	for meeple_variant in meeples:
		var meeple := meeple_variant as Node3D
		if meeple == null or not is_instance_valid(meeple):
			_fail("The live Meeple group contains an invalid or non-3D node.")
			return
		var visual := meeple.get("meeple_visual") as Node3D
		if visual == null or not is_instance_valid(visual):
			_fail("%s has no instantiated visual model." % meeple.name)
			return
		var model_diagnostics: Dictionary = meeple.call("get_model_diagnostics")
		if str(model_diagnostics.get("source", "")) != "blender_glb":
			_fail("%s is using %s instead of the committed Blender GLB." % [
				meeple.name,
				str(model_diagnostics.get("source", "unknown"))
			])
			return
		if int(model_diagnostics.get("mesh_count", 0)) < 1:
			_fail("%s loaded the Blender GLB without renderable mesh geometry." % meeple.name)
			return
		if not visual.is_visible_in_tree():
			_fail("%s Blender visual root is not visible in the live scene tree." % meeple.name)
			return
		var mesh_nodes := visual.find_children("*", "MeshInstance3D", true, false)
		var visible_mesh_count := 0
		for mesh_variant in mesh_nodes:
			var mesh_node := mesh_variant as MeshInstance3D
			if mesh_node != null and mesh_node.mesh != null and mesh_node.is_visible_in_tree():
				visible_mesh_count += 1
		if visible_mesh_count == 0:
			_fail("%s has no visible rendered mesh; model import/fallback failed." % meeple.name)
			return
		var world_bounds_center: Vector3 = model_diagnostics.get("world_bounds_center", Vector3.ZERO)
		var world_bounds_size: Vector3 = model_diagnostics.get("world_bounds_size", Vector3.ZERO)
		if not bool(model_diagnostics.get("has_world_bounds", false)) or world_bounds_size.length_squared() <= 0.0001:
			_fail("%s GLB meshes have no non-zero world-space bounds." % meeple.name)
			return
		if world_bounds_size.y < 0.4 or world_bounds_size.y > 3.5:
			_fail("%s GLB geometry has implausible world-space height %.3f m." % [meeple.name, world_bounds_size.y])
			return
		var horizontal_offset := Vector2(world_bounds_center.x - meeple.global_position.x, world_bounds_center.z - meeple.global_position.z).length()
		if horizontal_offset > 2.5:
			_fail("%s GLB geometry is displaced %.2f m from its Meeple root." % [meeple.name, horizontal_offset])
			return
		if camera.is_position_in_frustum(world_bounds_center):
			any_meeple_in_frustum = true
		if not any_meeple_in_frustum:
			# Continue checking the remaining Meeples before deciding the camera sees none.
			pass
		var vision := meeple.get("vision") as Node3D
		if vision == null or not is_instance_valid(vision):
			_fail("%s has no valid Vision component." % meeple.name)
			return
		if not vision.is_inside_tree():
			_fail("%s Vision component is not inside the live scene tree." % meeple.name)
			return

	if not any_meeple_in_frustum:
		_fail("The active shared camera's frustum does not contain any live Meeple.")
		return

	if world.get("terrain_renderer") == null:
		_fail("The live world did not create its terrain renderer.")
		return
	var renderer := world.get("terrain_renderer") as Node3D
	var material := renderer.get("terrain_material") as ShaderMaterial
	if material == null:
		_fail("The live terrain renderer did not create its shared shader material.")
		return

	var sources: Array[Dictionary] = world.call("get_terrain_illumination_sources")
	if sources.size() != meeples.size():
		_fail("World bridge returned %d illumination sources for %d live Meeples." % [sources.size(), meeples.size()])
		return

	renderer.call("_update_illumination")
	var shader_count := int(material.get_shader_parameter("meeple_count"))
	if shader_count != meeples.size():
		_fail("Terrain shader received %d Meeple sources; expected %d." % [shader_count, meeples.size()])
		return

	var shader_positions: PackedVector4Array = material.get_shader_parameter("meeple_positions")
	var shader_vision: PackedVector4Array = material.get_shader_parameter("meeple_vision")
	if shader_positions.size() < meeples.size() or shader_vision.size() < meeples.size():
		_fail("Terrain shader illumination arrays are smaller than the live Meeple count.")
		return

	for i in range(meeples.size()):
		var meeple := meeples[i] as Node3D
		var vision := meeple.get("vision") as Node3D
		var source: Dictionary = sources[i]
		var expected_position: Vector3 = meeple.global_position
		var actual_position: Vector4 = shader_positions[i]
		if not is_equal_approx(actual_position.x, expected_position.x) or not is_equal_approx(actual_position.y, expected_position.z):
			_fail("Shader position %d does not match %s world position." % [i, meeple.name])
			return

		var expected_direction := -vision.global_basis.z
		expected_direction.y = 0.0
		expected_direction = expected_direction.normalized()
		var actual_vision: Vector4 = shader_vision[i]
		if not is_equal_approx(actual_vision.x, expected_direction.x) or not is_equal_approx(actual_vision.y, expected_direction.z):
			_fail("Shader vision direction %d does not match %s Vision component." % [i, meeple.name])
			return
		if not is_equal_approx(actual_vision.z, float(vision.get("vision_range"))):
			_fail("Shader vision range %d does not match %s Vision component." % [i, meeple.name])
			return
		var expected_cos := cos(deg_to_rad(float(vision.get("vision_angle_degrees")) * 0.5))
		if not is_equal_approx(actual_vision.w, expected_cos):
			_fail("Shader field-of-view %d does not match %s Vision component." % [i, meeple.name])
			return
		if source.get("position") != meeple.global_position:
			_fail("World illumination bridge returned an incorrect position for %s." % meeple.name)
			return

	var shader_source: String = material.shader.code
	if not shader_source.contains("render_mode cull_disabled, unshaded;"):
		_fail("Terrain surfaces must render independently of scene lighting so horizontal faces remain visible.")
		return
	if not shader_source.contains("varying vec4 vertex_tint;") or not shader_source.contains("vertex_tint = COLOR;") or not shader_source.contains("vertex_tint.rgb"):
		_fail("Terrain shader must pass mesh vertex colors into the fragment stage.")
		return
	var terrain_builder := preload("res://scripts/world_hex_terrain_mesh_builder.gd").new()
	var grass_color: Color = terrain_builder.call("_top_color", 1.0, 0.0)
	if grass_color.g < 0.85 or grass_color.r < 0.65 or grass_color.b > 0.35:
		_fail("Grass terrain must use a bright yellow-green color.")
		return
	var test_cells: Array[Vector2i] = [Vector2i.ZERO]
	var test_mesh: ArrayMesh = terrain_builder.call("build_chunk", test_cells, func(_x: float, _z: float) -> float: return 1.0)
	if test_mesh == null or test_mesh.get_surface_count() != 1:
		_fail("Terrain builder did not produce the expected test mesh surface.")
		return
	var test_arrays: Array = test_mesh.surface_get_arrays(0)
	var mesh_colors: PackedColorArray = test_arrays[Mesh.ARRAY_COLOR]
	if mesh_colors.is_empty() or mesh_colors[0].g < 0.85 or mesh_colors[0].r < 0.65 or mesh_colors[0].b > 0.35:
		_fail("Terrain mesh must store its yellow-green tint in the standard vertex-color array.")
		return

	var diagnostics: Dictionary = renderer.call("get_diagnostics")
	if not is_equal_approx(float(diagnostics.get("base_brightness", 0.0)), 0.85):
		_fail("Live terrain base brightness must remain 85%.")
		return
	if not is_equal_approx(float(diagnostics.get("meeple_light_radius_m", 0.0)), 5.0):
		_fail("Meeple circular illumination radius must remain 5.0 metres.")
		return
	if not is_equal_approx(float(material.get_shader_parameter("meeple_light_radius")), 5.0):
		_fail("Terrain shader must receive the five metre Meeple illumination radius.")
		return
	if not is_equal_approx(float(material.get_shader_parameter("base_brightness")), 0.85):
		_fail("Terrain shader must receive 85% ambient brightness.")
		return
	if not is_equal_approx(float(diagnostics.get("vision_brightness", 0.0)), 1.0):
		_fail("Meeple vision brightness must remain at 100%.")
		return
	if not is_equal_approx(float(material.get_shader_parameter("vision_brightness")), 1.0):
		_fail("Terrain shader must receive 100% Meeple vision brightness.")
		return
	if not is_equal_approx(float(diagnostics.get("tree_unilluminated_brightness", 1.0)), 0.38):
		_fail("Trees outside every Meeple's illumination must render at the deeper 38% shade.")
		return

	var selection_controller := world.get_node_or_null("MeepleSelectionController")
	if selection_controller == null:
		_fail("The world has no Meeple selection controller.")
		return
	var camera_controller := world.get_node_or_null("WorldCameraController")
	if camera_controller == null:
		_fail("The world has no shared camera controller.")
		return
	var selected_meeple := meeples[0] as Node3D
	selection_controller.call("_set_selected_meeple", selected_meeple)
	if camera_controller.get("follow_target") != selected_meeple:
		_fail("Selecting a Meeple must lock the shared camera controller onto it.")
		return
	var selection_beam := selection_controller.get("selection_beam") as MeshInstance3D
	var beam_mesh := selection_beam.mesh as CylinderMesh if selection_beam != null else null
	if beam_mesh == null or beam_mesh.height < 17.9 or selection_beam.position.y < 8.9:
		_fail("The Meeple selection light cone must extend substantially higher into the sky.")
		return
	var camera_rig := camera_controller.get("camera_rig") as Node3D
	selected_meeple.global_position += Vector3(5.0, 0.0, 0.0)
	var follow_destination: Vector3 = selected_meeple.global_position + camera_controller.get("follow_offset")
	var before_follow_distance := camera_rig.global_position.distance_to(follow_destination)
	camera_controller.call("_process", 0.5)
	var after_follow_distance := camera_rig.global_position.distance_to(follow_destination)
	if after_follow_distance >= before_follow_distance:
		_fail("The shared camera did not move smoothly toward the selected Meeple.")
		return

	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	selection_controller.call("_input", escape)
	if bool(selection_controller.get("selected_meeple") != null):
		_fail("Escape must clear the active Meeple selection.")
		return
	if bool(selection_controller.get("hud_panel").visible):
		_fail("Escape must close the Meeple information HUD.")
		return
	if camera_controller.get("follow_target") != null:
		_fail("Closing the selected Meeple HUD must release camera tracking.")
		return
	var diagnostic_canvas := diagnostic_overlay.get_node_or_null("RuntimeDiagnosticOverlay") as CanvasLayer
	if diagnostic_canvas == null or diagnostic_canvas.visible:
		_fail("Escape must close other registered HUD overlays as well.")
		return

	if renderer.get_node_or_null("MeepleLocator_Meeple_01") != null:
		_fail("Temporary Meeple locator markers must remain disabled in the live renderer.")
		return

	print("LIVE_TERRAIN_INTEGRATION_TEST_OK meeples=%d shader_sources=%d base_brightness=%.2f circle_radius_m=%.2f" % [
		meeples.size(),
		shader_count,
		float(diagnostics["base_brightness"]),
		float(diagnostics["meeple_light_radius_m"])
	])
	quit(0)


func _fail(message: String) -> void:
	push_error("LIVE_TERRAIN_INTEGRATION_TEST_FAILED: " + message)
	quit(1)
