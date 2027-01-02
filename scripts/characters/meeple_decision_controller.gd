extends Node
## Individual decision loop for immediate needs and feasible environmental goals.

const SocialDevelopmentScript = preload("res://scripts/characters/social_development.gd")
const WorldObjectTagCatalogScript = preload("res://scripts/world_object_tag_catalog.gd")
const GoalObjectivePlannerScript = preload("res://scripts/characters/goal_objective_planner.gd")
## Candidate generation is separate from selection; execution uses existing APIs.

const MIN_DECISION_INTERVAL_SECONDS := 1.5
const MAX_DECISION_INTERVAL_SECONDS := 2.5
const FOOD_SEEK_THRESHOLD := 30.0
const FOOD_INTERACTION_DISTANCE := 1.5
const WATER_SEEK_THRESHOLD := 30.0
const WATER_INTERACTION_DISTANCE := 0.55
const WARMTH_SEEK_COLD_STRESS_THRESHOLD := 10.0
const WARMTH_SEEK_EXPOSURE_THRESHOLD := 25.0
const FIRE_INTERACTION_DISTANCE := 4.5
const CRITICAL_NEED_THRESHOLD := 80.0
const INTEREST_DECAY_INTERVAL_SECONDS := 60.0
const GOAL_REFRESH_INTERVAL_SECONDS := 15.0
const GOAL_INTERACTION_DISTANCE := 1.5
const EXPLORATION_DISTANCE_BEYOND_VISION := 8.0
const EXPLORATION_WAYPOINT_EXTRA_RANGE := 10.0
const COMMUNITY_PROJECT_PRIORITY := 72.0
const SURVIVAL_OVERRIDE_INTERVAL_SECONDS := 0.5
const ORDINARY_REST_INTERRUPT_FATIGUE := 65.0

var meeple: Node3D
var world: Node3D
var vision: Node3D
var profile: CharacterProfile
var state: CharacterState
var decision_clock := 0.0
var decision_interval_seconds := 2.0
var interest_decay_clock := INTEREST_DECAY_INTERVAL_SECONDS
var goal_refresh_clock := 0.0
var active_objective: Dictionary = {}
var failed_food_targets: Dictionary = {}
var last_water_scan_signature := ""
var resting := false
var survival_override_clock := 0.0
var suspended_objective: Dictionary = {}


func setup(meeple_node: Node3D, world_node: Node3D, vision_node: Node3D,
		character_profile: CharacterProfile, character_state: CharacterState) -> void:
	meeple = meeple_node
	world = world_node
	vision = vision_node
	profile = character_profile
	state = character_state
	if profile != null:
		profile.migrate_legacy_goals()
	# Give each individual a stable, distinct decision phase and cadence.
	# This spreads expensive perception/goal scans across frames instead of
	# making the whole population reconsider actions simultaneously.
	var schedule_rng := RandomNumberGenerator.new()
	schedule_rng.seed = absi(profile.character_id.hash())
	decision_interval_seconds = schedule_rng.randf_range(
		MIN_DECISION_INTERVAL_SECONDS, MAX_DECISION_INTERVAL_SECONDS
	)
	decision_clock = schedule_rng.randf_range(0.0, decision_interval_seconds)


func update(delta: float) -> void:
	if meeple == null or world == null or profile == null or state == null:
		return
	interest_decay_clock -= delta
	if interest_decay_clock <= 0.0:
		interest_decay_clock = INTEREST_DECAY_INTERVAL_SECONDS
		profile.decay_acquired_interests()
	if not str(meeple.get("active_crafting_job_id")).is_empty():
		if str(active_objective.get("action", "")) not in ["pursue_planner_recipe", "pursue_community_project_recipe"]:
			_clear_objective()
		return
	if resting:
		_update_rest(delta)
		return
	if not active_objective.is_empty():
		_update_active_objective()
		return
	var mental_performance := float(meeple.call("get_fatigue_performance_multiplier")) if meeple != null and meeple.has_method("get_fatigue_performance_multiplier") else 1.0
	decision_clock -= delta * mental_performance
	if decision_clock > 0.0:
		return
	decision_clock = decision_interval_seconds
	goal_refresh_clock -= decision_interval_seconds
	if goal_refresh_clock <= 0.0:
		goal_refresh_clock = GOAL_REFRESH_INTERVAL_SECONDS
		_refresh_dynamic_goals()
	var candidates := generate_candidates()
	var selected := select_candidate(candidates)
	if selected.is_empty():
		return
	_begin_objective(selected)


## Called before the Meeple synchronizes active crafting jobs, so urgent needs
## can interrupt work instead of being blocked by the crafting state.
func update_survival_override(delta: float) -> void:
	if meeple == null or world == null or profile == null or state == null:
		return
	survival_override_clock -= delta
	if survival_override_clock > 0.0:
		return
	survival_override_clock = SURVIVAL_OVERRIDE_INTERVAL_SECONDS
	var has_crafting_job := not str(meeple.get("active_crafting_job_id")).is_empty()
	if not has_crafting_job and active_objective.is_empty() and not resting:
		return
	var selected := select_candidate(generate_survival_candidates())
	if selected.is_empty():
		return
	var objective: Dictionary = selected.get("objective", {})
	var selected_action := str(objective.get("action", ""))
	var current_action := str(active_objective.get("action", ""))
	if selected_action.is_empty() or selected_action == current_action:
		return
	# Ordinary rest is a low-priority, continuously scored need. It only
	# interrupts ongoing work once fatigue is substantial; sleep remains critical.
	if selected_action == "rest" and state.fatigue < ORDINARY_REST_INTERRUPT_FATIGUE:
		return
	_suspend_work_for_survival_need(selected_action)
	_begin_objective(selected)


func _suspend_work_for_survival_need(reason: String) -> void:
	var current_action := str(active_objective.get("action", ""))
	if not _is_survival_action(current_action) and not active_objective.is_empty():
		suspended_objective = active_objective.duplicate(true)
	# Keep the Coordinator's project context and its reserved Sleeping Pad while
	# the survival need temporarily takes control.
	active_objective.clear()
	if resting:
		resting = false
		if meeple.has_method("stow_sleeping_pad"):
			meeple.call("stow_sleeping_pad")
		if meeple.has_method("set_rest_pose"):
			meeple.call("set_rest_pose", "standing")
	meeple.set("is_pursuing_need", false)
	meeple.set("is_pursuing_objective", false)
	if not str(meeple.get("active_crafting_job_id")).is_empty():
		var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
		if manager != null and manager.has_method("interrupt_participant"):
			manager.call("interrupt_participant", str(meeple.get("active_crafting_job_id")), profile.character_id, "Interrupted for survival need: " + reason)
	meeple.set_movement_enabled(true)


func _is_survival_action(action: String) -> bool:
	return action in ["rest", "sleep", "seek_fire", "craft_fire", "eat", "drink", "search_water"]


## Candidate generation never executes an action or changes the selected goal.
func generate_candidates() -> Array[Dictionary]:
	var candidates := generate_survival_candidates()
	# Coordinator projects outrank personal ambitions, while urgent needs interrupt.
	var development_candidate := _get_best_community_development_candidate()
	if not development_candidate.is_empty():
		candidates.append(development_candidate)
	var goal_candidate := _get_best_goal_candidate()
	if not goal_candidate.is_empty():
		candidates.append(goal_candidate)
	return candidates


