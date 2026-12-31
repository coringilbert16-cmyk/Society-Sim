extends Node
## Deterministic, procedurally varied ambient temperature profile for each world day.

const HOURS_PER_DAY := 24.0
const MIN_COMFORTABLE_TEMPERATURE_C := 16.0
const MAX_COMFORTABLE_TEMPERATURE_C := 26.0

var world_seed := 0
var world_clock: Node
var daily_profiles: Dictionary = {}


func configure(seed_value: int, clock: Node) -> void:
	world_seed = seed_value
	world_clock = clock


func get_ambient_temperature_c() -> float:
	if world_clock == null or not is_instance_valid(world_clock):
		return 18.0
	var day_index := int(world_clock.call("get_day_index"))
	var hour := float(world_clock.call("get_hour_of_day"))
	return get_temperature_for_day(day_index, hour)


func get_temperature_for_day(day_index: int, hour_of_day: float) -> float:
	var profile := _get_or_create_daily_profile(day_index)
	var peak_hour := float(profile["peak_hour"])
	var mean_temperature := float(profile["mean_temperature_c"])
	var amplitude := float(profile["amplitude_c"])
	var phase := (hour_of_day - peak_hour) * TAU / HOURS_PER_DAY
	var daily_wave := cos(phase)
	var secondary_wave := 0.12 * cos(phase * 2.0 + float(profile["secondary_phase"]))
	var night_factor := 1.0 - maxf(0.0, sin((hour_of_day - 6.0) * PI / 12.0))
	var night_cooling := float(profile["night_cooling_c"]) * night_factor
	return mean_temperature + amplitude * (daily_wave + secondary_wave) - night_cooling


func get_daily_profile(day_index: int) -> Dictionary:
	return _get_or_create_daily_profile(day_index).duplicate(true)


func _get_or_create_daily_profile(day_index: int) -> Dictionary:
	if daily_profiles.has(day_index):
		return daily_profiles[day_index]
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(world_seed + day_index * 104729 + 7919)
	var profile := {
		"mean_temperature_c": rng.randf_range(8.0, 22.0),
		"amplitude_c": rng.randf_range(5.0, 13.0),
		"peak_hour": rng.randf_range(13.0, 17.0),
		"secondary_phase": rng.randf_range(-0.6, 0.6),
		"night_cooling_c": rng.randf_range(0.0, 5.0)
	}
	daily_profiles[day_index] = profile
	return profile
