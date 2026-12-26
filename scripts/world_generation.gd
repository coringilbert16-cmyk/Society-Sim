extends RefCounted
## Deterministic chunk-local placement records across the entire signed world.
## Candidate generation is coordinate-seeded and independent of request order.
## Records are pure data; the owning WorldChunk creates their scene nodes.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const CHUNK_SIZE := WorldCoordinatesScript.DEFAULT_CHUNK_SIZE_METRES
const SEED_MODULUS := 2147483647

# Preserve approximate starting-area densities, but apply them uniformly
# instead of restricting each resource type to a geographic X band.
const TREE_DENSITY := 110.0 / (12.0 * 8.0 * CHUNK_SIZE * CHUNK_SIZE)
const ROCK_DENSITY := 70.0 / (12.0 * 8.0 * CHUNK_SIZE * CHUNK_SIZE)


static func generate_environment_records(
	world_seed: int,
	chunk_coord: Vector2i,
	height_function: Callable
) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var origin := WorldCoordinatesScript.chunk_origin(chunk_coord)
	var min_x := origin.x
	var min_z := origin.y
	var max_x := min_x + CHUNK_SIZE
	var max_z := min_z + CHUNK_SIZE

	_append_records(records, world_seed, chunk_coord, 1, "tree", TREE_DENSITY, min_x, max_x, min_z, max_z, height_function)
	_append_records(records, world_seed, chunk_coord, 2, "rock", ROCK_DENSITY, min_x, max_x, min_z, max_z, height_function)
	return records


const STARTING_BERRY_BUSH_COUNT := 10
const STARTING_BERRY_BUSH_RING_RADIUS_METRES := 1.8


static func generate_starting_berry_bush_records(
	center: Vector3,
	height_function: Callable
) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for index in range(STARTING_BERRY_BUSH_COUNT):
		var angle := TAU * float(index) / float(STARTING_BERRY_BUSH_COUNT)
		var x := center.x + cos(angle) * STARTING_BERRY_BUSH_RING_RADIUS_METRES
		var z := center.z + sin(angle) * STARTING_BERRY_BUSH_RING_RADIUS_METRES
		records.append({
			"id": "berry_bush_start_%02d" % index,
			"type": "berry_bush",
			"position": Vector3(x, float(height_function.call(x, z)), z),
			"scale": 1.0,
			"rotation": 0.0
		})
	return records


static func _append_records(
	records: Array[Dictionary],
	world_seed: int,
	chunk_coord: Vector2i,
	type_index: int,
	type_id: String,
	density: float,
	min_x: float,
	max_x: float,
	min_z: float,
	max_z: float,
	height_function: Callable
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _chunk_seed(world_seed, chunk_coord, type_index)
	var expected_count := (max_x - min_x) * (max_z - min_z) * density
	var count := floori(expected_count)
	if rng.randf() < expected_count - float(count):
		count += 1

	for local_index in range(count):
		var x := rng.randf_range(min_x, max_x)
		var z := rng.randf_range(min_z, max_z)
		var record := {
			"id": "%s_%d_%d_%02d" % [type_id, chunk_coord.x, chunk_coord.y, local_index],
			"type": type_id,
			"position": Vector3(x, float(height_function.call(x, z)), z),
			"scale": rng.randf_range(0.85, 1.3) if type_id == "tree" else 1.0,
			"rotation": rng.randf_range(0.0, TAU) if type_id == "rock" else 0.0,
			"size": Vector3(
				rng.randf_range(0.8, 1.8),
				rng.randf_range(0.6, 1.2),
				rng.randf_range(0.8, 1.8)
			) if type_id == "rock" else Vector3.ONE
		}
		records.append(record)


static func _chunk_seed(world_seed: int, chunk_coord: Vector2i, type_index: int) -> int:
	# Separate deterministic streams prevent one content type's changes from
	# perturbing the placement of another type.
	var value := posmod(world_seed, SEED_MODULUS)
	value = posmod(
		value * 48271
		+ posmod(chunk_coord.x, SEED_MODULUS) * 69621
		+ posmod(chunk_coord.y, SEED_MODULUS) * 40699
		+ type_index * 104729,
		SEED_MODULUS
	)
	return maxi(1, value)
