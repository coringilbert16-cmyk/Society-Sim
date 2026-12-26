class_name CraftingMethod
extends RefCounted

## Interface for recipe-selected work behavior. Implementations remain recipe-agnostic.


func get_method_id() -> String:
	return ""


func can_perform(_profile: CharacterProfile, recipe: CraftingRecipe, _context: Dictionary = {}) -> bool:
	return recipe != null and recipe.method_id == get_method_id()


func get_work_rate(_participant_count: int = 1, _context: Dictionary = {}) -> float:
	return 1.0
