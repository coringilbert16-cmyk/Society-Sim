extends RefCounted
## Deterministic regional water placement over the existing hex terrain.
## Water is rendered as a continuous surface, never as terrain-like columns.

const GRID = preload("res://scripts/world_hex_grid.gd")
const REGION_SCALE := 0.00055
const LAKE_SCALE := 0.0038
const STREAM_SCALE := 0.0052

var _regional_noise: FastNoiseLite
var _lake_noise: FastNoiseLite
var _stream_noise: FastNoiseLite


func configure(world_seed: int) -> void:
	_regional_noise = _make_noise(world_seed, 3101, REGION_SCALE, 3, 0.52)
	_lake_noise = _make_noise(world_seed, 3203, LAKE_SCALE, 3, 0.48)
	_stream_noise = _make_noise(world_seed, 3307, STREAM_SCALE, 3, 0.5)


func sample_water(cell: Vector2i, terrain_height: float) -> Dictionary:
	if _regional_noise == null:
		configure(481516)
	var center: Vector2 = GRID.cell_center(cell)
	var regional := _regional_noise.get_noise_2d(center.x, center.y)
	var wetness := clampf((regional + 1.0) * 0.5, 0.0, 1.0)
	var lake_field := _lake_noise.get_noise_2d(center.x, center.y)
	var stream_field := absf(_stream_noise.get_noise_2d(center.x, center.y))

	# Regional water tables create broad wet and dry areas. Their low spatial
	# frequency keeps neighboring water surfaces nearly level and seamless.
	var water_level := lerpf(4.0, 11.0, smoothstep(0.28, 0.82, wetness))
	var lake_threshold := lerpf(0.79, 0.43, wetness)
	var stream_threshold := lerpf(0.035, 0.105, wetness)
	var lake_candidate := wetness > 0.38 and lake_field > lake_threshold
	var stream_candidate := wetness > 0.52 and stream_field < stream_threshold
	if not lake_candidate and not stream_candidate:
		return {}

	# Water only occupies terrain below its regional water level.
	if terrain_height >= water_level - 0.04:
		return {}

	return {
		"kind": "lake" if lake_candidate else "stream",
		"wetness": wetness,
		"surface_y": water_level
	}


func _make_noise(world_seed: int, offset: int, frequency: float, octaves: int, gain: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed + offset
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = gain
	noise.fractal_lacunarity = 2.0
	return noise
