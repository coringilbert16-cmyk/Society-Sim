extends SceneTree

const MovementControllerScript = preload("res://scripts/characters/meeple_movement_controller.gd")


func _initialize() -> void:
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
	var rhythms_differ := (
		float(controller_a.get("hop_duration")) != float(controller_b.get("hop_duration"))
		or float(controller_a.get("landing_pause")) != float(controller_b.get("landing_pause"))
		or float(controller_a.get("hop_timer")) != float(controller_b.get("hop_timer"))
	)
	if not rhythms_differ:
		push_error("Meeple movement rhythms should be independently staggered")
		quit(1)
		return
	print("Meeple movement rhythm tests passed")
	quit(0)
