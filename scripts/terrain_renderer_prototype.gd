extends Node3D
## Isolated camera-centred terrain streaming prototype with runtime benchmark telemetry.

const GENERATOR = preload("res://scripts/world_terrain_generator.gd")
const BUILDER = preload("res://scripts/terrain_prototype_mesh_builder.gd")
const GRID = preload("res://scripts/world_hex_grid.gd")
const SEED := 481516
const CELLS_PER_CHUNK := 48
const LOAD_RADIUS_METRES := 100.0
const RETAIN_RADIUS_METRES := 118.0
const MID_LOD_START_METRES := 58.0
const FAR_LOD_START_METRES := 80.0
const FRUSTUM_PREFETCH_MARGIN_METRES := 18.0
const STREAM_INTERVAL := 0.25
const CHUNK_BUILD_BUDGET_USEC := 5000
const CAMERA_MOVE_SPEED := 24.0
const CAMERA_VERTICAL_SPEED := 18.0
const BENCHMARK_REPORT_INTERVAL := 30.0

var generator: RefCounted
var builder: RefCounted
var loaded_chunks: Dictionary = {}
var chunk_mesh_payload_bytes: Dictionary = {}
var chunk_lod_steps: Dictionary = {}
var active_chunk_lod_step := 1
var loaded_mesh_payload_bytes := 0
var peak_loaded_mesh_payload_bytes := 0
var peak_static_memory_bytes := 0
var pending_chunks: Array[Vector2i] = []
var stream_timer := 0.0
var chunk_count := 0
var cell_count := 0
var vertex_count := 0
var triangle_count := 0
var build_usec := 0
var max_build_usec := 0
var height_sampling_usec := 0
var geometry_buffer_usec := 0
var mesh_creation_usec := 0
var mesh_upload_usec := 0
var max_height_sampling_usec := 0
var max_geometry_buffer_usec := 0
var max_mesh_creation_usec := 0
var max_mesh_upload_usec := 0
var total_chunks_built := 0
var total_chunks_released := 0
var active_chunk_key := Vector2i.ZERO
var chunk_build_active := false
var max_chunk_step_frame_usec := 0
var max_chunk_finish_frame_usec := 0
var max_chunk_attach_frame_usec := 0
var chunk_finish_frame_count := 0
var chunk_step_over_budget_count := 0

var benchmark_elapsed := 0.0
var benchmark_report_timer := 0.0
var benchmark_frame_count := 0
var benchmark_frame_time_sum_ms := 0.0
var benchmark_max_frame_ms := 0.0
var benchmark_start_memory_bytes := 0
var benchmark_startup_complete := false
var benchmark_startup_frames := 0
var benchmark_startup_frame_sum_ms := 0.0
var benchmark_startup_max_frame_ms := 0.0
var benchmark_stationary_frames := 0
var benchmark_stationary_frame_sum_ms := 0.0
var benchmark_stationary_max_frame_ms := 0.0
var benchmark_travel_frames := 0
var benchmark_travel_frame_sum_ms := 0.0
var benchmark_travel_max_frame_ms := 0.0
var benchmark_hud_timer := 0.0
var benchmark_label: Label

var camera_rig: Node3D
var prototype_camera: Camera3D
var camera_dragging := false
var camera_pitch := -0.55


func _ready() -> void:
	generator = GENERATOR.new()
	generator.configure(SEED)
	builder = BUILDER.new()
	_setup_environment()
	_setup_camera()
	_setup_benchmark_hud()
	benchmark_start_memory_bytes = OS.get_static_memory_usage()
	peak_static_memory_bytes = benchmark_start_memory_bytes
	_refresh_streaming()
	print("TERRAIN_PROTOTYPE_STREAMING seed=", SEED, " load_radius_m=", LOAD_RADIUS_METRES, " retention_radius_m=", RETAIN_RADIUS_METRES, " lod_ranges_m=0-58:1x,58-80:2x,80-100:4x", " frustum_prefetch_margin_m=", FRUSTUM_PREFETCH_MARGIN_METRES, " chunk_cells=", CELLS_PER_CHUNK)


