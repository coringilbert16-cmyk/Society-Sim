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
	var meeple_a := _make_meeple("vision_owner_a")
	var meeple_b := _make_meeple("vision_owner_b")
	root.add_child(meeple_a)
	root.add_child(meeple_b)
	await process_frame

	var initial: Dictionary = controller.call("reconcile_meeples", [meeple_a, meeple_b], 6)
	var initial_counts: Dictionary = initial.get("visibility_stage_counts", {})
	var initial_discovered := int(controller.get("vision_discovered_cells").size())
	if not _assert(initial_discovered > 0, "initial vision permanently discovers cells"):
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

	var permanent_cell: Vector2i = a_footprint.values()[0]
	var permanent_cell_id := HEX_GRID.cell_id(permanent_cell)
	controller.call("reconcile_meeples", [], 6)
	var permanent_discoveries: Dictionary = controller.get("vision_discovered_cells")
	if not _assert(permanent_discoveries.has(permanent_cell_id), "removing all Meeples does not erase permanent discoveries"):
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
