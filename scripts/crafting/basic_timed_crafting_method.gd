class_name BasicTimedCraftingMethod
extends CraftingMethod

## Minimal elapsed-work method used to exercise the job lifecycle.

@export var method_id: String = "fire_making"
@export_range(0.01, 100.0, 0.01) var base_work_rate: float = 1.0


func get_method_id() -> String:
	return method_id


func can_perform(profile: CharacterProfile, recipe: CraftingRecipe, context: Dictionary = {}) -> bool:
	return super.can_perform(profile, recipe, context) and base_work_rate > 0.0


func get_work_rate(_participant_count: int = 1, _context: Dictionary = {}) -> float:
	return maxf(0.0, base_work_rate)