func generate_survival_candidates() -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	if state.waking_hours_since_sleep >= 16.0 or state.fatigue >= CRITICAL_NEED_THRESHOLD:
		candidates.append(_need_candidate("sleep", maxf(80.0, state.fatigue), {"action": "sleep"}))
	elif state.fatigue > 0.01:
		candidates.append(_need_candidate("rest", state.fatigue, {"action": "rest"}))
	if state.cold_stress >= WARMTH_SEEK_COLD_STRESS_THRESHOLD or state.exposure >= WARMTH_SEEK_EXPOSURE_THRESHOLD:
		var fire := _find_nearest_lit_fire()
		if fire != null:
			var warmth_candidate := _need_candidate("warmth", maxf(state.cold_stress, state.exposure), {"action": "seek_fire", "target": fire})
			# Once warmth is needed, it outranks ordinary work and ordinary rest,
			# while still competing by severity with critical hunger, thirst, and sleep.
			warmth_candidate["tier"] = 2
			candidates.append(warmth_candidate)
		elif _can_craft_campfire():
			var fire_candidate := _need_candidate("warmth", maxf(state.cold_stress, state.exposure), {"action": "craft_fire"})
			fire_candidate["tier"] = 2
			candidates.append(fire_candidate)
	if state.hunger >= FOOD_SEEK_THRESHOLD:
		var food := _find_known_food_target()
		if food != null:
			candidates.append(_need_candidate("eat", state.hunger, {"action": "eat", "target": food}))
	if state.thirst >= WATER_SEEK_THRESHOLD:
		_refresh_known_water_sources()
		var water_target := _find_known_water_target()
		if water_target.is_empty():
			candidates.append(_need_candidate("drink", state.thirst, {"action": "search_water"}))
		else:
			candidates.append(_need_candidate("drink", state.thirst, {
				"action": "drink",
				"cell": water_target.get("cell", Vector2i.ZERO),
				"source_id": str(water_target.get("source_id", "")),
				"target_position": water_target.get("position", water_target.get("target_position", meeple.global_position))
			}))
	return candidates


## Critical tier always outranks Routine; scores only compare candidates in a tier.
func select_candidate(candidates: Array[Dictionary]) -> Dictionary:
	var selected: Dictionary = {}
	for candidate in candidates:
		if not bool(candidate.get("feasible", false)):
			continue
		if selected.is_empty():
			selected = candidate
			continue
		var candidate_tier := int(candidate.get("tier", 0))
		var selected_tier := int(selected.get("tier", 0))
		if candidate_tier > selected_tier:
			selected = candidate
		elif candidate_tier == selected_tier:
			var candidate_score := float(candidate.get("score", 0.0))
			var selected_score := float(selected.get("score", 0.0))
			if candidate_score > selected_score:
				selected = candidate
	return selected.duplicate()


func has_active_need_objective() -> bool:
	return not active_objective.is_empty() or resting


func _need_candidate(kind: String, severity: float, objective: Dictionary) -> Dictionary:
	var normalized := clampf(severity / 100.0, 0.0, 1.0)
	var score := 100.0 * (0.7 * normalized + 0.3 * normalized * normalized)
	return {
		"id": "need_" + kind,
		"kind": kind,
		"tier": 2 if severity >= CRITICAL_NEED_THRESHOLD else (1 if kind == "rest" and severity >= ORDINARY_REST_INTERRUPT_FATIGUE else (0 if kind == "rest" else 1)),
		"score": score,
		"severity": severity,
		"feasible": true,
		"objective": objective
	}


func _find_known_food_target() -> Node3D:
	if vision == null:
		return null
	var visible_objects: Array[Node3D] = vision.call("get_visible_objects")
	var nearest: Node3D
	var nearest_distance := INF
	for candidate in visible_objects:
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if not candidate.has_meta("consumption_effect"):
			continue
		var effect: Dictionary = candidate.get_meta("consumption_effect", {})
		if float(effect.get("nutrition", 0.0)) <= 0.0:
			continue
		if float(effect.get("damage", 0.0)) > 0.0 or bool(effect.get("poisonous", false)):
			continue
		var type_id := str(candidate.get_meta("object_type_id", ""))
		var instance_id := str(candidate.get_meta("discovery_instance_id", candidate.get_instance_id()))
		if failed_food_targets.has(instance_id):
			continue
		var personal_record: Dictionary = profile.knowledge.get(type_id, {})
		var observed: Array = personal_record.get("observed_instances", [])
		if not observed.has(instance_id):
			continue
		var distance := meeple.global_position.distance_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate
			nearest_distance = distance
	return nearest


## Water is remembered per Meeple only after the cell enters that individual's
## visual discovery cone. The shared world renderer does not grant knowledge.
func _refresh_known_water_sources() -> void:
	if world == null or profile == null or not world.has_method("sample_water_at_cell"):
		return
	var interest: RefCounted = world.get("interest_controller") as RefCounted
	if interest == null:
		return
	var all_footprints: Dictionary = interest.get("last_meeple_vision_footprints")
	var owner_footprint: Dictionary = all_footprints.get(profile.character_id, {})
	if owner_footprint.is_empty():
		return
	var all_signatures: Dictionary = interest.get("last_meeple_signatures")
	var owner_signature := str(all_signatures.get(profile.character_id, ""))
	if owner_signature.is_empty():
		owner_signature = str(owner_footprint.hash())
	if owner_signature == last_water_scan_signature:
		return
	last_water_scan_signature = owner_signature
	var record: Dictionary = profile.knowledge.get("water_source", {
		"object_type_id": "water_source",
		"known_name": "Water",
		"observed_instances": [],
		"observations": [],
		"evidence": []
	})
	var observed: Array = record.get("observed_instances", [])
	var observations: Array = record.get("observations", [])
	for cell_variant in owner_footprint.values():
		var cell: Vector2i = cell_variant
		var source: Dictionary = world.call("sample_water_at_cell", cell)
		if source.is_empty():
			continue
		var source_id := str(source.get("source_id", ""))
		if source_id.is_empty() or observed.has(source_id):
			continue
		observed.append(source_id)
		observations.append({
			"source_id": source_id,
			"cell": cell,
			"kind": str(source.get("kind", "water")),
			"observed_at_unix": int(Time.get_unix_time_from_system())
		})
	record["observed_instances"] = observed
	record["observations"] = observations
	profile.knowledge["water_source"] = record


func _find_known_water_target() -> Dictionary:
	if world == null or profile == null or not world.has_method("sample_water_at_cell") or not world.has_method("get_water_access_position"):
		return {}
	var record: Dictionary = profile.knowledge.get("water_source", {})
	var observations: Array = record.get("observations", [])
	var nearest: Dictionary = {}
	var nearest_distance := INF
	for observation_variant in observations:
		var observation: Dictionary = observation_variant
		var cell_value: Variant = observation.get("cell")
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		var source: Dictionary = world.call("sample_water_at_cell", cell)
		if source.is_empty():
			continue
		var access: Dictionary = world.call("get_water_access_position", cell, meeple.global_position)
		if access.is_empty():
			continue
		var position: Vector3 = access.get("position", Vector3.ZERO)
		var distance := Vector2(meeple.global_position.x, meeple.global_position.z).distance_to(Vector2(position.x, position.z))
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = {
				"cell": cell,
				"source_id": str(source.get("source_id", observation.get("source_id", ""))),
				"kind": str(source.get("kind", observation.get("kind", "water"))),
				"position": position
			}
	return nearest


