extends Node3D

const VillagerScript = preload("res://scripts/villager.gd")
const BerryBushScript: Script = preload("res://scripts/berry_bush.gd")

const WORLD_HALF_WIDTH := 140.0
const WORLD_HALF_LENGTH := 105.0
const TERRAIN_STEP := 5.0

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var terrain_material: StandardMaterial3D
var river_material: StandardMaterial3D
var berry_material: StandardMaterial3D
var camera_rig: Node3D
var camera_pivot: Node3D
var world_camera: Camera3D
var camera_move_speed: float = 38.0
var camera_rotate_speed: float = 1.4
var mouse_look_sensitivity: float = 0.005
var camera_dragging: bool = false
var camera_pitch: float = 0.0
var camera_distance: float = 168.0

func _ready() -> void:
	rng.seed = 481516
	_setup_lighting()
	_create_terrain()
	_create_river()
	_create_resources()
	_create_villagers()
	_setup_camera()


func get_terrain_height(x: float, z: float) -> float:
	var left_ridge := 30.0 * exp(-pow((x + 105.0) / 29.0, 2.0))
	var right_ridge := 30.0 * exp(-pow((x - 105.0) / 29.0, 2.0))
	var outer_hills := 5.0 * exp(-pow((abs(x) - 135.0) / 18.0, 2.0))
	var valley_roll := 1.2 * sin(z * 0.025 + abs(x) * 0.012) * exp(-abs(x) / 75.0)
	return left_ridge + right_ridge + outer_hills + valley_roll


func _setup_lighting() -> void:
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.39, 0.57)
	sky_material.sky_horizon_color = Color(0.72, 0.79, 0.79)
	sky_material.ground_bottom_color = Color(0.16, 0.20, 0.16)
	sky_material.ground_horizon_color = Color(0.58, 0.65, 0.59)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment_node.environment = environment
	add_child(environment_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)


func _create_terrain() -> void:
	terrain_material = StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x_steps := int(WORLD_HALF_WIDTH * 2.0 / TERRAIN_STEP)
	var z_steps := int(WORLD_HALF_LENGTH * 2.0 / TERRAIN_STEP)

	for zi in range(z_steps):
		for xi in range(x_steps):
			var x0 := -WORLD_HALF_WIDTH + float(xi) * TERRAIN_STEP
			var x1 := x0 + TERRAIN_STEP
			var z0 := -WORLD_HALF_LENGTH + float(zi) * TERRAIN_STEP
			var z1 := z0 + TERRAIN_STEP
			var a := Vector3(x0, get_terrain_height(x0, z0), z0)
			var b := Vector3(x1, get_terrain_height(x1, z0), z0)
			var c := Vector3(x1, get_terrain_height(x1, z1), z1)
			var d := Vector3(x0, get_terrain_height(x0, z1), z1)
			_add_terrain_vertex(surface, a)
			_add_terrain_vertex(surface, c)
			_add_terrain_vertex(surface, b)
			_add_terrain_vertex(surface, a)
			_add_terrain_vertex(surface, d)
			_add_terrain_vertex(surface, c)

	surface.generate_normals()
	var terrain_mesh := MeshInstance3D.new()
	terrain_mesh.mesh = surface.commit()
	terrain_mesh.material_override = terrain_material
	add_child(terrain_mesh)


func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:
	var elevation := point.y
	var ground_color := Color(0.27, 0.39, 0.22)
	if elevation > 7.0:
		ground_color = Color(0.34, 0.39, 0.31).lerp(Color(0.48, 0.49, 0.43), clampf((elevation - 7.0) / 22.0, 0.0, 1.0))
	elif abs(point.x) > 78.0:
		ground_color = Color(0.31, 0.38, 0.25)
	surface.set_color(ground_color)
	surface.add_vertex(point)


func _river_center(z: float) -> float:
	var progress := (z + WORLD_HALF_LENGTH) / (WORLD_HALF_LENGTH * 2.0)
	return lerpf(78.0, -24.0, progress) + sin(progress * PI * 2.0) * 12.0


