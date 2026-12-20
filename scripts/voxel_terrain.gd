extends Node3D
## Hex-prism terrain. Each vertical layer is 0.2 metres high.
## Flat-top hexagons are tightly packed in a staggered axial grid.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")

const LAYER_HEIGHT: float = 0.2
const HEX_RADIUS: float = 0.11547005 # 0.2 m between the two flat sides
const HEX_X_STEP: float = HEX_RADIUS * 1.5
const HEX_Z_STEP: float = 0.2
const CHUNK_SIZE_METRES: float = WorldCoordinatesScript.DEFAULT_CHUNK_SIZE_METRES
const CHUNKS_X: int = 12
const CHUNKS_Z: int = 8
const INITIAL_CHUNK_MIN := Vector2i(-6, -4)
const FACE_INSET: float = 0.006
const SNOW_LINE: float = 48.0
const MOUNTAIN_LINE: float = 17.0

var terrain_material: StandardMaterial3D
var water_material: StandardMaterial3D
var world_half_length: float = 64.0


func generate(height_function: Callable, river_center_function: Callable) -> void:
	_ensure_materials()
	# Preserve the existing initial map while using the new signed chunk API.
	for chunk_z in range(CHUNKS_Z):
		for chunk_x in range(CHUNKS_X):
			var chunk_coord := INITIAL_CHUNK_MIN + Vector2i(chunk_x, chunk_z)
			add_child(_build_chunk(chunk_coord, height_function))
	_build_river(height_function, river_center_function)


func generate_chunk(chunk_coord: Vector2i, height_function: Callable) -> MeshInstance3D:
	_ensure_materials()
	return _build_chunk(chunk_coord, height_function)


func _ensure_materials() -> void:
	if terrain_material == null:
		terrain_material = StandardMaterial3D.new()
		terrain_material.vertex_color_use_as_albedo = true
		terrain_material.roughness = 1.0
		terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if water_material == null:
		water_material = StandardMaterial3D.new()
		water_material.vertex_color_use_as_albedo = true
		water_material.roughness = 0.28
		water_material.metallic = 0.04
		water_material.cull_mode = BaseMaterial3D.CULL_DISABLED



func generate_river_chunk(
	chunk_coord: Vector2i,
	height_function: Callable,
	river_center_function: Callable
) -> MeshInstance3D:
	_ensure_materials()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var min_x := float(chunk_coord.x) * CHUNK_SIZE_METRES
	var max_x := min_x + CHUNK_SIZE_METRES
	var min_z := float(chunk_coord.y) * CHUNK_SIZE_METRES
	var max_z := min_z + CHUNK_SIZE_METRES
	var row_min := int(floor(min_z / LAYER_HEIGHT))
	var row_max := int(ceil(max_z / LAYER_HEIGHT))
	var cell_count := 0

	# The river grid is anchored to world zero, not to a chunk. Each water
	# cell is assigned to exactly one chunk by its center point.
	for row in range(row_min, row_max):
		var z := float(row) * LAYER_HEIGHT
		var center_x := float(river_center_function.call(z))
		var water_y := float(height_function.call(center_x, z)) + 0.55
		for column in range(12):
			var x := center_x - 1.2 + float(column) * LAYER_HEIGHT
			var cell_center_x := x + LAYER_HEIGHT * 0.5
			var cell_center_z := z + LAYER_HEIGHT * 0.5
			if cell_center_x < min_x or cell_center_x >= max_x:
				continue
			if cell_center_z < min_z or cell_center_z >= max_z:
				continue
			var a := Vector3(x, water_y, z)
			var b := Vector3(x, water_y, z + LAYER_HEIGHT)
			var c := Vector3(x + LAYER_HEIGHT, water_y, z + LAYER_HEIGHT)
			var d := Vector3(x + LAYER_HEIGHT, water_y, z)
			var variation := 0.92 + float(posmod(row * 7 + column * 3, 9)) * 0.018
			_add_quad(surface, a, b, c, d, Color(0.035, 0.48, 0.68) * variation)
			cell_count += 1

	if cell_count == 0:
		return null
	surface.generate_normals()
	var river_mesh := MeshInstance3D.new()
	river_mesh.name = "River_%d_%d" % [chunk_coord.x, chunk_coord.y]
	river_mesh.mesh = surface.commit()
	river_mesh.material_override = water_material
	return river_mesh


