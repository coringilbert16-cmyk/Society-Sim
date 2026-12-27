extends SceneTree

const ControllerScript = preload("res://scripts/characters/meeple_handheld_item_controller.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var root := Node3D.new()
	root.name = "TestRoot"
	get_root().add_child(root)
	var visual := Node3D.new()
	visual.name = "MeepleVisual"
	root.add_child(visual)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	visual.add_child(skeleton)
	var left_bone := skeleton.add_bone("Shoulder_L")
	var right_bone := skeleton.add_bone("Shoulder_R")
	skeleton.set_bone_parent(left_bone, -1)
	skeleton.set_bone_parent(right_bone, -1)
	await process_frame

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "handheld_test"
	profile.inventory = {"stone_axe": 1, "rope": 2}
	var controller: Node = ControllerScript.new()
	root.add_child(controller)
	controller.call("setup", visual, profile, null, root)
	await process_frame
	_check(controller.get("left_socket") != null, "left shoulder socket is created", failures)
	_check(controller.get("right_socket") != null, "right shoulder socket is created", failures)
	_check(str(controller.get("held_item_id")) == "stone_axe", "highest-priority inventory item is selected", failures)
	_check(controller.get("held_visual") != null, "configured GLB is attached as a held visual", failures)
	_check(controller.call("get_occupied_hands") == PackedStringArray(["right"]), "one-handed item occupies only its configured hand", failures)
	var inventory_before: Dictionary = profile.inventory.duplicate(true)
	controller.call("detach_item")
	_check(profile.inventory == inventory_before, "detaching a visual does not mutate inventory", failures)
	_check(str(controller.get("held_item_id")).is_empty(), "detachment clears the held visual state", failures)
	_check(not bool(controller.call("attach_item", "missing_item")), "unknown item IDs fail safely", failures)
	_check(profile.inventory == inventory_before, "failed attachment leaves inventory unchanged", failures)
	_check(bool(controller.call("attach_item", "stone_spear")), "two-handed item attaches through its primary hand", failures)
	_check(controller.call("get_occupied_hands") == PackedStringArray(["left", "right"]), "two-handed item reserves both sockets", failures)
	_check(not bool(controller.call("attach_item", "rope")), "item cannot replace an occupied two-handed assignment without detaching", failures)
	controller.call("detach_item")
	_check(bool(controller.call("attach_item", "rope")), "left-hand item attaches to left socket", failures)
	_check(controller.get("held_visual").get_parent() == controller.get("left_socket"), "left-hand model is parented to left socket", failures)
	controller.call("detach_item")
	_check(profile.inventory == inventory_before, "all attachment/detachment operations preserve inventory quantities", failures)
	root.queue_free()
	await process_frame
	if failures.is_empty():
		print("MEEPLE_HANDHELD_ITEMS_TEST_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
