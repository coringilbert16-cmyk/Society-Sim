extends SceneTree

class TestWorld:
	extends Node3D

	func get_terrain_height(_x: float, _z: float) -> float:
		return 0.0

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


func _initialize() -> void:
	_run_tests()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)


func _run_tests() -> void:
	# Queue tests use explicitly typed center arrays because pop_nearest accepts
	# Array[Vector2i], not an untyped Array literal.
	var grid = load("res://scripts/world_hex_grid.gd")
	var queue = load("res://scripts/world_hex_generation_queue.gd").new()
	var origin := Vector2i(-4, 7)
	var distant := origin + Vector2i(12, 0)
	var centers_at_origin: Array[Vector2i] = [origin]
	var centers_at_distant: Array[Vector2i] = [distant]
	queue.request(origin, true)
	queue.request(origin, false)
	_check(queue.get_pending_count() == 1, "hex generation queue coalesces duplicate cell requests")
	var coalesced: Dictionary = queue.pop_nearest(centers_at_distant)
	_check(not bool(coalesced["active"]), "latest desired visibility state replaces stale queued work")

	queue.request(origin, true)
	queue.request(distant, true)
	var nearest: Dictionary = queue.pop_nearest(centers_at_origin)
	_check(nearest.get("cell", Vector2i.ZERO) == origin, "generation queue returns the nearest pending hex first")
	var remaining: Dictionary = queue.pop_nearest(centers_at_origin)
	_check(remaining.get("cell", Vector2i.ZERO) == distant, "cached queue ordering returns the next nearest hex without rescanning")

	queue.request(origin, true)
	queue.request(distant, true)
	var reordered: Dictionary = queue.pop_nearest(centers_at_distant)
	_check(reordered.get("cell", Vector2i.ZERO) == distant, "queue ordering is rebuilt when Meeple centers change")

	queue.request(origin, true)
	var newly_requested := origin + Vector2i(1, 0)
	var centers_at_new: Array[Vector2i] = [newly_requested]
	queue.request(newly_requested, true)
	var invalidated: Dictionary = queue.pop_nearest(centers_at_new)
	_check(invalidated.get("cell", Vector2i.ZERO) == newly_requested, "new requests invalidate cached queue ordering")

	# Preserve a basic coordinate sanity check alongside queue coverage.
	var footprint: Array[Vector2i] = grid.hex_footprint(origin, 1)
	_check(footprint.size() == 7, "hex reveal footprint has seven cells at radius one")

	if failures.is_empty():
		print("HEADLESS QUEUE TESTS PASSED")
		quit(0)
	else:
		push_error("%d headless queue test(s) failed" % failures.size())
		quit(1)
