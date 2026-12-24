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
var last_total_build_usec := 0
var last_mesh_payload_bytes := 0
var last_mesh_vertex_count := 0
var last_mesh_index_count := 0
var _height_sampling_usec := 0
var _geometry_buffer_usec := 0
var _cells: Array[Vector2i] = []
var _sampler: Callable
var _cell_index := 0
var _neighbor_heights := PackedFloat32Array()
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _color_bytes := PackedByteArray()
var _indices := PackedInt32Array()
var _chunk_active := false
var _lod_step := 1
var _boundary_skirt_sampler: Callable
var _min_cell_q := 0
var _max_cell_q := 0
var _min_cell_r := 0
var _max_cell_r := 0


func begin_chunk(cells: Array[Vector2i], sampler: Callable, lod_step: int = 1, boundary_skirt_sampler: Callable = Callable()) -> void:
	height_cache.clear()
	_cells = cells.duplicate()
	_min_cell_q = 0
	_max_cell_q = 0
	_min_cell_r = 0
	_max_cell_r = 0
	if not _cells.is_empty():
		_min_cell_q = _cells[0].x
		_max_cell_q = _cells[0].x
		_min_cell_r = _cells[0].y
		_max_cell_r = _cells[0].y
		for cell in _cells:
			_min_cell_q = mini(_min_cell_q, cell.x)
			_max_cell_q = maxi(_max_cell_q, cell.x)
			_min_cell_r = mini(_min_cell_r, cell.y)
			_max_cell_r = maxi(_max_cell_r, cell.y)
	_sampler = sampler
	_boundary_skirt_sampler = boundary_skirt_sampler
	_lod_step = maxi(1, lod_step)
	_cell_index = 0
	_neighbor_heights.resize(6)
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_color_bytes = PackedByteArray()
	_indices = PackedInt32Array()
	_height_sampling_usec = 0
	_geometry_buffer_usec = 0
	last_height_sampling_usec = 0
	last_geometry_buffer_usec = 0
	last_mesh_creation_usec = 0
	last_mesh_upload_usec = 0
	last_total_build_usec = 0
	last_mesh_payload_bytes = 0
	last_mesh_vertex_count = 0
	last_mesh_index_count = 0
	_chunk_active = true


func process_chunk_step(budget_usec: int) -> bool:
	if not _chunk_active:
		return true
	var step_started := Time.get_ticks_usec()
	var sampling_before := _height_sampling_usec
	var processed := 0
	while _cell_index < _cells.size() and (processed == 0 or Time.get_ticks_usec() - step_started < budget_usec):
		_emit_cell(_cells[_cell_index])
		_cell_index += 1
		processed += 1
	var elapsed := Time.get_ticks_usec() - step_started
	_geometry_buffer_usec += elapsed - (_height_sampling_usec - sampling_before)
	return _cell_index >= _cells.size()


func finish_chunk() -> ArrayMesh:
	if not _chunk_active or _cell_index < _cells.size():
		return null
	last_mesh_vertex_count = _vertices.size()
	last_mesh_index_count = _indices.size()
	last_mesh_payload_bytes = (
		last_mesh_vertex_count * 12 + last_mesh_vertex_count * 12
		+ _color_bytes.size() + last_mesh_index_count * 4
	)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_CUSTOM0] = _color_bytes
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh_creation_started := Time.get_ticks_usec()
	var result := ArrayMesh.new()
	last_mesh_creation_usec = Time.get_ticks_usec() - mesh_creation_started
	last_mesh_upload_usec = 0
	if not _vertices.is_empty():
		var upload_started := Time.get_ticks_usec()
		var custom_color_format: int = Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var mesh_format_flags: int = Mesh.ARRAY_FORMAT_CUSTOM0 | custom_color_format
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh_format_flags)
		last_mesh_upload_usec = Time.get_ticks_usec() - upload_started
	arrays.clear()
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_color_bytes = PackedByteArray()
	_indices = PackedInt32Array()
	height_cache.clear()
	last_height_sampling_usec = _height_sampling_usec
	last_geometry_buffer_usec = _geometry_buffer_usec
	last_total_build_usec = (
		last_height_sampling_usec + last_geometry_buffer_usec
		+ last_mesh_creation_usec + last_mesh_upload_usec
	)
	_chunk_active = false
	_cells.clear()
	return result


func build_chunk(cells: Array[Vector2i], sampler: Callable, lod_step: int = 1) -> ArrayMesh:
	begin_chunk(cells, sampler, lod_step)
	while not process_chunk_step(1000000000):
		pass
	return finish_chunk()


