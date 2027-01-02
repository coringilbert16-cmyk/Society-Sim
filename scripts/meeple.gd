extends Node3D

const VisionScript = preload("res://scripts/characters/vision.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const MeepleArticulationScript = preload("res://scripts/characters/meeple_articulation.gd")
const MeepleActionAnimationScript = preload("res://scripts/characters/meeple_action_animation.gd")
const MeepleMovementControllerScript = preload("res://scripts/characters/meeple_movement_controller.gd")
const MeepleVisualFactoryScript = preload("res://scripts/characters/meeple_visual_factory.gd")
const MeepleInteractionControllerScript = preload("res://scripts/characters/meeple_interaction_controller.gd")
const MeepleHandheldItemControllerScript = preload("res://scripts/characters/meeple_handheld_item_controller.gd")
const MeepleCraftingBehaviorControllerScript = preload("res://scripts/characters/meeple_crafting_behavior_controller.gd")
const MeepleDecisionControllerScript = preload("res://scripts/characters/meeple_decision_controller.gd")
const MotivationEvaluatorScript = preload("res://scripts/characters/motivation_evaluator.gd")
const MeepleThermalControllerScript = preload("res://scripts/characters/meeple_thermal_controller.gd")
const MeepleLanguageControllerScript = preload("res://scripts/characters/meeple_language_controller.gd")
const WorldObjectTagCatalogScript = preload("res://scripts/world_object_tag_catalog.gd")
const STRENGTH_SCALE_TO_PROTOTYPE_FORCE := 25.0

var vision: Node3D
var world: Node3D
var character_state: CharacterState
var character_profile: CharacterProfile
var wander_target := Vector3.ZERO
var wander_clock := 0.0
var walk_speed := CharacterProfile.DEFAULT_SPEED_METRES_PER_SECOND
var meeple_id := 0
var current_activity: String = ""
var meeple_visual: Node3D
var meeple_model_source := "uninitialized"
var meeple_model_mesh_count := 0
var meeple_articulation: Node
var action_animation_controller: Node
var movement_controller: Node
var interaction_controller: Node
var handheld_item_controller: Node
var handheld_item_sync_clock := 0.0
var crafting_behavior_controller: Node
var decision_controller: Node
var thermal_controller: Node
var language_controller: Node
var is_pursuing_need := false
var is_pursuing_objective := false
var active_crafting_job_id := ""
var crafting_decision_clock := 0.0
var resting_by_fire := false
var warming_by_fire := false
var sleeping := false
var rest_pose := "standing"
var fatigue_activity_override := ""
var fatigue_activity_override_remaining := 0.0
var last_fire_crafting_failure := ""


## Optional initial_traits lets callers assign distinct innate values to each individual.
func setup(world_node: Node3D, spawn: Vector3, id: int, initial_traits: Dictionary = {}, initial_drives: Dictionary = {}) -> void:
	add_to_group("perceivable")
	add_to_group("meeple")
	world = world_node
	meeple_id = id
	position = spawn
	character_state = CharacterState.new()
	character_profile = CharacterProfile.new()
	character_profile.character_id = "meeple_%02d" % (id + 1)
	character_profile.display_name = "Meeple %02d" % (id + 1)
	if world_node != null and world_node.has_method("initialize_meeple_crafting_knowledge"):
		world_node.call("initialize_meeple_crafting_knowledge", character_profile)
	var trait_rng := RandomNumberGenerator.new()
	trait_rng.randomize()
	character_state.required_sleep_hours = trait_rng.randf_range(6.0, 8.0)
	var generated_traits: Dictionary = TraitGenerator.generate_trait_set(trait_rng)
	for trait_id in initial_traits:
		generated_traits[trait_id] = initial_traits[trait_id]
	if not character_profile.set_innate_traits(generated_traits):
		push_error("Invalid innate trait values supplied for %s" % character_profile.character_id)
	var generated_drives: Dictionary = MotivationEvaluatorScript.generate_drive_set(trait_rng)
	for drive_id in initial_drives:
		generated_drives[drive_id] = initial_drives[drive_id]
	if not character_profile.set_innate_drives(generated_drives):
		push_error("Invalid innate drive values supplied for %s" % character_profile.character_id)
	walk_speed = character_profile.get_speed()
	thermal_controller = MeepleThermalControllerScript.new()
	thermal_controller.name = "MeepleThermalController"
	add_child(thermal_controller)
	thermal_controller.call("configure", world, character_state, character_profile)
	set_meta("object_type_id", "meeple")
	set_meta("discovery_instance_id", character_profile.character_id)
	set_meta("goal_value", 55.0)
	WorldObjectTagCatalogScript.apply(self, "meeple")
	set_meta("observation_data", {"visible_form": "A living individual"})
	_create_appearance()
	# Resolve the spawn position immediately so newly created Meeples cannot
	# begin inside another individual's personal space.
	if movement_controller != null and is_inside_tree():
		global_position = movement_controller.call("resolve_separation_position", global_position)
		global_position.y = world.get_terrain_height(global_position.x, global_position.z)
	handheld_item_controller = MeepleHandheldItemControllerScript.new()
	handheld_item_controller.name = "MeepleHandheldItemController"
	add_child(handheld_item_controller)
	handheld_item_controller.call("setup", meeple_visual, character_profile, world, self)
	crafting_behavior_controller = MeepleCraftingBehaviorControllerScript.new()
	crafting_behavior_controller.name = "MeepleCraftingBehaviorController"
	add_child(crafting_behavior_controller)
	crafting_behavior_controller.call("setup", self, world, character_profile, character_state)
	_create_click_target()
	vision = VisionScript.new() as Node3D
	vision.name = "Vision"
	add_child(vision)
	vision.call("configure_schedule", character_profile.character_id)
	interaction_controller = MeepleInteractionControllerScript.new()
	interaction_controller.name = "MeepleInteractionController"
	add_child(interaction_controller)
	interaction_controller.call("setup", self, vision, world, character_profile, character_state)
	language_controller = MeepleLanguageControllerScript.new()
	language_controller.name = "MeepleLanguageController"
	add_child(language_controller)
	language_controller.call("setup", self, character_profile)
	decision_controller = MeepleDecisionControllerScript.new()
	decision_controller.name = "MeepleDecisionController"
	add_child(decision_controller)
	decision_controller.call("setup", self, world, vision, character_profile, character_state)
	_choose_new_target()
	_record_activity("Entered the world")


func _process(delta: float) -> void:
	character_state.advance_time(delta)
	if decision_controller != null and decision_controller.has_method("update_survival_override"):
		decision_controller.call("update_survival_override", delta)
	var crafting_in_progress := _sync_active_crafting_job()
	if sleeping:
		set_movement_enabled(false)
	elif crafting_in_progress:
		set_movement_enabled(false)
	elif _update_fire_rest(delta):
		pass
	else:
		if decision_controller != null:
			decision_controller.call("update", delta)
		var pursuing_material := crafting_behavior_controller != null and bool(crafting_behavior_controller.get("pursuing_material"))
		wander_clock -= delta
		if not pursuing_material and not is_pursuing_need and not is_pursuing_objective and (wander_clock <= 0.0 or Vector2(position.x, position.z).distance_to(Vector2(wander_target.x, wander_target.z)) < 1.5):
			_choose_new_target()
		if movement_controller != null:
			movement_controller.call("update_hopping_movement", delta, wander_target)
	_update_fatigue(delta, crafting_in_progress)
	if interaction_controller != null:
		interaction_controller.call("update", delta)
	handheld_item_sync_clock -= delta
	if handheld_item_sync_clock <= 0.0:
		handheld_item_sync_clock = 0.25
		if handheld_item_controller != null:
			handheld_item_controller.call("sync_inventory")
			handheld_item_controller.call("update_environmental_equipment")
	if crafting_behavior_controller != null:
		crafting_behavior_controller.call("update", delta)


func _update_fatigue(delta: float, crafting_in_progress: bool) -> void:
	if character_state == null:
		return
	fatigue_activity_override_remaining = maxf(0.0, fatigue_activity_override_remaining - delta)
	if fatigue_activity_override_remaining <= 0.0:
		fatigue_activity_override = ""
	var activity := "idle"
	if not fatigue_activity_override.is_empty():
		activity = fatigue_activity_override
	elif crafting_in_progress:
		activity = "crafting"
	elif movement_controller != null and bool(movement_controller.call("is_moving", wander_target)):
		activity = "walking"
	var basic_resting := decision_controller != null and bool(decision_controller.get("resting"))
	var sleep_quality_multiplier := 0.6 if rest_pose == "sitting" else 1.0
	if character_profile != null and character_profile.is_item_equipped("sleeping_pad"):
		sleep_quality_multiplier *= 1.5
	if (basic_resting or resting_by_fire or sleeping) and world != null and world.has_method("get_shelter_protection_factor"):
		var shelter_factor := clampf(float(world.call("get_shelter_protection_factor", global_position)), 0.0, 1.0)
		sleep_quality_multiplier *= 1.0 + 0.25 * shelter_factor
	character_state.advance_fatigue(
		delta,
		activity,
		character_profile.get_endurance() if character_profile != null else 50,
		basic_resting or resting_by_fire or sleeping,
		resting_by_fire,
		sleeping,
		sleep_quality_multiplier,
		character_profile.get_strength() if character_profile != null else 50,
		character_profile.get_constitution() if character_profile != null else 50
	)
	if sleeping and character_state.can_wake_from_sleep():
		stop_sleeping()
		if decision_controller != null:
			decision_controller.call("_clear_objective")
	elif not sleeping and character_state.fatigue >= 100.0:
		# Exhaustion overrides every activity: collapse and sleep in place.
		start_sleeping(true)
	if character_profile != null:
		character_profile.set_meta("fatigue_performance_multiplier", get_fatigue_performance_multiplier())


## Explicit sleep-state API. Autonomous sleep duration and pose quality are tracked;
## circadian schedules and environmental interruptions remain future work.
func start_sleeping(force_lying: bool = false) -> void:
	if sleeping:
		return
	sleeping = true
	resting_by_fire = false
	warming_by_fire = false
	stop_moving()
	deploy_sleeping_pad()
	if force_lying:
		set_rest_pose("lying_side" if randf() < 0.5 else "lying_back")
	else:
		var pose_roll := randf()
		set_rest_pose("sitting" if pose_roll < 0.2 else ("lying_back" if pose_roll < 0.6 else "lying_side"))
	_record_activity("Sleeping")


func set_rest_pose(pose: String) -> void:
	if pose not in ["standing", "sitting", "lying_back", "lying_side"]:
		return
	rest_pose = pose
	if meeple_visual == null:
		return
	meeple_visual.rotation = Vector3.ZERO
	match pose:
		"sitting":
			if meeple_articulation != null:
				meeple_articulation.call("set_waist", 70.0, 0.25)
		"lying_back":
			if meeple_articulation != null:
				meeple_articulation.call("return_to_neutral", 0.2)
			meeple_visual.rotation.x = PI * 0.5
		"lying_side":
			if meeple_articulation != null:
				meeple_articulation.call("return_to_neutral", 0.2)
			meeple_visual.rotation.z = PI * 0.5
		_:
			if meeple_articulation != null:
				meeple_articulation.call("return_to_neutral", 0.2)


func stop_sleeping() -> void:
	if not sleeping:
		return
	sleeping = false
	set_rest_pose("standing")
	if character_state != null:
		character_state.begin_new_waking_period()
	stow_sleeping_pad()
	if action_animation_controller != null:
		action_animation_controller.call("play", "rest")
	_record_activity("Woke up")
	resume_moving()


## Allows current and future action systems to classify a sustained activity.
## Supported values are idle, walking, running, crafting, tool_use, heavy_physical.
func deploy_sleeping_pad() -> bool:
	if handheld_item_controller == null:
		return false
	var deployed := bool(handheld_item_controller.call("deploy_sleeping_pad"))
	if deployed:
		_record_activity("Unrolled sleeping mat")
	return deployed


func stow_sleeping_pad() -> void:
	if handheld_item_controller != null:
		handheld_item_controller.call("stow_sleeping_pad")


func set_fatigue_activity(activity: String, duration_seconds: float = 0.0) -> void:
	var allowed := ["idle", "walking", "running", "crafting", "tool_use", "heavy_physical"]
	if activity not in allowed:
		return
	fatigue_activity_override = "" if activity == "idle" else activity
	fatigue_activity_override_remaining = duration_seconds if duration_seconds > 0.0 else INF


func set_movement_enabled(enabled: bool) -> void:
	if movement_controller != null:
		movement_controller.call("set_movement_enabled", enabled)


func stop_moving() -> void:
	set_movement_enabled(false)
	wander_target = global_position


func resume_moving() -> void:
	set_movement_enabled(true)
	_choose_new_target()


func _sync_active_crafting_job() -> bool:
	if world == null or character_profile == null:
		return false
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	if manager == null:
		return false
	var profile_id := character_profile.character_id
	if not active_crafting_job_id.is_empty():
		var current_job: CraftingJob = manager.call("get_job", active_crafting_job_id) as CraftingJob
		if current_job != null and current_job.state in ["in_progress", "waiting_for_participants", "waiting_for_resources", "interrupted"]:
			var participant_state := str(current_job.participant_states.get(profile_id, "active"))
			if participant_state == "active":
				return true
			if participant_state == "interrupted":
				if is_pursuing_need:
					return false
				var resume_context := current_job.output_context.duplicate(true)
				var resume_result: Dictionary = manager.call("resume_participant", current_job.job_id, profile_id, resume_context)
				if bool(resume_result.get("success", false)):
					return true
				return false
		if current_job != null and current_job.state == "completed":
			var completed_registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
			var completed_recipe: CraftingRecipe
			if completed_registry != null:
				completed_recipe = completed_registry.call("get_recipe", current_job.recipe_id) as CraftingRecipe
			var completed_label := completed_recipe.display_name if completed_recipe != null else current_job.recipe_id.replace("_", " ")
			_record_activity("Completed crafting " + completed_label)
		active_crafting_job_id = ""
		set_movement_enabled(true)
	for job_id in manager.call("get_active_job_ids"):
		var job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if job == null or not job.participant_ids.has(profile_id):
			continue
		if job.state in ["in_progress", "waiting_for_participants", "waiting_for_resources", "interrupted"]:
			var participant_state := str(job.participant_states.get(profile_id, "active"))
			if participant_state != "active":
				continue
			active_crafting_job_id = job.job_id
			var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
			var recipe: CraftingRecipe
			if registry != null:
				recipe = registry.call("get_recipe", job.recipe_id) as CraftingRecipe
			_record_activity("Crafting " + (recipe.display_name if recipe != null else job.recipe_id.replace("_", " ")))
			return true
	return false


func _update_fire_rest(_delta: float) -> bool:
	if character_state == null or movement_controller == null or get_tree() == null:
		return false
	var nearby_fire := false
	for fire in get_tree().get_nodes_in_group("campfire"):
		if not is_instance_valid(fire) or not fire is Node3D:
			continue
		if global_position.distance_to((fire as Node3D).global_position) > 4.5:
			continue
		var visual := fire.find_child("CampfireVisual", true, false)
		if visual == null or not bool(visual.get("lit")):
			continue
		nearby_fire = true
		break
	var needs_warmth := character_state.cold_stress >= 10.0 or character_state.exposure >= 25.0
	var needs_rest := CharacterState.should_rest_by_fire(character_state.fatigue, resting_by_fire)
	if nearby_fire and (needs_rest or needs_warmth):
		stop_moving()
		if needs_rest:
			warming_by_fire = false
			if not resting_by_fire:
				resting_by_fire = true
				deploy_sleeping_pad()
				set_rest_pose("lying_back" if randf() < 0.5 else "lying_side")
				_record_activity("Resting by the fire")
		else:
			# Warmth alone is not a reason to remain lying down once fatigue
			# has recovered. Stay beside the fire standing until warm enough.
			if resting_by_fire:
				resting_by_fire = false
				stow_sleeping_pad()
				set_rest_pose("standing")
			if not warming_by_fire:
				warming_by_fire = true
				_record_activity("Warming up by the fire")
		return true
	if resting_by_fire or warming_by_fire:
		resting_by_fire = false
		warming_by_fire = false
		stow_sleeping_pad()
		set_rest_pose("standing")
		resume_moving()
	return false


## Compatibility entry point retained for the existing campfire behavior test.
## Campfire construction is a solo recipe; nearby inventories are never pooled.
## Live autonomous recipe selection is owned by MeepleCraftingBehaviorController.
func _consider_fire_crafting(delta: float) -> void:
	crafting_decision_clock -= delta
	if crafting_decision_clock > 0.0 or world == null or character_profile == null:
		return
	crafting_decision_clock = 2.0
	if not get_tree().get_nodes_in_group("campfire").is_empty():
		return
	var manager: RefCounted = world.get("crafting_job_manager") as RefCounted
	var registry: RefCounted = world.get("crafting_recipe_registry") as RefCounted
	if manager == null or registry == null:
		return
	for job_id in manager.call("get_active_job_ids"):
		var active_job: CraftingJob = manager.call("get_job", str(job_id)) as CraftingJob
		if active_job != null and active_job.recipe_id == "primitive_campfire":
			return
	var recipe: CraftingRecipe = registry.call("get_recipe", "primitive_campfire") as CraftingRecipe
	if recipe == null or not character_profile.known_recipes.has(recipe.required_knowledge_id):
		return
	for ingredient in recipe.ingredients:
		if ingredient == null or int(character_profile.inventory.get(ingredient.material_id, 0)) < ingredient.quantity:
			return
	var result := request_crafting_job("primitive_campfire")
	if bool(result.get("success", false)):
		last_fire_crafting_failure = ""
		var job: CraftingJob = result.get("job") as CraftingJob
		if job != null:
			active_crafting_job_id = job.job_id
			stop_moving()
	else:
		var failure_reason := str(result.get("error", "Unknown crafting-start failure"))
		if failure_reason != last_fire_crafting_failure:
			last_fire_crafting_failure = failure_reason
			push_warning("%s could not start primitive campfire: %s" % [character_profile.character_id, failure_reason])

## Starts a deliberate crafting request through the world-owned crafting subsystem.
func request_crafting_job(recipe_id: String, context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("request_crafting_job"):
		return {"success": false, "error": "Crafting is unavailable in this world."}
	var result: Dictionary = world.call("request_crafting_job", character_profile, recipe_id, context)
	if bool(result.get("success", false)):
		_record_activity("Started crafting " + recipe_id.replace("_", " "))
	return result



func join_crafting_job(job_id: String, context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("join_crafting_job"):
		return {"success": false, "error": "Crafting participation is unavailable in this world."}
	var result: Dictionary = world.call("join_crafting_job", character_profile, job_id, context)
	if bool(result.get("success", false)):
		_record_activity("Joined crafting job")
	return result


func leave_crafting_job(job_id: String, reason: String = "Participant left") -> bool:
	if world == null or character_profile == null or not world.has_method("leave_crafting_job"):
		return false
	var left := bool(world.call("leave_crafting_job", character_profile, job_id, reason))
	if left:
		_record_activity("Left crafting job")
	return left


func interrupt_crafting_job(job_id: String, reason: String = "Participant interrupted") -> bool:
	if world == null or character_profile == null or not world.has_method("interrupt_crafting_job_participant"):
		return false
	var interrupted := bool(world.call("interrupt_crafting_job_participant", character_profile, job_id, reason))
	if interrupted:
		_record_activity("Interrupted crafting work")
	return interrupted


func resume_crafting_job_participation(job_id: String, context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("resume_crafting_job_participant"):
		return {"success": false, "error": "Crafting participation is unavailable in this world."}
	var result: Dictionary = world.call("resume_crafting_job_participant", character_profile, job_id, context)
	if bool(result.get("success", false)):
		_record_activity("Resumed crafting work")
	return result


func get_crafting_experimentation_interest(context: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("get_crafting_experimentation_interest"):
		return {"score": 0.0, "should_experiment": false, "reason": "learning_service_unavailable"}
	return world.call("get_crafting_experimentation_interest", character_profile, context)


func record_crafting_experiment(ingredients: Dictionary, method_id: String, evidence: Dictionary = {}) -> Dictionary:
	if world == null or character_profile == null or not world.has_method("record_crafting_experiment"):
		return {"success": false, "error": "Crafting learning is unavailable in this world."}
	var result: Dictionary = world.call("record_crafting_experiment", character_profile, ingredients, method_id, evidence)
	if bool(result.get("success", false)):
		if bool(result.get("discovered", false)):
			_record_activity("Discovered " + str(result.get("recipe_id", "a crafting recipe")).replace("_", " "))
		else:
			_record_activity("Experimented with crafting materials")
	return result


func play_action_animation(action: String) -> void:
	if action in ["break", "gather", "swing", "use_tool", "tool_use", "strike", "block", "dodge", "jump", "climb"]:
		fatigue_activity_override = "tool_use" if action in ["break", "gather", "swing", "use_tool", "tool_use"] else "heavy_physical"
		fatigue_activity_override_remaining = maxf(fatigue_activity_override_remaining, 0.8)
	if action_animation_controller != null:
		action_animation_controller.call("play", action)


func refresh_held_item() -> void:
	if handheld_item_controller != null:
		handheld_item_controller.call("sync_inventory", true)


func use_held_item(action: String, item_id: String = "") -> Dictionary:
	if handheld_item_controller == null:
		return {"success": false, "error": "Held-item controller is unavailable."}
	var result: Dictionary = handheld_item_controller.call("begin_use", item_id)
	if bool(result.get("success", false)):
		play_action_animation(action)
	return result


func finish_using_held_item() -> void:
	if handheld_item_controller != null:
		handheld_item_controller.call("end_use")


func drop_held_item(item_id: String = "") -> bool:
	if handheld_item_controller == null:
		return false
	return bool(handheld_item_controller.call("drop_held_item", item_id))


func get_fatigue_performance_multiplier() -> float:
	if character_state == null:
		return 1.0
	return CharacterState.get_fatigue_performance_multiplier(character_state.fatigue)


func _get_physical_strength() -> float:
	return float(character_profile.get_strength()) / STRENGTH_SCALE_TO_PROTOTYPE_FORCE * get_fatigue_performance_multiplier()


func _record_experience(
	activity_description: String,
	interest_tags: Array,
	outcome_type: int = CharacterExperience.OutcomeType.SUCCESSFUL,
	materials_used: Array = [],
	participants: Array = []
) -> bool:
	if character_profile == null:
		return false
	var experience := CharacterExperience.new()
	experience.activity_description = activity_description
	for tag in interest_tags:
		experience.interest_tags.append(str(tag))
	experience.outcome_type = outcome_type
	for material_id in materials_used:
		experience.materials_used.append(str(material_id))
	for participant_id in participants:
		experience.participants.append(str(participant_id))
	return character_profile.add_experience_record(experience)


func _record_activity(activity: String) -> void:
	if character_profile == null or activity == current_activity:
		return
	current_activity = activity
	character_profile.activity_history.append({
		"activity": activity,
		"recorded_at_unix": int(Time.get_unix_time_from_system())
	})
	while character_profile.activity_history.size() > 100:
		character_profile.activity_history.pop_front()


func _choose_new_target() -> void:
	wander_clock = randf_range(3.0, 8.0)
	wander_target = Vector3(
		clampf(position.x + randf_range(-12.0, 12.0), -55.0, 55.0),
		0.0,
		clampf(position.z + randf_range(-10.0, 10.0), -27.0, 27.0)
	)
	_record_activity("Wandering")


func _create_click_target() -> void:
	var click_area := Area3D.new()
	click_area.name = "MeepleClickTarget"
	click_area.collision_layer = 2
	click_area.collision_mask = 0
	click_area.monitoring = false
	click_area.monitorable = true
	add_child(click_area)

	var hit_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.62
	capsule.height = 2.35
	hit_shape.shape = capsule
	hit_shape.position.y = 1.15
	click_area.add_child(hit_shape)


func _create_appearance() -> void:
	var visual_factory: RefCounted = MeepleVisualFactoryScript.new()
	var visual_result: Dictionary = visual_factory.call("create_visual")
	var visual := visual_result.get("visual") as Node3D
	if visual == null:
		return
	meeple_model_source = str(visual_result.get("source", "unknown"))
	meeple_model_mesh_count = int(visual_result.get("mesh_count", 0))
	meeple_visual = visual
	add_child(visual)

	# The imported model has named skeleton bones. The fallback is a static
	# primitive model and intentionally does not create a skeleton controller.
	if bool(visual_result.get("has_skeleton", false)):
		meeple_articulation = MeepleArticulationScript.new()
		meeple_articulation.name = "MeepleArticulation"
		visual.add_child(meeple_articulation)
	action_animation_controller = MeepleActionAnimationScript.new()
	action_animation_controller.name = "MeepleActionAnimation"
	add_child(action_animation_controller)
	action_animation_controller.call("setup", meeple_articulation)
	movement_controller = MeepleMovementControllerScript.new()
	movement_controller.name = "MeepleMovementController"
	add_child(movement_controller)
	movement_controller.call("setup", self, world, meeple_visual, meeple_articulation, action_animation_controller, walk_speed)


func get_model_diagnostics() -> Dictionary:
	var mesh_bounds := AABB()
	var has_mesh_bounds := false
	var visible_mesh_count := 0
	if meeple_visual != null and is_instance_valid(meeple_visual):
		for candidate in meeple_visual.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := candidate as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			if mesh_instance.is_visible_in_tree():
				visible_mesh_count += 1
			var world_bounds := _get_mesh_world_bounds(mesh_instance)
			if not has_mesh_bounds:
				mesh_bounds = world_bounds
				has_mesh_bounds = true
			else:
				mesh_bounds = mesh_bounds.merge(world_bounds)
	return {
		"source": meeple_model_source,
		"mesh_count": meeple_model_mesh_count,
		"visible_mesh_count": visible_mesh_count,
		"visual_valid": meeple_visual != null and is_instance_valid(meeple_visual),
		"visual_visible_in_tree": meeple_visual != null and is_instance_valid(meeple_visual) and meeple_visual.is_visible_in_tree(),
		"has_world_bounds": has_mesh_bounds,
		"world_bounds_position": mesh_bounds.position if has_mesh_bounds else Vector3.ZERO,
		"world_bounds_size": mesh_bounds.size if has_mesh_bounds else Vector3.ZERO,
		"world_bounds_center": mesh_bounds.get_center() if has_mesh_bounds else Vector3.ZERO
	}


func _get_mesh_world_bounds(mesh_instance: MeshInstance3D) -> AABB:
	var local_bounds: AABB = mesh_instance.get_aabb()
	var world_transform: Transform3D = mesh_instance.global_transform
	var first_corner := world_transform * local_bounds.position
	var world_bounds := AABB(first_corner, Vector3.ZERO)
	for x in [0, 1]:
		for y in [0, 1]:
			for z in [0, 1]:
				var corner := local_bounds.position + Vector3(
					local_bounds.size.x * float(x),
					local_bounds.size.y * float(y),
					local_bounds.size.z * float(z)
				)
				world_bounds = world_bounds.expand(world_transform * corner)
	return world_bounds


