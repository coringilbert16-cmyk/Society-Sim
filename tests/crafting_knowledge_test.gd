extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const KnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const RegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var registry: CraftingRecipeRegistry = RegistryScript.new()
	var load_result: Dictionary = registry.register_recipe_resources(["res://data/recipes/primitive_campfire.tres"])
	_check(bool(load_result.get("success", false)), "primitive campfire recipe loads for initial knowledge assignment", failures)
	var knowledge: CraftingKnowledge = KnowledgeScript.new()
	var first: CharacterProfile = ProfileScript.new()
	first.character_id = "meeple_01"
	var second: CharacterProfile = ProfileScript.new()
	second.character_id = "meeple_02"
	var recipe: CraftingRecipe = registry.get_recipe("primitive_campfire")
	_check(recipe != null and recipe.initially_known_by_all, "campfire definition requests universal initial knowledge", failures)
	if recipe != null:
		_check(knowledge.grant_recipe(first, recipe.recipe_id, recipe.initial_knowledge_source), "first Meeple receives innate campfire knowledge", failures)
		_check(knowledge.grant_recipe(second, recipe.recipe_id, recipe.initial_knowledge_source), "second Meeple independently receives innate campfire knowledge", failures)
	_check(knowledge.has_recipe(first, "primitive_campfire"), "first Meeple knows the campfire recipe", failures)
	_check(knowledge.has_recipe(second, "primitive_campfire"), "second Meeple knows the campfire recipe", failures)
	_check(knowledge.grant_recipe(second, "second_recipe", "teaching", first.character_id), "second individual can acquire additional knowledge independently", failures)
	_check(not knowledge.has_recipe(first, "second_recipe"), "one Meeple learning a recipe does not grant it to another Meeple", failures)
	var record: Dictionary = knowledge.get_recipe_record(first, "primitive_campfire")
	_check(record.get("source", "") == "innate", "knowledge record preserves its innate acquisition source", failures)
	_check(int(record.get("learned_at_unix", 0)) > 0, "knowledge record stores an acquisition timestamp", failures)
	_check(not knowledge.grant_recipe(first, "primitive_campfire", "teaching"), "duplicate knowledge does not overwrite original provenance", failures)
	_check(knowledge.get_recipe_record(first, "primitive_campfire").get("source", "") == "innate", "original knowledge source remains intact", failures)
	_check(not knowledge.grant_recipe(first, "unknown_recipe", "invalid_source"), "invalid acquisition sources are rejected", failures)
	_check(knowledge.get_known_recipe_ids(first) == PackedStringArray(["primitive_campfire"]), "individual known recipe IDs are returned in stable sorted order", failures)
	var world: Node3D = load("res://scripts/world.gd").new()
	world.call("_setup_crafting")
	var spawned_profile: CharacterProfile = ProfileScript.new()
	spawned_profile.character_id = "spawned_meeple"
	world.call("initialize_meeple_crafting_knowledge", spawned_profile)
	var spawned_known_ids: PackedStringArray = spawned_profile.known_recipes.keys()
	_check(spawned_profile.known_recipes.has("primitive_campfire"), "world initialization grants innate campfire knowledge to each spawned Meeple profile", failures)
	world.free()
	var uninformed: CharacterProfile = ProfileScript.new()
	_check(not knowledge.has_recipe(uninformed, "primitive_campfire"), "new individual profiles do not inherit another Meeple's recipe knowledge", failures)
	if failures.is_empty():
		print("CRAFTING KNOWLEDGE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting knowledge test(s) failed." % failures.size())
		quit(1)


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
