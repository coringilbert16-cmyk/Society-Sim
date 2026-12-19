extends Node3D

const VillagerScript = preload("res://scripts/villager.gd")
const VoxelTerrainScript: Script = preload("res://scripts/voxel_terrain.gd")
const BerryBushScript: Script = preload("res://scripts/berry_bush.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")

const WORLD_HALF_WIDTH := 96.0
const WORLD_HALF_LENGTH := 64.0

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Optional per-meeple innate trait dictionaries, indexed by villager spawn order.
@export var villager_trait_profiles: Array[Dictionary] = []
var world_knowledge: Node
var berry_material: StandardMaterial3D
var camera_rig: Node3D
var camera_pivot: Node3D
var world_camera: Camera3D
var camera_move_speed: float = 48.0
var camera_rotate_speed: float = 1.4
var mouse_look_sensitivity: float = 0.005
var camera_dragging: bool = false
var camera_pitch: float = 0.0
var camera_distance: float = 145.0


func _ready() -> void:
	rng.seed = 481516
	world_knowledge = WorldKnowledgeScript.new() as Node
	world_knowledge.name = "WorldKnowledge"
	add_child(world_knowledge)
	_setup_lighting()
	_create_terrain()
	_create_resources()
	_create_villagers()
	_setup_camera()


func get_terrain_height(x: float, z: float) -> float:
	var river_distance := absf(x - _river_center(z))
	var valley_roll := 2.2 + 0.55 * sin(z * 0.075 + x * 0.025) * cos(x * 0.035)
	var mountain_base := 15.0 * exp(-pow((absf(x) - 78.0) / 29.0, 2.0))
	var mountain_mask := exp(-pow((absf(x) - 82.0) / 31.0, 2.0))
	var peaks := 0.0
	if absf(x) > 48.0:
		for peak_index in range(7):
			var peak_z := -59.0 + float(peak_index) * 19.5
			var peak_x := 78.0 + 5.0 * sin(float(peak_index) * 1.71)
			var peak_width_x := 8.0 + float(posmod(peak_index * 7, 5))
			var peak_width_z := 8.0 + float(posmod(peak_index * 11, 6))
			var dx := (absf(x) - peak_x) / peak_width_x
			var dz := (z - peak_z) / peak_width_z
			peaks += (35.0 + float(posmod(peak_index * 13, 17))) * exp(-(dx * dx + dz * dz))
	var jagged_ridge := mountain_mask * (
		4.8 * absf(sin(x * 0.105 + z * 0.12) * cos(z * 0.16 - x * 0.045))
		+ 2.2 * absf(sin(x * 0.23 - z * 0.19))
	)
	var mountain_height := mountain_base + peaks + jagged_ridge
	var foothill_roughness := mountain_mask * 1.4 * absf(sin(x * 0.31 + z * 0.21) * cos(z * 0.24))
	var river_cut := 0.9 if river_distance <= 1.0 else 0.9 * exp(-pow((river_distance - 1.0) / 0.9, 2.0))
	return maxf(0.2, valley_roll + mountain_height + foothill_roughness - river_cut)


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
	environment.ambient_light_energy = 0.72
	environment_node.environment = environment
	add_child(environment_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)


func _create_terrain() -> void:
	var voxel_terrain: Node3D = VoxelTerrainScript.new() as Node3D
	voxel_terrain.name = "HexPrismTerrain"
	add_child(voxel_terrain)
	voxel_terrain.call("generate", Callable(self, "get_terrain_height"), Callable(self, "_river_center"))


func _river_center(z: float) -> float:
	var progress := (z + WORLD_HALF_LENGTH) / (WORLD_HALF_LENGTH * 2.0)
	return lerpf(10.0, -10.0, progress) + sin(progress * PI * 2.0) * 4.5


