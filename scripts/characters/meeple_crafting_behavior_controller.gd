extends Node
## Chooses primitive crafting goals, resolves tool/material dependencies, and
## actively gathers nearby raw materials before requesting world-owned jobs.

const WorldObjectTagCatalogScript = preload("res://scripts/world_object_tag_catalog.gd")

const GOAL_RECIPE_ORDER: Array[String] = [
	"torch",
	"woven_basket",
	"rope",
	"stone_hammer",
	"stone_knife",
	"stone_axe",
	"stone_spear",
	"sleeping_pad",
	"lean_to",
	"primitive_campfire"
]
const INTERACTION_DISTANCE_METRES := 1.25
const MIN_DECISION_INTERVAL_SECONDS := 1.35
const MAX_DECISION_INTERVAL_SECONDS := 1.85
const MAX_RECIPE_DEPTH := 8
const SLEEPING_PAD_DESIRE_FATIGUE := 40.0
const WARMTH_DESIRE_COLD_STRESS := 10.0
const WARMTH_DESIRE_EXPOSURE := 25.0

var meeple: Node3D
var world: Node3D
var profile: CharacterProfile
var state: CharacterState
var decision_clock := 0.0
var decision_interval_seconds := 1.5
var last_plan: Dictionary = {}
var last_failure := ""
var pursuing_material := false
var community_project_goal_key := ""
var community_project_title := ""
var last_project_activity := ""
var intentionally_idle := false
var failed_source_attempts: Dictionary = {}


func setup(meeple_node: Node3D, world_node: Node3D, character_profile: CharacterProfile, character_state: CharacterState) -> void:
	meeple = meeple_node
	world = world_node
	profile = character_profile
	state = character_state
	# Crafting decisions are independent per individual. A shared fixed timer
	# made the whole population gather or start jobs on the same frames.
	var schedule_rng := RandomNumberGenerator.new()
	schedule_rng.seed = absi(profile.character_id.hash())
	decision_interval_seconds = schedule_rng.randf_range(
		MIN_DECISION_INTERVAL_SECONDS, MAX_DECISION_INTERVAL_SECONDS
	)
	decision_clock = schedule_rng.randf_range(0.0, decision_interval_seconds)


func prepare_sleeping_pad_for_shelter() -> bool:
	if profile == null:
		return false
	if not profile.is_item_equipped("sleeping_pad"):
		return true
	var handheld: Node = meeple.get("handheld_item_controller") as Node if meeple != null else null
	return handheld != null and handheld.has_method("pick_up_sleeping_pad") and bool(handheld.call("pick_up_sleeping_pad"))


func set_community_project_context(goal_key: String, goal_title: String) -> void:
	community_project_goal_key = goal_key
	community_project_title = goal_title
	last_project_activity = ""
	if goal_key == "provide_shelter_for_every_member" and profile != null:
		profile.reserve_inventory_item("sleeping_pad", 1, "community_shelter")
		# A placed portable pad must be picked up before it can become a
		# consumed construction component. Candidate generation verifies it
		# is not currently claimed by another Meeple.
		var handheld: Node = meeple.get("handheld_item_controller") as Node if meeple != null else null
		if profile.is_item_equipped("sleeping_pad") and handheld != null and handheld.has_method("pick_up_sleeping_pad"):
			handheld.call("pick_up_sleeping_pad")
		if handheld != null and handheld.has_method("sync_inventory"):
			handheld.call("sync_inventory", true)


func clear_community_project_context() -> void:
	if community_project_goal_key == "provide_shelter_for_every_member" and profile != null:
		profile.release_inventory_item("sleeping_pad", "community_shelter")
		var handheld: Node = meeple.get("handheld_item_controller") as Node if meeple != null else null
		if handheld != null and handheld.has_method("sync_inventory"):
			handheld.call("sync_inventory", true)
	community_project_goal_key = ""
	community_project_title = ""
	last_project_activity = ""


