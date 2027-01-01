extends Node3D
## Chunk-batched, discovery-aware water surfaces with restrained animated styling.

const GRID = preload("res://scripts/world_hex_grid.gd")
const GENERATOR = preload("res://scripts/world_water_generator.gd")
const CELLS_PER_CHUNK := 48
const CORNERS := [
	Vector2(1.0, 0.0), Vector2(0.5, 0.8660254037844386),
	Vector2(-0.5, 0.8660254037844386), Vector2(-1.0, 0.0),
	Vector2(-0.5, -0.8660254037844386), Vector2(0.5, -0.8660254037844386)
]
# Ordered to match the physical edges of CORNERS, not the axial identity order.
const WATER_EDGE_NEIGHBORS := [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)
]

var height_sampler: Callable
var generator: RefCounted
var material: ShaderMaterial
var discovered_cells: Dictionary = {}
var cells_by_chunk: Dictionary = {}
var dirty_chunks: Dictionary = {}
var chunk_nodes: Dictionary = {}


func configure(sampler: Callable, world_seed: int) -> void:
	height_sampler = sampler
	generator = GENERATOR.new()
	generator.call("configure", world_seed)


func _ready() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform float time_seconds = 0.0;
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float ripple_a = sin(world_position.x * 8.0 + world_position.z * 3.0 + time_seconds * 0.75);
	float ripple_b = sin(world_position.z * 7.0 - world_position.x * 2.0 - time_seconds * 0.52);
	float ripple = (ripple_a + ripple_b) * 0.035;
	float fleck = sin(world_position.x * 29.0 + world_position.z * 23.0) * 0.018;
	vec3 deep_blue = vec3(0.035, 0.34, 0.49);
	vec3 shallow_teal = vec3(0.10, 0.61, 0.64);
	ALBEDO = mix(deep_blue, shallow_teal, clamp(0.48 + ripple + fleck, 0.0, 1.0));
	ALPHA = 1.0;
	ROUGHNESS = 0.55;
	SPECULAR = 0.0;
}
"""
	material = ShaderMaterial.new()
	material.shader = shader


func _process(_delta: float) -> void:
	if material != null:
		material.set_shader_parameter("time_seconds", float(Time.get_ticks_msec()) / 1000.0)
	_rebuild_one_dirty_chunk()


func set_cell_discovered(cell: Vector2i) -> void:
	var id := GRID.cell_id(cell)
	if discovered_cells.has(id):
		return
	discovered_cells[id] = cell
	var key := _chunk_key(cell)
	if not cells_by_chunk.has(key):
		cells_by_chunk[key] = {}
	cells_by_chunk[key][id] = cell
	dirty_chunks[key] = true


func _chunk_key(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CELLS_PER_CHUNK), floori(float(cell.y) / CELLS_PER_CHUNK))


func _rebuild_one_dirty_chunk() -> void:
	if dirty_chunks.is_empty():
		return
	var key: Vector2i = dirty_chunks.keys()[0]
	dirty_chunks.erase(key)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for cell_variant in cells_by_chunk.get(key, {}).values():
		var cell: Vector2i = cell_variant
		var center: Vector2 = GRID.cell_center(cell)
		var terrain_height := float(height_sampler.call(center.x, center.y))
		var water: Dictionary = generator.call("sample_water", cell, terrain_height)
		if water.is_empty():
			continue
		var radius := GRID.HEX_RADIUS_METRES - 0.002
		var base := vertices.size()
		var surface_y := float(water["surface_y"])
		var bottom_y := float(water["bottom_y"])
		vertices.append(Vector3(center.x, surface_y, center.y))
		normals.append(Vector3.UP)
		for corner in CORNERS:
			vertices.append(Vector3(center.x + corner.x * radius, surface_y, center.y + corner.y * radius))
			normals.append(Vector3.UP)
		for edge in range(6):
			indices.append(base)
			indices.append(base + 1 + ((edge + 1) % 6))
			indices.append(base + 1 + edge)

		# Give each water cell block-like depth down to the terrain surface.
		# Shared edges between equal-level water cells are omitted, leaving a
		# single connected top surface rather than internal blue partitions.
		for edge in range(6):
			var neighbor: Vector2i = cell + WATER_EDGE_NEIGHBORS[edge]
			var neighbor_center: Vector2 = GRID.cell_center(neighbor)
			var neighbor_height := float(height_sampler.call(neighbor_center.x, neighbor_center.y))
			var neighbor_water: Dictionary = generator.call("sample_water", neighbor, neighbor_height)
			if discovered_cells.has(GRID.cell_id(neighbor)) and not neighbor_water.is_empty() and absf(float(neighbor_water["surface_y"]) - surface_y) < 0.001:
				continue
			var a: Vector2 = CORNERS[edge]
			var b: Vector2 = CORNERS[(edge + 1) % 6]
			var ax := center.x + a.x * radius
			var az := center.y + a.y * radius
			var bx := center.x + b.x * radius
			var bz := center.y + b.y * radius
			var side_base := vertices.size()
			var side_normal := Vector3(bz - az, 0.0, ax - bx).normalized()
			vertices.append(Vector3(ax, bottom_y, az))
			vertices.append(Vector3(ax, surface_y, az))
			vertices.append(Vector3(bx, surface_y, bz))
			vertices.append(Vector3(bx, bottom_y, bz))
			for _vertex in range(4):
				normals.append(side_normal)
			indices.append(side_base)
			indices.append(side_base + 1)
			indices.append(side_base + 2)
			indices.append(side_base)
			indices.append(side_base + 2)
			indices.append(side_base + 3)

	var mesh := ArrayMesh.new()
	if not vertices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := chunk_nodes.get(key) as MeshInstance3D
	if instance == null or not is_instance_valid(instance):
		instance = MeshInstance3D.new()
		instance.name = "WaterChunk_%d_%d" % [key.x, key.y]
		instance.material_override = material
		add_child(instance)
		chunk_nodes[key] = instance
	instance.mesh = mesh
	instance.visible = not vertices.is_empty()



func sync_loaded_chunks(wanted: Dictionary) -> void:
	for key_variant in dirty_chunks.keys():
		if not wanted.has(key_variant):
			dirty_chunks.erase(key_variant)
	for key_variant in chunk_nodes.keys():
		var key: Vector2i = key_variant
		if not wanted.has(key):
			var old_node := chunk_nodes[key] as Node
			if is_instance_valid(old_node):
				old_node.queue_free()
			chunk_nodes.erase(key)
	for key_variant in wanted.keys():
		var key: Vector2i = key_variant
		if cells_by_chunk.has(key) and not chunk_nodes.has(key):
			dirty_chunks[key] = true


func get_diagnostics() -> Dictionary:
	var water_cells := 0
	for chunk_cells in cells_by_chunk.values():
		for cell_variant in chunk_cells.values():
			var cell: Vector2i = cell_variant
			var center: Vector2 = GRID.cell_center(cell)
			if not generator.call("sample_water", cell, float(height_sampler.call(center.x, center.y))).is_empty():
				water_cells += 1
	return {"discovered_cells": discovered_cells.size(), "rendered_water_cells": water_cells, "water_chunks": chunk_nodes.size()}
