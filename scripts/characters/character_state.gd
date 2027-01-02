class_name CharacterState
extends Resource

## Mutable, time-dependent condition of an individual.
## Hunger, thirst, and exposure rise from 0 toward 100.
## Health falls from 100 toward 0.

const FATIGUE_BASE_ACCUMULATION_PER_SECOND := 0.15679146679
const FATIGUE_REST_START_THRESHOLD := 65.0
const FATIGUE_REST_FINISH_THRESHOLD := 10.0
const FATIGUE_MAX_INTEGRATION_STEP_SECONDS := 0.1
const FATIGUE_SIGMOID_MIDPOINT := 72.5
const FATIGUE_SIGMOID_STEEPNESS := 7.0
const FATIGUE_MINIMUM_RATE_MULTIPLIER := 0.35
const FATIGUE_MAXIMUM_RATE_MULTIPLIER := 3.0
const HOURS_BEFORE_SLEEP_DEBT := 16.0
const SLEEP_WAKE_FATIGUE_THRESHOLD := 60.0
const FATIGUE_FLOOR_PER_EXTRA_WAKING_HOUR := 3.0
const SLEEP_DEPRIVATION_FLOOR_RECOVERY_PER_SLEEP_HOUR := 1.0
const SIMULATED_SECONDS_PER_ENGINE_SECOND := 120.0
const HUNGER_DAILY_ACCUMULATION := 70.0
const HUNGER_BASE_ACCUMULATION_PER_SECOND := HUNGER_DAILY_ACCUMULATION / (24.0 * 3600.0 / SIMULATED_SECONDS_PER_ENGINE_SECOND)
const FATIGUE_BASIC_RECOVERY_PER_SECOND := 0.15
const FATIGUE_FIRE_RECOVERY_MULTIPLIER := 1.5
const FATIGUE_SLEEP_RECOVERY_MULTIPLIER := 2.5
const EXPOSURE_MAX_FATIGUE_ACCUMULATION_MULTIPLIER := 0.5
const EXPOSURE_MAX_REST_RECOVERY_PENALTY := 0.5
const FATIGUE_ACTIVITY_MULTIPLIERS := {
	"idle": 1.0,
	"walking": 1.5,
	"running": 2.5,
	"crafting": 1.8,
	"tool_use": 2.25,
	"heavy_physical": 2.5
}

@export_range(0.0, 100.0, 0.1) var hunger: float = 50.0
@export_range(0.0, 100.0, 0.1) var thirst: float = 0.0
@export_range(0.0, 100.0, 0.1) var exposure: float = 0.0
@export_range(0.0, 100.0, 0.1) var health: float = 100.0
@export_range(25.0, 45.0, 0.01) var body_temperature_c: float = 37.0
@export_range(0.0, 100.0, 0.1) var cold_stress: float = 0.0
@export_range(0.0, 100.0, 0.1) var heat_stress: float = 0.0
@export var thermal_condition: String = "comfortable"

## Prototype accumulation rates. Exposure is changed by environmental systems.
@export var hunger_rate_per_second: float = HUNGER_BASE_ACCUMULATION_PER_SECOND
@export var thirst_rate_per_second: float = 0.03

@export var emotions: Dictionary = {}
@export var stress: float = 0.0
@export_range(0.0, 100.0, 0.1) var fatigue: float = 0.0
@export var waking_hours_since_sleep: float = 0.0
@export_range(0.0, 100.0, 0.1) var sleep_deprivation_fatigue_floor: float = 0.0
@export var sleep_hours_accumulated: float = 0.0
@export_range(6.0, 8.0, 0.1) var required_sleep_hours: float = 7.0
@export var sleep_requirement_satisfied: bool = false
@export var injuries: Array[Dictionary] = []


func advance_time(delta: float) -> void:
	if delta <= 0.0:
		return
	hunger = clampf(hunger + hunger_rate_per_second * delta, 0.0, 100.0)
	thirst = clampf(thirst + thirst_rate_per_second * delta, 0.0, 100.0)


