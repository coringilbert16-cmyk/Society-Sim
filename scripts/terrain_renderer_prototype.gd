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
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.72
	environment_node.environment = environment
	add_child(environment_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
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
				chunks[key] = []
			chunks[key].append(cell)
			cell_count += 1
	for key in chunks:
		var cells: Array[Vector2i] = chunks[key]
		var mesh: ArrayMesh = builder.build_chunk(cells, Callable(generator, "sample_height"))
		var instance := MeshInstance3D.new()
		instance.name = "TerrainChunk_%d_%d" % [key.x, key.y]
		instance.mesh = mesh
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		instance.material_override = material
		add_child(instance)
		chunk_count += 1
		if mesh.get_surface_count() > 0:
			var arrays: Array = mesh.surface_get_arrays(0)
			var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			vertex_count += count
			triangle_count += count / 3
	build_usec = Time.get_ticks_usec() - started


func _setup_camera() -> void:
	var rig := Node3D.new()
	rig.name = "CameraRig"
	rig.position = Vector3(0.0, 78.0, 105.0)
	add_child(rig)
	var camera := Camera3D.new()
	camera.fov = 48.0
	camera.current = true
	rig.add_child(camera)
	camera.look_at(Vector3(0.0, 12.0, 0.0), Vector3.UP)
