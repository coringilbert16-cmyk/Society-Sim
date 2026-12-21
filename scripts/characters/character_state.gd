class_name CharacterState
extends Resource

## Mutable, time-dependent condition of an individual.
## Hunger, thirst, and exposure rise from 0 toward 100.
## Health falls from 100 toward 0.

@export_range(0.0, 100.0, 0.1) var hunger: float = 0.0
@export_range(0.0, 100.0, 0.1) var thirst: float = 0.0
@export_range(0.0, 100.0, 0.1) var exposure: float = 0.0
@export_range(0.0, 100.0, 0.1) var health: float = 100.0

## Prototype accumulation rates. Exposure is changed by environmental systems.
@export var hunger_rate_per_second: float = 0.02
@export var thirst_rate_per_second: float = 0.03

@export var emotions: Dictionary = {}
@export var stress: float = 0.0
@export var fatigue: float = 0.0
@export var injuries: Array[Dictionary] = []


func advance_time(delta: float) -> void:
	if delta <= 0.0:
		return
	hunger = clampf(hunger + hunger_rate_per_second * delta, 0.0, 100.0)
	thirst = clampf(thirst + thirst_rate_per_second * delta, 0.0, 100.0)


## Endurance 50 is neutral. The inverse relationship is bounded: 0 => 2x
## fatigue cost, 50 => 1x, and 100 => 2/3x.
static func endurance_fatigue_multiplier(endurance: int) -> float:
	return 100.0 / (50.0 + float(clampi(endurance, 0, 100)))


## Applies fatigue from a physical action using the individual's Endurance.
## Returns the actual fatigue added after clamping to the 0–100 state range.
func apply_exertion(base_fatigue: float, endurance: int) -> float:
	var before := fatigue
	var cost := maxf(base_fatigue, 0.0) * endurance_fatigue_multiplier(endurance)
	fatigue = clampf(fatigue + cost, 0.0, 100.0)
	return fatigue - before


## Rest/recovery systems can reduce fatigue through this shared state API.
func recover_fatigue(amount: float) -> float:
	var before := fatigue
	fatigue = clampf(fatigue - maxf(amount, 0.0), 0.0, 100.0)
	return before - fatigue


## Constitution 50 is neutral. Higher Constitution reduces adverse-condition
## accumulation/damage, while lower Constitution increases it.
static func constitution_resilience_multiplier(constitution: int) -> float:
	return 1.5 - 0.01 * float(clampi(constitution, 0, 100))


## Higher Constitution improves recovery; 50 remains the neutral baseline.
static func constitution_recovery_multiplier(constitution: int) -> float:
	return 0.5 + 0.01 * float(clampi(constitution, 0, 100))


func add_exposure(amount: float, constitution: int = 50) -> void:
	var adjusted_amount := maxf(amount, 0.0) * constitution_resilience_multiplier(constitution)
	exposure = clampf(exposure + adjusted_amount, 0.0, 100.0)


func reduce_exposure(amount: float, constitution: int = 50) -> void:
	var adjusted_amount := maxf(amount, 0.0) * constitution_recovery_multiplier(constitution)
	exposure = clampf(exposure - adjusted_amount, 0.0, 100.0)


func apply_damage(amount: float, constitution: int = 50) -> void:
	var adjusted_amount := maxf(amount, 0.0) * constitution_resilience_multiplier(constitution)
	health = clampf(health - adjusted_amount, 0.0, 100.0)


func heal(amount: float, constitution: int = 50) -> void:
	var adjusted_amount := maxf(amount, 0.0) * constitution_recovery_multiplier(constitution)
	health = clampf(health + adjusted_amount, 0.0, 100.0)
