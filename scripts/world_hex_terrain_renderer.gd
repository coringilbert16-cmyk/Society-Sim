extends Node3D
## Live camera-centred chunk renderer. World state and Meeple perception remain external.

const BUILDER = preload("res://scripts/world_hex_terrain_mesh_builder.gd")
const GRASS_TEXTURE_PATH := "res://assets/terrain/grass.svg"
const DIRT_TEXTURE_PATH := "res://assets/terrain/dirt.svg"
const ROCK_TEXTURE_PATH := "res://assets/terrain/rock.svg"
const SNOW_TEXTURE_PATH := "res://assets/terrain/snow.svg"
const GRID = preload("res://scripts/world_hex_grid.gd")
const CELLS_PER_CHUNK := 48
const LOAD_RADIUS_METRES := 110.0
const RETAIN_RADIUS_METRES := 136.0
const MID_LOD_START_METRES := 32.0
const FAR_LOD_START_METRES := 60.0
const STREAM_INTERVAL := 0.25
const BUILD_BUDGET_USEC := 5000
const MAX_MEEPLES := 100
const BASE_BRIGHTNESS := 0.85
const TREE_UNILLUMINATED_BRIGHTNESS := 0.38
const VISION_BRIGHTNESS := 1.0
const MEEPLE_LIGHT_RADIUS := 5.0

var world_camera: Camera3D
var height_sampler: Callable
var illumination_source: Callable
var builder: RefCounted
var terrain_material: ShaderMaterial
var grass_texture: Texture2D
var dirt_texture: Texture2D
var rock_texture: Texture2D
var snow_texture: Texture2D
var loaded_chunks: Dictionary = {}
var chunk_lod_steps: Dictionary = {}
var chunk_payload_bytes: Dictionary = {}
var cell_states: Dictionary = {}
var cells_by_chunk: Dictionary = {}
var dirty_chunks: Dictionary = {}
var chunk_versions: Dictionary = {}
var active_chunk_version := 0
var pending_chunks: Array[Vector2i] = []
var active_chunk_key := Vector2i.ZERO
var active_chunk_lod_step := 1
var chunk_build_active := false
var stream_clock := 0.0
var total_chunks_built := 0
var total_chunks_released := 0
var total_mesh_payload_bytes := 0
var peak_mesh_payload_bytes := 0
var max_build_step_usec := 0
var tree_illumination_clock := 0.0
var tree_illumination_updates := 0


func configure(camera: Camera3D, sampler: Callable, illumination_provider: Callable) -> void:
	world_camera = camera
	height_sampler = sampler
	illumination_source = illumination_provider


func _ready() -> void:
	builder = BUILDER.new()
	_create_shared_material()
	_refresh_streaming()


func _process(delta: float) -> void:
	if world_camera == null or not is_instance_valid(world_camera):
		return
	_update_illumination()
	stream_clock += delta
	if stream_clock >= STREAM_INTERVAL:
		stream_clock = 0.0
		_refresh_streaming()
	_process_chunk_build()


func _create_shared_material() -> void:
	grass_texture = _load_image_texture(GRASS_TEXTURE_PATH)
	dirt_texture = _load_image_texture(DIRT_TEXTURE_PATH)
	rock_texture = _load_image_texture(ROCK_TEXTURE_PATH)
	snow_texture = _load_image_texture(SNOW_TEXTURE_PATH)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, unshaded;
