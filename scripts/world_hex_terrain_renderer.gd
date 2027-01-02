extends Node3D
## Live camera-centred chunk renderer. World state and Meeple perception remain external.

const BUILDER = preload("res://scripts/world_hex_terrain_mesh_builder.gd")
const WATER_RENDERER = preload("res://scripts/world_water_renderer.gd")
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
const ACTIVE_PREEMPT_MIN_DISTANCE_ADVANTAGE_METRES := 24.0
const MAX_MEEPLES := 100

var world_camera: Camera3D
var height_sampler: Callable
var illumination_source: Callable
var builder: RefCounted
var terrain_material: ShaderMaterial
var water_renderer: Node3D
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
var last_chunk_step_usec := 0
var last_chunk_finalize_usec := 0
var max_chunk_finalize_usec := 0
var active_chunk_cell_count := 0
var last_chunk_cell_count := 0
var total_cells_built := 0
var active_chunk_requested_at_usec := 0
var chunk_requested_at_usec: Dictionary = {}
var last_chunk_queue_wait_usec := 0
var max_chunk_queue_wait_usec := 0
var total_chunk_queue_wait_usec := 0
var completed_chunk_queue_wait_samples := 0
var chunks_completed_since_report := 0
var chunk_completion_window_usec := Time.get_ticks_usec()
var last_chunks_per_second := 0.0
var max_pending_chunks := 0
var total_chunk_builds_cancelled := 0
var wildlife_illumination_last_usec := 0
var wildlife_illumination_max_usec := 0
var wildlife_illumination_total_usec := 0
var wildlife_illumination_samples := 0


func configure(camera: Camera3D, sampler: Callable, illumination_provider: Callable) -> void:
	world_camera = camera
	height_sampler = sampler
	illumination_source = illumination_provider


func _ready() -> void:
	builder = BUILDER.new()
	_create_shared_material()
	water_renderer = WATER_RENDERER.new() as Node3D
	water_renderer.name = "WaterSurfaceRenderer"
	water_renderer.call("configure", height_sampler, 481516)
	add_child(water_renderer)
	_refresh_streaming()


