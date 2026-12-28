extends SceneTree

const MovementControllerScript = preload("res://scripts/characters/meeple_movement_controller.gd")
const VisionScript = preload("res://scripts/characters/vision.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	var world := Node3D.new()
	root_node.add_child(world)
	var meeple_a := Node3D.new()
	var meeple_b := Node3D.new()
	root_node.add_child(meeple_a)
	root_node.add_child(meeple_b)
	var controller_a: Node = MovementControllerScript.new()
	var controller_b: Node = MovementControllerScript.new()
	root_node.add_child(controller_a)
	root_node.add_child(controller_b)
	controller_a.call("setup", meeple_a, world, null, null, null, 1.0)
	controller_b.call("setup", meeple_b, world, null, null, null, 1.0)
	var vision_a: Node = VisionScript.new()
	var vision_b: Node = VisionScript.new()
	root_node.add_child(vision_a)
	root_node.add_child(vision_b)
	vision_a.call("configure_schedule", "rhythm_test_a")
	vision_b.call("configure_schedule", "rhythm_test_b")
	var vision_schedules_differ := (
		not is_equal_approx(float(vision_a.get("scan_interval")), float(vision_b.get("scan_interval")))
		or not is_equal_approx(float(vision_a.get("scan_clock")), float(vision_b.get("scan_clock")))
	)
	if not vision_schedules_differ:
		push_error("Meeple vision scans should be independently staggered")
		quit(1)
		return
	var rhythms_differ := (
		float(controller_a.get("hop_duration")) != float(controller_b.get("hop_duration"))
		or float(controller_a.get("landing_pause")) != float(controller_b.get("landing_pause"))
		or float(controller_a.get("hop_timer")) != float(controller_b.get("hop_timer"))
	)
	if not rhythms_differ:
		push_error("Meeple movement rhythms should be independently staggered")
		quit(1)
		return
	var separation_world := Node3D.new()
	root_node.add_child(separation_world)
	var meeple_c := Node3D.new()
	var meeple_d := Node3D.new()
	meeple_c.add_to_group("meeple")
	meeple_d.add_to_group("meeple")
	meeple_c.position = Vector3.ZERO
	meeple_d.position = Vector3(0.5, 0.0, 0.0)
	root_node.add_child(meeple_c)
	root_node.add_child(meeple_d)
	var separation_controller: Node = MovementControllerScript.new()
	var other_separation_controller: Node = MovementControllerScript.new()
	root_node.add_child(separation_controller)
	root_node.add_child(other_separation_controller)
	separation_controller.call("setup", meeple_c, separation_world, null, null, null, 1.0)
	other_separation_controller.call("setup", meeple_d, separation_world, null, null, null, 1.0)
	var separated: Vector3 = separation_controller.call("resolve_separation_position", Vector3(0.25, 0.0, 0.0))
	if separated.distance_to(meeple_d.global_position) < 1.0 - 0.001:
		push_error("Meeple movement must maintain minimum personal-space separation")
		quit(1)
		return
	var head_on_a: Vector3 = separation_controller.call("resolve_separation_position", Vector3(0.4, 0.0, 0.0))
	meeple_c.global_position = head_on_a
	var head_on_b: Vector3 = other_separation_controller.call("resolve_separation_position", Vector3(-0.4, 0.0, 0.0))
	if head_on_a.distance_to(head_on_b) < 1.0 - 0.001:
		push_error("Meeples approaching head-on must be kept outside overlapping space")
		quit(1)
		return
	print("Meeple movement, vision scheduling, and separation tests passed")
	quit(0)