func get_recipe_work_status(recipe_id: String) -> Dictionary:
	if world == null or profile == null:
		return {"stage": "blocked", "blocker": "Crafting services are unavailable."}
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null:
		return {"stage": "blocked", "blocker": "Crafting recipes are unavailable."}
	var recipe: CraftingRecipe = registry.call("get_recipe", recipe_id) as CraftingRecipe
	if recipe == null:
		return {"stage": "blocked", "blocker": "Missing recipe: " + recipe_id.replace("_", " ")}
	if not _knows_recipe(recipe):
		return {"stage": "blocked", "blocker": "Recipe knowledge is missing: " + recipe.display_name}
	var plan := _resolve_recipe(recipe_id, 1, _get_individual_inventory(), 0)
	var action := str(plan.get("action", "wait"))
	if action == "gather":
		var material_id := str(plan.get("material_id", ""))
		var material_name := material_id.replace("_", " ")
		var target_recipe_id := str(plan.get("for_recipe_id", recipe_id))
		var detail := "Gather " + material_name
		if recipe_id == "lean_to" and target_recipe_id == "sleeping_pad":
			detail = "Gather " + material_name + " to craft the required Sleeping Pad"
		if has_material_source(material_id):
			return {"stage": "gathering", "recipe_id": target_recipe_id, "material_id": material_id, "detail": detail}
		return {"stage": "blocked", "blocker": "No available source for " + material_name}
	if action == "craft":
		var planned_recipe_id := str(plan.get("recipe_id", recipe_id))
		var planned_name := planned_recipe_id.replace("_", " ")
		var detail := "Materials ready for " + planned_name
		if recipe_id == "lean_to" and planned_recipe_id == "sleeping_pad":
			detail = "Sleeping Pad materials are ready; craft the pad before the lean-to"
		return {"stage": "ready_to_craft", "recipe_id": planned_recipe_id, "detail": detail}
	if action == "complete":
		return {"stage": "complete", "detail": "Required item already available"}
	var reason := str(plan.get("reason", "unavailable"))
	if reason == "no_recipe_for_required_tool":
		return {"stage": "blocked", "blocker": "Missing required tool: " + str(plan.get("tool_id", "tool")).replace("_", " ")}
	if reason == "recipe_missing":
		return {"stage": "blocked", "blocker": "Missing prerequisite recipe: " + str(plan.get("recipe_id", "unknown")).replace("_", " ")}
	return {"stage": "blocked", "blocker": "Cannot currently prepare " + recipe.display_name}


func update(delta: float) -> void:
	var mental_performance := float(meeple.call("get_fatigue_performance_multiplier")) if meeple != null and meeple.has_method("get_fatigue_performance_multiplier") else 1.0
	decision_clock -= delta * mental_performance
	if decision_clock > 0.0 or meeple == null or world == null or profile == null:
		return
	decision_clock = decision_interval_seconds
	if meeple.get("is_pursuing_need") == true or meeple.get("is_pursuing_objective") == true:
		pursuing_material = false
		return
	if _is_busy():
		pursuing_material = false
		intentionally_idle = false
		return
	if _has_critical_need():
		pursuing_material = false
		return
	# Crafting must execute work selected by the Meeple decision controller.
	# While the coordinator has unmet settlement requirements, suppress this
	# legacy autonomous recipe loop so it cannot divert effort into random tools.
	if _has_active_community_development_goal():
		pursuing_material = false
		intentionally_idle = false
		return
	var plan := evaluate_next_action()
	last_plan = plan.duplicate(true)
	match str(plan.get("action", "wait")):
		"craft":
			intentionally_idle = false
			_start_crafting(str(plan.get("recipe_id", "")))
		"gather":
			intentionally_idle = false
			_pursue_material(str(plan.get("material_id", "")))
		_:
			_enter_idle()


func _has_active_community_development_goal() -> bool:
	if world == null or profile == null or profile.community_id.is_empty():
		return false
	var community_manager: Node = world.get("community_manager") as Node
	if community_manager == null or not community_manager.has_method("get_development_goals"):
		return false
	for goal in community_manager.call("get_development_goals", profile):
		if str(goal.get("status", "")) == "active":
			return true
	return false


