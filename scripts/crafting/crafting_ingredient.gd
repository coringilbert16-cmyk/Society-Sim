class_name CraftingIngredient
extends Resource

## A quantity of one canonical material required by a recipe.

@export var material_id: String = ""
@export_range(1, 999, 1) var quantity: int = 1


func validate_definition() -> PackedStringArray:
	var errors := PackedStringArray()
	if material_id.strip_edges().is_empty():
		errors.append("Ingredient material_id must not be empty.")
	if quantity <= 0:
		errors.append("Ingredient quantity must be greater than zero.")
	return errors