## Endurance's established bounded inverse curve: 0 = 2x, 50 = 1x, 100 = 2/3x.
static func get_endurance_fatigue_multiplier(endurance: int) -> float:
	var value := clampi(endurance, 0, 100)
	if value <= 50:
		return 2.0 - float(value) * 0.02
	return 1.0 - float(value - 50) / 150.0


## Recovery uses the reciprocal of the shared Endurance exertion multiplier:
## low Endurance slows recovery; high Endurance improves it.
## Strength and Constitution contribute smaller, centered modifiers. Current
## fatigue increases restorative recovery modestly as the individual becomes
## more exhausted. Neutral traits and 50 fatigue produce a 1.0x multiplier.
static func get_fatigue_recovery_multiplier(
	endurance: int,
	strength: int,
	constitution: int,
	current_fatigue: float
) -> float:
	var endurance_factor := 1.0 / get_endurance_fatigue_multiplier(endurance)
	var strength_factor := lerpf(0.8, 1.2, clampf(float(strength) / 100.0, 0.0, 1.0))
	var constitution_factor := lerpf(0.8, 1.2, clampf(float(constitution) / 100.0, 0.0, 1.0))
	var trait_factor := endurance_factor * 0.4 + strength_factor * 0.2 + constitution_factor * 0.4
	var fatigue_factor := lerpf(0.8, 1.2, clampf(current_fatigue / 100.0, 0.0, 1.0))
	return trait_factor * fatigue_factor


static func get_activity_fatigue_multiplier(activity: String) -> float:
	return float(FATIGUE_ACTIVITY_MULTIPLIERS.get(activity, FATIGUE_ACTIVITY_MULTIPLIERS["idle"]))


## Fire-side rest keeps hysteresis to prevent pose toggling near the finish point.
## This stabilizes the fire-rest animation independently of dynamic objective priority.
static func should_rest_by_fire(current_fatigue: float, already_resting: bool) -> bool:
	if already_resting:
		return current_fatigue > FATIGUE_REST_FINISH_THRESHOLD
	return current_fatigue >= FATIGUE_REST_START_THRESHOLD


## Smoothly reduces both physical and cognitive output as fatigue rises.
## At 0 fatigue output is 100%; at 100 fatigue it bottoms out at 50%.
static func get_fatigue_performance_multiplier(current_fatigue: float) -> float:
	var normalized := clampf(current_fatigue / 100.0, 0.0, 1.0)
	return 1.0 - 0.5 * pow(normalized, 0.8)


## Sigmoid rate multiplier rises most sharply between fatigue 60 and 85.
static func get_fatigue_accumulation_curve(current_fatigue: float) -> float:
	var normalized := clampf(current_fatigue, 0.0, 100.0)
	var sigmoid := 1.0 / (1.0 + exp(-(normalized - FATIGUE_SIGMOID_MIDPOINT) / FATIGUE_SIGMOID_STEEPNESS))
	return lerpf(FATIGUE_MINIMUM_RATE_MULTIPLIER, FATIGUE_MAXIMUM_RATE_MULTIPLIER, sigmoid)


func get_sleep_deprivation_fatigue_floor() -> float:
	return clampf(sleep_deprivation_fatigue_floor, 0.0, 100.0)


