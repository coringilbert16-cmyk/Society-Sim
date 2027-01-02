extends Node3D

const MeepleScript = preload("res://scripts/meeple.gd")
const BisonMobScript = preload("res://scripts/wildlife/bison_mob.gd")
const WorldKnowledgeScript: Script = preload("res://scripts/characters/world_knowledge.gd")
const CommunityManagerScript = preload("res://scripts/characters/community_manager.gd")
const WorldTerrainGeneratorScript = preload("res://scripts/world_terrain_generator.gd")
const WorldStateStoreScript = preload("res://scripts/world_state_store.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const WorldInterestControllerScript = preload("res://scripts/world_interest_controller.gd")
const WorldStreamingSchedulerScript = preload("res://scripts/world_streaming_scheduler.gd")
const WorldTerrainRendererScript = preload("res://scripts/world_hex_terrain_renderer.gd")
const WorldEnvironmentFactoryScript = preload("res://scripts/world_environment_factory.gd")
const WorldClockScript = preload("res://scripts/world_clock.gd")
const EnvironmentTemperatureScript = preload("res://scripts/environment_temperature.gd")
const WorldClockHudScript = preload("res://scripts/world_clock_hud.gd")
const SocietyHudScript = preload("res://scripts/society_hud.gd")
const WorldEnvironmentLifecycleScript = preload("res://scripts/world_environment_lifecycle.gd")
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
var world_clock: Node
var environment_temperature: Node
var world_environment: WorldEnvironment
var world_sky_material: ProceduralSkyMaterial
var sun_light: DirectionalLight3D

## Optional per-meeple innate trait dictionaries, indexed by meeple spawn order.
@export_range(1, 100, 1) var initial_meeple_count: int = 10
@export var meeple_trait_profiles: Array[Dictionary] = []
## Optional per-meeple innate drive overrides, indexed by spawn order.
@export var meeple_drive_profiles: Array[Dictionary] = []
var world_knowledge: Node
var community_manager: Node
var crafting_recipe_registry: RefCounted
var crafting_knowledge: RefCounted
var crafting_learning_service: RefCounted
var crafting_method_registry: RefCounted
var crafting_job_manager: RefCounted
var crafting_output_handler_registry: RefCounted
var world_camera: Camera3D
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
var bison_mobs: Array[Node3D] = []
var environment_factory: RefCounted
var environment_data_cache: RefCounted
var perception_index: RefCounted = WorldPerceptionIndexScript.new()
var environment_lifecycle: RefCounted
var cached_water_source_discovery_count := -1
var cached_usable_water_sources: Array[String] = []
var water_component_parent: Dictionary = {}
var water_component_roots: Dictionary = {}
var water_component_size: Dictionary = {}
var water_component_min_cell_id: Dictionary = {}
var water_component_accessible: Dictionary = {}
var cell_object_nodes: Dictionary:
	get:
		return environment_lifecycle.get("cell_object_nodes") if environment_lifecycle != null else {}
var persistent_tree_nodes_by_id: Dictionary:
	get:
		return environment_lifecycle.get("persistent_tree_nodes_by_id") if environment_lifecycle != null else {}
var persistent_berry_bush_nodes_by_id: Dictionary:
	get:
		return environment_lifecycle.get("persistent_berry_bush_nodes_by_id") if environment_lifecycle != null else {}
var persistent_rock_nodes_by_id: Dictionary:
	get:
		return environment_lifecycle.get("persistent_rock_nodes_by_id") if environment_lifecycle != null else {}
var performance_metrics: Dictionary = {}

@export_group("Performance Diagnostics")
@export var performance_diagnostics_enabled: bool = true
@export_range(1.0, 30.0, 1.0) var performance_diagnostics_interval_seconds: float = 5.0
var performance_diagnostics_elapsed := 0.0


func _ready() -> void:
	rng.seed = WORLD_SEED
	world_clock = WorldClockScript.new()
	world_clock.name = "WorldClock"
	add_child(world_clock)
	environment_temperature = EnvironmentTemperatureScript.new()
	environment_temperature.name = "EnvironmentTemperature"
	environment_temperature.call("configure", WORLD_SEED, world_clock)
	add_child(environment_temperature)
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
	_configure_environment_lifecycle()
	world_knowledge = WorldKnowledgeScript.new() as Node
	world_knowledge.name = "WorldKnowledge"
	add_child(world_knowledge)
	community_manager = CommunityManagerScript.new()
	community_manager.name = "CommunityManager"
	add_child(community_manager)
	community_manager.call("configure", self)
	_setup_crafting()
	_setup_lighting()
	_create_meeples()
	_spawn_bison_pack()
	_setup_camera()
	var clock_hud := WorldClockHudScript.new()
	clock_hud.name = "WorldClockHud"
	clock_hud.call("configure", self, world_clock)
	add_child(clock_hud)
	_create_terrain_renderer()


func _configure_environment_lifecycle() -> void:
	environment_lifecycle = WorldEnvironmentLifecycleScript.new()
	environment_lifecycle.call(
		"configure",
		self,
		environment_data_cache,
		world_state_store,
		perception_index,
		performance_metrics,
		WORLD_SEED,
		Callable(self, "_set_hex_terrain"),
		Callable(self, "get_terrain_height"),
		Callable(self, "create_environment_object"),
		Callable(self, "_instantiate_resource_pickup"),
		Callable(self, "persist_object_state"),
		Callable(self, "register_dynamic_object"),
		Callable(self, "clear_vision_references"),
		Callable(self, "_record_performance_sample")
	)


func _setup_crafting() -> void:
	crafting_recipe_registry = CraftingRecipeRegistryScript.new()
	crafting_knowledge = CraftingKnowledgeScript.new()
	crafting_learning_service = CraftingLearningServiceScript.new()
	var recipe_paths: Array[String] = [
		"res://data/recipes/primitive_campfire.tres",
		"res://data/recipes/rope.tres",
		"res://data/recipes/stone_hammer.tres",
		"res://data/recipes/stone_knife.tres",
		"res://data/recipes/stone_axe.tres",
		"res://data/recipes/stone_spear.tres",
		"res://data/recipes/torch.tres",
		"res://data/recipes/woven_basket.tres",
		"res://data/recipes/sleeping_pad.tres",
		"res://data/recipes/lean_to.tres"
	]
	var result: Dictionary = crafting_recipe_registry.call("register_recipe_resources", recipe_paths)
	if not bool(result.get("success", false)):
		push_error("Crafting recipe registration failed: %s" % str(result.get("errors", [])))
	crafting_learning_service.call("configure", crafting_recipe_registry, crafting_knowledge)
	crafting_method_registry = CraftingMethodRegistryScript.new()
	var method_ids: Array[String] = [
		"fire_making",
		"binding",
		"weaving",
		"stone_shaping_binding",
		"wrapping_ignition",
		"weaving_binding",
		"building_binding_weaving"
	]
	for method_id in method_ids:
		var method: BasicTimedCraftingMethod = BasicTimedCraftingMethodScript.new()
		method.method_id = method_id
		var method_result: Dictionary = crafting_method_registry.call("register_method", method)
		if not bool(method_result.get("success", false)):
			push_error("Crafting method registration failed for '%s': %s" % [method_id, str(method_result.get("error", ""))])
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
	var object := environment_lifecycle.call("get_or_create_persistent_crafting_world_object", record) as Node3D
	if object == null:
		world_state_store.call("remove_persistent_world_object", str(record.get("id", "")))
		return ""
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


## Samples the same deterministic water field used by the rendered surface.
## Water remains environmental data, not a spawned world-object node.
func sample_water_at_cell(cell: Vector2i) -> Dictionary:
	if terrain_renderer == null:
		return {}
	var water_renderer := terrain_renderer.get("water_renderer") as Node
	if water_renderer == null:
		return {}
	var generator := water_renderer.get("generator") as RefCounted
	if generator == null:
		return {}
	var center: Vector2 = WorldHexGridScript.cell_center(cell)
	var water: Dictionary = generator.call(
		"sample_water", cell, get_terrain_height(center.x, center.y)
	)
	if water.is_empty():
		return {}
	water["cell"] = cell
	water["source_id"] = str(water.get("kind", "water")) + ":" + WorldHexGridScript.cell_id(cell)
	return water


## Returns a dry shoreline hex where a Meeple can stand beside the water cell.
## Only immediately adjacent dry hexes are considered, keeping access local
## and avoiding pathing to arbitrary points across a lake or river.
func get_water_access_position(cell: Vector2i, origin: Vector3) -> Dictionary:
	if sample_water_at_cell(cell).is_empty():
		return {}
	var best_position := Vector3.ZERO
	var best_cell := Vector2i.ZERO
	var best_distance := INF
	for neighbor in WorldHexGridScript.neighbors(cell):
		if not sample_water_at_cell(neighbor).is_empty():
			continue
		var center: Vector2 = WorldHexGridScript.cell_center(neighbor)
		var position := Vector3(center.x, get_terrain_height(center.x, center.y), center.y)
		var distance := Vector2(origin.x, origin.z).distance_squared_to(Vector2(position.x, position.z))
		if distance < best_distance:
			best_distance = distance
			best_position = position
			best_cell = neighbor
	if best_distance == INF:
		return {}
	return {"position": best_position, "cell": best_cell}


## The Society Tracker counts connected discovered water bodies, not each wet
## hex independently. A body is usable only when at least one discovered wet
## cell has an adjacent dry shoreline hex.
func get_usable_water_sources() -> Array[String]:
	var result: Array[String] = []
	if terrain_renderer == null:
		return result
	var water_renderer := terrain_renderer.get("water_renderer") as Node
	if water_renderer == null:
		return result
	var discovery_order: Array = water_renderer.get("discovery_order")
	if cached_water_source_discovery_count == discovery_order.size():
		return cached_usable_water_sources.duplicate()

	# Discovery only adds cells. Process only newly discovered wet cells and
	# union them with already-known adjacent wet cells instead of rebuilding
	# every connected water body from scratch on every discovery update.
	if discovery_order.size() < cached_water_source_discovery_count:
		water_component_parent.clear()
		water_component_roots.clear()
		water_component_size.clear()
		water_component_min_cell_id.clear()
		water_component_accessible.clear()
		cached_water_source_discovery_count = 0
	for index in range(cached_water_source_discovery_count, discovery_order.size()):
		var cell: Vector2i = discovery_order[index]
		var cell_id := WorldHexGridScript.cell_id(cell)
		if sample_water_at_cell(cell).is_empty():
			continue
		water_component_parent[cell_id] = cell_id
		water_component_roots[cell_id] = true
		water_component_size[cell_id] = 1
		water_component_min_cell_id[cell_id] = cell_id
		water_component_accessible[cell_id] = not get_water_access_position(cell, Vector3.ZERO).is_empty()
		for neighbor in WorldHexGridScript.neighbors(cell):
			var neighbor_id := WorldHexGridScript.cell_id(neighbor)
			if water_component_parent.has(neighbor_id):
				_union_water_components(cell_id, neighbor_id)

	for root in water_component_roots:
		if bool(water_component_accessible.get(root, false)):
			result.append("water_body:" + str(water_component_min_cell_id[root]))
	result.sort()
	cached_water_source_discovery_count = discovery_order.size()
	cached_usable_water_sources = result.duplicate()
	return result


func _find_water_component_root(cell_id: String) -> String:
	var parent := str(water_component_parent.get(cell_id, cell_id))
	if parent == cell_id:
		return cell_id
	var root := _find_water_component_root(parent)
	water_component_parent[cell_id] = root
	return root


func _union_water_components(first_id: String, second_id: String) -> void:
	var first_root := _find_water_component_root(first_id)
	var second_root := _find_water_component_root(second_id)
	if first_root == second_root:
		return
	if int(water_component_size.get(first_root, 1)) < int(water_component_size.get(second_root, 1)):
		var swap_root := first_root
		first_root = second_root
		second_root = swap_root
	water_component_parent[second_root] = first_root
	water_component_roots.erase(second_root)
	water_component_size[first_root] = int(water_component_size.get(first_root, 1)) + int(water_component_size.get(second_root, 1))
	var first_min_id := str(water_component_min_cell_id.get(first_root, first_root))
	var second_min_id := str(water_component_min_cell_id.get(second_root, second_root))
	water_component_min_cell_id[first_root] = first_min_id if first_min_id < second_min_id else second_min_id
	water_component_accessible[first_root] = bool(water_component_accessible.get(first_root, false)) or bool(water_component_accessible.get(second_root, false))
	water_component_size.erase(second_root)
	water_component_min_cell_id.erase(second_root)
	water_component_accessible.erase(second_root)


func _setup_lighting() -> void:
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	world_sky_material = ProceduralSkyMaterial.new()
	world_sky_material.sky_top_color = Color(0.22, 0.39, 0.57)
	world_sky_material.sky_horizon_color = Color(0.72, 0.79, 0.79)
	world_sky_material.ground_bottom_color = Color(0.16, 0.20, 0.16)
	world_sky_material.ground_horizon_color = Color(0.58, 0.65, 0.59)
	sky.sky_material = world_sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.20
	world_environment.environment = environment
	add_child(world_environment)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "Sun"
	sun_light.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun_light.light_energy = 1.50
	sun_light.shadow_enabled = true
	add_child(sun_light)
	_update_lighting()


func _update_lighting() -> void:
	if world_clock == null or world_environment == null or world_environment.environment == null or sun_light == null:
		return
	var hour := float(world_clock.call("get_hour_of_day"))
	var daylight := float(world_clock.call("get_daylight_factor"))
	var day_fraction := hour / 24.0
	# The sun rises in the east, reaches its highest point around noon, and sets west.
	var solar_altitude_degrees := lerpf(8.0, -82.0, daylight)
	var solar_azimuth_degrees := lerpf(-110.0, 70.0, day_fraction)
	sun_light.rotation_degrees = Vector3(solar_altitude_degrees, solar_azimuth_degrees, 0.0)
	sun_light.light_energy = 0.02 + 1.48 * daylight
	var environment := world_environment.environment
	environment.ambient_light_energy = 0.12 + 1.08 * daylight
	environment.background_energy_multiplier = 0.12 + 0.88 * daylight
	var night_top := Color(0.008, 0.015, 0.045)
	var night_horizon := Color(0.025, 0.035, 0.075)
	world_sky_material.sky_top_color = night_top.lerp(Color(0.22, 0.39, 0.57), daylight)
	world_sky_material.sky_horizon_color = night_horizon.lerp(Color(0.72, 0.79, 0.79), daylight)
	world_sky_material.ground_bottom_color = Color(0.008, 0.012, 0.02).lerp(Color(0.16, 0.20, 0.16), daylight)
	world_sky_material.ground_horizon_color = Color(0.015, 0.02, 0.035).lerp(Color(0.58, 0.65, 0.59), daylight)


func get_ambient_temperature_c() -> float:
	if environment_temperature == null:
		return 18.0
	return float(environment_temperature.call("get_ambient_temperature_c"))


func get_world_clock_diagnostics() -> Dictionary:
	if world_clock == null:
		return {}
	return {
		"day": int(world_clock.call("get_day_index")) + 1,
		"time": str(world_clock.call("get_time_string")),
		"speed": float(world_clock.call("get_speed")),
		"ambient_temperature_c": get_ambient_temperature_c()
	}



func _spawn_bison_pack() -> void:
	var angle := rng.randf_range(0.0, TAU)
	var radius := 16.0
	var center := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	center.y = get_terrain_height(center.x, center.z)
	bison_mobs = BisonMobScript.spawn_pack(self, self, center, WORLD_SEED)
	if bison_mobs.size() != BisonMobScript.PACK_SIZE:
		push_error("Bison pack spawned %d of %d expected animals." % [bison_mobs.size(), BisonMobScript.PACK_SIZE])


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


func get_ambient_light_energy() -> float:
	var daylight := float(world_clock.call("get_daylight_factor")) if world_clock != null else 0.0
	return 0.28 + 0.42 * daylight


func get_effective_vision_range(position: Vector3, base_range: float) -> float:
	var illumination := get_ambient_light_energy()
	for source_variant in get_local_light_sources():
		var source: Dictionary = source_variant
		if str(source.get("source_type", "")) != "local_light":
			continue
		var radius := maxf(0.0, float(source.get("range", 0.0)))
		if radius <= 0.0:
			continue
		var normalized_distance := clampf(position.distance_to(source.get("position", Vector3.ZERO)) / radius, 0.0, 1.0)
		var smooth_falloff := normalized_distance * normalized_distance * (3.0 - 2.0 * normalized_distance)
		illumination += float(source.get("energy", 0.0)) * (1.0 - smooth_falloff)
	var vision_factor := clampf(illumination / 0.70, 0.15, 1.0)
	return maxf(0.0, base_range) * vision_factor


func get_terrain_illumination_sources() -> Array[Dictionary]:
	var daylight := float(world_clock.call("get_daylight_factor")) if world_clock != null else 0.0
	var sources: Array[Dictionary] = [{
		"source_type": "ambient",
		"energy": get_ambient_light_energy(),
		"sun_direction": sun_light.global_basis.z.normalized() if sun_light != null else Vector3.UP,
		"sun_energy": 0.85 * daylight
	}]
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
			"source_type": "vision",
			"position": meeple.global_position,
			"node": meeple,
			"direction": vision_direction,
			"range": get_effective_vision_range(meeple.global_position, float(vision.get("vision_range"))),
			"angle_degrees": float(vision.get("vision_angle_degrees"))
		})
	sources.append_array(get_local_light_sources())
	return sources