func _setup_environment() -> void:
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.39, 0.57)
	sky_material.sky_horizon_color = Color(0.72, 0.79, 0.79)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.82, 0.86, 0.82)
	environment.ambient_light_energy = 1.0
	environment_node.environment = environment
	add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = false
	add_child(sun)


func _setup_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	camera_rig.position = Vector3(0.0, 48.0, 58.0)
	add_child(camera_rig)
	prototype_camera = Camera3D.new()
	prototype_camera.fov = 48.0
	prototype_camera.current = true
	camera_rig.add_child(prototype_camera)
	prototype_camera.look_at(Vector3(0.0, 10.0, 0.0), Vector3.UP)
	camera_pitch = camera_rig.rotation.x


func _setup_benchmark_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BenchmarkOverlay"
	add_child(layer)
	benchmark_label = Label.new()
	benchmark_label.position = Vector2(14.0, 14.0)
	benchmark_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	benchmark_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 1.0))
	benchmark_label.add_theme_constant_override("shadow_offset_x", 2)
	benchmark_label.add_theme_constant_override("shadow_offset_y", 2)
	benchmark_label.add_theme_constant_override("outline_size", 4)
	benchmark_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	layer.add_child(benchmark_label)

	# Fixed screen-space camera reference: a thin horizon line and centered aim dot.
	var aim_overlay := Control.new()
	aim_overlay.name = "CameraAimOverlay"
	aim_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	aim_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(aim_overlay)

	var horizon_line := ColorRect.new()
	horizon_line.name = "HorizonLine"
	horizon_line.color = Color(0.0, 0.0, 0.0, 0.8)
	horizon_line.anchor_left = 0.0
	horizon_line.anchor_right = 1.0
	horizon_line.anchor_top = 0.5
	horizon_line.anchor_bottom = 0.5
	horizon_line.offset_top = -1.0
	horizon_line.offset_bottom = 1.0
	horizon_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_overlay.add_child(horizon_line)

	var aim_dot_outline := ColorRect.new()
	aim_dot_outline.name = "AimDotOutline"
	aim_dot_outline.color = Color.BLACK
	aim_dot_outline.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aim_dot_outline.offset_left = -4.0
	aim_dot_outline.offset_top = -4.0
	aim_dot_outline.offset_right = 4.0
	aim_dot_outline.offset_bottom = 4.0
	aim_dot_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_overlay.add_child(aim_dot_outline)

	var aim_dot := ColorRect.new()
	aim_dot.name = "AimDot"
	aim_dot.color = Color.WHITE
	aim_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aim_dot.offset_left = -2.0
	aim_dot.offset_top = -2.0
	aim_dot.offset_right = 2.0
	aim_dot.offset_bottom = 2.0
	aim_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_overlay.add_child(aim_dot)

	benchmark_label.text = "Terrain benchmark starting..."


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			camera_dragging = button.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if camera_dragging else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and camera_dragging:
		var motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-motion.relative.x * 0.005)
		camera_pitch = clampf(camera_pitch - motion.relative.y * 0.005, -1.25, 0.2)
		camera_rig.rotation.x = camera_pitch


func _process(delta: float) -> void:
	_record_frame_sample(delta)
	var movement := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		movement.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		movement.z += 1.0
	if Input.is_key_pressed(KEY_A):
		movement.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		movement.x += 1.0
	if movement.length_squared() > 0.0:
		# Keep WASD movement on the ground plane; camera pitch must not add vertical drift.
		var horizontal_direction := Vector3(movement.x, 0.0, movement.z).normalized()
		horizontal_direction = horizontal_direction.rotated(Vector3.UP, camera_rig.global_rotation.y)
		camera_rig.global_position += horizontal_direction * CAMERA_MOVE_SPEED * delta
	if Input.is_key_pressed(KEY_Q):
		camera_rig.rotate_y(1.0 * delta)
	if Input.is_key_pressed(KEY_E):
		camera_rig.rotate_y(-1.0 * delta)
	if Input.is_key_pressed(KEY_PAGEUP):
		camera_rig.global_position.y += CAMERA_VERTICAL_SPEED * delta
	if Input.is_key_pressed(KEY_PAGEDOWN):
		camera_rig.global_position.y -= CAMERA_VERTICAL_SPEED * delta

	stream_timer += delta
	if stream_timer >= STREAM_INTERVAL:
		stream_timer = 0.0
		_refresh_streaming()
	_process_pending_chunks()


