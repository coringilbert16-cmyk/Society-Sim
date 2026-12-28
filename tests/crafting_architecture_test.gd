extends SceneTree

const RecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const RecipeScript = preload("res://scripts/crafting/crafting_recipe.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var registry: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var paths: Array[String] = [
		"res://data/recipes/primitive_campfire.tres",
		"res://data/recipes/rope.tres",
		"res://data/recipes/stone_hammer.tres",
		"res://data/recipes/stone_knife.tres",
		"res://data/recipes/stone_axe.tres",
		"res://data/recipes/stone_spear.tres",
		"res://data/recipes/torch.tres",
		"res://data/recipes/woven_basket.tres",
		"res://data/recipes/sleeping_pad.tres",
		"res://data/recipes/lean_to.tres"
	]
	var load_result: Dictionary = registry.register_recipe_resources(paths)
	_check(bool(load_result.get("success", false)), "campfire and all nine primitive crafting recipes load and register", failures)
	_check(registry.get_recipe_count() == 10, "recipe registry contains the campfire and nine primitive recipes", failures)
	_check(registry.has_recipe("primitive_campfire"), "recipe registry looks up recipes by stable ID", failures)

	var campfire: CraftingRecipe = registry.get_recipe("primitive_campfire")
	_check(campfire != null, "primitive campfire recipe is available", failures)
	if campfire != null:
		_check(campfire.get_ingredient_quantities() == {
			"sticks": 5,
			"plant_fiber": 3,
			"stone": 2
		}, "primitive campfire declares exactly 5 sticks, 3 fibers, and 2 stones", failures)
		_check(campfire.initially_known_by_all, "primitive campfire is marked as innate knowledge for all Meeples", failures)
		_check(campfire.initial_knowledge_source == "innate", "primitive campfire knowledge source is innate", failures)
		_check(campfire.participation_mode == "solo", "primitive campfire is individual crafting", failures)
		_check(campfire.output != null and campfire.output.output_type == "world_object", "primitive campfire produces a world object", failures)
		_check(campfire.output.output_id == "campfire", "primitive campfire output has its own stable object ID", failures)
		_check(campfire.output.category == "fire", "primitive campfire retains its fire category", failures)
		_check(campfire.output.configuration.get("initial_state", "") == "ignited", "initial campfire output is configured to ignite automatically", failures)
		_check(campfire.validate_definition().is_empty(), "primitive campfire recipe passes definition validation", failures)

	var expected := {
		"stone_hammer": {"ingredients": {"stone": 1, "sticks": 1, "rope": 1}, "tools": [], "method": "binding", "category": "tool", "output_type": "inventory_item", "output_id": "stone_hammer"},
		"rope": {"ingredients": {"plant_fiber": 5}, "tools": [], "method": "weaving", "category": "tool", "output_type": "inventory_item", "output_id": "rope"},
		"stone_knife": {"ingredients": {"stone": 1, "sticks": 1, "rope": 1}, "tools": ["stone_hammer"], "method": "stone_shaping_binding", "category": "tool", "output_type": "inventory_item", "output_id": "stone_knife"},
		"stone_axe": {"ingredients": {"stone": 1, "sticks": 1, "rope": 2}, "tools": ["stone_hammer"], "method": "stone_shaping_binding", "category": "tool", "output_type": "inventory_item", "output_id": "stone_axe"},
		"stone_spear": {"ingredients": {"stone": 1, "sticks": 1, "rope": 1}, "tools": ["stone_hammer"], "method": "stone_shaping_binding", "category": "weapon", "output_type": "inventory_item", "output_id": "stone_spear"},
		"torch": {"ingredients": {"sticks": 1, "plant_fiber": 3}, "tools": [], "method": "wrapping_ignition", "category": "lighting", "output_type": "inventory_item", "output_id": "torch"},
		"woven_basket": {"ingredients": {"plant_fiber": 12, "sticks": 4}, "tools": [], "method": "weaving_binding", "category": "tool", "output_type": "inventory_item", "output_id": "woven_basket"},
		"sleeping_pad": {"ingredients": {"plant_fiber": 20, "sticks": 4, "rope": 2}, "tools": ["stone_knife"], "method": "weaving", "category": "furniture", "output_type": "inventory_item", "output_id": "sleeping_pad"},
		"lean_to": {"ingredients": {"sticks": 25, "plant_fiber": 40, "rope": 5, "sleeping_pad": 1}, "tools": ["stone_axe", "stone_hammer"], "method": "building_binding_weaving", "category": "shelter", "output_type": "world_object", "output_id": "lean_to"}
	}
	for recipe_id in expected:
		var recipe: CraftingRecipe = registry.get_recipe(recipe_id)
		_check(recipe != null, "%s recipe is registered" % recipe_id, failures)
		if recipe == null:
			continue
		var spec: Dictionary = expected[recipe_id]
		_check(recipe.get_ingredient_quantities() == spec["ingredients"], "%s has the approved ingredient quantities" % recipe_id, failures)
		_check(recipe.method_id == spec["method"], "%s uses its approved crafting method" % recipe_id, failures)
		_check(recipe.required_knowledge_id == recipe_id, "%s has individual recipe knowledge" % recipe_id, failures)
		_check(recipe.initially_known_by_all, "%s is granted as innate knowledge" % recipe_id, failures)
		_check(recipe.initial_knowledge_source == "innate", "%s uses innate recipe knowledge provenance" % recipe_id, failures)
		_check(recipe.output != null and recipe.output.output_type == spec["output_type"], "%s uses the correct output destination" % recipe_id, failures)
		if recipe.output != null:
			_check(recipe.output.output_id == spec["output_id"], "%s has the correct output ID" % recipe_id, failures)
			_check(recipe.output.category == spec["category"], "%s has the correct item category" % recipe_id, failures)
		var expected_model_paths := {
			"stone_hammer": "res://blender/stone_hammer.glb",
			"stone_axe": "res://blender/stone_axe.glb",
			"stone_spear": "res://blender/stone_spear.glb",
			"rope": "res://blender/rope_bundle.glb",
			"stone_knife": "res://blender/stone_cleaver.glb",
			"torch": "res://blender/torch.glb",
			"woven_basket": "res://blender/woven_basket.glb",
			"sleeping_pad": "res://blender/sleeping_pad.glb",
			"lean_to": "res://blender/lean_to_shelter.glb"
		}
		if expected_model_paths.has(recipe_id):
			_check(recipe.output.configuration.get("model_path", "") == expected_model_paths[recipe_id], "%s references its authored GLB model" % recipe_id, failures)
		var actual_tools: Array[String] = []
		for requirement in recipe.requirements:
			if requirement != null and requirement.requirement_type == "tool":
				actual_tools.append(requirement.requirement_id)
		actual_tools.sort()
		var expected_tools: Array = spec["tools"]
		expected_tools.sort()
		_check(actual_tools == expected_tools, "%s has exactly the approved non-consumable tool requirements" % recipe_id, failures)
		_check(recipe.validate_definition().is_empty(), "%s passes recipe validation" % recipe_id, failures)

	var lean_to: CraftingRecipe = registry.get_recipe("lean_to")
	_check(lean_to != null and lean_to.participation_mode == "cooperative", "lean-to explicitly permits cooperative building work", failures)
	for recipe_id in ["rope", "sleeping_pad", "stone_axe", "stone_hammer", "stone_knife", "stone_spear", "torch", "woven_basket"]:
		var individual_recipe: CraftingRecipe = registry.get_recipe(recipe_id)
		_check(individual_recipe != null and individual_recipe.participation_mode == "solo", "%s is individual crafting" % recipe_id, failures)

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