## Returns the same lit local sources as terrain illumination, with thermal output.
func get_local_light_sources() -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	for fire in get_tree().get_nodes_in_group("campfire"):
		if not fire is Node3D or not is_instance_valid(fire):
			continue
		var fire_visual := fire.find_child("CampfireVisual", true, false)
		if fire_visual == null or not bool(fire_visual.get("lit")):
			continue
		sources.append({
			"source_type": "local_light",
			"position": (fire_visual as Node3D).global_position + Vector3(0.0, 0.45, 0.0),
			"range": 10.0,
			"energy": 1.6,
			"heat_output_c": 36.0,
			"color": Color(1.0, 0.55, 0.2)
		})
	for torch in get_tree().get_nodes_in_group("torch_light_source"):
		if not torch is Node3D or not is_instance_valid(torch):
			continue
		var flame_offset: Vector3 = torch.get_meta("torch_flame_local_position", Vector3(0.0, 0.62, 0.0))
		sources.append({
			"source_type": "local_light",
			"position": (torch as Node3D).global_transform * flame_offset,
			"range": 3.0,
			"energy": 1.3,
			"heat_output_c": 14.0,
			"color": Color(1.0, 0.55, 0.2)
		})
	return sources


func get_thermal_heat_sources() -> Array[Dictionary]:
	var heat_sources: Array[Dictionary] = []
	for source in get_terrain_illumination_sources():
		if str(source.get("source_type", "")) != "local_light":
			continue
		if float(source.get("heat_output_c", 0.0)) <= 0.0:
			continue
		heat_sources.append(source)
	return heat_sources