func _record_frame_sample(delta: float) -> void:
	var frame_ms := delta * 1000.0
	benchmark_elapsed += delta
	benchmark_report_timer += delta
	benchmark_frame_count += 1
	benchmark_frame_time_sum_ms += frame_ms
	benchmark_max_frame_ms = maxf(benchmark_max_frame_ms, frame_ms)
	_record_phase_sample(frame_ms)
	benchmark_hud_timer += delta
	if benchmark_hud_timer >= 0.5:
		benchmark_hud_timer = 0.0
		_update_benchmark_hud()
	if benchmark_report_timer >= BENCHMARK_REPORT_INTERVAL:
		benchmark_report_timer = 0.0
		_print_benchmark_summary()


func _record_phase_sample(frame_ms: float) -> void:
	if not benchmark_startup_complete:
		benchmark_startup_frames += 1
		benchmark_startup_frame_sum_ms += frame_ms
		benchmark_startup_max_frame_ms = maxf(benchmark_startup_max_frame_ms, frame_ms)
		if pending_chunks.is_empty() and not chunk_build_active and total_chunks_built > 0:
			benchmark_startup_complete = true
		return
	var travelling := (
		Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A)
		or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D)
		or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E)
		or Input.is_key_pressed(KEY_PAGEUP) or Input.is_key_pressed(KEY_PAGEDOWN)
	)
	if travelling:
		benchmark_travel_frames += 1
		benchmark_travel_frame_sum_ms += frame_ms
		benchmark_travel_max_frame_ms = maxf(benchmark_travel_max_frame_ms, frame_ms)
	else:
		benchmark_stationary_frames += 1
		benchmark_stationary_frame_sum_ms += frame_ms
		benchmark_stationary_max_frame_ms = maxf(benchmark_stationary_max_frame_ms, frame_ms)


func _count_lod_chunks(step: int) -> int:
	var count := 0
	for value in chunk_lod_steps.values():
		if int(value) == step:
			count += 1
	return count


func _lod_step_for_distance(distance: float) -> int:
	if distance < MID_LOD_START_METRES:
		return 1
	if distance < FAR_LOD_START_METRES:
		return 2
	return 4


func _phase_average(sum_ms: float, frames: int) -> float:
	return sum_ms / maxf(1.0, float(frames))


