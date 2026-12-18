class_name BodyPartState
extends Resource

## Current condition record for one basic anatomical body part.
## Integrity and efficiency are normalized values: 1.0 is the unimpeded
## reference state and 0.0 is the minimum. Their relationship is not calculated
## here; no damage, illness, or functional-system rules have been selected.

@export var part_id: String = ""
@export_range(0.0, 1.0, 0.01) var integrity: float = 1.0
@export_range(0.0, 1.0, 0.01) var efficiency: float = 1.0

## Condition entries are intentionally descriptive records only. Their schema,
## severity model, and effects remain to be designed.
@export var conditions: Array[Dictionary] = []


func set_integrity(value: float) -> void:
	integrity = clampf(value, 0.0, 1.0)


func set_efficiency(value: float) -> void:
	efficiency = clampf(value, 0.0, 1.0)


func add_condition(condition: Dictionary) -> bool:
	if condition.is_empty():
		return false
	conditions.append(condition.duplicate(true))
	return true


func remove_condition(index: int) -> bool:
	if index < 0 or index >= conditions.size():
		return false
	conditions.remove_at(index)
	return true