## Public read-only planner entry point, also used by headless tests.
func evaluate_next_action() -> Dictionary:
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null or profile == null:
		return {"action": "wait", "reason": "crafting_unavailable"}
	var individual_inventory := _get_individual_inventory()
	# Environmental warmth becomes the first crafting priority when cold stress
	# or exposure makes a fire useful; the planner gathers missing ingredients.
	if state != null and (state.cold_stress >= WARMTH_DESIRE_COLD_STRESS or state.exposure >= WARMTH_DESIRE_EXPOSURE):
		var fire_recipe: CraftingRecipe = registry.call("get_recipe", "primitive_campfire") as CraftingRecipe
		if fire_recipe != null and _knows_recipe(fire_recipe) and not _output_already_exists(fire_recipe, individual_inventory):
			var fire_plan := _resolve_recipe("primitive_campfire", 1, individual_inventory, 0)
			if str(fire_plan.get("action", "wait")) in ["craft", "gather"]:
				fire_plan["goal_recipe_id"] = "primitive_campfire"
				return fire_plan
	# A sleeping mat is worth preparing before exhaustion forces a rest.
	if state != null and state.fatigue >= SLEEPING_PAD_DESIRE_FATIGUE:
		var pad_recipe: CraftingRecipe = registry.call("get_recipe", "sleeping_pad") as CraftingRecipe
		if pad_recipe != null and _knows_recipe(pad_recipe) and not _output_already_exists(pad_recipe, individual_inventory, _get_autonomous_target_quantity(pad_recipe)):
			var pad_plan := _resolve_recipe("sleeping_pad", _get_autonomous_target_quantity(pad_recipe), individual_inventory, 0)
			if str(pad_plan.get("action", "wait")) in ["craft", "gather"]:
				pad_plan["goal_recipe_id"] = "sleeping_pad"
				return pad_plan
	for recipe_id in GOAL_RECIPE_ORDER:
		var recipe: CraftingRecipe = registry.call("get_recipe", recipe_id) as CraftingRecipe
		if recipe == null or not _knows_recipe(recipe):
			continue
		var target_quantity := _get_autonomous_target_quantity(recipe)
		if _output_already_exists(recipe, individual_inventory, target_quantity):
			continue
		var plan := _resolve_recipe(recipe_id, target_quantity, individual_inventory, 0)
		if str(plan.get("action", "wait")) in ["craft", "gather"]:
			plan["goal_recipe_id"] = recipe_id
			return plan
	return {"action": "wait", "reason": "no_available_goal"}


## Autonomous personal stock target. Each unit is still produced by a
## separate crafting job; this only tells the planner to repeat the action.
func _get_autonomous_target_quantity(recipe: CraftingRecipe) -> int:
	if recipe == null or recipe.output == null:
		return 1
	return 2 if recipe.output.output_type == "inventory_item" else maxi(1, recipe.output.quantity)


