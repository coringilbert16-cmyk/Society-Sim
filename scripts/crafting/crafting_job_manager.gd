class_name CraftingJobManager
extends RefCounted

## Owns job state, participant coordination, resource reservations, work progress,
## and completion accounting. Output creation belongs to output handlers.

var recipe_registry: RefCounted
var eligibility_evaluator: RefCounted
var method_registry: RefCounted
var output_handler_registry: RefCounted
var world_context: Node
var _jobs: Dictionary = {}
var _profiles: Dictionary = {}
var _reservations_by_profile: Dictionary = {}
var _next_job_number: int = 1


func configure(
	recipes: RefCounted,
	evaluator: RefCounted,
	methods: RefCounted,
	outputs: RefCounted = null,
	world: Node = null
) -> void:
	recipe_registry = recipes
	eligibility_evaluator = evaluator
	method_registry = methods
	output_handler_registry = outputs
	world_context = world


func start_job(profile: CharacterProfile, recipe: CraftingRecipe, context: Dictionary = {}) -> Dictionary:
	if profile == null or recipe == null:
		return {"success": false, "error": "A profile and recipe are required."}
	if recipe_registry == null or eligibility_evaluator == null or method_registry == null:
		return {"success": false, "error": "Crafting job services are not configured."}
	var validation_errors := recipe.validate_definition()
	if not validation_errors.is_empty():
		return {"success": false, "error": "Recipe definition is invalid.", "validation_errors": validation_errors}
	if not _profile_knows_recipe(profile, recipe):
		return {"success": false, "error": "This individual does not know the required recipe."}
	var method: CraftingMethod = method_registry.call("get_method", recipe.method_id) as CraftingMethod
	if method == null or not method.can_perform(profile, recipe, context):
		return {"success": false, "error": "The registered crafting method cannot perform this recipe."}

	var job := _create_job(profile, recipe, context)
	if recipe.participation_mode == "cooperative":
		job.transition_to("waiting_for_participants", "Waiting for another Meeple to join")
		return {"success": true, "job": job, "waiting_for_participants": true}
	var activation: Dictionary = _activate_job(job, context)
	if not bool(activation.get("success", false)):
		_jobs.erase(job.job_id)
		return activation
	return {"success": true, "job": job, "eligibility": activation.get("eligibility", {})}


func _create_job(profile: CharacterProfile, recipe: CraftingRecipe, context: Dictionary = {}) -> CraftingJob:
	var profile_id := _get_profile_id(profile)
	var job := CraftingJob.new()
	job.job_id = "craft_job_%08d" % _next_job_number
	_next_job_number += 1
	job.recipe_id = recipe.recipe_id
	job.profile_id = profile_id
	job.method_id = recipe.method_id
	job.participation_mode = recipe.participation_mode
	job.required_duration_seconds = recipe.work_duration_seconds
	job.output_definition = recipe.output.duplicate(true) as CraftingOutputDefinition
	job.output_context = context.duplicate(true)
	job.participant_ids.append(profile_id)
	job.participant_states[profile_id] = "active"
	job.contributions[profile_id] = 0.0
	job.created_at_unix = int(Time.get_unix_time_from_system())
	job.updated_at_unix = job.created_at_unix
	job.history.append({"state": "proposed", "reason": "", "recorded_at_unix": job.created_at_unix})
	_jobs[job.job_id] = job
	_profiles[profile_id] = profile
	return job


