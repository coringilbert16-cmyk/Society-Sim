extends RefCounted
## Owns active-cell object lists and world-resident discovered-object registries.
## Persistence, perception, terrain-state, and diagnostics collaborators are injected by world.gd.

const HEX_GRID = preload("res://scripts/world_hex_grid.gd")

var world_context: Node3D
var environment_data_cache: RefCounted
var world_state_store: Node
var perception_index: RefCounted
var performance_metrics: Dictionary = {}
var world_seed: int

var terrain_state_callback: Callable
var terrain_height_callback: Callable
var create_environment_object_callback: Callable
var instantiate_resource_pickup_callback: Callable
var persist_object_state_callback: Callable
var register_dynamic_object_callback: Callable
var clear_vision_references_callback: Callable
var record_performance_sample_callback: Callable

var cell_object_nodes: Dictionary = {}
var persistent_tree_nodes_by_id: Dictionary = {}
var persistent_berry_bush_nodes_by_id: Dictionary = {}
var persistent_rock_nodes_by_id: Dictionary = {}
var persistent_crafting_world_objects_by_id: Dictionary = {}
var persistent_dynamic_pickup_nodes_by_id: Dictionary = {}


func configure(
	world_node: Node3D,
	data_cache: RefCounted,
	state_store: Node,
	perception: RefCounted,
	metrics: Dictionary,
	seed: int,
	terrain_state: Callable,
	terrain_height: Callable,
	create_object: Callable,
	instantiate_pickup: Callable,
	persist_state: Callable,
	register_dynamic: Callable,
	clear_vision: Callable,
	record_performance: Callable
) -> void:
	world_context = world_node
	environment_data_cache = data_cache
	world_state_store = state_store
	perception_index = perception
	performance_metrics = metrics
	world_seed = seed
	terrain_state_callback = terrain_state
	terrain_height_callback = terrain_height
	create_environment_object_callback = create_object
	instantiate_resource_pickup_callback = instantiate_pickup
	persist_object_state_callback = persist_state
	register_dynamic_object_callback = register_dynamic
	clear_vision_references_callback = clear_vision
	record_performance_sample_callback = record_performance


func activate_hex(cell: Vector2i) -> void:
	if world_context == null or environment_data_cache == null:
		return
	terrain_state_callback.call(cell, false)
	var cell_id := HEX_GRID.cell_id(cell)
	if cell_object_nodes.has(cell_id):
		return
	var live_objects: Array[Node3D] = []
	cell_object_nodes[cell_id] = live_objects
	var cache_started := Time.get_ticks_usec()
	var data_result: Dictionary = environment_data_cache.call(
		"acquire_cell", cell, world_seed, terrain_height_callback
	)
	_record_performance("stream_cache_acquire", Time.get_ticks_usec() - cache_started)
	var chunk_coordinates: Array[Vector2i] = data_result["chunk_coordinates"]
	var activation_records: Array = data_result.get("records", []).duplicate()
	var creation_started := Time.get_ticks_usec()
	for record_variant in activation_records:
		var record: Dictionary = record_variant
		# Trees are instantiated only by first visual discovery, never merely
		# because a hex entered the active simulation footprint.
		if str(record.get("type", "")) in ["tree", "crafting_world_object"]:
			continue
		var object := create_environment_object_callback.call(world_context, record) as Node3D
		if object != null:
			live_objects.append(object)
	_record_performance("stream_object_creation", Time.get_ticks_usec() - creation_started)
	var dynamic_started := Time.get_ticks_usec()
	var restored_dynamic_count := restore_dynamic_objects_for_cell(cell, chunk_coordinates, live_objects)
	_record_performance("stream_dynamic_restore", Time.get_ticks_usec() - dynamic_started)
	var index_started := Time.get_ticks_usec()
	cache_cell_perceivable_objects(cell_id, live_objects)
	_record_performance("stream_perception_index", Time.get_ticks_usec() - index_started)
	performance_metrics["stream_last_activation_objects"] = live_objects.size()
	performance_metrics["stream_last_activation_records"] = activation_records.size()
	performance_metrics["stream_last_dynamic_restored"] = restored_dynamic_count