func _resolve_recipe(recipe_id: String, requested_quantity: int, individual_inventory: Dictionary, depth: int) -> Dictionary:
	if depth > MAX_RECIPE_DEPTH:
		return {"action": "wait", "reason": "dependency_depth_exceeded"}
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	var recipe: CraftingRecipe
	if registry != null:
		recipe = registry.call("get_recipe", recipe_id) as CraftingRecipe
	if recipe == null:
		return {"action": "wait", "reason": "recipe_missing", "recipe_id": recipe_id}
	if recipe.output != null:
		if _output_already_exists(recipe, individual_inventory, requested_quantity):
			return {"action": "complete", "recipe_id": recipe_id}

	for requirement in recipe.requirements:
		if requirement == null or requirement.requirement_type != "tool":
			continue
		var tool_id := requirement.requirement_id
		var required_count := 1
		if requirement.required_value is int or requirement.required_value is float:
			required_count = maxi(1, int(requirement.required_value))
		if int(individual_inventory.get(tool_id, 0)) >= required_count:
			continue
		var tool_recipe := _find_recipe_for_output(tool_id)
		if tool_recipe != null:
			return _resolve_recipe(tool_recipe.recipe_id, required_count, individual_inventory, depth + 1)
		return {"action": "wait", "reason": "no_recipe_for_required_tool", "tool_id": tool_id}

	for ingredient in recipe.ingredients:
		if ingredient == null:
			continue
		var available := int(individual_inventory.get(ingredient.material_id, 0))
		var missing := maxi(0, ingredient.quantity - available)
		if missing <= 0:
			continue
		var material_recipe := _find_recipe_for_output(ingredient.material_id)
		if material_recipe != null and material_recipe.recipe_id != recipe_id:
			# The resolver compares the total quantity already owned with
			# the recipe's total requirement. Passing only the shortfall makes
			# one existing unit look like a complete one-unit request.
			var dependency_plan := _resolve_recipe(material_recipe.recipe_id, ingredient.quantity, individual_inventory, depth + 1)
			if str(dependency_plan.get("action", "")) in ["craft", "gather"]:
				return dependency_plan
			if str(dependency_plan.get("action", "")) == "delegate":
				return dependency_plan
		return {"action": "gather", "material_id": ingredient.material_id, "quantity": missing, "for_recipe_id": recipe_id}

	return {"action": "craft", "recipe_id": recipe_id}


## Objective execution hooks used by the higher-level goal planner. They
## reuse the same recipe dependency resolver and material-gathering behavior
## as autonomous crafting, rather than duplicating physical interaction rules.
func has_material_source(material_id: String) -> bool:
	return not material_id.is_empty() and _find_material_source(material_id) != null


func pursue_material_for_objective(material_id: String) -> void:
	if meeple == null or profile == null or material_id.is_empty():
		return
	_pursue_material(material_id)


func recipe_output_available(recipe_id: String, requested_quantity: int = 1) -> bool:
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null:
		return false
	var recipe: CraftingRecipe = registry.call("get_recipe", recipe_id) as CraftingRecipe
	return recipe != null and _output_already_exists(recipe, _get_individual_inventory(), requested_quantity)


func can_pursue_recipe_for_objective(recipe_id: String, requested_quantity: int = 1) -> bool:
	if recipe_id.is_empty() or _is_busy():
		return false
	if _has_joinable_cooperative_job(recipe_id):
		return true
	var plan := _resolve_recipe(recipe_id, maxi(1, requested_quantity), _get_individual_inventory(), 0)
	var action := str(plan.get("action", "wait"))
	if action in ["craft", "complete"]:
		return true
	if action == "gather":
		return has_material_source(str(plan.get("material_id", "")))
	return false


func pursue_recipe_for_objective(recipe_id: String, requested_quantity: int = 1) -> bool:
	if recipe_id.is_empty() or _is_busy():
		return false
	if _try_join_cooperative_job(recipe_id):
		return false
	var plan := _resolve_recipe(recipe_id, maxi(1, requested_quantity), _get_individual_inventory(), 0)
	last_plan = plan.duplicate(true)
	match str(plan.get("action", "wait")):
		"complete":
			return true
		"gather":
			_pursue_material(str(plan.get("material_id", "")))
		"craft":
			_start_crafting(str(plan.get("recipe_id", recipe_id)))
	return false


## Cooperative recipes pool materials across participants. A Meeple
## joins a nearby waiting job before starting a duplicate job of its own.
func _has_joinable_cooperative_job(recipe_id: String) -> bool:
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	if manager == null or get_tree() == null:
		return false
	for job_id in manager.call("get_active_job_ids"):
		var job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if job == null or job.recipe_id != recipe_id or job.participation_mode != "cooperative":
			continue
		if job.state not in ["waiting_for_participants", "waiting_for_resources"]:
			continue
		if job.participant_ids.has(profile.character_id):
			continue
		var placement: Dictionary = job.output_context.get("placement", {})
		var work_position: Vector3 = placement.get("position", meeple.global_position)
		if meeple.global_position.distance_to(work_position) <= 8.0:
			return true
	return false


