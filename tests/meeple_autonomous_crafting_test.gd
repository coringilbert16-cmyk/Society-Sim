extends SceneTree

const WorldScript = preload("res://scripts/world.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const ControllerScript = preload("res://scripts/characters/meeple_crafting_behavior_controller.gd")


class FakeKnowledge:
	extends Node

	func attempt_pickup(profile: CharacterProfile, object: Node3D, maximum_items: int) -> int:
		var material_id := str(object.get_meta("resource_material_id", ""))
		if material_id.is_empty():
			return 0
		profile.inventory[material_id] = int(profile.inventory.get(material_id, 0)) + 1
		object.queue_free()
		return 1

	func observe_object(_profile: CharacterProfile, _object: Node3D) -> Dictionary:
		return {}

	func attempt_break(_profile: CharacterProfile, _object: Node3D, _strength: float) -> bool:
		return false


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
	var world: Node3D = WorldScript.new()
	root.add_child(world)
	world.call("_setup_crafting")
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	_check(registry != null and registry.call("get_recipe_count") == 10, "world registers the nine primitive recipes plus the campfire recipe", failures)

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "autonomous_crafter"
	world.call("initialize_meeple_crafting_knowledge", profile)
	_check(profile.known_recipes.size() == 10, "all registered primitive recipes are granted as innate knowledge", failures)

	var fake_meeple := FakeMeeple.new()
	fake_meeple.world = world
	fake_meeple.character_profile = profile
	fake_meeple.add_to_group("meeple")
	root.add_child(fake_meeple)

	var knowledge := FakeKnowledge.new()
	world.set("world_knowledge", knowledge)
	world.add_child(knowledge)

	var controller: Node = ControllerScript.new()
	fake_meeple.add_child(controller)
	controller.call("setup", fake_meeple, world, profile, CharacterState.new())

	var pickup := Node3D.new()
	pickup.set_meta("resource_material_id", "sticks")
	pickup.add_to_group("resource_pickup")
	pickup.global_position = Vector3(1.0, 0.0, 0.0)
	world.add_child(pickup)
	var gather_plan: Dictionary = controller.call("evaluate_next_action")
	_check(gather_plan.get("action", "") == "gather" and gather_plan.get("material_id", "") == "sticks", "planner identifies missing raw ingredients and chooses a matching resource", failures)
	controller.call("update", 2.0)
	_check(int(profile.inventory.get("sticks", 0)) == 1, "Meeple autonomously collects a nearby loose ingredient", failures)

	profile.inventory["plant_fiber"] = 3
	var craft_plan: Dictionary = controller.call("evaluate_next_action")
	_check(craft_plan.get("action", "") == "craft" and craft_plan.get("recipe_id", "") == "torch", "planner selects a known recipe once its ingredients are available", failures)
	controller.call("update", 2.0)
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	var active_job: CraftingJob = manager.call("get_job", fake_meeple.active_crafting_job_id) as CraftingJob
	_check(active_job != null and active_job.recipe_id == "torch" and active_job.state == "in_progress", "Meeple autonomously starts a real world-owned crafting job", failures)
	if active_job != null:
		manager.call("advance_all", 30.0)
	_check(active_job != null and active_job.state == "completed", "autonomous crafting job completes through the shared job manager", failures)
	_check(int(profile.inventory.get("torch", 0)) == 1, "completed autonomous crafting delivers the crafted item into inventory", failures)
	_check(profile.inventory_item_metadata.has("torch"), "crafted output retains its authored visual metadata for hand presentation", failures)

	var dependency_pool := {"stone": 1, "sticks": 1, "plant_fiber": 5}
	var rope_plan: Dictionary = controller.call("_resolve_recipe", "stone_hammer", 1, dependency_pool, 0)
	_check(rope_plan.get("action", "") == "craft" and rope_plan.get("recipe_id", "") == "rope", "planner resolves a missing rope ingredient through its prerequisite recipe", failures)
	var tool_pool := {"stone": 1, "sticks": 1, "rope": 1}
	var hammer_plan: Dictionary = controller.call("_resolve_recipe", "stone_knife", 1, tool_pool, 0)
	_check(hammer_plan.get("action", "") == "craft" and hammer_plan.get("recipe_id", "") == "stone_hammer", "planner resolves non-consumable tool requirements through their crafting recipe", failures)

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
