extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const JobScript = preload("res://scripts/crafting/crafting_job.gd")
const OutputScript = preload("res://scripts/crafting/crafting_output_definition.gd")
const RegistryScript = preload("res://scripts/crafting/crafting_output_handler_registry.gd")
const InventoryHandlerScript = preload("res://scripts/crafting/crafting_inventory_output_handler.gd")
const WorldHandlerScript = preload("res://scripts/crafting/crafting_world_object_output_handler.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var registry: CraftingOutputHandlerRegistry = RegistryScript.new()
	var inventory_handler: CraftingInventoryOutputHandler = InventoryHandlerScript.new()
	var world_handler: CraftingWorldObjectOutputHandler = WorldHandlerScript.new()
	_check(bool(registry.register_handler(inventory_handler).get("success", false)), "inventory output handler registers independently", failures)
	_check(bool(registry.register_handler(world_handler).get("success", false)), "world-object output handler registers independently", failures)
	_check(not bool(registry.register_handler(InventoryHandlerScript.new()).get("success", true)), "output registry rejects duplicate destination handlers", failures)
	_check(registry.get_output_types() == PackedStringArray(["inventory_item", "world_object"]), "registered output destinations are returned in stable order", failures)

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "output_handler_meeple"
	profile.inventory = {"sticks": 2, "fiber_rope": 1}
	var job: CraftingJob = JobScript.new()
	job.job_id = "inventory_output_test"
	job.profile_id = profile.character_id
	var definition: CraftingOutputDefinition = OutputScript.new()
	definition.output_type = "inventory_item"
	definition.output_id = "fiber_rope"
	definition.quantity = 3
	var output_result: Dictionary = inventory_handler.handle_output(null, job, definition, {profile.character_id: profile})
	_check(bool(output_result.get("success", false)), "inventory output handler completes a portable output", failures)
	_check(int(profile.inventory.get("fiber_rope", 0)) == 4, "inventory output is added without overwriting existing quantity", failures)
	_check(output_result.get("destination", "") == "inventory", "inventory handler reports its destination", failures)

	var invalid_job: CraftingJob = JobScript.new()
	invalid_job.profile_id = "missing_profile"
	var failed_result: Dictionary = inventory_handler.handle_output(null, invalid_job, definition, {})
	_check(not bool(failed_result.get("success", true)), "inventory handler rejects a missing recipient profile", failures)
	_check(registry.get_handler("structure") == null, "unimplemented output categories remain explicit extension points", failures)
	var invalid_world_result: Dictionary = world_handler.handle_output(null, job, definition, {})
	_check(not bool(invalid_world_result.get("success", true)), "world-object handler reports missing world context instead of silently dropping output", failures)

	if failures.is_empty():
		print("CRAFTING OUTPUT HANDLER TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting output handler test(s) failed." % failures.size())
		quit(1)


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