func _emit_cell(cell: Vector2i) -> void:
	var world_cell := cell * _lod_step
	var center: Vector2 = GRID.cell_center(world_cell)
	var top: float = _height(world_cell, _sampler)
	var radius := GRID.HEX_RADIUS_METRES * float(_lod_step) - FACE_INSET
	var max_step := 0.0
	for edge in range(6):
		var adjacent_height: float = _height(world_cell + GRID.NEIGHBOR_OFFSETS[edge] * _lod_step, _sampler)
		_neighbor_heights[edge] = adjacent_height
		max_step = maxf(max_step, absf(top - adjacent_height))
	var top_color := _top_color(top, max_step / LAYER_HEIGHT)
	var top_vertex_base := _vertices.size()
	_vertices.append(Vector3(center.x, top, center.y))
	_normals.append(Vector3.UP)
	_append_color(top_color)
	for corner_offset in CORNER_OFFSETS:
		_vertices.append(Vector3(center.x + corner_offset.x * radius, top, center.y + corner_offset.y * radius))
		_normals.append(Vector3.UP)
		_append_color(top_color)
	for i in range(6):
		_indices.append(top_vertex_base)
		_indices.append(top_vertex_base + 1 + ((i + 1) % 6))
		_indices.append(top_vertex_base + 1 + i)
	for edge in range(6):
		var lower := _neighbor_heights[edge]
		var chunk_boundary := _is_chunk_boundary(cell, edge)
		var needs_skirt := chunk_boundary
		if needs_skirt and _boundary_skirt_sampler.is_valid():
			var neighbor_world_cell := world_cell + GRID.NEIGHBOR_OFFSETS[edge] * _lod_step
			needs_skirt = bool(_boundary_skirt_sampler.call(neighbor_world_cell))
		if lower >= top - 0.0001 and not needs_skirt:
			continue
		# Boundary skirts extend to the shared terrain floor. This masks T-junctions
		# where adjacent chunks use different LOD cell sizes without overlapping tops.
		var wall_bottom := LAYER_HEIGHT if needs_skirt else lower + FACE_INSET
		if top <= wall_bottom + FACE_INSET * 2.0:
			continue
		var a_offset: Vector2 = CORNER_OFFSETS[edge]
		var b_offset: Vector2 = CORNER_OFFSETS[(edge + 1) % 6]
		var a_x := center.x + a_offset.x * radius
		var a_z := center.y + a_offset.y * radius
		var b_x := center.x + b_offset.x * radius
		var b_z := center.y + b_offset.y * radius
		var normal := Vector3(b_z - a_z, 0.0, a_x - b_x).normalized()
		var bottom_a := Vector3(a_x, wall_bottom + FACE_INSET, a_z)
		var bottom_b := Vector3(b_x, wall_bottom + FACE_INSET, b_z)
		var upper_a := Vector3(a_x, top - FACE_INSET, a_z)
		var upper_b := Vector3(b_x, top - FACE_INSET, b_z)
		var side_base := _vertices.size()
		var side_color := _side_color(top, minf(lower, top))
		_vertices.append(bottom_a)
		_vertices.append(upper_a)
		_vertices.append(upper_b)
		_vertices.append(bottom_b)
		_normals.append(normal)
		_normals.append(normal)
		_normals.append(normal)
		_normals.append(normal)
		_append_color(side_color)
		_append_color(side_color)
		_append_color(side_color)
		_append_color(side_color)
		_indices.append(side_base)
		_indices.append(side_base + 1)
		_indices.append(side_base + 2)
		_indices.append(side_base)
		_indices.append(side_base + 2)
		_indices.append(side_base + 3)


func _is_chunk_boundary(cell: Vector2i, edge: int) -> bool:
	# Each shared edge has one deterministic owner (positive axial directions).
	# This avoids duplicate coplanar skirts from both neighboring chunks.
	if edge >= 3:
		return false
	var neighbor := cell + GRID.NEIGHBOR_OFFSETS[edge]
	return (
		neighbor.x < _min_cell_q or neighbor.x > _max_cell_q
		or neighbor.y < _min_cell_r or neighbor.y > _max_cell_r
	)


func _append_color(color: Color) -> void:
	_color_bytes.append(roundi(clampf(color.r, 0.0, 1.0) * 255.0))
	_color_bytes.append(roundi(clampf(color.g, 0.0, 1.0) * 255.0))
	_color_bytes.append(roundi(clampf(color.b, 0.0, 1.0) * 255.0))
	_color_bytes.append(roundi(clampf(color.a, 0.0, 1.0) * 255.0))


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
