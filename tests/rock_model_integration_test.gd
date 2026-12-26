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
	var class_counts := {"small": 0, "medium": 0, "large": 0, "huge": 0}
	var total := 0
	var mass_ranges_valid := true
	var model_classes_valid := true
	var inventory_flags_valid := true
	var handling_thresholds_valid := true
	var deterministic_sample: Array[Dictionary] = []
	# Sample one seeded candidate hex from each 10x10 block. This covers a
	# broad region without repeatedly generating the same empty block cells.
	for x in range(-100, 100):
		for z in range(-100, 100):
			var block := Vector2i(x, z)
			var candidate_rng := RandomNumberGenerator.new()
			candidate_rng.seed = generation._chunk_seed(481516, block, 1401)
			var candidate_cell: Vector2i = block * generation.BERRY_BUSH_BLOCK_SIZE_HEXES + Vector2i(
				candidate_rng.randi_range(0, generation.BERRY_BUSH_BLOCK_SIZE_HEXES - 1),
				candidate_rng.randi_range(0, generation.BERRY_BUSH_BLOCK_SIZE_HEXES - 1)
			)
			var records: Array[Dictionary] = generation.generate_rock_records_for_hex(
				481516, candidate_cell, Callable(self, "_flat_height")
			)
			var repeated: Array[Dictionary] = generation.generate_rock_records_for_hex(
				481516, candidate_cell, Callable(self, "_flat_height")
			)
			if x == 7 and z == -11:
				deterministic_sample = records
				_check(records == repeated, "rock records are deterministic for a world seed and hex")
			for record in records:
				var rock_class := str(record.get("rock_class", ""))
				_check(class_counts.has(rock_class), "every generated rock belongs to a supported size class")
				if not class_counts.has(rock_class):
					continue
				class_counts[rock_class] += 1
				total += 1
				var mass_range: Vector2 = generation.ROCK_MASS_RANGES[rock_class]
				var mass := float(record.get("mass_kg", -1.0))
				mass_ranges_valid = mass_ranges_valid and mass >= mass_range.x and mass <= mass_range.y
				model_classes_valid = model_classes_valid and str(record.get("rock_model", "")).ends_with("_" + rock_class)
				inventory_flags_valid = inventory_flags_valid and bool(record.get("inventory_eligible", false)) == (rock_class == "small")
				handling_thresholds_valid = handling_thresholds_valid and is_equal_approx(float(record.get("required_combined_force", 0.0)), mass / 15.0)
	_check(total > 100, "the sampled world contains a substantial deterministic rock population")
	_check(mass_ranges_valid, "all generated rock masses match their size-class ranges")
	_check(model_classes_valid, "all generated model variants match their size classes")
	_check(inventory_flags_valid, "only small rocks are marked inventory eligible")
	_check(handling_thresholds_valid, "all rock handling thresholds scale from mass")
	_check(class_counts["small"] > class_counts["medium"] * 2, "small rocks are substantially more common than medium rocks")
	_check(class_counts["medium"] > class_counts["large"] * 2, "medium rocks are substantially more common than large rocks")
	_check(class_counts["large"] > class_counts["huge"] * 2, "large rocks are substantially more common than huge rocks")
	for class_id in generation.ROCK_CLASS_IDS:
		_check(class_counts[class_id] > 0, "the sampled world includes the " + class_id + " rock class")
	var state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(state_store)
	var factory = load("res://scripts/world_environment_factory.gd").new()
	factory.configure(state_store)
	var parent := Node3D.new()
	root.add_child(parent)
	var instantiated := 0
	for class_id in generation.ROCK_CLASS_IDS:
		for variant in range(1, 11):
			var model_id := "rock_%02d_%s" % [variant, class_id]
			var rock: Node3D = factory.create_environment_object(parent, {
				"id": "rock_model_test_" + model_id,
				"type": "rock",
				"rock_class": class_id,
				"rock_model": model_id,
				"mass_kg": float(generation.ROCK_MASS_RANGES[class_id].x),
				"required_combined_force": float(generation.ROCK_MASS_RANGES[class_id].x) / 15.0,
				"inventory_eligible": class_id == "small",
				"position": Vector3(float(instantiated) * 2.0, 0.0, 0.0),
				"scale": 1.0,
				"rotation": 0.0
			})
			_check(rock != null, "factory loads and instantiates " + model_id)
			if rock == null:
				continue
			_check(rock.is_in_group("perceivable"), "authored " + model_id + " is registered for perception")
			_check(str(rock.get_meta("rock_class", "")) == class_id, "authored " + model_id + " retains its size-class metadata")
			_check(str(rock.get_meta("rock_model", "")) == model_id, "authored " + model_id + " retains its model identity")
			var collision_body := rock.get_node_or_null("RockCollisionBody") as StaticBody3D
			_check(collision_body != null and collision_body.get_node_or_null("RockCollisionShape") is CollisionShape3D, "authored " + model_id + " receives a collision shape from its mesh bounds")
			instantiated += 1

	var diagnostics: Dictionary = factory.get_diagnostics()
	_check(instantiated == 40, "all 40 authored rock models instantiate successfully")
	_check(int(diagnostics.get("rock_model_scenes_loaded", 0)) == 40, "each authored rock variant is cached once")
	_check(int(diagnostics.get("rock_scene_load_count", 0)) == 40, "rock GLBs are parsed once per variant")
	var cached_again: Node3D = factory.create_environment_object(parent, {
		"id": "rock_model_cache_repeat",
		"type": "rock",
		"rock_class": "small",
		"rock_model": "rock_01_small",
		"mass_kg": 1.0,
		"position": Vector3.ZERO,
		"scale": 1.0
	})
	diagnostics = factory.get_diagnostics()
	_check(cached_again != null and int(diagnostics.get("rock_scene_load_count", 0)) == 40, "repeated rock instances reuse cached PackedScenes")

	parent.free()
	state_store.free()
	if failures.is_empty():
		print("ROCK MODEL INTEGRATION TESTS PASSED")
		quit(0)
	else:
		push_error("%d rock model integration test(s) failed" % failures.size())
		quit(1)
