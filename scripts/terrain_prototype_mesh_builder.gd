extends RefCounted
## Combined chunk mesh builder. Input and ownership use canonical axial hex cells.

const GRID = preload("res://scripts/world_hex_grid.gd")
const LAYER_HEIGHT := 1.0 / 3.0
const FACE_INSET := 0.002
const SNOW_LINE := 48.0
const MOUNTAIN_LINE := 17.0
const CORNER_OFFSETS := [
	Vector2(1.0, 0.0),
	Vector2(0.5, 0.8660254037844386),
	Vector2(-0.5, 0.8660254037844386),
	Vector2(-1.0, 0.0),
	Vector2(-0.5, -0.8660254037844386),
	Vector2(0.5, -0.8660254037844386),
]
var height_cache: Dictionary = {}
var last_height_sampling_usec := 0
var last_geometry_buffer_usec := 0
var last_mesh_creation_usec := 0
var last_mesh_upload_usec := 0
var _height_sampling_usec := 0
var _vertex_cursor := 0
var _index_cursor := 0


func build_chunk(cells: Array[Vector2i], sampler: Callable) -> ArrayMesh:
	height_cache.clear()
	_height_sampling_usec = 0
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var geometry_started := Time.get_ticks_usec()
	for cell in cells:
		var center: Vector2 = GRID.cell_center(cell)
		var top := _height(cell, sampler)
		var radius := GRID.HEX_RADIUS_METRES - FACE_INSET
		var max_step := 0.0
		for offset in GRID.NEIGHBOR_OFFSETS:
			var adjacent_height := _height(cell + offset, sampler)
			max_step = maxf(max_step, absf(top - adjacent_height))
		var top_color := _top_color(top, max_step / LAYER_HEIGHT)
		var top_center_index := _append_vertex(vertices, normals, colors, Vector3(center.x, top, center.y), Vector3.UP, top_color)
		var top_corner_indices: Array[int] = []
		for corner_offset in CORNER_OFFSETS:
			var corner_position := Vector3(center.x + corner_offset.x * radius, top, center.y + corner_offset.y * radius)
			top_corner_indices.append(_write_vertex(vertices, normals, colors, corner_position, Vector3.UP, top_color))
		for i in range(6):
			indices.append(top_center_index)
			indices.append(top_corner_indices[(i + 1) % 6])
			indices.append(top_corner_indices[i])
		for edge in range(6):
			var lower := _height(cell + GRID.NEIGHBOR_OFFSETS[edge], sampler)
			if lower >= top - 0.0001:
				continue
			var a_offset: Vector2 = CORNER_OFFSETS[edge]
			var b_offset: Vector2 = CORNER_OFFSETS[(edge + 1) % 6]
			var a_x := center.x + a_offset.x * radius
			var a_z := center.y + a_offset.y * radius
			var b_x := center.x + b_offset.x * radius
			var b_z := center.y + b_offset.y * radius
			var normal := Vector3(b_z - a_z, 0.0, a_x - b_x).normalized()
			var bottom_a := Vector3(a_x, lower + FACE_INSET, a_z)
			var bottom_b := Vector3(b_x, lower + FACE_INSET, b_z)
			var upper_a := Vector3(a_x, top - FACE_INSET, a_z)
			var upper_b := Vector3(b_x, top - FACE_INSET, b_z)
			_quad(vertices, normals, colors, indices, bottom_a, upper_a, upper_b, bottom_b, normal, _side_color(top, lower))
	last_geometry_buffer_usec = Time.get_ticks_usec() - geometry_started - _height_sampling_usec
	last_height_sampling_usec = _height_sampling_usec
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh_creation_started := Time.get_ticks_usec()
	var result := ArrayMesh.new()
	last_mesh_creation_usec = Time.get_ticks_usec() - mesh_creation_started
	last_mesh_upload_usec = 0
	if not vertices.is_empty():
		var upload_started := Time.get_ticks_usec()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		last_mesh_upload_usec = Time.get_ticks_usec() - upload_started
	return result


func _height(cell: Vector2i, sampler: Callable) -> float:
	if height_cache.has(cell):
		return float(height_cache[cell])
	var center: Vector2 = GRID.cell_center(cell)
	var sample_started := Time.get_ticks_usec()
	var sampled_height: float = sampler.call(center.x, center.y)
	_height_sampling_usec += Time.get_ticks_usec() - sample_started
	var value := maxf(LAYER_HEIGHT, roundf(sampled_height / LAYER_HEIGHT) * LAYER_HEIGHT)
	height_cache[cell] = value
	return value


func _top_color(height: float, slope: float) -> Color:
	if height >= SNOW_LINE:
		return Color(0.91, 0.95, 0.98)
	if height >= MOUNTAIN_LINE and slope > 0.5:
		return Color(0.48, 0.51, 0.49)
	var variation := 0.94 + float(posmod(int(height * 13.0), 7)) * 0.012
	return Color(0.25, 0.59, 0.21) * variation


func _side_color(top: float, bottom: float) -> Color:
	var middle := (top + bottom) * 0.5
	if top >= SNOW_LINE and middle >= SNOW_LINE - 1.0:
		return Color(0.86, 0.92, 0.96)
	if top >= MOUNTAIN_LINE and top - middle > 0.8:
		return _rock_color(middle)
	if top - middle <= 1.0:
		return Color(0.42, 0.29, 0.19)
	return _rock_color(middle)


func _rock_color(height: float) -> Color:
	var band := 0.92 + float(posmod(int(height * 3.0), 5)) * 0.025
	return Color(0.43, 0.46, 0.45) * band


func _write_vertex(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, position: Vector3, normal: Vector3, color: Color) -> int:
	var index := v.size()
	v.append(position)
	n.append(normal)
	c.append(color)
	return index


func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, a: Vector3, b: Vector3, d: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	# Four vertices are shared by both triangles of this side quad.
	var base := v.size()
	_append_vertex(v, n, c, a, normal, color)
	_append_vertex(v, n, c, b, normal, color)
	_append_vertex(v, n, c, d, normal, color)
	_append_vertex(v, n, c, e, normal, color)
	ix.append(base)
	ix.append(base + 1)
	ix.append(base + 2)
	ix.append(base)
	ix.append(base + 2)
	ix.append(base + 3)

func _write_quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, a: Vector3, b: Vector3, d: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	var base := _vertex_cursor
	_write_vertex(v, n, c, a, normal, color)
	_write_vertex(v, n, c, b, normal, color)
	_write_vertex(v, n, c, d, normal, color)
	_write_vertex(v, n, c, e, normal, color)
	_write_triangle(ix, base, base + 1, base + 2)
	_write_triangle(ix, base, base + 2, base + 3)
