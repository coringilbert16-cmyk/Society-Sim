class_name CraftingRecipeRegistry
extends RefCounted

## Runtime catalogue of validated recipe definitions.
## This registry does not grant knowledge or execute recipes.

var _recipes: Dictionary = {}


func register_recipe(recipe: CraftingRecipe) -> Dictionary:
	if recipe == null:
		return {"success": false, "errors": PackedStringArray(["Recipe is null."])}
	var errors := recipe.validate_definition()
	if not errors.is_empty():
		return {"success": false, "errors": errors}
	if _recipes.has(recipe.recipe_id):
		return {
			"success": false,
			"errors": PackedStringArray(["Recipe ID '%s' is already registered." % recipe.recipe_id])
		}
	_recipes[recipe.recipe_id] = recipe
	return {"success": true, "errors": PackedStringArray()}


func register_recipe_resources(resource_paths: Array[String]) -> Dictionary:
	var registered: Array[String] = []
	var errors := PackedStringArray()
	for path in resource_paths:
		var resource := load(path)
		if not resource is CraftingRecipe:
			errors.append("Resource '%s' is not a CraftingRecipe." % path)
			continue
		var result := register_recipe(resource as CraftingRecipe)
		if bool(result.get("success", false)):
			registered.append((resource as CraftingRecipe).recipe_id)
		else:
			for error in result.get("errors", PackedStringArray()):
				errors.append("%s: %s" % [path, str(error)])
	return {"success": errors.is_empty(), "registered": registered, "errors": errors}


func get_recipe(recipe_id: String) -> CraftingRecipe:
	return _recipes.get(recipe_id) as CraftingRecipe


func has_recipe(recipe_id: String) -> bool:
	return _recipes.has(recipe_id)


func get_recipe_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for recipe_id in _recipes.keys():
		ids.append(str(recipe_id))
	ids.sort()
	return ids


func get_recipe_count() -> int:
	return _recipes.size()


func clear() -> void:
	_recipes.clear()
