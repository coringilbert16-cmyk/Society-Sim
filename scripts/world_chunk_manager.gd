extends Node3D
## One world-level registry for chunk ownership and shared Meeple interest.
## Missing chunks are generated from a nearest-first queue, one per frame, so a
## multi-Meeple interest update cannot synchronously build the entire region.

const WorldChunkScript = preload("res://scripts/world_chunk.gd")
const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")

var world: Node3D
var terrain: Node3D
var world_seed := 0
@export_range(4.0, 128.0, 1.0) var load_radius_metres := 12.0
@export_range(4.0, 192.0, 1.0) var retention_radius_metres := 16.0
@export_range(1, 8, 1) var chunks_per_frame := 1
var loaded_chunks: Dictionary = {}
var pending_chunks: Dictionary = {}
var generation_queue: Array[Vector2i] = []
var retained_chunks: Dictionary = {}
var interest_positions: Array[Vector3] = []


func setup(world_node: Node3D, terrain_node: Node3D, seed: int) -> void:
	world = world_node
	terrain = terrain_node
	world_seed = seed


func _process(_delta: float) -> void:
	for _index in range(chunks_per_frame):
		if generation_queue.is_empty():
			break
		process_generation_budget()


func load_chunk(coordinate: Vector2i) -> Node3D:
	if loaded_chunks.has(coordinate):
		return loaded_chunks[coordinate] as Node3D
	if world == null or terrain == null:
		push_error("WorldChunkManager must be configured before loading chunks.")
		return null

	pending_chunks.erase(coordinate)
	generation_queue.erase(coordinate)
	var chunk := WorldChunkScript.new() as Node3D
	add_child(chunk)
	chunk.call("configure", world, terrain, coordinate, world_seed)
	loaded_chunks[coordinate] = chunk
	return chunk


func load_initial_region(minimum: Vector2i, maximum: Vector2i) -> void:
	for z in range(minimum.y, maximum.y + 1):
		for x in range(minimum.x, maximum.x + 1):
			load_chunk(Vector2i(x, z))


func unload_chunk(coordinate: Vector2i) -> bool:
	if not loaded_chunks.has(coordinate):
		return false
	var chunk := loaded_chunks[coordinate] as Node3D
	if world != null and world.has_method("persist_chunk_state"):
		world.call("persist_chunk_state", chunk)
	# Clear live Vision references before freeing chunk-owned scene nodes.
	if world != null and world.has_method("clear_vision_references"):
		world.call("clear_vision_references")
	loaded_chunks.erase(coordinate)
	if chunk != null and is_instance_valid(chunk):
		chunk.free()
	return true


## Reconcile the union of all Meeple neighborhoods. New chunks are queued;
## chunks are released only when outside every Meeple's retention area.
func update_interest_sources(positions: Array[Vector3]) -> void:
	interest_positions = positions.duplicate()
	var required_chunks: Dictionary = {}
	retained_chunks.clear()
	var safe_retention_radius := maxf(load_radius_metres, retention_radius_metres)
	for position in positions:
		for coordinate in WorldCoordinatesScript.chunks_intersecting_circle(position, load_radius_metres):
			required_chunks[coordinate] = true
		for coordinate in WorldCoordinatesScript.chunks_intersecting_circle(position, safe_retention_radius):
			retained_chunks[coordinate] = true

	for coordinate in required_chunks:
		if not loaded_chunks.has(coordinate):
			_queue_chunk(coordinate)

	# Cancel work that is no longer near any Meeple before it reaches the
	# generation queue, avoiding stale reveal work after a source moves away.
	var stale_queue: Array[Vector2i] = []
	for coordinate in generation_queue:
		if not retained_chunks.has(coordinate):
			stale_queue.append(coordinate)
	for coordinate in stale_queue:
		generation_queue.erase(coordinate)
		pending_chunks.erase(coordinate)

	var chunks_to_unload: Array[Vector2i] = []
	for coordinate in loaded_chunks:
		if not retained_chunks.has(coordinate):
			chunks_to_unload.append(coordinate)
	for coordinate in chunks_to_unload:
		unload_chunk(coordinate)


func _queue_chunk(coordinate: Vector2i) -> void:
	if loaded_chunks.has(coordinate) or pending_chunks.has(coordinate):
		return
	pending_chunks[coordinate] = true
	generation_queue.append(coordinate)


## Public deterministic work step for headless tests; runtime calls this from
## _process, bounded by chunks_per_frame.
func process_generation_budget() -> void:
	if generation_queue.is_empty():
		return
	generation_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _distance_to_nearest_interest(a) < _distance_to_nearest_interest(b)
	)
	var coordinate: Vector2i = generation_queue.pop_front()
	pending_chunks.erase(coordinate)
	if not retained_chunks.has(coordinate) or loaded_chunks.has(coordinate):
		return
	load_chunk(coordinate)


func _distance_to_nearest_interest(coordinate: Vector2i) -> float:
	var center := WorldCoordinatesScript.chunk_center(coordinate)
	var nearest := INF
	for position in interest_positions:
		nearest = minf(nearest, center.distance_squared_to(Vector2(position.x, position.z)))
	return nearest


func get_chunk(coordinate: Vector2i) -> Node3D:
	return loaded_chunks.get(coordinate) as Node3D


func get_loaded_chunk_count() -> int:
	return loaded_chunks.size()


func get_pending_chunk_count() -> int:
	return pending_chunks.size()


func get_loaded_chunk_coordinates() -> Array[Vector2i]:
	var coordinates: Array[Vector2i] = []
	for coordinate in loaded_chunks:
		coordinates.append(coordinate)
	coordinates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	return coordinates
