extends RefCounted
## Deterministic, chunk-local placement records for initial vegetation and rocks.
## Records are pure data; the owning WorldChunk will create and attach scene nodes.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const CHUNK_SIZE := WorldCoordinatesScript.DEFAULT_CHUNK_SIZE_METRES
const SEED_MODULUS := 2147483647

const BUSH_DENSITY := 90.0 / (96.0 * 116.0)
const TREE_DENSITY := 110.0 / (2.0 * 15.0 * 120.0)
const ROCK_DENSITY := 70.0 / (2.0 * 43.0 * 122.0)


static func generate_environment_records(
	world_seed: int,
	chunk_coord: Vector2i,
	height_function: Callable,
	river_center_function: Callable
) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var origin := WorldCoordinatesScript.chunk_origin(chunk_coord)
	var min_x := origin.x
	var max_x := min_x + CHUNK_SIZE
	var min_z := origin.y
	var max_z := min_z + CHUNK_SIZE

	_append_band_records(
		records, world_seed, chunk_coord, 0, "berry_bush",
		maxf(min_x, -48.0), minf(max_x, 48.0), min_z, max_z,
		BUSH_DENSITY, height_function, river_center_function
	)
	_append_band_records(
		records, world_seed, chunk_coord, 1, "tree",
		maxf(min_x, -72.0), minf(max_x, -57.0), min_z, max_z,
		TREE_DENSITY, height_function, river_center_function
	)
	_append_band_records(
		records, world_seed, chunk_coord, 2, "tree",
		maxf(min_x, 57.0), minf(max_x, 72.0), min_z, max_z,
		TREE_DENSITY, height_function, river_center_function
	)
	_append_band_records(
		records, world_seed, chunk_coord, 3, "rock",
		maxf(min_x, -91.0), minf(max_x, -48.0), min_z, max_z,
		ROCK_DENSITY, height_function, river_center_function
	)
	_append_band_records(
		records, world_seed, chunk_coord, 4, "rock",
		maxf(min_x, 48.0), minf(max_x, 91.0), min_z, max_z,
		ROCK_DENSITY, height_function, river_center_function
	)
	return records


static func _append_band_records(
	records: Array[Dictionary],
	world_seed: int,
	chunk_coord: Vector2i,
	band_index: int,
	type_id: String,
	x_min: float,
	x_max: float,
	z_min: float,
	z_max: float,
	density: float,
	height_function: Callable,
	river_center_function: Callable
) -> void:
	if x_max <= x_min:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _chunk_seed(world_seed, chunk_coord, band_index)
	var expected_count := (x_max - x_min) * (z_max - z_min) * density
	var count := floori(expected_count)
	if rng.randf() < expected_count - float(count):
		count += 1

	for local_index in range(count):
		var x := rng.randf_range(x_min, x_max)
		var z := rng.randf_range(z_min, z_max)
		if type_id == "berry_bush" and absf(x - float(river_center_function.call(z))) < 5.0:
			continue
		var record := {
			"id": "%s_%d_%d_%02d" % [type_id, chunk_coord.x, chunk_coord.y, band_index * 100 + local_index],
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


static func _chunk_seed(world_seed: int, chunk_coord: Vector2i, band_index: int) -> int:
	# Park-Miller modulus arithmetic avoids runtime IDs, request order, and
	# platform-dependent random-stream consumption.
	var value := posmod(world_seed, SEED_MODULUS)
	value = posmod(
		value * 48271
		+ posmod(chunk_coord.x, SEED_MODULUS) * 69621
		+ posmod(chunk_coord.y, SEED_MODULUS) * 40699
		+ band_index * 104729,
		SEED_MODULUS
	)
	return maxi(1, value)
