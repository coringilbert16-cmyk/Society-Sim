class_name BodyPartState
extends Resource

## Current condition record for one basic anatomical body part.
## Integrity and efficiency are normalized values: 1.0 is the unimpeded
## reference state and 0.0 is the minimum. Their relationship is not calculated
## here; conditions may influence efficiency, but no automatic formula is selected.

@export var part_id: String = ""
@export_range(0.0, 1.0, 0.01) var integrity: float = 1.0
@export_range(0.0, 1.0, 0.01) var efficiency: float = 1.0

## References to conditions affecting this part. A condition can be shared by
## multiple body parts; systemic conditions are owned by CharacterState.
@export var conditions: Array[HealthConditionState] = []


func set_integrity(value: float) -> void:
	integrity = clampf(value, 0.0, 1.0)


func set_efficiency(value: float) -> void:
	efficiency = clampf(value, 0.0, 1.0)


func add_condition(condition: HealthConditionState) -> bool:
	if condition == null or conditions.has(condition):
		return false
	conditions.append(condition)
	return true


func remove_condition(index: int) -> bool:
	if index < 0 or index >= conditions.size():
		return false
	conditions.remove_at(index)
	return true