func _update_benchmark_hud() -> void:
	var average_frame_ms := benchmark_frame_time_sum_ms / maxf(1.0, float(benchmark_frame_count))
	var average_build_ms := float(build_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0
	var current_static_memory_bytes := OS.get_static_memory_usage()
	peak_static_memory_bytes = maxi(peak_static_memory_bytes, current_static_memory_bytes)
	var memory_delta_mb := float(current_static_memory_bytes - benchmark_start_memory_bytes) / 1048576.0
	benchmark_label.text = (
		"TERRAIN PERFORMANCE  |  WASD move, Q/E rotate, PgUp/PgDn height\n"
		+ "FPS: %d  |  frame avg/max: %.2f / %.2f ms\n" % [Engine.get_frames_per_second(), average_frame_ms, benchmark_max_frame_ms]
		+ "Chunks loaded/pending/active: %d / %d / %d  |  built/released: %d / %d\n" % [loaded_chunks.size(), pending_chunks.size(), int(chunk_build_active), total_chunks_built, total_chunks_released]
		+ "LOD chunks 1x/2x/4x: %d / %d / %d\n" % [_count_lod_chunks(1), _count_lod_chunks(2), _count_lod_chunks(4)]
		+ "Chunk build avg/max: %.2f / %.2f ms\n" % [average_build_ms, float(max_build_usec) / 1000.0]
		+ "Stage avg ms sample / geometry+buffers / mesh / upload: %.2f / %.2f / %.2f / %.2f\n" % [float(height_sampling_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, float(geometry_buffer_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, float(mesh_creation_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, float(mesh_upload_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0]
		+ "Generated cells/vertices/triangles: %d / %d / %d\n" % [cell_count, vertex_count, triangle_count]
		+ "Startup avg/max: %.2f / %.2f ms  (%d frames)\n" % [_phase_average(benchmark_startup_frame_sum_ms, benchmark_startup_frames), benchmark_startup_max_frame_ms, benchmark_startup_frames]
		+ "Stationary avg/max: %.2f / %.2f ms  (%d frames)\n" % [_phase_average(benchmark_stationary_frame_sum_ms, benchmark_stationary_frames), benchmark_stationary_max_frame_ms, benchmark_stationary_frames]
		+ "Travel avg/max: %.2f / %.2f ms  (%d frames)\n" % [_phase_average(benchmark_travel_frame_sum_ms, benchmark_travel_frames), benchmark_travel_max_frame_ms, benchmark_travel_frames]
		+ "Loaded mesh payload: %.1f MiB (peak %.1f)\n" % [float(loaded_mesh_payload_bytes) / 1048576.0, float(peak_loaded_mesh_payload_bytes) / 1048576.0]
		+ "Static memory change: %.1f MiB (peak %.1f)  |  elapsed: %.0f s" % [memory_delta_mb, float(peak_static_memory_bytes - benchmark_start_memory_bytes) / 1048576.0, benchmark_elapsed]
	)


func _print_benchmark_summary() -> void:
	var average_frame_ms := benchmark_frame_time_sum_ms / maxf(1.0, float(benchmark_frame_count))
	var average_build_ms := float(build_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0
	var current_static_memory_bytes := OS.get_static_memory_usage()
	peak_static_memory_bytes = maxi(peak_static_memory_bytes, current_static_memory_bytes)
	peak_loaded_mesh_payload_bytes = maxi(peak_loaded_mesh_payload_bytes, loaded_mesh_payload_bytes)
	var memory_delta_mb := float(current_static_memory_bytes - benchmark_start_memory_bytes) / 1048576.0
	print(
		"TERRAIN_BENCHMARK elapsed_s=", snappedf(benchmark_elapsed, 0.1),
		" fps=", Engine.get_frames_per_second(),
		" avg_frame_ms=", snappedf(average_frame_ms, 0.01),
		" max_frame_ms=", snappedf(benchmark_max_frame_ms, 0.01),
		" startup_avg_max_ms=", snappedf(_phase_average(benchmark_startup_frame_sum_ms, benchmark_startup_frames), 0.01), "/", snappedf(benchmark_startup_max_frame_ms, 0.01),
		" startup_frames=", benchmark_startup_frames,
		" stationary_avg_max_ms=", snappedf(_phase_average(benchmark_stationary_frame_sum_ms, benchmark_stationary_frames), 0.01), "/", snappedf(benchmark_stationary_max_frame_ms, 0.01),
		" stationary_frames=", benchmark_stationary_frames,
		" travel_avg_max_ms=", snappedf(_phase_average(benchmark_travel_frame_sum_ms, benchmark_travel_frames), 0.01), "/", snappedf(benchmark_travel_max_frame_ms, 0.01),
		" travel_frames=", benchmark_travel_frames,
		" loaded_chunks=", loaded_chunks.size(),
		" pending_chunks=", pending_chunks.size(),
		" active_chunk=", int(chunk_build_active),
		" chunks_built=", total_chunks_built,
		" chunks_released=", total_chunks_released,
		" lod_chunks_1x_2x_4x=", _count_lod_chunks(1), "/", _count_lod_chunks(2), "/", _count_lod_chunks(4),
		" avg_build_ms=", snappedf(average_build_ms, 0.01),
		" max_build_ms=", snappedf(float(max_build_usec) / 1000.0, 0.01),
		" max_chunk_step_frame_ms=", snappedf(float(max_chunk_step_frame_usec) / 1000.0, 0.01),
		" max_chunk_finish_frame_ms=", snappedf(float(max_chunk_finish_frame_usec) / 1000.0, 0.01),
		" max_chunk_attach_frame_ms=", snappedf(float(max_chunk_attach_frame_usec) / 1000.0, 0.01),
		" chunk_finish_frames=", chunk_finish_frame_count,
		" chunk_step_over_budget_frames=", chunk_step_over_budget_count,
		" stage_avg_ms_sample_geometry_mesh_upload=",
		snappedf(float(height_sampling_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, 0.01), "/",
		snappedf(float(geometry_buffer_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, 0.01), "/",
		snappedf(float(mesh_creation_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, 0.01), "/",
		snappedf(float(mesh_upload_usec) / maxf(1.0, float(total_chunks_built)) / 1000.0, 0.01),
		" stage_max_ms_sample_geometry_mesh_upload=",
		snappedf(float(max_height_sampling_usec) / 1000.0, 0.01), "/",
		snappedf(float(max_geometry_buffer_usec) / 1000.0, 0.01), "/",
		snappedf(float(max_mesh_creation_usec) / 1000.0, 0.01), "/",
		snappedf(float(max_mesh_upload_usec) / 1000.0, 0.01),
		" cells_generated=", cell_count,
		" vertices_generated=", vertex_count,
		" triangles_generated=", triangle_count,
		" loaded_mesh_payload_mb=", snappedf(float(loaded_mesh_payload_bytes) / 1048576.0, 0.1),
		" peak_loaded_mesh_payload_mb=", snappedf(float(peak_loaded_mesh_payload_bytes) / 1048576.0, 0.1),
		" static_memory_delta_mb=", snappedf(memory_delta_mb, 0.1),
		" peak_static_memory_delta_mb=", snappedf(float(peak_static_memory_bytes - benchmark_start_memory_bytes) / 1048576.0, 0.1)
	)


func _refresh_streaming() -> void:
	var camera_position := camera_rig.global_position
	var center_cell: Vector2i = GRID.world_to_hex(camera_position)
	var chunk_radius := int(ceil(LOAD_RADIUS_METRES / (GRID.HEX_X_STEP_METRES * CELLS_PER_CHUNK))) + 2
	var wanted: Dictionary = {}
	for q_offset in range(-chunk_radius, chunk_radius + 1):
		for r_offset in range(-chunk_radius, chunk_radius + 1):
			var key := Vector2i(
				floori(float(center_cell.x + q_offset * CELLS_PER_CHUNK) / CELLS_PER_CHUNK),
				floori(float(center_cell.y + r_offset * CELLS_PER_CHUNK) / CELLS_PER_CHUNK)
			)
			var chunk_center_cell := Vector2i(key.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), key.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1))
			var chunk_center: Vector2 = GRID.cell_center(chunk_center_cell)
			var chunk_reach := LOAD_RADIUS_METRES + 14.0
			if chunk_center.distance_to(Vector2(camera_position.x, camera_position.z)) <= chunk_reach:
				wanted[key] = true

	for key_variant in loaded_chunks.keys():
		var key: Vector2i = key_variant
		var chunk_center_cell := Vector2i(key.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), key.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1))
		var chunk_center: Vector2 = GRID.cell_center(chunk_center_cell)
		if chunk_center.distance_to(Vector2(camera_position.x, camera_position.z)) > RETAIN_RADIUS_METRES + 14.0:
			var chunk_node: Node3D = loaded_chunks[key]
			loaded_mesh_payload_bytes -= int(chunk_mesh_payload_bytes.get(key, 0))
			chunk_mesh_payload_bytes.erase(key)
			chunk_node.queue_free()
			loaded_chunks.erase(key)
			chunk_lod_steps.erase(key)
			total_chunks_released += 1

	# Keep the displayed mesh until its replacement LOD mesh is ready.
	# Removing it here creates visible holes during LOD transitions.

	# Prioritize chunks in front of the camera, but never exclude terrain.
	# This avoids empty views during startup, steep camera pitches, or quick turns.
	pending_chunks.clear()
	var candidates: Array[Vector2i] = []
	var camera_forward := -prototype_camera.global_basis.z
	var camera_ground_forward := Vector2(camera_forward.x, camera_forward.z)
	if camera_ground_forward.length_squared() > 0.0001:
		camera_ground_forward = camera_ground_forward.normalized()
	var camera_ground_position := Vector2(camera_position.x, camera_position.z)
	for key_variant in wanted.keys():
		var key: Vector2i = key_variant
		var needs_build := not loaded_chunks.has(key)
		if loaded_chunks.has(key):
			var candidate_center_cell := Vector2i(key.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), key.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1))
			var candidate_center: Vector2 = GRID.cell_center(candidate_center_cell)
			var desired_step := _lod_step_for_distance(candidate_center.distance_to(camera_ground_position))
			needs_build = int(chunk_lod_steps.get(key, 1)) != desired_step
		if needs_build and not (chunk_build_active and key == active_chunk_key):
			candidates.append(key)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ac: Vector2 = GRID.cell_center(Vector2i(a.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), a.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1)))
		var bc: Vector2 = GRID.cell_center(Vector2i(b.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), b.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1)))
		var a_offset := ac - camera_ground_position
		var b_offset := bc - camera_ground_position
		var a_alignment := a_offset.normalized().dot(camera_ground_forward) if a_offset.length_squared() > 0.0001 else 1.0
		var b_alignment := b_offset.normalized().dot(camera_ground_forward) if b_offset.length_squared() > 0.0001 else 1.0
		if not is_equal_approx(a_alignment, b_alignment):
			return a_alignment > b_alignment
		return a_offset.length_squared() < b_offset.length_squared()
	)
	pending_chunks.append_array(candidates)

