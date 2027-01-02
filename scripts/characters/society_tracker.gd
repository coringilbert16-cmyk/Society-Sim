extends RefCounted

## Read-only view of authoritative world/community facts.
## It deliberately stores no duplicate inventory, health, or world-object state.

var world: Node3D
var capture_timings_usec: Dictionary = {}


func configure(world_node: Node3D) -> void:
	world = world_node


func capture(member_ids: Array) -> Dictionary:
	var capture_started := Time.get_ticks_usec()
	var members: Array[Node3D] = []
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return {"population": 0, "fire_count": 0, "lit_fire_count": 0, "shelter_count": 0, "usable_water_source_count": 0}
	var member_lookup: Dictionary = {}
	for member_id in member_ids:
		member_lookup[str(member_id)] = true
	for candidate in world.get_tree().get_nodes_in_group("meeple"):
		if not is_instance_valid(candidate) or not candidate is Node3D:
			continue
		var profile: CharacterProfile = candidate.get("character_profile") as CharacterProfile
		if profile != null and member_lookup.has(profile.character_id):
			members.append(candidate as Node3D)
	capture_timings_usec["member_scan"] = Time.get_ticks_usec() - capture_started

	capture_started = Time.get_ticks_usec()
	var fire_count := 0
	var lit_fire_count := 0
	for fire in world.get_tree().get_nodes_in_group("campfire"):
		if not is_instance_valid(fire) or not fire is Node3D or fire.is_queued_for_deletion():
			continue
		fire_count += 1
		var visual := fire.find_child("CampfireVisual", true, false)
		if visual != null and bool(visual.get("lit")):
			lit_fire_count += 1

	capture_timings_usec["campfire_scan"] = Time.get_ticks_usec() - capture_started

	capture_started = Time.get_ticks_usec()
	var shelter_count := 0
	for object in world.get_tree().get_nodes_in_group("crafting_world_object"):
		if not is_instance_valid(object) or object.is_queued_for_deletion():
			continue
		if str(object.get("output_id")) == "lean_to":
			shelter_count += 1

	capture_timings_usec["shelter_object_scan"] = Time.get_ticks_usec() - capture_started

	capture_started = Time.get_ticks_usec()
	var water_sources := _get_usable_water_sources()
	capture_timings_usec["water_sources"] = Time.get_ticks_usec() - capture_started

	capture_started = Time.get_ticks_usec()
	var shelter_work := _get_shelter_work_status(members, shelter_count)
	capture_timings_usec["shelter_work_status"] = Time.get_ticks_usec() - capture_started
	return {
		"community_id": "",
		"population": members.size(),
		"member_ids": member_ids.duplicate(),
		"fire_count": fire_count,
		"lit_fire_count": lit_fire_count,
		"shelter_count": shelter_count,
		"shelter_work": shelter_work,
		"usable_water_source_count": water_sources.size(),
		"water_source_ids": water_sources
	}


func get_diagnostics() -> Dictionary:
	return {"capture_timings_usec": capture_timings_usec.duplicate(true)}


func _get_shelter_work_status(members: Array[Node3D], shelter_count: int) -> Dictionary:
	var assignments: Array[Dictionary] = []
	var blockers: Array[String] = []
	for member in members:
		var profile: CharacterProfile = member.get("character_profile") as CharacterProfile
		var decision: Node = member.get("decision_controller") as Node
		var objective: Dictionary = {}
		if decision != null:
			var objective_value: Variant = decision.get("active_objective")
			if objective_value is Dictionary:
				objective = objective_value
		var is_shelter_assignment := str(objective.get("action", "")) == "pursue_community_project_recipe" and str(objective.get("goal_key", "")) == "provide_shelter_for_every_member"
		var crafting: Node = member.get("crafting_behavior_controller") as Node
		if is_shelter_assignment:
			var stage := "Preparing"
			var detail := "Preparing materials for a lean-to"
			var job_id := str(member.get("active_crafting_job_id"))
			var job: CraftingJob = null
			if not job_id.is_empty():
				var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
				if manager != null:
					job = manager.call("get_job", job_id) as CraftingJob
			if job != null:
				if job.recipe_id == "lean_to":
					stage = "Constructing"
					detail = "Building a lean-to shelter"
				elif job.state in ["waiting_for_participants", "waiting_for_resources"]:
					stage = "Waiting"
					detail = "Waiting to craft " + job.recipe_id.replace("_", " ")
				else:
					stage = "Crafting materials"
					detail = "Making " + job.recipe_id.replace("_", " ") + " for the shelter"
			elif crafting != null and bool(crafting.get("pursuing_material")):
				var plan_value: Variant = crafting.get("last_plan")
				var plan: Dictionary = plan_value if plan_value is Dictionary else {}
				var material := str(plan.get("material_id", "materials")).replace("_", " ")
				stage = "Gathering"
				detail = "Collecting " + material + " for the shelter"
			elif crafting != null and crafting.has_method("get_recipe_work_status"):
				var work: Dictionary = crafting.call("get_recipe_work_status", "lean_to")
				stage = str(work.get("stage", "Preparing")).replace("_", " ").capitalize()
				detail = str(work.get("detail", work.get("blocker", "Preparing a lean-to")))
			assignments.append({"meeple_id": profile.character_id if profile != null else member.name, "display_name": profile.display_name if profile != null else member.name, "stage": stage, "detail": detail})
		elif crafting != null and crafting.has_method("get_recipe_work_status"):
			var work: Dictionary = crafting.call("get_recipe_work_status", "lean_to")
			if str(work.get("stage", "")) == "blocked":
				var blocker := str(work.get("blocker", "A shelter prerequisite is unavailable."))
				if not blockers.has(blocker):
					blockers.append(blocker)
	blockers.sort()
	return {"required": members.size(), "completed": shelter_count, "remaining": maxi(0, members.size() - shelter_count), "assignments": assignments, "blockers": blockers}


func _get_usable_water_sources() -> Array[String]:
	var result: Array[String] = []
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return result
	var candidates: Array = []
	if world.has_method("get_usable_water_sources"):
		var provided: Variant = world.call("get_usable_water_sources")
		if provided is Array:
			candidates = provided
	else:
		candidates = world.get_tree().get_nodes_in_group("water_source")
	for candidate in candidates:
		var source_id := ""
		if candidate is String:
			# Procedural water bodies are stable world-data identifiers, not
			# scene nodes. Their usability was already checked by the world.
			source_id = str(candidate)
		else:
			if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
				continue
			var usable := true
			if candidate.has_method("is_usable_by_meeples"):
				usable = bool(candidate.call("is_usable_by_meeples"))
			elif candidate.has_meta("usable_by_meeples"):
				usable = bool(candidate.get_meta("usable_by_meeples"))
			if not usable:
				continue
			source_id = str(candidate.get_meta("water_source_id", candidate.name))
			if source_id.is_empty():
				source_id = str(candidate.get_instance_id())
		if source_id.is_empty():
			continue
		if not result.has(source_id):
			result.append(source_id)
	result.sort()
	return result

