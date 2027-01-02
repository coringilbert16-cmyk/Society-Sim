extends SceneTree

const ControllerScript = preload("res://scripts/characters/meeple_handheld_item_controller.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const VisualFactoryScript = preload("res://scripts/characters/meeple_visual_factory.gd")
const CraftingJobManagerScript = preload("res://scripts/crafting/crafting_job_manager.gd")


class FakeWorld:
	extends Node3D

	func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
		var pickup := Node3D.new()
		pickup.set_meta("resource_material_id", material_id)
		pickup.position = at
		add_child(pickup)
		return pickup


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var root := Node3D.new()
	root.name = "TestMeeple"
	get_root().add_child(root)

	# Exercise the committed authored rig and adapter, not just the generic fallback sockets.
	var visual_factory: RefCounted = VisualFactoryScript.new()
	var rig_result: Dictionary = visual_factory.create_visual()
	var rig_visual := rig_result.get("visual") as Node3D
	_check(rig_visual != null, "authored Meeple holding model loads", failures)
	if rig_visual != null:
		root.add_child(rig_visual)
		await process_frame
		_check(rig_visual.has_method("hold_item"), "authored model has the holding rig adapter", failures)
		_check(bool(rig_visual.call("can_hold", "stone_axe")), "adapter recognizes the stone axe grip", failures)
		var rig_item := Node3D.new()
		_check(bool(rig_visual.call("hold_item", rig_item, "stone_axe", "right", 0.82)), "adapter attaches an item to the right hand", failures)
		_check(rig_item.get_parent() != null and rig_item.get_parent().name == "Hand_RItemAttachment", "held item is parented to the animated right hand", failures)
		var rig_skeletons := rig_visual.find_children("*", "Skeleton3D", true, false)
		var rig_skeleton := rig_skeletons[0] as Skeleton3D if not rig_skeletons.is_empty() else null
		var right_shoulder_index := rig_skeleton.find_bone("Shoulder_R") if rig_skeleton != null else -1
		_check(right_shoulder_index >= 0 and not rig_skeleton.get_bone_pose_rotation(right_shoulder_index).is_equal_approx(Quaternion.IDENTITY), "right shoulder receives the right-hand authored grip animation", failures)
		var right_mitt := rig_visual.find_child("Mitt_R", true, false) as Node3D
		_check(right_mitt != null and right_mitt.visible, "right hand mitt becomes visible while holding", failures)
		rig_visual.call("release_item", "stone_axe")
		_check(rig_item.get_parent() == null, "adapter releases the held visual cleanly", failures)

	var visual := Node3D.new()
	visual.name = "MeepleVisual"
	root.add_child(visual)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	visual.add_child(skeleton)
	skeleton.add_bone("Shoulder_L")
	skeleton.add_bone("Shoulder_R")
	await process_frame

	var world := FakeWorld.new()
	world.name = "FakeWorld"
	get_root().add_child(world)

	# Verify the production handheld controller delegates to the authored adapter.
	if rig_visual != null:
		var rig_profile: CharacterProfile = ProfileScript.new()
		rig_profile.character_id = "holding_rig_controller_test"
		rig_profile.inventory = {"stone_spear": 1, "torch": 1}
		rig_profile.last_crafted_item_id = "stone_spear"
		var rig_controller: Node = ControllerScript.new()
		root.add_child(rig_controller)
		rig_controller.call("setup", rig_visual, rig_profile, world, root)
		await process_frame
		_check(rig_controller.get("holding_rig") == rig_visual, "handheld controller detects the authored adapter", failures)
		var rig_held_visual := rig_controller.get("held_visual") as Node3D
		_check(rig_held_visual != null and rig_held_visual.get_parent() != null and rig_held_visual.get_parent().name == "Hand_LItemAttachment", "two-handed spear is anchored to the authored left-hand grip", failures)
		_check(rig_controller.call("get_occupied_hands") == PackedStringArray(["left", "right"]), "authored rig marks both hands occupied by the spear", failures)
		var left_mitt := rig_visual.find_child("Mitt_L", true, false) as Node3D
		var right_mitt := rig_visual.find_child("Mitt_R", true, false) as Node3D
		_check(left_mitt != null and left_mitt.visible and right_mitt != null and right_mitt.visible, "authored rig shows both hands while holding the spear", failures)
		rig_controller.call("detach_item")
		_check(bool(rig_controller.call("attach_item", "torch")), "torch can be equipped after releasing a two-handed item", failures)
		var rig_torch_visual := rig_controller.get("held_visual") as Node3D
		var rig_torch_players := rig_torch_visual.find_children("*", "AnimationPlayer", true, false) if rig_torch_visual != null else []
		_check(not rig_torch_players.is_empty(), "authored-rig torch exposes its animation player", failures)
		if not rig_torch_players.is_empty():
			_check((rig_torch_players[0] as AnimationPlayer).is_playing(), "torch animation starts while attached through the adapter", failures)
		rig_controller.call("detach_item")

	var profile: CharacterProfile = ProfileScript.new()
	profile.character_id = "handheld_test"
	profile.inventory = {"stone_axe": 1, "stone_spear": 1, "rope": 2, "torch": 1}
	var controller: Node = ControllerScript.new()
	root.add_child(controller)
	controller.call("setup", visual, profile, world, root)
	await process_frame
	_check(controller.get("left_socket") != null, "left shoulder socket is created", failures)
	_check(controller.get("right_socket") != null, "right shoulder socket is created", failures)
	_check(str(controller.get("held_item_id")) == "stone_axe", "highest-priority inventory item is primary", failures)
	_check(controller.get("held_items").size() == 1, "only one right-hand item is equipped at a time", failures)
	_check(controller.call("get_occupied_hands") == PackedStringArray(["right"]), "equipped item occupies only the right hand", failures)
	_check(profile.is_item_equipped("stone_axe"), "equipped axe is recorded as equipped for gameplay effects", failures)
	_check(not profile.is_item_equipped("stone_spear"), "inventory-only spear does not count as equipped", failures)
	var inventory_before: Dictionary = profile.inventory.duplicate(true)
	controller.call("detach_item")
	_check(profile.inventory == inventory_before, "detaching visuals does not mutate inventory", failures)
	_check(str(controller.get("held_item_id")).is_empty(), "detachment clears held visual state", failures)
	_check(not profile.is_item_equipped("stone_axe"), "detaching an item removes its equipped gameplay state", failures)
	profile.inventory["sleeping_pad"] = 1
	inventory_before = profile.inventory.duplicate(true)
	_check(bool(controller.call("attach_item", "sleeping_pad")), "sleeping pad can be carried in both hands", failures)
	_check(not profile.is_item_equipped("sleeping_pad"), "carrying a sleeping pad does not activate its recovery benefit", failures)
	_check(bool(controller.call("deploy_sleeping_pad")), "sleeping pad can be deployed as a visible world object", failures)
	_check(profile.is_item_equipped("sleeping_pad"), "deployed sleeping pad activates its recovery benefit", failures)
	_check(controller.get("deployed_sleeping_pad") != null, "deployed sleeping pad is tracked by the controller", failures)
	var job_manager: RefCounted = CraftingJobManagerScript.new()
	var deployed_inventory: Dictionary = job_manager.call("_get_unreserved_inventory", profile)
	_check(int(deployed_inventory.get("sleeping_pad", 0)) == 0, "a deployed sleeping pad is unavailable as a crafting ingredient", failures)
	controller.call("stow_sleeping_pad")
	_check(profile.is_item_equipped("sleeping_pad"), "stowing releases the spot but leaves the owner's pad deployed in the world", failures)
	var second_meeple := Node3D.new()
	root.add_child(second_meeple)
	var second_profile: CharacterProfile = ProfileScript.new()
	second_profile.character_id = "handheld_shared_pad_user"
	var second_controller: Node = ControllerScript.new()
	second_meeple.add_child(second_controller)
	second_controller.call("setup", null, second_profile, world, second_meeple)
	_check(bool(second_controller.call("deploy_sleeping_pad")), "a second Meeple can claim a nearby unoccupied portable sleeping spot", failures)
	_check(second_controller.get("deployed_sleeping_pad") != null and str((second_controller.get("deployed_sleeping_pad") as Node3D).get_meta("sleeping_pad_owner_id", "")) == profile.character_id, "the second Meeple uses the owner's existing pad instead of creating a duplicate", failures)
	_check(not bool(controller.call("pick_up_sleeping_pad")), "the owner cannot pick up a pad while another Meeple is using it", failures)
	second_controller.call("stow_sleeping_pad")
	_check(not second_profile.is_item_equipped("sleeping_pad"), "a borrower releases the pad's recovery benefit after waking", failures)
	_check(bool(controller.call("pick_up_sleeping_pad")), "the owner can retrieve the pad once it is unoccupied", failures)
	_check(not profile.is_item_equipped("sleeping_pad"), "retrieving the pad removes its deployed recovery benefit", failures)
	profile.reserve_inventory_item("sleeping_pad", 1, "community_shelter")
	_check(profile.is_inventory_item_reserved("sleeping_pad") and profile.get_reserved_inventory_quantity("sleeping_pad") == 1, "Coordinator can reserve the portable pad for shelter construction", failures)
	_check(not bool(controller.call("deploy_sleeping_pad")), "a shelter-reserved sleeping pad cannot be deployed for personal rest", failures)
	profile.release_inventory_item("sleeping_pad", "community_shelter")
	_check(bool(controller.call("deploy_sleeping_pad")), "releasing the shelter reservation restores portable pad use", failures)
	controller.call("stow_sleeping_pad")
	_check(bool(controller.call("pick_up_sleeping_pad")), "a placed portable pad can be packed up and moved", failures)
	_check(not profile.is_item_equipped("sleeping_pad"), "packing up the pad removes its deployed recovery benefit", failures)
	_check(not bool(controller.call("attach_item", "missing_item")), "unknown item IDs fail safely", failures)
	_check(profile.inventory == inventory_before, "failed attachment leaves inventory unchanged", failures)
	controller.call("detach_item")
	_check(bool(controller.call("attach_item", "stone_spear")), "two-handed spear can be equipped", failures)
	_check(controller.call("get_occupied_hands") == PackedStringArray(["left", "right"]), "two-handed spear occupies both hands", failures)
	_check(profile.is_item_equipped("stone_spear"), "equipped two-handed spear is recorded as equipped", failures)
	_check(not bool(controller.call("attach_item", "rope")), "one-handed item cannot be equipped while both hands are occupied", failures)
	_check(int(profile.inventory.get("stone_spear", 0)) == 1, "equipping a two-handed item preserves its inventory quantity", failures)
	controller.call("detach_item", "stone_spear")
	_check(bool(controller.call("attach_item", "rope")), "one-handed item attaches after releasing the two-handed item", failures)
	_check(controller.get("held_visual").get_parent() == controller.get("right_socket"), "held model is parented to right socket", failures)
	_check(bool(controller.call("begin_use").get("success", false)), "held item can enter its separate use state", failures)
	controller.call("end_use")
	_check(not bool(controller.get("is_using")), "held item exits its use state", failures)
	_check(bool(controller.call("drop_held_item")), "dropping creates a world pickup", failures)
	_check(int(profile.inventory.get("rope", 0)) == 1, "dropping decrements exactly one inventory unit", failures)
	_check(str(controller.get("held_item_id")) == "stone_axe", "controller selects remaining items after dropping", failures)
	controller.call("detach_item")
	_check(bool(controller.call("attach_item", "torch")), "animated torch model attaches to the hand", failures)
	var torch_visual: Node3D = controller.get("held_visual") as Node3D
	var animation_players: Array[Node] = torch_visual.find_children("*", "AnimationPlayer", true, false)
	_check(not animation_players.is_empty(), "torch model exposes its embedded AnimationPlayer", failures)
	if not animation_players.is_empty():
		var torch_player := animation_players[0] as AnimationPlayer
		var animation_names := torch_player.get_animation_list()
		_check(torch_player.is_playing(), "held torch animation starts automatically", failures)
		if not animation_names.is_empty():
			var torch_animation := torch_player.get_animation(str(animation_names[0]))
			_check(torch_animation.loop_mode == Animation.LOOP_LINEAR, "held torch animation loops", failures)
	controller.call("detach_item")
	_check(profile.inventory == {"stone_axe": 1, "stone_spear": 1, "rope": 1, "torch": 1, "sleeping_pad": 1}, "final detachment leaves inventory quantities unchanged", failures)
	profile.inventory = {"stone_axe": 1, "torch": 1}
	profile.last_crafted_item_id = "torch"
	controller.call("sync_inventory", true)
	_check(str(controller.get("held_item_id")) == "torch", "most recently crafted item takes priority over an older item in the same hand", failures)
	controller.call("detach_item")
	root.queue_free()
	world.queue_free()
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