func _create_river() -> void:
	river_material = StandardMaterial3D.new()
	river_material.albedo_color = Color(0.16, 0.43, 0.57, 0.92)
	river_material.roughness = 0.22
	river_material.metallic = 0.08

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 100
	for i in range(segments):
		var z0 := -WORLD_HALF_LENGTH + float(i) * (WORLD_HALF_LENGTH * 2.0 / segments)
		var z1 := -WORLD_HALF_LENGTH + float(i + 1) * (WORLD_HALF_LENGTH * 2.0 / segments)
		var center0 := _river_center(z0)
		var center1 := _river_center(z1)
		var tangent := Vector3(center1 - center0, 0.0, z1 - z0).normalized()
		var side := Vector3(-tangent.z, 0.0, tangent.x) * 4.0
		var p0 := Vector3(center0, get_terrain_height(center0, z0) + 0.28, z0)
		var p1 := Vector3(center1, get_terrain_height(center1, z1) + 0.28, z1)
		var a := p0 - side
		var b := p0 + side
		var c := p1 + side
		var d := p1 - side
		surface.add_vertex(a)
		surface.add_vertex(b)
		surface.add_vertex(c)
		surface.add_vertex(a)
		surface.add_vertex(c)
		surface.add_vertex(d)
	surface.generate_normals()
	var water := MeshInstance3D.new()
	water.mesh = surface.commit()
	water.material_override = river_material
	add_child(water)


func _create_resources() -> void:
	berry_material = _material(Color(0.22, 0.39, 0.17))
	var leaf_material := _material(Color(0.32, 0.49, 0.22))
	var trunk_material := _material(Color(0.29, 0.19, 0.11))
	var rock_material := _material(Color(0.43, 0.45, 0.42))
	var berry_fruit_material := _material(Color(0.43, 0.12, 0.22))

	# Berry patches are concentrated on the valley floor near the river.
	for i in range(48):
		var bush: Node3D = Node3D.new()
		bush.set_script(BerryBushScript)
		bush.name = "BerryBush_%02d" % i
		var x: float = rng.randf_range(-62.0, 62.0)
		var z: float = rng.randf_range(-88.0, 88.0)
		var river_distance: float = absf(x - _river_center(z))
		if river_distance < 13.0:
			x += 17.0 if x >= _river_center(z) else -17.0
		bush.position = Vector3(x, get_terrain_height(x, z), z)
		add_child(bush)
		var shrub := MeshInstance3D.new()
		var shrub_mesh := SphereMesh.new()
		shrub_mesh.radius = 1.15
		shrub_mesh.height = 1.65
		shrub.mesh = shrub_mesh
		shrub.material_override = berry_material
		shrub.position.y = 0.85
		shrub.scale = Vector3(1.2, 0.8, 1.0)
		bush.add_child(shrub)
		for berry_index in range(5):
			var fruit := MeshInstance3D.new()
			var fruit_mesh := SphereMesh.new()
			fruit_mesh.radius = 0.18
			fruit_mesh.height = 0.32
			fruit.mesh = fruit_mesh
			fruit.material_override = berry_fruit_material
			fruit.position = Vector3(rng.randf_range(-0.85, 0.85), rng.randf_range(0.45, 1.35), rng.randf_range(-0.75, 0.75))
			bush.add_child(fruit)

	# Trees frame the valley and climb the lower mountain slopes.
	for i in range(115):
		var side_sign := -1.0 if i % 2 == 0 else 1.0
		var x := side_sign * rng.randf_range(68.0, 130.0)
		var z := rng.randf_range(-96.0, 96.0)
		_add_tree(Vector3(x, get_terrain_height(x, z), z), trunk_material, leaf_material, rng.randf_range(0.8, 1.35))

	# Rocks are scattered more sparsely across the slopes and river margins.
	for i in range(72):
		var x := rng.randf_range(-132.0, 132.0)
		var z := rng.randf_range(-150.0, 150.0)
		var rock := MeshInstance3D.new()
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = rng.randf_range(0.65, 1.6)
		rock_mesh.height = rock_mesh.radius * 1.25
		rock.mesh = rock_mesh
		rock.material_override = rock_material
		rock.position = Vector3(x, get_terrain_height(x, z) + 0.35, z)
		rock.scale = Vector3(rng.randf_range(0.8, 1.5), rng.randf_range(0.55, 0.9), rng.randf_range(0.8, 1.3))
		rock.rotation.y = rng.randf_range(0.0, TAU)
		add_child(rock)


