extends Node3D

const MeepleScript = preload("res://scripts/meeple.gd")
const VoxelTerrainScript: Script = preload("res://scripts/voxel_terrain.gd")
const BerryBushScript: Script = preload("res://scripts/berry_bush.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const WorldTerrainGeneratorScript = preload("res://scripts/world_terrain_generator.gd")
const WorldChunkManagerScript = preload("res://scripts/world_chunk_manager.gd")
const WorldStateStoreScript = preload("res://scripts/world_state_store.gd")
const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const WorldGenerationScript = preload("res://scripts/world_generation.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const WorldHexRegistryScript = preload("res://scripts/world_hex_registry.gd")
const WorldHexGenerationQueueScript = preload("res://scripts/world_hex_generation_queue.gd")
const WORLD_SEED := 481516


var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Optional per-meeple innate trait dictionaries, indexed by meeple spawn order.
@export_range(1, 100, 1) var initial_meeple_count: int = 5
@export var meeple_trait_profiles: Array[Dictionary] = []
var world_knowledge: Node
var berry_material: StandardMaterial3D
var world_camera: Camera3D
var voxel_terrain: Node3D
var visibility_reconcile_clock := 0.0
var last_reconciled_meeple_centers: Dictionary = {}
var terrain_generator: RefCounted
var chunk_manager: Node3D
var world_state_store: Node
var chunk_interest_clock := 0.0
var world_hex_registry: RefCounted
var hex_generation_queue: RefCounted
@export_range(1, 24, 1) var reveal_radius_hexes: int = 6
@export_range(1, 32, 1) var hex_generation_budget_per_frame: int = 8
var terrain_batch_nodes: Dictionary = {}
var terrain_cells_by_tile: Dictionary = {}
var dirty_terrain_batch_keys: Dictionary = {}
const TERRAIN_BATCH_HEX_SIZE: int = 8
var cell_object_nodes: Dictionary = {}
var cell_perceivable_nodes: Dictionary = {}
var perceivable_objects_by_bucket: Dictionary = {}
const PERCEIVABLE_BUCKET_SIZE := 4.0
var environment_records_by_chunk: Dictionary = {}
var environment_records_by_cell: Dictionary = {}
var performance_metrics: Dictionary = {}
# Active hexes retain the deterministic chunk records they currently depend on.
var cell_chunk_keys: Dictionary = {}
var active_chunk_refcounts: Dictionary = {}


func _ready() -> void:
	rng.seed = WORLD_SEED
	terrain_generator = WorldTerrainGeneratorScript.new()
	terrain_generator.call("configure", WORLD_SEED)
	world_hex_registry = WorldHexRegistryScript.new()
	hex_generation_queue = WorldHexGenerationQueueScript.new()
	world_state_store = WorldStateStoreScript.new() as Node
	world_state_store.name = "WorldStateStore"
	add_child(world_state_store)
	world_knowledge = WorldKnowledgeScript.new() as Node
	world_knowledge.name = "WorldKnowledge"
	add_child(world_knowledge)
	_setup_lighting()
	_create_terrain()
	_create_resources()
	_create_meeples()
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
	# Environmental objects are created only when their owning hex becomes active.
	pass

func _process(delta: float) -> void:
	visibility_reconcile_clock -= delta
	if visibility_reconcile_clock <= 0.0:
		visibility_reconcile_clock = 0.2
		var visibility_started := Time.get_ticks_usec()
		_update_hex_visibility()
		_record_performance_sample("visibility_reconciliation", Time.get_ticks_usec() - visibility_started)
	var queue_started := Time.get_ticks_usec()
	_process_hex_generation_queue()
	_record_performance_sample("generation_queue", Time.get_ticks_usec() - queue_started)

func create_chunk_environment_object(parent: Node3D, record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	var object_type := str(record.get("type", ""))
	var at: Vector3 = record.get("position", Vector3.ZERO)
	var object: Node3D
	match object_type:
		"berry_bush":
			var bush := Node3D.new()
			bush.set_script(BerryBushScript)
			bush.set("berries_remaining", 9)
			bush.name = object_id
			bush.set_meta("object_type_id", "berry_bush")
			bush.set_meta("discovery_instance_id", object_id)
			bush.set_meta("observation_data", {"visible_form": "A leafy shrub bearing small red fruits", "visual_hints": ["leafy", "woody"]})
			bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
			bush.set_meta("break_stage", "intact")
			bush.position = at
			if not restore_chunk_object_state(bush, object_id):
				bush.free()
				return null
			bush.add_to_group("perceivable")
			parent.add_child(bush)
			_add_voxel_bush(bush)
			object = bush
		"tree":
			object = _add_tree(at, float(record.get("scale", 1.0)), parent, object_id)
		"rock":
			var rock := MeshInstance3D.new()
			var rock_mesh := BoxMesh.new()
			rock_mesh.size = record.get("size", Vector3.ONE)
			rock.mesh = rock_mesh
			rock.set_meta("object_type_id", "rock")
			rock.set_meta("discovery_instance_id", object_id)
			rock.set_meta("observation_data", {"visible_form": "A hard, irregular solid", "visual_hints": ["hard", "irregular"]})
			rock.set_meta("break_yields", {"stone": 2})
			rock.material_override = _material(Color(0.43, 0.46, 0.45))
			rock.position = at + Vector3(0.0, 0.35, 0.0)
			rock.rotation.y = float(record.get("rotation", 0.0))
			if not restore_chunk_object_state(rock, object_id):
				rock.free()
				return null
			rock.add_to_group("perceivable")
			parent.add_child(rock)
			object = rock
	if object != null:
		object.add_to_group("perceivable")
	return object


func restore_chunk_object_state(object: Node3D, object_id: String) -> bool:
	return bool(world_state_store.call("apply_object_state", object, object_id))


func persist_chunk_state(chunk: Node3D) -> void:
	for object in chunk.find_children("*", "Node3D", true, false):
		if object is Node3D and object.has_meta("discovery_instance_id"):
			world_state_store.call("record_object_state", object)


func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
	var object_id := str(world_state_store.call("create_dynamic_object", material_id, at))
	var pickup := _instantiate_resource_pickup(self, object_id, material_id, at)
	_track_cell_object(WorldHexGridScript.world_to_hex(at), pickup)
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
		if not restore_chunk_object_state(berry, str(berry.get_meta("discovery_instance_id"))):
			berry.free()
			continue
		parent.add_child(berry)


func _add_tree(at: Vector3, scale_factor: float, parent: Node3D = null, stable_id: String = "") -> Node3D:
	var tree := Node3D.new()
	tree.add_to_group("perceivable")
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", stable_id if not stable_id.is_empty() else "tree_%d" % tree.get_instance_id())
	tree.set_meta("observation_data", {"visible_form": "A tall plant with a woody trunk and leafy crown", "visual_hints": ["tall", "woody", "leafy"]})
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.position = at
	tree.scale = Vector3.ONE * scale_factor
	var tree_parent := parent if parent != null else self
	tree_parent.add_child(tree)
	if not stable_id.is_empty() and not restore_chunk_object_state(tree, stable_id):
		tree.free()
		return null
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


func _create_meeples() -> void:
	for i in range(initial_meeple_count):
		var meeple := Node3D.new()
		meeple.name = "Meeple_%02d" % (i + 1)
		meeple.set_script(MeepleScript)
		var spawn := Vector3(rng.randf_range(-42.0, 42.0), 0.0, rng.randf_range(-50.0, 50.0))
		spawn.y = get_terrain_height(spawn.x, spawn.z)
		add_child(meeple)
		var initial_traits: Dictionary = {}
		if i < meeple_trait_profiles.size():
			initial_traits = meeple_trait_profiles[i]
		meeple.call("setup", self, spawn, i, initial_traits)


func _setup_camera() -> void:
	var camera_controller := Node.new()
	camera_controller.set_script(load("res://scripts/world_camera_controller.gd"))
	camera_controller.name = "WorldCameraController"
	add_child(camera_controller)
	camera_controller.call(
		"setup",
		Callable(self, "get_terrain_height"),
		0.0,
		0.0
	)
	world_camera = camera_controller.call("get_camera") as Camera3D
	var selection_controller := Node.new()
	selection_controller.set_script(load("res://scripts/meeple_selection_controller.gd"))
	selection_controller.name = "MeepleSelectionController"
	add_child(selection_controller)
	selection_controller.call("setup", self, world_camera)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material

func _update_hex_visibility() -> void:
	if world_hex_registry == null or hex_generation_queue == null:
		return
	var current_centers: Dictionary = {}
	for meeple in get_tree().get_nodes_in_group("meeple"):
		if not meeple is Node3D or not is_instance_valid(meeple):
			continue
		var meeple_node := meeple as Node3D
		var stable_id := str(meeple_node.get_meta("discovery_instance_id", meeple_node.name))
		current_centers[stable_id] = WorldHexGridScript.world_to_hex(meeple_node.global_position)

	# Meeples usually remain in the same hex for many frames. Avoid rebuilding
	# every full reveal footprint and reconciling all ownership until one moves.
	if current_centers == last_reconciled_meeple_centers:
		return

	var footprints: Dictionary = {}
	for owner_id in current_centers:
		var center: Vector2i = current_centers[owner_id]
		footprints[owner_id] = WorldHexGridScript.hex_footprint(center, reveal_radius_hexes)
	var transitions: Dictionary = world_hex_registry.call("reconcile_active_footprints", footprints)
	last_reconciled_meeple_centers = current_centers.duplicate()
	for cell in transitions.get("activated", []):
		hex_generation_queue.call("request", cell, true)
	for cell in transitions.get("deactivated", []):
		hex_generation_queue.call("request", cell, false)


func _get_current_meeple_hex_centers() -> Array[Vector2i]:
	var centers: Array[Vector2i] = []
	for meeple in get_tree().get_nodes_in_group("meeple"):
		if meeple is Node3D and is_instance_valid(meeple):
			centers.append(WorldHexGridScript.world_to_hex(meeple.global_position))
	return centers

func _process_hex_generation_queue() -> void:
	if hex_generation_queue == null:
		return
	var centers := _get_current_meeple_hex_centers()
	for _work_index in range(maxi(1, hex_generation_budget_per_frame)):
		var request_data: Dictionary = hex_generation_queue.call("pop_nearest", centers)
		if request_data.is_empty():
			break
		var cell: Vector2i = request_data["cell"]
		var wants_active := bool(request_data["active"])
		var state := str(world_hex_registry.call("get_cell_state", cell))
		if wants_active and state == "active":
			var activation_started := Time.get_ticks_usec()
			_activate_hex(cell)
			_record_performance_sample("hex_activation", Time.get_ticks_usec() - activation_started)
		elif not wants_active and state == "remembered":
			var deactivation_started := Time.get_ticks_usec()
			_remember_hex(cell)
			_record_performance_sample("hex_deactivation", Time.get_ticks_usec() - deactivation_started)
	_flush_dirty_terrain_batches()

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
	var retained_chunk_keys: Array[String] = []
	for chunk_variant in chunk_coordinates.values():
		var chunk_coordinate: Vector2i = chunk_variant
		var chunk_key := "%d,%d" % [chunk_coordinate.x, chunk_coordinate.y]
		retained_chunk_keys.append(chunk_key)
		active_chunk_refcounts[chunk_key] = int(active_chunk_refcounts.get(chunk_key, 0)) + 1
		if not environment_records_by_chunk.has(chunk_key):
			var generated_records: Array[Dictionary] = WorldGenerationScript.generate_environment_records(
				WORLD_SEED, chunk_coordinate, Callable(self, "get_terrain_height")
			)
			environment_records_by_chunk[chunk_key] = generated_records
			# Index each deterministic record by its owning hex once, rather
			# than rescanning neighboring chunk arrays for every activated hex.
			for generated_record in generated_records:
				var record_cell: Vector2i = WorldHexGridScript.world_to_hex(generated_record["position"])
				var record_cell_id := WorldHexGridScript.cell_id(record_cell)
				if not environment_records_by_cell.has(record_cell_id):
					environment_records_by_cell[record_cell_id] = []
				environment_records_by_cell[record_cell_id].append(generated_record)

	cell_chunk_keys[cell_id] = retained_chunk_keys
	for record_variant in environment_records_by_cell.get(cell_id, []):
		var record: Dictionary = record_variant
		var object := create_chunk_environment_object(self, record)
		if object != null:
			live_objects.append(object)
	_restore_dynamic_objects_for_cell(cell, chunk_coordinates, live_objects)
	_cache_cell_perceivable_objects(cell_id, live_objects)


## Release generated records once their final active hex no longer needs them.
## The world-state store retains mutations, so a later activation can regenerate
## the deterministic records and reapply harvested/removed object state.
func _release_cell_environment_chunks(cell_id: String) -> void:
	var chunk_keys: Array = cell_chunk_keys.get(cell_id, [])
	cell_chunk_keys.erase(cell_id)
	for chunk_key_variant in chunk_keys:
		var chunk_key := str(chunk_key_variant)
		var remaining := maxi(0, int(active_chunk_refcounts.get(chunk_key, 0)) - 1)
		if remaining > 0:
			active_chunk_refcounts[chunk_key] = remaining
			continue
		active_chunk_refcounts.erase(chunk_key)
		if not environment_records_by_chunk.has(chunk_key):
			continue
		var records: Array = environment_records_by_chunk[chunk_key]
		environment_records_by_chunk.erase(chunk_key)
		for record_variant in records:
			var record: Dictionary = record_variant
			var record_cell_id := WorldHexGridScript.cell_id(
				WorldHexGridScript.world_to_hex(record.get("position", Vector3.ZERO))
			)
			if not environment_records_by_cell.has(record_cell_id):
				continue
			var indexed_records: Array = environment_records_by_cell[record_cell_id]
			for index in range(indexed_records.size() - 1, -1, -1):
				if str(indexed_records[index].get("id", "")) == str(record.get("id", "")):
					indexed_records.remove_at(index)
			if indexed_records.is_empty():
				environment_records_by_cell.erase(record_cell_id)
			else:
				environment_records_by_cell[record_cell_id] = indexed_records


func get_environment_cache_diagnostics() -> Dictionary:
	return {
		"cached_environment_chunks": environment_records_by_chunk.size(),
		"active_environment_chunk_references": active_chunk_refcounts.size()
	}


func _restore_dynamic_objects_for_cell(cell: Vector2i, chunk_coordinates: Dictionary, live_objects: Array[Node3D]) -> void:
	for chunk_variant in chunk_coordinates.values():
		var chunk_coordinate: Vector2i = chunk_variant
		var records: Array[Dictionary] = world_state_store.call("get_dynamic_objects_for_chunk", chunk_coordinate)
		for record in records:
			var position: Vector3 = record.get("position", Vector3.ZERO)
			if WorldHexGridScript.world_to_hex(position) != cell:
				continue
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
		if object.is_in_group("resource_pickup"):
			register_dynamic_object(object)
		else:
			persist_object_state(object)
			for child in object.find_children("*", "Node3D", true, false):
				if child is Node3D and child.has_meta("discovery_instance_id"):
					persist_object_state(child)
		object.queue_free()
	cell_object_nodes.erase(cell_id)
	_unindex_cell_perceivable_objects(cell_id)
	cell_perceivable_nodes.erase(cell_id)
	_release_cell_environment_chunks(cell_id)
	_set_hex_terrain(cell, true)

func _set_hex_terrain(cell: Vector2i, remembered: bool) -> void:
	var tile_key := _terrain_tile_key(cell)
	if not terrain_cells_by_tile.has(tile_key):
		terrain_cells_by_tile[tile_key] = {}
	var tile_cells: Dictionary = terrain_cells_by_tile[tile_key]
	var cell_id := WorldHexGridScript.cell_id(cell)
	tile_cells[cell_id] = {"cell": cell, "remembered": remembered}
	# Multiple hex transitions often affect the same 8x8 tile in one frame.
	# Defer the mesh rebuild so each dirty tile is rebuilt only once per frame.
	dirty_terrain_batch_keys[tile_key] = true


func _flush_dirty_terrain_batches() -> void:
	if dirty_terrain_batch_keys.is_empty():
		return
	var tile_keys: Array = dirty_terrain_batch_keys.keys()
	dirty_terrain_batch_keys.clear()
	for tile_key_variant in tile_keys:
		_rebuild_terrain_batch(str(tile_key_variant))


func _terrain_tile_key(cell: Vector2i) -> String:
	var tile_q := floori(float(cell.x) / float(TERRAIN_BATCH_HEX_SIZE))
	var tile_r := floori(float(cell.y) / float(TERRAIN_BATCH_HEX_SIZE))
	return "%d,%d" % [tile_q, tile_r]


func _rebuild_terrain_batch(tile_key: String) -> void:
	var previous: Node = terrain_batch_nodes.get(tile_key)
	if previous != null and is_instance_valid(previous):
		previous.queue_free()
	var tile_cells: Dictionary = terrain_cells_by_tile.get(tile_key, {})
	if tile_cells.is_empty():
		terrain_batch_nodes.erase(tile_key)
		return
	var cells: Array[Vector2i] = []
	var remembered_cells: Dictionary = {}
	for cell_id in tile_cells:
		var entry: Dictionary = tile_cells[cell_id]
		var cell: Vector2i = entry["cell"]
		cells.append(cell)
		remembered_cells[cell_id] = bool(entry["remembered"])
	var mesh_started := Time.get_ticks_usec()
	var mesh := voxel_terrain.call(
		"generate_hex_batch", cells, remembered_cells, Callable(self, "get_terrain_height")
	) as MeshInstance3D
	_record_performance_sample("terrain_batch_mesh_generation", Time.get_ticks_usec() - mesh_started)
	if mesh == null:
		return
	add_child(mesh)
	terrain_batch_nodes[tile_key] = mesh


## Return only live objects owned by active hexes, avoiding a scene-wide
## group scan. The final distance filter keeps vision work local to its observer.

func _get_perceivable_object_position(object: Node3D) -> Vector3:
	return object.global_position if object.is_inside_tree() else object.position


func _perceivable_bucket_key(position: Vector3) -> String:
	var bucket_x := floori(position.x / PERCEIVABLE_BUCKET_SIZE)
	var bucket_z := floori(position.z / PERCEIVABLE_BUCKET_SIZE)
	return "%d,%d" % [bucket_x, bucket_z]


func _index_perceivable_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var bucket_key := _perceivable_bucket_key(_get_perceivable_object_position(object))
	if not perceivable_objects_by_bucket.has(bucket_key):
		perceivable_objects_by_bucket[bucket_key] = {}
	var bucket: Dictionary = perceivable_objects_by_bucket[bucket_key]
	bucket[object.get_instance_id()] = object


func _unindex_cell_perceivable_objects(cell_id: String) -> void:
	var objects: Array = cell_perceivable_nodes.get(cell_id, [])
	for object_variant in objects:
		var object := object_variant as Node3D
		if object == null or not is_instance_valid(object):
			continue
		var bucket_key := _perceivable_bucket_key(_get_perceivable_object_position(object))
		if not perceivable_objects_by_bucket.has(bucket_key):
			continue
		var bucket: Dictionary = perceivable_objects_by_bucket[bucket_key]
		bucket.erase(object.get_instance_id())
		if bucket.is_empty():
			perceivable_objects_by_bucket.erase(bucket_key)


func _cache_cell_perceivable_objects(cell_id: String, objects: Array[Node3D]) -> void:
	var perceivable: Array[Node3D] = []
	for object in objects:
		if object == null or not is_instance_valid(object):
			continue
		if object.is_in_group("perceivable"):
			perceivable.append(object)
			_index_perceivable_object(object)
		for child_variant in object.find_children("*", "Node3D", true, false):
			var child := child_variant as Node3D
			if child != null and is_instance_valid(child) and child.is_in_group("perceivable"):
				perceivable.append(child)
				_index_perceivable_object(child)
	cell_perceivable_nodes[cell_id] = perceivable


func get_active_perceivable_objects_near(observer_position: Vector3, max_distance: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var max_distance_squared := max_distance * max_distance
	var minimum_x := floori((observer_position.x - max_distance) / PERCEIVABLE_BUCKET_SIZE)
	var maximum_x := floori((observer_position.x + max_distance) / PERCEIVABLE_BUCKET_SIZE)
	var minimum_z := floori((observer_position.z - max_distance) / PERCEIVABLE_BUCKET_SIZE)
	var maximum_z := floori((observer_position.z + max_distance) / PERCEIVABLE_BUCKET_SIZE)
	for bucket_x in range(minimum_x, maximum_x + 1):
		for bucket_z in range(minimum_z, maximum_z + 1):
			var bucket_key := "%d,%d" % [bucket_x, bucket_z]
			var bucket: Dictionary = perceivable_objects_by_bucket.get(bucket_key, {})
			for object_variant in bucket.values():
				var object := object_variant as Node3D
				if object == null or not is_instance_valid(object):
					continue
				var object_offset: Vector3 = _get_perceivable_object_position(object) - observer_position
				object_offset.y = 0.0
				if object_offset.length_squared() <= max_distance_squared:
					result.append(object)
	return result

func _track_cell_object(cell: Vector2i, object: Node3D) -> void:
	if object == null:
		return
	var cell_id := WorldHexGridScript.cell_id(cell)
	if not cell_object_nodes.has(cell_id):
		cell_object_nodes[cell_id] = []
	var live_objects: Array = cell_object_nodes[cell_id]
	live_objects.append(object)
	if object.is_in_group("perceivable"):
		if not cell_perceivable_nodes.has(cell_id):
			cell_perceivable_nodes[cell_id] = []
		var perceivable: Array = cell_perceivable_nodes[cell_id]
		perceivable.append(object)
		_index_perceivable_object(object)

func _instantiate_resource_pickup(parent: Node3D, object_id: String, material_id: String, at: Vector3) -> Node3D:
	var pickup := Node3D.new()
	pickup.name = "Resource_%s" % material_id.capitalize()
	pickup.set_script(load("res://scripts/resource_pickup.gd"))
	pickup.set_meta("resource_material_id", material_id)
	pickup.set_meta("object_type_id", "material_" + material_id)
	pickup.set_meta("discovery_instance_id", object_id)
	pickup.set_meta("observation_data", {"visible_form": "A loose piece of " + material_id.replace("_", " ")})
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



func _get_indexed_perceivable_object_count() -> int:
	var count := 0
	for objects in cell_perceivable_nodes.values():
		count += objects.size()
	return count


func _record_performance_sample(metric_name: String, elapsed_usec: int) -> void:
	var metric: Dictionary = performance_metrics.get(metric_name, {
		"last_usec": 0,
		"max_usec": 0,
		"total_usec": 0,
		"samples": 0
	})
	metric["last_usec"] = elapsed_usec
	metric["max_usec"] = maxi(int(metric["max_usec"]), elapsed_usec)
	metric["total_usec"] = int(metric["total_usec"]) + elapsed_usec
	metric["samples"] = int(metric["samples"]) + 1
	performance_metrics[metric_name] = metric


func get_performance_diagnostics() -> Dictionary:
	var vision_scans := 0
	var vision_candidates := 0
	var visible_objects := 0
	var slowest_vision_scan_usec := 0
	var scene_tree := get_tree()
	if scene_tree != null:
		for meeple in scene_tree.get_nodes_in_group("meeple"):
			if not is_instance_valid(meeple):
				continue
			var vision: Node = meeple.get("vision")
			if vision == null or not vision.has_method("get_scan_diagnostics"):
				continue
			var scan_data: Dictionary = vision.call("get_scan_diagnostics")
			vision_scans += int(scan_data.get("scans", 0))
			vision_candidates += int(scan_data.get("total_candidate_checks", 0))
			visible_objects += int(scan_data.get("currently_visible_objects", 0))
			slowest_vision_scan_usec = maxi(slowest_vision_scan_usec, int(scan_data.get("last_scan_duration_usec", 0)))
	return {
		"timings": performance_metrics.duplicate(true),
		"cached_environment_chunks": environment_records_by_chunk.size(),
		"active_environment_chunk_references": active_chunk_refcounts.size(),
		"active_perceivable_objects": _get_indexed_perceivable_object_count(),
		"perceivable_spatial_buckets": perceivable_objects_by_bucket.size(),
		"active_terrain_batches": terrain_batch_nodes.size(),
		"vision_scans": vision_scans,
		"vision_candidate_checks": vision_candidates,
		"currently_visible_objects": visible_objects,
		"slowest_vision_scan_usec": slowest_vision_scan_usec
	}


## Lightweight counters for runtime inspection and headless checks.
func get_hex_visibility_diagnostics() -> Dictionary:
	var discovered_count := int(world_hex_registry.call("get_discovered_cell_count")) if world_hex_registry != null else 0
	var active_count := int(world_hex_registry.call("get_active_cell_count")) if world_hex_registry != null else 0
	var live_object_count := 0
	for objects in cell_object_nodes.values():
		for object_variant in objects:
			var object := object_variant as Node3D
			if object != null and is_instance_valid(object):
				live_object_count += 1
	return {
		"unknown": "unbounded",
		"remembered_hexes": maxi(0, discovered_count - active_count),
		"active_hexes": active_count,
		"queued_hex_transitions": int(hex_generation_queue.call("get_pending_count")) if hex_generation_queue != null else 0,
		"live_terrain_batches": terrain_batch_nodes.size(),
		"batched_terrain_hexes": int(world_hex_registry.call("get_discovered_cell_count")) if world_hex_registry != null else 0,
		"live_environment_objects": live_object_count,
		"indexed_perceivable_objects": _get_indexed_perceivable_object_count()
	}

