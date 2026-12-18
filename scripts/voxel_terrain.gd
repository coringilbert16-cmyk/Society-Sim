extends Node3D
## Chunked voxel terrain prototype for Society Sim.
## One terrain cube is exactly 0.2 metres on every side.

const VOXEL_SIZE: float = 0.2
const CHUNK_SIZE_METRES: float = 16.0
const CELLS_PER_CHUNK: int = 80
const CHUNKS_PER_AXIS: int = 4
const FACE_INSET: float = 0.012

var terrain_material: StandardMaterial3D
var water_material: StandardMaterial3D


func generate(height_function: Callable, river_center_function: Callable) -> void:
	terrain_material = StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0
	terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	water_material = StandardMaterial3D.new()
	water_material.vertex_color_use_as_albedo = true
	water_material.roughness = 0.28
	water_material.metallic = 0.04
	water_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	for chunk_z in range(CHUNKS_PER_AXIS):
		for chunk_x in range(CHUNKS_PER_AXIS):
			_build_chunk(chunk_x, chunk_z, height_function)

	_build_river(height_function, river_center_function)


func _build_chunk(chunk_x: int, chunk_z: int, height_function: Callable) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var start_x: float = -CHUNK_SIZE_METRES * CHUNKS_PER_AXIS * 0.5 + float(chunk_x) * CHUNK_SIZE_METRES
	var start_z: float = -CHUNK_SIZE_METRES * CHUNKS_PER_AXIS * 0.5 + float(chunk_z) * CHUNK_SIZE_METRES
	var heights := PackedFloat32Array()
	heights.resize(CELLS_PER_CHUNK * CELLS_PER_CHUNK)

	for z_index in range(CELLS_PER_CHUNK):
		for x_index in range(CELLS_PER_CHUNK):
			var world_x: float = start_x + float(x_index) * VOXEL_SIZE
			var world_z: float = start_z + float(z_index) * VOXEL_SIZE
			var raw_height: float = float(height_function.call(world_x + VOXEL_SIZE * 0.5, world_z + VOXEL_SIZE * 0.5))
			var block_height: float = maxf(VOXEL_SIZE, roundf(raw_height / VOXEL_SIZE) * VOXEL_SIZE)
			heights[z_index * CELLS_PER_CHUNK + x_index] = block_height

	for z_index in range(CELLS_PER_CHUNK):
		for x_index in range(CELLS_PER_CHUNK):
			var world_x: float = start_x + float(x_index) * VOXEL_SIZE
			var world_z: float = start_z + float(z_index) * VOXEL_SIZE
			var top_y: float = heights[z_index * CELLS_PER_CHUNK + x_index]
			var variation: float = 0.91 + float(posmod(x_index * 17 + z_index * 31 + chunk_x * 13 + chunk_z * 7, 13)) * 0.015
			var grass_color := Color(0.25, 0.61, 0.22) * variation
			var soil_color := Color(0.43, 0.29, 0.19) * variation

			_add_top_face(surface, world_x, top_y, world_z, grass_color)

			var left_height: float = _neighbor_height(heights, x_index - 1, z_index, world_x - VOXEL_SIZE, world_z + VOXEL_SIZE * 0.5, height_function)
			var right_height: float = _neighbor_height(heights, x_index + 1, z_index, world_x + VOXEL_SIZE, world_z + VOXEL_SIZE * 0.5, height_function)
			var back_height: float = _neighbor_height(heights, x_index, z_index - 1, world_x + VOXEL_SIZE * 0.5, world_z - VOXEL_SIZE, height_function)
			var front_height: float = _neighbor_height(heights, x_index, z_index + 1, world_x + VOXEL_SIZE * 0.5, world_z + VOXEL_SIZE, height_function)

			# Keep the uppermost block's sides visible even when adjacent
			# columns share the same height; the tiny seams define each cube.
			_add_vertical_faces(surface, Vector3(world_x + FACE_INSET, 0.0, world_z), Vector3(world_x + FACE_INSET, 0.0, world_z + VOXEL_SIZE), maxf(left_height, top_y - VOXEL_SIZE), top_y, soil_color, 0)
			_add_vertical_faces(surface, Vector3(world_x + VOXEL_SIZE - FACE_INSET, 0.0, world_z + VOXEL_SIZE), Vector3(world_x + VOXEL_SIZE - FACE_INSET, 0.0, world_z), maxf(right_height, top_y - VOXEL_SIZE), top_y, soil_color, 1)
			_add_vertical_faces(surface, Vector3(world_x + VOXEL_SIZE, 0.0, world_z + FACE_INSET), Vector3(world_x, 0.0, world_z + FACE_INSET), maxf(back_height, top_y - VOXEL_SIZE), top_y, soil_color, 2)
			_add_vertical_faces(surface, Vector3(world_x, 0.0, world_z + VOXEL_SIZE - FACE_INSET), Vector3(world_x + VOXEL_SIZE, 0.0, world_z + VOXEL_SIZE - FACE_INSET), maxf(front_height, top_y - VOXEL_SIZE), top_y, soil_color, 3)

	surface.generate_normals()
	var chunk_mesh := MeshInstance3D.new()
	chunk_mesh.name = "VoxelChunk_%02d_%02d" % [chunk_x, chunk_z]
	chunk_mesh.mesh = surface.commit()
	chunk_mesh.material_override = terrain_material
	add_child(chunk_mesh)


