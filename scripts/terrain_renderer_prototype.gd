extends Node3D
## Isolated camera-centred terrain streaming prototype. No Meeples or live-world systems.

const GENERATOR = preload("res://scripts/world_terrain_generator.gd")
const BUILDER = preload("res://scripts/terrain_prototype_mesh_builder.gd")
const GRID = preload("res://scripts/world_hex_grid.gd")
const SEED := 481516
const CELLS_PER_CHUNK := 48
const LOAD_RADIUS_METRES := 58.0
const RETAIN_RADIUS_METRES := 76.0
const STREAM_INTERVAL := 0.25
const CHUNKS_PER_FRAME := 1
const CAMERA_MOVE_SPEED := 24.0
const CAMERA_VERTICAL_SPEED := 18.0

var generator: RefCounted
var builder: RefCounted
var loaded_chunks: Dictionary = {}
var pending_chunks: Array[Vector2i] = []
var stream_timer := 0.0
var chunk_count := 0
var cell_count := 0
var vertex_count := 0
var triangle_count := 0
var build_usec := 0
var total_chunks_built := 0
var total_chunks_released := 0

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
	_refresh_streaming()
	print("TERRAIN_PROTOTYPE_STREAMING seed=", SEED, " load_radius_m=", LOAD_RADIUS_METRES, " retention_radius_m=", RETAIN_RADIUS_METRES, " chunk_cells=", CELLS_PER_CHUNK)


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
		camera_rig.global_position += camera_rig.global_basis * movement.normalized() * CAMERA_MOVE_SPEED * delta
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
			var chunk_center_cell := Vector2i(key.x * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2, key.y * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2)
			var chunk_center: Vector2 = GRID.cell_center(chunk_center_cell)
			var chunk_reach := LOAD_RADIUS_METRES + 14.0
			if chunk_center.distance_to(Vector2(camera_position.x, camera_position.z)) <= chunk_reach:
				wanted[key] = true

	for key_variant in loaded_chunks.keys():
		var key: Vector2i = key_variant
		var chunk_center_cell := Vector2i(key.x * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2, key.y * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2)
		var chunk_center: Vector2 = GRID.cell_center(chunk_center_cell)
		if chunk_center.distance_to(Vector2(camera_position.x, camera_position.z)) > RETAIN_RADIUS_METRES + 14.0:
			var chunk_node: Node3D = loaded_chunks[key]
			chunk_node.queue_free()
			loaded_chunks.erase(key)
			total_chunks_released += 1

	pending_chunks.clear()
	var candidates: Array[Vector2i] = []
	for key_variant in wanted.keys():
		var key: Vector2i = key_variant
		if not loaded_chunks.has(key):
			candidates.append(key)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ac: Vector2 = GRID.cell_center(Vector2i(a.x * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2, a.y * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2))
		var bc: Vector2 = GRID.cell_center(Vector2i(b.x * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2, b.y * CELLS_PER_CHUNK + CELLS_PER_CHUNK / 2))
		return ac.distance_squared_to(Vector2(camera_position.x, camera_position.z)) < bc.distance_squared_to(Vector2(camera_position.x, camera_position.z))
	)
	pending_chunks.append_array(candidates)


func _process_pending_chunks() -> void:
	var built_this_frame := 0
	while not pending_chunks.is_empty() and built_this_frame < CHUNKS_PER_FRAME:
		var key: Vector2i = pending_chunks.pop_front()
		if loaded_chunks.has(key):
			continue
		_build_chunk(key)
		built_this_frame += 1


func _build_chunk(key: Vector2i) -> void:
	var started := Time.get_ticks_usec()
	var cells: Array[Vector2i] = []
	var q_start := key.x * CELLS_PER_CHUNK
	var r_start := key.y * CELLS_PER_CHUNK
	for q in range(q_start, q_start + CELLS_PER_CHUNK):
		for r in range(r_start, r_start + CELLS_PER_CHUNK):
			cells.append(Vector2i(q, r))
	var mesh: ArrayMesh = builder.build_chunk(cells, Callable(generator, "sample_height"))
	var instance := MeshInstance3D.new()
	instance.name = "TerrainChunk_%d_%d" % [key.x, key.y]
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	instance.material_override = material
	add_child(instance)
	loaded_chunks[key] = instance
	total_chunks_built += 1
	build_usec += Time.get_ticks_usec() - started
	cell_count += cells.size()
	if mesh.get_surface_count() > 0:
		var arrays: Array = mesh.surface_get_arrays(0)
		var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		vertex_count += count
		triangle_count += int(count / 3.0)
	chunk_count = loaded_chunks.size()
