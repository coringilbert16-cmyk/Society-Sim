extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := MAIN_SCENE.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	if world.get_node_or_null("WorldRuntimeDiagnosticOverlay") != null:
		_fail("The removed pink runtime diagnostic overlay must not be created in the live world.")
		return

	var meeples := get_nodes_in_group("meeple")
	var expected_meeple_count := int(world.get("initial_meeple_count"))
	if meeples.size() != expected_meeple_count:
		_fail("Expected %d configured Meeples in the live main scene; found %d." % [
			expected_meeple_count,
			meeples.size()
		])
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

	var water_renderer := renderer.get_node_or_null("WaterSurfaceRenderer")
	if water_renderer == null:
		_fail("The live terrain renderer did not create its water surface renderer.")
		return
	var water_material := water_renderer.get("material") as ShaderMaterial
	if water_material == null or water_material.shader == null:
		_fail("The water surface renderer did not create its stylized water shader.")
		return
	var water_shader_source: String = water_material.shader.code
	if not water_shader_source.contains("time_seconds") or not water_shader_source.contains("deep_water") or not water_shader_source.contains("shallow_water") or not water_shader_source.contains("VERTEX.y +="):
		_fail("Water must use an animated continuous blue/teal surface.")
		return

	var sources: Array[Dictionary] = world.call("get_terrain_illumination_sources")
	if sources.size() != meeples.size() + 1 or str(sources[0].get("source_type", "")) != "ambient":
		_fail("World bridge must return one ambient source plus one vision source per live Meeple.")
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
		var source: Dictionary = sources[i + 1]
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
		if not is_equal_approx(actual_vision.z, float(source.get("range", 0.0))):
			_fail("Shader vision range %d does not match %s effective world illumination source." % [i, meeple.name])
			return
		var expected_cos := cos(deg_to_rad(float(vision.get("vision_angle_degrees")) * 0.5))
		if not is_equal_approx(actual_vision.w, expected_cos):
			_fail("Shader field-of-view %d does not match %s Vision component." % [i, meeple.name])
			return
		if source.get("position") != meeple.global_position:
			_fail("World illumination bridge returned an incorrect position for %s." % meeple.name)
			return

	var shader_source: String = material.shader.code
	if not shader_source.contains("render_mode unshaded, cull_disabled;"):
		_fail("Terrain must use the explicit lighting path so GL Compatibility cannot silently omit scene lighting.")
		return
	if not shader_source.contains("uniform float ambient_energy") or not shader_source.contains("uniform float sun_energy") or not shader_source.contains("float direct_sun = max(dot(normalize(world_normal), normalize(sun_direction)), 0.0) * sun_energy"):
		_fail("Terrain shader must explicitly apply ambient and directional daylight.")
		return
	if shader_source.contains("ambient_brightness") or shader_source.contains("meeple_light_radius") or shader_source.contains("vision_brightness"):
		_fail("Terrain must not apply duplicate Meeple or custom ambient brightness.")
		return
	if shader_source.contains("discovery_visibility") or shader_source.contains("terrain_color * vertex_tint.a"):
		_fail("Remembered terrain must not be artificially darkened; it must use normal world lighting.")
		return
	if not shader_source.contains("world_position.xz - meeple_positions[i].xy"):
		_fail("Vision outlines must be positioned from each Meeple's world position.")
		return
	if not shader_source.contains("ALBEDO = vision_outline ? vec3(1.0)"):
		_fail("The vision perimeter must remain a white outline.")
		return
	if not shader_source.contains("local_light_positions") or not shader_source.contains("smoothstep(0.0, 1.0, normalized_distance)"):
		_fail("Fire and torch illumination must retain smooth local light falloff.")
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
	if renderer.get_node_or_null("MeepleLocator_Meeple_01") != null:
		_fail("Temporary Meeple locator markers must remain disabled in the live renderer.")
		return

	print("LIVE_TERRAIN_INTEGRATION_TEST_OK meeples=%d shader_sources=%d texture_scale=%.2f vision_sources=%.2f" % [
		meeples.size(),
		shader_count,
		float(material.get_shader_parameter("texture_scale")),
		float(shader_count)
	])
	quit(0)


func _fail(message: String) -> void:
	push_error("LIVE_TERRAIN_INTEGRATION_TEST_FAILED: " + message)
	quit(1)