func _neighbor_height(heights: PackedFloat32Array, x_index: int, z_index: int, sample_x: float, sample_z: float, height_function: Callable) -> float:
	if x_index >= 0 and x_index < CELLS_PER_CHUNK and z_index >= 0 and z_index < CELLS_PER_CHUNK:
		return heights[z_index * CELLS_PER_CHUNK + x_index]
	var raw_height: float = float(height_function.call(sample_x, sample_z))
	return maxf(VOXEL_SIZE, roundf(raw_height / VOXEL_SIZE) * VOXEL_SIZE)


func _add_top_face(surface: SurfaceTool, x: float, y: float, z: float, color: Color) -> void:
	var inset: float = FACE_INSET
	var a := Vector3(x + inset, y, z + inset)
	var b := Vector3(x + inset, y, z + VOXEL_SIZE - inset)
	var c := Vector3(x + VOXEL_SIZE - inset, y, z + VOXEL_SIZE - inset)
	var d := Vector3(x + VOXEL_SIZE - inset, y, z + inset)
	_add_quad(surface, a, b, c, d, color)


func _add_vertical_faces(surface: SurfaceTool, bottom_a: Vector3, bottom_b: Vector3, low_y: float, high_y: float, color: Color, face_id: int) -> void:
	var row_y: float = low_y
	while row_y < high_y - 0.001:
		var next_y: float = minf(row_y + VOXEL_SIZE, high_y)
		var a := Vector3(bottom_a.x, row_y + FACE_INSET, bottom_a.z)
		var b := Vector3(bottom_b.x, row_y + FACE_INSET, bottom_b.z)
		var c := Vector3(bottom_b.x, next_y - FACE_INSET, bottom_b.z)
		var d := Vector3(bottom_a.x, next_y - FACE_INSET, bottom_a.z)
		var side_color: Color = color * (0.88 if face_id % 2 == 0 else 0.78)
		_add_quad(surface, a, b, c, d, side_color)
		row_y = next_y


func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.add_vertex(d)


func _build_river(height_function: Callable, river_center_function: Callable) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_extent: float = CHUNK_SIZE_METRES * CHUNKS_PER_AXIS * 0.5
	var row_count: int = int(half_extent * 2.0 / VOXEL_SIZE)
	var column_count: int = 8

	for row in range(row_count):
		var z: float = -half_extent + float(row) * VOXEL_SIZE
		var center_x: float = float(river_center_function.call(z))
		var water_y: float = float(height_function.call(center_x, z)) + 0.78
		for column in range(column_count):
			var x: float = center_x - float(column_count) * VOXEL_SIZE * 0.5 + float(column) * VOXEL_SIZE
			var color_variation: float = 0.92 + float(posmod(row * 7 + column * 3, 9)) * 0.018
			var water_color := Color(0.035, 0.48, 0.68) * color_variation
			_add_top_face(surface, x, water_y, z, water_color)

	surface.generate_normals()
	var river_mesh := MeshInstance3D.new()
	river_mesh.name = "VoxelRiver"
	river_mesh.mesh = surface.commit()
	river_mesh.material_override = water_material
	add_child(river_mesh)