## Advances fatigue and tracks biological sleep need in simulated world hours.
## Recovery cannot lower fatigue beneath the sleep-deprivation floor until the
## individual completes their required 6–8 hours of sleep.
func advance_fatigue(
	delta: float,
	activity: String = "idle",
	endurance: int = 50,
	is_resting: bool = false,
	near_fire: bool = false,
	is_sleeping: bool = false,
	sleep_quality_multiplier: float = 1.0,
	strength: int = 50,
	constitution: int = 50
) -> void:
	if delta <= 0.0:
		return
	var simulated_hours := delta * SIMULATED_SECONDS_PER_ENGINE_SECOND / 3600.0
	if is_sleeping:
		sleep_hours_accumulated += simulated_hours
		sleep_deprivation_fatigue_floor = maxf(
			0.0,
			sleep_deprivation_fatigue_floor - SLEEP_DEPRIVATION_FLOOR_RECOVERY_PER_SLEEP_HOUR * simulated_hours
		)
		if sleep_hours_accumulated >= required_sleep_hours and not sleep_requirement_satisfied:
			sleep_requirement_satisfied = true
			waking_hours_since_sleep = 0.0
	elif not sleep_requirement_satisfied:
		var previous_waking_hours := waking_hours_since_sleep
		waking_hours_since_sleep += simulated_hours
		var previous_debt_hours := maxf(0.0, previous_waking_hours - HOURS_BEFORE_SLEEP_DEBT)
		var current_debt_hours := maxf(0.0, waking_hours_since_sleep - HOURS_BEFORE_SLEEP_DEBT)
		sleep_deprivation_fatigue_floor = clampf(
			sleep_deprivation_fatigue_floor
				+ (current_debt_hours - previous_debt_hours) * FATIGUE_FLOOR_PER_EXTRA_WAKING_HOUR,
			0.0,
			100.0
		)
	var exposure_fraction := clampf(exposure / 100.0, 0.0, 1.0)
	if is_sleeping or is_resting:
		var recovery_rate := FATIGUE_BASIC_RECOVERY_PER_SECOND
		recovery_rate *= get_fatigue_recovery_multiplier(endurance, strength, constitution, fatigue)
		recovery_rate *= 1.0 - EXPOSURE_MAX_REST_RECOVERY_PENALTY * exposure_fraction
		if near_fire:
			recovery_rate *= FATIGUE_FIRE_RECOVERY_MULTIPLIER
		if is_sleeping:
			recovery_rate *= FATIGUE_SLEEP_RECOVERY_MULTIPLIER
			recovery_rate *= clampf(sleep_quality_multiplier, 0.0, 1.5)
		elif is_resting:
			recovery_rate *= clampf(sleep_quality_multiplier, 0.0, 1.5)
		fatigue = maxf(get_sleep_deprivation_fatigue_floor(), fatigue - recovery_rate * delta)
		return
	var activity_multiplier := get_activity_fatigue_multiplier(activity)
	var endurance_multiplier := get_endurance_fatigue_multiplier(endurance)
	var exposure_multiplier := 1.0 + EXPOSURE_MAX_FATIGUE_ACCUMULATION_MULTIPLIER * exposure_fraction
	# Integrate in fixed-size steps so large and small update intervals produce
	# the same fatigue curve instead of diverging through Euler-step size.
	var remaining_delta := delta
	while remaining_delta > 0.0:
		var step_delta := minf(remaining_delta, FATIGUE_MAX_INTEGRATION_STEP_SECONDS)
		var curve_multiplier := get_fatigue_accumulation_curve(fatigue)
		fatigue = clampf(
			fatigue + FATIGUE_BASE_ACCUMULATION_PER_SECOND * activity_multiplier * endurance_multiplier * curve_multiplier * exposure_multiplier * step_delta,
			get_sleep_deprivation_fatigue_floor(),
			100.0
		)
		remaining_delta -= step_delta


func add_fatigue(amount: float) -> void:
	fatigue = clampf(fatigue + maxf(amount, 0.0), get_sleep_deprivation_fatigue_floor(), 100.0)


func can_wake_from_sleep() -> bool:
	return sleep_requirement_satisfied and fatigue < SLEEP_WAKE_FATIGUE_THRESHOLD


func begin_new_waking_period() -> void:
	if sleep_requirement_satisfied:
		sleep_requirement_satisfied = false
		sleep_hours_accumulated = 0.0


func add_exposure(amount: float) -> void:
	exposure = clampf(exposure + amount, 0.0, 100.0)


func reduce_exposure(amount: float) -> void:
	exposure = clampf(exposure - maxf(amount, 0.0), 0.0, 100.0)


func apply_damage(amount: float) -> void:
	health = clampf(health - maxf(amount, 0.0), 0.0, 100.0)


func heal(amount: float) -> void:
	health = clampf(health + maxf(amount, 0.0), 0.0, 100.0)
