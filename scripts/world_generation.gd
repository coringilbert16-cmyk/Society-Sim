extends RefCounted
## Deterministic procedural environment placement across the unbounded world.
## Tree records are generated per visually discovered hex, not as a finite starting population.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const CHUNK_SIZE := WorldCoordinatesScript.DEFAULT_CHUNK_SIZE_METRES
const SEED_MODULUS := 2147483647
const STARTING_BERRY_BUSH_COUNT := 10
const STARTING_BERRY_BUSH_RING_RADIUS_METRES := 1.8
const TREE_MODEL_IDS: Array[String] = ["oak", "pine", "poplar", "birch"]
const FOREST_REGION_SIZE_HEXES := 18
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


## Generate only the trees in this hex. The region seed creates broad woodland
## patches; cell-local seeds add natural variation without a world-wide tree cap.
static func generate_tree_records_for_hex(
	world_seed: int,
	cell: Vector2i,
	height_function: Callable
) -> Array[Dictionary]:
	# A 4x4-hex woodland block is the smallest placement unit. This gives
	# neighboring trees natural room instead of allowing one tree per tiny hex.
	var block := Vector2i(floori(float(cell.x) / 4.0), floori(float(cell.y) / 4.0))
	var block_rng := RandomNumberGenerator.new()
	block_rng.seed = _chunk_seed(world_seed, block, 809)
	var target_cell := block * 4 + Vector2i(
		block_rng.randi_range(0, 3),
		block_rng.randi_range(0, 3)
	)
	var records: Array[Dictionary] = []
	if cell != target_cell:
		return records
	var region := Vector2i(
		floori(float(block.x) / 5.0),
		floori(float(block.y) / 5.0)
	)
	var region_rng := RandomNumberGenerator.new()
	region_rng.seed = _chunk_seed(world_seed, region, 701)
	var dominant_model := TREE_MODEL_IDS[region_rng.randi_range(0, TREE_MODEL_IDS.size() - 1)]
	var density_roll := region_rng.randf()
	var tree_chance := 0.10
	if density_roll < 0.24:
		tree_chance = 0.34
	elif density_roll < 0.68:
		tree_chance = 0.16
	if block_rng.randf() >= tree_chance:
		return records
	var model_id := dominant_model
	if block_rng.randf() >= 0.78:
		model_id = TREE_MODEL_IDS[block_rng.randi_range(0, TREE_MODEL_IDS.size() - 1)]
	var center := WorldHexGridScript.cell_center(cell)
	var angle := block_rng.randf_range(0.0, TAU)
	var radius := block_rng.randf_range(0.0, 0.06)
	var x := center.x + cos(angle) * radius
	var z := center.y + sin(angle) * radius
	records.append({
		"id": "tree_%d_%d" % [cell.x, cell.y],
		"type": "tree",
		"tree_model": model_id,
		"position": Vector3(x, float(height_function.call(x, z)), z),
		"scale": block_rng.randf_range(0.85, 1.2),
		"rotation": block_rng.randf_range(0.0, TAU)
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
		records.append({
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
		})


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
