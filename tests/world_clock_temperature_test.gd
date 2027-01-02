extends SceneTree

const ClockScript = preload("res://scripts/world_clock.gd")
const ClockHudScript = preload("res://scripts/world_clock_hud.gd")
const TemperatureScript = preload("res://scripts/environment_temperature.gd")
const ThermalControllerScript = preload("res://scripts/characters/meeple_thermal_controller.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const StateScript = preload("res://scripts/characters/character_state.gd")


class FakeTemperatureWorld:
	extends Node
	var temperature_c := 18.0
	var shelter_factor := 0.0

	func get_ambient_temperature_c() -> float:
		return temperature_c

	func get_shelter_protection_factor(_position: Vector3) -> float:
		return shelter_factor


class ProcessCounter:
	extends Node
	var process_count := 0

	func _process(_delta: float) -> void:
		process_count += 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var clock: Node = ClockScript.new()
	root.add_child(clock)
	clock.set("elapsed_simulated_seconds", 0.0)
	clock.call("_process", 30.0)
	_check(is_equal_approx(float(clock.get("elapsed_simulated_seconds")), 3600.0), "30 real seconds advance one simulated hour at 1x", failures)
	clock.set("elapsed_simulated_seconds", 0.0)
	clock.call("_process", 720.0)
	_check(is_equal_approx(float(clock.get("elapsed_simulated_seconds")), 86400.0), "12 real minutes advance one complete simulated day at 1x", failures)
	_check(int(clock.call("get_day_index")) == 1, "the world day index advances after 24 simulated hours", failures)
	clock.set("elapsed_simulated_seconds", 0.0)
	_check(is_equal_approx(float(clock.call("get_daylight_factor")), 0.0), "midnight has no direct daylight contribution", failures)
	clock.set("elapsed_simulated_seconds", 6.0 * 3600.0)
	_check(is_equal_approx(float(clock.call("get_daylight_factor")), 0.0), "sunrise begins at the six-hour boundary", failures)
	clock.set("elapsed_simulated_seconds", 12.0 * 3600.0)
	_check(is_equal_approx(float(clock.call("get_daylight_factor")), 1.0), "daylight reaches full intensity at noon", failures)
	clock.set("elapsed_simulated_seconds", 18.0 * 3600.0)
	_check(is_equal_approx(float(clock.call("get_daylight_factor")), 0.0), "sunset completes at the eighteen-hour boundary", failures)
	_check(bool(clock.call("set_speed", 2.0)) and is_equal_approx(Engine.time_scale, 2.0), "2x speed changes the engine-wide simulation time scale", failures)
	_check(bool(clock.call("set_speed", 3.0)) and is_equal_approx(Engine.time_scale, 3.0), "3x speed changes the engine-wide simulation time scale", failures)
	_check(not bool(clock.call("set_speed", 4.0)), "unsupported simulation speeds are rejected", failures)
	clock.set("elapsed_simulated_seconds", 0.0)
	var paused_counter := ProcessCounter.new()
	root.add_child(paused_counter)
	clock.call("set_paused", true)
	_check(bool(clock.call("get_is_paused")) and paused, "pausing pauses the SceneTree", failures)
	_check(is_equal_approx(Engine.time_scale, 3.0), "pausing preserves the selected engine time scale", failures)
	await process_frame
	_check(paused_counter.process_count == 0, "simulation nodes stop processing while paused", failures)
	_check(is_zero_approx(float(clock.get("elapsed_simulated_seconds"))), "world time does not advance while paused", failures)
	clock.call("set_speed", 2.0)
	_check(paused and is_equal_approx(Engine.time_scale, 2.0), "changing speed while paused keeps the tree paused and updates the selected speed", failures)

	var hud_world := FakeTemperatureWorld.new()
	root.add_child(hud_world)
	var hud: Node = ClockHudScript.new()
	hud.call("configure", hud_world, clock)
	root.add_child(hud)
	_check(hud.process_mode == Node.PROCESS_MODE_ALWAYS, "pause controls remain processable while the SceneTree is paused", failures)
	hud.call("_process", 0.016)
	_check(str(hud.get("pause_button").text) == "Resume", "paused HUD displays Resume", failures)
	hud.call("_toggle_pause")
	_check(not paused and not bool(clock.call("get_is_paused")), "Resume control unpauses the SceneTree", failures)
	_check(is_equal_approx(Engine.time_scale, 2.0), "resuming restores the selected simulation speed", failures)
	await process_frame
	_check(paused_counter.process_count > 0, "simulation nodes resume processing after unpausing", failures)
	hud.call("_select_speed", 1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "speed controls remain functional after resuming", failures)

	var temperature_a: Node = TemperatureScript.new()
	var temperature_b: Node = TemperatureScript.new()
	root.add_child(temperature_a)
	root.add_child(temperature_b)
	temperature_a.call("configure", 481516, clock)
	temperature_b.call("configure", 481516, clock)
	var profile_a: Dictionary = temperature_a.call("get_daily_profile", 0)
	var profile_b: Dictionary = temperature_b.call("get_daily_profile", 0)
	_check(profile_a == profile_b, "daily temperature profiles are reproducible from the world seed and day", failures)
	var next_day_profile: Dictionary = temperature_a.call("get_daily_profile", 1)
	_check(profile_a != next_day_profile, "different simulated days receive different temperature profiles", failures)
	var morning_temperature := float(temperature_a.call("get_temperature_for_day", 0, 5.0))
	var afternoon_temperature := float(temperature_a.call("get_temperature_for_day", 0, 15.0))
	_check(afternoon_temperature > morning_temperature, "the daily temperature curve warms from pre-sunrise toward afternoon", failures)
	_check(temperature_a.call("get_daily_profile", 0) == profile_a, "a day's generated temperature parameters remain stable", failures)

	var cold_world := FakeTemperatureWorld.new()
	cold_world.temperature_c = 0.0
	root.add_child(cold_world)
	var cold_state: CharacterState = StateScript.new()
	var profile: CharacterProfile = ProfileScript.new()
	var cold_controller: Node = ThermalControllerScript.new()
	root.add_child(cold_controller)
	cold_controller.call("configure", cold_world, cold_state, profile)
	cold_controller.call("_process", 3150.0)
	_check(str(cold_controller.get("thermal_condition")) == "hypothermic" and cold_state.thermal_condition == "hypothermic", "severe cold exposure rapidly reaches the hypothermic condition tier", failures)
	_check(cold_state.body_temperature_c < 37.0 and float(cold_state.fatigue) > 0.0, "cold exposure changes the single stored body temperature and increases fatigue", failures)

	var six_degree_world := FakeTemperatureWorld.new()
	six_degree_world.temperature_c = 6.0
	root.add_child(six_degree_world)
	var six_degree_state: CharacterState = StateScript.new()
	var six_degree_controller: Node = ThermalControllerScript.new()
	root.add_child(six_degree_controller)
	six_degree_controller.call("configure", six_degree_world, six_degree_state, profile)
	six_degree_controller.call("_process", 30.0)
	_check(six_degree_state.body_temperature_c <= 36.92, "six-degree ambient exposure produces a visible body-temperature drop within one simulated hour", failures)
	_check(float(six_degree_controller.get("cold_stress")) >= 8.0, "six-degree exposure builds noticeable cold stress within one simulated hour", failures)
	_check(six_degree_state.exposure > 0.0, "unprotected Meeples accumulate exposure in uncomfortable cold", failures)
	var protected_state: CharacterState = StateScript.new()
	var protected_controller: Node = ThermalControllerScript.new()
	root.add_child(protected_controller)
	protected_controller.call("configure", six_degree_world, protected_state, profile)
	six_degree_world.shelter_factor = 1.0
	protected_controller.set("has_clothing", true)
	protected_controller.call("_process", 30.0)
	_check(protected_state.exposure < six_degree_state.exposure, "shelter and clothing reduce exposure accumulation", failures)
	var mild_cold_controller: Node = ThermalControllerScript.new()
	var mild_cold_world := FakeTemperatureWorld.new()
	mild_cold_world.temperature_c = 12.0
	root.add_child(mild_cold_world)
	var mild_cold_state: CharacterState = StateScript.new()
	root.add_child(mild_cold_controller)
	mild_cold_controller.call("configure", mild_cold_world, mild_cold_state, profile)
	mild_cold_controller.call("_process", 30.0)
	_check(float(six_degree_controller.get("cold_stress")) > float(mild_cold_controller.get("cold_stress")), "colder ambient exposure builds stress faster than milder cold over the same interval", failures)

	var hot_world := FakeTemperatureWorld.new()
	hot_world.temperature_c = 42.0
	root.add_child(hot_world)
	var hot_state: CharacterState = StateScript.new()
	var hot_controller: Node = ThermalControllerScript.new()
	root.add_child(hot_controller)
	hot_controller.call("configure", hot_world, hot_state, profile)
	hot_controller.call("_process", 3150.0)
	_check(str(hot_controller.get("thermal_condition")) == "heatstroke" and hot_state.thermal_condition == "heatstroke", "severe heat exposure rapidly reaches the heatstroke condition tier", failures)
	_check(float(hot_controller.get("heat_stress")) > 0.0 and float(hot_controller.get("cold_stress")) == 0.0, "heat and cold exposure are tracked independently", failures)
	_check(float(hot_state.thirst) > 0.0, "heat exposure increases thirst", failures)
	_check(float(hot_state.fatigue) > 0.0, "heat exposure increases fatigue", failures)
	_check(hot_state.exposure > 0.0, "unprotected Meeples accumulate exposure in uncomfortable heat", failures)

	var extreme_cold_world := FakeTemperatureWorld.new()
	extreme_cold_world.temperature_c = -50.0
	root.add_child(extreme_cold_world)
	var extreme_cold_state: CharacterState = StateScript.new()
	var extreme_cold_controller: Node = ThermalControllerScript.new()
	root.add_child(extreme_cold_controller)
	extreme_cold_controller.call("configure", extreme_cold_world, extreme_cold_state, profile)
	extreme_cold_controller.call("_process", 4500.0)
	_check(str(extreme_cold_controller.get("thermal_condition")) == "hypothermic" and float(extreme_cold_state.health) < 100.0, "extreme cold causes hypothermia and health damage", failures)

	var extreme_hot_world := FakeTemperatureWorld.new()
	extreme_hot_world.temperature_c = 100.0
	root.add_child(extreme_hot_world)
	var extreme_hot_state: CharacterState = StateScript.new()
	var extreme_hot_controller: Node = ThermalControllerScript.new()
	root.add_child(extreme_hot_controller)
	extreme_hot_controller.call("configure", extreme_hot_world, extreme_hot_state, profile)
	extreme_hot_controller.call("_process", 4500.0)
	_check(str(extreme_hot_controller.get("thermal_condition")) == "heatstroke" and float(extreme_hot_state.health) < 100.0, "extreme heat causes heatstroke and health damage", failures)

	paused = false
	Engine.time_scale = 1.0
	if failures.is_empty():
		print("WORLD_CLOCK_TEMPERATURE_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