func _activate_job(job: CraftingJob, context: Dictionary = {}) -> Dictionary:
	var recipe: CraftingRecipe = recipe_registry.call("get_recipe", job.recipe_id) as CraftingRecipe
	var active_ids := _get_active_participant_ids(job)
	if recipe == null:
		return {"success": false, "error": "Recipe is unavailable."}
	if job.participation_mode == "cooperative" and active_ids.size() < 2:
		return {"success": false, "error": "This recipe needs at least two active participants."}
	if active_ids.is_empty():
		return {"success": false, "error": "At least one active participant is required."}
	var lead_profile: CharacterProfile = _profiles.get(active_ids[0]) as CharacterProfile
	if lead_profile == null:
		return {"success": false, "error": "A participant profile is unavailable."}

	if job.output_definition != null and job.output_definition.output_type == "inventory_item":
		var output_profile: CharacterProfile = _profiles.get(job.profile_id) as CharacterProfile
		if output_profile == null or not output_profile.can_add_inventory_item(job.output_definition.output_id):
			return {"success": false, "error": "The initiating Meeple has no free inventory slot for the crafted item."}
	for participant_id in active_ids:
		var participant: CharacterProfile = _profiles.get(participant_id) as CharacterProfile
		if not _profile_knows_recipe(participant, recipe):
			return {"success": false, "error": "Every participant must know the required recipe."}

	var resource_participant_ids: Array[String] = []
	if job.participation_mode == "cooperative":
		resource_participant_ids.append_array(active_ids)
	else:
		resource_participant_ids.append(job.profile_id)
	var available_pool := _build_group_material_pool(resource_participant_ids)
	var evaluation_context := context.duplicate(true)
	evaluation_context["available_materials"] = available_pool
	# Tools are checked against the same pooled inventory but are never reserved
	# or consumed as recipe ingredients.
	evaluation_context["available_tools"] = available_pool
	evaluation_context["participant_count"] = active_ids.size()
	evaluation_context["supported_method_ids"] = method_registry.call("get_method_ids")
	if output_handler_registry != null:
		evaluation_context["supported_output_types"] = output_handler_registry.call("get_output_types")
	var eligibility: Dictionary = eligibility_evaluator.call("evaluate", lead_profile, recipe, evaluation_context)
	if not bool(eligibility.get("eligible", false)):
		if job.state == "waiting_for_participants":
			job.transition_to("waiting_for_resources", "Waiting for required materials or conditions")
		return {"success": false, "error": "Crafting job is not eligible to start.", "eligibility": eligibility}
	var method: CraftingMethod = method_registry.call("get_method", recipe.method_id) as CraftingMethod
	if method == null or not method.can_perform(lead_profile, recipe, context):
		return {"success": false, "error": "The registered crafting method cannot perform this recipe.", "eligibility": eligibility}

	var allocations := _allocate_materials(resource_participant_ids, recipe)
	if allocations.is_empty() and not recipe.get_ingredient_quantities().is_empty():
		return {"success": false, "error": "Could not allocate the required materials across participants.", "eligibility": eligibility}
	job.reserved_materials = recipe.get_ingredient_quantities()
	job.reserved_materials_by_participant = allocations
	_reserve_job_materials(job)
	if job.state == "proposed" or job.state in ["waiting_for_participants", "waiting_for_resources", "interrupted"]:
		if not job.transition_to("ready"):
			_release_job_materials(job)
			return {"success": false, "error": "Invalid transition to ready."}
	if not job.transition_to("in_progress"):
		_release_job_materials(job)
		return {"success": false, "error": "Invalid transition to in-progress."}
	return {"success": true, "job": job, "eligibility": eligibility}


func try_start_waiting_job(job_id: String, context: Dictionary = {}) -> Dictionary:
	var job: CraftingJob = get_job(job_id)
	if job == null or job.state not in ["waiting_for_participants", "waiting_for_resources"]:
		return {"success": false, "error": "Job is not waiting to start."}
	return _activate_job(job, context)


