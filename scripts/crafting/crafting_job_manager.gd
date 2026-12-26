class_name CraftingJobManager
extends RefCounted

## Owns job state, resource reservations, work progress, and completion accounting.
## Output creation is deliberately delegated to a later output-handler milestone.

var recipe_registry: RefCounted
var eligibility_evaluator: RefCounted
var method_registry: RefCounted
var _jobs: Dictionary = {}
var _profiles: Dictionary = {}
var _reservations_by_profile: Dictionary = {}
var _next_job_number: int = 1


func configure(recipes: RefCounted, evaluator: RefCounted, methods: RefCounted) -> void:
	recipe_registry = recipes
	eligibility_evaluator = evaluator
	method_registry = methods


func start_job(profile: CharacterProfile, recipe: CraftingRecipe, context: Dictionary = {}) -> Dictionary:
	if profile == null or recipe == null:
		return {"success": false, "error": "A profile and recipe are required."}
	if eligibility_evaluator == null or method_registry == null or recipe_registry == null:
		return {"success": false, "error": "Crafting job services are not configured."}
	var method_ids: PackedStringArray = method_registry.call("get_method_ids")
	var evaluation_context := context.duplicate(true)
	evaluation_context["available_materials"] = _get_unreserved_inventory(profile)
	evaluation_context["supported_method_ids"] = method_ids
	var eligibility: Dictionary = eligibility_evaluator.call("evaluate", profile, recipe, evaluation_context)
	if not bool(eligibility.get("eligible", false)):
		return {"success": false, "error": "Crafting job is not eligible to start.", "eligibility": eligibility}
	var method: CraftingMethod = method_registry.call("get_method", recipe.method_id) as CraftingMethod
	if method == null or not method.can_perform(profile, recipe, context):
		return {"success": false, "error": "The registered crafting method cannot perform this recipe.", "eligibility": eligibility}

	var profile_id := _get_profile_id(profile)
	var job := CraftingJob.new()
	job.job_id = "craft_job_%08d" % _next_job_number
	_next_job_number += 1
	job.recipe_id = recipe.recipe_id
	job.profile_id = profile_id
	job.method_id = recipe.method_id
	job.required_duration_seconds = recipe.work_duration_seconds
	job.reserved_materials = recipe.get_ingredient_quantities()
	job.participant_ids.append(profile.character_id)
	job.contributions[profile.character_id] = 0.0
	job.output_definition = recipe.output.duplicate(true) as CraftingOutputDefinition
	job.created_at_unix = int(Time.get_unix_time_from_system())
	job.updated_at_unix = job.created_at_unix
	job.history.append({"state": "proposed", "reason": "", "recorded_at_unix": job.created_at_unix})
	if not job.transition_to("ready") or not job.transition_to("in_progress"):
		return {"success": false, "error": "Could not initialize crafting job state."}
	_jobs[job.job_id] = job
	_profiles[profile_id] = profile
	_reserve_job_materials(job)
	return {"success": true, "job": job, "eligibility": eligibility}


func advance_job(job_id: String, delta: float, context: Dictionary = {}) -> Dictionary:
	var job: CraftingJob = get_job(job_id)
	if job == null or job.state != "in_progress":
		return {"success": false, "completed": false, "error": "Job is not in progress."}
	if delta <= 0.0:
		return {"success": false, "completed": false, "error": "Work delta must be positive."}
	var profile: CharacterProfile = _profiles.get(job.profile_id) as CharacterProfile
	var recipe: CraftingRecipe = recipe_registry.call("get_recipe", job.recipe_id) as CraftingRecipe
	var method: CraftingMethod = method_registry.call("get_method", job.method_id) as CraftingMethod
	if profile == null or recipe == null or method == null:
		_fail_job(job, "A required profile, recipe, or method is no longer available.")
		return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	var rate := method.get_work_rate(job.participant_ids.size(), context)
	if rate <= 0.0:
		_fail_job(job, "The crafting method returned a non-positive work rate.")
		return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	var work_done := delta * rate
	job.progress_seconds = minf(job.required_duration_seconds, job.progress_seconds + work_done)
	job.record_contribution(job.profile_id, work_done)
	if job.progress_seconds + 0.0001 < job.required_duration_seconds:
		return {"success": true, "completed": false, "job": job}
	return _complete_job(job, profile, recipe)


func advance_all(delta: float) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var job_ids: Array[String] = []
	for job_id in _jobs.keys():
		job_ids.append(str(job_id))
	job_ids.sort()
	for job_id in job_ids:
		var job: CraftingJob = get_job(job_id)
		if job != null and job.state == "in_progress":
			results.append(advance_job(job_id, delta))
	return results


func interrupt_job(job_id: String, reason: String = "Interrupted") -> bool:
	var job: CraftingJob = get_job(job_id)
	if job == null or job.state != "in_progress":
		return false
	_release_job_materials(job)
	return job.transition_to("interrupted", reason)


