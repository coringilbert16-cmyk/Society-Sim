extends Node
## Shared accelerated world clock. Engine.time_scale scales all simulation _process
## and physics deltas, so movement, crafting, needs, and the clock stay synchronized.

const REAL_SECONDS_PER_SIMULATED_HOUR := 30.0
const HOURS_PER_DAY := 24.0
const START_HOUR := 8.0
const VALID_SPEEDS := [1.0, 2.0, 3.0]

var elapsed_simulated_seconds := START_HOUR * 3600.0
var simulation_speed := 1.0
var is_paused := false


func _ready() -> void:
	Engine.time_scale = 0.0 if is_paused else simulation_speed


func _process(delta: float) -> void:
	if not is_paused and delta > 0.0:
		elapsed_simulated_seconds += delta * (3600.0 / REAL_SECONDS_PER_SIMULATED_HOUR)


func set_speed(speed: float) -> bool:
	if not VALID_SPEEDS.has(speed):
		return false
	simulation_speed = speed
	Engine.time_scale = 0.0 if is_paused else simulation_speed
	return true


func get_speed() -> float:
	return simulation_speed


func set_paused(paused: bool) -> void:
	is_paused = paused
	Engine.time_scale = 0.0 if is_paused else simulation_speed


func toggle_paused() -> void:
	set_paused(not is_paused)


func get_is_paused() -> bool:
	return is_paused


func get_day_index() -> int:
	return int(floor(elapsed_simulated_seconds / (HOURS_PER_DAY * 3600.0)))


func get_hour_of_day() -> float:
	return fposmod(elapsed_simulated_seconds / 3600.0, HOURS_PER_DAY)


func get_time_string() -> String:
	var hour := int(floor(get_hour_of_day()))
	var minute := int(floor(fposmod(get_hour_of_day() * 60.0, 60.0)))
	return "%02d:%02d" % [hour, minute]


func get_daylight_factor() -> float:
	# Sunrise at 06:00, sunset at 18:00, with a smooth twilight transition.
	var hour := get_hour_of_day()
	return maxf(0.0, sin((hour - 6.0) * PI / 12.0))
