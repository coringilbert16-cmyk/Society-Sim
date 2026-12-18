class_name HealthConditionState
extends Resource

## A condition belongs to one individual and may affect several body parts,
## or be systemic. The same resource instance is referenced by each affected part.
## Severity and progression are stored independently; their scales and update
## rules remain intentionally undefined pending design approval.

@export var condition_id: String = ""
@export var severity: float = 0.0
@export var progression_rate: float = 0.0
@export var affected_body_parts: Array[String] = []
@export var is_systemic: bool = false
