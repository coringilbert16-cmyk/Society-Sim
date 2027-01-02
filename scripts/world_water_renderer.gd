extends Node3D
## Chunk-batched, discovery-aware continuous water surfaces.

const GRID = preload("res://scripts/world_hex_grid.gd")
const GENERATOR = preload("res://scripts/world_water_generator.gd")
const CELLS_PER_CHUNK := 48
const CORNERS := [
	Vector2(1.0, 0.0), Vector2(0.5, 0.8660254037844386),
	Vector2(-0.5, 0.8660254037844386), Vector2(-1.0, 0.0),
	Vector2(-0.5, -0.8660254037844386), Vector2(0.5, -0.8660254037844386)
]

var height_sampler: Callable
var generator: RefCounted
var material: ShaderMaterial
var discovered_cells: Dictionary = {}
var discovery_order: Array[Vector2i] = []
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
	float wave_a = sin(world_position.x * 1.7 + world_position.z * 1.1 + time_seconds * 0.85);
	float wave_b = sin(world_position.z * 2.2 - world_position.x * 1.3 - time_seconds * 0.63);
	VERTEX.y += (wave_a + wave_b) * 0.012;
}
void fragment() {
	float ripple_a = sin(world_position.x * 5.0 + world_position.z * 2.3 + time_seconds * 0.9);
	float ripple_b = sin(world_position.z * 4.2 - world_position.x * 1.8 - time_seconds * 0.67);
	float ripple = (ripple_a + ripple_b) * 0.035;
	float light_shift = sin(world_position.x * 1.4 + world_position.z * 1.7 + time_seconds * 0.28) * 0.025;
	vec3 deep_water = vec3(0.025, 0.30, 0.43);
	vec3 shallow_water = vec3(0.10, 0.57, 0.60);
	ALBEDO = mix(deep_water, shallow_water, clamp(0.48 + ripple + light_shift, 0.0, 1.0));
	ALPHA = 1.0;
	ROUGHNESS = 0.28;
	SPECULAR = 0.35;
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
	discovery_order.append(cell)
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

		# One shallow, continuous hex surface per wet cell. There are deliberately
		# no vertical side faces: water reads as fluid, not as stacked terrain.
		var radius := GRID.HEX_RADIUS_METRES + 0.006
		var surface_y := float(water["surface_y"])
		var base := vertices.size()
		vertices.append(Vector3(center.x, surface_y, center.y))
		normals.append(Vector3.UP)
		for corner in CORNERS:
			vertices.append(Vector3(center.x + corner.x * radius, surface_y, center.y + corner.y * radius))
			normals.append(Vector3.UP)
		for edge in range(6):
			indices.append(base)
			indices.append(base + 1 + ((edge + 1) % 6))
			indices.append(base + 1 + edge)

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
