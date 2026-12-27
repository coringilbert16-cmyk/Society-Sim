extends Node
## Chooses primitive crafting goals, resolves tool/material dependencies, and
## actively gathers nearby raw materials before requesting world-owned jobs.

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
const PARTICIPATION_RADIUS_METRES := 12.0
const INTERACTION_DISTANCE_METRES := 1.25
const DECISION_INTERVAL_SECONDS := 1.5
const MAX_RECIPE_DEPTH := 8

var meeple: Node3D
var world: Node3D
var profile: CharacterProfile
var state: CharacterState
var decision_clock := 0.0
var last_plan: Dictionary = {}
var last_failure := ""
var pursuing_material := false


func setup(meeple_node: Node3D, world_node: Node3D, character_profile: CharacterProfile, character_state: CharacterState) -> void:
	meeple = meeple_node
	world = world_node
	profile = character_profile
	state = character_state


func update(delta: float) -> void:
	decision_clock -= delta
	if decision_clock > 0.0 or meeple == null or world == null or profile == null:
		return
	decision_clock = DECISION_INTERVAL_SECONDS
	if _is_busy():
		pursuing_material = false
		return
	if _has_critical_need():
		pursuing_material = false
		return
	var plan := evaluate_next_action()
	last_plan = plan.duplicate(true)
	match str(plan.get("action", "wait")):
		"craft":
			_start_crafting(str(plan.get("recipe_id", "")))
		"gather":
			_pursue_material(str(plan.get("material_id", "")))


## Public read-only planner entry point, also used by headless tests.
func evaluate_next_action() -> Dictionary:
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null or profile == null:
		return {"action": "wait", "reason": "crafting_unavailable"}
	var pooled_inventory := _get_nearby_inventory()
	for recipe_id in GOAL_RECIPE_ORDER:
		var recipe: CraftingRecipe = registry.call("get_recipe", recipe_id) as CraftingRecipe
		if recipe == null or not _knows_recipe(recipe):
			continue
		if _output_already_exists(recipe, pooled_inventory):
			continue
		var plan := _resolve_recipe(recipe_id, 1, pooled_inventory, 0)
		if str(plan.get("action", "wait")) in ["craft", "gather"]:
			plan["goal_recipe_id"] = recipe_id
			return plan
	return {"action": "wait", "reason": "no_available_goal"}


func _resolve_recipe(recipe_id: String, requested_quantity: int, pooled_inventory: Dictionary, depth: int) -> Dictionary:
	if depth > MAX_RECIPE_DEPTH:
		return {"action": "wait", "reason": "dependency_depth_exceeded"}
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	var recipe: CraftingRecipe
	if registry != null:
		recipe = registry.call("get_recipe", recipe_id) as CraftingRecipe
	if recipe == null:
		return {"action": "wait", "reason": "recipe_missing", "recipe_id": recipe_id}
	if recipe.output != null and recipe.output.output_type == "inventory_item":
		if int(pooled_inventory.get(recipe.output.output_id, 0)) >= requested_quantity:
			return {"action": "complete", "recipe_id": recipe_id}

	for requirement in recipe.requirements:
		if requirement == null or requirement.requirement_type != "tool":
			continue
		var tool_id := requirement.requirement_id
		var required_count := 1
		if requirement.required_value is int or requirement.required_value is float:
			required_count = maxi(1, int(requirement.required_value))
		if int(profile.inventory.get(tool_id, 0)) >= required_count:
			continue
		if int(pooled_inventory.get(tool_id, 0)) > 0:
			return {"action": "delegate", "reason": "tool_held_by_nearby_meeple", "tool_id": tool_id}
		var tool_recipe := _find_recipe_for_output(tool_id)
		if tool_recipe != null:
			return _resolve_recipe(tool_recipe.recipe_id, required_count, pooled_inventory, depth + 1)
		return {"action": "wait", "reason": "no_recipe_for_required_tool", "tool_id": tool_id}

	for ingredient in recipe.ingredients:
		if ingredient == null:
			continue
		var available := int(pooled_inventory.get(ingredient.material_id, 0))
		var missing := maxi(0, ingredient.quantity - available)
		if missing <= 0:
			continue
		var material_recipe := _find_recipe_for_output(ingredient.material_id)
		if material_recipe != null and material_recipe.recipe_id != recipe_id:
			var dependency_plan := _resolve_recipe(material_recipe.recipe_id, missing, pooled_inventory, depth + 1)
			if str(dependency_plan.get("action", "")) in ["craft", "gather"]:
				return dependency_plan
			if str(dependency_plan.get("action", "")) == "delegate":
				return dependency_plan
		return {"action": "gather", "material_id": ingredient.material_id, "quantity": missing, "for_recipe_id": recipe_id}

	return {"action": "craft", "recipe_id": recipe_id}


func _find_recipe_for_output(output_id: String) -> CraftingRecipe:
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if registry == null:
		return null
	for recipe_id in registry.call("get_recipe_ids"):
		var recipe: CraftingRecipe = registry.call("get_recipe", str(recipe_id)) as CraftingRecipe
		if recipe != null and recipe.output != null and recipe.output.output_id == output_id:
			return recipe
	return null