func _create_resources() -> void:
	# Berry patches stay in the broad, relatively level meadow.
	for i in range(90):
		var bush: Node3D = Node3D.new()
		bush.set_script(BerryBushScript)
		bush.set("berries_remaining", 9)
		bush.name = "BerryBush_%02d" % i
		bush.add_to_group("perceivable")
		bush.set_meta("object_type_id", "berry_bush")
		bush.set_meta("discovery_instance_id", "berry_bush_%02d" % i)
		bush.set_meta("observation_data", {"visible_form": "A leafy shrub bearing small red fruits", "visual_hints": ["leafy", "woody"]})
		bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
		bush.set_meta("break_stage", "intact")
		var x: float = rng.randf_range(-48.0, 48.0)
		var z: float = rng.randf_range(-58.0, 58.0)
		if absf(x - _river_center(z)) < 5.0:
			x += 6.0 if x >= _river_center(z) else -6.0
		bush.position = Vector3(x, get_terrain_height(x, z), z)
		add_child(bush)
		_add_voxel_bush(bush)

	# Woodlands follow the foothills, with breaks that reveal the mountain skyline.
	for i in range(110):
		var side_sign := -1.0 if i % 2 == 0 else 1.0
		var x := side_sign * rng.randf_range(57.0, 72.0)
		var z := rng.randf_range(-60.0, 60.0)
		_add_tree(Vector3(x, get_terrain_height(x, z), z), rng.randf_range(0.85, 1.3))

	# Exposed boulders are scattered near the foothills.
	var rock_material := _material(Color(0.43, 0.46, 0.45))
	for i in range(70):
		var side_sign := -1.0 if i % 2 == 0 else 1.0
		var x := side_sign * rng.randf_range(48.0, 91.0)
		var z := rng.randf_range(-61.0, 61.0)
		var rock := MeshInstance3D.new()
		var rock_mesh := BoxMesh.new()
		rock_mesh.size = Vector3(rng.randf_range(0.8, 1.8), rng.randf_range(0.6, 1.2), rng.randf_range(0.8, 1.8))
		rock.mesh = rock_mesh
		rock.add_to_group("perceivable")
		rock.set_meta("object_type_id", "rock")
		rock.set_meta("discovery_instance_id", "rock_%02d" % i)
		rock.set_meta("observation_data", {"visible_form": "A hard, irregular solid", "visual_hints": ["hard", "irregular"]})
		rock.set_meta("break_yields", {"stone": 2})
		rock.material_override = rock_material
		rock.position = Vector3(x, get_terrain_height(x, z) + 0.35, z)
		rock.rotation.y = rng.randf_range(0.0, TAU)
		add_child(rock)


func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
	var pickup := Node3D.new()
	pickup.name = "Resource_%s" % material_id.capitalize()
	pickup.set_script(load("res://scripts/resource_pickup.gd"))
	pickup.set_meta("resource_material_id", material_id)
	pickup.set_meta("object_type_id", "material_" + material_id)
	pickup.set_meta("discovery_instance_id", "resource_%s_%d" % [material_id, pickup.get_instance_id()])
	pickup.set_meta("observation_data", {"visible_form": "A loose piece of " + material_id.replace("_", " ")})
	pickup.add_to_group("perceivable")
	pickup.global_position = at
	add_child(pickup)
	return pickup


