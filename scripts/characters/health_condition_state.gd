class_name HealthConditionState
extends Resource

## A condition belongs to one individual and may affect several body parts,
## or be systemic. The same resource instance is referenced by each affected part.
## Severity is 0–100. Progression is the signed change in severity per second;
## positive values worsen a condition and negative values improve it.

@export var condition_id: String = ""
@export_range(0.0, 100.0, 0.1) var severity: float = 0.0:
	set(value):
		severity = clampf(value, 0.0, 100.0)
## Fraction of body-part efficiency reduced at severity 100 (0–1).
@export_range(0.0, 1.0, 0.01) var efficiency_impact: float = 0.0
@export var progression_rate: float = 0.0
@export var affected_body_parts: Array[String] = []
@export var is_systemic: bool = false


func set_severity(value: float) -> void:
	severity = clampf(value, 0.0, 100.0)