const LEAN_TO_PROTECTION_RADIUS_METRES := 3.0


## Returns full shelter protection while inside a constructed lean-to's cover area.
## This shared query is also available to future weather/exposure systems.
func get_shelter_protection_factor(position: Vector3) -> float:
	var protection := 0.0
	for shelter in get_tree().get_nodes_in_group("crafting_world_object"):
		if not is_instance_valid(shelter) or not shelter is Node3D:
			continue
		if str(shelter.get("output_id")) != "lean_to":
			continue
		var distance := position.distance_to((shelter as Node3D).global_position)
		if distance <= LEAN_TO_PROTECTION_RADIUS_METRES:
			protection = maxf(protection, 1.0)
	return protection


func _process(delta: float) -> void:
	var frame_started := Time.get_ticks_usec()
	_update_lighting()
	var terrain_gate_started := Time.get_ticks_usec()
	_update_pending_environment_visibility()
	_record_performance_sample("terrain_environment_visibility_gate", Time.get_ticks_usec() - terrain_gate_started)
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
		var crafting_started := Time.get_ticks_usec()
		crafting_job_manager.call("advance_all", delta)
		_record_performance_sample("crafting_job_advance", Time.get_ticks_usec() - crafting_started)
	if community_manager != null:
		var community_started := Time.get_ticks_usec()
		community_manager.call("update", delta)
		_record_performance_sample("community_manager_update", Time.get_ticks_usec() - community_started)
	_record_performance_sample("world_process_frame", Time.get_ticks_usec() - frame_started)
	if performance_diagnostics_enabled:
		performance_diagnostics_elapsed += delta
		if performance_diagnostics_elapsed >= maxf(1.0, performance_diagnostics_interval_seconds):
			performance_diagnostics_elapsed = 0.0
			_print_performance_diagnostics()


