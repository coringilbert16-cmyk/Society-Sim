extends Node3D

const RecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const KnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const EvaluatorScript = preload("res://scripts/crafting/crafting_eligibility_evaluator.gd")
const MethodRegistryScript = preload("res://scripts/crafting/crafting_method_registry.gd")
const TimedMethodScript = preload("res://scripts/crafting/basic_timed_crafting_method.gd")
const JobManagerScript = preload("res://scripts/crafting/crafting_job_manager.gd")
const OutputRegistryScript = preload("res://scripts/crafting/crafting_output_handler_registry.gd")
const InventoryHandlerScript = preload("res://scripts/crafting/crafting_inventory_output_handler.gd")
const WorldObjectHandlerScript = preload("res://scripts/crafting/crafting_world_object_output_handler.gd")
const StateStoreScript = preload("res://scripts/world_state_store.gd")
const CraftingWorldObjectScript = preload("res://scripts/crafting/crafting_world_object.gd")

var crafting_recipe_registry: RefCounted
var crafting_knowledge: RefCounted
var crafting_job_manager: RefCounted
var world_state_store: Node


func configure() -> void:
	world_state_store = StateStoreScript.new()
	add_child(world_state_store)
	crafting_recipe_registry = RecipeRegistryScript.new()
	var recipe_paths: Array[String] = ["res://data/recipes/primitive_campfire.tres"]
	crafting_recipe_registry.call("register_recipe_resources", recipe_paths)
	crafting_knowledge = KnowledgeScript.new()
	var methods: RefCounted = MethodRegistryScript.new()
	methods.call("register_method", TimedMethodScript.new())
	var outputs: RefCounted = OutputRegistryScript.new()
	outputs.call("register_handler", InventoryHandlerScript.new())
	outputs.call("register_handler", WorldObjectHandlerScript.new())
	crafting_job_manager = JobManagerScript.new()
	crafting_job_manager.call("configure", crafting_recipe_registry, EvaluatorScript.new(), methods, outputs, self)


func initialize_meeple_crafting_knowledge(profile: CharacterProfile) -> void:
	if profile == null:
		return
	var recipe_ids: PackedStringArray = crafting_recipe_registry.call("get_recipe_ids")
	for recipe_id in recipe_ids:
		var recipe: CraftingRecipe = crafting_recipe_registry.call("get_recipe", recipe_id) as CraftingRecipe
		if recipe != null and recipe.initially_known_by_all:
			crafting_knowledge.call("grant_recipe", profile, recipe.recipe_id, recipe.initial_knowledge_source)


func request_crafting_job(profile: CharacterProfile, recipe_id: String, context: Dictionary = {}) -> Dictionary:
	var recipe: CraftingRecipe = crafting_recipe_registry.call("get_recipe", recipe_id) as CraftingRecipe
	if recipe == null:
		return {"success": false, "error": "Unknown recipe."}
	var job_context := context.duplicate(true)
	var placement: Dictionary = job_context.get("placement", {})
	if not placement.has("position"):
		placement["position"] = _get_profile_world_position(profile)
	job_context["placement"] = placement
	return crafting_job_manager.call("start_job", profile, recipe, job_context)


func _get_profile_world_position(profile: CharacterProfile) -> Vector3:
	for candidate in get_tree().get_nodes_in_group("meeple"):
		if candidate.get("character_profile") == profile and candidate is Node3D:
			return (candidate as Node3D).global_position
	return Vector3.ZERO


func create_persistent_crafting_world_object(output_id: String, position: Vector3, configuration: Dictionary = {}) -> String:
	var record: Dictionary = world_state_store.call("create_persistent_world_object", output_id, position, configuration)
	if record.is_empty():
		return ""
	var object := Node3D.new()
	object.set_script(CraftingWorldObjectScript)
	object.call("setup_from_record", record)
	add_child(object)
	return str(record.get("id", ""))
