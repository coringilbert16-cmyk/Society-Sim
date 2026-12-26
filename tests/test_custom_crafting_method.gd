class_name TestCustomCraftingMethod
extends CraftingMethod


func get_method_id() -> String:
	return "custom_precision_assembly"


func get_work_rate(participant_count: int = 1, _context: Dictionary = {}) -> float:
	return 3.0 * float(maxi(1, participant_count))
