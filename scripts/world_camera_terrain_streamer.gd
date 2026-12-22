extends Node3D
## Camera-driven low-detail terrain coverage.
## Meeple discovery continues to own detailed hex terrain and live environment objects.
## This layer keeps the landscape visible independently of Meeple discovery.

const SECTION_SIZE := 16.0
const GRID_STEP := 1.0
const SECTION_RADIUS := 5
const COVERAGE_REFRESH_SECONDS := 0.4
const TERRAIN_DEPTH_OFFSET := 0.08

var camera: Camera3D
var height_function: Callable
var sections: Dictionary = {}
var pending_sections: Array[Vector2i] = []
var pending_lookup: Dictionary = {}
var refresh_clock := 0.0
var material: StandardMaterial3D
var sections_built := 0
var sections_removed := 0


func configure(camera_source: Camera3D, height_source: Callable) -> void:
	camera = camera_source
	height_function = height_source
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED


func process_budget(delta: float, budget_usec: int = 1800, maximum_sections: int = 3) -> Dictionary:
	if camera == null or not is_instance_valid(camera) or not height_function.is_valid():
		return {"built": 0, "pending": pending_sections.size(), "elapsed_usec": 0}
	refresh_clock -= delta
	if refresh_clock <= 0.0:
		refresh_clock = COVERAGE_REFRESH_SECONDS
		_refresh_coverage()
	var started := Time.get_ticks_usec()
	var built := 0
	while not pending_sections.is_empty() and built < maxi(1, maximum_sections):
		if built > 0 and Time.get_ticks_usec() - started >= maxi(1, budget_usec):
			break
		var section: Vector2i = pending_sections.pop_front()
		pending_lookup.erase(_key(section))
		if sections.has(_key(section)):
			continue
		_build_section(section)
		built += 1
	return {
		"built": built,
		"pending": pending_sections.size(),
		"elapsed_usec": Time.get_ticks_usec() - started,
		"sections": sections.size(),
		"sections_built": sections_built,
		"sections_removed": sections_removed
	}


func _refresh_coverage() -> void:
	var focus := _camera_ground_focus()
	var center := Vector2i(floori(focus.x / SECTION_SIZE), floori(focus.y / SECTION_SIZE))
	var desired: Dictionary = {}
	for dz in range(-SECTION_RADIUS, SECTION_RADIUS + 1):
		for dx in range(-SECTION_RADIUS, SECTION_RADIUS + 1):
			var section := center + Vector2i(dx, dz)
			var section_center := Vector2(
				(float(section.x) + 0.5) * SECTION_SIZE,
				(float(section.y) + 0.5) * SECTION_SIZE
			)
			if section_center.distance_to(focus) > float(SECTION_RADIUS) * SECTION_SIZE + SECTION_SIZE:
				continue
			desired[_key(section)] = section
			if not sections.has(_key(section)) and not pending_lookup.has(_key(section)):
				pending_sections.append(section)
				pending_lookup[_key(section)] = true
	var obsolete: Array[String] = []
	for key_variant in sections.keys():
		var key := str(key_variant)
		if not desired.has(key):
			obsolete.append(key)
	for key in obsolete:
		var node: Node = sections[key]
		if is_instance_valid(node):
			node.queue_free()
		sections.erase(key)
		sections_removed += 1
	var retained_queue: Array[Vector2i] = []
	pending_lookup.clear()
	for section in pending_sections:
		if desired.has(_key(section)) and not sections.has(_key(section)):
			retained_queue.append(section)
			pending_lookup[_key(section)] = true
	pending_sections = retained_queue
	pending_sections.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _section_distance_squared(a, focus) < _section_distance_squared(b, focus)
	)


func _camera_ground_focus() -> Vector2:
	var origin := camera.global_position
	var direction := -camera.global_basis.z
	if direction.y >= -0.01:
		return Vector2(origin.x, origin.z)
	var distance := maxf(0.0, (origin.y - float(height_function.call(origin.x, origin.z))) / -direction.y)
	var focus := origin + direction * distance
	for _iteration in range(3):
		var ground := float(height_function.call(focus.x, focus.z))
		distance = maxf(0.0, (origin.y - ground) / -direction.y)
		focus = origin + direction * distance
	return Vector2(focus.x, focus.z)


func _section_distance_squared(section: Vector2i, focus: Vector2) -> float:
	var center := Vector2(
		(float(section.x) + 0.5) * SECTION_SIZE,
		(float(section.y) + 0.5) * SECTION_SIZE
	)
	return center.distance_squared_to(focus)


func _build_section(section: Vector2i) -> void:
	var start_x := float(section.x) * SECTION_SIZE
	var start_z := float(section.y) * SECTION_SIZE
	var steps := int(SECTION_SIZE / GRID_STEP)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z_index in range(steps):
		for x_index in range(steps):
			var x0 := start_x + float(x_index) * GRID_STEP
			var x1 := x0 + GRID_STEP
			var z0 := start_z + float(z_index) * GRID_STEP
			var z1 := z0 + GRID_STEP
			var a := _terrain_vertex(x0, z0)
			var b := _terrain_vertex(x1, z0)
			var c := _terrain_vertex(x1, z1)
			var d := _terrain_vertex(x0, z1)
			_add_triangle(surface, a, d, c)
			_add_triangle(surface, a, c, b)
	surface.generate_normals()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "CameraTerrain_%d_%d" % [section.x, section.y]
	mesh_instance.mesh = surface.commit()
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)
	sections[_key(section)] = mesh_instance
	sections_built += 1


func _terrain_vertex(x: float, z: float) -> Vector3:
	var height := float(height_function.call(x, z)) - TERRAIN_DEPTH_OFFSET
	var color := _terrain_color(height)
	return Vector3(x, height, z)


func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.set_color(_terrain_color(a.y))
	surface.add_vertex(a)
	surface.set_color(_terrain_color(b.y))
	surface.add_vertex(b)
	surface.set_color(_terrain_color(c.y))
	surface.add_vertex(c)


func _terrain_color(height: float) -> Color:
	if height >= 48.0:
		return Color(0.88, 0.93, 0.97)
	if height >= 17.0:
		return Color(0.43, 0.46, 0.44)
	return Color(0.25, 0.56, 0.22)


func _key(section: Vector2i) -> String:
	return "%d,%d" % [section.x, section.y]


func get_diagnostics() -> Dictionary:
	return {
		"sections": sections.size(),
		"pending_sections": pending_sections.size(),
		"sections_built": sections_built,
		"sections_removed": sections_removed
	}
