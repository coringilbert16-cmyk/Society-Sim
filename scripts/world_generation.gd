extends RefCounted
## Deterministic procedural environment placement across the unbounded world.
## Trees and berry bushes are generated only when a Meeple visually discovers a hex.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const CHUNK_SIZE := WorldCoordinatesScript.DEFAULT_CHUNK_SIZE_METRES
const SEED_MODULUS := 2147483647
const TREE_MODEL_IDS: Array[String] = ["oak", "pine", "poplar", "birch"]
const TREE_POPULATION_MULTIPLIER := 0.20
const FOREST_REGION_SIZE_HEXES := 18
const STARTING_CLEARING_RADIUS_METRES := 24.0
const STARTING_CLEARING_TRANSITION_METRES := 18.0
const BERRY_BUSH_BLOCK_SIZE_HEXES := 10
const ROCK_CLASS_IDS: Array[String] = ["small", "medium", "large", "huge"]
const ROCK_CLASS_WEIGHTS := {"small": 100.0, "medium": 25.0, "large": 5.0, "huge": 0.5}
const ROCK_POPULATION_MULTIPLIER := 0.25
const ROCK_MASS_RANGES := {
	"small": Vector2(0.5, 3.0),
	"medium": Vector2(10.0, 20.0),
	"large": Vector2(75.0, 90.0),
	"huge": Vector2(400.0, 600.0)
}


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
	return records


## Generate only the trees assigned to this hex. Woodland blocks create broad
## species patches, while the starting clearing fades naturally into the forest.
static func generate_tree_records_for_hex(
	world_seed: int,
	cell: Vector2i,
	height_function: Callable
) -> Array[Dictionary]:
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
	var center := WorldHexGridScript.cell_center(cell)
	var clearing_multiplier := _starting_area_density_multiplier(center)
	if clearing_multiplier <= 0.0:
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
	if block_rng.randf() >= tree_chance * TREE_POPULATION_MULTIPLIER * clearing_multiplier:
		return records
	var model_id := dominant_model
	if block_rng.randf() >= 0.78:
		model_id = TREE_MODEL_IDS[block_rng.randi_range(0, TREE_MODEL_IDS.size() - 1)]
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


## A much sparser, unbounded bush distribution. One candidate hex is selected
## per 10x10 block, with regional density variation and the same clear-start fade.
static func generate_berry_bush_records_for_hex(
	world_seed: int,
	cell: Vector2i,
	height_function: Callable
) -> Array[Dictionary]:
	var block_size := BERRY_BUSH_BLOCK_SIZE_HEXES
	var block := Vector2i(
		floori(float(cell.x) / float(block_size)),
		floori(float(cell.y) / float(block_size))
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = _chunk_seed(world_seed, block, 1301)
	var target_cell := block * block_size + Vector2i(
		rng.randi_range(0, block_size - 1),
		rng.randi_range(0, block_size - 1)
	)
	var records: Array[Dictionary] = []
	if cell != target_cell:
		return records
	var center := WorldHexGridScript.cell_center(cell)
	var clearing_multiplier := _starting_area_density_multiplier(center)
	if clearing_multiplier <= 0.0:
		return records
	var region := Vector2i(
		floori(float(block.x) / 6.0),
		floori(float(block.y) / 6.0)
	)
	var region_rng := RandomNumberGenerator.new()
	region_rng.seed = _chunk_seed(world_seed, region, 1307)
	var bush_chance := region_rng.randf_range(0.16, 0.42)
	if rng.randf() >= bush_chance * clearing_multiplier:
		return records
	var angle := rng.randf_range(0.0, TAU)
	var radius := rng.randf_range(0.0, 0.035)
	var x := center.x + cos(angle) * radius
	var z := center.y + sin(angle) * radius
	records.append({
		"id": "berry_bush_%d_%d" % [cell.x, cell.y],
		"type": "berry_bush",
		"position": Vector3(x, float(height_function.call(x, z)), z),
		"scale": rng.randf_range(0.85, 1.15),
		"rotation": rng.randf_range(0.0, TAU)
	})
	return records


## Rocks are discovered per hex like berry bushes, but are not excluded from
## the starting clearing. Total rock population is 25% of the previous
## frequency; size-class proportions remain unchanged, with small rocks commonest.
static func generate_rock_records_for_hex(
	world_seed: int,
	cell: Vector2i,
	height_function: Callable
) -> Array[Dictionary]:
	var block_size := BERRY_BUSH_BLOCK_SIZE_HEXES
	var block := Vector2i(
		floori(float(cell.x) / float(block_size)),
		floori(float(cell.y) / float(block_size))
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = _chunk_seed(world_seed, block, 1401)
	var target_cell := block * block_size + Vector2i(
		rng.randi_range(0, block_size - 1),
		rng.randi_range(0, block_size - 1)
	)
	var records: Array[Dictionary] = []
	if cell != target_cell:
		return records
	var region := Vector2i(
		floori(float(block.x) / 6.0),
		floori(float(block.y) / 6.0)
	)
	var region_rng := RandomNumberGenerator.new()
	region_rng.seed = _chunk_seed(world_seed, region, 1407)
	var small_rock_equivalent_chance := region_rng.randf_range(0.16, 0.42)
	var total_weight := 0.0
	for class_id in ROCK_CLASS_IDS:
		total_weight += float(ROCK_CLASS_WEIGHTS[class_id])
	var total_rock_chance := small_rock_equivalent_chance * total_weight / float(ROCK_CLASS_WEIGHTS["small"]) * ROCK_POPULATION_MULTIPLIER
	if rng.randf() >= total_rock_chance:
		return records
	var class_roll := rng.randf() * total_weight
	var rock_class := "small"
	for candidate_class in ROCK_CLASS_IDS:
		class_roll -= float(ROCK_CLASS_WEIGHTS[candidate_class])
		if class_roll < 0.0:
			rock_class = candidate_class
			break
	var mass_range: Vector2 = ROCK_MASS_RANGES[rock_class]
	var mass_kg := rng.randf_range(mass_range.x, mass_range.y)
	var model_variant := rng.randi_range(1, 10)
	var center := WorldHexGridScript.cell_center(cell)
	var angle := rng.randf_range(0.0, TAU)
	var radius := rng.randf_range(0.0, 0.035)
	var x := center.x + cos(angle) * radius
	var z := center.y + sin(angle) * radius
	records.append({
		"id": "rock_%d_%d" % [cell.x, cell.y],
		"type": "rock",
		"rock_class": rock_class,
		"rock_model": "rock_%02d_%s" % [model_variant, rock_class],
		"mass_kg": mass_kg,
		"required_combined_force": mass_kg / 15.0,
		"inventory_eligible": rock_class == "small",
		"position": Vector3(x, float(height_function.call(x, z)), z),
		"scale": rng.randf_range(0.9, 1.1),
		"rotation": rng.randf_range(0.0, TAU)
	})
	return records


static func _starting_area_density_multiplier(position: Vector2) -> float:
	var distance := position.length()
	if distance <= STARTING_CLEARING_RADIUS_METRES:
		return 0.0
	var transition_end := STARTING_CLEARING_RADIUS_METRES + STARTING_CLEARING_TRANSITION_METRES
	if distance >= transition_end:
		return 1.0
	var t := (distance - STARTING_CLEARING_RADIUS_METRES) / STARTING_CLEARING_TRANSITION_METRES
	return t * t * (3.0 - 2.0 * t)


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
