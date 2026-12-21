extends RefCounted
## Seeded, continuous terrain sampling. This class defines terrain data without
## creating scene nodes, so any signed world coordinate can be sampled on demand.

var _broad_noise: FastNoiseLite
var _regional_noise: FastNoiseLite
var _detail_noise: FastNoiseLite


func configure(world_seed: int) -> void:
	_broad_noise = _make_noise(world_seed, 0, 0.0018, 5, 0.52)
	_regional_noise = _make_noise(world_seed, 1013, 0.008, 4, 0.5)
	_detail_noise = _make_noise(world_seed, 2027, 0.035, 3, 0.48)


func sample_height(x: float, z: float) -> float:
	if _broad_noise == null:
		configure(481516)
	var broad := _broad_noise.get_noise_2d(x, z)
	var regional := _regional_noise.get_noise_2d(x, z)
	var detail := _detail_noise.get_noise_2d(x, z)
	return maxf(0.2, 9.0 + broad * 14.0 + regional * 4.0 + detail * 0.9)


func _make_noise(world_seed: int, seed_offset: int, frequency: float, octaves: int, gain: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed + seed_offset
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = gain
	noise.fractal_lacunarity = 2.0
	return noise
