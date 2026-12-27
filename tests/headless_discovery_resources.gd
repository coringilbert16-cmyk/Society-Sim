extends SceneTree

class TestWorld:
	extends Node3D

	func get_terrain_height(_x: float, _z: float) -> float:
		return 0.0

	func get_active_perceivable_objects_near(_observer_position: Vector3, _max_distance: float) -> Array[Node3D]:
		return []

	func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
		var pickup := Node3D.new()
		pickup.set_meta("resource_material_id", material_id)
		pickup.set_meta("object_type_id", "material_" + material_id)
		pickup.set_meta("discovery_instance_id", "test_resource_" + material_id + "_" + str(get_child_count()))
		pickup.set_meta("observation_data", {"visible_form": "A loose piece"})
		pickup.add_to_group("perceivable")
		pickup.position = at
		add_child(pickup)
		return pickup


var failures: Array[String] = []
var scheduled_requests: Array[Dictionary] = []


func _test_terrain_height(_x: float, _z: float) -> float:
	return 2.0


func _test_remembered_state(_cell: Vector2i) -> bool:
	return true


func _capture_scheduled_request(request_data: Dictionary) -> void:
	scheduled_requests.append(request_data)
	OS.delay_usec(2000)


func _initialize() -> void:
	_run_tests()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)


