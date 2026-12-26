extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const RecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const KnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const EvaluatorScript = preload("res://scripts/crafting/crafting_eligibility_evaluator.gd")
const MethodRegistryScript = preload("res://scripts/crafting/crafting_method_registry.gd")
const OutputRegistryScript = preload("res://scripts/crafting/crafting_output_handler_registry.gd")
const InventoryHandlerScript = preload("res://scripts/crafting/crafting_inventory_output_handler.gd")
const JobManagerScript = preload("res://scripts/crafting/crafting_job_manager.gd")
const CustomMethodScript = preload("res://tests/test_custom_crafting_method.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var recipes: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var loaded: Dictionary = recipes.register_recipe_resources(["res://data/recipes/primitive_campfire.tres"])
	_check(bool(loaded.get("success", false)), "base recipe loads before adding an extension recipe", failures)
	var custom_recipe: CraftingRecipe = recipes.get_recipe("primitive_campfire").duplicate(true) as CraftingRecipe
	custom_recipe.recipe_id = "custom_precision_tool"
	custom_recipe.display_name = "Custom Precision Tool"
	custom_recipe.required_knowledge_id = custom_recipe.recipe_id
	custom_recipe.method_id = "custom_precision_assembly"
	custom_recipe.participation_mode = "solo"
	custom_recipe.output.output_type = "inventory_item"
	custom_recipe.output.output_id = "precision_tool"
	custom_recipe.output.quantity = 1
	_check(bool(recipes.register_recipe(custom_recipe).get("success", false)), "new recipe registers without modifying the executor", failures)

	var methods: CraftingMethodRegistry = MethodRegistryScript.new()
	_check(bool(methods.register_method(CustomMethodScript.new()).get("success", false)), "new method registers through its own module", failures)
	var outputs: CraftingOutputHandlerRegistry = OutputRegistryScript.new()
	outputs.register_handler(InventoryHandlerScript.new())
	var manager: CraftingJobManager = JobManagerScript.new()
	manager.configure(recipes, EvaluatorScript.new(), methods, outputs)

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "extensible_crafter"
	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stones": 2}
	KnowledgeScript.new().grant_recipe(profile, custom_recipe.recipe_id, "teaching", "crafting_teacher")
	var started: Dictionary = manager.start_job(profile, custom_recipe)
	_check(bool(started.get("success", false)), "executor starts a recipe using the new method ID", failures)
	var job: CraftingJob = started.get("job") as CraftingJob
	var completed: Dictionary = manager.advance_job(job.job_id, 5.0)
	_check(bool(completed.get("success", false)) and bool(completed.get("completed", false)), "custom method work rate completes the job without executor changes", failures)
	_check(profile.inventory.get("precision_tool", 0) == 1, "custom recipe routes its output through the registered inventory handler", failures)
	_check(profile.inventory.get("sticks", 0) == 0 and profile.inventory.get("plant_fiber", 0) == 0 and profile.inventory.get("stones", 0) == 0, "custom recipe uses standard shared ingredient accounting", failures)

	if failures.is_empty():
		print("CRAFTING EXTENSIBILITY TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting extensibility test(s) failed." % failures.size())


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