func _begin_water_drink_objective(water_target: Dictionary) -> void:
	active_objective = {
		"id": "need_drink",
		"action": "drink",
		"cell": water_target.get("cell", Vector2i.ZERO),
		"source_id": str(water_target.get("source_id", "")),
		"target_position": water_target.get("position", water_target.get("target_position", meeple.global_position))
	}
	meeple.set("is_pursuing_need", true)
	meeple.set("is_pursuing_objective", false)
	meeple.set_movement_enabled(true)
	meeple.set("wander_target", active_objective["target_position"])
	meeple.set("wander_clock", decision_interval_seconds + 0.5)
	meeple.call("_record_activity", "Seeking water")


func _begin_water_search_objective() -> void:
	var waypoint := _get_exploration_waypoint({"id": "need_water_search", "progress": 0.0})
	active_objective = {
		"id": "need_drink",
		"action": "search_water",
		"target_position": waypoint
	}
	meeple.set("is_pursuing_need", true)
	meeple.set("is_pursuing_objective", false)
	meeple.set_movement_enabled(true)
	meeple.set("wander_target", waypoint)
	meeple.set("wander_clock", decision_interval_seconds + 0.5)
	meeple.call("_record_activity", "Searching the surroundings for water")


func _update_water_search_objective() -> void:
	_refresh_known_water_sources()
	var water_target := _find_known_water_target()
	if not water_target.is_empty():
		_begin_water_drink_objective(water_target)
		return
	var destination: Vector3 = active_objective.get("target_position", meeple.global_position)
	if _has_reached_exploration_waypoint(destination):
		destination = _get_exploration_waypoint({
			"id": "need_water_search",
			"progress": float(_get_discovered_cell_count()),
			"position": meeple.global_position.round()
		})
		active_objective["target_position"] = destination
	meeple.set_movement_enabled(true)
	meeple.set("wander_target", destination)
	meeple.set("wander_clock", decision_interval_seconds + 0.5)


func _update_water_drink_objective() -> void:
	var cell_value: Variant = active_objective.get("cell", Vector2i.ZERO)
	if not cell_value is Vector2i or not world.has_method("sample_water_at_cell") or not world.has_method("get_water_access_position"):
		_clear_objective()
		meeple.call("resume_moving")
		return
	var cell: Vector2i = cell_value
	var source: Dictionary = world.call("sample_water_at_cell", cell)
	var access: Dictionary = world.call("get_water_access_position", cell, meeple.global_position) if not source.is_empty() else {}
	if source.is_empty() or access.is_empty():
		_clear_objective()
		meeple.call("resume_moving")
		return
	var destination: Vector3 = access.get("position", Vector3.ZERO)
	active_objective["target_position"] = destination
	if Vector2(meeple.global_position.x, meeple.global_position.z).distance_to(Vector2(destination.x, destination.z)) > WATER_INTERACTION_DISTANCE:
		meeple.set_movement_enabled(true)
		meeple.set("wander_target", destination)
		meeple.set("wander_clock", decision_interval_seconds + 0.5)
		return
	meeple.call("stop_moving")
	var knowledge: Node = world.get("world_knowledge") as Node
	var drank := false
	if knowledge != null and knowledge.has_method("attempt_drink_from_water"):
		drank = bool(knowledge.call("attempt_drink_from_water", profile, state, cell, meeple.global_position))
	if drank:
		meeple.call("play_action_animation", "drink")
		meeple.call("_record_activity", "Drank from a natural water source")
	else:
		meeple.call("_record_activity", "Could not drink from that water source")
	_clear_objective()
	meeple.call("resume_moving")


func _find_nearest_lit_fire() -> Node3D:
	if get_tree() == null:
		return null
	var nearest: Node3D
	var nearest_distance := INF
	for fire in get_tree().get_nodes_in_group("campfire"):
		if not is_instance_valid(fire) or not fire is Node3D:
			continue
		var visual := fire.find_child("CampfireVisual", true, false)
		if visual == null or not bool(visual.get("lit")):
			continue
		var distance := meeple.global_position.distance_to((fire as Node3D).global_position)
		if distance < nearest_distance:
			nearest = fire as Node3D
			nearest_distance = distance
	return nearest


func _can_craft_campfire() -> bool:
	if world == null or profile == null or not get_tree().get_nodes_in_group("campfire").is_empty():
		return false
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null:
		return false
	var recipe: CraftingRecipe = registry.call("get_recipe", "primitive_campfire") as CraftingRecipe
	if recipe == null or (not recipe.required_knowledge_id.is_empty() and not profile.known_recipes.has(recipe.required_knowledge_id)):
		return false
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	if manager != null:
		for job_id in manager.call("get_active_job_ids"):
			var job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
			if job != null and job.recipe_id == "primitive_campfire":
				return false
	for ingredient in recipe.ingredients:
		if ingredient == null or int(profile.inventory.get(ingredient.material_id, 0)) < ingredient.quantity:
			return false
	return true


