extends SceneTree

const GRID = preload("res://scripts/world_hex_grid.gd")
const GENERATOR = preload("res://scripts/world_terrain_generator.gd")
const BUILDER = preload("res://scripts/world_hex_terrain_mesh_builder.gd")
const RENDERER = preload("res://scripts/world_hex_terrain_renderer.gd")
var failures := 0


func _initialize() -> void:
	_check(is_equal_approx(GRID.HEX_WIDTH_METRES, 1.0 / 3.0), "hex width is one-third metre")
	_check(is_equal_approx(GRID.HEX_Z_STEP_METRES, 1.0 / 3.0), "axial Z step is one-third metre")
	_check(is_equal_approx(GRID.HEX_X_STEP_METRES, 1.0 / (2.0 * sqrt(3.0))), "flat-top X step preserves canonical mapping")
	var discovered_chunk_keys := RENDERER._get_discovered_chunk_keys({
		Vector2i.ZERO: true,
		Vector2i(120, -85): true,
		Vector2i(-240, 310): true
	})
	_check(discovered_chunk_keys.size() == 3, "renderer retains every discovered chunk regardless of camera distance")
	_check(discovered_chunk_keys.has(Vector2i(120, -85)) and discovered_chunk_keys.has(Vector2i(-240, 310)), "distant discovered chunks remain in the render workload")
	_check(discovered_chunk_keys[0] == Vector2i(-240, 310), "discovered chunk keys are sorted deterministically")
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
	var flat_builder = BUILDER.new()
	var flat_mesh: ArrayMesh = flat_builder.build_chunk([Vector2i.ZERO], Callable(self, "_flat_height"))
	_check(flat_builder.last_mesh_vertex_count == 6, "flat hex top uses six corner vertices without a redundant center vertex")
	_check(flat_builder.last_mesh_index_count == 12, "flat hex top uses four indexed triangles")
	_check(flat_mesh.get_surface_count() == 1, "optimized flat hex retains one combined mesh surface")
	_check(RENDERER._should_preempt_active_chunk(60.0, 30.0), "active chunk yields when a queued chunk is substantially nearer")
	_check(not RENDERER._should_preempt_active_chunk(50.0, 40.0), "active chunk is retained when the distance advantage is small")
	_check(not RENDERER._should_preempt_active_chunk(40.0, 30.0), "active chunk is retained when the relative distance advantage is small")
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
		_check((full_arrays[Mesh.ARRAY_COLOR] as PackedColorArray) == (incremental_arrays[Mesh.ARRAY_COLOR] as PackedColorArray), "incremental building preserves standard vertex colors")
	_check(mesh.get_surface_count() == 1, "cells combine into one mesh surface")
	if mesh.get_surface_count() > 0:
		var arrays: Array = mesh.surface_get_arrays(0)
		_check(not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty(), "combined mesh contains vertices")
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		var vertex_colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		var surface_format := mesh.surface_get_format(0)
		_check((surface_format & Mesh.ARRAY_FORMAT_COLOR) != 0, "mesh stores terrain colors in the standard vertex-color channel")
		_check((surface_format & Mesh.ARRAY_FORMAT_CUSTOM0) == 0, "mesh does not use custom vertex channel zero for terrain colors")
		_check(vertex_colors.size() == vertices.size(), "each terrain vertex has one standard vertex color")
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
	return 1.0


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)
