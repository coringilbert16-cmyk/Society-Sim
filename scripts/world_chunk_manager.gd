extends Node3D
## One world-level registry for chunk ownership and shared Meeple interest.
## Interest updates reconcile the union of load-radius areas and wider retention
## areas; release invalidates Vision caches before freeing chunk-owned nodes.

const WorldChunkScript = preload("res://scripts/world_chunk.gd")
const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")

var world: Node3D
var terrain: Node3D
var world_seed := 0
@export_range(18.0, 128.0, 1.0) var load_radius_metres := 24.0
@export_range(18.0, 192.0, 1.0) var retention_radius_metres := 40.0
var loaded_chunks: Dictionary = {}


func setup(world_node: Node3D, terrain_node: Node3D, seed: int) -> void:
	world = world_node
	terrain = terrain_node
	world_seed = seed


func load_chunk(coordinate: Vector2i) -> Node3D:
	if loaded_chunks.has(coordinate):
		return loaded_chunks[coordinate] as Node3D
	if world == null or terrain == null:
		push_error("WorldChunkManager must be configured before loading chunks.")
		return null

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
	# Vision is the only subsystem that caches live world-object Nodes across
	# scan ticks. Clear every Meeple cache before the chunk is freed.
	if world != null and world.has_method("clear_vision_references"):
		world.call("clear_vision_references")
	loaded_chunks.erase(coordinate)
	if chunk != null and is_instance_valid(chunk):
		chunk.free()
	return true

## Reconcile loaded chunks against the union of all Meeple interest areas.
## The load radius covers the 18 m Vision range; the larger retention radius
## prevents churn as a Meeple moves near a chunk edge.
func update_interest_sources(positions: Array[Vector3]) -> void:
	var required_chunks: Dictionary = {}
	var retained_chunks: Dictionary = {}
	var safe_retention_radius := maxf(load_radius_metres, retention_radius_metres)
	for position in positions:
		for coordinate in WorldCoordinatesScript.chunks_intersecting_circle(position, load_radius_metres):
			required_chunks[coordinate] = true
		for coordinate in WorldCoordinatesScript.chunks_intersecting_circle(position, safe_retention_radius):
			retained_chunks[coordinate] = true

	for coordinate in required_chunks:
		load_chunk(coordinate)

	var chunks_to_unload: Array[Vector2i] = []
	for coordinate in loaded_chunks:
		if not retained_chunks.has(coordinate):
			chunks_to_unload.append(coordinate)
	for coordinate in chunks_to_unload:
		unload_chunk(coordinate)




func get_chunk(coordinate: Vector2i) -> Node3D:
	return loaded_chunks.get(coordinate) as Node3D


func get_loaded_chunk_count() -> int:
	return loaded_chunks.size()


func get_loaded_chunk_coordinates() -> Array[Vector2i]:
	var coordinates: Array[Vector2i] = []
	for coordinate in loaded_chunks:
		coordinates.append(coordinate)
	coordinates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	return coordinates