varying vec3 world_position;
varying vec4 vertex_tint;
varying vec3 world_normal;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float texture_scale = 1.0;
uniform int meeple_count = 0;
uniform float base_brightness = 0.85;
uniform float vision_brightness = 1.0;
uniform float meeple_light_radius = 5.0;
uniform vec4 meeple_positions[100];
uniform vec4 meeple_vision[100];
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vertex_tint = COLOR;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	float brightness = base_brightness;
	bool inside_vision = false;
	bool inside_meeple_light = false;
	for (int i = 0; i < 100; i++) {
		if (i >= meeple_count) {
			break;
		}
		vec2 offset = world_position.xz - meeple_positions[i].xy;
		float distance_to_meeple = length(offset);
		if (distance_to_meeple <= meeple_light_radius) {
			brightness = 1.0;
			inside_meeple_light = true;
			break;
		}
		float vision_range = meeple_vision[i].z;
		if (distance_to_meeple <= vision_range && distance_to_meeple > 0.0001) {
			vec2 direction = normalize(meeple_vision[i].xy);
			float facing_dot = dot(direction, normalize(offset));
			if (facing_dot >= meeple_vision[i].w) {
				brightness = max(brightness, vision_brightness);
				inside_vision = true;
				break;
			}
		}
	}
	vec3 blend_weights = pow(abs(normalize(world_normal)), vec3(4.0));
	blend_weights /= max(dot(blend_weights, vec3(1.0)), 0.0001);
	vec2 uv_x = world_position.zy * texture_scale;
	vec2 uv_y = world_position.xz * texture_scale;
	vec2 uv_z = world_position.xy * texture_scale;
	vec3 terrain_rgb = max(vertex_tint.rgb, vec3(0.0));
	vec3 sampled_texture;
	if (terrain_rgb.r > 0.82 && terrain_rgb.g > 0.84 && terrain_rgb.b > 0.86) {
		sampled_texture = texture(snow_texture, uv_x).rgb * blend_weights.x
			+ texture(snow_texture, uv_y).rgb * blend_weights.y
			+ texture(snow_texture, uv_z).rgb * blend_weights.z;
	} else if (terrain_rgb.g > terrain_rgb.r * 1.15 && terrain_rgb.g > terrain_rgb.b * 1.3) {
		sampled_texture = texture(grass_texture, uv_x).rgb * blend_weights.x
			+ texture(grass_texture, uv_y).rgb * blend_weights.y
			+ texture(grass_texture, uv_z).rgb * blend_weights.z;
	} else if (terrain_rgb.r > terrain_rgb.g * 1.15 && terrain_rgb.g > terrain_rgb.b * 1.05) {
		sampled_texture = texture(dirt_texture, uv_x).rgb * blend_weights.x
			+ texture(dirt_texture, uv_y).rgb * blend_weights.y
			+ texture(dirt_texture, uv_z).rgb * blend_weights.z;
	} else {
		sampled_texture = texture(rock_texture, uv_x).rgb * blend_weights.x
			+ texture(rock_texture, uv_y).rgb * blend_weights.y
			+ texture(rock_texture, uv_z).rgb * blend_weights.z;
	}
	float discovery_visibility = (inside_vision || inside_meeple_light) ? 1.0 : vertex_tint.a;
	ALBEDO = sampled_texture * mix(vec3(1.0), terrain_rgb, 0.12) * brightness * discovery_visibility;
	ROUGHNESS = 1.0;
}
"""
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	terrain_material.set_shader_parameter("grass_texture", grass_texture)
	terrain_material.set_shader_parameter("dirt_texture", dirt_texture)
	terrain_material.set_shader_parameter("rock_texture", rock_texture)
	terrain_material.set_shader_parameter("snow_texture", snow_texture)
	terrain_material.set_shader_parameter("texture_scale", 1.0)
	terrain_material.set_shader_parameter("base_brightness", BASE_BRIGHTNESS)
	terrain_material.set_shader_parameter("vision_brightness", VISION_BRIGHTNESS)
	terrain_material.set_shader_parameter("meeple_light_radius", MEEPLE_LIGHT_RADIUS)


## Called only by the world's Meeple-driven discovery state machine.
## Unknown cells are absent from cell_states and therefore cannot be rendered.
func set_cell_state(cell: Vector2i, remembered: bool) -> void:
	var cell_id := GRID.cell_id(cell)
	var is_new_cell := not cell_states.has(cell_id)
	if not is_new_cell and bool(cell_states[cell_id].get("remembered", false)) == remembered:
		return
	cell_states[cell_id] = {"cell": cell, "remembered": remembered}
	# Active/Remembered is presentation state, not terrain geometry. The base
	# mesh keeps remembered alpha; the shared shader brightens cells currently
	# inside a Meeple's vision cone or 5 m light footprint. Only first discovery
	# adds geometry and therefore dirties the containing chunk.
	if not is_new_cell:
		return
	var chunk_key := _cell_chunk_key(cell)
	if not cells_by_chunk.has(chunk_key):
		cells_by_chunk[chunk_key] = {}
	cells_by_chunk[chunk_key][cell_id] = cell
	dirty_chunks[chunk_key] = true
	chunk_versions[chunk_key] = int(chunk_versions.get(chunk_key, 0)) + 1


func is_cell_remembered(cell: Vector2i) -> bool:
	var state: Dictionary = cell_states.get(GRID.cell_id(cell), {})
	return bool(state.get("remembered", false))


func _render_base_cell_as_remembered(_cell: Vector2i) -> bool:
	# Observation brightness is evaluated dynamically by the terrain shader.
	# Keeping a stable dim base avoids rebuilding terrain for state transitions.
	return true


func _cell_chunk_key(cell: Vector2i) -> Vector2i:
	return Vector2i(
		floori(float(cell.x) / float(CELLS_PER_CHUNK)),
		floori(float(cell.y) / float(CELLS_PER_CHUNK))
	)


func _get_discovered_cells_for_chunk(key: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var indexed_cells: Dictionary = cells_by_chunk.get(key, {})
	for cell_variant in indexed_cells.values():
		var cell: Vector2i = cell_variant
		cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y)
	)
	return cells


func _load_image_texture(path: String) -> Texture2D:
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("Unable to load imported terrain texture: %s" % path)
	return texture


func _update_illumination() -> void:
	var positions := PackedVector4Array()
	var vision := PackedVector4Array()
	positions.resize(MAX_MEEPLES)
	vision.resize(MAX_MEEPLES)
	var sources: Array = illumination_source.call() if illumination_source.is_valid() else []
	var count := mini(sources.size(), MAX_MEEPLES)
	for i in range(count):
		var source: Dictionary = sources[i]
		var source_position: Vector3 = source.get("position", Vector3.ZERO)
		var direction: Vector3 = source.get("direction", Vector3.FORWARD)
		direction.y = 0.0
		if direction.length_squared() < 0.0001:
			direction = Vector3.FORWARD
		direction = direction.normalized()
		var range_metres := maxf(0.0, float(source.get("range", 0.0)))
		var angle_degrees := clampf(float(source.get("angle_degrees", 110.0)), 0.0, 360.0)
		positions[i] = Vector4(source_position.x, source_position.z, MEEPLE_LIGHT_RADIUS, 0.0)
		vision[i] = Vector4(direction.x, direction.z, range_metres, cos(deg_to_rad(angle_degrees * 0.5)))
	terrain_material.set_shader_parameter("meeple_count", count)
	terrain_material.set_shader_parameter("meeple_positions", positions)
	terrain_material.set_shader_parameter("meeple_vision", vision)
	tree_illumination_clock += get_process_delta_time()
	if tree_illumination_clock >= 0.2:
		tree_illumination_clock = 0.0
		_update_tree_illumination(sources)


## GLB tree materials use normal scene lighting by default, which bypasses the
## terrain's vision shader. Convert each tree's imported StandardMaterial3D
## surfaces to unshaded duplicates once, retaining their textures and colors,
## then apply the same shared Meeple vision/light test as the terrain.
func _update_tree_illumination(sources: Array) -> void:
	for tree_variant in get_tree().get_nodes_in_group("vision_illuminated_tree"):
		var tree_root := tree_variant as Node3D
		if tree_root == null or not is_instance_valid(tree_root):
			continue
		var illuminated := false
		for source_variant in sources:
			var source: Dictionary = source_variant
			var source_position: Vector3 = source.get("position", Vector3.ZERO)
			var offset := Vector2(tree_root.global_position.x - source_position.x, tree_root.global_position.z - source_position.z)
			var distance_to_meeple := offset.length()
			if distance_to_meeple <= MEEPLE_LIGHT_RADIUS:
				illuminated = true
				break
			var vision_range := maxf(0.0, float(source.get("range", 0.0)))
			if distance_to_meeple <= vision_range and distance_to_meeple > 0.0001:
				var direction: Vector3 = source.get("direction", Vector3.FORWARD)
				var facing := Vector2(direction.x, direction.z)
				if facing.length_squared() < 0.0001:
					facing = Vector2(0.0, -1.0)
				else:
					facing = facing.normalized()
				var angle_degrees := clampf(float(source.get("angle_degrees", 110.0)), 0.0, 360.0)
				if facing.dot(offset / distance_to_meeple) >= cos(deg_to_rad(angle_degrees * 0.5)):
					illuminated = true
					break
		var brightness := VISION_BRIGHTNESS if illuminated else TREE_UNILLUMINATED_BRIGHTNESS
		var mesh_nodes: Array[Node] = []
		if tree_root is MeshInstance3D:
			mesh_nodes.append(tree_root)
		mesh_nodes.append_array(tree_root.find_children("*", "MeshInstance3D", true, false))
		for mesh_node in mesh_nodes:
			var mesh_instance := mesh_node as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			if not mesh_instance.has_meta("tree_illumination_materials"):
				var material_entries: Array[Dictionary] = []
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var original_material := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
					if original_material == null:
						continue
					var vision_material := original_material.duplicate() as StandardMaterial3D
					vision_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mesh_instance.set_surface_override_material(surface_index, vision_material)
					material_entries.append({
						"material": vision_material,
						"base_color": original_material.albedo_color
					})
				mesh_instance.set_meta("tree_illumination_materials", material_entries)
			var cached_entries: Array = mesh_instance.get_meta("tree_illumination_materials", [])
			for entry_variant in cached_entries:
				var entry: Dictionary = entry_variant
				var material := entry.get("material") as StandardMaterial3D
				if material != null:
					var base_color: Color = entry.get("base_color", Color.WHITE)
					material.albedo_color = Color(base_color.r * brightness, base_color.g * brightness, base_color.b * brightness, base_color.a)
		tree_illumination_updates += 1
	_update_wildlife_illumination(sources)


## Wildlife visuals inherit the discovery state of the terrain cell beneath them.
## Undiscovered terrain has no renderable ground, remembered terrain is dim,
## and currently active terrain is fully lit.
func _update_wildlife_illumination(_sources: Array) -> void:
	for mob_variant in get_tree().get_nodes_in_group("terrain_discovered_wildlife"):
		var mob_root := mob_variant as Node3D
		if mob_root == null or not is_instance_valid(mob_root):
			continue
		var visibility_state := _get_wildlife_terrain_visibility(mob_root.global_position, cell_states)
		mob_root.visible = bool(visibility_state.get("visible", false))
		if mob_root.visible:
			_set_wildlife_brightness(mob_root, float(visibility_state.get("brightness", 1.0)))


static func _get_wildlife_terrain_visibility(position: Vector3, known_cells: Dictionary) -> Dictionary:
	var cell: Vector2i = GRID.world_to_hex(position)
	var state: Dictionary = known_cells.get(GRID.cell_id(cell), {})
	if state.is_empty():
		return {"visible": false, "brightness": 0.0}
	var remembered := bool(state.get("remembered", false))
	return {
		"visible": true,
		"brightness": 0.42 if remembered else 1.0
	}


func _set_wildlife_brightness(root_node: Node3D, brightness: float) -> void:
	var mesh_nodes: Array[Node] = []
	if root_node is MeshInstance3D:
		mesh_nodes.append(root_node)
	mesh_nodes.append_array(root_node.find_children("*", "MeshInstance3D", true, false))
	for mesh_node in mesh_nodes:
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if not mesh_instance.has_meta("wildlife_terrain_materials"):
			var material_entries: Array[Dictionary] = []
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var original_material := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
				if original_material == null:
					continue
				var terrain_material_copy := original_material.duplicate() as StandardMaterial3D
				terrain_material_copy.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mesh_instance.set_surface_override_material(surface_index, terrain_material_copy)
				material_entries.append({
					"material": terrain_material_copy,
					"base_color": original_material.albedo_color
				})
			mesh_instance.set_meta("wildlife_terrain_materials", material_entries)
		var cached_entries: Array = mesh_instance.get_meta("wildlife_terrain_materials", [])
		for entry_variant in cached_entries:
			var entry: Dictionary = entry_variant
			var material := entry.get("material") as StandardMaterial3D
			if material != null:
				var base_color: Color = entry.get("base_color", Color.WHITE)
				material.albedo_color = Color(
					base_color.r * brightness,
					base_color.g * brightness,
					base_color.b * brightness,
					base_color.a
				)


func _lod_step(distance_metres: float) -> int:
	if distance_metres < MID_LOD_START_METRES:
		return 1
	if distance_metres < FAR_LOD_START_METRES:
		return 2
	if distance_metres < 90.0:
		return 4
	return 8


func _chunk_center(key: Vector2i) -> Vector2:
	var cell := Vector2i(key.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), key.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1))
	return GRID.cell_center(cell)


func _refresh_streaming() -> void:
	var camera_position := world_camera.global_position
	var camera_ground := Vector2(camera_position.x, camera_position.z)
	var center_cell: Vector2i = GRID.world_to_hex(camera_position)
	var chunk_radius := int(ceil(LOAD_RADIUS_METRES / (GRID.HEX_X_STEP_METRES * CELLS_PER_CHUNK))) + 2
	var wanted: Dictionary = {}
	for q_offset in range(-chunk_radius, chunk_radius + 1):
		for r_offset in range(-chunk_radius, chunk_radius + 1):
			var key := Vector2i(
				floori(float(center_cell.x + q_offset * CELLS_PER_CHUNK) / CELLS_PER_CHUNK),
				floori(float(center_cell.y + r_offset * CELLS_PER_CHUNK) / CELLS_PER_CHUNK)
			)
			if _chunk_center(key).distance_to(camera_ground) <= LOAD_RADIUS_METRES + 14.0:
				wanted[key] = true

	for key_variant in loaded_chunks.keys():
		var key: Vector2i = key_variant
		if _chunk_center(key).distance_to(camera_ground) > RETAIN_RADIUS_METRES + 14.0:
			var old_node: Node = loaded_chunks[key]
			if is_instance_valid(old_node):
				old_node.queue_free()
			total_mesh_payload_bytes -= int(chunk_payload_bytes.get(key, 0))
			chunk_payload_bytes.erase(key)
			loaded_chunks.erase(key)
			chunk_lod_steps.erase(key)
			total_chunks_released += 1

	var candidates: Array[Vector2i] = []
	for key_variant in wanted.keys():
		var key: Vector2i = key_variant
		if not loaded_chunks.has(key) or dirty_chunks.has(key):
			if not (chunk_build_active and key == active_chunk_key):
				candidates.append(key)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_center(a).distance_squared_to(camera_ground) < _chunk_center(b).distance_squared_to(camera_ground)
	)
	pending_chunks.clear()
	pending_chunks.append_array(candidates)


func _process_chunk_build() -> void:
	if not chunk_build_active:
		while not pending_chunks.is_empty():
			var next_key: Vector2i = pending_chunks.pop_front()
			if loaded_chunks.has(next_key) and not dirty_chunks.has(next_key):
				continue
			_start_chunk_build(next_key)
			break
	if not chunk_build_active:
		return
	var started := Time.get_ticks_usec()
	var finished: bool = builder.process_chunk_step(BUILD_BUDGET_USEC)
	max_build_step_usec = maxi(max_build_step_usec, Time.get_ticks_usec() - started)
	if finished:
		var mesh: ArrayMesh = builder.finish_chunk()
		_finish_chunk(active_chunk_key, mesh)
		chunk_build_active = false


func _start_chunk_build(key: Vector2i) -> void:
	# Build exact discovered hexes only. Coarsening cells into larger LOD hexes
	# would expose terrain outside the Meeple-revealed footprint.
	var cells := _get_discovered_cells_for_chunk(key)
	active_chunk_key = key
	active_chunk_lod_step = 1
	active_chunk_version = int(chunk_versions.get(key, 0))
	chunk_build_active = true
	builder.begin_chunk(cells, height_sampler, 1, Callable(self, "_render_base_cell_as_remembered"))


func _finish_chunk(key: Vector2i, mesh: ArrayMesh) -> void:
	var instance := MeshInstance3D.new()
	instance.name = "TerrainChunk_%d_%d" % [key.x, key.y]
	instance.mesh = mesh
	instance.material_override = terrain_material
	add_child(instance)
	if loaded_chunks.has(key):
		var previous: Node = loaded_chunks[key]
		if is_instance_valid(previous):
			previous.queue_free()
		total_mesh_payload_bytes -= int(chunk_payload_bytes.get(key, 0))
	loaded_chunks[key] = instance
	chunk_lod_steps[key] = active_chunk_lod_step
	if int(chunk_versions.get(key, 0)) == active_chunk_version:
		dirty_chunks.erase(key)
	var payload := int(builder.last_mesh_payload_bytes)
	chunk_payload_bytes[key] = payload
	total_mesh_payload_bytes += payload
	peak_mesh_payload_bytes = maxi(peak_mesh_payload_bytes, total_mesh_payload_bytes)
	total_chunks_built += 1


func get_batch_count() -> int:
	return loaded_chunks.size()


func get_diagnostics() -> Dictionary:
	return {
		"renderer": "live_camera_centered_hex_chunks",
		"loaded_chunks": loaded_chunks.size(),
		"discovered_render_cells": cell_states.size(),
		"indexed_discovery_chunks": cells_by_chunk.size(),
		"dirty_discovery_chunks": dirty_chunks.size(),
		"pending_chunks": pending_chunks.size(),
		"active_chunk_build": chunk_build_active,
		"chunks_built": total_chunks_built,
		"chunks_released": total_chunks_released,
		"lod_chunks_1x": _count_lod(1),
		"lod_chunks_2x": _count_lod(2),
		"lod_chunks_4x": _count_lod(4),
		"lod_chunks_8x": _count_lod(8),
		"mesh_payload_mb": float(total_mesh_payload_bytes) / 1048576.0,
		"peak_mesh_payload_mb": float(peak_mesh_payload_bytes) / 1048576.0,
		"max_build_step_ms": float(max_build_step_usec) / 1000.0,
		"base_brightness": BASE_BRIGHTNESS,
		"tree_unilluminated_brightness": TREE_UNILLUMINATED_BRIGHTNESS,
		"vision_brightness": VISION_BRIGHTNESS,
		"meeple_light_radius_m": MEEPLE_LIGHT_RADIUS,
		"tree_illumination_updates": tree_illumination_updates,
	}


func _count_lod(step: int) -> int:
	var count := 0
	for value in chunk_lod_steps.values():
		if int(value) == step:
			count += 1
	return count