func _begin_objective(candidate: Dictionary) -> void:
	var objective: Dictionary = candidate.get("objective", {}).duplicate()
	var action := str(objective.get("action", ""))
	match action:
		"pursue_planner_exploration":
			var destination: Vector3 = objective.get("target_position", meeple.global_position)
			var goal_id := str(objective.get("goal_id", ""))
			var objective_id := str(objective.get("objective_id", ""))
			if not profile.begin_aspirational_objective(goal_id, objective_id):
				return
			active_objective = {"id":str(candidate.get("id","")),"action":action,"target_position":destination,"goal_id":goal_id,"objective_id":objective_id,"starting_discovered_cell_count":_get_discovered_cell_count()}
			meeple.set("is_pursuing_objective", true)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", destination)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Exploring toward a personal goal")
		"pursue_planner_gather", "pursue_planner_recipe":
			var goal_id := str(objective.get("goal_id", ""))
			var objective_id := str(objective.get("objective_id", ""))
			if not profile.begin_aspirational_objective(goal_id, objective_id):
				return
			active_objective = objective.duplicate(true)
			active_objective["id"] = str(candidate.get("id", ""))
			active_objective["starting_inventory"] = int(profile.inventory.get(str(objective.get("material_id","")), 0))
			meeple.set("is_pursuing_objective", true)
			meeple.set("is_pursuing_need", false)
			if action == "pursue_planner_gather":
				meeple.call("_record_activity", "Gathering " + str(objective.get("material_id","")).replace("_"," "))
			else:
				meeple.call("_record_activity", "Working toward " + str(objective.get("recipe_id","")).replace("_"," "))
		"pursue_planner_social", "pursue_planner_observe":
			var goal_id := str(objective.get("goal_id", ""))
			var objective_id := str(objective.get("objective_id", ""))
			var target_value: Variant = objective.get("target")
			if not is_instance_valid(target_value) or not profile.begin_aspirational_objective(goal_id, objective_id):
				return
			var target := target_value as Node3D
			if target == null:
				return
			active_objective = objective.duplicate(true)
			active_objective["id"] = str(candidate.get("id", ""))
			meeple.set("is_pursuing_objective", true)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Pursuing " + str(objective_id).replace("_"," "))
		"drink":
			_begin_water_drink_objective(objective)
		"search_water":
			_begin_water_search_objective()
		"eat":
			var target_value: Variant = objective.get("target")
			if not is_instance_valid(target_value):
				return
			var target := target_value as Node3D
			if target == null:
				return
			active_objective = {
				"id": str(candidate.get("id", "")),
				"action": "eat",
				"target": target,
				"target_id": str(target.get_meta("discovery_instance_id", target.get_instance_id()))
			}
			meeple.set("is_pursuing_need", true)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Seeking food")
		"rest":
			resting = true
			active_objective = {"id": str(candidate.get("id", "")), "action": "rest"}
			meeple.set("is_pursuing_need", true)
			meeple.call("stop_moving")
			var has_mat := bool(meeple.call("deploy_sleeping_pad")) if meeple.has_method("deploy_sleeping_pad") else false
			meeple.call("set_rest_pose", "lying_back" if has_mat else "sitting")
			meeple.call("_record_activity", "Resting")
		"sleep":
			active_objective = {"id": str(candidate.get("id", "")), "action": "sleep"}
			meeple.set("is_pursuing_need", true)
			meeple.call("start_sleeping")
		"seek_fire":
			var target_value: Variant = objective.get("target")
			if not is_instance_valid(target_value):
				return
			var target := target_value as Node3D
			if target == null:
				return
			active_objective = {"id": str(candidate.get("id", "")), "action": "seek_fire", "target": target}
			meeple.set("is_pursuing_need", true)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Seeking warmth at a fire")
		"pursue_community_goal":
			var community_target_value: Variant = objective.get("target")
			if not is_instance_valid(community_target_value):
				return
			var community_target := community_target_value as Node3D
			if community_target == null:
				return
			active_objective = {
				"id": str(candidate.get("id", "")),
				"action": "pursue_community_goal",
				"target": community_target,
				"goal_id": str(objective.get("goal_id", ""))
			}
			meeple.set("is_pursuing_need", false)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", community_target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Joining community activity")
		"pursue_exploration":
			var destination: Vector3 = objective.get("target_position", meeple.global_position)
			active_objective = {
				"id": str(candidate.get("id", "")),
				"action": "pursue_exploration",
				"target_position": destination,
				"goal_id": str(objective.get("goal_id", "")),
				"starting_discovered_cell_count": _get_discovered_cell_count()
			}
			# Lock the chosen waypoint against the ordinary wandering timer.
			meeple.set("is_pursuing_objective", true)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", destination)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Exploring new surroundings")
		"pursue_goal":
			var target_value: Variant = objective.get("target")
			if not is_instance_valid(target_value):
				return
			var target := target_value as Node3D
			if target == null:
				return
			active_objective = {
				"id": str(candidate.get("id", "")),
				"action": "pursue_goal",
				"target": target,
				"goal_id": str(objective.get("goal_id", "")),
				"target_id": str(objective.get("target_id", ""))
			}
			meeple.set("is_pursuing_need", false)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Pursuing a personal goal")
		"pursue_community_water_search":
			var water_waypoint := _get_exploration_waypoint({"id": "community_water_search", "progress": 0.0})
			active_objective = {
				"id": str(candidate.get("id", "")),
				"action": "pursue_community_water_search",
				"goal_key": str(objective.get("goal_key", "establish_water_source")),
				"target_position": water_waypoint
			}
			meeple.set("is_pursuing_objective", true)
			meeple.set("is_pursuing_need", false)
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", water_waypoint)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			meeple.call("_record_activity", "Searching the surroundings for usable water")
		"pursue_community_project_recipe":
			var project_controller: Node = meeple.get("crafting_behavior_controller") as Node
			if project_controller == null:
				return
			if project_controller.has_method("set_community_project_context"):
				project_controller.call("set_community_project_context", str(objective.get("goal_key", "")), str(objective.get("goal_title", "settlement")))
			active_objective = objective.duplicate(true)
			active_objective["id"] = str(candidate.get("id", ""))
			active_objective["retry_at_msec"] = 0
			meeple.set("is_pursuing_objective", true)
			meeple.set("is_pursuing_need", false)
			if project_controller == null or not bool(project_controller.call("can_pursue_recipe_for_objective", str(objective.get("recipe_id", "")))):
				_clear_objective()
				return
			meeple.call("_record_activity", "Preparing materials for shelter construction" if str(objective.get("goal_key", "")) == "provide_shelter_for_every_member" else "Working on community project: " + str(objective.get("goal_title", "settlement")))
			project_controller.call("pursue_recipe_for_objective", str(objective.get("recipe_id", "")))
		"craft_fire":
			var result: Dictionary = meeple.call("request_crafting_job", "primitive_campfire")
			if bool(result.get("success", false)):
				var job: CraftingJob = result.get("job") as CraftingJob
				if job != null:
					meeple.set("active_crafting_job_id", job.job_id)
					meeple.call("stop_moving")
					meeple.call("_record_activity", "Building a fire for warmth")
			else:
				_clear_objective()


