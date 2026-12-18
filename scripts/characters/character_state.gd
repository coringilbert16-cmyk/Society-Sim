class_name CharacterState
extends Resource

const HumanAnatomyScript = preload("res://scripts/characters/human_anatomy.gd")
const BodyPartStateScript = preload("res://scripts/characters/body_part_state.gd")

## Mutable, time-dependent condition of an individual.
## Hunger, thirst, and exposure rise from 0 toward 100.
## The legacy prototype-wide health meter falls from 100 toward 0. It is not
## derived from the body-part model and remains for current damage-source compatibility.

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

## One independent condition record per shared anatomical body part.
@export var body_parts: Dictionary = {}


func _init() -> void:
	initialize_anatomy()


## Creates missing body-part records without overwriting existing condition data.
func initialize_anatomy() -> void:
	for part_id in HumanAnatomyScript.BODY_PART_IDS:
		if body_parts.has(part_id):
			continue
		var part = BodyPartStateScript.new()
		part.part_id = part_id
		body_parts[part_id] = part


func get_body_part(part_id: String) -> BodyPartState:
	if not HumanAnatomyScript.has_body_part(part_id):
		return null
	return body_parts.get(part_id) as BodyPartState


func add_body_part_condition(part_id: String, condition: Dictionary) -> bool:
	var part = get_body_part(part_id)
	if part == null:
		return false
	return part.add_condition(condition)


func remove_body_part_condition(part_id: String, condition_index: int) -> bool:
	var part = get_body_part(part_id)
	if part == null:
		return false
	return part.remove_condition(condition_index)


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