func join_job(job_id: String, profile: CharacterProfile, context: Dictionary = {}) -> Dictionary:
	var job: CraftingJob = get_job(job_id)
	if job == null or profile == null:
		return {"success": false, "error": "A valid job and participant profile are required."}
	if job.state not in ["waiting_for_participants", "waiting_for_resources", "in_progress"]:
		return {"success": false, "error": "This job is not accepting participants."}
	var recipe: CraftingRecipe = recipe_registry.call("get_recipe", job.recipe_id) as CraftingRecipe
	if recipe == null or job.participation_mode != "cooperative":
		return {"success": false, "error": "This recipe does not permit additional participants."}
	var profile_id := _get_profile_id(profile)
	if job.participant_ids.has(profile_id):
		return {"success": false, "error": "This individual is already part of the job."}
	if not _profile_knows_recipe(profile, recipe):
		return {"success": false, "error": "This individual does not know the required recipe."}
	_profiles[profile_id] = profile
	job.participant_ids.append(profile_id)
	job.participant_states[profile_id] = "active"
	if not job.contributions.has(profile_id):
		job.contributions[profile_id] = 0.0
	if job.state == "in_progress":
		return {"success": true, "job": job, "started": true}
	var activation: Dictionary = _activate_job(job, context)
	return {
		"success": true,
		"job": job,
		"started": bool(activation.get("success", false)),
		"activation": activation
	}


func leave_job(job_id: String, profile_id: String, reason: String = "Participant left") -> bool:
	var job: CraftingJob = get_job(job_id)
	if job == null or not job.participant_ids.has(profile_id):
		return false
	job.participant_ids.erase(profile_id)
	job.participant_states[profile_id] = "departed"
	_reconcile_participants(job, reason)
	return true


func interrupt_participant(job_id: String, profile_id: String, reason: String = "Participant interrupted") -> bool:
	var job: CraftingJob = get_job(job_id)
	if job == null or not job.participant_ids.has(profile_id):
		return false
	if str(job.participant_states.get(profile_id, "")) != "active":
		return false
	job.participant_states[profile_id] = "interrupted"
	_reconcile_participants(job, reason)
	return true


func resume_participant(job_id: String, profile_id: String, context: Dictionary = {}) -> Dictionary:
	var job: CraftingJob = get_job(job_id)
	if job == null or not job.participant_ids.has(profile_id):
		return {"success": false, "error": "Participant is not part of this job."}
	if str(job.participant_states.get(profile_id, "")) != "interrupted":
		return {"success": false, "error": "Participant is not interrupted."}
	job.participant_states[profile_id] = "active"
	if job.state in ["waiting_for_participants", "waiting_for_resources", "interrupted"]:
		var activation: Dictionary = _activate_job(job, context)
		if not bool(activation.get("success", false)):
			job.participant_states[profile_id] = "interrupted"
		return activation
	return {"success": true, "job": job}


func advance_job(job_id: String, delta: float, context: Dictionary = {}) -> Dictionary:
	var job: CraftingJob = get_job(job_id)
	if job == null or job.state != "in_progress":
		return {"success": false, "completed": false, "error": "Job is not in progress."}
	if delta <= 0.0:
		return {"success": false, "completed": false, "error": "Work delta must be positive."}
	var active_ids := _get_active_participant_ids(job)
	if active_ids.is_empty():
		interrupt_job(job_id, "No active participants remain")
		return {"success": false, "completed": false, "error": "No active participants remain.", "job": job}
	var recipe: CraftingRecipe = recipe_registry.call("get_recipe", job.recipe_id) as CraftingRecipe
	var method: CraftingMethod = method_registry.call("get_method", job.method_id) as CraftingMethod
	if recipe == null or method == null:
		_fail_job(job, "A required recipe or method is no longer available.")
		return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	var work_context := context.duplicate(true)
	var has_stone_hammer := false
	for participant_id in active_ids:
		var participant_profile: CharacterProfile = _profiles.get(participant_id) as CharacterProfile
		if participant_profile != null and participant_profile.is_item_equipped("stone_hammer"): 
			has_stone_hammer = true
			break
	work_context["crafting_speed_multiplier"] = 1.25 if has_stone_hammer else 1.0
	var rate := method.get_work_rate(active_ids.size(), work_context)
	if rate <= 0.0:
		_fail_job(job, "The crafting method returned a non-positive work rate.")
		return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	var performance_total := 0.0
	for participant_id in active_ids:
		var participant_profile: CharacterProfile = _profiles.get(participant_id) as CharacterProfile
		performance_total += float(participant_profile.get_meta("fatigue_performance_multiplier", 1.0)) if participant_profile != null else 1.0
	var average_performance := performance_total / float(active_ids.size())
	var work_done := delta * rate * average_performance
	job.progress_seconds = minf(job.required_duration_seconds, job.progress_seconds + work_done)
	var contribution_per_participant := work_done / float(active_ids.size())
	for participant_id in active_ids:
		job.record_contribution(participant_id, contribution_per_participant)
	if job.progress_seconds + 0.0001 < job.required_duration_seconds:
		return {"success": true, "completed": false, "job": job}
	return _complete_job(job, recipe)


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
	return _activate_job(job, context)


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