func _update_active_objective() -> void:
	var active_action := str(active_objective.get("action", ""))
	if active_action == "search_water":
		_update_water_search_objective()
		return
	if active_action == "drink":
		_update_water_drink_objective()
		return
	if active_action == "pursue_community_water_search":
		_refresh_known_water_sources()
		if state.thirst >= WATER_SEEK_THRESHOLD:
			var discovered_water := _find_known_water_target()
			if not discovered_water.is_empty():
				_begin_water_drink_objective(discovered_water)
				return
		var water_goal_key := str(active_objective.get("goal_key", "establish_water_source"))
		if _is_community_project_satisfied(water_goal_key):
			_clear_objective()
			meeple.call("resume_moving")
			return
		var water_destination: Vector3 = active_objective.get("target_position", meeple.global_position)
		if _has_reached_exploration_waypoint(water_destination):
			water_destination = _get_exploration_waypoint({
				"id": "community_water_search",
				"progress": float(_get_discovered_cell_count()),
				"position": meeple.global_position.round()
			})
			active_objective["target_position"] = water_destination
		meeple.set_movement_enabled(true)
		meeple.set("wander_target", water_destination)
		meeple.set("wander_clock", decision_interval_seconds + 0.5)
		return
	if active_action == "pursue_community_project_recipe":
		var goal_key := str(active_objective.get("goal_key", ""))
		var recipe_id := str(active_objective.get("recipe_id", ""))
		var crafting_controller: Node = meeple.get("crafting_behavior_controller") as Node
		# The Coordinator assigns the pad as its own first project step. Once
		# that output exists, advance the same persistent assignment to the
		# Lean-to recipe instead of asking the pad to be crafted again.
		if goal_key == "provide_shelter_for_every_member" and recipe_id == "sleeping_pad":
			if crafting_controller != null and crafting_controller.has_method("recipe_output_available") and bool(crafting_controller.call("recipe_output_available", "sleeping_pad")):
				active_objective["recipe_id"] = "lean_to"
				var community_manager: Node = world.get("community_manager") as Node
				if community_manager != null:
					var society_state: Dictionary = community_manager.call("get_society_state", profile)
					var population := int(society_state.get("facts", {}).get("population", 1))
					active_objective["requested_quantity"] = maxi(1, population)
				recipe_id = "lean_to"
				meeple.call("_record_activity", "Sleeping Pad ready; preparing lean-to construction")
		if _is_community_project_satisfied(goal_key):
			_clear_objective()
			meeple.call("resume_moving")
			return
		if crafting_controller == null or not crafting_controller.has_method("can_pursue_recipe_for_objective"):
			_clear_objective()
			meeple.call("resume_moving")
			return
		var now_msec := Time.get_ticks_msec()
		if now_msec < int(active_objective.get("retry_at_msec", 0)):
			return
		active_objective["retry_at_msec"] = now_msec + int(decision_interval_seconds * 1000.0)
		var requested_quantity := maxi(1, int(active_objective.get("requested_quantity", 1)))
		if not bool(crafting_controller.call("can_pursue_recipe_for_objective", recipe_id, requested_quantity)):
			_clear_objective()
			meeple.call("resume_moving")
			return
		crafting_controller.call("pursue_recipe_for_objective", recipe_id, requested_quantity)
		return
	if active_action == "pursue_planner_exploration":
		var destination: Vector3 = active_objective.get("target_position", meeple.global_position)
		if not _has_reached_exploration_waypoint(destination):
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", destination)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			return
		var starting_count := int(active_objective.get("starting_discovered_cell_count", -1))
		var current_count := _get_discovered_cell_count()
		if starting_count >= 0 and current_count <= starting_count:
			var next_waypoint := _get_exploration_waypoint({"id":str(active_objective.get("goal_id","")),"progress":0.0})
			active_objective["target_position"] = next_waypoint
			active_objective["starting_discovered_cell_count"] = current_count
			meeple.set("wander_target", next_waypoint)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			return
		profile.complete_aspirational_objective(str(active_objective.get("goal_id","")),str(active_objective.get("objective_id","")))
		meeple.call("_record_activity", "Discovered new land for a personal goal")
		_clear_objective()
		meeple.call("resume_moving")
		return
	if active_action == "pursue_planner_gather":
		var material_id := str(active_objective.get("material_id",""))
		var required := int(active_objective.get("quantity",1))
		if int(profile.inventory.get(material_id,0)) >= required:
			profile.complete_aspirational_objective(str(active_objective.get("goal_id","")),str(active_objective.get("objective_id","")))
			_clear_objective()
			meeple.call("resume_moving")
			return
		var crafting_controller: Node = meeple.get("crafting_behavior_controller") as Node
		if crafting_controller == null or not crafting_controller.has_method("has_material_source") or not bool(crafting_controller.call("has_material_source",material_id)):
			# Keep the persistent objective active, but release control so the
			# Meeple can wander and retry when a suitable source becomes available.
			_clear_objective()
			meeple.call("resume_moving")
			return
		meeple.call("_record_activity", "Gathering " + material_id.replace("_"," "))
		crafting_controller.call("pursue_material_for_objective",material_id)
		return
	if active_action == "pursue_planner_recipe":
		var recipe_id := str(active_objective.get("recipe_id",""))
		var crafting_controller: Node = meeple.get("crafting_behavior_controller") as Node
		if crafting_controller == null or not crafting_controller.has_method("can_pursue_recipe_for_objective"):
			_clear_objective()
			meeple.call("resume_moving")
			return
		if bool(crafting_controller.call("recipe_output_available",recipe_id)):
			profile.complete_aspirational_objective(str(active_objective.get("goal_id","")),str(active_objective.get("objective_id","")))
			_clear_objective()
			meeple.call("resume_moving")
			return
		if not bool(crafting_controller.call("can_pursue_recipe_for_objective",recipe_id)):
			# Missing materials/sources must never leave a Meeple locked into
			# an objective that cannot currently make progress.
			_clear_objective()
			meeple.call("resume_moving")
			return
		meeple.call("_record_activity", "Working toward " + recipe_id.replace("_"," "))
		if str(meeple.get("active_crafting_job_id")).is_empty():
			crafting_controller.call("pursue_recipe_for_objective",recipe_id)
			var pursuing_material := bool(crafting_controller.get("pursuing_material"))
			if str(meeple.get("active_crafting_job_id")).is_empty() and not pursuing_material:
				# A failed gather/craft request is retried later by the planner,
				# rather than retaining a motionless active objective.
				_clear_objective()
				meeple.call("resume_moving")
		return
	if active_action == "pursue_planner_social":
		var social_target_value: Variant = active_objective.get("target")
		if not is_instance_valid(social_target_value):
			_clear_objective()
			meeple.call("resume_moving")
			return
		var social_target := social_target_value as Node3D
		if social_target == null:
			_clear_objective()
			return
		if meeple.global_position.distance_to(social_target.global_position) > GOAL_INTERACTION_DISTANCE:
			meeple.set("wander_target",social_target.global_position)
			meeple.set("wander_clock",decision_interval_seconds + 0.5)
			return
		var other_profile := social_target.get("character_profile") as CharacterProfile
		if other_profile != null:
			var language_controller: Node = meeple.get("language_controller") as Node
			if language_controller != null and language_controller.has_method("communicate_concept"):
				language_controller.call("communicate_concept","request.help",other_profile)
			var contributors: Array[String] = [profile.character_id,other_profile.character_id]
			profile.complete_aspirational_objective(str(active_objective.get("goal_id","")),str(active_objective.get("objective_id","")),contributors)
		_clear_objective()
		meeple.call("resume_moving")
		return
	if active_action == "pursue_planner_observe":
		var observe_target_value: Variant = active_objective.get("target")
		if not is_instance_valid(observe_target_value):
			_clear_objective()
			return
		var observe_target := observe_target_value as Node3D
		if meeple.global_position.distance_to(observe_target.global_position) > GOAL_INTERACTION_DISTANCE:
			meeple.set("wander_target",observe_target.global_position)
			meeple.set("wander_clock",decision_interval_seconds + 0.5)
			return
		var knowledge: Node = world.get("world_knowledge") as Node
		if knowledge != null:
			knowledge.call("observe_object",profile,observe_target)
		profile.complete_aspirational_objective(str(active_objective.get("goal_id","")),str(active_objective.get("objective_id","")))
		_clear_objective()
		meeple.call("resume_moving")
		return
	if active_action == "seek_fire":
		var fire_value: Variant = active_objective.get("target")
		if not is_instance_valid(fire_value):
			_clear_objective()
			meeple.call("resume_moving")
			return
		var fire := fire_value as Node3D
		if fire == null or fire.is_queued_for_deletion():
			_clear_objective()
			meeple.call("resume_moving")
			return
		if meeple.global_position.distance_to(fire.global_position) <= FIRE_INTERACTION_DISTANCE:
			meeple.call("stop_moving")
			meeple.call("_record_activity", "Warming up by the fire")
			_clear_objective()
			return
		meeple.set_movement_enabled(true)
		meeple.set("wander_target", fire.global_position)
		meeple.set("wander_clock", decision_interval_seconds + 0.5)
		return
	if active_action == "pursue_community_goal":
		var community_target_value: Variant = active_objective.get("target")
		if not is_instance_valid(community_target_value):
			_clear_objective()
			meeple.call("resume_moving")
			return
		var community_target := community_target_value as Node3D
		if community_target == null or community_target.is_queued_for_deletion():
			_clear_objective()
			meeple.call("resume_moving")
			return
		if meeple.global_position.distance_to(community_target.global_position) > GOAL_INTERACTION_DISTANCE:
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", community_target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			return
		var community_manager: Node = world.get("community_manager") as Node
		if community_manager != null:
			community_manager.call("record_contribution", profile, "strengthen_community_bonds", 2.0)
		meeple.call("_record_activity", "Contributed to community bonds")
		_clear_objective()
		meeple.call("resume_moving")
		return
	if active_action == "pursue_exploration":
		var destination: Vector3 = active_objective.get("target_position", meeple.global_position)
		if not _has_reached_exploration_waypoint(destination):
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", destination)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			return
		var starting_discoveries := int(active_objective.get("starting_discovered_cell_count", -1))
		var current_discoveries := _get_discovered_cell_count()
		if starting_discoveries >= 0 and current_discoveries <= starting_discoveries:
			# This destination did not reveal any new cells for this Meeple. Keep
			# traveling until this outing opens genuinely new map cells.
			var next_waypoint := _get_exploration_waypoint({
				"id": str(active_objective.get("goal_id", "exploration")),
				"progress": 0.0
			})
			active_objective["target_position"] = next_waypoint
			active_objective["starting_discovered_cell_count"] = current_discoveries
			meeple.set("wander_target", next_waypoint)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			return
		var exploration_goal_id := str(active_objective.get("goal_id", ""))
		if not exploration_goal_id.is_empty():
			profile.advance_long_term_goal(exploration_goal_id, 25.0)
		meeple.call("_record_activity", "Discovered new land")
		_clear_objective()
		meeple.call("resume_moving")
		return
	if active_action == "pursue_goal":
		var goal_target_value: Variant = active_objective.get("target")
		if not is_instance_valid(goal_target_value):
			_clear_objective()
			meeple.call("resume_moving")
			return
		var goal_target := goal_target_value as Node3D
		if goal_target == null or goal_target.is_queued_for_deletion():
			_clear_objective()
			meeple.call("resume_moving")
			return
		if meeple.global_position.distance_to(goal_target.global_position) > GOAL_INTERACTION_DISTANCE:
			meeple.set_movement_enabled(true)
			meeple.set("wander_target", goal_target.global_position)
			meeple.set("wander_clock", decision_interval_seconds + 0.5)
			return
		var goal_id := str(active_objective.get("goal_id", ""))
		var goal_category := str(active_objective.get("category", ""))
		if goal_category == "socializing":
			var other_profile := goal_target.get("character_profile") as CharacterProfile
			if other_profile != null:
				SocialDevelopmentScript.record_communication(profile, other_profile, "social.greeting")
				SocialDevelopmentScript.record_communication(other_profile, profile, "social.greeting")
			meeple.call("_record_activity", "Spent time with another Meeple")
		else:
			meeple.call("_record_activity", "Explored a personal goal opportunity")
		if not goal_id.is_empty():
			profile.advance_long_term_goal(goal_id, 100.0)
		_clear_objective()
		meeple.call("resume_moving")
		return
	if active_action != "eat":
		return
	# Validate the stored Variant before casting: casting a freed Object reference
	# itself emits "Trying to cast a freed object" in Godot.
	var target_value: Variant = active_objective.get("target")
	if not is_instance_valid(target_value):
		_clear_objective()
		meeple.call("resume_moving")
		return
	var target := target_value as Node3D
	if target == null or target.is_queued_for_deletion():
		_clear_objective()
		meeple.call("resume_moving")
		return
	var distance := meeple.global_position.distance_to(target.global_position)
	if distance > FOOD_INTERACTION_DISTANCE:
		meeple.set_movement_enabled(true)
		meeple.set("wander_target", target.global_position)
		meeple.set("wander_clock", decision_interval_seconds + 0.5)
		return
	meeple.call("stop_moving")
	var knowledge: Node = world.get("world_knowledge") as Node
	var ate := false
	if knowledge != null:
		ate = bool(knowledge.call("attempt_eat", profile, state, target))
	if ate:
		meeple.call("play_action_animation", "eat")
		meeple.call("_record_activity", "Ate berries")
	else:
		failed_food_targets[str(active_objective.get("target_id", ""))] = true
		meeple.call("_record_activity", "Could not eat from that food source")
	_clear_objective()
	meeple.call("resume_moving")