func _try_join_cooperative_job(recipe_id: String) -> bool:
	if not _has_joinable_cooperative_job(recipe_id):
		return false
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	for job_id in manager.call("get_active_job_ids"):
		var job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if job == null or job.recipe_id != recipe_id or job.participation_mode != "cooperative":
			continue
		if job.state not in ["waiting_for_participants", "waiting_for_resources"] or job.participant_ids.has(profile.character_id):
			continue
		var placement: Dictionary = job.output_context.get("placement", {})
		var work_position: Vector3 = placement.get("position", meeple.global_position)
		if meeple.global_position.distance_to(work_position) > 8.0:
			continue
		var context := job.output_context.duplicate(true)
		var result: Dictionary = manager.call("join_job", job.job_id, profile, context)
		if not bool(result.get("success", false)):
			continue
		meeple.set("active_crafting_job_id", job.job_id)
		meeple.call("stop_moving")
		meeple.call("_record_activity", "Joined shelter construction" if community_project_goal_key == "provide_shelter_for_every_member" and recipe_id == "lean_to" else "Joined cooperative " + recipe_id.replace("_", " "))
		return true
	return false


func _find_recipe_for_output(output_id: String) -> CraftingRecipe:
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null:
		return null
	for recipe_id in registry.call("get_recipe_ids"):
		var recipe: CraftingRecipe = registry.call("get_recipe", str(recipe_id)) as CraftingRecipe
		if recipe != null and recipe.output != null and recipe.output.output_id == output_id:
			return recipe
	return null


func _get_individual_inventory() -> Dictionary:
	if profile == null:
		return {}
	var available: Dictionary = profile.inventory.duplicate(true)
	# A deployed pad is physically away from inventory and cannot be consumed
	# as a shelter ingredient until the Meeple packs it up.
	if profile.is_item_equipped("sleeping_pad"):
		available["sleeping_pad"] = 0
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	if manager != null:
		var reserved: Dictionary = manager.call("get_reserved_materials", profile)
		for material_id in reserved:
			available[material_id] = maxi(0, int(available.get(material_id, 0)) - int(reserved[material_id]))
	return available

func _output_already_exists(
	recipe: CraftingRecipe,
	individual_inventory: Dictionary,
	requested_quantity: int = 1
) -> bool:
	if recipe.output == null:
		return false
	var target_quantity := maxi(recipe.output.quantity, requested_quantity)
	if recipe.output.output_type == "inventory_item":
		return int(individual_inventory.get(recipe.output.output_id, 0)) >= target_quantity
	if recipe.output.output_type == "world_object":
		var existing_count := 0
		if recipe.output.output_id == "campfire":
			for candidate in get_tree().get_nodes_in_group("campfire"):
				if is_instance_valid(candidate) and not candidate.is_queued_for_deletion():
					existing_count += 1
		else:
			for candidate in get_tree().get_nodes_in_group("crafting_world_object"):
				if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
					continue
				var output_id := str(candidate.get_meta("crafting_output_id", ""))
				if output_id.is_empty() and candidate.has_method("get_output_id"):
					output_id = str(candidate.call("get_output_id"))
				if output_id == recipe.output.output_id:
					existing_count += 1
		return existing_count >= target_quantity
	return false


func _knows_recipe(recipe: CraftingRecipe) -> bool:
	return recipe != null and (recipe.required_knowledge_id.is_empty() or profile.known_recipes.has(recipe.required_knowledge_id))


func _is_busy() -> bool:
	if meeple == null:
		return true
	if not str(meeple.get("active_crafting_job_id")).is_empty():
		return true
	return false


func _has_critical_need() -> bool:
	if state == null:
		return false
	return state.hunger >= 90.0 or state.thirst >= 90.0 or state.fatigue >= 90.0