func resume_job(job_id: String, context: Dictionary = {}) -> Dictionary:
	var job: CraftingJob = get_job(job_id)
	if job == null or job.state != "interrupted":
		return {"success": false, "error": "Only an interrupted job can be resumed."}
	var profile: CharacterProfile = _profiles.get(job.profile_id) as CharacterProfile
	var recipe: CraftingRecipe = recipe_registry.call("get_recipe", job.recipe_id) as CraftingRecipe
	if profile == null or recipe == null:
		return {"success": false, "error": "The profile or recipe is unavailable."}
	var evaluation_context := context.duplicate(true)
	evaluation_context["available_materials"] = _get_unreserved_inventory(profile)
	evaluation_context["supported_method_ids"] = method_registry.call("get_method_ids")
	var eligibility: Dictionary = eligibility_evaluator.call("evaluate", profile, recipe, evaluation_context)
	if not bool(eligibility.get("eligible", false)):
		return {"success": false, "error": "Job cannot resume with current resources or requirements.", "eligibility": eligibility}
	_reserve_job_materials(job)
	if not job.transition_to("in_progress", "Resumed"):
		_release_job_materials(job)
		return {"success": false, "error": "Invalid job state transition."}
	return {"success": true, "job": job, "eligibility": eligibility}


func cancel_job(job_id: String, reason: String = "Cancelled") -> bool:
	var job: CraftingJob = get_job(job_id)
	if job == null or job.state in ["completed", "cancelled", "failed"]:
		return false
	_release_job_materials(job)
	return job.transition_to("cancelled", reason)


func get_job(job_id: String) -> CraftingJob:
	return _jobs.get(job_id) as CraftingJob


func get_active_job_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for job_id in _jobs:
		var job: CraftingJob = _jobs[job_id] as CraftingJob
		if job != null and job.state in ["in_progress", "interrupted", "ready", "waiting_for_resources", "waiting_for_participants"]:
			ids.append(str(job_id))
	ids.sort()
	return ids


func get_reserved_materials(profile: CharacterProfile) -> Dictionary:
	if profile == null:
		return {}
	var reserved: Dictionary = _reservations_by_profile.get(_get_profile_id(profile), {})
	return reserved.duplicate(true)


func _get_profile_id(profile: CharacterProfile) -> String:
	if not profile.character_id.strip_edges().is_empty():
		return profile.character_id
	return "profile_%d" % profile.get_instance_id()


func _get_unreserved_inventory(profile: CharacterProfile) -> Dictionary:
	var available: Dictionary = profile.inventory.duplicate(true)
	var reserved: Dictionary = _reservations_by_profile.get(_get_profile_id(profile), {})
	for material_id in reserved:
		available[material_id] = maxi(0, int(available.get(material_id, 0)) - int(reserved[material_id]))
	return available


func _reserve_materials(profile_id: String, materials: Dictionary) -> void:
	var reserved: Dictionary = _reservations_by_profile.get(profile_id, {}).duplicate(true)
	for material_id in materials:
		reserved[material_id] = int(reserved.get(material_id, 0)) + int(materials[material_id])
	_reservations_by_profile[profile_id] = reserved


func _reserve_job_materials(job: CraftingJob) -> void:
	if job == null or job.resources_reserved:
		return
	_reserve_materials(job.profile_id, job.reserved_materials)
	job.resources_reserved = true


func _release_job_materials(job: CraftingJob) -> void:
	if job == null or not job.resources_reserved:
		return
	_release_materials(job.profile_id, job.reserved_materials)
	job.resources_reserved = false


func _release_materials(profile_id: String, materials: Dictionary) -> void:
	if not _reservations_by_profile.has(profile_id):
		return
	var reserved: Dictionary = _reservations_by_profile[profile_id].duplicate(true)
	for material_id in materials:
		var remaining := int(reserved.get(material_id, 0)) - int(materials[material_id])
		if remaining > 0:
			reserved[material_id] = remaining
		else:
			reserved.erase(material_id)
	if reserved.is_empty():
		_reservations_by_profile.erase(profile_id)
	else:
		_reservations_by_profile[profile_id] = reserved


func _complete_job(job: CraftingJob, profile: CharacterProfile, recipe: CraftingRecipe) -> Dictionary:
	for material_id in job.reserved_materials:
		var required := int(job.reserved_materials[material_id])
		var available := int(profile.inventory.get(material_id, 0))
		if available < required:
			_fail_job(job, "Reserved material '%s' is no longer available." % material_id)
			return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	for material_id in job.reserved_materials:
		var remaining := int(profile.inventory.get(material_id, 0)) - int(job.reserved_materials[material_id])
		if remaining > 0:
			profile.inventory[material_id] = remaining
		else:
			profile.inventory.erase(material_id)
	job.consumed_materials = job.reserved_materials.duplicate(true)
	_release_job_materials(job)
	if not job.transition_to("completed", "Required work completed"):
		_fail_job(job, "Could not transition completed job to its terminal state.")
		return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	return {"success": true, "completed": true, "job": job, "output_definition": recipe.output.duplicate(true)}


func _fail_job(job: CraftingJob, reason: String) -> void:
	_release_job_materials(job)
	job.transition_to("failed", reason)