func _update_rest(delta: float) -> void:
	# Sleep remains a distinct recovery state for biological sleep debt or
	# critical fatigue. Ordinary rest is not locked: compare its current need
	# priority with all other feasible objectives on the normal decision cadence.
	if state.waking_hours_since_sleep >= 16.0 or state.fatigue >= CRITICAL_NEED_THRESHOLD:
		resting = false
		active_objective = {"id": "need_sleep", "action": "sleep"}
		meeple.set("is_pursuing_need", true)
		meeple.call("start_sleeping")
		return
	decision_clock -= delta
	if decision_clock > 0.0:
		return
	decision_clock = decision_interval_seconds
	var selected := select_candidate(generate_candidates())
	var selected_action := str(selected.get("objective", {}).get("action", ""))
	if selected_action == "rest":
		return
	resting = false
	_clear_objective()
	if meeple.has_method("stow_sleeping_pad"):
		meeple.call("stow_sleeping_pad")
	if meeple.has_method("set_rest_pose"):
		meeple.call("set_rest_pose", "standing")
	meeple.call("_record_activity", "Finished resting")
	meeple.call("resume_moving")




## Build personal opportunities from the world and from an individual's own motivations.
## Exploration is always available; social goals appear when another Meeple is perceived.
func _refresh_dynamic_goals() -> void:
	if profile == null or vision == null:
		return
	var opportunities: Array[Dictionary] = []
	for object in vision.call("get_visible_objects"):
		if not is_instance_valid(object) or object.is_queued_for_deletion():
			continue
		var target_id := str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		var world_tags: Dictionary = object.get_meta("world_tags", {})
		var object_type := str(object.get_meta("object_type_id", ""))
		var category := str(object.get_meta("goal_category", object.get_meta("interest_category", ""))).strip_edges()
		# Social goals are discovered from a capability shared by all social
		# individuals, not from a Meeple-specific goal-category flag.
		if WorldObjectTagCatalogScript.has_capability(object, "socialize") and object_type == "meeple":
			var other_profile := object.get("character_profile") as CharacterProfile
			if other_profile == null or other_profile.character_id == profile.character_id:
				continue
			category = "socializing"
		if category.is_empty():
			continue
		opportunities.append({
			"category": category,
			"target_id": target_id,
			"value": float(object.get_meta("goal_value", 50.0)),
			"goal_type": str(object.get_meta("goal_type", "")),
			"requirements": object.get_meta("goal_requirements", []),
			"persistence": float(object.get_meta("goal_persistence", 50.0)),
			"world_tags": world_tags,
			"reason": "capability:" + category if not world_tags.is_empty() else "legacy_object_metadata"
		})
	# Intrinsic development goals come from personal drives and learned
	# interests, not from requiring a specially tagged prop to be visible.
	var gathering_drive := profile.get_motivation_score("acquisition")
	var gathering_interest := profile.get_interest_strength("gathering")
	if gathering_drive >= 25.0 or gathering_interest >= 10.0:
		opportunities.append({
			"category": "gathering",
			"target_id": "personal:gathering",
			"value": 50.0 + gathering_interest * 0.25,
			"goal_type": "improvement",
			"persistence": 70.0,
			"reason": "drive:acquisition" if gathering_interest < 10.0 else "interest:gathering"
		})
	var crafting_drive := profile.get_motivation_score("creativity")
	var crafting_interest := profile.get_interest_strength("crafting")
	if crafting_drive >= 25.0 or crafting_interest >= 10.0:
		opportunities.append({
			"category": "crafting",
			"target_id": "personal:crafting",
			"value": 50.0 + crafting_interest * 0.25,
			"goal_type": "development",
			"persistence": 75.0,
			"reason": "drive:creativity" if crafting_interest < 10.0 else "interest:crafting"
		})
	# Each exploration waypoint advances the goal; it remains active for several outings.
	if profile.get_motivation_score("exploration") >= 25.0 or profile.get_interest_strength("exploration") >= 10.0:
		opportunities.append({
			"category": "exploration",
			"target_id": "personal:exploration",
			"value": 55.0,
			"goal_type": "development",
			"persistence": 65.0,
			"reason": "drive:exploration" if profile.get_interest_strength("exploration") < 10.0 else "interest:exploration"
		})
	profile.refresh_long_term_goals(opportunities)
	profile.refresh_aspirational_goals()
	# Aspirational outcomes remain persistent, but their actionable steps are
	# rebuilt from current circumstances rather than fixed universal task trees.
	for goal_index in range(profile.aspirational_goals.size()):
		var goal: Dictionary = profile.aspirational_goals[goal_index]
		var relevant: Array[Dictionary] = []
		var goal_id := str(goal.get("id", ""))
		for opportunity in opportunities:
			var category := str(opportunity.get("category", "")).to_lower()
			var include := goal_id == "knowledge"
			if goal_id == "comfort":
				include = category in ["gathering", "crafting", "construction", "agriculture", "shelter", "exploration"]
			elif goal_id == "security":
				include = category in ["danger", "threat", "security", "shelter", "exploration", "observation"]
			if include:
				relevant.append(opportunity)
		profile.aspirational_goals[goal_index] = GoalObjectivePlannerScript.refresh_situation_objectives(goal, relevant)

