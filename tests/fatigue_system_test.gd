extends SceneTree

const StateScript = preload("res://scripts/characters/character_state.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var hunger_day := StateScript.new()
	hunger_day.hunger = 0.0
	hunger_day.advance_time(24.0 * 3600.0 / StateScript.SIMULATED_SECONDS_PER_ENGINE_SECOND)
	_check(is_equal_approx(hunger_day.hunger, 70.0), "hunger rises from 0 to 70 over 24 simulated hours without eating", failures)

	var idle_day := StateScript.new()
	for _second in range(720):
		idle_day.advance_fatigue(1.0, "idle", 50)
	_check(absf(idle_day.fatigue - 40.0) < 0.15, "standing idle for 24 simulated hours accumulates approximately 40 fatigue", failures)
	_check(not StateScript.should_rest_by_fire(64.9, false), "fire-side rest does not begin before the ordinary fatigue threshold", failures)
	_check(StateScript.should_rest_by_fire(65.0, false), "fire-side rest begins at the shared rest threshold", failures)
	_check(StateScript.should_rest_by_fire(10.1, true), "fire-side rest continues through the recovery band", failures)
	_check(not StateScript.should_rest_by_fire(10.0, true), "fire-side rest finishes at the lower recovery threshold", failures)
	_check(not StateScript.should_rest_by_fire(40.0, false), "a rested Meeple does not re-enter fire rest from small fatigue changes", failures)

	var idle := StateScript.new()
	idle.advance_fatigue(0.001, "idle", 50)
	_check(is_equal_approx(idle.fatigue, StateScript.FATIGUE_BASE_ACCUMULATION_PER_SECOND * StateScript.get_fatigue_accumulation_curve(0.0) * 0.001), "fatigue accumulates continuously while standing idle using the low-fatigue sigmoid rate", failures)

	var walking := StateScript.new()
	walking.advance_fatigue(10.0, "walking", 50)
	var running := StateScript.new()
	running.advance_fatigue(10.0, "running", 50)
	var crafting := StateScript.new()
	crafting.advance_fatigue(10.0, "crafting", 50)
	var tool_use := StateScript.new()
	tool_use.advance_fatigue(10.0, "tool_use", 50)
	_check(walking.fatigue > idle.fatigue, "walking accumulates fatigue faster than standing idle", failures)
	_check(running.fatigue > walking.fatigue, "running accumulates fatigue faster than walking", failures)
	_check(crafting.fatigue > idle.fatigue, "crafting accumulates fatigue faster than standing idle", failures)
	_check(tool_use.fatigue > crafting.fatigue, "tool use has a distinct higher exertion multiplier than crafting", failures)
	_check(is_equal_approx(StateScript.get_activity_fatigue_multiplier("unknown"), 1.0), "unclassified activity safely falls back to the idle baseline", failures)

	_check(is_equal_approx(StateScript.get_endurance_fatigue_multiplier(0), 2.0), "minimum Endurance doubles fatigue accumulation", failures)
	_check(is_equal_approx(StateScript.get_endurance_fatigue_multiplier(50), 1.0), "neutral Endurance preserves baseline fatigue accumulation", failures)
	_check(is_equal_approx(StateScript.get_endurance_fatigue_multiplier(100), 2.0 / 3.0), "maximum Endurance reduces fatigue accumulation to two-thirds", failures)
	var low_endurance := StateScript.new()
	var high_endurance := StateScript.new()
	low_endurance.advance_fatigue(10.0, "walking", 0)
	high_endurance.advance_fatigue(10.0, "walking", 100)
	_check(low_endurance.fatigue > walking.fatigue and high_endurance.fatigue < walking.fatigue, "Endurance modifies activity accumulation through the shared curve", failures)

	var basic_rest := StateScript.new()
	basic_rest.fatigue = 20.0
	basic_rest.advance_fatigue(10.0, "running", 50, true)
	var expected_basic_rest_fatigue := 20.0 - 0.15 * StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 20.0) * 10.0
	_check(is_equal_approx(basic_rest.fatigue, expected_basic_rest_fatigue), "basic resting reduces fatigue using the neutral-trait, current-fatigue recovery rate and replaces activity accumulation", failures)

	_check(is_equal_approx(StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 50), 1.0), "neutral physical traits and midrange fatigue preserve baseline recovery", failures)
	_check(StateScript.get_fatigue_recovery_multiplier(100, 50, 50, 50) > StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 50), "high Endurance improves recovery through the reciprocal shared exertion curve", failures)
	_check(StateScript.get_fatigue_recovery_multiplier(0, 50, 50, 50) < StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 50), "low Endurance reduces recovery", failures)
	_check(StateScript.get_fatigue_recovery_multiplier(50, 100, 50, 50) > StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 50), "high Strength improves fatigue recovery", failures)
	_check(StateScript.get_fatigue_recovery_multiplier(50, 50, 100, 50) > StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 50), "high Constitution improves fatigue recovery", failures)
	_check(StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 100) > StateScript.get_fatigue_recovery_multiplier(50, 50, 50, 0), "recovery rate rises modestly with current fatigue", failures)
	var low_recovery := StateScript.new()
	var high_recovery := StateScript.new()
	low_recovery.fatigue = 20.0
	high_recovery.fatigue = 20.0
	low_recovery.advance_fatigue(10.0, "idle", 50, true, false, false, 1.0, 0, 0)
	high_recovery.advance_fatigue(10.0, "idle", 50, true, false, false, 1.0, 100, 100)
	_check(high_recovery.fatigue < low_recovery.fatigue, "Strength and Constitution affect actual resting recovery", failures)
	var fire_rest := StateScript.new()
	fire_rest.fatigue = 20.0
	fire_rest.advance_fatigue(10.0, "walking", 50, true, true)
	_check(fire_rest.fatigue < basic_rest.fatigue, "resting by a fire recovers faster than basic rest", failures)
	var sleeping := StateScript.new()
	sleeping.fatigue = 20.0
	sleeping.advance_fatigue(10.0, "running", 50, true, false, true)
	_check(sleeping.fatigue < basic_rest.fatigue, "sleeping recovers faster than basic rest", failures)
	_check(sleeping.fatigue < fire_rest.fatigue, "sleeping recovers faster than fire-assisted resting", failures)
	var sleeping_pad := StateScript.new()
	sleeping_pad.fatigue = 20.0
	sleeping_pad.advance_fatigue(10.0, "idle", 50, true, false, true, 1.5)
	_check(sleeping_pad.fatigue < sleeping.fatigue, "a deployed sleeping pad improves sleep recovery independently of shelter", failures)
	var resting_with_pad := StateScript.new()
	resting_with_pad.fatigue = 20.0
	resting_with_pad.advance_fatigue(10.0, "idle", 50, true, false, false, 1.5)
	_check(resting_with_pad.fatigue < basic_rest.fatigue, "a deployed sleeping pad improves ordinary rest recovery too", failures)

	var curve_low := StateScript.get_fatigue_accumulation_curve(60.0)
	var curve_mid := StateScript.get_fatigue_accumulation_curve(72.5)
	var curve_high := StateScript.get_fatigue_accumulation_curve(85.0)
	_check(curve_low < curve_mid and curve_mid < curve_high, "fatigue accumulation accelerates through the 60–85 range", failures)
	_check(curve_high - curve_low > 1.5, "sigmoid curve concentrates its steep rise between 60 and 85", failures)

	var sleep_debt := StateScript.new()
	sleep_debt.waking_hours_since_sleep = 16.0
	_check(is_equal_approx(sleep_debt.get_sleep_deprivation_fatigue_floor(), 0.0), "sleep-deprivation floor begins after 16 waking hours", failures)
	sleep_debt.advance_fatigue(18.0 * 3600.0 / StateScript.SIMULATED_SECONDS_PER_ENGINE_SECOND)
	_check(is_equal_approx(sleep_debt.get_sleep_deprivation_fatigue_floor(), 54.0), "34 waking hours impose a 54-point minimum fatigue floor", failures)
	sleep_debt.fatigue = 54.1
	sleep_debt.advance_fatigue(1.0, "idle", 50, true)
	_check(is_equal_approx(sleep_debt.fatigue, sleep_debt.get_sleep_deprivation_fatigue_floor()), "rest cannot lower fatigue below accumulated sleep-deprivation floor", failures)
	sleep_debt.fatigue = 80.0
	var floor_before_sleep := sleep_debt.get_sleep_deprivation_fatigue_floor()
	sleep_debt.advance_fatigue(3600.0 / StateScript.SIMULATED_SECONDS_PER_ENGINE_SECOND, "idle", 50, true, false, true)
	_check(is_equal_approx(sleep_debt.get_sleep_deprivation_fatigue_floor(), floor_before_sleep - 1.0), "one simulated hour of sleep lowers the deprivation floor by exactly one point", failures)
	_check(sleep_debt.fatigue < 80.0, "sleep still applies normal fatigue recovery while reducing the deprivation floor", failures)
	var sitting_sleep := StateScript.new()
	var lying_sleep := StateScript.new()
	sitting_sleep.fatigue = 20.0
	lying_sleep.fatigue = 20.0
	sitting_sleep.advance_fatigue(10.0, "idle", 50, true, false, true, 0.6)
	lying_sleep.advance_fatigue(10.0, "idle", 50, true, false, true, 1.0)
	_check(sitting_sleep.fatigue > lying_sleep.fatigue, "sitting sleep recovers fatigue less effectively than either lying pose", failures)
	var sleep_completion := StateScript.new()
	sleep_completion.required_sleep_hours = 7.0
	sleep_completion.advance_fatigue(7.0 * 3600.0 / StateScript.SIMULATED_SECONDS_PER_ENGINE_SECOND, "idle", 50, true, false, true)
	_check(sleep_completion.sleep_requirement_satisfied, "seven simulated hours of sleep satisfy the biological sleep requirement", failures)
	_check(is_equal_approx(sleep_completion.waking_hours_since_sleep, 0.0), "completed sleep resets the sleep-deprivation clock", failures)
	var incomplete_recovery := StateScript.new()
	incomplete_recovery.sleep_requirement_satisfied = true
	incomplete_recovery.fatigue = 85.0
	_check(not incomplete_recovery.can_wake_from_sleep(), "Meeples remain asleep after minimum sleep if fatigue is still critical", failures)
	incomplete_recovery.fatigue = 65.0
	_check(not incomplete_recovery.can_wake_from_sleep(), "Meeples do not wake while fatigue is still high enough to trigger ordinary rest", failures)
	incomplete_recovery.fatigue = 59.9
	_check(incomplete_recovery.can_wake_from_sleep(), "Meeples wake only after fatigue falls below the ordinary-rest threshold", failures)

	var coarse := StateScript.new()
	var fine := StateScript.new()
	coarse.advance_fatigue(10.0, "walking", 37)
	for _step in range(100):
		fine.advance_fatigue(0.1, "walking", 37)
	_check(is_equal_approx(coarse.fatigue, fine.fatigue), "fatigue accumulation is independent of update interval", failures)

	var exposed := StateScript.new()
	var protected_state := StateScript.new()
	exposed.exposure = 100.0
	exposed.fatigue = 20.0
	protected_state.fatigue = 20.0
	exposed.advance_fatigue(10.0, "idle", 50)
	protected_state.advance_fatigue(10.0, "idle", 50)
	_check(exposed.fatigue > protected_state.fatigue, "maximum exposure increases fatigue accumulation by up to 50 percent", failures)
	var exposed_rest := StateScript.new()
	var protected_rest := StateScript.new()
	exposed_rest.exposure = 100.0
	exposed_rest.fatigue = 20.0
	protected_rest.fatigue = 20.0
	exposed_rest.advance_fatigue(10.0, "idle", 50, true)
	protected_rest.advance_fatigue(10.0, "idle", 50, true)
	_check(exposed_rest.fatigue > protected_rest.fatigue, "maximum exposure reduces rest and sleep recovery by up to 50 percent", failures)

	var bounded := StateScript.new()
	bounded.sleep_requirement_satisfied = true
	bounded.fatigue = 99.9
	bounded.advance_fatigue(1000.0, "running", 0)
	_check(is_equal_approx(bounded.fatigue, 100.0), "fatigue accumulation is capped at 100", failures)
	bounded.advance_fatigue(1000.0, "idle", 50, true)
	_check(is_equal_approx(bounded.fatigue, 0.0), "fatigue recovery is floored at zero after the sleep requirement is met", failures)

	var transition := StateScript.new()
	transition.advance_fatigue(10.0, "walking", 50)
	var accumulated := transition.fatigue
	transition.advance_fatigue(10.0, "running", 50, true)
	_check(transition.fatigue < accumulated, "transitioning into rest applies recovery rather than simultaneous activity accumulation", failures)

	var fresh_performance := StateScript.get_fatigue_performance_multiplier(0.0)
	var moderate_performance := StateScript.get_fatigue_performance_multiplier(50.0)
	var exhausted_performance := StateScript.get_fatigue_performance_multiplier(100.0)
	_check(is_equal_approx(fresh_performance, 1.0), "fresh Meeples retain full physical and mental performance", failures)
	_check(moderate_performance < fresh_performance and moderate_performance > exhausted_performance, "performance declines progressively as fatigue grows", failures)
	_check(is_equal_approx(exhausted_performance, 0.5), "maximum fatigue halves physical and mental performance", failures)
	_check(StateScript.get_fatigue_performance_multiplier(25.0) > moderate_performance, "low fatigue causes a smaller performance penalty than moderate fatigue", failures)
	_check(is_equal_approx(StateScript.get_fatigue_performance_multiplier(-10.0), 1.0), "performance multiplier clamps below zero fatigue", failures)
	_check(is_equal_approx(StateScript.get_fatigue_performance_multiplier(120.0), 0.5), "performance multiplier clamps above maximum fatigue", failures)

	if failures.is_empty():
		print("Fatigue system tests passed.")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