func _process_pending_chunks() -> void:
	if not chunk_build_active:
		while not pending_chunks.is_empty():
			var next_key: Vector2i = pending_chunks.pop_front()
			if loaded_chunks.has(next_key):
				var pending_center_cell := Vector2i(next_key.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1), next_key.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1))
				var pending_center: Vector2 = GRID.cell_center(pending_center_cell)
				var camera_position := Vector2(camera_rig.global_position.x, camera_rig.global_position.z)
				if int(chunk_lod_steps.get(next_key, 1)) == _lod_step_for_distance(pending_center.distance_to(camera_position)):
					continue
			_start_chunk_build(next_key)
			break
	if not chunk_build_active:
		return
	var step_started_usec := Time.get_ticks_usec()
	var finished: bool = builder.process_chunk_step(CHUNK_BUILD_BUDGET_USEC)
	var step_frame_usec := Time.get_ticks_usec() - step_started_usec
	max_chunk_step_frame_usec = maxi(max_chunk_step_frame_usec, step_frame_usec)
	if step_frame_usec > CHUNK_BUILD_BUDGET_USEC:
		chunk_step_over_budget_count += 1
	if finished:
		chunk_finish_frame_count += 1
		var finish_frame_started_usec := Time.get_ticks_usec()
		var mesh: ArrayMesh = builder.finish_chunk()
		var mesh_finalize_usec := Time.get_ticks_usec() - finish_frame_started_usec
		max_chunk_finish_frame_usec = maxi(max_chunk_finish_frame_usec, mesh_finalize_usec)
		var attach_started_usec := Time.get_ticks_usec()
		_complete_chunk_build(active_chunk_key, mesh)
		var attach_usec := Time.get_ticks_usec() - attach_started_usec
		max_chunk_attach_frame_usec = maxi(max_chunk_attach_frame_usec, attach_usec)
		chunk_build_active = false


