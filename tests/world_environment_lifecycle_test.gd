extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const HEX_GRID = preload("res://scripts/world_hex_grid.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := MAIN_SCENE.instantiate() as Node3D
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)

	var renderer := world.get("terrain_renderer") as Node3D
	if renderer != null:
		renderer.set_process(false)
		renderer.set_physics_process(false)
	var diagnostic_overlay := world.get_node_or_null("WorldRuntimeDiagnosticOverlay")
	if diagnostic_overlay != null:
		diagnostic_overlay.set_process(false)
	var camera_controller := world.get_node_or_null("WorldCameraController")
	if camera_controller != null:
		camera_controller.set_process(false)
	var selection_controller := world.get_node_or_null("MeepleSelectionController")
	if selection_controller != null:
		selection_controller.set_process(false)
	for meeple_variant in get_nodes_in_group("meeple"):
		var meeple := meeple_variant as Node
		if meeple == null:
			continue
		meeple.set_process(false)
		var vision := meeple.get("vision") as Node
		if vision != null:
			vision.set_process(false)
	await process_frame

	var cell := Vector2i(120, -75)
	var cell_id := HEX_GRID.cell_id(cell)
	var center: Vector2 = HEX_GRID.cell_center(cell)
	var terrain_height := float(world.call("get_terrain_height", center.x, center.y))
	var original_position := Vector3(center.x, terrain_height, center.y)
	if not _assert(HEX_GRID.world_to_hex(original_position) == cell, "test position resolves to its canonical hex"):
		return

	var cache_before: Dictionary = world.call("get_environment_cache_diagnostics")
	world.call("_activate_hex", cell)
	var cache_active: Dictionary = world.call("get_environment_cache_diagnostics")
	if not _assert(
		int(cache_active.get("active_cells", 0)) == int(cache_before.get("active_cells", 0)) + 1,
		"activation acquires one environment-cache cell reference"
	):
		return
	if not _assert(not renderer.call("is_cell_remembered", cell), "activation marks the terrain cell active"):
		return

	var pickup := world.call("spawn_resource_pickup", "sticks", original_position) as Node3D
	if not _assert(pickup != null and is_instance_valid(pickup), "active cell accepts a dynamic resource pickup"):
		return
	var pickup_id := str(pickup.get_meta("discovery_instance_id", ""))
	if not _assert(not pickup_id.is_empty(), "dynamic pickup receives a stable object ID"):
		return
	var moved_position := original_position + Vector3(0.02, 0.0, 0.0)
	if not _assert(HEX_GRID.world_to_hex(moved_position) == cell, "pickup mutation remains inside its owning hex"):
		return
	pickup.global_position = moved_position

	var tree_record := {
		"id": "lifecycle_test_persistent_tree",
		"type": "tree",
		"tree_model": "oak",
		"position": original_position + Vector3(-0.03, 0.0, 0.0),
		"scale": 1.0,
		"rotation": 0.0
	}
	var stale_tree_record := tree_record.duplicate(true)
	stale_tree_record["id"] = "lifecycle_test_freed_tree"
	var stale_rock_record := tree_record.duplicate(true)
	stale_rock_record["id"] = "lifecycle_test_freed_rock"
	stale_rock_record["type"] = "rock"
	var unrelated_cell := cell + Vector2i(40, 0)
	var unrelated_center: Vector2 = HEX_GRID.cell_center(unrelated_cell)
	var unrelated_record := {
		"id": "lifecycle_test_unrelated_tree",
		"type": "tree",
		"position": Vector3(unrelated_center.x, float(world.call("get_terrain_height", unrelated_center.x, unrelated_center.y)), unrelated_center.y)
	}
	var environment_cache := world.get("environment_data_cache") as RefCounted
	var persistent_records: Array[Dictionary] = [tree_record, stale_tree_record, stale_rock_record, unrelated_record]
	environment_cache.call("register_persistent_records", persistent_records)
	var persistent_tree := world.call("_get_or_create_persistent_tree", tree_record) as Node3D
	if not _assert(persistent_tree != null and is_instance_valid(persistent_tree), "first-discovered tree is created as a persistent world object"):
		return
	var tree_id := str(persistent_tree.get_meta("discovery_instance_id", ""))
	var campfire_id := str(world.call("create_persistent_crafting_world_object", "campfire", original_position + Vector3(0.04, 0.0, 0.0), {"initial_state": "ignited"}))
	var campfire: Node3D
	for candidate in get_nodes_in_group("crafting_world_object"):
		if candidate is Node3D and str(candidate.get_meta("discovery_instance_id", "")) == campfire_id:
			campfire = candidate as Node3D
			break
	if not _assert(not campfire_id.is_empty() and campfire != null and is_instance_valid(campfire), "crafted campfire is created as a persistent world object"):
		return

	# Simulate external deletion while stale references remain in the persistent
	# registries. Deactivation must validate before casting and prune both entries.
	var stale_tree := world.call("_get_or_create_persistent_tree", stale_tree_record) as Node3D
	var lifecycle_service := world.get("environment_lifecycle") as RefCounted
	var stale_rock := world.call("_get_or_create_persistent_rock", stale_rock_record) as Node3D
	var tree_registry_fixture: Dictionary = lifecycle_service.get("persistent_tree_nodes_by_id")
	var unrelated_tree := Node3D.new()
	unrelated_tree.name = "lifecycle_test_unrelated_tree"
	world.add_child(unrelated_tree)
	tree_registry_fixture["lifecycle_test_unrelated_tree"] = unrelated_tree
	if not _assert(stale_tree != null, "persistent tree test fixture is created"):
		return
	stale_tree.queue_free()
	stale_rock.queue_free()
	await process_frame

	var nearby_before: Array[Node3D] = world.call("get_active_perceivable_objects_near", moved_position, 1.0)
	if not _assert(nearby_before.has(pickup) and nearby_before.has(persistent_tree), "active pickup and persistent tree are both indexed for perception"):
		return

	var meeples := get_nodes_in_group("meeple")
	if not _assert(not meeples.is_empty(), "main scene supplies a Meeple vision owner"):
		return
	var first_meeple := meeples[0] as Node
	var vision := first_meeple.get("vision") as Node
	var visible_objects: Array[Node3D] = [pickup, persistent_tree]
	vision.set("visible_objects", visible_objects)

	world.call("_remember_hex", cell)
	await process_frame
	var tree_registry: Dictionary = lifecycle_service.get("persistent_tree_nodes_by_id")
	var rock_registry: Dictionary = lifecycle_service.get("persistent_rock_nodes_by_id")
	if not _assert(not tree_registry.has("lifecycle_test_freed_tree"), "deactivation prunes a freed persistent-tree registry entry"):
		return
	if not _assert(not rock_registry.has("lifecycle_test_freed_rock"), "deactivation prunes a freed persistent-rock registry entry"):
		return
	var persistence_examined := int(world.get("performance_metrics").get("stream_last_persistent_records_examined", -1))
	if not _assert(persistence_examined == 3, "deactivation examines only tree and rock records owned by this hex"):
		return
	if not _assert(not is_instance_valid(pickup), "deactivation disposes the active-cell pickup after persistence"):
		return
	if not _assert(is_instance_valid(persistent_tree), "deactivation retains the persistent tree node"):
		return
	if not _assert(is_instance_valid(campfire), "deactivation retains the same crafted campfire node"):
		return
	var visible_after_deactivation: Array = vision.get("visible_objects")
	if not _assert(visible_after_deactivation.is_empty(), "deactivation clears Meeple vision references before cleanup"):
		return

	var state_store := world.get("world_state_store") as Node
	var dynamic_objects: Dictionary = state_store.get("dynamic_objects")
	var saved_pickup: Dictionary = dynamic_objects.get(pickup_id, {})
	if not _assert(not saved_pickup.is_empty(), "deactivation persists the dynamic pickup before cleanup"):
		return
	var saved_position: Vector3 = saved_pickup.get("position", Vector3.ZERO)
	if not _assert(saved_position.distance_to(moved_position) < 0.001, "deactivation persists the pickup's mutated position"):
		return
	var object_states: Dictionary = state_store.get("object_states")
	if not _assert(object_states.has(tree_id), "deactivation persists state for the world-resident tree"):
		return
	if not _assert(not object_states.has("lifecycle_test_unrelated_tree"), "deactivation does not persist objects owned by another hex"):
		return

	var cache_released: Dictionary = world.call("get_environment_cache_diagnostics")
	if not _assert(
		int(cache_released.get("active_cells", 0)) == int(cache_before.get("active_cells", 0)),
		"deactivation releases the cell's environment-cache references"
	):
		return
	if not _assert(bool(renderer.call("is_cell_remembered", cell)), "deactivation marks the terrain cell remembered"):
		return
	var nearby_after: Array[Node3D] = world.call("get_active_perceivable_objects_near", moved_position, 1.0)
	if not _assert(not nearby_after.has(pickup) and nearby_after.has(persistent_tree), "deactivation unindexes active objects but retains persistent-object perception"):
		return

	world.call("_activate_hex", cell)
	await process_frame
	var cell_nodes_by_id: Dictionary = world.get("cell_object_nodes")
	var restored_nodes: Array = cell_nodes_by_id.get(cell_id, [])
	var restored_pickup: Node3D
	for node_variant in restored_nodes:
		if not is_instance_valid(node_variant) or not node_variant is Node3D:
			continue
		var candidate := node_variant as Node3D
		if str(candidate.get_meta("discovery_instance_id", "")) == pickup_id:
			restored_pickup = candidate
			break
	if not _assert(restored_pickup != null and is_instance_valid(restored_pickup), "reactivation restores the same dynamic pickup ID"):
		return
	if not _assert(restored_pickup.global_position.distance_to(moved_position) < 0.001, "reactivation restores the persisted pickup position"):
		return
	if not _assert(is_instance_valid(persistent_tree), "reactivation reuses the same persistent tree node"):
		return
	if not _assert(is_instance_valid(campfire), "reactivation reuses the same crafted campfire node"):
		return
	var matching_campfires := 0
	for candidate in get_nodes_in_group("crafting_world_object"):
		if candidate is Node3D and str(candidate.get_meta("discovery_instance_id", "")) == campfire_id:
			matching_campfires += 1
	if not _assert(matching_campfires == 1, "reactivation does not duplicate the crafted campfire"):
		return
	if not _assert(not bool(renderer.call("is_cell_remembered", cell)), "reactivation returns the terrain cell to active state"):
		return
	var nearby_restored: Array[Node3D] = world.call("get_active_perceivable_objects_near", moved_position, 1.0)
	if not _assert(nearby_restored.has(restored_pickup) and nearby_restored.has(persistent_tree), "reactivation indexes restored and persistent objects for perception"):
		return

	world.call("_remember_hex", cell)
	await process_frame
	world.queue_free()
	await process_frame
	print("WORLD_ENVIRONMENT_LIFECYCLE_TEST_OK cell=", cell_id, " dynamic_id=", pickup_id, " persistent_tree_id=", tree_id)
	quit(0)


func _assert(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: " + message)
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error("WORLD_ENVIRONMENT_LIFECYCLE_TEST_FAILED: " + message)
	quit(1)
