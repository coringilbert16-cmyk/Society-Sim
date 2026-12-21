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

## Current condition by anatomical location. 100 is healthy; 0 is fully impaired.
## Locations are intentionally basic and shared by every Meeple.
@export var body_part_conditions: Dictionary = {
	"head": 100.0,
	"torso": 100.0,
	"left_arm": 100.0,
	"right_arm": 100.0,
	"left_leg": 100.0,
	"right_leg": 100.0
}

const BODY_LOCATIONS := ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]


## Applies damage to one body location and to overall health. Constitution
## reduces both by the same resilience-adjusted amount; location damage is not
## applied a second time to the health summary.
func apply_location_damage(location: String, amount: float, constitution: int = 50) -> float:
	if location not in BODY_LOCATIONS:
		return 0.0
	var adjusted_amount := maxf(amount, 0.0) * constitution_resilience_multiplier(constitution)
	var before := get_body_part_condition(location)
	var after := clampf(before - adjusted_amount, 0.0, 100.0)
	body_part_conditions[location] = after
	health = clampf(health - adjusted_amount, 0.0, 100.0)
	if adjusted_amount > 0.0:
		injuries.append({
			"location": location,
			"name": location.replace("_", " ").capitalize() + " injury",
			"damage": adjusted_amount,
			"condition_after": after,
			"recorded_at_unix": int(Time.get_unix_time_from_system())
		})
	return before - after


## Restores one body location using Constitution's shared recovery multiplier.
func heal_location(location: String, amount: float, constitution: int = 50) -> float:
	if location not in BODY_LOCATIONS:
		return 0.0
	var before := get_body_part_condition(location)
	var adjusted_amount := maxf(amount, 0.0) * constitution_recovery_multiplier(constitution)
	var after := clampf(before + adjusted_amount, 0.0, 100.0)
	body_part_conditions[location] = after
	health = clampf(health + (after - before), 0.0, 100.0)
	return after - before


func get_body_part_condition(location: String) -> float:
	if location not in BODY_LOCATIONS:
		return 0.0
	return clampf(float(body_part_conditions.get(location, 100.0)), 0.0, 100.0)


## A simple shared efficiency factor for functions that depend on a body part.
func get_body_part_efficiency(location: String) -> float:
	return get_body_part_condition(location) / 100.0