func _process(delta: float) -> void:
	if world_camera == null or not is_instance_valid(world_camera):
		return
	var illumination_started := Time.get_ticks_usec()
	_update_illumination()
	wildlife_illumination_last_usec = Time.get_ticks_usec() - illumination_started
	wildlife_illumination_max_usec = maxi(wildlife_illumination_max_usec, wildlife_illumination_last_usec)
	wildlife_illumination_total_usec += wildlife_illumination_last_usec
	wildlife_illumination_samples += 1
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
render_mode unshaded, cull_disabled;
varying vec3 world_position;
varying vec4 vertex_tint;
varying vec3 world_normal;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float texture_scale = 1.0;
uniform int meeple_count = 0;
uniform vec4 meeple_vision[100];
uniform vec4 meeple_positions[100];
uniform int local_light_count = 0;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float sun_energy = 0.0;
uniform float ambient_energy = 0.7;
uniform vec4 local_light_positions[100];
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vertex_tint = COLOR;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
		bool inside_vision = false;
	bool inside_local_light = false;
	bool vision_outline = false;
	for (int i = 0; i < 100; i++) {
		if (i >= meeple_count) {
			break;
		}
		vec2 offset = world_position.xz - meeple_positions[i].xy;
		float distance_to_meeple = length(offset);
		float vision_range = meeple_vision[i].z;
		if (distance_to_meeple <= vision_range && distance_to_meeple > 0.0001) {
			vec2 direction = normalize(meeple_vision[i].xy);
			float facing_dot = dot(direction, normalize(offset));
			float cone_edge = meeple_vision[i].w;
			if (facing_dot >= cone_edge) {
				inside_vision = true;
			}
			if (facing_dot >= cone_edge && abs(distance_to_meeple - vision_range) <= 0.12) {
				vision_outline = true;
			}
			if (distance_to_meeple <= vision_range && abs(facing_dot - cone_edge) <= 0.008) {
				vision_outline = true;
			}
		}
	}
	float local_light_energy = 0.0;
	for (int i = 0; i < 100; i++) {
		if (i >= local_light_count) {
			break;
		}
		vec3 light_position = local_light_positions[i].xyz;
		float light_radius = max(local_light_positions[i].w, 0.001);
		float distance_to_light = distance(world_position, light_position);
		float normalized_distance = clamp(distance_to_light / light_radius, 0.0, 1.0);
		float falloff = 1.0 - smoothstep(0.0, 1.0, normalized_distance);
		local_light_energy += falloff * 0.8;
		inside_local_light = inside_local_light || falloff > 0.001;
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
	// Discovery controls whether geometry exists, not its lighting. Remembered
	// terrain must receive the same ambient/directional illumination as other
	// world surfaces rather than being permanently multiplied by its alpha.
	vec3 terrain_color = sampled_texture * mix(vec3(1.0), terrain_rgb, 0.12);
	float direct_sun = max(dot(normalize(world_normal), normalize(sun_direction)), 0.0) * sun_energy;
	float illumination = max(0.08, ambient_energy + direct_sun + local_light_energy);
	ALBEDO = vision_outline ? vec3(1.0) : terrain_color * illumination;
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
	terrain_material.set_shader_parameter("ambient_energy", 0.7)
	terrain_material.set_shader_parameter("sun_energy", 0.0)
	terrain_material.set_shader_parameter("sun_direction", Vector3.UP)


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
	# inside a Meeple's vision cone. Only first discovery
	# adds geometry and therefore dirties the containing chunk.
	if not is_new_cell:
		return
	var chunk_key := _cell_chunk_key(cell)
	if not cells_by_chunk.has(chunk_key):
		cells_by_chunk[chunk_key] = {}
	cells_by_chunk[chunk_key][cell_id] = cell
	if water_renderer != null:
		water_renderer.call("set_cell_discovered", cell)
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
	# SVG imports are not always available when a SceneTree test is launched
	# directly with --script. Prefer the imported artwork, but keep a textured
	# fallback so headless integration tests and first-run projects can render.
	if ResourceLoader.exists(path, "Texture2D"):
		var texture := load(path) as Texture2D
		if texture != null:
			return texture
	return _create_fallback_texture(path.get_file().get_basename())


func _create_fallback_texture(kind: String) -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var base := Color(0.40, 0.58, 0.22)
	match kind:
		"grass":
			base = Color(0.52, 0.68, 0.25)
		"dirt":
			base = Color(0.42, 0.29, 0.18)
		"rock":
			base = Color(0.48, 0.51, 0.50)
		"snow":
			base = Color(0.82, 0.89, 0.94)
	for y in range(64):
		for x in range(64):
			var variation := 0.88 + float((x * 17 + y * 31 + x * y) % 19) / 100.0
			image.set_pixel(x, y, Color(base.r * variation, base.g * variation, base.b * variation, 1.0))
	return ImageTexture.create_from_image(image)


func _update_illumination() -> void:
	var vision := PackedVector4Array()
	var meeple_positions := PackedVector4Array()
	var light_positions := PackedVector4Array()
	vision.resize(MAX_MEEPLES)
	meeple_positions.resize(MAX_MEEPLES)
	light_positions.resize(MAX_MEEPLES)
	var sources: Array = illumination_source.call() if illumination_source.is_valid() else []
	var meeple_count := 0
	var local_light_count := 0
	var ambient_energy := 0.7
	var sun_energy := 0.0
	var sun_direction := Vector3.UP
	for source_variant in sources:
		var source: Dictionary = source_variant
		var source_type := str(source.get("source_type", "vision"))
		if source_type == "ambient":
			ambient_energy = clampf(float(source.get("energy", 0.7)), 0.08, 1.5)
			sun_energy = clampf(float(source.get("sun_energy", 0.0)), 0.0, 1.5)
			sun_direction = source.get("sun_direction", Vector3.UP)
			continue
		var source_position: Vector3 = source.get("position", Vector3.ZERO)
		if source_type == "local_light":
			if local_light_count >= MAX_MEEPLES:
				continue
			light_positions[local_light_count] = Vector4(source_position.x, source_position.y, source_position.z, maxf(0.0, float(source.get("range", 0.0))))
			local_light_count += 1
			continue
		if meeple_count >= MAX_MEEPLES:
			continue
		var direction: Vector3 = source.get("direction", Vector3.FORWARD)
		direction.y = 0.0
		if direction.length_squared() < 0.0001:
			direction = Vector3.FORWARD
		direction = direction.normalized()
		var range_metres := maxf(0.0, float(source.get("range", 0.0)))
		var angle_degrees := clampf(float(source.get("angle_degrees", 110.0)), 0.0, 360.0)
		vision[meeple_count] = Vector4(direction.x, direction.z, range_metres, cos(deg_to_rad(angle_degrees * 0.5)))
		meeple_positions[meeple_count] = Vector4(source_position.x, source_position.z, 0.0, 0.0)
		meeple_count += 1
	terrain_material.set_shader_parameter("meeple_count", meeple_count)
	terrain_material.set_shader_parameter("meeple_vision", vision)
	terrain_material.set_shader_parameter("meeple_positions", meeple_positions)
	terrain_material.set_shader_parameter("local_light_count", local_light_count)
	terrain_material.set_shader_parameter("local_light_positions", light_positions)
	terrain_material.set_shader_parameter("ambient_energy", ambient_energy)
	terrain_material.set_shader_parameter("sun_energy", sun_energy)
	terrain_material.set_shader_parameter("sun_direction", sun_direction)
	_update_wildlife_illumination()


## Wildlife visuals inherit the discovery state of the terrain cell beneath them.
## Undiscovered terrain is hidden, remembered terrain is dim, and active terrain is fully visible.
func _update_wildlife_illumination() -> void:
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

	if water_renderer != null:
		water_renderer.call("sync_loaded_chunks", wanted)

	# A partially built chunk outside the current camera load radius cannot
	# become visible in this streaming window. Stop spending the frame budget
	# on it and let the newly ranked wanted set take over.
	if chunk_build_active and not wanted.has(active_chunk_key):
		builder.cancel_chunk()
		chunk_requested_at_usec.erase(active_chunk_key)
		active_chunk_requested_at_usec = 0
		active_chunk_cell_count = 0
		chunk_build_active = false
		total_chunk_builds_cancelled += 1

	var candidates: Array[Vector2i] = []
	for key_variant in wanted.keys():
		var key: Vector2i = key_variant
		if not loaded_chunks.has(key) or dirty_chunks.has(key):
			if not (chunk_build_active and key == active_chunk_key):
				candidates.append(key)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_center(a).distance_squared_to(camera_ground) < _chunk_center(b).distance_squared_to(camera_ground)
	)
	# A still-wanted active build can become badly out of date after camera
	# movement. Yield only when a queued chunk is materially closer, preserving
	# the active chunk's original request timestamp for its eventual rebuild.
	if chunk_build_active and not candidates.is_empty():
		var active_distance := _chunk_center(active_chunk_key).distance_to(camera_ground)
		var nearest_distance := _chunk_center(candidates[0]).distance_to(camera_ground)
		if _should_preempt_active_chunk(active_distance, nearest_distance):
			builder.cancel_chunk()
			active_chunk_cell_count = 0
			chunk_build_active = false
			total_chunk_builds_cancelled += 1
			candidates.append(active_chunk_key)
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return _chunk_center(a).distance_squared_to(camera_ground) < _chunk_center(b).distance_squared_to(camera_ground)
			)
	pending_chunks.clear()
	pending_chunks.append_array(candidates)
	max_pending_chunks = maxi(max_pending_chunks, pending_chunks.size())
	var now_usec := Time.get_ticks_usec()
	for key in candidates:
		if not chunk_requested_at_usec.has(key):
			chunk_requested_at_usec[key] = now_usec
	for key_variant in chunk_requested_at_usec.keys():
		var tracked_key: Vector2i = key_variant
		if not wanted.has(tracked_key) and not (chunk_build_active and tracked_key == active_chunk_key):
			chunk_requested_at_usec.erase(tracked_key)



