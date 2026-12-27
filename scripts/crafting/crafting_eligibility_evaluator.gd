class_name CraftingEligibilityEvaluator
extends RefCounted

## Read-only checks for whether one individual/group can begin a recipe.
## This service never reserves, consumes, or moves resources.


func evaluate(
	profile: CharacterProfile,
	recipe: CraftingRecipe,
	context: Dictionary = {}
) -> Dictionary:
	var failures: Array[Dictionary] = []
	var warnings: Array[Dictionary] = []
	var missing_ingredients: Dictionary = {}
	var available_ingredients: Dictionary = {}
	if profile == null:
		_add_issue(failures, "profile_missing", "profile", "", "No individual profile was supplied.", true)
	if recipe == null:
		_add_issue(failures, "recipe_missing", "recipe", "", "No recipe definition was supplied.", true)
		return _result("", failures, warnings, missing_ingredients, available_ingredients, 0)

	var recipe_id := recipe.recipe_id
	for validation_error in recipe.validate_definition():
		_add_issue(failures, "invalid_recipe", "recipe", recipe_id, str(validation_error), true)
	if profile == null:
		return _result(recipe_id, failures, warnings, missing_ingredients, available_ingredients, 0)

	if not recipe.required_knowledge_id.strip_edges().is_empty():
		if not profile.known_recipes.has(recipe.required_knowledge_id):
			_add_issue(
				failures, "recipe_not_known", "knowledge", recipe.required_knowledge_id,
				"This individual does not know the required recipe.", true
			)

	var material_pool: Variant = context.get("available_materials", profile.inventory)
	if not material_pool is Dictionary:
		_add_issue(failures, "invalid_material_pool", "ingredients", recipe_id, "Available materials must be supplied as a dictionary.", true)
		material_pool = {}
	for ingredient in recipe.ingredients:
		if ingredient == null:
			continue
		var material_id := ingredient.material_id
		var available := maxi(0, int(material_pool.get(material_id, 0)))
		available_ingredients[material_id] = available
		if available < ingredient.quantity:
			var missing := ingredient.quantity - available
			missing_ingredients[material_id] = missing
			_add_issue(
				failures, "missing_ingredient", "ingredient", material_id,
				"Requires %d %s; only %d available." % [ingredient.quantity, material_id, available], true,
				{"required": ingredient.quantity, "available": available, "missing": missing}
			)

	var participant_count := maxi(0, int(context.get("participant_count", 1)))
	match recipe.participation_mode:
		"solo":
			if participant_count != 1:
				_add_issue(failures, "participation_mismatch", "participation", recipe_id, "This recipe requires exactly one participant.", true, {"required_mode": "solo", "participant_count": participant_count})
		"cooperative":
			if participant_count < 2:
				_add_issue(failures, "participation_mismatch", "participation", recipe_id, "This recipe requires at least two participants.", true, {"required_mode": "cooperative", "participant_count": participant_count})
		"either":
			if participant_count < 1:
				_add_issue(failures, "participation_mismatch", "participation", recipe_id, "At least one participant is required.", true, {"required_mode": "either", "participant_count": participant_count})

	if context.has("supported_method_ids"):
		var supported_methods: Variant = context.get("supported_method_ids")
		if not supported_methods is Array and not supported_methods is PackedStringArray:
			_add_issue(failures, "invalid_method_catalogue", "method", recipe.method_id, "Supported method IDs must be an array.", true)
		elif not supported_methods.has(recipe.method_id):
			_add_issue(failures, "method_unavailable", "method", recipe.method_id, "No available crafting method can perform this recipe.", true)

	var requirement_values: Variant = context.get("requirement_values", {})
	if not requirement_values is Dictionary:
		requirement_values = {}
	for requirement in recipe.requirements:
		if requirement == null:
			continue
		var requirement_id := requirement.requirement_id
		if requirement.requirement_type == "tool":
			var available_tools: Variant = context.get("available_tools", profile.inventory)
			if not available_tools is Dictionary:
				_add_issue(failures, "invalid_tool_pool", "tool", requirement_id, "Available tools must be supplied as a dictionary.", true)
				continue
			var required_tool_quantity := 1
			if requirement.required_value is int or requirement.required_value is float:
				required_tool_quantity = maxi(1, int(requirement.required_value))
			var available_tool_quantity := maxi(0, int(available_tools.get(requirement_id, 0)))
			if available_tool_quantity < required_tool_quantity:
				_add_issue(
					failures, "missing_tool", "tool", requirement_id,
					"Requires an available %s; found %d." % [requirement_id.replace("_", " "), available_tool_quantity], true,
					{"required": required_tool_quantity, "available": available_tool_quantity}
				)
			continue
		if not requirement_values.has(requirement_id):
			_add_issue(
				failures if requirement.mandatory else warnings,
				"requirement_unavailable", requirement.requirement_type, requirement_id,
				"Required context value '%s' is unavailable." % requirement_id, requirement.mandatory
			)
			continue
		var actual_value: Variant = requirement_values[requirement_id]
		if not _meets_requirement(actual_value, requirement.required_value):
			_add_issue(
				failures if requirement.mandatory else warnings,
				"requirement_not_met", requirement.requirement_type, requirement_id,
				"Requirement '%s' is not satisfied." % requirement_id, requirement.mandatory,
				{"required": requirement.required_value, "available": actual_value}
			)

	if recipe.output == null:
		_add_issue(failures, "output_definition_missing", "output", recipe_id, "Recipe has no output definition.", true)
	elif context.has("supported_output_types"):
		var supported_outputs: Variant = context.get("supported_output_types")
		if not supported_outputs is Array and not supported_outputs is PackedStringArray:
			_add_issue(failures, "invalid_output_catalogue", "output", recipe.output.output_type, "Supported output types must be an array.", true)
		elif not supported_outputs.has(recipe.output.output_type):
			_add_issue(failures, "output_handler_unavailable", "output", recipe.output.output_type, "No output handler is available for this destination.", true)

	var placement_requirements: Dictionary = recipe.placement_requirements
	var placement: Variant = context.get("placement", {})
	if not placement is Dictionary:
		placement = {}
	for placement_key in placement_requirements:
		var expected: Variant = placement_requirements[placement_key]
		if not placement.has(placement_key) or not _meets_requirement(placement.get(placement_key), expected):
			_add_issue(
				failures, "placement_requirement_not_met", "placement", str(placement_key),
				"Required placement condition '%s' is not satisfied." % str(placement_key), true,
				{"required": expected, "available": placement.get(placement_key)}
			)

	return _result(recipe_id, failures, warnings, missing_ingredients, available_ingredients, participant_count)


