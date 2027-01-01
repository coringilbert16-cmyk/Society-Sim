extends RefCounted
## Deterministic regional surface-water distribution on the canonical hex grid.
## Water is a generated environmental feature, not a physics simulation.

const GRID = preload("res://scripts/world_hex_grid.gd")
const REGION_SCALE := 0.0019
const LAKE_SCALE := 0.010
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
	# Smooth regional bands produce genuinely wet and dry stretches.
	var wetness := clampf((regional + 1.0) * 0.5, 0.0, 1.0)
	var lake_field := _lake_noise.get_noise_2d(center.x, center.y)
	var stream_field := absf(_stream_noise.get_noise_2d(center.x, center.y))
	var lake_threshold := lerpf(0.78, 0.43, wetness)
	var stream_threshold := lerpf(0.105, 0.34, wetness)
	var lake := wetness > 0.38 and lake_field > lake_threshold and terrain_height < lerpf(8.8, 14.0, wetness)
	var stream := wetness > 0.48 and stream_field < stream_threshold
	if not lake and not stream:
		return {}
	var kind := "lake" if lake else "stream"
	# A small lift avoids z-fighting while keeping water seated against the
	# existing stepped terrain. Lake surfaces are less varied than streams.
	var surface_y := roundf(terrain_height / LAYER_HEIGHT) * LAYER_HEIGHT + 0.12
	if kind == "lake":
		# A shared regional water plane makes connected lake cells read as one
		# calm surface instead of a collection of terrain-following puddles.
		surface_y = roundf(lerpf(8.5, 13.5, wetness) / LAYER_HEIGHT) * LAYER_HEIGHT + 0.08
	return {
		"kind": kind,
		"wetness": wetness,
		"surface_y": surface_y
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
