class_name CraftingOutputDefinition
extends Resource

## Describes the destination, category, and payload of a successful recipe.

@export_enum(
	"inventory_item",
	"world_object",
	"structure",
	"consumable",
	"transformation",
	"environmental_effect"
)
var output_type: String = "world_object"
@export var output_id: String = ""
@export_range(1, 999, 1) var quantity: int = 1
@export_enum("tool", "weapon", "lighting", "furniture", "shelter", "fire")
var category: String = "tool"
@export var configuration: Dictionary = {}


func validate_definition() -> PackedStringArray:
	var errors := PackedStringArray()
	if output_id.strip_edges().is_empty():
		errors.append("Output output_id must not be empty.")
	if quantity <= 0:
		errors.append("Output quantity must be greater than zero.")
	var supported_types := [
		"inventory_item",
		"world_object",
		"structure",
		"consumable",
		"transformation",
		"environmental_effect"
	]
	if not supported_types.has(output_type):
		errors.append("Output type '%s' is not supported." % output_type)
	var supported_categories := ["tool", "weapon", "lighting", "furniture", "shelter", "fire"]
	if not supported_categories.has(category):
		errors.append("Output category '%s' is not supported." % category)
	return errors
