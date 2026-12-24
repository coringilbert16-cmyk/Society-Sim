extends SceneTree

const GRID = preload("res://scripts/world_hex_grid.gd")
const GENERATOR = preload("res://scripts/world_terrain_generator.gd")
const BUILDER = preload("res://scripts/terrain_prototype_mesh_builder.gd")
var failures := 0


func _initialize() -> void:
	_check(is_equal_approx(GRID.HEX_WIDTH_METRES, 1.0 / 3.0), "hex width is one-third metre")
	_check(is_equal_approx(GRID.HEX_Z_STEP_METRES, 1.0 / 3.0), "axial Z step is one-third metre")
	_check(is_equal_approx(GRID.HEX_X_STEP_METRES, 1.0 / (2.0 * sqrt(3.0))), "flat-top X step preserves canonical mapping")
	var cell := Vector2i(-13, 27)
	var center: Vector2 = GRID.cell_center(cell)
	_check(GRID.world_to_hex(Vector3(center.x, 0.0, center.y)) == cell, "signed cell centers round-trip")
	var a: RefCounted = GENERATOR.new()
	var b: RefCounted = GENERATOR.new()
	a.configure(481516)
	b.configure(481516)
	_check(is_equal_approx(a.sample_height(center.x, center.y), b.sample_height(center.x, center.y)), "same seed yields deterministic terrain samples")
	var cells: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var builder = BUILDER.new()
	var mesh: ArrayMesh = builder.build_chunk(cells, Callable(a, "sample_height"))
	_check(builder.height_cache.is_empty(), "completed builder releases its per-chunk height cache")
	_check(builder.last_mesh_vertex_count > 0 and builder.last_mesh_index_count > 0, "builder preserves mesh counts after releasing packed buffers")
	_check(builder.last_mesh_payload_bytes > 0, "builder records mesh payload size before releasing packed buffers")
	var skirt_builder = BUILDER.new()
	var skirt_cells: Array[Vector2i] = [Vector2i.ZERO]
	var skirt_mesh: ArrayMesh = skirt_builder.build_chunk(skirt_cells, Callable(self, "_flat_height"))
	_check(skirt_builder.last_mesh_vertex_count >= 19, "chunk boundary emits uniquely owned skirts even when adjacent terrain is level")
	var mid_cells: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0)]
	var mid_lod_builder = BUILDER.new()
	var mid_lod_mesh: ArrayMesh = mid_lod_builder.build_chunk(mid_cells, Callable(a, "sample_height"), 2)
	_check(mid_lod_builder.last_mesh_vertex_count < builder.last_mesh_vertex_count, "2x distance LOD reduces generated vertices")
	var far_cells: Array[Vector2i] = [Vector2i.ZERO]
	var far_lod_builder = BUILDER.new()
	var far_lod_mesh: ArrayMesh = far_lod_builder.build_chunk(far_cells, Callable(a, "sample_height"), 4)
	_check(far_lod_builder.last_mesh_vertex_count < mid_lod_builder.last_mesh_vertex_count, "4x distance LOD further reduces generated vertices")
	_check(mid_lod_mesh.get_surface_count() == 1 and far_lod_mesh.get_surface_count() == 1, "distance LOD meshes retain combined surfaces")
	var incremental_builder = BUILDER.new()
	incremental_builder.begin_chunk(cells, Callable(a, "sample_height"))
	while not incremental_builder.process_chunk_step(1):
		pass
	var incremental_mesh: ArrayMesh = incremental_builder.finish_chunk()
	_check(incremental_builder.height_cache.is_empty(), "incremental builder releases its per-chunk height cache after completion")
	_check(incremental_mesh.get_surface_count() == mesh.get_surface_count(), "incremental builder produces the same surface count")
	if mesh.get_surface_count() > 0 and incremental_mesh.get_surface_count() > 0:
		var full_arrays: Array = mesh.surface_get_arrays(0)
		var incremental_arrays: Array = incremental_mesh.surface_get_arrays(0)
		_check((full_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array) == (incremental_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array), "incremental building preserves vertex geometry")
		_check((full_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array) == (incremental_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array), "incremental building preserves mesh topology")
		_check((full_arrays[Mesh.ARRAY_CUSTOM0] as PackedByteArray) == (incremental_arrays[Mesh.ARRAY_CUSTOM0] as PackedByteArray), "incremental building preserves compact vertex colors")
	_check(mesh.get_surface_count() == 1, "cells combine into one mesh surface")
	if mesh.get_surface_count() > 0:
		var arrays: Array = mesh.surface_get_arrays(0)
		_check(not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty(), "combined mesh contains vertices")
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		var compact_colors := arrays[Mesh.ARRAY_CUSTOM0] as PackedByteArray
		var surface_format := mesh.surface_get_format(0)
		_check((surface_format & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, "mesh stores terrain colors in custom vertex channel zero")
		_check((surface_format & Mesh.ARRAY_FORMAT_COLOR) == 0, "mesh does not retain full-width float vertex colors")
		_check(compact_colors.size() == vertices.size() * 4, "terrain colors use four bytes per vertex")
		_check(not indices.is_empty(), "combined mesh contains indexed triangles")
		_check(indices.size() % 3 == 0, "mesh index count is divisible into triangles")
		_check(vertices.size() < indices.size(), "indexed mesh reuses vertices across triangles")
		var indices_valid := true
		for index in indices:
			if index < 0 or index >= vertices.size():
				indices_valid = false
				break
		_check(indices_valid, "all mesh indices are non-negative and reference existing vertices")
	quit(1 if failures > 0 else 0)


func _flat_height(_x: float, _z: float) -> float:
	return 10.0


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)
