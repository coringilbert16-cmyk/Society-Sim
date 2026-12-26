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


func _load_bush() -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file("res://blender/berry_bush.glb", state)
	if error != OK:
		push_error("Could not parse berry_bush.glb: %d" % error)
		return null
	var scene := document.generate_scene(state) as Node3D
	if scene == null:
		push_error("Berry bush GLB did not generate a Node3D root.")
		return null
	scene.set_script(load("res://scripts/berry_bush.gd"))
	scene.set("regrow_seconds", 0.0)
	scene.set_meta("discovery_instance_id", "test_berry_bush")
	return scene


func _run_tests() -> void:
	var generation = load("res://scripts/world_generation.gd")
	var ring: Array[Dictionary] = generation.generate_starting_berry_bush_records(
		Vector3(12.0, 0.0, -7.0), Callable(self, "_flat_height")
	)
	_check(ring.size() == 10, "starting berry placement creates exactly ten bushes")
	var ring_is_even := true
	for index in range(ring.size()):
		var position: Vector3 = ring[index]["position"]
		var distance := Vector2(position.x - 12.0, position.z + 7.0).length()
		if absf(distance - 1.8) > 0.0001:
			ring_is_even = false
	_check(ring_is_even, "starting berry bushes form a fixed-radius ring around the Meeple population center")

	var generated_any_bush := false
	for chunk in [Vector2i.ZERO, Vector2i(1, -1), Vector2i(-4, 3)]:
		var records: Array[Dictionary] = generation.generate_environment_records(
			481516, chunk, Callable(self, "_flat_height")
		)
		for record in records:
			if str(record.get("type", "")) == "berry_bush":
				generated_any_bush = true
	_check(not generated_any_bush, "procedural chunk generation does not add extra berry bushes")

	# The world factory must reuse one imported PackedScene for all ten bushes.
	var cache_state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(cache_state_store)
	var factory = load("res://scripts/world_environment_factory.gd").new()
	factory.call("configure", cache_state_store)
	var factory_parent := Node3D.new()
	root.add_child(factory_parent)
	var factory_bushes: Array[Node3D] = []
	for record in ring:
		var created := factory.call("create_environment_object", factory_parent, record) as Node3D
		if created != null:
			factory_bushes.append(created)
	_check(factory_bushes.size() == 10, "the factory instantiates all ten starting bushes")
	var factory_diagnostics: Dictionary = factory.call("get_diagnostics")
	_check(bool(factory_diagnostics.get("berry_bush_scene_loaded", false)), "the factory loads the berry bush scene")
	_check(int(factory_diagnostics.get("berry_bush_scene_load_count", 0)) == 1, "the factory loads the GLB exactly once for all ten bushes")
	var factory_clusters_valid := true
	for created_bush in factory_bushes:
		if int(created_bush.call("available_count")) != 12:
			factory_clusters_valid = false
	_check(factory_clusters_valid, "all factory instances retain their twelve harvestable clusters")

	var bush := _load_bush()
	_check(bush != null, "the committed Blender berry bush GLB loads")
	if bush == null:
		quit(1)
		return
	root.add_child(bush)
	await process_frame
	_check(int(bush.call("available_count")) == 12, "the imported bush exposes all twelve named berry clusters")
	_check(int(bush.call("harvest", 3)) == 3, "harvesting removes the requested number of berry clusters")
	_check(int(bush.call("available_count")) == 9, "harvested clusters become unavailable without deleting their mesh nodes")

	var state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(state_store)
	state_store.call("record_object_state", bush)
	var restored_bush := _load_bush()
	root.add_child(restored_bush)
	await process_frame
	_check(bool(state_store.call("apply_object_state", restored_bush, "test_berry_bush")), "world state accepts the bush mutation record")
	_check(int(restored_bush.call("available_count")) == 9, "world state restores harvested clusters after bush re-instantiation")

	var cluster_candidates := restored_bush.find_children("BerryCluster_*", "MeshInstance3D", true, false)
	var visible_cluster: Node3D = null
	for candidate in cluster_candidates:
		if candidate is Node3D and candidate.visible:
			visible_cluster = candidate
			break
	_check(visible_cluster != null, "restored bush retains visible clusters as interaction targets")
	if visible_cluster != null:
		_check(bool(restored_bush.call("harvest_cluster", visible_cluster)), "an individual berry cluster can be consumed through the bush controller")
		_check(int(restored_bush.call("available_count")) == 8, "individual cluster harvesting updates the available berry count")

	if failures.is_empty():
		print("BERRY BUSH INTEGRATION TESTS PASSED")
		quit(0)
	else:
		push_error("%d berry bush integration test(s) failed" % failures.size())
		quit(1)
