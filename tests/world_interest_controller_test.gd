extends SceneTree

const ControllerScript = preload("res://scripts/world_interest_controller.gd")
const HEX_GRID = preload("res://scripts/world_hex_grid.gd")


class TestVision extends Node3D:
	var vision_range: float = 8.0
	var vision_angle_degrees: float = 120.0


class TestMeeple extends Node3D:
	var vision: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var controller: RefCounted = ControllerScript.new()
	if not _test_vision_footprint_matches_reference(controller):
		return
	var meeple_a := _make_meeple("vision_owner_a")
	var meeple_b := _make_meeple("vision_owner_b")
	root.add_child(meeple_a)
	root.add_child(meeple_b)
	await process_frame

	var initial: Dictionary = controller.call("reconcile_meeples", [meeple_a, meeple_b], 6)
	var initial_counts: Dictionary = initial.get("visibility_stage_counts", {})
	var initial_discoveries: Dictionary = controller.get("vision_discovered_cells")
	var initial_discovered := initial_discoveries.size()
	if not _assert(initial_discovered > 0, "initial vision permanently discovers cells"):
		return
	if not _assert(
		int(controller.call("get_meeple_discovered_cell_count", "vision_owner_a")) > 0,
		"newly revealed cells are credited to the Meeple that first sees them"
	):
		return
	if not _assert(
		int(controller.call("get_meeple_discovered_cell_count", "vision_owner_b")) == 0,
		"overlapping sight does not give duplicate discovery credit to another Meeple"
	):
		return
	if not _assert(initial_discoveries.keys()[0] is Vector2i, "discovery lookups use allocation-free numeric hex keys"):
		return
	if not _assert(
		int(initial_counts.get("vision_cells_already_discovered", 0)) > 0,
		"overlapping Meeple cones reuse the shared discovery set"
	):
		return

	var unchanged: Dictionary = controller.call("reconcile_meeples", [meeple_a, meeple_b], 6)
	if not _assert(unchanged.is_empty(), "unchanged Meeple signatures skip visibility reconciliation"):
		return

	# Move only A. B's cached cone must not be traversed again, and cells
	# retained inside A's previous cone must not be reprocessed.
	meeple_a.position.x += 1.0
	var moved: Dictionary = controller.call("reconcile_meeples", [meeple_a, meeple_b], 6)
	var moved_counts: Dictionary = moved.get("visibility_stage_counts", {})
	var a_footprint: Dictionary = controller.get("last_meeple_vision_footprints").get("vision_owner_a", {})
	var considered := int(moved_counts.get("vision_cells_considered", 0))
	var visited := int(moved_counts.get("vision_cells_visited", 0))
	if not _assert(considered == a_footprint.size(), "only the changed Meeple's new cone is considered"):
		return
	if not _assert(visited < considered, "cells retained from the previous cone are skipped"):
		return
	if not _assert(
		int(controller.get("vision_discovered_cells").size()) > initial_discovered,
		"movement reveals genuinely new cells"
	):
		return
	if not _assert(
		int(controller.call("get_meeple_discovered_cell_count", "vision_owner_a")) > int(initial_counts.get("newly_vision_discovered", 0)),
		"movement credits newly revealed cells to the moving Meeple"
	):
		return

	var permanent_cell: Vector2i = a_footprint.values()[0]
	controller.call("reconcile_meeples", [], 6)
	var permanent_discoveries: Dictionary = controller.get("vision_discovered_cells")
	if not _assert(permanent_discoveries.has(permanent_cell), "removing all Meeples does not erase permanent discoveries"):
		return
	if not _assert(
		controller.call("get_cell_state", permanent_cell) == "remembered",
		"cells discovered before owner removal remain in the remembered state"
	):
		return

	meeple_a.queue_free()
	meeple_b.queue_free()
	await process_frame
	print("WORLD_INTEREST_CONTROLLER_TEST_OK")
	quit(0)


func _make_meeple(stable_id: String) -> TestMeeple:
	var meeple := TestMeeple.new()
	meeple.name = stable_id
	meeple.set_meta("discovery_instance_id", stable_id)
	var vision := TestVision.new()
	vision.name = "Vision"
	meeple.vision = vision
	meeple.add_child(vision)
	return meeple


func _assert(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: " + message)
		return true
	push_error("WORLD_INTEREST_CONTROLLER_TEST_FAILED: " + message)
	quit(1)
	return false


func _test_vision_footprint_matches_reference(controller: RefCounted) -> bool:
	var positions: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(1.37, 0.0, -2.19),
		Vector3(-18.4, 0.0, 7.25)
	]
	var facings: Array[Vector3] = [
		Vector3.FORWARD,
		Vector3(1.0, 0.0, 0.0),
		Vector3(-0.6, 0.0, 0.8),
		Vector3(0.3, 0.0, -0.95)
	]
	var ranges: Array[float] = [0.5, 3.0, 8.0, 18.0]
	var angles: Array[float] = [45.0, 90.0, 120.0, 180.0]
	for position in positions:
		for facing in facings:
			for vision_range in ranges:
				for vision_angle in angles:
					var actual: Array = controller.call(
						"_get_vision_footprint", position, facing, vision_range, vision_angle
					)
					var expected := _reference_vision_footprint(
						position, facing, vision_range, vision_angle
					)
					if not _same_cell_set(actual, expected):
						var actual_ids := {}
						for cell in actual:
							actual_ids[str(cell)] = true
						var expected_ids := {}
						for cell in expected:
							expected_ids[str(cell)] = true
						var missing: Array[String] = []
						var extra: Array[String] = []
						for cell in expected:
							if not actual_ids.has(str(cell)):
								missing.append(str(cell))
						for cell in actual:
							if not expected_ids.has(str(cell)):
								extra.append(str(cell))
						push_error("Cone mismatch position=%s facing=%s range=%.2f angle=%.2f missing=%s extra=%s" % [position, facing, vision_range, vision_angle, missing, extra])
						_assert(false, "optimized cone matches reference geometry")
						return false
	return true


func _reference_vision_footprint(
	world_position: Vector3,
	facing: Vector3,
	vision_range: float,
	vision_angle_degrees: float
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if vision_range <= 0.0 or facing.length_squared() < 0.0001:
		return result
	var origin := Vector2(world_position.x, world_position.z)
	var forward := Vector2(facing.x, facing.z).normalized()
	var center := HEX_GRID.world_to_hex(world_position)
	var axial_radius := int(ceil(vision_range / HEX_GRID.HEX_X_STEP_METRES)) + 2
	var max_distance := vision_range + HEX_GRID.HEX_WIDTH_METRES * 0.65
	var minimum_dot := cos(deg_to_rad(clampf(vision_angle_degrees * 0.5 + 5.0, 0.0, 180.0)))
	for dq in range(-axial_radius, axial_radius + 1):
		var minimum_dr := maxi(-axial_radius, -dq - axial_radius)
		var maximum_dr := mini(axial_radius, -dq + axial_radius)
		for dr in range(minimum_dr, maximum_dr + 1):
			var cell := center + Vector2i(dq, dr)
			var offset := HEX_GRID.cell_center(cell) - origin
			var distance := offset.length()
			if distance > max_distance:
				continue
			if distance > 0.001 and forward.dot(offset / distance) < minimum_dot:
				continue
			result.append(cell)
	return result


func _same_cell_set(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	var cells := {}
	for cell in a:
		cells[str(cell)] = true
	for cell in b:
		if not cells.has(str(cell)):
			return false
	return true