func _profile_knows_recipe(profile: CharacterProfile, recipe: CraftingRecipe) -> bool:
	return profile != null and recipe != null and (
		recipe.required_knowledge_id.strip_edges().is_empty()
		or profile.known_recipes.has(recipe.required_knowledge_id)
	)


func _get_active_participant_ids(job: CraftingJob) -> Array[String]:
	var result: Array[String] = []
	for participant_id in job.participant_ids:
		if str(job.participant_states.get(participant_id, "")) == "active":
			result.append(participant_id)
	return result


func _build_group_material_pool(participant_ids: Array[String]) -> Dictionary:
	var pool: Dictionary = {}
	for participant_id in participant_ids:
		var profile: CharacterProfile = _profiles.get(participant_id) as CharacterProfile
		if profile == null:
			continue
		var available := _get_unreserved_inventory(profile)
		for material_id in available:
			pool[material_id] = int(pool.get(material_id, 0)) + maxi(0, int(available[material_id]))
	return pool


func _allocate_materials(participant_ids: Array[String], recipe: CraftingRecipe) -> Dictionary:
	var allocations: Dictionary = {}
	var available_by_participant: Dictionary = {}
	for participant_id in participant_ids:
		var profile: CharacterProfile = _profiles.get(participant_id) as CharacterProfile
		if profile == null:
			continue
		allocations[participant_id] = {}
		available_by_participant[participant_id] = _get_unreserved_inventory(profile)
	for ingredient in recipe.ingredients:
		if ingredient == null:
			continue
		var remaining := ingredient.quantity
		for participant_id in participant_ids:
			if remaining <= 0:
				break
			if not available_by_participant.has(participant_id):
				continue
			var available: Dictionary = available_by_participant[participant_id]
			var allocated := mini(remaining, maxi(0, int(available.get(ingredient.material_id, 0))))
			if allocated <= 0:
				continue
			var participant_allocation: Dictionary = allocations[participant_id]
			participant_allocation[ingredient.material_id] = allocated
			allocations[participant_id] = participant_allocation
			remaining -= allocated
		if remaining > 0:
			return {}
	return allocations


func _get_profile_id(profile: CharacterProfile) -> String:
	if not profile.character_id.strip_edges().is_empty():
		return profile.character_id
	return "profile_%d" % profile.get_instance_id()


func _get_unreserved_inventory(profile: CharacterProfile) -> Dictionary:
	var available: Dictionary = profile.inventory.duplicate(true)
	# Deployed sleeping pads are world props, not carried ingredients.
	if profile.is_item_equipped("sleeping_pad"):
		available["sleeping_pad"] = 0
	var reserved: Dictionary = _reservations_by_profile.get(_get_profile_id(profile), {})
	for material_id in reserved:
		available[material_id] = maxi(0, int(available.get(material_id, 0)) - int(reserved[material_id]))
	return available


func _reserve_materials(profile_id: String, materials: Dictionary) -> void:
	var reserved: Dictionary = _reservations_by_profile.get(profile_id, {}).duplicate(true)
	for material_id in materials:
		reserved[material_id] = int(reserved.get(material_id, 0)) + int(materials[material_id])
	_reservations_by_profile[profile_id] = reserved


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


func _reserve_job_materials(job: CraftingJob) -> void:
	if job == null or job.resources_reserved:
		return
	for participant_id in job.reserved_materials_by_participant:
		_reserve_materials(str(participant_id), job.reserved_materials_by_participant[participant_id])
	job.resources_reserved = true


