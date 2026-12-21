extends Node3D

const VillagerScript = preload("res://scripts/villager.gd")
const VoxelTerrainScript: Script = preload("res://scripts/voxel_terrain.gd")
const BerryBushScript: Script = preload("res://scripts/berry_bush.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const TraitGeneratorScript: Script = preload("res://scripts/characters/trait_generator.gd")
const WorldGenerationScript = preload("res://scripts/world_generation.gd")
const WorldChunkManagerScript = preload("res://scripts/world_chunk_manager.gd")
const WorldStateStoreScript = preload("res://scripts/world_state_store.gd")
const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const WorldHexRegistryScript = preload("res://scripts/world_hex_registry.gd")

const WORLD_SEED := 481516

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var terrain_generator: RefCounted

## Optional per-meeple innate trait dictionaries, indexed by villager spawn order.
@export var villager_trait_profiles: Array[Dictionary] = []
var world_knowledge: Node
var voxel_terrain: Node3D
var chunk_manager: Node3D
var world_state_store: Node
var world_hex_registry: RefCounted
@export_range(1, 24, 1) var reveal_radius_hexes: int = 6
var berry_material: StandardMaterial3D
var camera_rig: Node3D
var camera_pivot: Node3D
var world_camera: Camera3D
var camera_move_speed: float = 48.0
var camera_rotate_speed: float = 1.4
var mouse_look_sensitivity: float = 0.005
var camera_dragging: bool = false
var camera_pitch: float = 0.0
var camera_distance: float = 132.0
var selected_meeple: Node3D
var selection_beam: MeshInstance3D
var hud_layer: CanvasLayer
var hud_panel: PanelContainer
var hud_title: Label
var hud_content: Label
var active_hud_tab: String = "health"
var chunk_interest_clock := 0.0

# Scene nodes are disposable projections owned by the hex visibility state.
var cell_terrain_nodes: Dictionary = {}
var cell_object_nodes: Dictionary = {}
var environment_records_by_chunk: Dictionary = {}


func _ready() -> void:
	rng.seed = WORLD_SEED
	terrain_generator = load("res://scripts/world_terrain_generator.gd").new()
	terrain_generator.call("configure", WORLD_SEED)
	world_hex_registry = WorldHexRegistryScript.new()
	world_state_store = WorldStateStoreScript.new() as Node
	world_state_store.name = "WorldStateStore"
	add_child(world_state_store)
	world_knowledge = WorldKnowledgeScript.new() as Node
	world_knowledge.name = "WorldKnowledge"
	add_child(world_knowledge)
	_setup_lighting()
	_create_terrain()
	_create_resources()
	_create_villagers()
	_setup_camera()


func get_terrain_height(x: float, z: float) -> float:
	return float(terrain_generator.call("sample_height", x, z))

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
	voxel_terrain = VoxelTerrainScript.new() as Node3D
	voxel_terrain.name = "HexPrismTerrain"
	add_child(voxel_terrain)


func _create_resources() -> void:
	# Preserve the original playable area while routing construction through
	# explicit chunk owners. Streaming/unloading remains disabled at this stage.
	var manager := WorldChunkManagerScript.new()
	manager.name = "WorldChunkManager"
	add_child(manager)
	chunk_manager = manager
	manager.setup(self, voxel_terrain, WORLD_SEED)


func create_chunk_environment_object(parent: Node3D, record: Dictionary) -> Node3D:
	var object_id := str(record["id"])
	var object_position: Vector3 = record["position"]
	match str(record["type"]):
		"berry_bush":
			var bush: Node3D = Node3D.new()
			bush.set_script(BerryBushScript)
			bush.set("berries_remaining", 9)
			bush.name = object_id
			bush.set_meta("object_type_id", "berry_bush")
			bush.set_meta("discovery_instance_id", object_id)
			bush.set_meta("observation_data", {"visible_form": "A leafy shrub bearing small red fruits", "visual_hints": ["leafy", "woody"]})
			bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
			bush.set_meta("break_stage", "intact")
			bush.position = object_position
			if not restore_chunk_object_state(bush, object_id):
				bush.free()
				return null
			bush.add_to_group("perceivable")
			parent.add_child(bush)
			_add_voxel_bush(bush)
			return bush
		"tree":
			return _add_tree(parent, object_position, float(record["scale"]), object_id)
		"rock":
			var rock := MeshInstance3D.new()
			var rock_mesh := BoxMesh.new()
			rock_mesh.size = record["size"]
			rock.mesh = rock_mesh
			rock.set_meta("object_type_id", "rock")
			rock.set_meta("discovery_instance_id", object_id)
			rock.set_meta("observation_data", {"visible_form": "A hard, irregular solid", "visual_hints": ["hard", "irregular"]})
			rock.set_meta("break_yields", {"stone": 2})
			rock.material_override = _material(Color(0.43, 0.46, 0.45))
			rock.position = object_position + Vector3(0.0, 0.35, 0.0)
			rock.rotation.y = float(record["rotation"])
			if not restore_chunk_object_state(rock, object_id):
				rock.free()
				return null
			rock.add_to_group("perceivable")
			parent.add_child(rock)
			return rock
	return null


func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
	var object_id := str(world_state_store.call("create_dynamic_object", material_id, at))
	var pickup := _instantiate_resource_pickup(self, object_id, material_id, at)
	_track_cell_object(WorldHexGridScript.world_to_hex(at), pickup)
	return pickup


func _instantiate_resource_pickup(parent: Node3D, object_id: String, material_id: String, at: Vector3) -> Node3D:
	var pickup := Node3D.new()
	pickup.name = "Resource_%s" % material_id.capitalize()
	pickup.set_script(load("res://scripts/resource_pickup.gd"))
	pickup.set_meta("resource_material_id", material_id)
	pickup.set_meta("object_type_id", "material_" + material_id)
	pickup.set_meta("discovery_instance_id", object_id)
	pickup.set_meta("observation_data", {"visible_form": "A loose piece of " + material_id.replace("_", " ")})
	if material_id == "berries":
		pickup.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	pickup.add_to_group("perceivable")
	pickup.add_to_group("resource_pickup")
	parent.add_child(pickup)
	pickup.global_position = at
	return pickup


func restore_chunk_dynamic_objects(chunk: Node3D, coordinate: Vector2i) -> void:
	var records: Array[Dictionary] = world_state_store.call("get_dynamic_objects_for_chunk", coordinate)
	for record in records:
		_instantiate_resource_pickup(
			chunk,
			str(record["id"]),
			str(record["material_id"]),
			record["position"]
		)


func restore_chunk_object_state(object: Node3D, object_id: String) -> bool:
	return bool(world_state_store.call("apply_object_state", object, object_id))


func persist_object_state(object: Node3D) -> void:
	world_state_store.call("record_object_state", object)


func remove_world_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	world_state_store.call("mark_object_removed", object_id)


func remove_dynamic_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	world_state_store.call("remove_dynamic_object", object_id)


func promote_world_object_to_dynamic(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var record := _dynamic_world_object_record(object)
	if record.is_empty():
		return
	world_state_store.call("promote_world_object_to_dynamic", record)
	object.add_to_group("dynamic_world_object")


func register_dynamic_world_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var record := _dynamic_world_object_record(object)
	if not record.is_empty():
		world_state_store.call("register_dynamic_world_object", record)


func update_dynamic_world_object_position(object: Node3D) -> void:
	register_dynamic_world_object(object)


func _dynamic_world_object_record(object: Node3D) -> Dictionary:
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	var type_id := str(object.get_meta("object_type_id", ""))
	if object_id.is_empty() or type_id not in ["rock", "tree"]:
		return {}
	var record := {
		"id": object_id,
		"kind": "world_object",
		"object_type_id": type_id,
		"position": object.global_position,
		"rotation": object.rotation,
		"scale": object.scale,
		"break_stage": str(object.get_meta("break_stage", "")),
		"break_resistance": float(object.get_meta("break_resistance", 0.0)),
		"break_yields": object.get_meta("break_yields", {}).duplicate(true),
		"observation_data": object.get_meta("observation_data", {}).duplicate(true)
	}
	if object.has_meta("handling_mass"):
		record["handling_mass"] = float(object.get_meta("handling_mass"))
	if object is MeshInstance3D and object.mesh is BoxMesh:
		record["mesh_size"] = (object.mesh as BoxMesh).size
	return record


func _instantiate_dynamic_world_object(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	var type_id := str(record.get("object_type_id", ""))
	var at: Vector3 = record.get("position", Vector3.ZERO)
	var instance: Node3D
	if type_id == "rock":
		var rock := MeshInstance3D.new()
		var rock_mesh := BoxMesh.new()
		rock_mesh.size = record.get("mesh_size", Vector3(0.8, 0.7, 0.8))
		rock.mesh = rock_mesh
		rock.material_override = _material(Color(0.43, 0.46, 0.45))
		rock.position = at
		rock.set_meta("object_type_id", "rock")
		rock.set_meta("break_yields", record.get("break_yields", {"stone": 2}))
		instance = rock
	elif type_id == "tree":
		var saved_tree_scale: Vector3 = record.get("scale", Vector3.ONE)
		instance = _add_tree(self, at, saved_tree_scale.x, "restored_" + object_id)
		if instance == null:
			return null
	else:
		return null
	instance.set_meta("discovery_instance_id", object_id)
	instance.set_meta("object_type_id", type_id)
	instance.set_meta("observation_data", record.get("observation_data", {}))
	instance.set_meta("break_stage", str(record.get("break_stage", "fallen_tree")))
	instance.set_meta("break_resistance", float(record.get("break_resistance", 0.0)))
	instance.set_meta("break_yields", record.get("break_yields", {}))
	if record.has("handling_mass"):
		instance.set_meta("handling_mass", float(record["handling_mass"]))
	instance.rotation = record.get("rotation", Vector3.ZERO)
	instance.scale = record.get("scale", Vector3.ONE)
	instance.add_to_group("perceivable")
	instance.add_to_group("dynamic_world_object")
	if instance.get_parent() == null:
		add_child(instance)
	return instance


func promote_resource_to_dynamic(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	world_state_store.call(
		"promote_resource_to_dynamic",
		str(object.get_meta("discovery_instance_id", "")),
		str(object.get_meta("resource_material_id", "")),
		object.global_position
	)


func set_world_object_carried(object_id: String, carried: bool, at: Vector3) -> void:
	world_state_store.call("set_object_carried", object_id, carried, at)


func update_dynamic_object_position(object_id: String, at: Vector3) -> void:
	world_state_store.call("update_dynamic_object_position", object_id, at)


func register_dynamic_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	var material_id := str(object.get_meta("resource_material_id", ""))
	world_state_store.call("register_dynamic_object", object_id, material_id, object.global_position)


func clear_vision_references() -> void:
	var scene_tree := get_tree()
	if scene_tree == null:
		return
	for meeple in scene_tree.get_nodes_in_group("meeple"):
		if not meeple is Node:
			continue
		var vision: Node = meeple.get("vision")
		if vision != null and is_instance_valid(vision) and vision.has_method("clear_visible_objects"):
			vision.call("clear_visible_objects")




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
		var berry_id := str(berry.get_meta("discovery_instance_id"))
		if not restore_chunk_object_state(berry, berry_id):
			berry.free()
			continue
		berry.add_to_group("perceivable")
		parent.add_child(berry)


func _add_tree(parent: Node3D, at: Vector3, scale_factor: float, stable_id: String) -> Node3D:
	var tree := Node3D.new()
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", stable_id)
	tree.set_meta("observation_data", {"visible_form": "A tall plant with a woody trunk and leafy crown", "visual_hints": ["tall", "woody", "leafy"]})
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.position = at
	tree.scale = Vector3.ONE * scale_factor
	if not restore_chunk_object_state(tree, stable_id):
		tree.free()
		return
	tree.add_to_group("perceivable")
	parent.add_child(tree)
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
	return tree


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
		var initial_traits: Dictionary = TraitGeneratorScript.generate_random_trait_set(rng)
		if i < villager_trait_profiles.size():
			initial_traits.merge(villager_trait_profiles[i], true)
		villager.call("setup", self, spawn, i, initial_traits)
	_update_chunk_interest_sources()


func _setup_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	# The rig is positioned at the camera itself, so yaw rotates in place
	# instead of orbiting the world or making the map appear to spin.
	camera_rig.top_level = true
	camera_rig.global_position = Vector3(0.0, 78.0, 105.0)
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_rig.add_child(camera_pivot)
	world_camera = Camera3D.new()
	world_camera.name = "WorldCamera"
	world_camera.position = Vector3.ZERO
	world_camera.fov = 48.0
	world_camera.look_at(Vector3(0.0, 12.0, 0.0) - camera_rig.global_position, Vector3.UP)
	world_camera.current = true
	camera_pivot.add_child(world_camera)
	_setup_selection_hud()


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
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_LEFT and not camera_dragging:
			if hud_panel == null or not hud_panel.get_global_rect().has_point(mouse_button.position):
				_select_meeple_at(mouse_button.position)
	elif event is InputEventMouseMotion and camera_dragging:
		var mouse_motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-mouse_motion.relative.x * mouse_look_sensitivity)
		camera_pitch = clampf(camera_pitch - mouse_motion.relative.y * mouse_look_sensitivity, -1.35, 1.35)
		camera_pivot.rotation.x = camera_pitch


func _zoom_camera(amount: float) -> void:
	camera_distance = clampf(camera_distance + amount, 75.0, 900.0)
	camera_rig.global_position += world_camera.global_basis * Vector3(0.0, 0.0, amount)


func _activate_hex(cell: Vector2i) -> void:
	_set_hex_terrain(cell, false)
	var cell_id := WorldHexGridScript.cell_id(cell)
	if cell_object_nodes.has(cell_id):
		return
	var live_objects: Array[Node3D] = []
	cell_object_nodes[cell_id] = live_objects
	var center := WorldHexGridScript.cell_center(cell)
	var chunk_coordinates: Dictionary = {}
	for offset_x in [-0.2, 0.0, 0.2]:
		for offset_z in [-0.2, 0.0, 0.2]:
			var coordinate := WorldCoordinatesScript.world_to_chunk(
				Vector3(center.x + offset_x, 0.0, center.y + offset_z)
			)
			chunk_coordinates["%d,%d" % [coordinate.x, coordinate.y]] = coordinate
	for chunk_variant in chunk_coordinates.values():
		var chunk_coordinate: Vector2i = chunk_variant
		var chunk_key := "%d,%d" % [chunk_coordinate.x, chunk_coordinate.y]
		if not environment_records_by_chunk.has(chunk_key):
			environment_records_by_chunk[chunk_key] = WorldGenerationScript.generate_environment_records(
				WORLD_SEED, chunk_coordinate, Callable(self, "get_terrain_height")
			)
		for record_variant in environment_records_by_chunk[chunk_key]:
			var record: Dictionary = record_variant
			if WorldHexGridScript.world_to_hex(record["position"]) != cell:
				continue
			var object := create_chunk_environment_object(self, record)
			if object != null:
				live_objects.append(object)
		_restore_dynamic_objects_for_cell(cell, chunk_coordinates, live_objects)


func _restore_dynamic_objects_for_cell(cell: Vector2i, chunk_coordinates: Dictionary, live_objects: Array[Node3D]) -> void:
	for chunk_variant in chunk_coordinates.values():
		var chunk_coordinate: Vector2i = chunk_variant
		var records: Array[Dictionary] = world_state_store.call("get_dynamic_objects_for_chunk", chunk_coordinate)
		for record in records:
			var position: Vector3 = record.get("position", Vector3.ZERO)
			if WorldHexGridScript.world_to_hex(position) != cell:
				continue
			if str(record.get("kind", "")) == "world_object":
				var moved_object := _instantiate_dynamic_world_object(record)
				if moved_object != null:
					live_objects.append(moved_object)
			else:
				var pickup := _instantiate_resource_pickup(
					self, str(record["id"]), str(record["material_id"]), position
				)
				if pickup != null:
					live_objects.append(pickup)


func _remember_hex(cell: Vector2i) -> void:
	var cell_id := WorldHexGridScript.cell_id(cell)
	var live_objects: Array = cell_object_nodes.get(cell_id, [])
	if not live_objects.is_empty():
		clear_vision_references()
	for object_variant in live_objects:
		var object := object_variant as Node3D
		if object == null or not is_instance_valid(object):
			continue
		if object.has_meta("carried_by"):
			set_world_object_carried(
				str(object.get_meta("discovery_instance_id", "")), true, object.global_position
			)
			continue
		if object.is_in_group("resource_pickup"):
			register_dynamic_object(object)
		elif object.is_in_group("dynamic_world_object"):
			register_dynamic_world_object(object)
		else:
			persist_object_state(object)
			for child in object.find_children("*", "Node3D", true, false):
				if child is Node3D and child.has_meta("discovery_instance_id"):
					persist_object_state(child)
		object.queue_free()
	cell_object_nodes.erase(cell_id)
	_set_hex_terrain(cell, true)


func _set_hex_terrain(cell: Vector2i, remembered: bool) -> void:
	var cell_id := WorldHexGridScript.cell_id(cell)
	var previous: Node = cell_terrain_nodes.get(cell_id)
	if previous != null and is_instance_valid(previous):
		previous.queue_free()
	var mesh := voxel_terrain.call(
		"generate_hex_cell", cell, Callable(self, "get_terrain_height"), remembered
	) as MeshInstance3D
	if mesh == null:
		return
	add_child(mesh)
	cell_terrain_nodes[cell_id] = mesh


func relocate_cell_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	for cell_id in cell_object_nodes.keys():
		var live_objects: Array = cell_object_nodes[cell_id]
		live_objects.erase(object)
	var destination_cell := WorldHexGridScript.world_to_hex(object.global_position)
	if world_hex_registry != null and str(world_hex_registry.call("get_cell_state", destination_cell)) == "active":
		_track_cell_object(destination_cell, object)
		return
	# The destination is currently outside every active Meeple footprint.
	# Persist the moved object and release its scene node until that cell is seen.
	if object.is_in_group("resource_pickup"):
		register_dynamic_object(object)
	elif object.is_in_group("dynamic_world_object"):
		register_dynamic_world_object(object)
	else:
		persist_object_state(object)
	object.queue_free()


func _track_cell_object(cell: Vector2i, object: Node3D) -> void:
	if object == null:
		return
	var cell_id := WorldHexGridScript.cell_id(cell)
	if not cell_object_nodes.has(cell_id):
		cell_object_nodes[cell_id] = []
	var live_objects: Array = cell_object_nodes[cell_id]
	live_objects.append(object)


func _update_chunk_interest_sources() -> void:
	if chunk_manager == null or not is_instance_valid(chunk_manager):
		return
	var meeple_positions: Array[Vector3] = []
	var meeple_footprints: Dictionary = {}
	for meeple in get_tree().get_nodes_in_group("meeple"):
		if not meeple is Node3D or not is_instance_valid(meeple):
			continue
		var meeple_position: Vector3 = meeple.global_position
		meeple_positions.append(meeple_position)
		var owner_id := str(meeple.get("villager_id"))
		var center_cell: Vector2i = WorldHexGridScript.world_to_hex(meeple_position)
		meeple_footprints[owner_id] = WorldHexGridScript.hex_footprint(center_cell, reveal_radius_hexes)
	var transitions: Dictionary = world_hex_registry.call("reconcile_active_footprints", meeple_footprints)
	for cell in transitions.get("activated", []):
		_activate_hex(cell)
	for cell in transitions.get("deactivated", []):
		_remember_hex(cell)


func _process(delta: float) -> void:
	if camera_rig == null:
		return
	chunk_interest_clock -= delta
	if chunk_interest_clock <= 0.0:
		chunk_interest_clock = 0.5
		_update_chunk_interest_sources()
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
	_update_selected_hud()


func _select_meeple_at(screen_position: Vector2) -> void:
	if world_camera == null:
		return
	# Each meeple owns a dedicated Area3D hit target. Raycasting against those
	# targets uses the same camera ray as the visible scene, independent of
	# projected screen-size estimates.
	var ray_origin := world_camera.project_ray_origin(screen_position)
	var ray_end := ray_origin + world_camera.project_ray_normal(screen_position) * 2000.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 2
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var hit_object: Object = hit.get("collider")
	var meeple: Node3D
	if hit_object is Node:
		var node := hit_object as Node
		while node != null:
			if node.is_in_group("meeple"):
				meeple = node as Node3D
				break
			node = node.get_parent()
	_set_selected_meeple(meeple)


func _set_selected_meeple(meeple: Node3D) -> void:
	if selection_beam != null and is_instance_valid(selection_beam):
		selection_beam.queue_free()
	selection_beam = null
	selected_meeple = meeple
	if selected_meeple == null:
		hud_panel.visible = false
		return
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.035
	beam_mesh.bottom_radius = 0.72
	beam_mesh.height = 7.0
	beam_mesh.radial_segments = 24
	selection_beam = MeshInstance3D.new()
	selection_beam.name = "SelectionLightBeam"
	selection_beam.mesh = beam_mesh
	selection_beam.position = Vector3(0.0, 4.0, 0.0)
	selection_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_material := StandardMaterial3D.new()
	beam_material.albedo_color = Color(1.0, 0.82, 0.28, 0.22)
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.emission_enabled = true
	beam_material.emission = Color(1.0, 0.72, 0.16)
	beam_material.emission_energy_multiplier = 0.7
	selection_beam.material_override = beam_material
	selected_meeple.add_child(selection_beam)
	hud_panel.visible = true
	_refresh_meeple_hud()


func _setup_selection_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "MeepleHUD"
	add_child(hud_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)
	hud_panel = PanelContainer.new()
	hud_panel.name = "MeepleInfoPanel"
	hud_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hud_panel.position = Vector2(-370.0, 18.0)
	hud_panel.size = Vector2(350.0, 430.0)
	hud_panel.visible = false
	hud_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(hud_panel)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.085, 0.095, 0.96)
	panel_style.border_color = Color(0.55, 0.58, 0.62, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 14.0
	panel_style.content_margin_right = 14.0
	panel_style.content_margin_top = 12.0
	panel_style.content_margin_bottom = 12.0
	hud_panel.add_theme_stylebox_override("panel", panel_style)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	hud_panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	hud_title = Label.new()
	hud_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_title.add_theme_font_size_override("font_size", 20)
	header.add_child(hud_title)
	var close_button := Button.new()
	close_button.text = "×"
	close_button.custom_minimum_size = Vector2(32.0, 30.0)
	close_button.pressed.connect(_set_selected_meeple.bind(null))
	header.add_child(close_button)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	layout.add_child(tabs)
	for tab in ["health", "stats", "inventory", "activity"]:
		var tab_button := Button.new()
		tab_button.text = {"health": "Health", "stats": "Stats", "inventory": "Inventory", "activity": "Activity"}[tab]
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.pressed.connect(_change_hud_tab.bind(tab))
		tabs.add_child(tab_button)
	layout.add_child(HSeparator.new())
	hud_content = Label.new()
	hud_content.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_content.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hud_content.add_theme_font_size_override("font_size", 15)
	layout.add_child(hud_content)


func _change_hud_tab(tab: String) -> void:
	active_hud_tab = tab
	_refresh_meeple_hud()


func _refresh_meeple_hud() -> void:
	if selected_meeple == null or not is_instance_valid(selected_meeple):
		hud_panel.visible = false
		return
	var profile: Resource = selected_meeple.get("character_profile")
	var state: Resource = selected_meeple.get("character_state")
	if profile == null or state == null:
		return
	hud_title.text = str(profile.get("display_name"))
	if active_hud_tab == "health":
		var injuries: Array = state.get("injuries")
		var injury_text := "None"
		if not injuries.is_empty():
			var injury_names := PackedStringArray()
			for injury in injuries:
				injury_names.append(str(injury.get("name", injury.get("type", "Injury"))))
			injury_text = ", ".join(injury_names)
		var body_parts := PackedStringArray()
		for part in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]:
			body_parts.append("%s %.0f%%" % [part.replace("_", " ").capitalize(), float(state.call("get_body_part_condition", part))])
		hud_content.text = "HEALTH\n%.1f / 100\n\nHunger: %.1f / 100\nThirst: %.1f / 100\nFatigue: %.1f / 100\nStress: %.1f / 100\nExposure: %.1f / 100\n\nBODY PARTS\n%s\n\nInjuries: %s" % [
			float(state.get("health")), float(state.get("hunger")), float(state.get("thirst")),
			float(state.get("fatigue")), float(state.get("stress")), float(state.get("exposure")),
			"\n".join(body_parts), injury_text
		]
	elif active_hud_tab == "stats":
		var traits: Dictionary = profile.get("innate_traits")
		var lines := PackedStringArray(["PHYSICAL TRAITS"])
		for trait_id in ["strength", "endurance", "agility", "constitution", "speed"]:
			var value: Variant = traits.get(trait_id, 1.4 if trait_id == "speed" else 50)
			if trait_id == "speed":
				lines.append("Speed: %.2f m/s" % float(value))
			else:
				lines.append("%s: %s / 100" % [trait_id.capitalize(), str(value)])
		hud_content.text = "\n".join(lines)
	elif active_hud_tab == "inventory":
		var inventory: Dictionary = profile.get("inventory")
		var material_ids: Array = inventory.keys()
		material_ids.sort()
		var lines := PackedStringArray(["INVENTORY"])
		if material_ids.is_empty():
			lines.append("No items carried.")
		else:
			for material_variant in material_ids:
				var material_id := str(material_variant)
				var quantity := int(inventory.get(material_id, 0))
				if quantity <= 0:
					continue
				var display_name := material_id.replace("_", " ").capitalize()
				lines.append("%s    ×%d" % [display_name, quantity])
			if lines.size() == 1:
				lines.append("No items carried.")
		hud_content.text = "\n".join(lines)
	else:
		var history: Array = profile.get("activity_history")
		var lines := PackedStringArray(["RECENT ACTIVITY"])
		if history.is_empty():
			lines.append("No recorded activities yet.")
		else:
			var first_visible_index := maxi(0, history.size() - 10)
			for index in range(history.size() - 1, first_visible_index - 1, -1):
				var entry: Dictionary = history[index]
				lines.append("• " + str(entry.get("activity", "Activity")))
				var stamp := int(entry.get("recorded_at_unix", 0))
				if stamp > 0:
					lines.append("  " + Time.get_datetime_string_from_unix_time(stamp, true))
		hud_content.text = "\n".join(lines)


func _update_selected_hud() -> void:
	if selected_meeple != null and is_instance_valid(selected_meeple) and hud_panel.visible:
		_refresh_meeple_hud()


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