func _enter_idle() -> void:
	pursuing_material = false
	# Idle means no crafting objective is currently feasible. It does not
	# disable low-priority exploration; need objectives can still take control.
	intentionally_idle = true


func _start_crafting(recipe_id: String) -> void:
	if recipe_id.is_empty():
		_enter_idle()
		return
	if not meeple.has_method("request_crafting_job"):
		_enter_idle()
		return
	var result: Dictionary = meeple.call("request_crafting_job", recipe_id, {
		"placement": {"position": meeple.global_position}
	})
	if not bool(result.get("success", false)):
		var failure := str(result.get("error", "Crafting request failed."))
		if failure != last_failure:
			last_failure = failure
			push_warning("%s could not start %s: %s" % [profile.character_id, recipe_id, failure])
		_enter_idle()
		return
	last_failure = ""
	var job: CraftingJob = result.get("job") as CraftingJob
	if job != null:
		meeple.set("active_crafting_job_id", job.job_id)
		meeple.call("stop_moving")
		var recipe: CraftingRecipe = (world.get("crafting_recipe_registry") as RefCounted).call("get_recipe", recipe_id) as CraftingRecipe
		var label := recipe.display_name if recipe != null else recipe_id.replace("_", " ")
		if community_project_goal_key == "provide_shelter_for_every_member":
			_record_project_activity("Constructing a lean-to shelter" if recipe_id == "lean_to" else "Crafting " + label + " for shelter construction")
		else:
			meeple.call("_record_activity", "Crafting " + label)


func _pursue_material(material_id: String) -> void:
	if material_id.is_empty() or get_tree() == null:
		_enter_idle()
		return
	var target := _find_material_source(material_id)
	if target == null:
		_enter_idle()
		return
	var distance := meeple.global_position.distance_to(target.global_position)
	if distance > INTERACTION_DISTANCE_METRES:
		pursuing_material = true
		if community_project_goal_key == "provide_shelter_for_every_member":
			_record_project_activity("Gathering " + material_id.replace("_", " ") + " for shelter construction")
		meeple.set_movement_enabled(true)
		meeple.set("wander_target", target.global_position)
		meeple.set("wander_clock", decision_interval_seconds + 0.5)
		return
	pursuing_material = false
	meeple.call("stop_moving")
	var knowledge: Node = world.get("world_knowledge") as Node
	if knowledge == null:
		_enter_idle()
		return
	var attempt_key := _source_attempt_key(target, material_id)
	if failed_source_attempts.has(attempt_key):
		_enter_idle()
		return
	var success := false
	if target.is_in_group("resource_pickup"):
		var gathered := int(knowledge.call("attempt_pickup", profile, target, 1 + int(floor(maxf(0.0, float(profile.get_strength()) / 25.0 - 1.0)))))
		success = gathered > 0
		if success:
			meeple.call("refresh_held_item")
			meeple.call("play_action_animation", "gather")
			var gathered_activity := "Collected %d %s for shelter construction" % [gathered, material_id.replace("_", " ")] if community_project_goal_key == "provide_shelter_for_every_member" else "Gathered %d %s" % [gathered, material_id.replace("_", " ")]
			if community_project_goal_key == "provide_shelter_for_every_member":
				_record_project_activity(gathered_activity)
			else:
				meeple.call("_record_activity", gathered_activity)
	else:
		knowledge.call("observe_object", profile, target)
		var strength := float(meeple.call("_get_physical_strength")) if meeple.has_method("_get_physical_strength") else 1.0
		success = bool(knowledge.call("attempt_break", profile, target, strength))
		if success:
			meeple.call("play_action_animation", "break")
			var gathered_activity := "Collected " + material_id.replace("_", " ") + " for shelter construction" if community_project_goal_key == "provide_shelter_for_every_member" else "Gathered raw materials from the environment"
			if community_project_goal_key == "provide_shelter_for_every_member":
				_record_project_activity(gathered_activity)
			else:
				meeple.call("_record_activity", gathered_activity)
	if success:
		var activity := "Gathered " + material_id.replace("_", " ")
		var interest_tags: Array[String] = ["gathering"]
		var materials_used: Array[String] = [material_id]
		meeple.call("_record_experience", activity, interest_tags, CharacterExperience.OutcomeType.SUCCESSFUL, materials_used)
	if not success:
		failed_source_attempts[attempt_key] = {
			"reason": "pickup_rejected" if target.is_in_group("resource_pickup") else "break_rejected",
			"source_instance_id": str(target.get_meta("discovery_instance_id", target.get_instance_id())),
			"material_id": material_id
		}
	meeple.call("resume_moving")