func _start_chunk_build(key: Vector2i) -> void:
	var cells: Array[Vector2i] = []
	var q_start := key.x * CELLS_PER_CHUNK
	var r_start := key.y * CELLS_PER_CHUNK
	var chunk_center_cell := Vector2i(q_start + (CELLS_PER_CHUNK >> 1), r_start + (CELLS_PER_CHUNK >> 1))
	var chunk_center: Vector2 = GRID.cell_center(chunk_center_cell)
	var camera_position := Vector2(camera_rig.global_position.x, camera_rig.global_position.z)
	var lod_step := _lod_step_for_distance(chunk_center.distance_to(camera_position))
	for q in range(q_start, q_start + CELLS_PER_CHUNK, lod_step):
		for r in range(r_start, r_start + CELLS_PER_CHUNK, lod_step):
			cells.append(Vector2i(floori(float(q) / float(lod_step)), floori(float(r) / float(lod_step))))
	active_chunk_key = key
	active_chunk_lod_step = lod_step
	chunk_build_active = true
	builder.begin_chunk(
		cells,
		Callable(generator, "sample_height"),
		lod_step,
		Callable(self, "_needs_boundary_skirt").bind(key, lod_step)
	)


func _needs_boundary_skirt(neighbor_world_cell: Vector2i, _current_key: Vector2i, current_lod: int) -> bool:
	var neighbor_key := Vector2i(
		floori(float(neighbor_world_cell.x) / CELLS_PER_CHUNK),
		floori(float(neighbor_world_cell.y) / CELLS_PER_CHUNK)
	)
	var neighbor_center_cell := Vector2i(
		neighbor_key.x * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1),
		neighbor_key.y * CELLS_PER_CHUNK + (CELLS_PER_CHUNK >> 1)
	)
	var neighbor_center: Vector2 = GRID.cell_center(neighbor_center_cell)
	var camera_position := Vector2(camera_rig.global_position.x, camera_rig.global_position.z)
	return _lod_step_for_distance(neighbor_center.distance_to(camera_position)) != current_lod