func create_environment_object(parent: Node3D, record: Dictionary) -> Node3D:
	var object := environment_factory.call("create_environment_object", parent, record) as Node3D
	if object == null:
		return null
	var terrain_cell: Vector2i = WorldHexGridScript.world_to_hex(object.global_position if object.is_inside_tree() else object.position)
	var terrain_ready := terrain_renderer != null and terrain_renderer.has_method("is_cell_rendered") and bool(terrain_renderer.call("is_cell_rendered", terrain_cell))
	if not terrain_ready:
		object.set_meta("terrain_gate_original_visible", object.visible)
		object.visible = false
		object.add_to_group("terrain_pending_visibility")
	return object


func _update_pending_environment_visibility() -> void:
	if terrain_renderer == null or not is_instance_valid(terrain_renderer):
		return
	for object_variant in get_tree().get_nodes_in_group("terrain_pending_visibility"):
		var object := object_variant as Node3D
		if object == null or not is_instance_valid(object):
			continue
		var cell: Vector2i = WorldHexGridScript.world_to_hex(object.global_position)
		if not bool(terrain_renderer.call("is_cell_rendered", cell)):
			continue
		object.remove_from_group("terrain_pending_visibility")
		object.visible = bool(object.get_meta("terrain_gate_original_visible", true))
		object.remove_meta("terrain_gate_original_visible")


