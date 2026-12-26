class_name CraftingOutputHandler
extends RefCounted

## Interface for applying a completed recipe output to its destination.


func get_output_type() -> String:
	return ""


func handle_output(
	_world_context: Node,
	_job: CraftingJob,
	_definition: CraftingOutputDefinition,
	_profiles: Dictionary
) -> Dictionary:
	return {"success": false, "error": "Output handler is not implemented."}
