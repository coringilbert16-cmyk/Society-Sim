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
	var builder: RefCounted = BUILDER.new()
	var mesh: ArrayMesh = builder.build_chunk(cells, Callable(a, "sample_height"))
	_check(builder.last_vertex_capacity == cells.size() * 31, "vertex buffers preallocate the proven per-cell maximum")
	_check(builder.last_index_capacity == cells.size() * 54, "index buffers preallocate the proven per-cell maximum")
	_check(mesh.get_surface_count() == 1, "cells combine into one mesh surface")
	if mesh.get_surface_count() > 0:
		var arrays: Array = mesh.surface_get_arrays(0)
		_check(not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty(), "combined mesh contains vertices")
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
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


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)