func _release_job_materials(job: CraftingJob) -> void:
	if job == null or not job.resources_reserved:
		return
	for participant_id in job.reserved_materials_by_participant:
		_release_materials(str(participant_id), job.reserved_materials_by_participant[participant_id])
	job.resources_reserved = false


func _clear_job_allocations(job: CraftingJob) -> void:
	job.reserved_materials.clear()
	job.reserved_materials_by_participant.clear()


func _reconcile_participants(job: CraftingJob, reason: String) -> void:
	if job.state != "in_progress":
		if job.participant_ids.is_empty() and job.state in ["waiting_for_participants", "waiting_for_resources"]:
			job.transition_to("cancelled", reason)
		return
	var recipe: CraftingRecipe = recipe_registry.call("get_recipe", job.recipe_id) as CraftingRecipe
	var active_count := _get_active_participant_ids(job).size()
	if job.participation_mode == "cooperative" and active_count < 2:
		_release_job_materials(job)
		_clear_job_allocations(job)
		job.transition_to("waiting_for_participants", reason)
	elif active_count == 0:
		_release_job_materials(job)
		job.transition_to("interrupted", reason)


func _complete_job(job: CraftingJob, recipe: CraftingRecipe) -> Dictionary:
	var consumed_by_participant: Dictionary = {}
	var consumed_total: Dictionary = {}
	for participant_id in job.reserved_materials_by_participant:
		var profile: CharacterProfile = _profiles.get(str(participant_id)) as CharacterProfile
		if profile == null:
			_fail_job(job, "A participant profile is no longer available.")
			return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
		var allocation: Dictionary = job.reserved_materials_by_participant[participant_id]
		for material_id in allocation:
			if int(profile.inventory.get(material_id, 0)) < int(allocation[material_id]):
				_fail_job(job, "Reserved material '%s' is no longer available." % material_id)
				return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	var output_result: Dictionary = {"success": true, "pending": true, "output_definition": recipe.output}
	if output_handler_registry != null:
		var handler: CraftingOutputHandler = output_handler_registry.call("get_handler", recipe.output.output_type) as CraftingOutputHandler
		if handler == null:
			_fail_job(job, "No output handler is registered for '%s'." % recipe.output.output_type)
			return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
		output_result = handler.handle_output(world_context, job, recipe.output, _profiles)
		if not bool(output_result.get("success", false)):
			_fail_job(job, str(output_result.get("error", "Output handler failed.")))
			return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	for participant_id in job.reserved_materials_by_participant:
		var profile: CharacterProfile = _profiles[str(participant_id)] as CharacterProfile
		var allocation: Dictionary = job.reserved_materials_by_participant[participant_id]
		for material_id in allocation:
			var remaining := int(profile.inventory.get(material_id, 0)) - int(allocation[material_id])
			if remaining > 0:
				profile.inventory[material_id] = remaining
			else:
				profile.inventory.erase(material_id)
			consumed_total[material_id] = int(consumed_total.get(material_id, 0)) + int(allocation[material_id])
		consumed_by_participant[str(participant_id)] = allocation.duplicate(true)
	job.consumed_materials = consumed_total
	job.consumed_materials_by_participant = consumed_by_participant
	job.output_result = output_result.duplicate(true)
	_release_job_materials(job)
	if not job.transition_to("completed", "Required work completed"):
		_fail_job(job, "Could not transition completed job to its terminal state.")
		return {"success": false, "completed": false, "error": job.failure_reason, "job": job}
	for participant_id in job.participant_ids:
		var participant_profile: CharacterProfile = _profiles.get(str(participant_id)) as CharacterProfile
		if participant_profile == null:
			continue
		var experience := CharacterExperience.new()
		experience.activity_description = "Crafted " + recipe.display_name
		experience.interest_tags = ["crafting"]
		experience.outcome_type = CharacterExperience.OutcomeType.SUCCESSFUL
		experience.actions_taken = [recipe.recipe_id]
		experience.participants = job.participant_ids.duplicate()
		var participant_materials: Array[String] = []
		var allocation: Dictionary = job.reserved_materials_by_participant.get(participant_id, {})
		for material_id in allocation:
			participant_materials.append(str(material_id))
		experience.materials_used = participant_materials
		participant_profile.add_experience_record(experience)
	return {"success": true, "completed": true, "job": job, "output_definition": recipe.output.duplicate(true), "output_result": output_result}


