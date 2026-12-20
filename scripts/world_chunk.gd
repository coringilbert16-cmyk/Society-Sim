extends Node3D
## Owns all generated scene nodes for one signed world coordinate.
## The chunk is currently retained for the session; mutation persistence must
## be implemented before this node can safely be unloaded.

const WorldGenerationScript = preload("res://scripts/world_generation.gd")

var chunk_coord := Vector2i.ZERO
var world_seed := 0


func configure(world: Node3D, terrain: Node3D, coordinate: Vector2i, seed: int) -> void:
	chunk_coord = coordinate
	world_seed = seed
	name = "WorldChunk_%d_%d" % [coordinate.x, coordinate.y]

	var height_function := Callable(world, "get_terrain_height")
	var river_center_function := Callable(world, "_river_center")

	var terrain_mesh := terrain.call("generate_chunk", coordinate, height_function) as MeshInstance3D
	if terrain_mesh != null:
		add_child(terrain_mesh)

	var river_mesh := terrain.call(
		"generate_river_chunk",
		coordinate,
		height_function,
		river_center_function
	) as MeshInstance3D
	if river_mesh != null:
		add_child(river_mesh)

	var records: Array[Dictionary] = WorldGenerationScript.generate_environment_records(
		world_seed,
		coordinate,
		height_function,
		river_center_function
	)
	for record in records:
		world.call("create_chunk_environment_object", self, record)

	# Restore world-owned dynamic objects only after deterministic objects have
	# been created, so the chunk is complete before its contents are observed.
	if world.has_method("restore_chunk_dynamic_objects"):
		world.call("restore_chunk_dynamic_objects", self, coordinate)