func _build_chunk(chunk_coord: Vector2i, height_function: Callable) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var min_x := float(chunk_coord.x) * CHUNK_SIZE_METRES
	var min_z := float(chunk_coord.y) * CHUNK_SIZE_METRES
	var max_x := min_x + CHUNK_SIZE_METRES
	var max_z := min_z + CHUNK_SIZE_METRES
	var q_min := int(floor(min_x / HEX_X_STEP)) - 2
	var q_max := int(ceil(max_x / HEX_X_STEP)) + 2

	for q in range(q_min, q_max + 1):
		var center_x := float(q) * HEX_X_STEP
		var r_min := int(floor((min_z - float(q) * 0.1) / HEX_Z_STEP)) - 2
		var r_max := int(ceil((max_z - float(q) * 0.1) / HEX_Z_STEP)) + 2
		for r in range(r_min, r_max + 1):
			var center_z := float(r) * HEX_Z_STEP + float(q) * 0.1
			if center_x < min_x or center_x >= max_x or center_z < min_z or center_z >= max_z:
				continue
			_build_hex_column(surface, q, r, Vector2(center_x, center_z), height_function)

	surface.generate_normals()
	var chunk_mesh := MeshInstance3D.new()
	chunk_mesh.name = "HexTerrain_%d_%d" % [chunk_coord.x, chunk_coord.y]
	chunk_mesh.mesh = surface.commit()
	chunk_mesh.material_override = terrain_material
	return chunk_mesh


func _build_hex_column(surface: SurfaceTool, q: int, r: int, center: Vector2, height_function: Callable) -> void:
	var raw_height := float(height_function.call(center.x, center.y))
	var top_y := maxf(LAYER_HEIGHT, roundf(raw_height / LAYER_HEIGHT) * LAYER_HEIGHT)
	var vertices := PackedVector3Array()
	for i in range(6):
		var angle := deg_to_rad(float(i) * 60.0)
		vertices.append(Vector3(
			center.x + cos(angle) * (HEX_RADIUS - FACE_INSET),
			top_y,
			center.y + sin(angle) * (HEX_RADIUS - FACE_INSET)
		))
	# Each edge checks its neighbouring hex. Only exposed vertical layers are emitted.
	var neighbor_q := [q + 1, q + 1, q, q - 1, q - 1, q]
	var neighbor_r := [r, r - 1, r - 1, r, r + 1, r + 1]
	var neighbor_heights := PackedFloat32Array()
	var max_step := 0.0
	for edge in range(6):
		var nq := int(neighbor_q[edge])
		var nr := int(neighbor_r[edge])
		var neighbor_x := float(nq) * HEX_X_STEP
		var neighbor_z := float(nr) * HEX_Z_STEP + float(nq) * 0.1
		var neighbor_height := maxf(LAYER_HEIGHT, roundf(float(height_function.call(neighbor_x, neighbor_z)) / LAYER_HEIGHT) * LAYER_HEIGHT)
		neighbor_heights.append(neighbor_height)
		max_step = maxf(max_step, absf(top_y - neighbor_height))
	var slope := max_step / 0.2
	var top_color := _top_color(top_y, slope)
	for i in range(6):
		_add_triangle(surface, Vector3(center.x, top_y, center.y), vertices[(i + 1) % 6], vertices[i], top_color)
	for edge in range(6):
		var neighbor_height := neighbor_heights[edge]
		if neighbor_height >= top_y - 0.001:
			continue
		var a := vertices[edge]
		var b := vertices[(edge + 1) % 6]
		_add_exposed_wall(surface, a, b, neighbor_height, top_y, slope)


