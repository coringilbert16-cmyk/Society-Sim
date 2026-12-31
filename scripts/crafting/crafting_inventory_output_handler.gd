class_name CraftingInventoryOutputHandler
extends CraftingOutputHandler

## Adds portable recipe output to the initiating Meeple's inventory.


func get_output_type() -> String:
	return "inventory_item"


func handle_output(
	_world_context: Node,
	job: CraftingJob,
	definition: CraftingOutputDefinition,
	profiles: Dictionary
) -> Dictionary:
	if job == null or definition == null:
		return {"success": false, "error": "Job and output definition are required."}
	var profile: CharacterProfile = profiles.get(job.profile_id) as CharacterProfile
	if profile == null:
		return {"success": false, "error": "The initiating Meeple profile is unavailable."}
	var added := profile.add_inventory_items(definition.output_id, definition.quantity)
	if added != definition.quantity:
		return {"success": false, "error": "The initiating Meeple has no free inventory slot for the crafted item."}
	profile.last_crafted_item_id = definition.output_id
	if not definition.configuration.is_empty():
		profile.inventory_item_metadata[definition.output_id] = definition.configuration.duplicate(true)
	return {
		"success": true,
		"destination": "inventory",
		"output_id": definition.output_id,
		"quantity": definition.quantity,
		"recipient_id": profile.character_id,
		"configuration": definition.configuration.duplicate(true)
	}
