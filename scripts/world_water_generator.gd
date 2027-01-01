extends RefCounted
## Deterministic, block-like water placement on the canonical hex grid.
## Water only occupies low cells; it never floats over higher terrain.

const GRID = preload("res://scripts/world_hex_grid.gd")
const REGION_SCALE := 0.0019
const LAKE_SCALE := 0.0045
const STREAM_SCALE := 0.0065
const LAYER_HEIGHT := 1.0 / 3.0

var _regional_noise: FastNoiseLite
var _lake_noise: FastNoiseLite
var _stream_noise: FastNoiseLite


func configure(world_seed: int) -> void:
	_regional_noise = _make_noise(world_seed, 3101, REGION_SCALE, 4, 0.52)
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

	# Wet regions have a higher local water table; dry regions have a lower
	# one. Quantizing to terrain layers keeps the water block-like.
	var water_level := roundf(lerpf(4.0, 11.0, wetness) / LAYER_HEIGHT) * LAYER_HEIGHT
	var lake_threshold := lerpf(0.76, 0.43, wetness)
	var stream_threshold := lerpf(0.055, 0.15, wetness)
	var lake_candidate := wetness > 0.42 and lake_field > lake_threshold
	var stream_candidate := wetness > 0.58 and stream_field < stream_threshold
	if not lake_candidate and not stream_candidate:
		return {}

	# Critical rule: only cells whose actual terrain top is below the water
	# surface can contain water. Higher hexes remain untouched.
	var terrain_top := maxf(LAYER_HEIGHT, roundf(terrain_height / LAYER_HEIGHT) * LAYER_HEIGHT)
	if terrain_top >= water_level - 0.001:
		return {}

	return {
		"kind": "lake" if lake_candidate else "stream",
		"wetness": wetness,
		"surface_y": water_level,
		"bottom_y": terrain_top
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