func _add_exposed_wall(surface: SurfaceTool, top_a: Vector3, top_b: Vector3, bottom_y: float, top_y: float, slope: float) -> void:
	var row_y := bottom_y
	while row_y < top_y - 0.001:
		var next_y := minf(row_y + LAYER_HEIGHT, top_y)
		var inset_bottom := row_y + FACE_INSET
		var inset_top := next_y - FACE_INSET
		if inset_top <= inset_bottom:
			inset_bottom = row_y
			inset_top = next_y
		var color: Color
		var layer_mid := (row_y + next_y) * 0.5
		if top_y >= SNOW_LINE and layer_mid >= SNOW_LINE - 1.0:
			color = Color(0.86, 0.92, 0.96)
		elif top_y >= MOUNTAIN_LINE and (slope > 0.42 or top_y - layer_mid > 0.8):
			color = _rock_color(layer_mid)
		elif top_y - layer_mid <= 1.0:
			color = Color(0.42, 0.29, 0.19)
		else:
			color = _rock_color(layer_mid)
		var a0 := Vector3(top_a.x, inset_bottom, top_a.z)
		var b0 := Vector3(top_b.x, inset_bottom, top_b.z)
		var a1 := Vector3(top_a.x, inset_top, top_a.z)
		var b1 := Vector3(top_b.x, inset_top, top_b.z)
		_add_quad(surface, a0, a1, b1, b0, color)
		row_y = next_y


func _estimate_slope(center: Vector2, height_function: Callable) -> float:
	var sample := 0.8
	var east := float(height_function.call(center.x + sample, center.y))
	var west := float(height_function.call(center.x - sample, center.y))
	var north := float(height_function.call(center.x, center.y + sample))
	var south := float(height_function.call(center.x, center.y - sample))
	return maxf(absf(east - west), absf(north - south)) / (sample * 2.0)


func _top_color(height: float, slope: float) -> Color:
	if height >= SNOW_LINE:
		return Color(0.91, 0.95, 0.98)
	if height >= MOUNTAIN_LINE and slope > 0.5:
		return Color(0.48, 0.51, 0.49)
	var variation := 0.94 + float(posmod(int(height * 13.0), 7)) * 0.012
	return Color(0.25, 0.59, 0.21) * variation


func _rock_color(height: float) -> Color:
	var band := 0.92 + float(posmod(int(height * 3.0), 5)) * 0.025
	return Color(0.43, 0.46, 0.45) * band


func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.add_vertex(c)


func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_add_triangle(surface, a, b, c, color)
	_add_triangle(surface, a, c, d, color)


func _build_river(height_function: Callable, river_center_function: Callable) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row_count := int(world_half_length * 2.0 / LAYER_HEIGHT)
	var column_count := 12
	for row in range(row_count):
		var z := -world_half_length + float(row) * LAYER_HEIGHT
		var center_x := float(river_center_function.call(z))
		var water_y := float(height_function.call(center_x, z)) + 0.55
		for column in range(column_count):
			var x := center_x - float(column_count) * LAYER_HEIGHT * 0.5 + float(column) * LAYER_HEIGHT
			var a := Vector3(x, water_y, z)
			var b := Vector3(x, water_y, z + LAYER_HEIGHT)
			var c := Vector3(x + LAYER_HEIGHT, water_y, z + LAYER_HEIGHT)
			var d := Vector3(x + LAYER_HEIGHT, water_y, z)
			var variation := 0.92 + float(posmod(row * 7 + column * 3, 9)) * 0.018
			_add_quad(surface, a, b, c, d, Color(0.035, 0.48, 0.68) * variation)
	surface.generate_normals()
	var river_mesh := MeshInstance3D.new()
	river_mesh.name = "RiverSurface"
	river_mesh.mesh = surface.commit()
	river_mesh.material_override = water_material
	add_child(river_mesh)