static func _should_preempt_active_chunk(active_distance: float, nearest_distance: float) -> bool:
	return (
		active_distance - nearest_distance >= ACTIVE_PREEMPT_MIN_DISTANCE_ADVANTAGE_METRES
		and active_distance >= nearest_distance * 1.5
	)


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
	last_chunk_step_usec = Time.get_ticks_usec() - started
	max_build_step_usec = maxi(max_build_step_usec, last_chunk_step_usec)
	if finished:
		var finalize_started := Time.get_ticks_usec()
		var mesh: ArrayMesh = builder.finish_chunk()
		_finish_chunk(active_chunk_key, mesh)
		last_chunk_finalize_usec = Time.get_ticks_usec() - finalize_started
		max_chunk_finalize_usec = maxi(max_chunk_finalize_usec, last_chunk_finalize_usec)
		chunk_build_active = false


func _start_chunk_build(key: Vector2i) -> void:
	# Build exact discovered hexes only. Coarsening cells into larger LOD hexes
	# would expose terrain outside the Meeple-revealed footprint.
	var cells := _get_discovered_cells_for_chunk(key)
	active_chunk_cell_count = cells.size()
	active_chunk_key = key
	active_chunk_requested_at_usec = int(chunk_requested_at_usec.get(key, Time.get_ticks_usec()))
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
	last_chunk_queue_wait_usec = maxi(0, Time.get_ticks_usec() - active_chunk_requested_at_usec) if active_chunk_requested_at_usec > 0 else 0
	max_chunk_queue_wait_usec = maxi(max_chunk_queue_wait_usec, last_chunk_queue_wait_usec)
	total_chunk_queue_wait_usec += last_chunk_queue_wait_usec
	completed_chunk_queue_wait_samples += 1
	chunk_requested_at_usec.erase(key)
	active_chunk_requested_at_usec = 0
	last_chunk_cell_count = active_chunk_cell_count
	total_cells_built += active_chunk_cell_count
	total_chunks_built += 1
	chunks_completed_since_report += 1
	var now_usec := Time.get_ticks_usec()
	var window_usec := now_usec - chunk_completion_window_usec
	if window_usec >= 1000000:
		last_chunks_per_second = float(chunks_completed_since_report) * 1000000.0 / float(window_usec)
		chunks_completed_since_report = 0
		chunk_completion_window_usec = now_usec


