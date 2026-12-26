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
	var recipes: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var loaded: Dictionary = recipes.register_recipe_resources(["res://data/recipes/primitive_campfire.tres"])
	_check(bool(loaded.get("success", false)), "recipe registry loads for job snapshot test", failures)
	var methods: CraftingMethodRegistry = MethodRegistryScript.new()
	methods.register_method(BasicMethodScript.new())
	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "snapshot_meeple"
	profile.inventory = {"sticks": 5, "plant_fiber": 3, "stones": 2}
	KnowledgeScript.new().grant_recipe(profile, "primitive_campfire", "innate")
	var manager: CraftingJobManager = JobManagerScript.new()
	manager.configure(recipes, EvaluatorScript.new(), methods)
	var started: Dictionary = manager.start_job(profile, recipes.get_recipe("primitive_campfire"))
	_check(bool(started.get("success", false)), "active job starts before snapshot", failures)
	var original_job: CraftingJob = started.get("job") as CraftingJob
	manager.advance_job(original_job.job_id, 5.0)
	var snapshot: Dictionary = manager.get_persistence_snapshot()
	_check(int(snapshot.get("version", 0)) == 1 and snapshot.get("jobs", []).size() == 1, "manager exports versioned job snapshot", failures)

	var restored_manager: CraftingJobManager = JobManagerScript.new()
	restored_manager.configure(recipes, EvaluatorScript.new(), methods)
	var profile_lookup: Dictionary = {}
	profile_lookup[profile.character_id] = profile
	print("SNAPSHOT TEST: restore active job")
	var restore_result: Dictionary = restored_manager.restore_persistence_snapshot(snapshot, profile_lookup)
	_check(bool(restore_result.get("success", false)) and int(restore_result.get("restored_count", 0)) == 1, "job snapshot restores with participant profile references", failures)
	var restored_job: CraftingJob = restored_manager.get_job(original_job.job_id)
	_check(restored_job != null and restored_job.state == "in_progress", "restored job preserves its active lifecycle state", failures)
	_check(is_equal_approx(restored_job.progress_seconds, 5.0), "restored job preserves partial work progress", failures)
	_check(restored_manager.get_reserved_materials(profile) == {"sticks": 5, "plant_fiber": 3, "stones": 2}, "restored job rebuilds ingredient reservations", failures)
	var competing: Dictionary = restored_manager.start_job(profile, recipes.get_recipe("primitive_campfire"))
	_check(not bool(competing.get("success", true)), "restored reservations still prevent double allocation", failures)
	print("SNAPSHOT TEST: continue restored job")
	var completed: Dictionary = restored_manager.advance_job(restored_job.job_id, 10.0)
	_check(bool(completed.get("success", false)) and bool(completed.get("completed", false)), "restored job can continue and complete", failures)
	_check(profile.inventory.is_empty(), "restored job consumes its reserved ingredients exactly once", failures)

	var missing_profile_manager: CraftingJobManager = JobManagerScript.new()
	missing_profile_manager.configure(recipes, EvaluatorScript.new(), methods)
	print("SNAPSHOT TEST: missing participant restore")
	var missing_profile_result: Dictionary = missing_profile_manager.restore_persistence_snapshot(snapshot, {})
	_check(not bool(missing_profile_result.get("success", true)), "snapshot restore reports missing participant profiles", failures)
	var failed_restored_job: CraftingJob = missing_profile_manager.get_job(original_job.job_id)
	_check(failed_restored_job != null and failed_restored_job.state == "failed", "job with missing participants fails safely instead of holding phantom reservations", failures)

	if failures.is_empty():
		print("CRAFTING JOB SNAPSHOT TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting job snapshot test(s) failed." % failures.size())


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
