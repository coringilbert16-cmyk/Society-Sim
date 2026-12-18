class_name CharacterState
extends Resource

const HumanAnatomyScript = preload("res://scripts/characters/human_anatomy.gd")
const BodyPartStateScript = preload("res://scripts/characters/body_part_state.gd")

## Mutable, time-dependent condition of an individual.
## Hunger, thirst, and exposure rise from 0 toward 100.
## The legacy coarse health summary is retained for compatibility. It is not a
## life/death qualifier and is not yet calculated from body-part conditions.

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

## Individual health conditions may be local to multiple parts or systemic.
@export var health_conditions: Array[HealthConditionState] = []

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


func add_health_condition(condition: HealthConditionState) -> bool:
	if condition == null or health_conditions.has(condition):
		return false
	if not condition.is_systemic and condition.affected_body_parts.is_empty():
		return false
	for part_id in condition.affected_body_parts:
		if not HumanAnatomyScript.has_body_part(part_id):
			return false
	health_conditions.append(condition)
	for part_id in condition.affected_body_parts:
		get_body_part(part_id).add_condition(condition)
	return true


func remove_health_condition(condition_index: int) -> bool:
	if condition_index < 0 or condition_index >= health_conditions.size():
		return false
	var condition := health_conditions[condition_index]
	for part_id in condition.affected_body_parts:
		var part := get_body_part(part_id)
		if part != null:
			part.conditions.erase(condition)
	health_conditions.remove_at(condition_index)
	return true


func get_health_summary() -> float:
	## Compatibility summary only. A condition-derived calculation is not yet defined.
	return health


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