func is_cell_rendered(cell: Vector2i) -> bool:
	var cell_id := GRID.cell_id(cell)
	if not cell_states.has(cell_id):
		return false
	var key := _cell_chunk_key(cell)
	return loaded_chunks.has(key) and is_instance_valid(loaded_chunks[key]) and not dirty_chunks.has(key)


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
		"last_chunk_step_ms": float(last_chunk_step_usec) / 1000.0,
		"max_build_step_ms": float(max_build_step_usec) / 1000.0,
		"last_chunk_finalize_ms": float(last_chunk_finalize_usec) / 1000.0,
		"max_chunk_finalize_ms": float(max_chunk_finalize_usec) / 1000.0,
		"active_chunk_cell_count": active_chunk_cell_count,
		"last_chunk_cell_count": last_chunk_cell_count,
		"total_cells_built": total_cells_built,
		"last_chunk_queue_wait_ms": float(last_chunk_queue_wait_usec) / 1000.0,
		"max_chunk_queue_wait_ms": float(max_chunk_queue_wait_usec) / 1000.0,
		"average_chunk_queue_wait_ms": float(total_chunk_queue_wait_usec) / 1000.0 / float(maxi(1, completed_chunk_queue_wait_samples)),
		"chunks_completed_per_second": last_chunks_per_second,
		"max_pending_chunks": max_pending_chunks,
		"chunk_builds_cancelled": total_chunk_builds_cancelled,
		"builder_last_cell_emit_ms": float(builder.last_cell_emit_usec) / 1000.0,
		"builder_max_cell_emit_ms": float(builder.max_cell_emit_usec) / 1000.0,
		"builder_height_sampling_ms": float(builder.last_height_sampling_usec) / 1000.0,
		"builder_geometry_buffer_ms": float(builder.last_geometry_buffer_usec) / 1000.0,
		"builder_mesh_creation_ms": float(builder.last_mesh_creation_usec) / 1000.0,
		"builder_mesh_upload_ms": float(builder.last_mesh_upload_usec) / 1000.0,
		"builder_total_build_ms": float(builder.last_total_build_usec) / 1000.0,
		"wildlife_illumination_last_ms": float(wildlife_illumination_last_usec) / 1000.0,
		"wildlife_illumination_max_ms": float(wildlife_illumination_max_usec) / 1000.0,
		"wildlife_illumination_average_ms": float(wildlife_illumination_total_usec) / 1000.0 / float(maxi(1, wildlife_illumination_samples)),
	}


func _count_lod(step: int) -> int:
	var count := 0
	for value in chunk_lod_steps.values():
		if int(value) == step:
			count += 1
	return count