func remember_hex(cell: Vector2i) -> void:
	var cell_id := HEX_GRID.cell_id(cell)
	var live_objects: Array = cell_object_nodes.get(cell_id, [])
	if not live_objects.is_empty():
		var vision_clear_started := Time.get_ticks_usec()
		clear_vision_references_callback.call()
		_record_performance("stream_vision_clear", Time.get_ticks_usec() - vision_clear_started)
	var persistence_started := Time.get_ticks_usec()
	for object_variant in live_objects:
		# A cell may retain references after another system queues an object for deletion.
		# Validate the Variant before casting it to a Node3D.
		if not is_instance_valid(object_variant):
			continue
		var object := object_variant as Node3D
		if object == null:
			continue
		if object.is_in_group("resource_pickup"):
			register_dynamic_object_callback.call(object)
		else:
			persist_object_state_callback.call(object)
			# Berry cluster visibility and regrowth timing are stored together on
			# the bush controller; do not persist its mesh children separately.
			if not object.has_method("get_harvest_state"):
				for child in object.find_children("*", "Node3D", true, false):
					if child is Node3D and child.has_meta("discovery_instance_id"):
						persist_object_state_callback.call(child)
	# Persistent records are already indexed by their owning hex in the data cache.
	# Use that local index instead of scanning every discovered tree and rock in
	# the world on every deactivation (which becomes O(total explored objects)).
	var persistent_records: Array[Dictionary] = environment_data_cache.call(
		"get_persistent_records_for_cell", cell
	) if environment_data_cache != null else []
	var persistent_records_examined := 0
	for record in persistent_records:
		var object_type := str(record.get("type", ""))
		var object_id := str(record.get("id", ""))
		var registry: Dictionary
		if object_type == "tree":
			registry = persistent_tree_nodes_by_id
		elif object_type == "rock":
			registry = persistent_rock_nodes_by_id
		else:
			continue
		if object_id.is_empty() or not registry.has(object_id):
			continue
		persistent_records_examined += 1
		var object_variant: Variant = registry.get(object_id)
		# A record may outlive its Node after external deletion. Validate before
		# casting and remove stale registry entries without revisiting other cells.
		if not is_instance_valid(object_variant):
			registry.erase(object_id)
			continue
		var persistent_object := object_variant as Node3D
		if persistent_object == null:
			registry.erase(object_id)
			continue
		persist_object_state_callback.call(persistent_object)
	performance_metrics["stream_last_persistent_records_examined"] = persistent_records_examined
	_record_performance("stream_state_persistence", Time.get_ticks_usec() - persistence_started)
	var cleanup_started := Time.get_ticks_usec()
	for object_variant in live_objects:
		if is_instance_valid(object_variant) and object_variant is Node3D:
			(object_variant as Node3D).queue_free()
	cell_object_nodes.erase(cell_id)
	_record_performance("stream_node_cleanup", Time.get_ticks_usec() - cleanup_started)
	var unindex_started := Time.get_ticks_usec()
	unindex_cell_perceivable_objects(cell_id)
	_record_performance("stream_perception_unindex", Time.get_ticks_usec() - unindex_started)
	var release_started := Time.get_ticks_usec()
	if environment_data_cache != null:
		environment_data_cache.call("release_cell", cell_id)
	_record_performance("stream_cache_release", Time.get_ticks_usec() - release_started)
	terrain_state_callback.call(cell, true)
	performance_metrics["stream_last_deactivation_objects"] = live_objects.size()