func _get_best_community_development_candidate() -> Dictionary:
	if profile == null or world == null or profile.community_id.is_empty():
		return {}
	var community_manager: Node = world.get("community_manager") as Node
	if community_manager == null or not community_manager.has_method("get_development_goals"):
		return {}
	var society_state: Dictionary = community_manager.call("get_society_state", profile)
	if society_state.is_empty():
		return {}
	var facts: Dictionary = society_state.get("facts", {})
	var population := int(facts.get("population", 0))
	if population <= 0:
		return {}
	var crafting_controller: Node = meeple.get("crafting_behavior_controller") as Node
	var shelter_count := _get_community_shelter_count()
	var lit_fire_count := int(facts.get("lit_fire_count", 0))
	var requested_quantity := 1
	for goal in community_manager.call("get_development_goals", profile):
		if str(goal.get("status", "")) != "active":
			continue
		var goal_key := str(goal.get("goal_key", ""))
		var recipe_id := ""
		if goal_key == "establish_water_source":
			if int(facts.get("usable_water_source_count", 0)) > 0:
				continue
			return {
				"id": "community_project_" + goal_key,
				"kind": "community_development_project",
				"tier": 1,
				"score": COMMUNITY_PROJECT_PRIORITY,
				"feasible": true,
				"objective": {
					"action": "pursue_community_water_search",
					"goal_key": goal_key,
					"goal_title": str(goal.get("title", "Search for a water source"))
				}
			}
		match goal_key:
			"establish_fire":
				if lit_fire_count > 0 or not get_tree().get_nodes_in_group("campfire").is_empty():
					continue
				recipe_id = "primitive_campfire"
			"provide_shelter_for_every_member":
				if shelter_count >= population:
					continue
				if crafting_controller != null and crafting_controller.has_method("prepare_sleeping_pad_for_shelter") and not bool(crafting_controller.call("prepare_sleeping_pad_for_shelter")):
					continue
				var sleeping_pad_available := crafting_controller != null and crafting_controller.has_method("recipe_output_available") and bool(crafting_controller.call("recipe_output_available", "sleeping_pad"))
				recipe_id = "lean_to" if sleeping_pad_available else "sleeping_pad"
				# A community shelter objective represents the remaining
				# population-wide quantity, not a single structure.
				requested_quantity = population if recipe_id == "lean_to" else 1
			_:
				continue
		if crafting_controller == null or not crafting_controller.has_method("can_pursue_recipe_for_objective"):
			continue
		if not bool(crafting_controller.call("can_pursue_recipe_for_objective", recipe_id, requested_quantity)):
			continue
		return {
			"id": "community_project_" + goal_key,
			"kind": "community_development_project",
			"tier": 1,
			"score": COMMUNITY_PROJECT_PRIORITY,
			"feasible": true,
			"objective": {
				"action": "pursue_community_project_recipe",
				"goal_key": goal_key,
				"recipe_id": recipe_id,
				"requested_quantity": requested_quantity,
				"goal_title": str(goal.get("title", goal_key.replace("_", " ")))
			}
		}
	return {}


func _get_community_shelter_count() -> int:
	if get_tree() == null:
		return 0
	var count := 0
	for object in get_tree().get_nodes_in_group("crafting_world_object"):
		if not is_instance_valid(object) or object.is_queued_for_deletion():
			continue
		var output_id := str(object.get("output_id"))
		if output_id.is_empty():
			output_id = str(object.get_meta("crafting_output_id", ""))
		if output_id == "lean_to":
			count += 1
	return count


func _is_community_project_satisfied(goal_key: String) -> bool:
	if goal_key == "establish_fire":
		return _find_nearest_lit_fire() != null
	var community_manager: Node = world.get("community_manager") as Node if world != null else null
	if community_manager == null:
		return false
	if goal_key == "provide_shelter_for_every_member":
		var society_state: Dictionary = community_manager.call("get_society_state", profile)
		var population := int(society_state.get("facts", {}).get("population", 0))
		return population > 0 and _get_community_shelter_count() >= population
	for goal in community_manager.call("get_development_goals", profile):
		if str(goal.get("goal_key", "")) == goal_key:
			return str(goal.get("status", "")) == "completed"
	return false


func _get_best_goal_candidate() -> Dictionary:
	if profile == null or vision == null:
		return {}
	var best: Dictionary = {}
	var best_score := -1.0
	var visible_by_id: Dictionary = {}
	for object in vision.call("get_visible_objects"):
		if not is_instance_valid(object) or object.is_queued_for_deletion():
			continue
		visible_by_id[str(object.get_meta("discovery_instance_id", object.get_instance_id()))] = object
	for goal in profile.long_term_goals:
		if str(goal.get("status", "")) != "active":
			continue
		var category := str(goal.get("category", ""))
		var target_id := str(goal.get("target", ""))
		var objective: Dictionary = {}
		if category == "exploration" and target_id == "personal:exploration":
			var destination := _get_exploration_waypoint(goal)
			objective = {
				"action": "pursue_exploration",
				"target_position": destination,
				"goal_id": str(goal.get("id", ""))
			}
		elif visible_by_id.has(target_id):
			objective = {
				"action": "pursue_goal",
				"target": visible_by_id[target_id],
				"goal_id": str(goal.get("id", "")),
				"target_id": target_id,
				"category": category
			}
		else:
			continue
		var score := float(goal.get("priority", 0.0))
		if category == "socializing":
			score += SocialDevelopmentScript.get_relationship_score(profile, target_id) * 0.25
		if score > best_score:
			best_score = score
			best = {
				"id": "goal_" + str(goal.get("id", "")),
				"kind": "long_term_goal",
				"tier": 0,
				"score": score,
				"feasible": true,
				"objective": objective
			}
	var aspirational_candidate := _get_best_aspirational_objective_candidate()
	if not aspirational_candidate.is_empty() and float(aspirational_candidate.get("score", 0.0)) > best_score:
		best = aspirational_candidate
	var community_goal: Dictionary = _get_community_goal_candidate()
	if not community_goal.is_empty() and float(community_goal.get("score", 0.0)) > float(best.get("score", best_score)):
		best = community_goal
	return best