func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
	var object_id := str(world_state_store.call("create_dynamic_object", material_id, at))
	var pickup := _instantiate_resource_pickup(self, object_id, material_id, at)
	if environment_lifecycle != null:
		environment_lifecycle.call("track_dynamic_pickup", pickup)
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
		var initial_drives: Dictionary = meeple_drive_profiles[i] if i < meeple_drive_profiles.size() else {}
		meeple.call("setup", self, spawn, i, initial_traits, initial_drives)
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
	var society_hud := Node.new()
	society_hud.set_script(SocietyHudScript)
	society_hud.name = "SocietyHud"
	society_hud.call("configure", self)
	add_child(society_hud)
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
	if environment_lifecycle != null:
		environment_lifecycle.call("activate_hex", cell)


func _get_or_create_persistent_berry_bush(record: Dictionary) -> Node3D:
	return environment_lifecycle.call("get_or_create_persistent_berry_bush", record) as Node3D if environment_lifecycle != null else null


func _discover_berry_bushes_in_hex(cell: Vector2i) -> int:
	return int(environment_lifecycle.call("discover_berry_bushes_in_hex", cell)) if environment_lifecycle != null else 0


func _get_or_create_persistent_rock(record: Dictionary) -> Node3D:
	return environment_lifecycle.call("get_or_create_persistent_rock", record) as Node3D if environment_lifecycle != null else null


