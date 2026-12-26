class_name CraftingWorldObjectOutputHandler
extends CraftingOutputHandler

## Creates a persistent world-object record through the world-owned persistence API.


func get_output_type() -> String:
	return "world_object"


func handle_output(
	world_context: Node,
	job: CraftingJob,
	definition: CraftingOutputDefinition,
	_profiles: Dictionary
) -> Dictionary:
	if world_context == null or job == null or definition == null:
		return {"success": false, "error": "World, job, and output definition are required."}
	if not world_context.has_method("create_persistent_crafting_world_object"):
		return {"success": false, "error": "World does not expose persistent crafting-object creation."}
	var placement: Dictionary = job.output_context.get("placement", {})
	var position: Vector3 = placement.get("position", Vector3.ZERO)
	var object_id := str(world_context.call(
		"create_persistent_crafting_world_object",
		definition.output_id,
		position,
		definition.configuration
	))
	if object_id.is_empty():
		return {"success": false, "error": "Persistent world-object creation failed."}
	return {
		"success": true,
		"destination": "world_object",
		"output_id": definition.output_id,
		"world_object_id": object_id
	}