func _complete_chunk_build(key: Vector2i, mesh: ArrayMesh) -> void:
	height_sampling_usec += builder.last_height_sampling_usec
	geometry_buffer_usec += builder.last_geometry_buffer_usec
	mesh_creation_usec += builder.last_mesh_creation_usec
	mesh_upload_usec += builder.last_mesh_upload_usec
	max_height_sampling_usec = maxi(max_height_sampling_usec, builder.last_height_sampling_usec)
	max_geometry_buffer_usec = maxi(max_geometry_buffer_usec, builder.last_geometry_buffer_usec)
	max_mesh_creation_usec = maxi(max_mesh_creation_usec, builder.last_mesh_creation_usec)
	max_mesh_upload_usec = maxi(max_mesh_upload_usec, builder.last_mesh_upload_usec)
	var instance := MeshInstance3D.new()
	instance.name = "TerrainChunk_%d_%d" % [key.x, key.y]
	instance.mesh = mesh
	var terrain_shader := Shader.new()
	terrain_shader.code = "shader_type spatial;\nrender_mode cull_disabled;\nvoid vertex() {\n\tCOLOR = CUSTOM0;\n}\nvoid fragment() {\n\tALBEDO = COLOR.rgb;\n\tROUGHNESS = 1.0;\n}"
	var material := ShaderMaterial.new()
	material.shader = terrain_shader
	instance.material_override = material
	add_child(instance)
	# Swap atomically: keep the old mesh visible until its replacement is attached.
	if loaded_chunks.has(key):
		var previous_node: Node3D = loaded_chunks[key]
		loaded_mesh_payload_bytes -= int(chunk_mesh_payload_bytes.get(key, 0))
		previous_node.queue_free()
	loaded_chunks[key] = instance
	chunk_lod_steps[key] = active_chunk_lod_step
	var mesh_payload_bytes: int = builder.last_mesh_payload_bytes
	chunk_mesh_payload_bytes[key] = mesh_payload_bytes
	loaded_mesh_payload_bytes += mesh_payload_bytes
	peak_loaded_mesh_payload_bytes = maxi(peak_loaded_mesh_payload_bytes, loaded_mesh_payload_bytes)
	total_chunks_built += 1
	build_usec += builder.last_total_build_usec
	max_build_usec = maxi(max_build_usec, builder.last_total_build_usec)
	cell_count += CELLS_PER_CHUNK * CELLS_PER_CHUNK
	vertex_count += builder.last_mesh_vertex_count
	triangle_count += int(builder.last_mesh_index_count / 3.0)
	chunk_count = loaded_chunks.size()