func _discover_rocks_in_hex(cell: Vector2i) -> int:
	return int(environment_lifecycle.call("discover_rocks_in_hex", cell)) if environment_lifecycle != null else 0


func _get_or_create_persistent_crafting_world_object(record: Dictionary) -> Node3D:
	return environment_lifecycle.call("get_or_create_persistent_crafting_world_object", record) as Node3D if environment_lifecycle != null else null


func _get_or_create_persistent_tree(record: Dictionary) -> Node3D:
	return environment_lifecycle.call("get_or_create_persistent_tree", record) as Node3D if environment_lifecycle != null else null


func _discover_trees_in_hex(cell: Vector2i) -> int:
	return int(environment_lifecycle.call("discover_trees_in_hex", cell)) if environment_lifecycle != null else 0


func get_environment_cache_diagnostics() -> Dictionary:
	if environment_data_cache == null:
		return {}
	return environment_data_cache.call("get_diagnostics")


func _restore_dynamic_objects_for_cell(cell: Vector2i, chunk_coordinates: Array[Vector2i], live_objects: Array[Node3D]) -> int:
	return int(environment_lifecycle.call("restore_dynamic_objects_for_cell", cell, chunk_coordinates, live_objects)) if environment_lifecycle != null else 0


func _remember_hex(cell: Vector2i) -> void:
	if environment_lifecycle != null:
		environment_lifecycle.call("remember_hex", cell)


func _set_hex_terrain(cell: Vector2i, remembered: bool) -> void:
	# Only Meeple discovery transitions may add terrain to the renderable world.
	# Camera streaming controls residency, never discovery.
	if terrain_renderer != null and is_instance_valid(terrain_renderer):
		terrain_renderer.call("set_cell_state", cell, remembered)



## Return only live objects owned by active hexes, avoiding a scene-wide
## group scan. The final distance filter keeps vision work local to its observer.


func _unindex_cell_perceivable_objects(cell_id: String) -> void:
	if environment_lifecycle != null:
		environment_lifecycle.call("unindex_cell_perceivable_objects", cell_id)
	elif perception_index != null:
		perception_index.call("unindex_cell", cell_id)