func _add_tree(at: Vector3, trunk_material: StandardMaterial3D, leaf_material: StandardMaterial3D, scale_factor: float) -> void:
	var tree := Node3D.new()
	tree.position = at
	tree.scale = Vector3.ONE * scale_factor
	add_child(tree)

	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.28
	trunk_mesh.bottom_radius = 0.48
	trunk_mesh.height = 4.2
	trunk.mesh = trunk_mesh
	trunk.material_override = trunk_material
	trunk.position.y = 2.1
	tree.add_child(trunk)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 2.25
	crown_mesh.height = 4.4
	crown.mesh = crown_mesh
	crown.material_override = leaf_material
	crown.position.y = 5.0
	crown.scale = Vector3(1.0, 1.15, 0.95)
	tree.add_child(crown)


func _create_villagers() -> void:
	for i in range(30):
		var villager := Node3D.new()
		villager.name = "Villager_%02d" % (i + 1)
		villager.set_script(VillagerScript)
		var spawn := Vector3(rng.randf_range(-48.0, 48.0), 0.0, rng.randf_range(-82.0, 82.0))
		spawn.y = get_terrain_height(spawn.x, spawn.z)
		add_child(villager)
		villager.call("setup", self, spawn, i)


func _setup_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_rig.add_child(camera_pivot)

	world_camera = Camera3D.new()
	world_camera.name = "WorldCamera"
	world_camera.position = Vector3(0.0, 100.0, 135.0)
	world_camera.fov = 48.0
	world_camera.look_at(Vector3.ZERO, Vector3.UP)
	world_camera.current = true
	camera_pivot.add_child(world_camera)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			camera_dragging = mouse_button.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if camera_dragging else Input.MOUSE_MODE_VISIBLE
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera(-18.0)
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera(18.0)
	elif event is InputEventMouseMotion and camera_dragging:
		var mouse_motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-mouse_motion.relative.x * mouse_look_sensitivity)
		camera_pitch = clampf(camera_pitch - mouse_motion.relative.y * mouse_look_sensitivity, -1.35, 1.35)
		camera_pivot.rotation.x = camera_pitch


func _zoom_camera(amount: float) -> void:
	camera_distance = clampf(camera_distance + amount, 45.0, 650.0)
	world_camera.position = world_camera.position.normalized() * camera_distance


func _process(delta: float) -> void:
	if camera_rig == null:
		return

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
		movement = movement.normalized()
		camera_rig.global_position += camera_rig.global_basis * Vector3(movement.x, 0.0, movement.z) * camera_move_speed * delta

	if Input.is_key_pressed(KEY_PAGEUP):
		camera_rig.position.y += camera_move_speed * delta
	if Input.is_key_pressed(KEY_PAGEDOWN):
		camera_rig.position.y -= camera_move_speed * delta

	if Input.is_key_pressed(KEY_Q):
		camera_rig.rotate_y(camera_rotate_speed * delta)
	if Input.is_key_pressed(KEY_E):
		camera_rig.rotate_y(-camera_rotate_speed * delta)

	# Keep the camera above the terrain and inside the playable valley.
	var camera_position: Vector3 = world_camera.global_position
	var ground_height: float = get_terrain_height(camera_position.x, camera_position.z)
	if camera_position.y < ground_height + 3.0:
		camera_rig.global_position.y += ground_height + 3.0 - camera_position.y

	camera_rig.position.x = clampf(camera_rig.position.x, -WORLD_HALF_WIDTH + 8.0, WORLD_HALF_WIDTH - 8.0)
	camera_rig.position.z = clampf(camera_rig.position.z, -WORLD_HALF_LENGTH + 8.0, WORLD_HALF_LENGTH - 8.0)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
