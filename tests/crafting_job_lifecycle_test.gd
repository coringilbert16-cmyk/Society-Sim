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
	_check(bool(load_result.get("success", false)), "reference campfire recipe loads for job lifecycle", failures)
	var method_registry: CraftingMethodRegistry = MethodRegistryScript.new()
	var method_result: Dictionary = method_registry.register_method(BasicMethodScript.new())
	_check(bool(method_result.get("success", false)), "basic timed fire-making method registers independently", failures)
	_check(not bool(method_registry.register_method(BasicMethodScript.new()).get("success", false)), "method registry rejects duplicate method IDs", failures)
	var manager: CraftingJobManager = JobManagerScript.new()
	manager.configure(recipe_registry, EvaluatorScript.new(), method_registry)
	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "job_test_meeple"
	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stone": 2}
	KnowledgeScript.new().grant_recipe(profile, "primitive_campfire", "innate")
	var recipe: CraftingRecipe = recipe_registry.get_recipe("primitive_campfire")

	var started: Dictionary = manager.start_job(profile, recipe)
	_check(bool(started.get("success", false)), "eligible Meeple can start a data-defined crafting job", failures)
	var job: CraftingJob = started.get("job") as CraftingJob
	_check(job != null and job.state == "in_progress", "started job enters the in-progress state", failures)
	_check(manager.get_reserved_materials(profile) == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "starting a job reserves all required ingredients", failures)
	var competing_start: Dictionary = manager.start_job(profile, recipe)
	_check(not bool(competing_start.get("success", true)), "reserved ingredients cannot be allocated to a second concurrent job", failures)
	_check(_has_issue(competing_start, "missing_ingredient"), "resource reservation conflict is returned as a structured eligibility failure", failures)

	var partial: Dictionary = manager.advance_job(job.job_id, 5.0)
	_check(bool(partial.get("success", false)) and not bool(partial.get("completed", true)), "job records partial work without completing early", failures)
	_check(is_equal_approx(job.progress_seconds, 5.0), "job progress advances by the method work rate", failures)
	_check(profile.inventory == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "reserved materials remain in inventory until completion", failures)
	_check(manager.interrupt_job(job.job_id, "Meeple needs to rest"), "active job can be interrupted", failures)
	_check(job.state == "interrupted", "interruption changes the job state", failures)
	_check(manager.get_reserved_materials(profile).is_empty(), "interruption releases all resource reservations", failures)

	var other_job_start: Dictionary = manager.start_job(profile, recipe)
	_check(bool(other_job_start.get("success", false)), "released materials can be reserved by another job", failures)
	var other_job: CraftingJob = other_job_start.get("job") as CraftingJob
	_check(manager.get_reserved_materials(profile) == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "second job acquires the released materials", failures)
	_check(manager.cancel_job(job.job_id, "Cancel interrupted job"), "interrupted job can be cancelled", failures)
	_check(manager.get_reserved_materials(profile) == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "cancelling an already-released job does not release another job's reservation", failures)
	_check(manager.cancel_job(other_job.job_id, "Test cancellation"), "in-progress job can be cancelled", failures)
	_check(other_job.state == "cancelled", "cancellation enters a terminal cancelled state", failures)
	_check(manager.get_reserved_materials(profile).is_empty(), "cancellation releases its own reservations", failures)
	_check(profile.inventory == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "cancellation does not consume ingredients", failures)

	var resume_target_start: Dictionary = manager.start_job(profile, recipe)
	var resume_target: CraftingJob = resume_target_start.get("job") as CraftingJob
	_check(bool(resume_target_start.get("success", false)), "a fresh job can start after prior jobs release their reservations", failures)
	_check(manager.interrupt_job(resume_target.job_id, "Temporary interruption"), "fresh job can be interrupted for resume testing", failures)
	var resumed: Dictionary = manager.resume_job(resume_target.job_id)
	_check(bool(resumed.get("success", false)), "interrupted job can resume when resources remain available", failures)
	_check(resume_target.state == "in_progress", "resumed job returns to in-progress state", failures)
	_check(manager.get_reserved_materials(profile) == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "resumption reacquires the required reservations", failures)
	var completed: Dictionary = manager.advance_job(resume_target.job_id, 15.0)
	_check(bool(completed.get("success", false)) and bool(completed.get("completed", false)), "job completes after its required work", failures)
	_check(resume_target.state == "completed", "completed job enters the completed state", failures)
	_check(profile.get_interest_experience_count("crafting") == 1, "completed crafting creates one acquired-interest experience record", failures)
	_check(resume_target.consumed_materials == {"sticks": 5, "plant_fiber": 3, "stone": 2}, "completion records exactly which ingredients were consumed", failures)
	_check(profile.inventory.is_empty(), "ingredients are consumed exactly once on completion", failures)
	_check(manager.get_reserved_materials(profile).is_empty(), "completion releases reservation records", failures)
	_check(resume_target.output_definition != null and resume_target.output_definition.output_id == "campfire", "completed job carries its data-defined output for a separate handler", failures)
	_check(resume_target.output_definition.configuration.get("initial_state", "") == "ignited", "completion preserves output configuration", failures)
	_check(not manager.resume_job(resume_target.job_id).get("success", false), "completed jobs cannot be resumed", failures)
	_check(not manager.cancel_job(resume_target.job_id), "completed jobs cannot be cancelled", failures)

	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stone": 2}
	var invalid_delta_start: Dictionary = manager.start_job(profile, recipe)
	var invalid_delta_job: CraftingJob = invalid_delta_start.get("job") as CraftingJob
	_check(not bool(manager.advance_job(invalid_delta_job.job_id, 0.0).get("success", true)), "non-positive work deltas are rejected", failures)
	_check(manager.get_active_job_ids().has(invalid_delta_job.job_id), "active job listing includes in-progress jobs", failures)

	var bad_profile: CharacterProfile = ProfileScript.new()
	bad_profile.character_id = "unknown_recipe_meeple"
	bad_profile.inventory = profile.inventory.duplicate(true)
	var rejected: Dictionary = manager.start_job(bad_profile, recipe)
	_check(not bool(rejected.get("success", true)), "job start rejects an individual who lacks recipe knowledge", failures)


	manager.cancel_job(invalid_delta_job.job_id, "Release materials for tool-effect test")
	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stone": 2, "stone_hammer": 1}
	var hammer_start: Dictionary = manager.start_job(profile, recipe)
	var hammer_job: CraftingJob = hammer_start.get("job") as CraftingJob
	_check(bool(hammer_start.get("success", false)), "crafting test job starts with an unequipped hammer in inventory", failures)
	manager.advance_job(hammer_job.job_id, 4.0)
	_check(is_equal_approx(hammer_job.progress_seconds, 4.0), "a stone hammer in inventory does not speed crafting while unequipped", failures)
	profile.set_item_equipped("stone_hammer", true)
	manager.advance_job(hammer_job.job_id, 4.0)
	_check(is_equal_approx(hammer_job.progress_seconds, 9.0), "an equipped stone hammer increases crafting speed by 25 percent", failures)

	if failures.is_empty():
		print("CRAFTING JOB LIFECYCLE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting job lifecycle test(s) failed." % failures.size())
		quit(1)


func _has_issue(result: Dictionary, code: String) -> bool:
	var eligibility: Dictionary = result.get("eligibility", {})
	for issue in eligibility.get("failures", []):
		if str(issue.get("code", "")) == code:
			return true
	return false


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