## Loose pickups stay instantiated and perceivable after their original hex streams out.
func track_dynamic_pickup(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	if object_id.is_empty():
		return
	persistent_dynamic_pickup_nodes_by_id[object_id] = object
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_dynamic_pickups__", object)


func unregister_dynamic_pickup(object_id: String) -> void:
	if object_id.is_empty():
		return
	persistent_dynamic_pickup_nodes_by_id.erase(object_id)


func get_or_create_persistent_berry_bush(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_berry_bush_nodes_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var bush := create_environment_object_callback.call(world_context, record) as Node3D
	if bush == null:
		return null
	persistent_berry_bush_nodes_by_id[object_id] = bush
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_berry_bushes__", bush)
	return bush


func discover_berry_bushes_in_hex(cell: Vector2i) -> int:
	return _discover_persistent_records(
		cell, "get_or_generate_berry_bush_records_for_cell", "berry_bush",
		Callable(self, "get_or_create_persistent_berry_bush")
	)


func get_or_create_persistent_rock(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_rock_nodes_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var rock := create_environment_object_callback.call(world_context, record) as Node3D
	if rock == null:
		return null
	persistent_rock_nodes_by_id[object_id] = rock
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_rocks__", rock)
	return rock


func discover_rocks_in_hex(cell: Vector2i) -> int:
	return _discover_persistent_records(
		cell, "get_or_generate_rock_records_for_cell", "rock",
		Callable(self, "get_or_create_persistent_rock")
	)


func get_or_create_persistent_crafting_world_object(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_crafting_world_objects_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var object := create_environment_object_callback.call(world_context, record) as Node3D
	if object == null:
		return null
	persistent_crafting_world_objects_by_id[object_id] = object
	# Crafted structures are world-resident, not owned by a streamed hex.
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_crafting_world_objects__", object)
	return object


func get_or_create_persistent_tree(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_tree_nodes_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var tree := create_environment_object_callback.call(world_context, record) as Node3D
	if tree == null:
		return null
	persistent_tree_nodes_by_id[object_id] = tree
	# Index each tree once under a permanent owner, never under its streamed hex.
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_starting_trees__", tree)
	return tree


func discover_trees_in_hex(cell: Vector2i) -> int:
	return _discover_persistent_records(
		cell, "get_or_generate_tree_records_for_cell", "tree",
		Callable(self, "get_or_create_persistent_tree")
	)


func _discover_persistent_records(
	cell: Vector2i,
	cache_method: String,
	record_type: String,
	create_callback: Callable
) -> int:
	if environment_data_cache == null:
		return 0
	var records: Array = environment_data_cache.call(
		cache_method, cell, world_seed, terrain_height_callback
	)
	var created_or_reused := 0
	for record_variant in records:
		var record: Dictionary = record_variant
		if str(record.get("type", "")) != record_type:
			continue
		if create_callback.call(record) != null:
			created_or_reused += 1
	return created_or_reused


func restore_dynamic_objects_for_cell(
	cell: Vector2i,
	chunk_coordinates: Array[Vector2i],
	live_objects: Array[Node3D]
) -> int:
	if world_state_store == null:
		return 0
	var restored_count := 0
	for chunk_coordinate in chunk_coordinates:
		var records: Array[Dictionary] = world_state_store.call("get_dynamic_objects_for_chunk", chunk_coordinate)
		for record in records:
			var dynamic_position: Vector3 = record.get("position", Vector3.ZERO)
			if HEX_GRID.world_to_hex(dynamic_position) != cell:
				continue
			var pickup := instantiate_resource_pickup_callback.call(
				world_context, str(record["id"]), str(record["material_id"]), dynamic_position
				) as Node3D
			if pickup != null:
				live_objects.append(pickup)
				restored_count += 1
		var persistent_records: Array[Dictionary] = world_state_store.call("get_persistent_world_objects_for_chunk", chunk_coordinate)
		for persistent_record in persistent_records:
			var persistent_position: Vector3 = persistent_record.get("position", Vector3.ZERO)
			if HEX_GRID.world_to_hex(persistent_position) != cell:
				continue
			var persistent_object: Node3D
			if str(persistent_record.get("type", "")) == "crafting_world_object":
				persistent_object = get_or_create_persistent_crafting_world_object(persistent_record)
			else:
				persistent_object = create_environment_object_callback.call(world_context, persistent_record) as Node3D
			if persistent_object != null:
				if str(persistent_record.get("type", "")) != "crafting_world_object":
					live_objects.append(persistent_object)
				restored_count += 1
	return restored_count


func unindex_cell_perceivable_objects(cell_id: String) -> void:
	if perception_index != null:
		perception_index.call("unindex_cell", cell_id)


func cache_cell_perceivable_objects(cell_id: String, objects: Array[Node3D]) -> void:
	if perception_index != null:
		perception_index.call("cache_cell_objects", cell_id, objects)


func track_cell_object(cell: Vector2i, object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var cell_id := HEX_GRID.cell_id(cell)
	if not cell_object_nodes.has(cell_id):
		cell_object_nodes[cell_id] = []
	var live_objects: Array = cell_object_nodes[cell_id]
	live_objects.append(object)
	if perception_index != null:
		perception_index.call("track_cell_object", cell_id, object)


func _record_performance(metric_name: String, elapsed_usec: int) -> void:
	if record_performance_sample_callback.is_valid():
		record_performance_sample_callback.call(metric_name, elapsed_usec)
