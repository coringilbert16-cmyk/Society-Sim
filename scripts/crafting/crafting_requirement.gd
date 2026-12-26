class_name CraftingRequirement
extends Resource

## Extensible requirement data. Evaluation is owned by requirement evaluators,
## not by recipe definitions.

@export_enum("knowledge", "skill", "tool", "environment", "location", "custom")
var requirement_type: String = "custom"
@export var requirement_id: String = ""
@export var required_value: Variant
@export var mandatory: bool = true
@export_multiline var description: String = ""


func validate_definition() -> PackedStringArray:
	var errors := PackedStringArray()
	if requirement_id.strip_edges().is_empty():
		errors.append("Requirement requirement_id must not be empty.")
	if requirement_type.strip_edges().is_empty():
		errors.append("Requirement requirement_type must not be empty.")
	return errors