func _cache_cell_perceivable_objects(cell_id: String, objects: Array[Node3D]) -> void:
	if environment_lifecycle != null:
		environment_lifecycle.call("cache_cell_perceivable_objects", cell_id, objects)
	elif perception_index != null:
		perception_index.call("cache_cell_objects", cell_id, objects)


func get_active_perceivable_objects_near(observer_position: Vector3, max_distance: float) -> Array[Node3D]:
	if perception_index == null:
		return []
	return perception_index.call("get_objects_near", observer_position, max_distance)


func _track_cell_object(cell: Vector2i, object: Node3D) -> void:
	if environment_lifecycle != null:
		environment_lifecycle.call("track_cell_object", cell, object)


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
	if environment_lifecycle != null:
		environment_lifecycle.call("unregister_dynamic_pickup", object_id)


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
		"community": community_manager.call("get_diagnostics") if community_manager != null else {},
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


func _print_performance_diagnostics() -> void:
	var diagnostics := get_performance_diagnostics()
	var timings: Dictionary = diagnostics.get("timings", {})
	var terrain: Dictionary = diagnostics.get("terrain_rendering", {})
	print("PERF world_frame=%s ms | streaming=%s ms | crafting=%s ms | community=%s ms | community_stages_usec=%s | tracker_stages_usec=%s | terrain_step=%s ms (max %s) | terrain_finalize=%s ms (max %s) | pending_chunks=%d | loaded_chunks=%d | active_chunk_cells=%d" % [
		_format_performance_metric(timings, "world_process_frame"),
		_format_performance_metric(timings, "streaming_work"),
		_format_performance_metric(timings, "crafting_job_advance"),
		_format_performance_metric(timings, "community_manager_update"),
		str((diagnostics.get("community", {}) as Dictionary).get("stage_timings_usec", {})),
		str((diagnostics.get("community", {}) as Dictionary).get("tracker_timings_usec", {})),
		str(terrain.get("last_chunk_step_ms", 0.0)),
		str(terrain.get("max_build_step_ms", 0.0)),
		str(terrain.get("last_chunk_finalize_ms", 0.0)),
		str(terrain.get("max_chunk_finalize_ms", 0.0)),
		int(terrain.get("pending_chunks", 0)),
		int(terrain.get("loaded_chunks", 0)),
		int(terrain.get("active_chunk_cell_count", 0))
	])
	print("TERRAIN queue_wait_ms=%.2f (max %.2f) chunks_per_second=%.2f pending=%d (max %d) builder_ms=[height %.2f, geometry %.2f, mesh_create %.2f, upload %.2f, total %.2f] cell_emit_ms=[last %.2f, max %.2f] cancelled_builds=%d wildlife_ms=[last %.2f, max %.2f, avg %.2f] environment_gate_ms=%s" % [
		float(terrain.get("last_chunk_queue_wait_ms", 0.0)),
		float(terrain.get("max_chunk_queue_wait_ms", 0.0)),
		float(terrain.get("chunks_completed_per_second", 0.0)),
		int(terrain.get("pending_chunks", 0)),
		int(terrain.get("max_pending_chunks", 0)),
		float(terrain.get("builder_height_sampling_ms", 0.0)),
		float(terrain.get("builder_geometry_buffer_ms", 0.0)),
		float(terrain.get("builder_mesh_creation_ms", 0.0)),
		float(terrain.get("builder_mesh_upload_ms", 0.0)),
		float(terrain.get("builder_total_build_ms", 0.0)),
		float(terrain.get("builder_last_cell_emit_ms", 0.0)),
		float(terrain.get("builder_max_cell_emit_ms", 0.0)),
		int(terrain.get("chunk_builds_cancelled", 0)),
		float(terrain.get("wildlife_illumination_last_ms", 0.0)),
		float(terrain.get("wildlife_illumination_max_ms", 0.0)),
		float(terrain.get("wildlife_illumination_average_ms", 0.0)),
		_format_performance_metric(timings, "terrain_environment_visibility_gate")
	])


func _format_performance_metric(timings: Dictionary, metric_name: String) -> String:
	var metric: Dictionary = timings.get(metric_name, {})
	return "%.2f (max %.2f)" % [
		float(metric.get("last_usec", 0)) / 1000.0,
		float(metric.get("max_usec", 0)) / 1000.0
	]