func _fail_job(job: CraftingJob, reason: String) -> void:
	_release_job_materials(job)
	job.transition_to("failed", reason)



func get_persistence_snapshot() -> Dictionary:
	var saved_jobs: Array[CraftingJob] = []
	var job_ids: Array[String] = []
	for job_id in _jobs:
		job_ids.append(str(job_id))
	job_ids.sort()
	for job_id in job_ids:
		var job: CraftingJob = get_job(job_id)
		if job != null:
			saved_jobs.append(job.duplicate(true) as CraftingJob)
	return {
		"version": 1,
		"next_job_number": _next_job_number,
		"jobs": saved_jobs
	}


func restore_persistence_snapshot(snapshot: Dictionary, profiles: Dictionary) -> Dictionary:
	_jobs.clear()
	_profiles.clear()
	_reservations_by_profile.clear()
	var errors: Array[String] = []
	if int(snapshot.get("version", 0)) != 1:
		return {"success": false, "restored_count": 0, "errors": ["Unsupported crafting snapshot version."]}
	var saved_jobs: Variant = snapshot.get("jobs", [])
	if not saved_jobs is Array:
		return {"success": false, "restored_count": 0, "errors": ["Crafting snapshot jobs must be an array."]}
	for saved_job in saved_jobs:
		if not saved_job is CraftingJob:
			errors.append("Snapshot contains a value that is not a CraftingJob.")
			continue
		var job: CraftingJob = (saved_job as CraftingJob).duplicate(true) as CraftingJob
		if job.job_id.strip_edges().is_empty() or _jobs.has(job.job_id):
			errors.append("Snapshot contains an empty or duplicate job ID.")
			continue
		var missing_participants: Array[String] = []
		for participant_id in job.participant_ids:
			if profiles.has(participant_id) and profiles[participant_id] is CharacterProfile:
				_profiles[participant_id] = profiles[participant_id]
			else:
				missing_participants.append(participant_id)
		if job.state in ["proposed", "ready", "in_progress", "interrupted", "waiting_for_participants", "waiting_for_resources"] and not missing_participants.is_empty():
			job.resources_reserved = false
			if job.can_transition_to("failed"):
				job.transition_to("failed", "Could not restore missing participant profiles: %s" % ", ".join(missing_participants))
			errors.append("Job '%s' could not be restored because participant profiles are missing." % job.job_id)
		elif job.resources_reserved:
			job.resources_reserved = false
			var allocations_valid := true
			for participant_id in job.reserved_materials_by_participant:
				var profile: CharacterProfile = _profiles.get(str(participant_id)) as CharacterProfile
				if profile == null:
					allocations_valid = false
					break
				var available := _get_unreserved_inventory(profile)
				var allocation: Dictionary = job.reserved_materials_by_participant[participant_id]
				for material_id in allocation:
					if int(available.get(material_id, 0)) < int(allocation[material_id]):
						allocations_valid = false
						break
				if not allocations_valid:
					break
			if allocations_valid:
				_reserve_job_materials(job)
			else:
				job.resources_reserved = false
				if job.can_transition_to("failed"):
					job.transition_to("failed", "Reserved ingredients could not be restored from participant inventories.")
				errors.append("Job '%s' could not restore its ingredient reservations." % job.job_id)
		_jobs[job.job_id] = job
	_next_job_number = maxi(_next_job_number, int(snapshot.get("next_job_number", 1)))
	return {"success": errors.is_empty(), "restored_count": _jobs.size(), "errors": errors}