func _get_nearby_inventory() -> Dictionary:
	var pooled: Dictionary = {}
	if get_tree() == null:
		return pooled
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	for candidate in get_tree().get_nodes_in_group("meeple"):
		if not candidate is Node3D or not is_instance_valid(candidate):
			continue
		if meeple.global_position.distance_to((candidate as Node3D).global_position) > PARTICIPATION_RADIUS_METRES:
			continue
		var candidate_profile: CharacterProfile = candidate.get("character_profile") as CharacterProfile
		if candidate_profile == null:
			continue
		var available := candidate_profile.inventory.duplicate(true)
		if manager != null:
			var reserved: Dictionary = manager.call("get_reserved_materials", candidate_profile)
			for material_id in reserved:
				available[material_id] = maxi(0, int(available.get(material_id, 0)) - int(reserved[material_id]))
		for material_id in available:
			pooled[material_id] = int(pooled.get(material_id, 0)) + maxi(0, int(available[material_id]))
	return pooled


func _output_already_exists(recipe: CraftingRecipe, pooled_inventory: Dictionary) -> bool:
	if recipe.output == null:
		return false
	if recipe.output.output_type == "inventory_item":
		return int(pooled_inventory.get(recipe.output.output_id, 0)) >= recipe.output.quantity
	if recipe.output.output_type == "world_object":
		if recipe.output.output_id == "campfire" and not get_tree().get_nodes_in_group("campfire").is_empty():
			return true
		for candidate in get_tree().get_nodes_in_group("crafting_world_object"):
			if is_instance_valid(candidate) and str(candidate.get_meta("crafting_output_id", "")) == recipe.output.output_id:
				return true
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


func _start_crafting(recipe_id: String) -> void:
	if recipe_id.is_empty() or _recipe_is_active(recipe_id):
		pursuing_material = false
		return
	if not meeple.has_method("request_crafting_job"):
		return
	var result: Dictionary = meeple.call("request_crafting_job", recipe_id, {
		"auto_participate": true,
		"placement": {"position": meeple.global_position}
	})
	if not bool(result.get("success", false)):
		var failure := str(result.get("error", "Crafting request failed."))
		if failure != last_failure:
			last_failure = failure
			push_warning("%s could not start %s: %s" % [profile.character_id, recipe_id, failure])
		return
	last_failure = ""
	var job: CraftingJob = result.get("job") as CraftingJob
	if job != null:
		meeple.set("active_crafting_job_id", job.job_id)
		meeple.call("stop_moving")
		var recipe: CraftingRecipe = (world.get("crafting_recipe_registry") as RefCounted).call("get_recipe", recipe_id) as CraftingRecipe
		var label := recipe.display_name if recipe != null else recipe_id.replace("_", " ")
		meeple.call("_record_activity", "Crafting " + label)


func _recipe_is_active(recipe_id: String) -> bool:
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	if manager == null:
		return false
	for job_id in manager.call("get_active_job_ids"):
		var job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if job != null and job.recipe_id == recipe_id:
			return true
	return false


func _pursue_material(material_id: String) -> void:
	if material_id.is_empty() or get_tree() == null:
		return
	var target := _find_material_source(material_id)
	if target == null:
		pursuing_material = false
		return
	var distance := meeple.global_position.distance_to(target.global_position)
	if distance > INTERACTION_DISTANCE_METRES:
		pursuing_material = true
		meeple.set_movement_enabled(true)
		meeple.set("wander_target", target.global_position)
		meeple.set("wander_clock", DECISION_INTERVAL_SECONDS + 0.5)
		meeple.call("_record_activity", "Gathering " + material_id.replace("_", " "))
		return
	pursuing_material = false
	meeple.call("stop_moving")
	var knowledge: Node = world.get("world_knowledge") as Node
	if knowledge == null:
		meeple.call("resume_moving")
		return
	if target.is_in_group("resource_pickup"):
		var gathered := int(knowledge.call("attempt_pickup", profile, target, 1 + int(floor(maxf(0.0, float(profile.get_strength()) / 25.0 - 1.0)))))
		if gathered > 0:
			meeple.call("refresh_held_item")
			meeple.call("play_action_animation", "gather")
			meeple.call("_record_activity", "Gathered %d %s" % [gathered, material_id.replace("_", " ")])
	else:
		knowledge.call("observe_object", profile, target)
		var strength := float(meeple.call("_get_physical_strength")) if meeple.has_method("_get_physical_strength") else 1.0
		if bool(knowledge.call("attempt_break", profile, target, strength)):
			meeple.call("play_action_animation", "break")
			meeple.call("_record_activity", "Gathered raw materials from the environment")
	meeple.call("resume_moving")


func _find_material_source(material_id: String) -> Node3D:
	var nearest: Node3D
	var nearest_distance := INF
	for candidate in get_tree().get_nodes_in_group("resource_pickup"):
		if not candidate is Node3D or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if str(candidate.get_meta("resource_material_id", "")) != material_id:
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
		if not yields.has(material_id):
			continue
		var type_id := str(candidate.get_meta("object_type_id", ""))
		if material_id == "stone" and (type_id != "rock" or not bool(candidate.get_meta("inventory_eligible", false))):
			continue
		if material_id in ["sticks", "plant_fiber"] and type_id != "berry_bush":
			continue
		if material_id not in ["stone", "sticks", "plant_fiber"]:
			continue
		var distance := meeple.global_position.distance_to((candidate as Node3D).global_position)
		if distance < nearest_distance:
			nearest = candidate as Node3D
			nearest_distance = distance
	return nearest
