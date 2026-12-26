extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)


func _flat_height(_x: float, _z: float) -> float:
	return 0.0


func _run_tests() -> void:
	var generation = load("res://scripts/world_generation.gd")
	var models: Array[String] = generation.TREE_MODEL_IDS
	var center := Vector3(4.0, 0.0, -6.0)
	var records: Array[Dictionary] = generation.generate_starting_tree_records(
		481516, center, Callable(self, "_flat_height")
	)
	_check(models.size() == 12, "the tree population contains all twelve committed model variants")
	_check(records.size() == 240, "tree generation creates exactly 240 records")
	var counts: Dictionary = {}
	var cluster_positions: Dictionary = {}
	var all_inside_radius := true
	for record in records:
		var model_id := str(record.get("tree_model", ""))
		counts[model_id] = int(counts.get(model_id, 0)) + 1
		if not cluster_positions.has(model_id):
			cluster_positions[model_id] = []
		var position: Vector3 = record["position"]
		(cluster_positions[model_id] as Array).append(Vector2(position.x, position.z))
		var distance := Vector2(position.x - center.x, position.z - center.z).length()
		if distance < generation.STARTING_TREE_INNER_RADIUS_METRES or distance > generation.STARTING_TREE_POPULATION_RADIUS_METRES:
			all_inside_radius = false
	_check(counts.size() == 12, "all twelve tree model variants are represented")
	var exactly_twenty_each := true
	var compact_clusters := true
	var cluster_centers: Array[Vector2] = []
	for model_id in models:
		if int(counts.get(model_id, 0)) != 20:
			exactly_twenty_each = false
		var group: Array = cluster_positions.get(model_id, [])
		var centroid := Vector2.ZERO
		for point in group:
			centroid += point
		if not group.is_empty():
			centroid /= float(group.size())
			cluster_centers.append(centroid)
			for point in group:
				if point.distance_to(centroid) > generation.STARTING_TREE_CLUSTER_RADIUS_METRES + 1.0:
					compact_clusters = false
	var separated_clusters := true
	for i in range(cluster_centers.size()):
		for j in range(i + 1, cluster_centers.size()):
			if cluster_centers[i].distance_to(cluster_centers[j]) < 14.0:
				separated_clusters = false
	_check(exactly_twenty_each, "each tree model is represented by exactly twenty instances")
	_check(all_inside_radius, "all trees are spread across the expanded nearby-map radius")
	_check(compact_clusters, "matching tree models form compact, recognizable clusters")
	_check(separated_clusters, "different tree-model clusters remain visually distinct")
	var repeated: Array[Dictionary] = generation.generate_starting_tree_records(
		481516, center, Callable(self, "_flat_height")
	)
	var deterministic := repeated.size() == records.size()
	for index in range(mini(records.size(), repeated.size())):
		if records[index]["id"] != repeated[index]["id"] or records[index]["position"] != repeated[index]["position"]:
			deterministic = false
			break
	_check(deterministic, "tree positions and identities remain deterministic between runs")

	var cache = load("res://scripts/world_environment_data_cache.gd").new()
	cache.call("register_persistent_records", records)
	var first_cell: Vector2i = load("res://scripts/world_hex_grid.gd").world_to_hex(records[0]["position"])
	var acquired: Dictionary = cache.acquire_cell(
		first_cell, 481516, Callable(self, "_flat_height")
	)
	var tree_found := false
	for record in acquired["records"]:
		if str(record.get("type", "")) == "tree" and str(record.get("id", "")) == str(records[0]["id"]):
			tree_found = true
			break
	_check(tree_found, "persistent tree records are supplied to the normal active-hex streaming path")
	cache.release_cell(str(acquired["cell_id"]))
	var reacquired: Dictionary = cache.acquire_cell(
		first_cell, 481516, Callable(self, "_flat_height")
	)
	var tree_survived_release := false
	for record in reacquired["records"]:
		if str(record.get("id", "")) == str(records[0]["id"]):
			tree_survived_release = true
			break
	_check(tree_survived_release, "tree placement records survive active-cell cache release and reacquisition")
	cache.release_cell(str(reacquired["cell_id"]))

	var state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(state_store)
	var factory = load("res://scripts/world_environment_factory.gd").new()
	factory.configure(state_store)
	var parent := Node3D.new()
	root.add_child(parent)
	var instances := 0
	for model_id in models:
		var sample: Dictionary = {
			"id": "tree_test_" + model_id,
			"type": "tree",
			"tree_model": model_id,
			"position": Vector3(float(instances) * 2.0, 0.0, 0.0),
			"scale": 1.0,
			"rotation": 0.0
		}
		var tree := factory.create_environment_object(parent, sample) as Node3D
		if tree != null and tree.is_in_group("perceivable") and str(tree.get_meta("tree_model", "")) == model_id:
			_check(is_equal_approx(float(tree.get_meta("break_resistance", 0.0)), 20.0), "tree knockdown resistance is ten times the previous threshold")
			instances += 1
	_check(instances == 12, "the factory instantiates every committed tree GLB as a perceivable world object")
	var diagnostics: Dictionary = factory.get_diagnostics()
	_check(int(diagnostics.get("tree_scene_load_count", 0)) == 12, "each tree GLB is parsed and packed exactly once")
	_check(int(diagnostics.get("tree_model_scenes_loaded", 0)) == 12, "all twelve reusable tree PackedScenes are cached")

	var perception_index = load("res://scripts/world_perception_index.gd").new()
	var world = load("res://scripts/world.gd").new()
	world.environment_factory = factory
	world.perception_index = perception_index
	world.environment_data_cache = cache
	var first_cell_tree_count: int = int(world.call("_discover_trees_in_hex", first_cell))
	var first_cell_tree_count_again: int = int(world.call("_discover_trees_in_hex", first_cell))
	var first_cell_tree_id := str(records[0]["id"])
	var persistent_tree: Node3D = world.persistent_tree_nodes_by_id.get(first_cell_tree_id) as Node3D
	_check(first_cell_tree_count > 0 and persistent_tree != null, "first visual discovery instantiates trees without requiring hex activation or investigation")
	_check(first_cell_tree_count_again == first_cell_tree_count and world.starting_tree_nodes.size() == first_cell_tree_count, "repeated visual discovery reuses existing tree nodes without duplicates")
	var same_tree := world.call("_get_or_create_persistent_tree", records[0]) as Node3D
	_check(same_tree == persistent_tree, "later activation reuses the same world-resident tree instance")
	perception_index.cache_cell_objects("active_hex_0_0", [parent.get_child(0)])
	world.call("_unindex_cell_perceivable_objects", "active_hex_0_0")
	var persistent_tree_remains_indexed: Array[Node3D] = perception_index.get_objects_near(persistent_tree.position, 0.5)
	_check(persistent_tree_remains_indexed.has(persistent_tree), "deactivating an ordinary hex does not remove world-resident trees from perception")
	world.free()
	parent.free()
	state_store.free()

	if failures.is_empty():
		print("TREE POPULATION INTEGRATION TESTS PASSED")
		quit(0)
	else:
		push_error("%d tree population integration test(s) failed" % failures.size())
		quit(1)
