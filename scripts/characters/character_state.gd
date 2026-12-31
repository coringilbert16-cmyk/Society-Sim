class_name CharacterState
extends Resource

## Mutable, time-dependent condition of an individual.
## Hunger, thirst, and exposure rise from 0 toward 100.
## Health falls from 100 toward 0.

@export_range(0.0, 100.0, 0.1) var hunger: float = 50.0
@export_range(0.0, 100.0, 0.1) var thirst: float = 0.0
@export_range(0.0, 100.0, 0.1) var exposure: float = 0.0
@export_range(0.0, 100.0, 0.1) var health: float = 100.0
@export var ambient_temperature_c: float = 18.0
@export var local_temperature_c: float = 18.0
@export_range(0.0, 100.0, 0.1) var cold_stress: float = 0.0
@export_range(0.0, 100.0, 0.1) var heat_stress: float = 0.0
@export var thermal_condition: String = "comfortable"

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


func add_exposure(amount: float) -> void:
	exposure = clampf(exposure + amount, 0.0, 100.0)


func reduce_exposure(amount: float) -> void:
	exposure = clampf(exposure - maxf(amount, 0.0), 0.0, 100.0)


func apply_damage(amount: float) -> void:
	health = clampf(health - maxf(amount, 0.0), 0.0, 100.0)


func heal(amount: float) -> void:
	health = clampf(health + maxf(amount, 0.0), 0.0, 100.0)