func _meets_requirement(actual: Variant, expected: Variant) -> bool:
	if actual is int or actual is float:
		if expected is int or expected is float:
			return float(actual) >= float(expected)
	if actual is Array or actual is PackedStringArray:
		if expected is Array or expected is PackedStringArray:
			for expected_item in expected:
				if not actual.has(expected_item):
					return false
			return true
		return actual.has(expected)
	if actual is Dictionary and expected is Dictionary:
		for key in expected:
			if not actual.has(key) or actual[key] != expected[key]:
				return false
		return true
	return actual == expected


func _add_issue(
	issues: Array[Dictionary],
	code: String,
	category: String,
	issue_id: String,
	message: String,
	mandatory: bool,
	details: Dictionary = {}
) -> void:
	issues.append({
		"code": code,
		"category": category,
		"id": issue_id,
		"message": message,
		"mandatory": mandatory,
		"details": details.duplicate(true)
	})


func _result(
	recipe_id: String,
	failures: Array[Dictionary],
	warnings: Array[Dictionary],
	missing_ingredients: Dictionary,
	available_ingredients: Dictionary,
	participant_count: int
) -> Dictionary:
	return {
		"eligible": failures.is_empty(),
		"recipe_id": recipe_id,
		"failures": failures,
		"warnings": warnings,
		"missing_ingredients": missing_ingredients,
		"available_ingredients": available_ingredients,
		"participant_count": participant_count
	}
