extends Node3D
## Isolated 64 m x 64 m renderer benchmark. No Meeples or live-world systems.

const GENERATOR = preload("res://scripts/world_terrain_generator.gd")
const BUILDER = preload("res://scripts/terrain_prototype_mesh_builder.gd")
const GRID = preload("res://scripts/world_hex_grid.gd")
const SEED := 481516
const HALF_EXTENT := 32.0
const CELLS_PER_CHUNK := 48

var generator: RefCounted
var builder: RefCounted
var chunk_count := 0
var cell_count := 0
var vertex_count := 0
var triangle_count := 0
var build_usec := 0


func _ready() -> void:
	generator = GENERATOR.new()
	generator.configure(SEED)
	builder = BUILDER.new()
	_setup_environment()
	_build_field()
	_setup_camera()
	print("TERRAIN_PROTOTYPE_METRICS ", {"seed": SEED, "scale_m": 1.0 / 3.0, "field_m": 64.0, "chunks": chunk_count, "hex_columns": cell_count, "vertices": vertex_count, "triangles": triangle_count, "mesh_build_usec": build_usec})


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


func _build_field() -> void:
	var started := Time.get_ticks_usec()
	var chunks: Dictionary = {}
	var q_limit := int(ceil(HALF_EXTENT / GRID.HEX_X_STEP_METRES)) + 2
	var r_limit := int(ceil(HALF_EXTENT / GRID.HEX_Z_STEP_METRES)) + 2
	for q in range(-q_limit, q_limit + 1):
		for r in range(-r_limit, r_limit + 1):
			var cell := Vector2i(q, r)
			var center: Vector2 = GRID.cell_center(cell)
			if center.x < -HALF_EXTENT or center.x >= HALF_EXTENT or center.y < -HALF_EXTENT or center.y >= HALF_EXTENT:
				continue
			var key := Vector2i(floori(float(q) / CELLS_PER_CHUNK), floori(float(r) / CELLS_PER_CHUNK))
			if not chunks.has(key):
				var new_chunk_cells: Array[Vector2i] = []
				chunks[key] = new_chunk_cells
			var chunk_cells: Array = chunks[key]
			chunk_cells.append(cell)
			cell_count += 1
	for key in chunks:
		var cells: Array[Vector2i] = []
		for cell_variant in chunks[key]:
			cells.append(cell_variant)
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
		chunk_count += 1
		if mesh.get_surface_count() > 0:
			var arrays: Array = mesh.surface_get_arrays(0)
			var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			vertex_count += count
			triangle_count += int(count / 3.0)
	build_usec = Time.get_ticks_usec() - started


var camera_rig: Node3D
var prototype_camera: Camera3D
var camera_dragging := false
var camera_pitch := -0.55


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
		camera_rig.global_position += camera_rig.global_basis * movement.normalized() * 24.0 * delta
	if Input.is_key_pressed(KEY_Q):
		camera_rig.rotate_y(1.0 * delta)
	if Input.is_key_pressed(KEY_E):
		camera_rig.rotate_y(-1.0 * delta)
