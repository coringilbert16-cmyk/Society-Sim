extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const RecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const KnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const EvaluatorScript = preload("res://scripts/crafting/crafting_eligibility_evaluator.gd")
const MethodRegistryScript = preload("res://scripts/crafting/crafting_method_registry.gd")
const BasicMethodScript = preload("res://scripts/crafting/basic_timed_crafting_method.gd")
const JobManagerScript = preload("res://scripts/crafting/crafting_job_manager.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var recipe_registry: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var load_result: Dictionary = recipe_registry.register_recipe_resources(["res://data/recipes/primitive_campfire.tres"])
	_check(bool(load_result.get("success", false)), "campfire recipe loads for cooperative participation tests", failures)
	var cooperative_recipe: CraftingRecipe = recipe_registry.get_recipe("primitive_campfire").duplicate(true) as CraftingRecipe
	cooperative_recipe.participation_mode = "cooperative"
	var methods: CraftingMethodRegistry = MethodRegistryScript.new()
	methods.register_method(BasicMethodScript.new())
	var manager: CraftingJobManager = JobManagerScript.new()
	manager.configure(recipe_registry, EvaluatorScript.new(), methods)
	var knowledge: CraftingKnowledge = KnowledgeScript.new()

	var first: CharacterProfile = ProfileScript.new()
	first.character_id = "cooperative_meeple_a"
	first.inventory = {"sticks": 3, "plant_fiber": 1, "stones": 2}
	knowledge.grant_recipe(first, "primitive_campfire", "innate")
	var second: CharacterProfile = ProfileScript.new()
	second.character_id = "cooperative_meeple_b"
	second.inventory = {"sticks": 2, "plant_fiber": 2}
	knowledge.grant_recipe(second, "primitive_campfire", "innate")

	var started: Dictionary = manager.start_job(first, cooperative_recipe)
	_check(bool(started.get("success", false)), "cooperative-only recipe can be proposed by one Meeple", failures)
	var job: CraftingJob = started.get("job") as CraftingJob
	_check(job != null and job.state == "waiting_for_participants", "cooperative job waits for a second participant", failures)
	_check(manager.get_reserved_materials(first).is_empty(), "waiting cooperative job does not reserve resources prematurely", failures)

	var joined: Dictionary = manager.join_job(job.job_id, second)
	_check(bool(joined.get("success", false)) and bool(joined.get("started", false)), "second Meeple joins and activates the cooperative job", failures)
	_check(job.state == "in_progress" and job.participant_ids.size() == 2, "cooperative job tracks both active participants", failures)
	_check(job.reserved_materials == {"sticks": 5, "plant_fiber": 3, "stones": 2}, "cooperative job reserves the combined recipe quantities", failures)
	_check(manager.get_reserved_materials(first) == {"sticks": 3, "plant_fiber": 1, "stones": 2}, "first Meeple reserves only their ingredient contribution", failures)
	_check(manager.get_reserved_materials(second) == {"sticks": 2, "plant_fiber": 2}, "second Meeple reserves only their ingredient contribution", failures)

	_check(manager.interrupt_participant(job.job_id, second.character_id, "Second Meeple is unavailable"), "an individual participant can be interrupted", failures)
	_check(job.state == "waiting_for_participants", "cooperative job pauses when an active participant becomes unavailable", failures)
	_check(manager.get_reserved_materials(first).is_empty() and manager.get_reserved_materials(second).is_empty(), "participant interruption releases group reservations while paused", failures)
	_check(not bool(manager.try_start_waiting_job(job.job_id).get("success", true)), "cooperative job remains paused with only one active participant", failures)
	_check(manager.leave_job(job.job_id, second.character_id, "Participant departed while paused"), "interrupted participant can leave a paused job", failures)
	var participant_rejoined: Dictionary = manager.join_job(job.job_id, second)
	_check(bool(participant_rejoined.get("success", false)) and bool(participant_rejoined.get("started", false)), "departed participant can rejoin and reactivate cooperative work", failures)

	var progress: Dictionary = manager.advance_job(job.job_id, 5.0)
	_check(bool(progress.get("success", false)), "cooperative work advances the shared job", failures)
	_check(is_equal_approx(job.progress_seconds, 10.0), "two active participants contribute shared work at the combined rate", failures)
	_check(is_equal_approx(float(job.contributions.get(first.character_id, -1.0)), 5.0), "first participant receives an individual contribution record", failures)
	_check(is_equal_approx(float(job.contributions.get(second.character_id, -1.0)), 5.0), "second participant receives an individual contribution record", failures)

	_check(manager.leave_job(job.job_id, second.character_id, "Second Meeple left"), "participant can leave an active cooperative job", failures)
	_check(job.state == "waiting_for_participants", "cooperative job pauses when fewer than two participants remain", failures)
	_check(manager.get_reserved_materials(first).is_empty() and manager.get_reserved_materials(second).is_empty(), "pausing a cooperative job releases all group reservations", failures)
	_check(first.inventory == {"sticks": 3, "plant_fiber": 1, "stones": 2} and second.inventory == {"sticks": 2, "plant_fiber": 2}, "pausing preserves all unconsumed participant materials", failures)

	var rejoined: Dictionary = manager.join_job(job.job_id, second)
	_check(bool(rejoined.get("success", false)) and bool(rejoined.get("started", false)), "departed participant can rejoin and resume cooperative work", failures)
	_check(job.state == "in_progress", "rejoined cooperative job resumes in progress", failures)
	var completed: Dictionary = manager.advance_job(job.job_id, 2.5)
	_check(bool(completed.get("success", false)) and bool(completed.get("completed", false)), "cooperative job completes after shared remaining work", failures)
	_check(job.state == "completed", "cooperative job reaches completed state", failures)
	_check(is_equal_approx(float(job.contributions.get(first.character_id, 0.0)), 7.5) and is_equal_approx(float(job.contributions.get(second.character_id, 0.0)), 7.5), "participant contributions persist across leaving and rejoining", failures)
	_check(job.consumed_materials == {"sticks": 5, "plant_fiber": 3, "stones": 2}, "cooperative completion consumes the exact combined recipe quantities", failures)
	_check(job.consumed_materials_by_participant[first.character_id] == {"sticks": 3, "plant_fiber": 1, "stones": 2}, "completion records the first participant's resource contribution", failures)
	_check(job.consumed_materials_by_participant[second.character_id] == {"sticks": 2, "plant_fiber": 2}, "completion records the second participant's resource contribution", failures)
	_check(first.inventory.is_empty() and second.inventory.is_empty(), "cooperative completion consumes materials from both inventories exactly once", failures)

	var unknowing: CharacterProfile = ProfileScript.new()
	unknowing.character_id = "unknowing_meeple"
	var solo_job: CraftingRecipe = cooperative_recipe.duplicate(true) as CraftingRecipe
	_check(not bool(manager.start_job(unknowing, solo_job).get("success", true)), "individual who lacks recipe knowledge cannot propose a cooperative job", failures)

	var unavailable_profile: CharacterProfile = ProfileScript.new()
	unavailable_profile.character_id = "cooperative_meeple_c"
	unavailable_profile.inventory = {"sticks": 5, "plant_fiber": 3, "stones": 2}
	knowledge.grant_recipe(unavailable_profile, "primitive_campfire", "innate")
	var waiting_start: Dictionary = manager.start_job(unavailable_profile, cooperative_recipe)
	var waiting_job: CraftingJob = waiting_start.get("job") as CraftingJob
	_check(manager.interrupt_participant(waiting_job.job_id, unavailable_profile.character_id), "participant can be marked unavailable", failures)
	_check(not bool(manager.try_start_waiting_job(waiting_job.job_id).get("success", true)), "cooperative job cannot start with only one active participant", failures)

	if failures.is_empty():
		print("CRAFTING COOPERATIVE PARTICIPATION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d cooperative participation test(s) failed." % failures.size())


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
