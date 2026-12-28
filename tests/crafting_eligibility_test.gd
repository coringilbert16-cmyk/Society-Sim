extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const RegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const EvaluatorScript = preload("res://scripts/crafting/crafting_eligibility_evaluator.gd")
const KnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const RequirementScript = preload("res://scripts/crafting/crafting_requirement.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var registry: CraftingRecipeRegistry = RegistryScript.new()
	var load_result: Dictionary = registry.register_recipe_resources(["res://data/recipes/primitive_campfire.tres"])
	_check(bool(load_result.get("success", false)), "campfire recipe loads for eligibility checks", failures)
	var recipe: CraftingRecipe = registry.get_recipe("primitive_campfire")
	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "crafting_test_meeple"
	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stone": 2}
	var knowledge: CraftingKnowledge = KnowledgeScript.new()
	knowledge.grant_recipe(profile, "primitive_campfire", "innate")
	var evaluator: CraftingEligibilityEvaluator = EvaluatorScript.new()

	var valid_result: Dictionary = evaluator.evaluate(profile, recipe)
	_check(bool(valid_result.get("eligible", false)), "known individual with all required materials can craft alone", failures)
	_check(valid_result.get("failures", []).is_empty(), "eligible result has no mandatory failures", failures)
	_check(profile.inventory == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "eligibility evaluation does not consume or reserve inventory", failures)

	var unknown_profile: CharacterProfile = ProfileScript.new()
	unknown_profile.inventory = profile.inventory.duplicate(true)
	var unknown_result: Dictionary = evaluator.evaluate(unknown_profile, recipe)
	_check(not bool(unknown_result.get("eligible", true)), "individual without recipe knowledge is ineligible", failures)
	_check(_has_issue(unknown_result, "recipe_not_known"), "unknown recipe produces a structured knowledge failure", failures)

	profile.inventory["stone"] = 1
	var shortage_result: Dictionary = evaluator.evaluate(profile, recipe)
	_check(not bool(shortage_result.get("eligible", true)), "insufficient ingredients prevent crafting", failures)
	_check(int(shortage_result.get("missing_ingredients", {}).get("stone", 0)) == 1, "missing ingredient quantities are reported exactly", failures)
	_check(_has_issue(shortage_result, "missing_ingredient"), "ingredient shortage includes a structured failure", failures)
	profile.inventory["stone"] = 2

	var pooled_result: Dictionary = evaluator.evaluate(profile, recipe, {"available_materials": {"sticks": 5, "plant_fiber": 3, "stone": 2}})
	_check(bool(pooled_result.get("eligible", false)), "caller can supply an aggregated material pool for future group evaluation", failures)

	var cooperative_recipe: CraftingRecipe = recipe.duplicate(true) as CraftingRecipe
	cooperative_recipe.participation_mode = "cooperative"
	var one_person_result: Dictionary = evaluator.evaluate(profile, cooperative_recipe)
	_check(not bool(one_person_result.get("eligible", true)) and _has_issue(one_person_result, "participation_mismatch"), "cooperative-only recipe rejects one participant", failures)
	var group_result: Dictionary = evaluator.evaluate(profile, cooperative_recipe, {"participant_count": 2})
	_check(bool(group_result.get("eligible", false)), "explicit cooperative recipe accepts two participants", failures)

	var method_result: Dictionary = evaluator.evaluate(profile, recipe, {"supported_method_ids": ["stone_shaping"]})
	_check(_has_issue(method_result, "method_unavailable"), "unavailable method produces a structured failure", failures)
	var method_available_result: Dictionary = evaluator.evaluate(profile, recipe, {"supported_method_ids": ["fire_making"]})
	_check(bool(method_available_result.get("eligible", false)), "registered method availability satisfies the method gate", failures)

	var requirement_recipe: CraftingRecipe = recipe.duplicate(true) as CraftingRecipe
	var skill_requirement: CraftingRequirement = RequirementScript.new()
	skill_requirement.requirement_type = "skill"
	skill_requirement.requirement_id = "fire_skill"
	skill_requirement.required_value = 30
	requirement_recipe.requirements.append(skill_requirement)
	var skill_result: Dictionary = evaluator.evaluate(profile, requirement_recipe, {"requirement_values": {"fire_skill": 45}})
	_check(bool(skill_result.get("eligible", false)), "numeric skill requirement accepts values at or above the threshold", failures)
	var low_skill_result: Dictionary = evaluator.evaluate(profile, requirement_recipe, {"requirement_values": {"fire_skill": 20}})
	_check(_has_issue(low_skill_result, "requirement_not_met"), "unsatisfied skill requirement is reported", failures)

	var tool_recipe: CraftingRecipe = recipe.duplicate(true) as CraftingRecipe
	var hammer_requirement: CraftingRequirement = RequirementScript.new()
	hammer_requirement.requirement_type = "tool"
	hammer_requirement.requirement_id = "stone_hammer"
	hammer_requirement.required_value = 1
	tool_recipe.requirements.append(hammer_requirement)
	profile.inventory.erase("stone_hammer")
	var missing_tool_result: Dictionary = evaluator.evaluate(profile, tool_recipe)
	_check(_has_issue(missing_tool_result, "missing_tool"), "required tool is checked as a separate non-consumable requirement", failures)
	profile.inventory["stone_hammer"] = 1
	var available_tool_result: Dictionary = evaluator.evaluate(profile, tool_recipe)
	_check(bool(available_tool_result.get("eligible", false)), "a required tool in the individual's inventory satisfies the tool requirement", failures)
	var pooled_tool_result: Dictionary = evaluator.evaluate(profile, tool_recipe, {"available_tools": {"stone_hammer": 1}})
	_check(not bool(pooled_tool_result.get("eligible", true)), "another Meeple tool pool cannot satisfy an individual crafting requirement", failures)
	_check(int(profile.inventory.get("stone_hammer", 0)) == 1, "tool eligibility checks do not consume the required tool", failures)

	var optional_recipe: CraftingRecipe = recipe.duplicate(true) as CraftingRecipe
	var optional_requirement: CraftingRequirement = RequirementScript.new()
	optional_requirement.requirement_id = "nearby_helper"
	optional_requirement.requirement_type = "custom"
	optional_requirement.required_value = true
	optional_requirement.mandatory = false
	optional_recipe.requirements.append(optional_requirement)
	var optional_result: Dictionary = evaluator.evaluate(profile, optional_recipe)
	_check(bool(optional_result.get("eligible", false)), "unsatisfied optional requirement does not block crafting", failures)
	_check(optional_result.get("warnings", []).size() == 1, "unsatisfied optional requirement is preserved as a warning", failures)

	var placement_recipe: CraftingRecipe = recipe.duplicate(true) as CraftingRecipe
	placement_recipe.placement_requirements = {"ground_type": "stable"}
	var placement_result: Dictionary = evaluator.evaluate(profile, placement_recipe, {"placement": {"ground_type": "soft"}})
	_check(_has_issue(placement_result, "placement_requirement_not_met"), "invalid placement produces a structured failure", failures)
	var valid_placement_result: Dictionary = evaluator.evaluate(profile, placement_recipe, {"placement": {"ground_type": "stable"}})
	_check(bool(valid_placement_result.get("eligible", false)), "matching placement condition permits crafting", failures)

	var invalid_context_result: Dictionary = evaluator.evaluate(profile, recipe, {"available_materials": "not a material dictionary"})
	_check(_has_issue(invalid_context_result, "invalid_material_pool"), "invalid material pool is rejected explicitly", failures)
	var missing_profile_result: Dictionary = evaluator.evaluate(null, recipe)
	_check(_has_issue(missing_profile_result, "profile_missing"), "missing individual profile is reported", failures)

	if failures.is_empty():
		print("CRAFTING ELIGIBILITY TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting eligibility test(s) failed." % failures.size())
		quit(1)


func _has_issue(result: Dictionary, code: String) -> bool:
	for issue in result.get("failures", []):
		if str(issue.get("code", "")) == code:
			return true
	return false


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
