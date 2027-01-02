extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const ControllerScript = preload("res://scripts/characters/meeple_crafting_behavior_controller.gd")
class FakeWorld:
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

	var crafting_recipe_registry: RefCounted
	var crafting_knowledge: RefCounted
	var crafting_job_manager: RefCounted
	var world_knowledge: Node

	func configure() -> void:
		crafting_recipe_registry = RecipeRegistryScript.new()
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
		crafting_recipe_registry.call("register_recipe_resources", paths)
		crafting_knowledge = KnowledgeScript.new()
		var methods: RefCounted = MethodRegistryScript.new()
		for method_id in ["fire_making", "binding", "weaving", "stone_shaping_binding", "wrapping_ignition", "weaving_binding", "building_binding_weaving"]:
			var method: BasicTimedCraftingMethod = TimedMethodScript.new()
			method.method_id = method_id
			methods.call("register_method", method)
		var outputs: RefCounted = OutputRegistryScript.new()
		outputs.call("register_handler", InventoryHandlerScript.new())
		outputs.call("register_handler", WorldObjectHandlerScript.new())
		crafting_job_manager = JobManagerScript.new()
		crafting_job_manager.call("configure", crafting_recipe_registry, EvaluatorScript.new(), methods, outputs, self)

	func initialize_meeple_crafting_knowledge(profile: CharacterProfile) -> void:
		for recipe_id in crafting_recipe_registry.call("get_recipe_ids"):
			var recipe: CraftingRecipe = crafting_recipe_registry.call("get_recipe", str(recipe_id)) as CraftingRecipe
			if recipe != null and recipe.initially_known_by_all:
				crafting_knowledge.call("grant_recipe", profile, recipe.recipe_id, recipe.initial_knowledge_source)

	func request_crafting_job(profile: CharacterProfile, recipe_id: String, context: Dictionary = {}) -> Dictionary:
		var recipe: CraftingRecipe = crafting_recipe_registry.call("get_recipe", recipe_id) as CraftingRecipe
		if recipe == null:
			return {"success": false, "error": "Unknown recipe."}
		return crafting_job_manager.call("start_job", profile, recipe, context)


class FakeKnowledge:
	extends Node

	var world: Node3D
	var break_attempts := 0

	func attempt_pickup(profile: CharacterProfile, object: Node3D, _maximum_items: int) -> int:
		var material_id := str(object.get_meta("resource_material_id", ""))
		if material_id.is_empty():
			return 0
		profile.inventory[material_id] = int(profile.inventory.get(material_id, 0)) + 1
		object.queue_free()
		return 1

	func observe_object(_profile: CharacterProfile, _object: Node3D) -> Dictionary:
		return {}

	func attempt_break(_profile: CharacterProfile, object: Node3D, _strength: float) -> bool:
		break_attempts += 1
		if bool(object.get_meta("cannot_break", false)):
			return false
		var yields: Dictionary = object.get_meta("break_yields", {})
		if world == null or yields.is_empty():
			return false
		for material_id in yields:
			for index in range(int(yields[material_id])):
				var pickup := Node3D.new()
				pickup.set_meta("resource_material_id", str(material_id))
				pickup.add_to_group("resource_pickup")
				world.add_child(pickup)
				pickup.global_position = object.global_position + Vector3(float(index) * 0.1, 0.0, 0.0)
		object.queue_free()
		return true


