class_name CharacterState
extends Resource

## Mutable, time-dependent condition of an individual.
## Hunger, thirst, and exposure rise from 0 toward 100.
## Health falls from 100 toward 0.

const FATIGUE_BASE_ACCUMULATION_PER_SECOND := 0.04
const FATIGUE_BASIC_RECOVERY_PER_SECOND := 0.15
const FATIGUE_FIRE_RECOVERY_MULTIPLIER := 1.5
const FATIGUE_SLEEP_RECOVERY_MULTIPLIER := 2.5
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
@export var hunger_rate_per_second: float = 0.02
@export var thirst_rate_per_second: float = 0.03

@export var emotions: Dictionary = {}
@export var stress: float = 0.0
@export_range(0.0, 100.0, 0.1) var fatigue: float = 0.0
@export var injuries: Array[Dictionary] = []


func advance_time(delta: float) -> void:
	if delta <= 0.0:
		return
	hunger = clampf(hunger + hunger_rate_per_second * delta, 0.0, 100.0)
	thirst = clampf(thirst + thirst_rate_per_second * delta, 0.0, 100.0)


## Endurance's established bounded inverse curve: 0 = 2x, 50 = 1x, 100 = 2/3x.
## Recovery is deliberately not modified by Endurance; the trait currently
## governs sustained exertion and accumulation, not physiological recovery.
static func get_endurance_fatigue_multiplier(endurance: int) -> float:
	var value := clampi(endurance, 0, 100)
	if value <= 50:
		return 2.0 - float(value) * 0.02
	return 1.0 - float(value - 50) / 150.0


static func get_activity_fatigue_multiplier(activity: String) -> float:
	return float(FATIGUE_ACTIVITY_MULTIPLIERS.get(activity, FATIGUE_ACTIVITY_MULTIPLIERS["idle"]))


## Smoothly reduces both physical and cognitive output as fatigue rises.
## At 0 fatigue output is 100%; at 100 fatigue it bottoms out at 50%.
static func get_fatigue_performance_multiplier(current_fatigue: float) -> float:
	var normalized := clampf(current_fatigue / 100.0, 0.0, 1.0)
	return 1.0 - 0.5 * pow(normalized, 0.8)


## Advances the one authoritative fatigue value for this simulation step.
## Activity multipliers scale baseline accumulation; rest states replace
## accumulation with recovery and never apply both paths in one step.
func advance_fatigue(
	delta: float,
	activity: String = "idle",
	endurance: int = 50,
	is_resting: bool = false,
	near_fire: bool = false,
	is_sleeping: bool = false
) -> void:
	if delta <= 0.0:
		return
	if is_sleeping or is_resting:
		var recovery_rate := FATIGUE_BASIC_RECOVERY_PER_SECOND
		if near_fire:
			recovery_rate *= FATIGUE_FIRE_RECOVERY_MULTIPLIER
		if is_sleeping:
			recovery_rate *= FATIGUE_SLEEP_RECOVERY_MULTIPLIER
		fatigue = clampf(fatigue - recovery_rate * delta, 0.0, 100.0)
		return
	var activity_multiplier := get_activity_fatigue_multiplier(activity)
	var endurance_multiplier := get_endurance_fatigue_multiplier(endurance)
	fatigue = clampf(
		fatigue + FATIGUE_BASE_ACCUMULATION_PER_SECOND * activity_multiplier * endurance_multiplier * delta,
		0.0,
		100.0
	)


func add_fatigue(amount: float) -> void:
	fatigue = clampf(fatigue + maxf(amount, 0.0), 0.0, 100.0)


func add_exposure(amount: float) -> void:
	exposure = clampf(exposure + amount, 0.0, 100.0)


func reduce_exposure(amount: float) -> void:
	exposure = clampf(exposure - maxf(amount, 0.0), 0.0, 100.0)


func apply_damage(amount: float) -> void:
	health = clampf(health - maxf(amount, 0.0), 0.0, 100.0)


func heal(amount: float) -> void:
	health = clampf(health + maxf(amount, 0.0), 0.0, 100.0)