## Translate the highest-priority ready objective into an existing, verified
## action pathway. This keeps life goals aspirational while objectives drive
## immediate behavior through the established gathering/crafting/social APIs.
func _get_best_aspirational_objective_candidate() -> Dictionary:
	if profile == null:
		return {}
	var best: Dictionary = {}
	var best_score := -1.0
	var visible_objects: Array = vision.call("get_visible_objects") if vision != null else []
	var crafting_controller: Node = meeple.get("crafting_behavior_controller") as Node if meeple != null else null
	for goal in profile.aspirational_goals:
		if str(goal.get("status", "")) != "active":
			continue
		var goal_id := str(goal.get("id", ""))
		for objective in GoalObjectivePlannerScript.get_ready_objectives(goal):
			var objective_id := str(objective.get("id", ""))
			var kind := str(objective.get("kind", ""))
			var action: Dictionary = {}
			match kind:
				"explore":
					action = {"action":"pursue_planner_exploration","target_position":_get_exploration_waypoint({"id":goal_id,"progress":0.0})}
				"gather":
					var material_id := str(objective.get("material_id", ""))
					var required := int(objective.get("quantity", 1))
					if int(profile.inventory.get(material_id, 0)) >= required:
						profile.complete_aspirational_objective(goal_id, objective_id)
						continue
					if crafting_controller == null or not crafting_controller.has_method("has_material_source") or not bool(crafting_controller.call("has_material_source", material_id)):
						continue
					action = {"action":"pursue_planner_gather","material_id":material_id,"quantity":required}
				"craft", "construct":
					var recipe_id := str(objective.get("recipe_id", ""))
					if crafting_controller == null or recipe_id.is_empty():
						continue
					if not bool(crafting_controller.call("can_pursue_recipe_for_objective", recipe_id)):
						continue
					if bool(crafting_controller.call("recipe_output_available", recipe_id)):
						profile.complete_aspirational_objective(goal_id, objective_id)
						continue
					action = {"action":"pursue_planner_recipe","recipe_id":recipe_id}
				"social":
					var nearest: Node3D
					var preferred_target_id := str(objective.get("target_id", ""))
					var nearest_distance := INF
					for candidate in visible_objects:
						if not is_instance_valid(candidate) or candidate.is_queued_for_deletion() or str(candidate.get_meta("object_type_id", "")) != "meeple":
							continue
						var other_profile := candidate.get("character_profile") as CharacterProfile
						if other_profile == null or other_profile.character_id == profile.character_id:
							continue
						var candidate_id := str(candidate.get_meta("discovery_instance_id", candidate.get_instance_id()))
						if not preferred_target_id.is_empty() and candidate_id != preferred_target_id:
							continue
						var distance := meeple.global_position.distance_to(candidate.global_position)
						if distance < nearest_distance:
							nearest = candidate as Node3D
							nearest_distance = distance
					if nearest != null:
						action = {"action":"pursue_planner_social","target":nearest}
				"observe":
					var observe_target_id := str(objective.get("target_id", ""))
					for candidate in visible_objects:
						if not is_instance_valid(candidate) or candidate.is_queued_for_deletion() or candidate == meeple:
							continue
						var candidate_id := str(candidate.get_meta("discovery_instance_id", candidate.get_instance_id()))
						if not observe_target_id.is_empty() and candidate_id != observe_target_id:
							continue
						action = {"action":"pursue_planner_observe","target":candidate}
						break
			if action.is_empty():
				continue
			var score := float(goal.get("priority", 0.0))
			if bool(objective.get("collective", false)):
				score += profile.get_motivation_score("community") * 0.1
			if score > best_score:
				best_score = score
				best = {
					"id":"aspirational_" + goal_id + "_" + objective_id,
					"kind":"aspirational_objective","tier":0,"score":score,"feasible":true,
					"objective":{
						"action":str(action.get("action","")),
						"target":action.get("target"),
						"target_position":action.get("target_position", Vector3.ZERO),
						"material_id":str(action.get("material_id","")),
						"quantity":int(action.get("quantity",0)),
						"recipe_id":str(action.get("recipe_id","")),
						"goal_id":goal_id,"objective_id":objective_id
					}
				}
	return best

func _get_discovered_cell_count() -> int:
	if world == null:
		return -1
	var interest_controller: Variant = world.get("interest_controller")
	if interest_controller == null:
		return -1
	if interest_controller.has_method("get_meeple_discovered_cell_count"):
		return int(interest_controller.call("get_meeple_discovered_cell_count", profile.character_id))
	if interest_controller.has_method("get_discovered_cell_count"):
		return int(interest_controller.call("get_discovered_cell_count"))
	return -1


func _get_exploration_waypoint(goal: Dictionary) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi((
		profile.character_id + str(goal.get("id", "")) +
		str(goal.get("progress", 0.0)) + str(meeple.global_position.round())
	).hash())
	var angle := rng.randf_range(0.0, TAU)
	var vision_range := 18.0
	if vision != null:
		if vision.has_method("get_effective_vision_range"):
			vision_range = float(vision.call("get_effective_vision_range"))
		else:
			vision_range = float(vision.get("vision_range"))
	# Pick a destination beyond the current sight radius so exploration
	# requires travel and the moving vision cone can reveal genuinely new land.
	var minimum_distance := maxf(vision_range + EXPLORATION_DISTANCE_BEYOND_VISION, 26.0)
	var radius := rng.randf_range(minimum_distance, minimum_distance + EXPLORATION_WAYPOINT_EXTRA_RANGE)
	var destination := meeple.global_position + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	if world != null and world.has_method("get_terrain_height"):
		destination.y = float(world.call("get_terrain_height", destination.x, destination.z))
	return destination


func _has_reached_exploration_waypoint(destination: Vector3) -> bool:
	var current_xz := Vector2(meeple.global_position.x, meeple.global_position.z)
	var destination_xz := Vector2(destination.x, destination.z)
	return current_xz.distance_to(destination_xz) <= GOAL_INTERACTION_DISTANCE


func _get_community_goal_candidate() -> Dictionary:
	if profile == null or profile.community_id.is_empty() or vision == null:
		return {}
	var community_manager: Node = world.get("community_manager") as Node if world != null else null
	if community_manager == null or not community_manager.has_method("get_community_goals"):
		return {}
	var bonding_goal_id := profile.community_id + ":strengthen_community_bonds"
	var active_bonding_goal := false
	for goal in community_manager.call("get_community_goals", profile):
		if str(goal.get("id", "")) == bonding_goal_id and str(goal.get("status", "")) == "active":
			active_bonding_goal = true
			break
	if not active_bonding_goal:
		return {}
	var nearest: Node3D
	var nearest_distance := INF
	for candidate in vision.call("get_visible_objects"):
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if str(candidate.get_meta("object_type_id", "")) != "meeple":
			continue
		var other_profile := candidate.get("character_profile") as CharacterProfile
		if other_profile == null or other_profile.community_id != profile.community_id:
			continue
		var distance := meeple.global_position.distance_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate as Node3D
			nearest_distance = distance
	if nearest == null:
		return {}
	var attachment := float(profile.community_attachment.get(profile.community_id, 0.0))
	var community_drive := profile.get_motivation_score("community")
	var score := 0.5 * community_drive + 0.5 * attachment
	return {
		"id": "community_" + bonding_goal_id,
		"kind": "community_goal",
		"tier": 0,
		"score": score,
		"feasible": true,
		"objective": {
			"action": "pursue_community_goal",
			"target": nearest,
			"goal_id": bonding_goal_id
		}
	}


func _clear_objective() -> void:
	var previous_action := str(active_objective.get("action", ""))
	if previous_action == "pursue_community_project_recipe" and meeple != null:
		var project_controller: Node = meeple.get("crafting_behavior_controller") as Node
		if project_controller != null and project_controller.has_method("clear_community_project_context"):
			project_controller.call("clear_community_project_context")
	active_objective.clear()
	if meeple != null:
		meeple.set("is_pursuing_need", false)
		meeple.set("is_pursuing_objective", false)
	if _is_survival_action(previous_action) and not suspended_objective.is_empty():
		active_objective = suspended_objective.duplicate(true)
		suspended_objective.clear()
		if meeple != null:
			meeple.set("is_pursuing_objective", true)
