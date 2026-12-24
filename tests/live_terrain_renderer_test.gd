extends SceneTree

const RendererScript = preload("res://scripts/world_hex_terrain_renderer.gd")
const GeneratorScript = preload("res://scripts/world_terrain_generator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var generator: RefCounted = GeneratorScript.new()
	generator.call("configure", 481516)
	var camera_rig := Node3D.new()
	root.add_child(camera_rig)
	var camera := Camera3D.new()
	camera_rig.add_child(camera)
	var renderer: Node3D = RendererScript.new()
	renderer.call(
		"configure",
		camera,
		Callable(generator, "sample_height"),
		Callable(self, "_test_illumination_sources")
	)
	root.add_child(renderer)
	await process_frame
	renderer.call("_update_illumination")
	var diagnostics: Dictionary = renderer.call("get_diagnostics")
	var material: ShaderMaterial = renderer.get("terrain_material") as ShaderMaterial
	if material == null:
		push_error("Live terrain renderer did not create its shared shader material.")
		quit(1)
		return
	if int(material.get_shader_parameter("meeple_count")) != 1:
		push_error("Live terrain renderer did not receive the Meeple illumination source.")
		quit(1)
		return
	if not is_equal_approx(float(diagnostics.get("base_brightness", 0.0)), 0.85):
		push_error("Live terrain base brightness must be 0.85.")
		quit(1)
		return
	if not is_equal_approx(float(diagnostics.get("meeple_light_radius_m", 0.0)), 0.5):
		push_error("Meeple circular illumination radius must be 0.5 metres.")
		quit(1)
		return
	print("LIVE_TERRAIN_RENDERER_TEST_OK ", diagnostics)
	quit(0)


func _test_illumination_sources() -> Array[Dictionary]:
	return [{
		"position": Vector3(1.0, 0.0, 2.0),
		"direction": Vector3(0.0, 0.0, -1.0),
		"range": 18.0,
		"angle_degrees": 110.0
	}]
