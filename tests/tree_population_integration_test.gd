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
	_check(models.size() == 4, "the forest uses exactly four tree models")
	_check(is_equal_approx(float(generation.TREE_POPULATION_MULTIPLIER), 0.20), "tree population is reduced to 20% of its previous density")
	_check(
		models.has("oak") and models.has("pine") and models.has("poplar") and models.has("birch"),
		"oak, pine, poplar, and birch are the only available species"
	)

	var bush_total := 0
	var bush_cells: Array[Vector2i] = []
	var tree_cells_inside_clearing := 0
	var bush_cells_inside_clearing := 0
	for q in range(-140, 141):
		for r in range(-30, 31):
			var cell := Vector2i(q, r)
			var center: Vector2 = load("res://scripts/world_hex_grid.gd").cell_center(cell)
			var bushes: Array[Dictionary] = generation.generate_berry_bush_records_for_hex(
				481516, cell, Callable(self, "_flat_height")
			)
			if center.length() <= generation.STARTING_CLEARING_RADIUS_METRES:
				if not generation.generate_tree_records_for_hex(
					481516, cell, Callable(self, "_flat_height")
				).is_empty():
					tree_cells_inside_clearing += 1
				if not bushes.is_empty():
					bush_cells_inside_clearing += 1
			if not bushes.is_empty():
				bush_total += bushes.size()
				bush_cells.append(cell)
	_check(bush_total > 10, "procedural bush generation has no fixed ten-bush population cap")
	_check(bush_total < 1000, "berry bushes remain much sparser than the surrounding forest")
	_check(bush_cells_inside_clearing == 0, "the Meeple starting clearing contains no berry bushes")
	_check(tree_cells_inside_clearing == 0, "the Meeple starting clearing contains no trees")
	_check(
		generation._starting_area_density_multiplier(Vector2(24.0, 0.0)) == 0.0
		and generation._starting_area_density_multiplier(Vector2(33.0, 0.0)) > 0.0
		and is_equal_approx(generation._starting_area_density_multiplier(Vector2(50.0, 0.0)), 1.0),
		"the open starting area transitions gradually into normal woodland density"
	)
	var first_bush_cell := bush_cells[0]
	var first_bush_records: Array[Dictionary] = generation.generate_berry_bush_records_for_hex(
		481516, first_bush_cell, Callable(self, "_flat_height")
	)
	var repeated_bush_records: Array[Dictionary] = generation.generate_berry_bush_records_for_hex(
		481516, first_bush_cell, Callable(self, "_flat_height")
	)
	_check(
		first_bush_records.size() == repeated_bush_records.size()
		and first_bush_records[0]["id"] == repeated_bush_records[0]["id"]
		and first_bush_records[0]["position"] == repeated_bush_records[0]["position"],
		"berry bush identities and positions are deterministic for a world seed and hex"
	)

	var generated_total := 0
	var model_counts: Dictionary = {}
	var empty_cells := 0
	var sample_cells: Array[Vector2i] = []
	for q in range(-140, 141):
		for r in range(-30, 31):
			var cell := Vector2i(q, r)
			var records: Array[Dictionary] = generation.generate_tree_records_for_hex(
				481516, cell, Callable(self, "_flat_height")
			)
			if records.is_empty():
				empty_cells += 1
				continue
			generated_total += records.size()
			sample_cells.append(cell)
			for record in records:
				var model_id := str(record.get("tree_model", ""))
				model_counts[model_id] = int(model_counts.get(model_id, 0)) + 1
				_check(
					models.has(model_id),
					"every generated tree belongs to one of the four permitted species"
				)
	_check(generated_total > 0, "procedural exploration generates trees across the sampled world")
	_check(empty_cells > 0, "procedural distribution includes naturally open areas")
	_check(model_counts.size() > 1, "different woodland regions produce different dominant species")

	var first_cell := sample_cells[0]
	var first_records: Array[Dictionary] = generation.generate_tree_records_for_hex(
		481516, first_cell, Callable(self, "_flat_height")
	)
	var repeated: Array[Dictionary] = generation.generate_tree_records_for_hex(
		481516, first_cell, Callable(self, "_flat_height")
	)
	_check(
		first_records.size() == repeated.size(),
		"tree generation is deterministic for a given world seed and hex"
	)
	if not first_records.is_empty() and not repeated.is_empty():
		_check(
			first_records[0]["id"] == repeated[0]["id"]
			and first_records[0]["position"] == repeated[0]["position"],
			"tree identities and positions remain stable between runs"
		)

	var cache = load("res://scripts/world_environment_data_cache.gd").new()
	var target_cell := first_cell
	while generation.generate_tree_records_for_hex(
		481516, target_cell, Callable(self, "_flat_height")
	).is_empty():
		target_cell.x += 1
	var cached_records: Array = cache.call(
		"get_or_generate_tree_records_for_cell",
		target_cell,
		481516,
		Callable(self, "_flat_height")
	)
	var cached_again: Array = cache.call(
		"get_or_generate_tree_records_for_cell",
		target_cell,
		481516,
		Callable(self, "_flat_height")
	)
	_check(not cached_records.is_empty(), "a visually discovered hex generates its tree records on demand")
	_check(
		cached_again.size() == cached_records.size(),
		"revisiting a discovered hex reuses its persistent tree records"
	)

	var cached_bush_records: Array = cache.call(
		"get_or_generate_berry_bush_records_for_cell",
		first_bush_cell,
		481516,
		Callable(self, "_flat_height")
	)
	var cached_bush_records_again: Array = cache.call(
		"get_or_generate_berry_bush_records_for_cell",
		first_bush_cell,
		481516,
		Callable(self, "_flat_height")
	)
	_check(
		cached_bush_records.size() == first_bush_records.size()
		and cached_bush_records_again.size() == cached_bush_records.size(),
		"discovered berry bush records are cached persistently without duplicates"
	)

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
			_check(
				is_equal_approx(float(tree.get_meta("break_resistance", 0.0)), 20.0),
				"tree knockdown resistance remains ten times the previous threshold"
			)
			instances += 1
	_check(instances == 4, "the factory instantiates all four permitted tree GLBs")
	var diagnostics: Dictionary = factory.get_diagnostics()
	_check(
		int(diagnostics.get("tree_scene_load_count", 0)) == 4
		and int(diagnostics.get("tree_model_scenes_loaded", 0)) == 4,
		"only the four permitted reusable tree PackedScenes are loaded and cached"
	)

	var perception_index = load("res://scripts/world_perception_index.gd").new()
	var world = load("res://scripts/world.gd").new()
	world.environment_factory = factory
	world.perception_index = perception_index
	world.environment_data_cache = cache
	world.call("_configure_environment_lifecycle")
	var first_cell_tree_count: int = int(world.call("_discover_trees_in_hex", target_cell))
	var first_cell_tree_count_again: int = int(world.call("_discover_trees_in_hex", target_cell))
	var persistent_tree_id := str(cached_records[0]["id"])
	var persistent_tree: Node3D = world.persistent_tree_nodes_by_id.get(persistent_tree_id) as Node3D
	_check(
		first_cell_tree_count > 0 and persistent_tree != null,
		"first visual discovery instantiates trees without requiring hex activation or investigation"
	)
	_check(
		first_cell_tree_count_again == first_cell_tree_count
		and world.persistent_tree_nodes_by_id.size() == first_cell_tree_count,
		"repeated visual discovery reuses existing tree nodes without duplicates"
	)
	var same_tree := world.call("_get_or_create_persistent_tree", cached_records[0]) as Node3D
	_check(same_tree == persistent_tree, "later activation reuses the same world-resident tree instance")
	perception_index.cache_cell_objects("active_hex_0_0", [parent.get_child(0)])
	world.call("_unindex_cell_perceivable_objects", "active_hex_0_0")
	var persistent_tree_remains_indexed: Array[Node3D] = perception_index.get_objects_near(
		persistent_tree.position, 0.5
	)
	_check(
		persistent_tree_remains_indexed.has(persistent_tree),
		"deactivating an ordinary hex does not remove world-resident trees from perception"
	)

	var first_bush_count: int = int(world.call("_discover_berry_bushes_in_hex", first_bush_cell))
	var first_bush_count_again: int = int(world.call("_discover_berry_bushes_in_hex", first_bush_cell))
	var persistent_bush_id := str(cached_bush_records[0]["id"])
	var persistent_bush: Node3D = world.persistent_berry_bush_nodes_by_id.get(persistent_bush_id) as Node3D
	_check(
		first_bush_count > 0 and persistent_bush != null,
		"first visual discovery creates berry bushes without requiring hex activation or investigation"
	)
	_check(
		first_bush_count_again == first_bush_count
		and world.persistent_berry_bush_nodes_by_id.size() == first_bush_count,
		"repeated visual discovery reuses existing berry bush nodes without duplicates"
	)
	var persistent_bush_nearby: Array[Node3D] = perception_index.get_objects_near(
		persistent_bush.position, 0.5
	)
	_check(
		persistent_bush_nearby.has(persistent_bush),
		"discovered berry bushes remain indexed for perception as Meeples move away"
	)
	world.free()
	parent.free()
	state_store.free()

	if failures.is_empty():
		print("TREE POPULATION INTEGRATION TESTS PASSED")
		quit(0)
	else:
		push_error("%d tree population integration test(s) failed" % failures.size())
		quit(1)