func _run_tests() -> void:
	var physical_traits := TraitCatalog.get_trait_ids("physical")
	var perception_traits := TraitCatalog.get_trait_ids("perception")
	_check(physical_traits.has("strength") and physical_traits.has("endurance") and physical_traits.has("agility") and physical_traits.has("constitution") and physical_traits.has("speed"), "Strength, Endurance, Agility, Constitution, and Speed are physical traits")
	_check(not physical_traits.has("sight") and not physical_traits.has("hearing") and not physical_traits.has("smell"), "sensory traits are not classified as physical")
	_check(perception_traits.has("sight") and perception_traits.has("hearing") and perception_traits.has("smell"), "Sight, Hearing, and Smell belong to Perception")

	var baseline_profile := CharacterProfile.new()
	_check(baseline_profile.get_strength() == 50 and baseline_profile.get_endurance() == 50 and baseline_profile.get_agility() == 50 and baseline_profile.get_constitution() == 50, "unassigned general physical traits use the neutral midpoint")
	_check(is_equal_approx(baseline_profile.get_speed(), 1.4), "unassigned Speed uses the ordinary walking reference pace")

	var assigned_profile := CharacterProfile.new()
	_check(assigned_profile.set_innate_traits({"strength": 83, "endurance": 61, "agility": 42, "constitution": 95, "speed": 5.2}), "individual physical trait values pass validation")
	_check(assigned_profile.get_strength() == 83 and assigned_profile.get_endurance() == 61 and assigned_profile.get_agility() == 42 and assigned_profile.get_constitution() == 95, "profile retains its individual integer physical values")
	_check(is_equal_approx(assigned_profile.get_speed(), 5.2), "profile retains Speed as metres per second")

	var other_profile := CharacterProfile.new()
	_check(other_profile.set_innate_traits({"strength": 17, "speed": 1.0}), "a second individual can receive different partial trait values")
	_check(other_profile.get_strength() == 17 and assigned_profile.get_strength() == 83, "individual trait values remain separate between profiles")
	_check(not other_profile.set_innate_traits({"strength": 17.5}), "decimal values are rejected for 0–100 physical ratings")
	_check(not other_profile.set_innate_traits({"agility": 101}), "general physical ratings above 100 are rejected")
	_check(not other_profile.set_innate_traits({"constitution": -1}), "general physical ratings below zero are rejected")
	_check(not other_profile.set_innate_traits({"speed": 12.5}), "Speed above the human reference ceiling is rejected")
	_check(not other_profile.set_innate_traits({"speed": -0.1}), "negative Speed is rejected")

	var faster_meeple := Node3D.new()
	faster_meeple.set_script(load("res://scripts/meeple.gd"))
	root.add_child(faster_meeple)
	faster_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 100, {"speed": 4.0, "strength": 75})
	_check(is_equal_approx(float(faster_meeple.get("walk_speed")), 4.0), "meeple movement ceiling uses its assigned Speed in metres per second")
	_check(is_equal_approx(float(faster_meeple.call("_get_physical_strength")), 3.0), "Strength ratings convert to the existing physical force scale")
	faster_meeple.queue_free()

	var movement_world := TestWorld.new()
	root.add_child(movement_world)
	var movement_meeple := Node3D.new()
	root.add_child(movement_meeple)
	var movement_controller: Node = load("res://scripts/characters/meeple_movement_controller.gd").new()
	root.add_child(movement_controller)
	movement_controller.call("setup", movement_meeple, movement_world, null, null, null, 2.0)
	movement_controller.call("_start_hop", Vector3(5.0, 0.0, 0.0))
	_check(not bool(movement_controller.get("is_landing")), "movement controller starts a hop toward its target")
	_check(is_equal_approx(float(movement_controller.get("hop_end").x), 0.6), "hop distance uses movement speed and hop duration")
	movement_controller.call("update_hopping_movement", 0.15, Vector3(5.0, 0.0, 0.0))
	_check(is_equal_approx(movement_meeple.position.x, 0.3), "meeple advances halfway through the hop")
	movement_controller.call("update_hopping_movement", 0.15, Vector3(5.0, 0.0, 0.0))
	_check(bool(movement_controller.get("is_landing")) and is_equal_approx(movement_meeple.position.x, 0.6), "meeple lands at the calculated hop endpoint")
	movement_controller.free()
	movement_meeple.free()
	movement_world.free()

	var strength_profile := CharacterProfile.new()
	_check(strength_profile.set_innate_traits({"strength": 75}), "Strength can be assigned independently")
	_check(strength_profile.get_strength() == 75, "character profile exposes baseline Strength as an integer")
	var endurance_profile := CharacterProfile.new()
	_check(endurance_profile.set_innate_traits({"endurance": 65}), "Endurance can be assigned independently")
	_check(endurance_profile.get_endurance() == 65, "character profile exposes baseline Endurance as an integer")
	var agility_profile := CharacterProfile.new()
	_check(agility_profile.set_innate_traits({"agility": 55}), "Agility can be assigned independently")
	_check(agility_profile.get_agility() == 55, "character profile exposes baseline Agility as an integer")
	var speed_profile := CharacterProfile.new()
	_check(speed_profile.set_innate_traits({"speed": 3.6}), "Speed can be assigned independently")
	_check(is_equal_approx(speed_profile.get_speed(), 3.6), "character profile exposes baseline Speed in metres per second")
	var constitution_profile := CharacterProfile.new()
	_check(constitution_profile.set_innate_traits({"constitution": 45}), "Constitution can be assigned independently")
	_check(constitution_profile.get_constitution() == 45, "character profile exposes baseline Constitution as an integer")

	var world := TestWorld.new()
	root.add_child(world)
	var registry := WorldKnowledge.new()
	world.add_child(registry)

	var first := CharacterProfile.new()
	first.character_id = "meeple_a"
	var second := CharacterProfile.new()
	second.character_id = "meeple_b"

	var tree_a := Node3D.new()
	tree_a.set_meta("object_type_id", "tree")
	tree_a.set_meta("discovery_instance_id", "tree_a")
	tree_a.set_meta("observation_data", {"visible_form": "A tree"})
	world.add_child(tree_a)
	var first_discovery := registry.observe_object(first, tree_a)
	var universal_name := str(registry.object_types["tree"]["universal_name"])
	var tree_b := Node3D.new()
	tree_b.set_meta("object_type_id", "tree")
	tree_b.set_meta("discovery_instance_id", "tree_b")
	tree_b.set_meta("observation_data", {"visible_form": "Another tree"})
	world.add_child(tree_b)
	var second_discovery := registry.observe_object(second, tree_b)
	_check(bool(first_discovery["new_type"]), "first tree observation creates the species type")
	_check(not bool(second_discovery["new_type"]), "another tree instance does not create a new type")
	_check(str(second_discovery["known_name"]).is_empty(), "later observer does not automatically learn the universal name")
	_check(str(registry.object_types["tree"]["universal_name"]) == universal_name, "tree species keeps one universal name")

	var bush := Node3D.new()
	bush.set_meta("object_type_id", "berry_bush")
	bush.set_meta("discovery_instance_id", "bush_1")
	bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
	bush.set_meta("observation_data", {"visible_form": "A berry bush"})
	world.add_child(bush)
	registry.observe_object(first, bush)
	var berry := Node3D.new()
	berry.set_meta("object_type_id", "berry")
	berry.set_meta("discovery_instance_id", "berry_1")
	berry.set_meta("resource_material_id", "berries")
	berry.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	bush.add_child(berry)
	registry.observe_object(first, berry)
	var broke_bush := registry.attempt_break(first, bush)
	_check(broke_bush, "berry bush can be broken")
	_check(bush.is_queued_for_deletion(), "broken bush is removed")
	_check(not first.knowledge.has("material_plant_fiber"), "released material is not automatically understood")
	_check(int(first.inventory.get("plant_fiber", 0)) == 0, "breaking does not directly add inventory")
	var fiber_pickups := 0
	var stick_pickups := 0
	var released_berry: Node3D
	for child in world.get_children():
		if child is Node3D and child.has_meta("resource_material_id"):
			match str(child.get_meta("resource_material_id")):
				"plant_fiber": fiber_pickups += 1
				"sticks": stick_pickups += 1
				"berries": released_berry = child
	_check(fiber_pickups == 2 and stick_pickups == 3, "bush releases all configured fiber and stick pieces")
	_check(is_instance_valid(released_berry) and released_berry.get_parent() == world, "existing berries are released as world objects")

	var first_pickup: Node3D
	for child in world.get_children():
		if child is Node3D and str(child.get_meta("resource_material_id", "")) == "plant_fiber":
			first_pickup = child
			break
	var second_fiber := world.spawn_resource_pickup("plant_fiber", first_pickup.position + Vector3(0.2, 0.0, 0.2))
	var collected := registry.attempt_pickup(first, first_pickup, 2)
	_check(collected == 2, "stronger pickup batch collects two actual nearby pieces")
	_check(int(first.inventory.get("plant_fiber", 0)) == 2, "only collected pieces enter inventory")

	var tree := Node3D.new()
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", "tree_c")
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	world.add_child(tree)
	var weak_attempt := registry.attempt_break(first, tree, 1.0)
	_check(not weak_attempt and str(tree.get_meta("break_stage")) == "standing_tree", "insufficient strength cannot knock down a tree")
	var knockdown := registry.attempt_break(first, tree, 2.0)
	_check(knockdown and str(tree.get_meta("break_stage")) == "fallen_tree", "sufficient strength knocks down a tree without breaking it apart")
	var fell_break := registry.attempt_break(first, tree, 2.0)
	_check(fell_break and tree.is_queued_for_deletion(), "fallen tree can be broken separately")
	var wood_count := 0
	for child in world.get_children():
		if child is Node3D and str(child.get_meta("resource_material_id", "")) == "wood":
			wood_count += 1
	_check(wood_count == 3, "fallen tree releases its wood pieces")

	var food := Node3D.new()
	food.set_meta("object_type_id", "food_test")
	food.set_meta("discovery_instance_id", "food_1")
	food.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	world.add_child(food)
	registry.observe_object(first, food)
	var state := CharacterState.new()
	state.hunger = 40.0
	var ate := registry.attempt_eat(first, state, food)
	_check(ate and food.is_queued_for_deletion(), "food can be eaten")
	_check(is_equal_approx(state.hunger, 25.0), "eating applies the nutrition effect")
	_check(first.knowledge["food_test"]["evidence"].size() == 1, "eating records individual evidence")


	# Shared hex discovery, ownership, and progressive queue behavior.
	var hex_grid = load("res://scripts/world_hex_grid.gd")
	var hex_registry = load("res://scripts/world_hex_registry.gd").new()
	var hex_queue = load("res://scripts/world_hex_generation_queue.gd").new()
	var origin_cell := Vector2i(-4, 7)
	var radius_one: Array[Vector2i] = hex_grid.hex_footprint(origin_cell, 1)
	_check(radius_one.size() == 7, "hex reveal footprint has the expected seven cells at radius one")
	_check(hex_grid.world_to_hex(Vector3(hex_grid.cell_center(origin_cell).x, 0.0, hex_grid.cell_center(origin_cell).y)) == origin_cell, "hex cell centers round-trip at signed coordinates")
	var first_footprint: Array[Vector2i] = hex_grid.hex_footprint(origin_cell, 1)
	var second_center := origin_cell + Vector2i(1, 0)
	var second_footprint: Array[Vector2i] = hex_grid.hex_footprint(second_center, 1)
	var first_transitions: Dictionary = hex_registry.reconcile_active_footprints({"meeple_a": first_footprint})
	_check(first_transitions["activated"].size() == 7, "first Meeple activates its full hex footprint")
	var shared_transitions: Dictionary = hex_registry.reconcile_active_footprints({
		"meeple_a": first_footprint,
		"meeple_b": second_footprint
	})
	_check(shared_transitions["activated"].size() == 3, "overlapping Meeple footprints activate only newly covered hexes")
	_check(hex_registry.get_active_owner_ids(origin_cell).size() == 2, "overlapping hexes retain both active Meeple owners")
	var distant_center := origin_cell + Vector2i(12, 0)
	var departed: Dictionary = hex_registry.reconcile_active_footprints({
		"meeple_b": hex_grid.hex_footprint(distant_center, 1)
	})
	_check(departed["deactivated"].size() == 10, "cells with no remaining owner deactivate")
	_check(hex_registry.get_cell_state(origin_cell) == "remembered", "deactivated discovered cells remain remembered")
	_check(hex_registry.get_cell_state(distant_center) == "active", "newly revealed distant cells become active")
	hex_queue.request(origin_cell, true)
	hex_queue.request(origin_cell, false)
	_check(hex_queue.get_pending_count() == 1, "hex generation queue coalesces duplicate cell requests")
	var nearest_centers: Array[Vector2i] = [distant_center]
	var queued_request: Dictionary = hex_queue.pop_nearest(nearest_centers)
	_check(not bool(queued_request["active"]), "latest desired visibility state replaces stale queued work")

	# Existing requests retain their enqueue-time priority as Meeples move.
	# Only newly queued work is prioritized against the latest Meeple centers.
	var middle_cell := origin_cell + Vector2i(5, 0)
	hex_queue.request(origin_cell, true)
	hex_queue.request(middle_cell, true)
	hex_queue.request(distant_center, true)
	var centers_at_origin: Array[Vector2i] = [origin_cell]
	var nearest_request: Dictionary = hex_queue.pop_nearest(centers_at_origin)
	_check(nearest_request.get("cell", Vector2i.ZERO) == origin_cell, "generation queue returns the nearest pending hex first")
	var centers_at_distant: Array[Vector2i] = [distant_center]
	var retained_priority_request: Dictionary = hex_queue.pop_nearest(centers_at_distant)
	_check(retained_priority_request.get("cell", Vector2i.ZERO) == middle_cell, "moving Meeples does not rebuild or reorder existing pending requests")
	var final_priority_request: Dictionary = hex_queue.pop_nearest(centers_at_distant)
	_check(final_priority_request.get("cell", Vector2i.ZERO) == distant_center, "existing queued work retains its original distance order")

	# New requests use the latest centers and can be inserted ahead of older work.
	hex_queue.request(origin_cell, true)
	hex_queue.request(distant_center, true)
	var newly_prioritized_request: Dictionary = hex_queue.pop_nearest(centers_at_distant)
	_check(newly_prioritized_request.get("cell", Vector2i.ZERO) == distant_center, "new requests use the latest Meeple centers for priority")

	# Duplicate requests coalesce without repeating distance calculations.
	var priority_count_before_duplicate := int(hex_queue.call("get_diagnostics").get("priority_calculation_count", 0))
	hex_queue.request(origin_cell, true)
	hex_queue.request(origin_cell, false)
	var duplicate_diagnostics: Dictionary = hex_queue.call("get_diagnostics")
	_check(int(duplicate_diagnostics.get("pending", 0)) == 1, "duplicate queue requests coalesce to one pending cell")
	_check(int(duplicate_diagnostics.get("priority_calculation_count", 0)) == priority_count_before_duplicate, "coalesced requests do not calculate priority until first processing")
	var coalesced_request: Dictionary = hex_queue.pop_nearest(centers_at_distant)
	_check(not bool(coalesced_request.get("active", true)), "coalesced queue request preserves the latest desired state")

	# A large backlog is not rescanned when additional requests arrive.
	var backlog_queue = load("res://scripts/world_hex_generation_queue.gd").new()
	for request_index in range(1000):
		backlog_queue.request(Vector2i(request_index, 0), true)
	var backlog_centers: Array[Vector2i] = [Vector2i.ZERO]
	var backlog_first: Dictionary = backlog_queue.pop_nearest(backlog_centers)
	var backlog_priorities_before := int(backlog_queue.call("get_diagnostics").get("priority_calculation_count", 0))
	for request_index in range(1000, 2000):
		backlog_queue.request(Vector2i(request_index, 0), true)
	var backlog_diagnostics: Dictionary = backlog_queue.call("get_diagnostics")
	_check(backlog_first.get("cell", Vector2i(-1, -1)) == Vector2i.ZERO, "large streaming backlog begins with the nearest cell")
	_check(int(backlog_diagnostics.get("pending", 0)) == 1999, "large streaming backlog retains all unprocessed and newly queued cells")
	_check(int(backlog_diagnostics.get("priority_calculation_count", 0)) == backlog_priorities_before, "adding a thousand requests does not recalculate the existing backlog")
	backlog_queue.pop_nearest(backlog_centers)
	_check(int(backlog_queue.call("get_diagnostics").get("priority_calculation_count", 0)) == 2000, "only newly added backlog entries receive priority calculations")


	# The interest controller owns discovery reconciliation independently of rendering.
	var interest_controller = load("res://scripts/world_interest_controller.gd").new()
	var interest_meeple := Node3D.new()
	root.add_child(interest_meeple)
	interest_meeple.name = "InterestControllerTestMeeple"
	interest_meeple.position = Vector3.ZERO
	var interest_first: Dictionary = interest_controller.call("reconcile_meeples", [interest_meeple], 0)
	_check(interest_first.get("activated", []).size() == 1, "interest controller activates the first Meeple's current hex")
	var interest_unchanged: Dictionary = interest_controller.call("reconcile_meeples", [interest_meeple], 0)
	_check(interest_unchanged.is_empty(), "interest controller skips unchanged Meeple centers")
	interest_meeple.position = Vector3(0.15, 0.0, 0.0)
	var interest_subhex_move: Dictionary = interest_controller.call("reconcile_meeples", [interest_meeple], 0)
	_check(interest_subhex_move.get("activated", []).is_empty() and interest_subhex_move.get("deactivated", []).is_empty(), "sub-hex movement does not rebuild unchanged active discovery footprints")
	interest_meeple.position = Vector3(4.0, 0.0, 0.0)
	var interest_moved: Dictionary = interest_controller.call("reconcile_meeples", [interest_meeple], 0)
	_check(interest_moved.get("activated", []).size() == 1 and interest_moved.get("deactivated", []).size() == 1, "interest controller reports only the cells affected by Meeple movement")
	interest_meeple.free()

	# Vision cones permanently discover terrain ahead, and facing changes are reconciled even within the same hex.
	var cone_controller = load("res://scripts/world_interest_controller.gd").new()
	var cone_meeple := Node3D.new()
	root.add_child(cone_meeple)
	var cone_vision: Node3D = load("res://scripts/characters/vision.gd").new()
	cone_vision.name = "Vision"
	cone_vision.set("vision_range", 2.0)
	cone_vision.set("vision_angle_degrees", 90.0)
	cone_meeple.add_child(cone_vision)
	var cone_ahead := Vector2i(0, -3)
	var cone_behind := Vector2i(0, 3)
	cone_controller.call("reconcile_meeples", [cone_meeple], 0)
	_check(cone_controller.call("get_cell_state", cone_ahead) == "remembered", "Meeple vision cone discovers terrain ahead without activating its simulation")
	_check(cone_controller.call("get_cell_state", cone_behind) == "unknown", "Meeple vision cone does not discover terrain behind its facing")
	cone_meeple.rotation.y = PI
	var rotated_cone_transitions: Dictionary = cone_controller.call("reconcile_meeples", [cone_meeple], 0)
	_check(cone_controller.call("get_cell_state", cone_behind) == "remembered" and rotated_cone_transitions.get("vision_discovered", []).size() > 0, "vision discovery updates when a Meeple turns without changing hex")
	var stage_counts: Dictionary = rotated_cone_transitions.get("visibility_stage_counts", {})
	var stage_timings: Dictionary = rotated_cone_transitions.get("visibility_stages_usec", {})
	_check(int(stage_counts.get("vision_cells_visited", 0)) > 0 and stage_counts.has("registry_discovery_writes"), "visibility reconciliation reports visited cells and registry write counts")
	_check(stage_timings.has("vision_footprint_build") and stage_timings.has("vision_cell_processing") and stage_timings.has("active_registry_reconcile"), "visibility reconciliation reports separate footprint, cell-processing, and active-registry timings")
	cone_meeple.rotation.y = 0.0
	var repeated_cone_transitions: Dictionary = cone_controller.call("reconcile_meeples", [cone_meeple], 0)
	var repeated_stage_counts: Dictionary = repeated_cone_transitions.get("visibility_stage_counts", {})
	_check(int(repeated_stage_counts.get("newly_vision_discovered", -1)) == 0 and int(repeated_stage_counts.get("registry_discovery_writes", -1)) == 0, "returning to a previously explored vision cone performs no duplicate discovery writes")
	cone_meeple.free()

	# The streaming scheduler applies both a time budget and a hard request cap.
	var streaming_scheduler = load("res://scripts/world_streaming_scheduler.gd").new()
	var scheduler_centers: Array[Vector2i] = [origin_cell]
	streaming_scheduler.request(origin_cell, true)
	streaming_scheduler.request(distant_center, true)
	scheduled_requests.clear()
	var scheduler_result: Dictionary = streaming_scheduler.process_budget(
		scheduler_centers, 1, 8, Callable(self, "_capture_scheduled_request")
	)
	_check(int(scheduler_result["processed"]) == 1 and int(scheduler_result["remaining"]) == 1, "streaming scheduler stops starting new work when its elapsed-time budget is exhausted")
	_check(bool(scheduler_result["deferred_by_budget"]), "streaming scheduler reports when work was deferred by its time budget")
	_check(scheduled_requests.size() == 1 and scheduled_requests[0]["cell"] == origin_cell, "streaming scheduler dispatches the nearest pending cell first")
	var remaining_scheduler_cells: Array[Vector2i] = streaming_scheduler.get_pending_cells()
	_check(remaining_scheduler_cells.size() == 1 and remaining_scheduler_cells[0] == distant_center, "streaming scheduler exposes pending cells for terrain section coalescing")
	var final_scheduler_result: Dictionary = streaming_scheduler.process_budget(
		scheduler_centers, 1000000, 1, Callable(self, "_capture_scheduled_request")
	)
	_check(int(final_scheduler_result["processed"]) == 1 and int(final_scheduler_result["remaining"]) == 0, "streaming scheduler drains remaining work within the available budget")

	# Environment geometry and materials are shared across repeated instances.
	var environment_library = load("res://scripts/world_environment_library.gd").new()
	_check(environment_library.get_tree_mesh() == environment_library.get_tree_mesh(), "tree instances reuse one shared mesh")
	_check(environment_library.get_bush_mesh() == environment_library.get_bush_mesh(), "bush instances reuse one shared mesh")
	_check(environment_library.get_berry_mesh() == environment_library.get_berry_mesh(), "berry instances reuse one shared mesh")
	_check(environment_library.get_rock_mesh() == environment_library.get_rock_mesh(), "rock instances reuse one shared mesh")
	_check(environment_library.get_rock_material() == environment_library.get_rock_material(), "rock instances reuse one shared material")

	# Environment object construction and mutation restoration are isolated in the factory.
	var factory_state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(factory_state_store)
	var environment_factory = load("res://scripts/world_environment_factory.gd").new()
	environment_factory.configure(factory_state_store)
	var environment_parent := Node3D.new()
	root.add_child(environment_parent)
	var factory_tree_a: Node3D = environment_factory.create_environment_object(environment_parent, {
		"id": "factory_tree_a", "type": "tree", "position": Vector3.ZERO, "scale": 1.0
	})
	var factory_tree_b: Node3D = environment_factory.create_environment_object(environment_parent, {
		"id": "factory_tree_b", "type": "tree", "position": Vector3(2.0, 0.0, 0.0), "scale": 1.0
	})
	_check(factory_tree_a != null and factory_tree_b != null, "environment factory creates deterministic tree instances")
	var factory_trees_share_mesh := false
	if factory_tree_a != null and factory_tree_b != null:
		var factory_tree_mesh_a := factory_tree_a.get_child(0) as MeshInstance3D
		var factory_tree_mesh_b := factory_tree_b.get_child(0) as MeshInstance3D
		factory_trees_share_mesh = factory_tree_mesh_a.mesh == factory_tree_mesh_b.mesh
	_check(factory_trees_share_mesh, "environment factory assigns the shared tree mesh")
	factory_state_store.call("mark_object_removed", "factory_removed_tree")
	var removed_tree: Node3D = environment_factory.create_environment_object(environment_parent, {
		"id": "factory_removed_tree", "type": "tree", "position": Vector3.ZERO, "scale": 1.0
	})
	_check(removed_tree == null, "environment factory does not restore world objects marked removed")
	var factory_pickup: Node3D = environment_factory.instantiate_resource_pickup(
		environment_parent, "factory_dynamic_wood", "wood", Vector3(3.0, 0.0, 0.0)
	)
	_check(factory_pickup.is_in_group("resource_pickup") and factory_pickup.get_meta("resource_material_id") == "wood", "environment factory creates registered dynamic pickups")
	environment_parent.free()
	factory_state_store.free()

	# Deterministic environment data is reference-counted independently of scene nodes.
	var environment_cache = load("res://scripts/world_environment_data_cache.gd").new()
	var cache_cell_a := Vector2i(0, 0)
	var cache_cell_b := Vector2i(1, 0)
	var cache_result_a: Dictionary = environment_cache.acquire_cell(
		cache_cell_a, 481516, Callable(self, "_test_terrain_height")
	)
	var cache_result_b: Dictionary = environment_cache.acquire_cell(
		cache_cell_b, 481516, Callable(self, "_test_terrain_height")
	)
	var shared_chunk_key := ""
	for chunk_a in cache_result_a["chunk_coordinates"]:
		for chunk_b in cache_result_b["chunk_coordinates"]:
			if chunk_a == chunk_b:
				shared_chunk_key = "%d,%d" % [chunk_a.x, chunk_a.y]
				break
		if not shared_chunk_key.is_empty():
			break
	var cache_diagnostics: Dictionary = environment_cache.get_diagnostics()
	_check(not shared_chunk_key.is_empty(), "nearby active hexes share deterministic environment data chunks")
	_check(int(cache_diagnostics["active_chunk_refcounts"].get(shared_chunk_key, 0)) == 2, "shared environment data chunk has two active cell references")
	environment_cache.release_cell(str(cache_result_a["cell_id"]))
	cache_diagnostics = environment_cache.get_diagnostics()
	_check(int(cache_diagnostics["active_chunk_refcounts"].get(shared_chunk_key, 0)) == 1, "shared environment data remains retained while another active hex uses it")
	_check(int(cache_diagnostics["cached_environment_chunks"]) > 0, "shared deterministic records are not evicted prematurely")
	environment_cache.release_cell(str(cache_result_b["cell_id"]))
	cache_diagnostics = environment_cache.get_diagnostics()
	_check(int(cache_diagnostics["cached_environment_chunks"]) == 0, "environment data chunks are evicted after the final active hex releases them")
	_check(int(cache_diagnostics["indexed_environment_cells"]) == 0, "evicted environment records are removed from the per-cell lookup")


	# Runtime diagnostics expose phase timings and per-vision candidate workload.
	var diagnostic_world := Node3D.new()
	diagnostic_world.set_script(load("res://scripts/world.gd"))
	diagnostic_world.call("_record_performance_sample", "test_phase", 125)
	var diagnostic_data: Dictionary = diagnostic_world.call("get_performance_diagnostics")
	_check(int(diagnostic_data["timings"]["test_phase"]["last_usec"]) == 125, "world performance diagnostics expose the latest phase timing")
	_check(int(diagnostic_data["timings"]["test_phase"]["samples"]) == 1, "world performance diagnostics count timing samples")
	diagnostic_world.free()

	var vision_world := TestWorld.new()
	var vision_observer := Node3D.new()
	vision_world.add_child(vision_observer)
	var vision_node: Node = load("res://scripts/characters/vision.gd").new()
	vision_observer.add_child(vision_node)
	vision_node.call("_update_visible_objects")
	var vision_diagnostics: Dictionary = vision_node.call("get_scan_diagnostics")
	_check(int(vision_diagnostics["scans"]) == 1, "vision diagnostics count completed scans")
	_check(int(vision_node.call("get_scan_count")) == 1, "vision exposes a stable scan revision for Meeple processing")
	_check(int(vision_diagnostics["last_candidate_count"]) == 0, "vision diagnostics report candidate workload")
	vision_world.free()


	# Spatial vision lookup excludes active objects in distant world buckets.
	var spatial_world := Node3D.new()
	root.add_child(spatial_world)
	spatial_world.set_script(load("res://scripts/world.gd"))
	var nearby_object := Node3D.new()
	nearby_object.add_to_group("perceivable")
	nearby_object.position = Vector3(1.0, 0.0, 1.0)
	root.add_child(nearby_object)
	var distant_object := Node3D.new()
	distant_object.add_to_group("perceivable")
	distant_object.position = Vector3(20.0, 0.0, 20.0)
	root.add_child(distant_object)
	var spatial_objects: Array[Node3D] = [nearby_object, distant_object]
	spatial_world.call("_cache_cell_perceivable_objects", "spatial_test_cell", spatial_objects)
	var local_candidates: Array[Node3D] = spatial_world.call("get_active_perceivable_objects_near", Vector3.ZERO, 5.0)
	_check(local_candidates.size() == 1 and local_candidates[0] == nearby_object, "spatial vision lookup returns nearby objects without scanning distant buckets")
	spatial_world.call("_unindex_cell_perceivable_objects", "spatial_test_cell")
	var after_release: Array[Node3D] = spatial_world.call("get_active_perceivable_objects_near", Vector3.ZERO, 5.0)
	_check(after_release.is_empty(), "deactivated hex removes its objects from the spatial vision index")
	nearby_object.free()
	distant_object.free()
	spatial_world.free()

	# Terrain geometry is retained across Active/Remembered state changes.
	var terrain_source: Node3D = load("res://scripts/voxel_terrain.gd").new()
	var terrain_renderer: Node3D = load("res://scripts/world_terrain_renderer.gd").new()
	root.add_child(terrain_source)
	root.add_child(terrain_renderer)
	terrain_renderer.call("configure", terrain_source, Callable(self, "_test_terrain_height"))
	var terrain_cell_a := Vector2i(-2, 3)
	var terrain_cell_b := Vector2i(-1, 3)
	terrain_renderer.call("set_cell_state", terrain_cell_a, false)
	terrain_renderer.call("set_cell_state", terrain_cell_b, false)
	var pending_terrain_cells: Array[Vector2i] = [terrain_cell_b]
	terrain_renderer.call("flush_pending_geometry", pending_terrain_cells)
	var terrain_diagnostics: Dictionary = terrain_renderer.call("get_diagnostics")
	_check(int(terrain_diagnostics["geometry_builds"]) == 0, "terrain section generation waits until queued discoveries in that section finish")
	terrain_renderer.call("flush_pending_geometry", [])
	terrain_diagnostics = terrain_renderer.call("get_diagnostics")
	_check(int(terrain_diagnostics["geometry_builds"]) == 1, "multiple newly discovered hexes are combined into one terrain section build")
	terrain_renderer.call("set_cell_state", terrain_cell_a, true)
	terrain_renderer.call("flush_pending_geometry", [])
	terrain_diagnostics = terrain_renderer.call("get_diagnostics")
	_check(int(terrain_diagnostics["geometry_builds"]) == 1, "Active-to-Remembered transition does not rebuild terrain geometry")
	_check(int(terrain_diagnostics["remembered_overlay_sections"]) == 1 and int(terrain_diagnostics["remembered_cells"]) == 1, "remembered state is represented by a lightweight overlay")
	terrain_renderer.call("set_cell_state", terrain_cell_a, false)
	terrain_renderer.call("flush_pending_geometry", [])
	terrain_diagnostics = terrain_renderer.call("get_diagnostics")
	_check(int(terrain_diagnostics["geometry_builds"]) == 1 and int(terrain_diagnostics["remembered_cells"]) == 0, "Remembered-to-Active transition removes the overlay without rebuilding terrain geometry")
	var terrain_cell_c := Vector2i(16, 3)
	var terrain_cell_d := Vector2i(24, 3)
	terrain_renderer.call("set_cell_state", terrain_cell_c, false)
	terrain_renderer.call("set_cell_state", terrain_cell_d, false)
	terrain_renderer.call("flush_pending_geometry", [], 1000000, 1)
	terrain_diagnostics = terrain_renderer.call("get_diagnostics")
	_check(int(terrain_diagnostics["geometry_builds"]) == 2 and int(terrain_diagnostics["pending_geometry_sections"]) == 1, "terrain renderer limits section construction to its configured update count")
	terrain_renderer.call("flush_pending_geometry", [], 1000000, 1)
	terrain_diagnostics = terrain_renderer.call("get_diagnostics")
	_check(int(terrain_diagnostics["geometry_builds"]) == 3 and int(terrain_diagnostics["pending_geometry_sections"]) == 0, "deferred terrain section construction resumes on the next update")
	terrain_renderer.free()
	terrain_source.free()

	# The live terrain renderer accepts only cells explicitly discovered by Meeples.
	var fog_renderer: Node3D = load("res://scripts/world_hex_terrain_renderer.gd").new()
	var visible_cell := Vector2i(0, 0)
	var remembered_cell := Vector2i(1, 0)
	var unknown_cell := Vector2i(2, 0)
	fog_renderer.call("set_cell_state", visible_cell, false)
	fog_renderer.call("set_cell_state", remembered_cell, true)
	var revealed_chunk_cells: Array[Vector2i] = fog_renderer.call(
		"_get_discovered_cells_for_chunk", Vector2i.ZERO
	)
	_check(revealed_chunk_cells.size() == 2 and revealed_chunk_cells.has(visible_cell) and revealed_chunk_cells.has(remembered_cell), "terrain chunk contains active and remembered discovered hexes")
	_check(not revealed_chunk_cells.has(unknown_cell), "unknown hexes are excluded from renderable terrain")
	_check(not bool(fog_renderer.call("is_cell_remembered", visible_cell)) and bool(fog_renderer.call("is_cell_remembered", remembered_cell)), "renderer distinguishes active terrain from remembered terrain")
	fog_renderer.get("dirty_chunks").clear()
	fog_renderer.call("set_cell_state", visible_cell, true)
	_check(bool(fog_renderer.call("is_cell_remembered", visible_cell)) and fog_renderer.get("dirty_chunks").is_empty(), "Active-to-Remembered changes update state without dirtying terrain geometry")
	fog_renderer.call("set_cell_state", visible_cell, false)
	_check(not bool(fog_renderer.call("is_cell_remembered", visible_cell)) and fog_renderer.get("dirty_chunks").is_empty(), "Remembered-to-Active changes update state without dirtying terrain geometry")
	var distant_chunk_cell := Vector2i(48, 0)
	fog_renderer.call("set_cell_state", distant_chunk_cell, true)
	var origin_chunk_cells: Array[Vector2i] = fog_renderer.call("_get_discovered_cells_for_chunk", Vector2i.ZERO)
	var next_chunk_cells: Array[Vector2i] = fog_renderer.call("_get_discovered_cells_for_chunk", Vector2i(1, 0))
	_check(origin_chunk_cells.size() == 2 and next_chunk_cells.size() == 1 and next_chunk_cells[0] == distant_chunk_cell, "terrain chunk lookup reads only its own indexed discovered cells")
	fog_renderer.free()

	# Remembered-state shading is encoded in vertex alpha so texture selection remains unchanged.
	var mesh_builder = load("res://scripts/terrain_prototype_mesh_builder.gd").new()
	var test_cell := Vector2i(0, 0)
	var test_cells: Array[Vector2i] = [test_cell]
	var active_mesh: ArrayMesh = mesh_builder.build_chunk(
		test_cells, Callable(self, "_test_terrain_height"), 1
	)
	var remembered_mesh: ArrayMesh = mesh_builder.build_chunk(
		test_cells, Callable(self, "_test_terrain_height"), 1,
		Callable(self, "_test_remembered_state")
	)
	var active_colors: PackedColorArray = active_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var remembered_colors: PackedColorArray = remembered_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_check(not active_colors.is_empty() and is_equal_approx(active_colors[0].a, 1.0), "generic terrain mesh builder preserves its active-state option")
	_check(not remembered_colors.is_empty() and absf(remembered_colors[0].a - 0.42) < 0.005, "generic terrain mesh builder preserves its remembered-state option")
	var renderer_base_mesh: ArrayMesh = mesh_builder.build_chunk(
		test_cells, Callable(self, "_test_terrain_height"), 1,
		Callable(self, "_test_remembered_state")
	)
	var renderer_base_colors: PackedColorArray = renderer_base_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_check(not renderer_base_colors.is_empty() and absf(renderer_base_colors[0].a - 0.42) < 0.005, "live terrain base geometry stays dim and relies on dynamic Meeple illumination")
	_check(not active_colors.is_empty() and not remembered_colors.is_empty() and active_colors[0].r == remembered_colors[0].r and active_colors[0].g == remembered_colors[0].g, "remembered shading preserves terrain texture classification")

	# Campfire GLB transforms are repaired before its animation begins.
	var crafted_fire := Node3D.new()
	crafted_fire.set_script(load("res://scripts/crafting/crafting_world_object.gd"))
	root.add_child(crafted_fire)
	crafted_fire.call("setup_from_record", {
		"id": "campfire_transform_test",
		"output_id": "campfire",
		"position": Vector3.ZERO,
		"configuration": {"initial_state": "ignited"}
	})
	var campfire_visual := crafted_fire.get_node_or_null("CampfireVisual") as Node3D
	_check(campfire_visual != null, "crafted campfire attaches its animated GLB visual")
	var campfire_transforms_valid := campfire_visual != null and absf(campfire_visual.transform.basis.determinant()) > 0.000001
	if campfire_visual != null:
		for candidate in campfire_visual.find_children("*", "Node3D", true, false):
			var visual_node := candidate as Node3D
			if visual_node != null and absf(visual_node.transform.basis.determinant()) <= 0.000001:
				campfire_transforms_valid = false
	_check(campfire_transforms_valid, "campfire visual hierarchy contains no degenerate Node3D transforms")
	crafted_fire.free()

	world.free()
	if failures.is_empty():
		print("HEADLESS TESTS PASSED")
		quit(0)
	else:
		push_error("%d headless test(s) failed" % failures.size())
		quit(1)