class FakeMeeple:
	extends Node3D

	var world: Node3D
	var character_profile: CharacterProfile
	var active_crafting_job_id := ""
	var wander_target := Vector3.ZERO
	var wander_clock := 0.0
	var movement_enabled := true
	var last_activity := ""

	func request_crafting_job(recipe_id: String, context: Dictionary = {}) -> Dictionary:
		return world.call("request_crafting_job", character_profile, recipe_id, context)

	func stop_moving() -> void:
		movement_enabled = false

	func resume_moving() -> void:
		movement_enabled = true

	func set_movement_enabled(enabled: bool) -> void:
		movement_enabled = enabled

	func play_action_animation(_action: String) -> void:
		pass

	func refresh_held_item() -> void:
		pass

	func _get_physical_strength() -> float:
		return 1.0

	func _record_activity(activity: String) -> void:
		last_activity = activity


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var initial_state := CharacterState.new()
	_check(is_equal_approx(initial_state.hunger, 50.0), "new Meeple state starts at 50 hunger", failures)
	var world := FakeWorld.new()
	root.add_child(world)
	world.configure()
	_check(world.crafting_recipe_registry.call("get_recipe_count") == 10, "world registers the nine primitive recipes plus the campfire recipe", failures)

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "autonomous_crafter"
	world.initialize_meeple_crafting_knowledge(profile)
	_check(profile.known_recipes.size() == 10, "all registered primitive recipes are granted as innate knowledge", failures)

	var fake_meeple := FakeMeeple.new()
	fake_meeple.world = world
	fake_meeple.character_profile = profile
	fake_meeple.add_to_group("meeple")
	world.add_child(fake_meeple)

	var knowledge := FakeKnowledge.new()
	knowledge.world = world
	world.world_knowledge = knowledge
	world.add_child(knowledge)

	var controller: Node = ControllerScript.new()
	fake_meeple.add_child(controller)
	controller.call("setup", fake_meeple, world, profile, CharacterState.new())

	var second_profile: CharacterProfile = ProfileScript.new()
	second_profile.character_id = "autonomous_crafter_second"
	var second_meeple := FakeMeeple.new()
	second_meeple.world = world
	second_meeple.character_profile = second_profile
	second_meeple.add_to_group("meeple")
	world.add_child(second_meeple)
	var second_controller: Node = ControllerScript.new()
	second_meeple.add_child(second_controller)
	second_controller.call("setup", second_meeple, world, second_profile, CharacterState.new())
	var schedules_differ := (
		not is_equal_approx(float(controller.get("decision_interval_seconds")), float(second_controller.get("decision_interval_seconds")))
		or not is_equal_approx(float(controller.get("decision_clock")), float(second_controller.get("decision_clock")))
	)
	_check(schedules_differ, "autonomous crafting decisions use independently staggered per-Meeple schedules", failures)
	_check(
		float(controller.get("decision_clock")) >= 0.0
		and float(controller.get("decision_clock")) <= float(controller.get("decision_interval_seconds")),
		"crafting decision phase begins within its individual interval",
		failures
	)

	var resource_bush := Node3D.new()
	resource_bush.set_meta("object_type_id", "berry_bush")
	resource_bush.set_meta("break_yields", {"sticks": 3, "plant_fiber": 5})
	resource_bush.add_to_group("perceivable")
	resource_bush.position = Vector3(1.0, 0.0, 0.0)
	world.add_child(resource_bush)
	var gather_plan: Dictionary = controller.call("evaluate_next_action")
	_check(gather_plan.get("action", "") == "gather" and gather_plan.get("material_id", "") == "sticks", "planner identifies missing raw ingredients and chooses a matching resource", failures)
	controller.call("update", 2.0)
	_check(resource_bush.is_queued_for_deletion(), "Meeple autonomously breaks an environmental source for raw materials", failures)
	_check(world.get_tree().get_nodes_in_group("resource_pickup").size() >= 3, "breaking the source releases loose ingredient pickups", failures)
	controller.call("update", 2.0)
	_check(int(profile.inventory.get("sticks", 0)) == 1, "Meeple autonomously collects a released loose ingredient", failures)

	profile.inventory["plant_fiber"] = 3
	var craft_plan: Dictionary = controller.call("evaluate_next_action")
	_check(craft_plan.get("action", "") == "craft" and craft_plan.get("recipe_id", "") == "torch", "planner selects a known recipe once its ingredients are available", failures)
	controller.call("update", 2.0)
	var manager: RefCounted = world.crafting_job_manager
	var active_job: CraftingJob = manager.call("get_job", fake_meeple.active_crafting_job_id) as CraftingJob
	_check(active_job != null and active_job.recipe_id == "torch" and active_job.state == "in_progress", "Meeple autonomously starts a real world-owned crafting job", failures)
	if active_job != null:
		manager.call("advance_all", 30.0)
	_check(active_job != null and active_job.state == "completed", "autonomous crafting job completes through the shared job manager", failures)
	_check(int(profile.inventory.get("torch", 0)) == 1, "completed autonomous crafting delivers the crafted item into inventory", failures)
	_check(profile.inventory_item_metadata.has("torch"), "crafted output retains its authored visual metadata for hand presentation", failures)
	_check(profile.last_crafted_item_id == "torch", "crafted output is marked as the preferred item for visible hand presentation", failures)

	# A personal stock target of two repeats a one-unit crafting job.
	profile.inventory["sticks"] = 1
	profile.inventory["plant_fiber"] = 3
	var repeat_plan: Dictionary = controller.call("evaluate_next_action")
	_check(repeat_plan.get("action", "") == "craft" and repeat_plan.get("recipe_id", "") == "torch", "autonomous planner crafts a second copy when one torch is already owned", failures)
	controller.call("_start_crafting", "torch")
	var second_job: CraftingJob = manager.call("get_job", fake_meeple.active_crafting_job_id) as CraftingJob
	_check(second_job != null and second_job.recipe_id == "torch", "second copy is a separate one-at-a-time crafting job", failures)
	if second_job != null:
		manager.call("advance_all", 30.0)
	_check(int(profile.inventory.get("torch", 0)) == 2, "second completed crafting action stacks another copy in the same inventory slot", failures)

	for pickup in world.get_tree().get_nodes_in_group("resource_pickup"):
		pickup.queue_free()
	await process_frame
	var failed_source := Node3D.new()
	failed_source.set_meta("object_type_id", "berry_bush")
	failed_source.set_meta("break_yields", {"sticks": 3})
	failed_source.set_meta("cannot_break", true)
	failed_source.add_to_group("perceivable")
	world.add_child(failed_source)
	knowledge.break_attempts = 0
	controller.call("_pursue_material", "sticks")
	controller.call("_pursue_material", "sticks")
	_check(knowledge.break_attempts == 1, "a failed source interaction is not retried while its conditions remain unchanged", failures)
	_check(bool(controller.get("intentionally_idle")), "Meeple enters intentional idle when no eligible source remains", failures)

	var dependency_pool := {"stone": 1, "sticks": 1, "plant_fiber": 5}
	var rope_plan: Dictionary = controller.call("_resolve_recipe", "stone_hammer", 1, dependency_pool, 0)
	_check(rope_plan.get("action", "") == "craft" and rope_plan.get("recipe_id", "") == "rope", "planner resolves a missing rope ingredient through its prerequisite recipe", failures)
	var tool_pool := {"stone": 1, "sticks": 1, "rope": 1}
	var hammer_plan: Dictionary = controller.call("_resolve_recipe", "stone_knife", 1, tool_pool, 0)
	_check(hammer_plan.get("action", "") == "craft" and hammer_plan.get("recipe_id", "") == "stone_hammer", "planner resolves non-consumable tool requirements through their crafting recipe", failures)
	var shared_tool_pool := {"stone": 1, "sticks": 1, "rope": 1, "stone_hammer": 1}
	var shared_tool_plan: Dictionary = controller.call("_resolve_recipe", "stone_knife", 1, shared_tool_pool, 0)
	_check(shared_tool_plan.get("action", "") == "craft" and shared_tool_plan.get("recipe_id", "") == "stone_knife", "planner uses only its individual inventory for tool checks", failures)

	# A requested quantity larger than the current stack must remain craftable.
	var multiple_rope_inventory := {"rope": 1, "plant_fiber": 5}
	var second_rope_plan: Dictionary = controller.call("_resolve_recipe", "rope", 2, multiple_rope_inventory, 0)
	_check(
		second_rope_plan.get("action", "") == "craft" and second_rope_plan.get("recipe_id", "") == "rope",
		"recipe dependency resolver continues crafting until the requested inventory quantity is met",
		failures
	)
	multiple_rope_inventory["rope"] = 2
	var satisfied_rope_plan: Dictionary = controller.call("_resolve_recipe", "rope", 2, multiple_rope_inventory, 0)
	_check(satisfied_rope_plan.get("action", "") == "complete", "quantity-aware inventory goal completes only after the requested stack size is reached", failures)

	var sleeping_pad_materials := {
		"plant_fiber": 20,
		"sticks": 4,
		"rope": 1,
		"stone_knife": 1
	}
	var second_rope_dependency: Dictionary = controller.call("_resolve_recipe", "sleeping_pad", 1, sleeping_pad_materials, 0)
	_check(
		second_rope_dependency.get("action", "") == "craft" and second_rope_dependency.get("recipe_id", "") == "rope",
		"sleeping pad planner crafts the second rope instead of treating one rope as satisfying the two-rope requirement",
		failures
	)

	var lean_to_recipe: CraftingRecipe = world.crafting_recipe_registry.call("get_recipe", "lean_to") as CraftingRecipe
	var first_lean_to := Node3D.new()
	first_lean_to.set_meta("crafting_output_id", "lean_to")
	first_lean_to.add_to_group("crafting_world_object")
	world.add_child(first_lean_to)
	_check(
		not controller.call("_output_already_exists", lean_to_recipe, {}, 2),
		"one existing world structure does not satisfy a multi-structure target",
		failures
	)
	var second_lean_to := Node3D.new()
	second_lean_to.set_meta("crafting_output_id", "lean_to")
	second_lean_to.add_to_group("crafting_world_object")
	world.add_child(second_lean_to)
	_check(
		controller.call("_output_already_exists", lean_to_recipe, {}, 2),
		"world structure target completes when the requested number exists",
		failures
	)

	# Nearby Meeples can pass surplus craftable items without losing their last copy.
	var sharing_controller: Node = load("res://scripts/characters/meeple_language_controller.gd").new()
	fake_meeple.add_child(sharing_controller)
	sharing_controller.call("setup", fake_meeple, profile)
	var recipient_profile: CharacterProfile = ProfileScript.new()
	recipient_profile.character_id = "item_recipient"
	profile.inventory["rope"] = 2
	profile.inventory_item_metadata["rope"] = {"model_path": "res://blender/rope_bundle.glb"}
	_check(bool(sharing_controller.call("transfer_craftable_item_to", recipient_profile, "rope")), "Meeple can pass one surplus craftable item to another Meeple", failures)
	_check(int(profile.inventory.get("rope", 0)) == 1 and int(recipient_profile.inventory.get("rope", 0)) == 1, "item transfer preserves one copy with the giver and adds one to the recipient", failures)
	_check(recipient_profile.inventory_item_metadata.has("rope"), "transferred item retains its visual metadata", failures)
	_check(not bool(sharing_controller.call("transfer_craftable_item_to", recipient_profile, "rope")), "Meeple does not transfer another copy when recipient already owns one", failures)
	profile.inventory["stone_knife"] = 1
	_check(bool(sharing_controller.call("transfer_craftable_item_to", recipient_profile, "stone_knife")), "Meeple can give away the last copy of a craftable item", failures)
	_check(int(profile.inventory.get("stone_knife", 0)) == 0 and int(recipient_profile.inventory.get("stone_knife", 0)) == 1, "giving away the last copy removes it from the giver and adds it to the recipient", failures)
	sharing_controller.queue_free()

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("MEEPLE_AUTONOMOUS_CRAFTING_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
