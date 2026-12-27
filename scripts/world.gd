extends Node3D

const MeepleScript = preload("res://scripts/meeple.gd")
const VoxelTerrainScript: Script = preload("res://scripts/voxel_terrain.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const WorldTerrainGeneratorScript = preload("res://scripts/world_terrain_generator.gd")
const WorldStateStoreScript = preload("res://scripts/world_state_store.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const WorldInterestControllerScript = preload("res://scripts/world_interest_controller.gd")
const WorldStreamingSchedulerScript = preload("res://scripts/world_streaming_scheduler.gd")
const WorldTerrainRendererScript = preload("res://scripts/world_hex_terrain_renderer.gd")
const WorldEnvironmentFactoryScript = preload("res://scripts/world_environment_factory.gd")
const WorldEnvironmentDataCacheScript = preload("res://scripts/world_environment_data_cache.gd")
const WorldGenerationScript = preload("res://scripts/world_generation.gd")
const WorldPerceptionIndexScript = preload("res://scripts/world_perception_index.gd")
const CraftingRecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const CraftingKnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const CraftingLearningServiceScript = preload("res://scripts/crafting/crafting_learning_service.gd")
const CraftingEligibilityEvaluatorScript = preload("res://scripts/crafting/crafting_eligibility_evaluator.gd")
const CraftingMethodRegistryScript = preload("res://scripts/crafting/crafting_method_registry.gd")
const BasicTimedCraftingMethodScript = preload("res://scripts/crafting/basic_timed_crafting_method.gd")
const CraftingJobManagerScript = preload("res://scripts/crafting/crafting_job_manager.gd")
const CraftingOutputHandlerRegistryScript = preload("res://scripts/crafting/crafting_output_handler_registry.gd")
const CraftingInventoryOutputHandlerScript = preload("res://scripts/crafting/crafting_inventory_output_handler.gd")
const CraftingWorldObjectOutputHandlerScript = preload("res://scripts/crafting/crafting_world_object_output_handler.gd")
const WORLD_SEED := 481516


var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Optional per-meeple innate trait dictionaries, indexed by meeple spawn order.
@export_range(1, 100, 1) var initial_meeple_count: int = 5
@export var meeple_trait_profiles: Array[Dictionary] = []
var world_knowledge: Node
var crafting_recipe_registry: RefCounted
var crafting_knowledge: RefCounted
var crafting_learning_service: RefCounted
var crafting_method_registry: RefCounted
var crafting_job_manager: RefCounted
var crafting_output_handler_registry: RefCounted
var world_camera: Camera3D
var voxel_terrain: Node3D
var visibility_reconcile_clock := 0.0
var interest_controller: RefCounted
var terrain_generator: RefCounted
var world_state_store: Node
var streaming_scheduler: RefCounted
@export_range(1, 24, 1) var reveal_radius_hexes: int = 6
@export_range(1, 32, 1) var streaming_max_requests_per_frame: int = 8
@export_range(100, 10000, 100) var streaming_budget_usec_per_frame: int = 2500
@export_range(100, 10000, 100) var terrain_render_budget_usec_per_frame: int = 2000
@export_range(1, 16, 1) var terrain_render_max_updates_per_frame: int = 2
var terrain_renderer: Node3D
var environment_factory: RefCounted
var environment_data_cache: RefCounted
var perception_index: RefCounted = WorldPerceptionIndexScript.new()
var cell_object_nodes: Dictionary = {}
var starting_berry_bush_nodes: Array[Node3D] = []
var starting_tree_nodes: Array[Node3D] = []
var persistent_tree_nodes_by_id: Dictionary = {}
var persistent_berry_bush_nodes_by_id: Dictionary = {}
var persistent_rock_nodes_by_id: Dictionary = {}
var performance_metrics: Dictionary = {}
var diagnostic_label: Label
var runtime_diagnostic_clock := 0.0
const RUNTIME_DIAGNOSTIC_INTERVAL := 2.0


func _ready() -> void:
	rng.seed = WORLD_SEED
	terrain_generator = WorldTerrainGeneratorScript.new()
	terrain_generator.call("configure", WORLD_SEED)
	interest_controller = WorldInterestControllerScript.new()
	streaming_scheduler = WorldStreamingSchedulerScript.new()
	environment_data_cache = WorldEnvironmentDataCacheScript.new()
	world_state_store = WorldStateStoreScript.new() as Node
	world_state_store.name = "WorldStateStore"
	add_child(world_state_store)
	environment_factory = WorldEnvironmentFactoryScript.new()
	environment_factory.call("configure", world_state_store)
	world_knowledge = WorldKnowledgeScript.new() as Node
	world_knowledge.name = "WorldKnowledge"
	add_child(world_knowledge)
	_setup_crafting()
	_setup_lighting()
	_create_meeples()
	_setup_camera()
	_create_terrain_renderer()
	_create_runtime_diagnostic_overlay()


func _setup_crafting() -> void:
	crafting_recipe_registry = CraftingRecipeRegistryScript.new()
	crafting_knowledge = CraftingKnowledgeScript.new()
	crafting_learning_service = CraftingLearningServiceScript.new()
	var recipe_paths: Array[String] = ["res://data/recipes/primitive_campfire.tres"]
	var result: Dictionary = crafting_recipe_registry.call("register_recipe_resources", recipe_paths)
	if not bool(result.get("success", false)):
		push_error("Crafting recipe registration failed: %s" % str(result.get("errors", [])))
	crafting_learning_service.call("configure", crafting_recipe_registry, crafting_knowledge)
	crafting_method_registry = CraftingMethodRegistryScript.new()
	var fire_making_method: RefCounted = BasicTimedCraftingMethodScript.new()
	crafting_method_registry.call("register_method", fire_making_method)
	crafting_output_handler_registry = CraftingOutputHandlerRegistryScript.new()
	crafting_output_handler_registry.call("register_handler", CraftingInventoryOutputHandlerScript.new())
	crafting_output_handler_registry.call("register_handler", CraftingWorldObjectOutputHandlerScript.new())
	crafting_job_manager = CraftingJobManagerScript.new()
	crafting_job_manager.call("configure", crafting_recipe_registry, CraftingEligibilityEvaluatorScript.new(), crafting_method_registry, crafting_output_handler_registry, self)


## Applies recipe definitions marked as universal starting knowledge to one individual.
func initialize_meeple_crafting_knowledge(profile: CharacterProfile) -> void:
	if profile == null or crafting_recipe_registry == null or crafting_knowledge == null:
		return
	var recipe_ids: PackedStringArray = crafting_recipe_registry.call("get_recipe_ids")
	for recipe_id in recipe_ids:
		var recipe: CraftingRecipe = crafting_recipe_registry.call("get_recipe", recipe_id) as CraftingRecipe
		if recipe != null and recipe.initially_known_by_all:
			crafting_knowledge.call("grant_recipe", profile, recipe.recipe_id, recipe.initial_knowledge_source)


func request_crafting_job(profile: CharacterProfile, recipe_id: String, context: Dictionary = {}) -> Dictionary:
	if profile == null or crafting_job_manager == null or crafting_recipe_registry == null:
		return {"success": false, "error": "Crafting services are not initialized."}
	var recipe: CraftingRecipe = crafting_recipe_registry.call("get_recipe", recipe_id) as CraftingRecipe
	if recipe == null:
		return {"success": false, "error": "Unknown recipe ID: %s" % recipe_id}
	var job_context := context.duplicate(true)
	var placement: Dictionary = job_context.get("placement", {})
	if not placement.has("position"):
		placement["position"] = _get_profile_world_position(profile)
	job_context["placement"] = placement
	return crafting_job_manager.call("start_job", profile, recipe, job_context)


func get_crafting_experimentation_interest(profile: CharacterProfile, context: Dictionary = {}) -> Dictionary:
	if crafting_learning_service == null:
		return {"score": 0.0, "should_experiment": false, "reason": "learning_service_unavailable"}
	return crafting_learning_service.call("get_experimentation_interest", profile, context)


func record_crafting_experiment(profile: CharacterProfile, ingredients: Dictionary, method_id: String, evidence: Dictionary = {}) -> Dictionary:
	if crafting_learning_service == null:
		return {"success": false, "error": "Crafting learning service is unavailable."}
	return crafting_learning_service.call("record_experiment", profile, ingredients, method_id, evidence)


func learn_crafting_recipe_by_observation(observer: CharacterProfile, demonstrator: CharacterProfile, recipe_id: String, evidence: Dictionary = {}) -> Dictionary:
	if crafting_learning_service == null:
		return {"success": false, "error": "Crafting learning service is unavailable."}
	return crafting_learning_service.call("learn_by_observation", observer, demonstrator, recipe_id, evidence)


func teach_crafting_recipe(teacher: CharacterProfile, learner: CharacterProfile, recipe_id: String, evidence: Dictionary = {}) -> Dictionary:
	if crafting_learning_service == null:
		return {"success": false, "error": "Crafting learning service is unavailable."}
	return crafting_learning_service.call("teach_recipe", teacher, learner, recipe_id, evidence)


func share_crafting_recipe(source_profile: CharacterProfile, recipient_profile: CharacterProfile, recipe_id: String, evidence: Dictionary = {}) -> Dictionary:
	if crafting_learning_service == null:
		return {"success": false, "error": "Crafting learning service is unavailable."}
	return crafting_learning_service.call("share_recipe", source_profile, recipient_profile, recipe_id, evidence)


func learn_crafting_recipe_from_experience(profile: CharacterProfile, recipe_id: String, experience_id: String) -> Dictionary:
	if crafting_learning_service == null:
		return {"success": false, "error": "Crafting learning service is unavailable."}
	return crafting_learning_service.call("learn_from_experience", profile, recipe_id, experience_id)


func create_persistent_crafting_world_object(output_id: String, position: Vector3, configuration: Dictionary = {}) -> String:
	if world_state_store == null or environment_factory == null:
		return ""
	var record: Dictionary = world_state_store.call("create_persistent_world_object", output_id, position, configuration)
	if record.is_empty():
		return ""
	var object := create_environment_object(self, record)
	if object == null:
		world_state_store.call("remove_persistent_world_object", str(record.get("id", "")))
		return ""
	_track_cell_object(WorldHexGridScript.world_to_hex(position), object)
	return str(record.get("id", ""))


func _get_profile_world_position(profile: CharacterProfile) -> Vector3:
	if profile == null or not is_inside_tree():
		return Vector3.ZERO
	for meeple in get_tree().get_nodes_in_group("meeple"):
		if meeple is Node and meeple.get("character_profile") == profile:
			return (meeple as Node3D).global_position
	return Vector3.ZERO


func get_crafting_persistence_snapshot() -> Dictionary:
	if crafting_job_manager == null:
		return {"version": 1, "next_job_number": 1, "jobs": []}
	return crafting_job_manager.call("get_persistence_snapshot")


func restore_crafting_persistence_snapshot(snapshot: Dictionary, profiles: Dictionary) -> Dictionary:
	if crafting_job_manager == null:
		return {"success": false, "restored_count": 0, "errors": ["Crafting job manager is not initialized."]}
	return crafting_job_manager.call("restore_persistence_snapshot", snapshot, profiles)


func get_crafting_job(job_id: String) -> CraftingJob:
	if crafting_job_manager == null:
		return null
	return crafting_job_manager.call("get_job", job_id) as CraftingJob


func join_crafting_job(profile: CharacterProfile, job_id: String, context: Dictionary = {}) -> Dictionary:
	if profile == null or crafting_job_manager == null:
		return {"success": false, "error": "Crafting job services are not initialized."}
	return crafting_job_manager.call("join_job", job_id, profile, context)


func leave_crafting_job(profile: CharacterProfile, job_id: String, reason: String = "Participant left") -> bool:
	if profile == null or crafting_job_manager == null:
		return false
	return bool(crafting_job_manager.call("leave_job", job_id, profile.character_id, reason))


func interrupt_crafting_job_participant(profile: CharacterProfile, job_id: String, reason: String = "Participant interrupted") -> bool:
	if profile == null or crafting_job_manager == null:
		return false
	return bool(crafting_job_manager.call("interrupt_participant", job_id, profile.character_id, reason))


func resume_crafting_job_participant(profile: CharacterProfile, job_id: String, context: Dictionary = {}) -> Dictionary:
	if profile == null or crafting_job_manager == null:
		return {"success": false, "error": "Crafting job services are not initialized."}
	return crafting_job_manager.call("resume_participant", job_id, profile.character_id, context)


func get_terrain_height(x: float, z: float) -> float:
	return float(terrain_generator.call("sample_height", x, z))


func _setup_lighting() -> void:
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.39, 0.57)
	sky_material.sky_horizon_color = Color(0.72, 0.79, 0.79)
	sky_material.ground_bottom_color = Color(0.16, 0.20, 0.16)
	sky_material.ground_horizon_color = Color(0.58, 0.65, 0.59)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.20
	environment_node.environment = environment
	add_child(environment_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.50
	sun.shadow_enabled = true
	add_child(sun)


func _create_terrain() -> void:
	voxel_terrain = VoxelTerrainScript.new() as Node3D
	voxel_terrain.name = "HexPrismTerrain"
	add_child(voxel_terrain)


func _create_terrain_renderer() -> void:
	terrain_renderer = WorldTerrainRendererScript.new() as Node3D
	terrain_renderer.name = "WorldTerrainRenderer"
	terrain_renderer.call(
		"configure",
		world_camera,
		Callable(self, "get_terrain_height"),
		Callable(self, "get_terrain_illumination_sources")
	)
	add_child(terrain_renderer)


func get_terrain_illumination_sources() -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	for meeple in get_tree().get_nodes_in_group("meeple"):
		if not meeple is Node3D or not is_instance_valid(meeple):
			continue
		var vision: Node3D = meeple.get("vision") as Node3D
		if vision == null or not is_instance_valid(vision):
			continue
		# Movement rotates the Meeple root; use that authoritative facing
		# direction for terrain illumination instead of the child Vision node.
		var vision_direction: Vector3 = -meeple.global_basis.z
		vision_direction.y = 0.0
		sources.append({
			"position": meeple.global_position,
			"node": meeple,
			"direction": vision_direction,
			"range": float(vision.get("vision_range")),
			"angle_degrees": float(vision.get("vision_angle_degrees"))
		})
	return sources


func _process(delta: float) -> void:
	visibility_reconcile_clock -= delta
	if visibility_reconcile_clock <= 0.0:
		visibility_reconcile_clock = 0.2
		var visibility_started := Time.get_ticks_usec()
		_update_hex_visibility()
		_record_performance_sample("visibility_reconciliation", Time.get_ticks_usec() - visibility_started)
	var queue_started := Time.get_ticks_usec()
	_process_streaming_work()
	_record_performance_sample("streaming_work", Time.get_ticks_usec() - queue_started)
	if crafting_job_manager != null:
		crafting_job_manager.call("advance_all", delta)
	_update_runtime_diagnostic_overlay()


func create_environment_object(parent: Node3D, record: Dictionary) -> Node3D:
	return environment_factory.call("create_environment_object", parent, record) as Node3D


func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
	var object_id := str(world_state_store.call("create_dynamic_object", material_id, at))
	var pickup := _instantiate_resource_pickup(self, object_id, material_id, at)
	_track_cell_object(WorldHexGridScript.world_to_hex(at), pickup)
	return pickup


func _create_meeples() -> void:
	for i in range(initial_meeple_count):
		# Fully initialize each Meeple before adding it to the live scene tree.
		# This ensures its group membership, appearance, Vision, and movement
		# components exist as soon as the world sees the node enter the tree.
		var meeple := MeepleScript.new() as Node3D
		meeple.name = "Meeple_%02d" % (i + 1)
		# Keep the initial society together so the starting food ring is
		# reachable from the group's shared discovery footprint.
		var spawn_angle := TAU * float(i) / float(maxi(1, initial_meeple_count))
		var spawn_radius := 0.85 + rng.randf_range(-0.08, 0.08)
		var spawn := Vector3(cos(spawn_angle) * spawn_radius, 0.0, sin(spawn_angle) * spawn_radius)
		spawn.y = get_terrain_height(spawn.x, spawn.z)
		var initial_traits: Dictionary = {}
		if i < meeple_trait_profiles.size():
			initial_traits = meeple_trait_profiles[i]
		meeple.call("setup", self, spawn, i, initial_traits)
		add_child(meeple)
		if not meeple.is_inside_tree() or not meeple.is_in_group("meeple"):
			push_error("Meeple population failed to register %s in the live world." % meeple.name)
		if meeple.get("meeple_visual") == null or meeple.get("vision") == null:
			push_error("Meeple %s entered the world without its visual model or Vision component." % meeple.name)
		var model_diagnostics: Dictionary = meeple.call("get_model_diagnostics")
		print("MEEPLE_SPAWN name=%s inside_tree=%s position=%s model_source=%s mesh_count=%d visual_visible=%s" % [
			meeple.name,
			str(meeple.is_inside_tree()),
			str(meeple.global_position),
			str(model_diagnostics.get("source", "unknown")),
			int(model_diagnostics.get("mesh_count", 0)),
			str(model_diagnostics.get("visual_visible_in_tree", false))
		])


func get_population_diagnostics() -> Dictionary:
	var population: Array[Dictionary] = []
	var live_meeples := get_tree().get_nodes_in_group("meeple") if is_inside_tree() else []
	for candidate in live_meeples:
		if not is_instance_valid(candidate):
			continue
		var meeple := candidate as Node3D
		if meeple == null:
			continue
		var model: Dictionary = meeple.call("get_model_diagnostics")
		population.append({
			"name": meeple.name,
			"inside_tree": meeple.is_inside_tree(),
			"position": meeple.global_position,
			"model_source": model.get("source", "unknown"),
			"mesh_count": model.get("mesh_count", 0),
			"visual_visible_in_tree": model.get("visual_visible_in_tree", false),
			"vision_valid": meeple.get("vision") != null and is_instance_valid(meeple.get("vision"))
		})
	return {
		"configured_count": initial_meeple_count,
		"live_group_count": live_meeples.size(),
		"population": population
	}


func _setup_camera() -> void:
	var camera_controller := Node.new()
	camera_controller.set_script(load("res://scripts/world_camera_controller.gd"))
	camera_controller.name = "WorldCameraController"
	add_child(camera_controller)
	camera_controller.call(
		"setup",
		Callable(self, "get_terrain_height"),
		0.0,
		0.0
	)
	world_camera = camera_controller.call("get_camera") as Camera3D
	var selection_controller := Node.new()
	selection_controller.set_script(load("res://scripts/meeple_selection_controller.gd"))
	selection_controller.name = "MeepleSelectionController"
	add_child(selection_controller)
	selection_controller.call("setup", self, world_camera)


func _update_hex_visibility() -> void:
	if interest_controller == null or streaming_scheduler == null:
		return
	var transitions: Dictionary = interest_controller.call(
		"reconcile_meeples",
		get_tree().get_nodes_in_group("meeple"),
		reveal_radius_hexes
	)
	if transitions.is_empty():
		return

	var stage_timings: Dictionary = transitions.get("visibility_stages_usec", {})
	for stage_name in stage_timings:
		_record_performance_sample("visibility_" + str(stage_name), int(stage_timings[stage_name]))
	var stage_counts: Dictionary = transitions.get("visibility_stage_counts", {})
	performance_metrics["visibility_cells_visited"] = int(stage_counts.get("vision_cells_visited", 0))
	performance_metrics["visibility_new_cells"] = int(stage_counts.get("newly_vision_discovered", 0))
	performance_metrics["visibility_registry_writes"] = int(stage_counts.get("registry_discovery_writes", 0))

	var terrain_state_usec := 0
	var tree_discovery_usec := 0
	var bush_discovery_usec := 0
	var rock_discovery_usec := 0
	var discovered_cell_count := 0
	var discovered_tree_count := 0
	var discovered_bush_count := 0
	var discovered_rock_count := 0
	for cell in transitions.get("vision_discovered", []):
		discovered_cell_count += 1
		var terrain_started := Time.get_ticks_usec()
		var cell_state := str(interest_controller.call("get_cell_state", cell))
		_set_hex_terrain(cell, cell_state != "active")
		terrain_state_usec += Time.get_ticks_usec() - terrain_started

		var tree_started := Time.get_ticks_usec()
		discovered_tree_count += _discover_trees_in_hex(cell)
		tree_discovery_usec += Time.get_ticks_usec() - tree_started

		var bush_started := Time.get_ticks_usec()
		discovered_bush_count += _discover_berry_bushes_in_hex(cell)
		bush_discovery_usec += Time.get_ticks_usec() - bush_started

		var rock_started := Time.get_ticks_usec()
		discovered_rock_count += _discover_rocks_in_hex(cell)
		rock_discovery_usec += Time.get_ticks_usec() - rock_started

	_record_performance_sample("visibility_terrain_state", terrain_state_usec)
	_record_performance_sample("visibility_tree_discovery", tree_discovery_usec)
	_record_performance_sample("visibility_bush_discovery", bush_discovery_usec)
	_record_performance_sample("visibility_rock_discovery", rock_discovery_usec)
	performance_metrics["visibility_discovered_cells_processed"] = discovered_cell_count
	performance_metrics["visibility_trees_created_or_reused"] = discovered_tree_count
	performance_metrics["visibility_bushes_created_or_reused"] = discovered_bush_count
	performance_metrics["visibility_rocks_created_or_reused"] = discovered_rock_count

	var queue_request_started := Time.get_ticks_usec()
	for cell in transitions.get("activated", []):
		streaming_scheduler.call("request", cell, true)
	for cell in transitions.get("deactivated", []):
		streaming_scheduler.call("request", cell, false)
	_record_performance_sample("visibility_queue_requests", Time.get_ticks_usec() - queue_request_started)
	performance_metrics["visibility_activation_requests"] = transitions.get("activated", []).size()
	performance_metrics["visibility_deactivation_requests"] = transitions.get("deactivated", []).size()


func _get_current_meeple_hex_centers() -> Array[Vector2i]:
	var centers: Array[Vector2i] = []
	for meeple in get_tree().get_nodes_in_group("meeple"):
		if meeple is Node3D and is_instance_valid(meeple):
			centers.append(WorldHexGridScript.world_to_hex(meeple.global_position))
	return centers


func _process_streaming_work() -> void:
	if streaming_scheduler == null:
		return
	var centers := _get_current_meeple_hex_centers()
	var schedule_started := Time.get_ticks_usec()
	var schedule_result: Dictionary = streaming_scheduler.call(
		"process_budget",
		centers,
		streaming_budget_usec_per_frame,
		streaming_max_requests_per_frame,
		Callable(self, "_process_hex_request")
	)
	_record_performance_sample("streaming_scheduler", Time.get_ticks_usec() - schedule_started)
	performance_metrics["streaming_scheduler_last"] = schedule_result
	_flush_terrain_render_work()


func _process_hex_request(request_data: Dictionary) -> void:
	var cell: Vector2i = request_data["cell"]
	var wants_active := bool(request_data["active"])
	var state := str(interest_controller.call("get_cell_state", cell))
	if wants_active and state == "active":
		var activation_started := Time.get_ticks_usec()
		_activate_hex(cell)
		_record_performance_sample("hex_activation", Time.get_ticks_usec() - activation_started)
	elif not wants_active and state == "remembered":
		var deactivation_started := Time.get_ticks_usec()
		_remember_hex(cell)
		_record_performance_sample("hex_deactivation", Time.get_ticks_usec() - deactivation_started)


func _activate_hex(cell: Vector2i) -> void:
	_set_hex_terrain(cell, false)
	var cell_id := WorldHexGridScript.cell_id(cell)
	if cell_object_nodes.has(cell_id):
		return
	var live_objects: Array[Node3D] = []
	cell_object_nodes[cell_id] = live_objects
	var cache_started := Time.get_ticks_usec()
	var data_result: Dictionary = environment_data_cache.call(
		"acquire_cell", cell, WORLD_SEED, Callable(self, "get_terrain_height")
	)
	_record_performance_sample("stream_cache_acquire", Time.get_ticks_usec() - cache_started)
	var chunk_coordinates: Array[Vector2i] = data_result["chunk_coordinates"]
	var activation_records: Array = data_result.get("records", []).duplicate()
	var creation_started := Time.get_ticks_usec()
	for record_variant in activation_records:
		var record: Dictionary = record_variant
		# Trees are instantiated only by first visual discovery, never merely
		# because a hex entered the active simulation footprint.
		if str(record.get("type", "")) == "tree":
			continue
		var object := create_environment_object(self, record)
		if object != null:
			live_objects.append(object)
	_record_performance_sample("stream_object_creation", Time.get_ticks_usec() - creation_started)
	var dynamic_started := Time.get_ticks_usec()
	var restored_dynamic_count := _restore_dynamic_objects_for_cell(cell, chunk_coordinates, live_objects)
	_record_performance_sample("stream_dynamic_restore", Time.get_ticks_usec() - dynamic_started)
	var index_started := Time.get_ticks_usec()
	_cache_cell_perceivable_objects(cell_id, live_objects)
	_record_performance_sample("stream_perception_index", Time.get_ticks_usec() - index_started)
	performance_metrics["stream_last_activation_objects"] = live_objects.size()
	performance_metrics["stream_last_activation_records"] = activation_records.size()
	performance_metrics["stream_last_dynamic_restored"] = restored_dynamic_count


func _get_or_create_persistent_berry_bush(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_berry_bush_nodes_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var bush := create_environment_object(self, record)
	if bush == null:
		return null
	starting_berry_bush_nodes.append(bush)
	persistent_berry_bush_nodes_by_id[object_id] = bush
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_berry_bushes__", bush)
	return bush


## Berry bushes are created only when their hex is first visually discovered.
## Their nodes remain persistent after the Meeples move away.
func _discover_berry_bushes_in_hex(cell: Vector2i) -> int:
	if environment_data_cache == null:
		return 0
	var records: Array = environment_data_cache.call(
		"get_or_generate_berry_bush_records_for_cell",
		cell,
		WORLD_SEED,
		Callable(self, "get_terrain_height")
	)
	var created_or_reused := 0
	for record_variant in records:
		var record: Dictionary = record_variant
		if str(record.get("type", "")) != "berry_bush":
			continue
		if _get_or_create_persistent_berry_bush(record) != null:
			created_or_reused += 1
	return created_or_reused



func _get_or_create_persistent_rock(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_rock_nodes_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var rock := create_environment_object(self, record)
	if rock == null:
		return null
	persistent_rock_nodes_by_id[object_id] = rock
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_rocks__", rock)
	return rock


## Rocks are created on first visual discovery and remain world-resident,
## matching the persistence lifecycle used by berry bushes and trees.
func _discover_rocks_in_hex(cell: Vector2i) -> int:
	if environment_data_cache == null:
		return 0
	var records: Array = environment_data_cache.call(
		"get_or_generate_rock_records_for_cell",
		cell,
		WORLD_SEED,
		Callable(self, "get_terrain_height")
	)
	var created_or_reused := 0
	for record_variant in records:
		var record: Dictionary = record_variant
		if str(record.get("type", "")) != "rock":
			continue
		if _get_or_create_persistent_rock(record) != null:
			created_or_reused += 1
	return created_or_reused


func _get_or_create_persistent_tree(record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return null
	var existing: Variant = persistent_tree_nodes_by_id.get(object_id)
	if is_instance_valid(existing):
		return existing as Node3D
	var tree := create_environment_object(self, record)
	if tree == null:
		return null
	starting_tree_nodes.append(tree)
	persistent_tree_nodes_by_id[object_id] = tree
	# Index each tree once under a permanent owner, never under its streamed hex.
	if perception_index != null:
		perception_index.call("track_cell_object", "__persistent_starting_trees__", tree)
	return tree


## First visual discovery creates only the trees assigned to that hex.
## The persistent record lookup avoids generating unrelated streamed resources.
func _discover_trees_in_hex(cell: Vector2i) -> int:
	if environment_data_cache == null:
		return 0
	var records: Array = environment_data_cache.call(
		"get_or_generate_tree_records_for_cell",
		cell,
		WORLD_SEED,
		Callable(self, "get_terrain_height")
	)
	var created_or_reused := 0
	for record_variant in records:
		var record: Dictionary = record_variant
		if str(record.get("type", "")) != "tree":
			continue
		if _get_or_create_persistent_tree(record) != null:
			created_or_reused += 1
	return created_or_reused


func get_environment_cache_diagnostics() -> Dictionary:
	if environment_data_cache == null:
		return {}
	return environment_data_cache.call("get_diagnostics")


func _restore_dynamic_objects_for_cell(cell: Vector2i, chunk_coordinates: Array[Vector2i], live_objects: Array[Node3D]) -> int:
	var restored_count := 0
	for chunk_coordinate in chunk_coordinates:
		var records: Array[Dictionary] = world_state_store.call("get_dynamic_objects_for_chunk", chunk_coordinate)
		for record in records:
			var dynamic_position: Vector3 = record.get("position", Vector3.ZERO)
			if WorldHexGridScript.world_to_hex(dynamic_position) != cell:
				continue
			var pickup := _instantiate_resource_pickup(
				self, str(record["id"]), str(record["material_id"]), dynamic_position
			)
			if pickup != null:
				live_objects.append(pickup)
				restored_count += 1
		var persistent_records: Array[Dictionary] = world_state_store.call("get_persistent_world_objects_for_chunk", chunk_coordinate)
		for persistent_record in persistent_records:
			var persistent_position: Vector3 = persistent_record.get("position", Vector3.ZERO)
			if WorldHexGridScript.world_to_hex(persistent_position) != cell:
				continue
			var persistent_object := create_environment_object(self, persistent_record)
			if persistent_object != null:
				live_objects.append(persistent_object)
				restored_count += 1
	return restored_count


func _remember_hex(cell: Vector2i) -> void:
	var cell_id := WorldHexGridScript.cell_id(cell)
	var live_objects: Array = cell_object_nodes.get(cell_id, [])
	if not live_objects.is_empty():
		var vision_clear_started := Time.get_ticks_usec()
		clear_vision_references()
		_record_performance_sample("stream_vision_clear", Time.get_ticks_usec() - vision_clear_started)
	var persistence_started := Time.get_ticks_usec()
	for object_variant in live_objects:
		# A cell may retain references after another system queues an object for deletion.
		# Validate the Variant before casting it to a Node3D.
		if not is_instance_valid(object_variant):
			continue
		var object := object_variant as Node3D
		if object == null:
			continue
		if object.is_in_group("resource_pickup"):
			register_dynamic_object(object)
		else:
			persist_object_state(object)
			# Berry cluster visibility and regrowth timing are stored together on
			# the bush controller; do not persist its mesh children separately.
			if not object.has_method("get_harvest_state"):
				for child in object.find_children("*", "Node3D", true, false):
					if child is Node3D and child.has_meta("discovery_instance_id"):
						persist_object_state(child)
	# World-resident trees are not members of an active cell's disposable
	# object list. Persist their mutable state when their owning hex deactivates,
	# but deliberately leave their scene nodes alive and indexed.
	for tree in starting_tree_nodes:
		if is_instance_valid(tree) and WorldHexGridScript.world_to_hex(tree.global_position) == cell:
			persist_object_state(tree)
	for rock in persistent_rock_nodes_by_id.values():
		if is_instance_valid(rock) and WorldHexGridScript.world_to_hex(rock.global_position) == cell:
			persist_object_state(rock)
	_record_performance_sample("stream_state_persistence", Time.get_ticks_usec() - persistence_started)
	var cleanup_started := Time.get_ticks_usec()
	for object_variant in live_objects:
		if is_instance_valid(object_variant) and object_variant is Node3D:
			(object_variant as Node3D).queue_free()
	cell_object_nodes.erase(cell_id)
	_record_performance_sample("stream_node_cleanup", Time.get_ticks_usec() - cleanup_started)
	var unindex_started := Time.get_ticks_usec()
	_unindex_cell_perceivable_objects(cell_id)
	_record_performance_sample("stream_perception_unindex", Time.get_ticks_usec() - unindex_started)
	var release_started := Time.get_ticks_usec()
	environment_data_cache.call("release_cell", cell_id)
	_record_performance_sample("stream_cache_release", Time.get_ticks_usec() - release_started)
	_set_hex_terrain(cell, true)
	performance_metrics["stream_last_deactivation_objects"] = live_objects.size()


func _set_hex_terrain(cell: Vector2i, remembered: bool) -> void:
	# Only Meeple discovery transitions may add terrain to the renderable world.
	# Camera streaming controls residency, never discovery.
	if terrain_renderer != null and is_instance_valid(terrain_renderer):
		terrain_renderer.call("set_cell_state", cell, remembered)


func _flush_terrain_render_work() -> void:
	# The live chunk renderer owns its own bounded camera-centred build queue.
	# This hook remains for the world streaming scheduler's existing call path.
	pass


## Return only live objects owned by active hexes, avoiding a scene-wide
## group scan. The final distance filter keeps vision work local to its observer.


func _unindex_cell_perceivable_objects(cell_id: String) -> void:
	if perception_index != null:
		perception_index.call("unindex_cell", cell_id)


func _cache_cell_perceivable_objects(cell_id: String, objects: Array[Node3D]) -> void:
	if perception_index != null:
		perception_index.call("cache_cell_objects", cell_id, objects)


func get_active_perceivable_objects_near(observer_position: Vector3, max_distance: float) -> Array[Node3D]:
	if perception_index == null:
		return []
	return perception_index.call("get_objects_near", observer_position, max_distance)


func _track_cell_object(cell: Vector2i, object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var cell_id := WorldHexGridScript.cell_id(cell)
	if not cell_object_nodes.has(cell_id):
		cell_object_nodes[cell_id] = []
	var live_objects: Array = cell_object_nodes[cell_id]
	live_objects.append(object)
	if perception_index != null:
		perception_index.call("track_cell_object", cell_id, object)


func _instantiate_resource_pickup(parent: Node3D, object_id: String, material_id: String, at: Vector3) -> Node3D:
	return environment_factory.call("instantiate_resource_pickup", parent, object_id, material_id, at) as Node3D


func persist_object_state(object: Node3D) -> void:
	world_state_store.call("record_object_state", object)


func remove_world_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	world_state_store.call("mark_object_removed", object_id)


func remove_dynamic_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	world_state_store.call("remove_dynamic_object", object_id)


func register_dynamic_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	var material_id := str(object.get_meta("resource_material_id", ""))
	world_state_store.call("register_dynamic_object", object_id, material_id, object.global_position)


func clear_vision_references() -> void:
	var scene_tree := get_tree()
	if scene_tree == null:
		return
	for meeple in scene_tree.get_nodes_in_group("meeple"):
		if not meeple is Node:
			continue
		var vision: Node = meeple.get("vision")
		if vision != null and is_instance_valid(vision) and vision.has_method("clear_visible_objects"):
			vision.call("clear_visible_objects")


func _create_runtime_diagnostic_overlay() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "RuntimeDiagnosticOverlay"
	canvas.layer = 100
	add_child(canvas)
	diagnostic_label = Label.new()
	diagnostic_label.name = "RuntimeDiagnosticText"
	diagnostic_label.position = Vector2(16.0, 16.0)
	diagnostic_label.add_theme_font_size_override("font_size", 18)
	diagnostic_label.add_theme_color_override("font_color", Color(1.0, 0.2, 1.0))
	diagnostic_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	diagnostic_label.add_theme_constant_override("shadow_offset_x", 2)
	diagnostic_label.add_theme_constant_override("shadow_offset_y", 2)
	canvas.add_child(diagnostic_label)


func _update_runtime_diagnostic_overlay() -> void:
	if diagnostic_label == null or not is_instance_valid(diagnostic_label):
		return
	runtime_diagnostic_clock -= get_process_delta_time()
	if runtime_diagnostic_clock > 0.0:
		return
	runtime_diagnostic_clock = RUNTIME_DIAGNOSTIC_INTERVAL

	var diagnostics := get_performance_diagnostics()
	var live_meeples := get_tree().get_nodes_in_group("meeple")
	var perceivable_nodes := get_tree().get_nodes_in_group("perceivable")
	var first_position := "none"
	if not live_meeples.is_empty() and is_instance_valid(live_meeples[0]) and live_meeples[0] is Node3D:
		first_position = str((live_meeples[0] as Node3D).global_position)
	var camera_state := "missing"
	if world_camera != null and is_instance_valid(world_camera):
		camera_state = "current=%s pos=%s" % [str(world_camera.current), str(world_camera.global_position)]
	var renderer_data: Dictionary = diagnostics.get("terrain_rendering", {})
	var world_data: Dictionary = get_hex_visibility_diagnostics()
	var timing_data: Dictionary = diagnostics.get("timings", {})
	var visibility_data: Dictionary = timing_data.get("visibility_reconciliation", {})
	var streaming_data: Dictionary = timing_data.get("streaming_work", {})
	var scheduler_data: Dictionary = diagnostics.get("streaming_scheduler", {})
	var queue_data: Dictionary = scheduler_data.get("queue_diagnostics", {})
	var snapshot := "RUNTIME SNAPSHOT t=%.1fs fps=%d nodes=%d meeples=%d perceivable=%d indexed=%d buckets=%d vision_scans=%d candidates=%d slowest_scan_ms=%.2f active_hex_objects=%d cached_chunks=%d chunk_refs=%d terrain_batches=%d renderer_chunks=%d visibility_ms=%.2f streaming_ms=%.2f q_pending=%d q_processed=%d q_pop_ms=%.2f q_priority_ms=%.2f handler_ms=%.2f handler_max_ms=%.2f act_cache_ms=%.2f act_create_ms=%.2f act_dynamic_ms=%.2f act_index_ms=%.2f deact_vision_ms=%.2f deact_persist_ms=%.2f deact_cleanup_ms=%.2f deact_unindex_ms=%.2f deact_release_ms=%.2f last_objects=%d last_dynamic=%d" % [
		Time.get_ticks_msec() / 1000.0,
		Engine.get_frames_per_second(),
		get_tree().get_node_count(),
		live_meeples.size(),
		perceivable_nodes.size(),
		int(diagnostics.get("active_perceivable_objects", 0)),
		int(diagnostics.get("perceivable_spatial_buckets", 0)),
		int(diagnostics.get("vision_scans", 0)),
		int(diagnostics.get("vision_candidate_checks", 0)),
		float(diagnostics.get("slowest_vision_scan_usec", 0)) / 1000.0,
		int(world_data.get("live_environment_objects", 0)),
		int(diagnostics.get("cached_environment_chunks", 0)),
		int(diagnostics.get("active_environment_chunk_references", 0)),
		int(diagnostics.get("active_terrain_batches", 0)),
		int(renderer_data.get("loaded_chunks", 0)),
		float(visibility_data.get("last_usec", 0)) / 1000.0,
		float(streaming_data.get("last_usec", 0)) / 1000.0,
		int(scheduler_data.get("remaining", 0)),
		int(scheduler_data.get("processed", 0)),
		float(scheduler_data.get("queue_pop_usec", 0)) / 1000.0,
		float(queue_data.get("last_priority_insert_usec", 0)) / 1000.0,
		float(scheduler_data.get("handler_usec", 0)) / 1000.0,
		float(scheduler_data.get("maximum_handler_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_cache_acquire", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_object_creation", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_dynamic_restore", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_perception_index", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_vision_clear", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_state_persistence", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_node_cleanup", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_perception_unindex", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_cache_release", {}).get("last_usec", 0)) / 1000.0,
		int(performance_metrics.get("stream_last_activation_objects", 0)) + int(performance_metrics.get("stream_last_deactivation_objects", 0)),
		int(performance_metrics.get("stream_last_dynamic_restored", 0))
	]
	var visibility_stages := "VISIBILITY STAGES cone_build_ms=%.2f cell_process_ms=%.2f active_reconcile_ms=%.2f terrain_state_ms=%.2f trees_ms=%.2f bushes_ms=%.2f rocks_ms=%.2f queue_request_ms=%.2f cells=%d new=%d registry_writes=%d" % [
		float(performance_metrics.get("visibility_vision_footprint_build", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_vision_cell_processing", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_active_registry_reconcile", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_terrain_state", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_tree_discovery", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_bush_discovery", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_rock_discovery", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_queue_requests", {}).get("last_usec", 0)) / 1000.0,
		int(performance_metrics.get("visibility_cells_visited", 0)),
		int(performance_metrics.get("visibility_new_cells", 0)),
		int(performance_metrics.get("visibility_registry_writes", 0))
	]
	diagnostic_label.text = "%s\n%s\nFirst Meeple: %s\nCamera: %s" % [snapshot, visibility_stages, first_position, camera_state]
	print(snapshot)
	print(visibility_stages)
	var spread: Dictionary = _get_meeple_spread_diagnostics()
	print("MEEPLE_SPREAD count=%d avg_pair_m=%.2f max_pair_m=%.2f footprint_cells=%d unique_active=%d overlap_pct=%.1f" % [int(spread.get("meeple_count", 0)), float(spread.get("average_pair_distance_m", 0.0)), float(spread.get("maximum_pair_distance_m", 0.0)), int(spread.get("theoretical_footprint_cells", 0)), int(spread.get("unique_active_cells", 0)), float(spread.get("overlap_fraction", 0.0)) * 100.0])


func _get_indexed_perceivable_object_count() -> int:
	return int(perception_index.call("get_indexed_object_count")) if perception_index != null else 0


func _record_performance_sample(metric_name: String, elapsed_usec: int) -> void:
	var metric: Dictionary = performance_metrics.get(metric_name, {
		"last_usec": 0,
		"max_usec": 0,
		"total_usec": 0,
		"samples": 0
	})
	metric["last_usec"] = elapsed_usec
	metric["max_usec"] = maxi(int(metric["max_usec"]), elapsed_usec)
	metric["total_usec"] = int(metric["total_usec"]) + elapsed_usec
	metric["samples"] = int(metric["samples"]) + 1
	performance_metrics[metric_name] = metric


func get_performance_diagnostics() -> Dictionary:
	var vision_scans := 0
	var vision_candidates := 0
	var visible_objects := 0
	var slowest_vision_scan_usec := 0
	var scene_tree: SceneTree = get_tree() if is_inside_tree() else null
	if scene_tree != null:
		for meeple in scene_tree.get_nodes_in_group("meeple"):
			if not is_instance_valid(meeple):
				continue
			var vision: Node = meeple.get("vision")
			if vision == null or not vision.has_method("get_scan_diagnostics"):
				continue
			var scan_data: Dictionary = vision.call("get_scan_diagnostics")
			vision_scans += int(scan_data.get("scans", 0))
			vision_candidates += int(scan_data.get("total_candidate_checks", 0))
			visible_objects += int(scan_data.get("currently_visible_objects", 0))
			slowest_vision_scan_usec = maxi(slowest_vision_scan_usec, int(scan_data.get("last_scan_duration_usec", 0)))
	var environment_cache_diagnostics: Dictionary = get_environment_cache_diagnostics()
	return {
		"timings": performance_metrics.duplicate(true),
		"streaming_scheduler": performance_metrics.get("streaming_scheduler_last", {}).duplicate(true),
		"terrain_rendering": terrain_renderer.call("get_diagnostics") if terrain_renderer != null else {},
		"environment_data": environment_cache_diagnostics,
		"cached_environment_chunks": int(environment_cache_diagnostics.get("cached_environment_chunks", 0)),
		"active_environment_chunk_references": int(environment_cache_diagnostics.get("active_environment_chunk_references", 0)),
		"active_perceivable_objects": _get_indexed_perceivable_object_count(),
		"perceivable_spatial_buckets": int(perception_index.call("get_bucket_count")) if perception_index != null else 0,
		"active_terrain_batches": int(terrain_renderer.call("get_batch_count")) if terrain_renderer != null else 0,
		"vision_scans": vision_scans,
		"vision_candidate_checks": vision_candidates,
		"currently_visible_objects": visible_objects,
		"slowest_vision_scan_usec": slowest_vision_scan_usec
	}


## Lightweight counters for runtime inspection and headless checks.
func _get_meeple_spread_diagnostics() -> Dictionary:
	var meeples: Array[Node3D] = []
	for candidate in get_tree().get_nodes_in_group("meeple"):
		if candidate is Node3D and is_instance_valid(candidate):
			meeples.append(candidate as Node3D)
	var pair_distance_total := 0.0
	var pair_count := 0
	var maximum_pair_distance := 0.0
	for i in range(meeples.size()):
		for j in range(i + 1, meeples.size()):
			var distance := meeples[i].global_position.distance_to(meeples[j].global_position)
			pair_distance_total += distance
			maximum_pair_distance = maxf(maximum_pair_distance, distance)
			pair_count += 1
	var footprint_cells_per_meeple := WorldHexGridScript.hex_footprint(Vector2i.ZERO, reveal_radius_hexes).size()
	var theoretical_footprint_cells := footprint_cells_per_meeple * meeples.size()
	var active_cells := int(interest_controller.call("get_active_cell_count")) if interest_controller != null else 0
	var overlap_fraction := 0.0
	if theoretical_footprint_cells > 0:
		overlap_fraction = clampf(1.0 - float(active_cells) / float(theoretical_footprint_cells), 0.0, 1.0)
	return {
		"meeple_count": meeples.size(),
		"average_pair_distance_m": pair_distance_total / float(pair_count) if pair_count > 0 else 0.0,
		"maximum_pair_distance_m": maximum_pair_distance,
		"theoretical_footprint_cells": theoretical_footprint_cells,
		"unique_active_cells": active_cells,
		"overlap_fraction": overlap_fraction
	}


func get_hex_visibility_diagnostics() -> Dictionary:
	var discovered_count := int(interest_controller.call("get_discovered_cell_count")) if interest_controller != null else 0
	var active_count := int(interest_controller.call("get_active_cell_count")) if interest_controller != null else 0
	var live_object_count := 0
	for objects in cell_object_nodes.values():
		for object_variant in objects:
			if not is_instance_valid(object_variant):
				continue
			var object := object_variant as Node3D
			if object != null:
				live_object_count += 1
	return {
		"meeple_spread": _get_meeple_spread_diagnostics(),
		"unknown": "unbounded",
		"remembered_hexes": maxi(0, discovered_count - active_count),
		"active_hexes": active_count,
		"queued_hex_transitions": int(streaming_scheduler.call("get_pending_count")) if streaming_scheduler != null else 0,
		"live_terrain_batches": int(terrain_renderer.call("get_batch_count")) if terrain_renderer != null else 0,
		"terrain_rendering": terrain_renderer.call("get_diagnostics") if terrain_renderer != null else {},
		"batched_terrain_hexes": int(interest_controller.call("get_discovered_cell_count")) if interest_controller != null else 0,
		"live_environment_objects": live_object_count,
		"indexed_perceivable_objects": _get_indexed_perceivable_object_count()
	}