func _record_project_activity(activity: String) -> void:
	if meeple == null or activity.is_empty() or last_project_activity == activity:
		return
	last_project_activity = activity
	meeple.call("_record_activity", activity)


func _source_attempt_key(source: Node3D, material_id: String) -> String:
	var instance_id := str(source.get_meta("discovery_instance_id", source.get_instance_id()))
	var stage := str(source.get_meta("break_stage", "intact"))
	var resistance := float(source.get_meta("break_resistance", 0.0))
	var strength := float(meeple.call("_get_physical_strength")) if meeple.has_method("_get_physical_strength") else 1.0
	return "%s:%s:%s:%.3f:%.3f" % [instance_id, material_id, stage, resistance, strength]


func _find_material_source(material_id: String) -> Node3D:
	var nearest: Node3D
	var nearest_distance := INF
	for candidate in get_tree().get_nodes_in_group("resource_pickup"):
		if not candidate is Node3D or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		var tagged_resources := WorldObjectTagCatalogScript.get_resources(candidate)
		var pickup_material := str(candidate.get_meta("resource_material_id", ""))
		if candidate.has_meta("world_tags"):
			if not tagged_resources.has(material_id) or not WorldObjectTagCatalogScript.has_capability(candidate, "collect"):
				continue
		elif pickup_material != material_id:
			continue
		if failed_source_attempts.has(_source_attempt_key(candidate, material_id)):
			continue
		var distance := meeple.global_position.distance_to((candidate as Node3D).global_position)
		if distance < nearest_distance:
			nearest = candidate as Node3D
			nearest_distance = distance
	if nearest != null:
		return nearest
	for candidate in get_tree().get_nodes_in_group("perceivable"):
		if not candidate is Node3D or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if candidate == meeple or candidate.is_in_group("resource_pickup"):
			continue
		var yields: Dictionary = candidate.get_meta("break_yields", {})
		var type_id := str(candidate.get_meta("object_type_id", ""))
		var is_knockdown_target := type_id == "tree" and str(candidate.get_meta("break_stage", "intact")) == "standing_tree"
		var tagged_resources := WorldObjectTagCatalogScript.get_resources(candidate)
		var can_yield_resource := int(yields.get(material_id, 0)) > 0 or is_knockdown_target
		if not can_yield_resource:
			continue
		# Tags classify candidate sources, while concrete yield metadata and the
		# existing interaction API remain authoritative for actual eligibility.
		if candidate.has_meta("world_tags"):
			if not tagged_resources.has(material_id) or not WorldObjectTagCatalogScript.has_capability(candidate, "break_down"):
				continue
		if material_id == "stone" and not bool(candidate.get_meta("inventory_eligible", false)):
			continue
		# Only materials with an implemented autonomous gathering path are eligible.
		if material_id not in ["stone", "sticks", "plant_fiber", "wood"]:
			continue
		if failed_source_attempts.has(_source_attempt_key(candidate, material_id)):
			continue
		if is_knockdown_target:
			var required_force := float(candidate.get_meta("break_resistance", 0.0))
			var applied_force := float(meeple.call("_get_physical_strength")) if meeple.has_method("_get_physical_strength") else 1.0
			if applied_force < required_force:
				continue
		var distance := meeple.global_position.distance_to((candidate as Node3D).global_position)
		if distance < nearest_distance:
			nearest = candidate as Node3D
			nearest_distance = distance
	return nearest
