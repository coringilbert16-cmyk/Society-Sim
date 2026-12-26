extends SceneTree

const RecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const RecipeScript = preload("res://scripts/crafting/crafting_recipe.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var registry: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var paths: Array[String] = ["res://data/recipes/primitive_campfire.tres"]
	var load_result: Dictionary = registry.register_recipe_resources(paths)
	_check(bool(load_result.get("success", false)), "primitive campfire recipe resource loads and registers", failures)
	_check(registry.get_recipe_count() == 1, "recipe registry contains one registered recipe", failures)
	_check(registry.has_recipe("primitive_campfire"), "recipe registry looks up recipes by stable ID", failures)

	var campfire: CraftingRecipe = registry.get_recipe("primitive_campfire")
	_check(campfire != null, "primitive campfire recipe is available", failures)
	if campfire != null:
		_check(campfire.get_ingredient_quantities() == {
			"sticks": 5,
			"plant_fiber": 3,
			"stones": 2
		}, "primitive campfire declares exactly 5 sticks, 3 fibers, and 2 stones", failures)
		_check(campfire.initially_known_by_all, "primitive campfire is marked as innate knowledge for all Meeples", failures)
		_check(campfire.initial_knowledge_source == "innate", "primitive campfire knowledge source is innate", failures)
		_check(campfire.participation_mode == "either", "primitive campfire supports solo and cooperative participation", failures)
		_check(campfire.output != null and campfire.output.output_type == "world_object", "primitive campfire produces a world object", failures)
		_check(campfire.output.output_id == "campfire", "primitive campfire output has its own stable object ID", failures)
		_check(campfire.output.configuration.get("initial_state", "") == "ignited", "initial campfire output is configured to ignite automatically", failures)
		_check(campfire.validate_definition().is_empty(), "primitive campfire recipe passes definition validation", failures)

	var duplicate_result: Dictionary = registry.register_recipe(campfire)
	_check(not bool(duplicate_result.get("success", false)), "registry rejects duplicate recipe IDs", failures)

	var invalid_recipe: CraftingRecipe = RecipeScript.new()
	var invalid_errors := invalid_recipe.validate_definition()
	_check(not invalid_errors.is_empty(), "recipe validation rejects incomplete definitions", failures)

	var invalid_resource_registry: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var invalid_paths: Array[String] = ["res://scripts/meeple.gd"]
	var invalid_load_result: Dictionary = invalid_resource_registry.register_recipe_resources(invalid_paths)
	_check(not bool(invalid_load_result.get("success", false)), "registry rejects resources that are not recipe definitions", failures)

	if failures.is_empty():
		print("CRAFTING ARCHITECTURE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting architecture test(s) failed." % failures.size())
		quit(1)


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
