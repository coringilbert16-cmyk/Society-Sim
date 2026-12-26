extends RefCounted
## Deterministic chunk-local placement records across the signed world.
## Starting tree models are seeded into distinct clusters around the population;
## visual discovery decides when their persistent scene nodes are instantiated.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const CHUNK_SIZE := WorldCoordinatesScript.DEFAULT_CHUNK_SIZE_METRES
const SEED_MODULUS := 2147483647
const STARTING_BERRY_BUSH_COUNT := 10
const STARTING_BERRY_BUSH_RING_RADIUS_METRES := 1.8
const TREE_MODEL_IDS: Array[String] = [
	"ancient", "autumn", "birch", "cherry", "flowering", "fruit_tree",
	"oak", "pine", "poplar", "small_oak", "spruce", "willow"
]
const TREES_PER_MODEL := 20
const STARTING_TREE_INNER_RADIUS_METRES := 33.0
const STARTING_TREE_POPULATION_RADIUS_METRES := 53.0
const STARTING_TREE_CLUSTER_RADIUS_METRES := 5.5
const STARTING_TREE_CLUSTER_RING_RADIUS_METRES := 42.0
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
	_append_records(records, world_seed, chunk_coord, 2, "rock", ROCK_DENSITY, min_x, max_x, min_z, max_z, height_function)
	return records


static func generate_starting_tree_records(
	world_seed: int,
	center: Vector3,
	height_function: Callable
) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for model_index in range(TREE_MODEL_IDS.size()):
		var model_id := TREE_MODEL_IDS[model_index]
		var rng := RandomNumberGenerator.new()
		rng.seed = _chunk_seed(world_seed, Vector2i(0, 0), model_index + 101)
		# Each model owns a separate, evenly spaced cluster around the starting area.
		# Small deterministic offsets keep the layout organic without blending groups.
		var cluster_angle := TAU * float(model_index) / float(TREE_MODEL_IDS.size())
		cluster_angle += rng.randf_range(-0.10, 0.10)
		var cluster_distance := STARTING_TREE_CLUSTER_RING_RADIUS_METRES + rng.randf_range(-2.0, 2.0)
		var cluster_center := Vector2(center.x, center.z) + Vector2(cos(cluster_angle), sin(cluster_angle)) * cluster_distance
		var accepted_positions: Array[Vector2] = []
		for local_index in range(TREES_PER_MODEL):
			var position := cluster_center
			var accepted := false
			for attempt in range(64):
				var angle := rng.randf_range(0.0, TAU)
				var radius := STARTING_TREE_CLUSTER_RADIUS_METRES * sqrt(rng.randf())
				position = cluster_center + Vector2(cos(angle), sin(angle)) * radius
				accepted = true
				for other_position in accepted_positions:
					if position.distance_squared_to(other_position) < 1.35 * 1.35:
						accepted = false
						break
				if accepted:
					break
			accepted_positions.append(position)
			records.append({
				"id": "tree_%s_%02d" % [model_id, local_index],
				"type": "tree",
				"tree_model": model_id,
				"position": Vector3(position.x, float(height_function.call(position.x, position.y)), position.y),
				"scale": rng.randf_range(0.85, 1.2),
				"rotation": rng.randf_range(0.0, TAU)
			})
	return records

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
			"scale": 1.0,
			"rotation": rng.randf_range(0.0, TAU),
			"size": Vector3(
				rng.randf_range(0.8, 1.8),
				rng.randf_range(0.6, 1.2),
				rng.randf_range(0.8, 1.8)
			)
		}
		records.append(record)


static func _chunk_seed(world_seed: int, chunk_coord: Vector2i, type_index: int) -> int:
	var value := posmod(world_seed, SEED_MODULUS)
	value = posmod(
		value * 48271
		+ posmod(chunk_coord.x, SEED_MODULUS) * 69621
		+ posmod(chunk_coord.y, SEED_MODULUS) * 40699
		+ type_index * 104729,
		SEED_MODULUS
	)
	return maxi(1, value)