func _add_voxel_bush(parent: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_colors := [Color(0.19, 0.43, 0.16), Color(0.25, 0.53, 0.19), Color(0.32, 0.59, 0.22)]
	for layer in range(4):
		var y := 0.25 + float(layer) * 0.35
		for ix in range(-2, 3):
			for iz in range(-2, 3):
				if absf(float(ix)) + absf(float(iz)) > (4.0 if layer < 2 else 3.0):
					continue
				var center := Vector3(float(ix) * 0.32, y, float(iz) * 0.32)
				var color: Color = leaf_colors[posmod(ix * 3 + iz * 5 + layer, leaf_colors.size())]
				_add_voxel_block(surface, center, Vector3.ONE * 0.34, color)
	surface.generate_normals()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = surface.commit()
	mesh_instance.material_override = _voxel_material()
	parent.add_child(mesh_instance)

	var berry_material := _material(Color(0.58, 0.10, 0.24))
	for berry_index in range(9):
		var angle := float(berry_index) * TAU / 9.0
		var berry := MeshInstance3D.new()
		berry.name = "Berry_%02d" % (berry_index + 1)
		berry.add_to_group("perceivable")
		berry.set_meta("object_type_id", "berry")
		berry.set_meta("discovery_instance_id", "%s_berry_%02d" % [str(parent.get_meta("discovery_instance_id")), berry_index + 1])
		berry.set_meta("observation_data", {"visible_form": "A small red spherical fruit", "visual_hints": ["small", "red", "fruit_like"]})
		berry.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
		berry.set_meta("resource_material_id", "berries")
		var berry_mesh := SphereMesh.new()
		berry_mesh.radius = 0.09
		berry_mesh.height = 0.18
		berry.mesh = berry_mesh
		berry.material_override = berry_material
		berry.position = Vector3(cos(angle) * 0.62, 0.48 + float(berry_index % 3) * 0.28, sin(angle) * 0.62)
		parent.add_child(berry)


func _add_tree(at: Vector3, scale_factor: float) -> void:
	var tree := Node3D.new()
	tree.add_to_group("perceivable")
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", "tree_%d" % tree.get_instance_id())
	tree.set_meta("observation_data", {"visible_form": "A tall plant with a woody trunk and leafy crown", "visual_hints": ["tall", "woody", "leafy"]})
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.position = at
	tree.scale = Vector3.ONE * scale_factor
	add_child(tree)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in range(10):
		_add_voxel_block(surface, Vector3(0.0, 0.2 + float(y) * 0.38, 0.0), Vector3(0.42, 0.42, 0.42), Color(0.34, 0.20, 0.11))
	for branch in range(4):
		var angle := float(branch) * PI * 0.5
		var offset := Vector3(cos(angle) * 0.42, 2.5 + float(branch % 2) * 0.35, sin(angle) * 0.42)
		_add_voxel_block(surface, offset, Vector3(0.38, 0.38, 0.38), Color(0.38, 0.23, 0.12))
	for layer in range(5):
		var y := 2.7 + float(layer) * 0.48
		var extent := 2 - int(absf(float(layer) - 2.0) * 0.5)
		for ix in range(-extent, extent + 1):
			for iz in range(-extent, extent + 1):
				if absf(float(ix)) + absf(float(iz)) > float(extent * 2) - 0.5:
					continue
				if (ix * 7 + iz * 11 + layer * 5) % 7 == 0:
					continue
				var color := Color(0.16, 0.42, 0.18) if posmod(ix + iz + layer, 3) == 0 else Color(0.24, 0.53, 0.21)
				_add_voxel_block(surface, Vector3(float(ix) * 0.58, y, float(iz) * 0.58), Vector3.ONE * 0.62, color)
	surface.generate_normals()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = surface.commit()
	mesh_instance.material_override = _voxel_material()
	tree.add_child(mesh_instance)


func _add_voxel_block(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p000 := center + Vector3(-h.x, -h.y, -h.z)
	var p001 := center + Vector3(-h.x, -h.y, h.z)
	var p010 := center + Vector3(-h.x, h.y, -h.z)
	var p011 := center + Vector3(-h.x, h.y, h.z)
	var p100 := center + Vector3(h.x, -h.y, -h.z)
	var p101 := center + Vector3(h.x, -h.y, h.z)
	var p110 := center + Vector3(h.x, h.y, -h.z)
	var p111 := center + Vector3(h.x, h.y, h.z)
	_add_colored_quad(surface, p001, p101, p111, p011, color)
	_add_colored_quad(surface, p100, p000, p010, p110, color * 0.78)
	_add_colored_quad(surface, p000, p001, p011, p010, color * 0.88)
	_add_colored_quad(surface, p101, p100, p110, p111, color * 0.72)
	_add_colored_quad(surface, p010, p011, p111, p110, color * 1.08)
	_add_colored_quad(surface, p000, p100, p101, p001, color * 0.68)


func _add_colored_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.add_vertex(d)


func _voxel_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _create_villagers() -> void:
	for i in range(30):
		var villager := Node3D.new()
		villager.name = "Villager_%02d" % (i + 1)
		villager.set_script(VillagerScript)
		var spawn := Vector3(rng.randf_range(-42.0, 42.0), 0.0, rng.randf_range(-50.0, 50.0))
		spawn.y = get_terrain_height(spawn.x, spawn.z)
		add_child(villager)
		var initial_traits: Dictionary = {}
		if i < villager_trait_profiles.size():
			initial_traits = villager_trait_profiles[i]
		villager.call("setup", self, spawn, i, initial_traits)


func _setup_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_rig.add_child(camera_pivot)
	world_camera = Camera3D.new()
	world_camera.name = "WorldCamera"
	world_camera.position = Vector3(0.0, 78.0, 105.0)
	world_camera.fov = 48.0
	world_camera.look_at(Vector3(0.0, 12.0, 0.0), Vector3.UP)
	world_camera.current = true
	camera_pivot.add_child(world_camera)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			camera_dragging = mouse_button.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if camera_dragging else Input.MOUSE_MODE_VISIBLE
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera(-24.0)
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera(24.0)
	elif event is InputEventMouseMotion and camera_dragging:
		var mouse_motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-mouse_motion.relative.x * mouse_look_sensitivity)
		camera_pitch = clampf(camera_pitch - mouse_motion.relative.y * mouse_look_sensitivity, -1.35, 1.35)
		camera_pivot.rotation.x = camera_pitch


func _zoom_camera(amount: float) -> void:
	camera_distance = clampf(camera_distance + amount, 75.0, 900.0)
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
