extends Node
## Presents inventory-owned items in the Meeple's left and right hand sockets.
## The visual never owns or mutates inventory quantities; the profile remains authoritative.

const ITEM_CONFIGS := {
	"stone_axe": {"model_path": "res://blender/stone_axe.glb", "hand": "right", "position": Vector3(0.0, -0.04, 0.12), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.82, "priority": 100},
	"stone_spear": {"model_path": "res://blender/stone_spear.glb", "hand": "both", "primary_hand": "right", "position": Vector3(0.18, 0.02, 0.22), "rotation_degrees": Vector3(0.0, 0.0, 45.0), "scale": 0.78, "priority": 95},
	"stone_hammer": {"model_path": "res://blender/stone_hammer.glb", "hand": "right", "position": Vector3(0.0, -0.04, 0.12), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.82, "priority": 90},
	"stone_knife": {"model_path": "res://blender/stone_cleaver.glb", "hand": "right", "position": Vector3(0.0, -0.04, 0.12), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.72, "priority": 85},
	"torch": {"model_path": "res://blender/torch.glb", "hand": "right", "position": Vector3(0.0, -0.18, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.78, "priority": 80, "play_animation": true, "loop_animation": true},
	"woven_basket": {"model_path": "res://blender/woven_basket.glb", "hand": "right", "position": Vector3(0.0, -0.28, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.78, "priority": 70},
	"sleeping_pad": {"model_path": "res://blender/sleeping_pad.glb", "hand": "both", "primary_hand": "right", "position": Vector3(0.0, -0.20, 0.0), "rotation_degrees": Vector3.ZERO, "scale": 0.62, "priority": 65},
	"rope": {"model_path": "res://blender/rope_bundle.glb", "hand": "right", "position": Vector3(0.0, -0.22, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.75, "priority": 60},
	"sticks": {"model_path": "res://blender/Sticks/stick_01.glb", "hand": "right", "position": Vector3(0.0, -0.18, 0.02), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.72, "priority": 20},
	"plant_fiber": {"model_path": "res://blender/plant_fiber_bundle.glb", "hand": "right", "position": Vector3(0.0, -0.20, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.72, "priority": 15},
	"stone": {"model_path": "res://blender/rocks/small/rock_01_small.glb", "hand": "right", "position": Vector3(0.0, -0.16, 0.0), "rotation_degrees": Vector3.ZERO, "scale": 0.65, "priority": 10},
	"stones": {"model_path": "res://blender/rocks/small/rock_01_small.glb", "hand": "right", "position": Vector3(0.0, -0.16, 0.0), "rotation_degrees": Vector3.ZERO, "scale": 0.65, "priority": 10}
}
const PRIORITY_ORDER: Array[String] = [
	"stone_axe", "stone_spear", "stone_hammer", "stone_knife", "torch",
	"woven_basket", "sleeping_pad", "rope", "sticks", "plant_fiber", "stone", "stones"
]

var model_root: Node3D
var profile: CharacterProfile
var world: Node3D
var meeple: Node3D
var skeleton: Skeleton3D
var left_attachment: BoneAttachment3D
var right_attachment: BoneAttachment3D
var left_socket: Node3D
var right_socket: Node3D
var holding_rig: Node
## item ID -> {visual: Node3D, hand: String}
var held_items: Dictionary = {}
var deployed_sleeping_pad: Node3D
## Compatibility/primary-item accessors used by action and drop APIs.
var held_visual: Node3D
var held_item_id := ""
var held_hand := ""
var is_using := false
var _inventory_signature := ""
var _torch_daylight_stowed := false

const TORCH_EQUIP_DAYLIGHT_THRESHOLD := 0.55
const TORCH_STOW_DAYLIGHT_THRESHOLD := 0.75
const SLEEPING_PAD_USE_DISTANCE_METRES := 3.0


func setup(visual_root: Node3D, character_profile: CharacterProfile, world_node: Node3D, meeple_node: Node3D) -> void:
	model_root = visual_root
	profile = character_profile
	world = world_node
	meeple = meeple_node
	_create_hand_sockets()
	sync_inventory(true)


func _create_hand_sockets() -> void:
	if model_root == null:
		return
	holding_rig = model_root if model_root.has_method("hold_item") else null
	if holding_rig != null:
		return
	skeleton = _find_skeleton(model_root)
	if skeleton == null:
		push_warning("Meeple handheld items: model has no Skeleton3D; held visuals are unavailable.")
		return
	left_attachment = _create_bone_attachment("LeftHandAttachment", "Shoulder_L")
	right_attachment = _create_bone_attachment("RightHandAttachment", "Shoulder_R")
	if left_attachment == null or right_attachment == null:
		return
	left_socket = Node3D.new()
	left_socket.name = "LeftHandSocket"
	left_socket.position = Vector3(0.0, -0.42, 0.02)
	left_attachment.add_child(left_socket)
	right_socket = Node3D.new()
	right_socket.name = "RightHandSocket"
	right_socket.position = Vector3(0.0, -0.42, 0.02)
	right_attachment.add_child(right_socket)


func _create_bone_attachment(attachment_name: String, target_bone: String) -> BoneAttachment3D:
	if skeleton.find_bone(target_bone) < 0:
		push_warning("Meeple handheld items: rig is missing expected shoulder bone %s." % target_bone)
		return null
	var attachment := BoneAttachment3D.new()
	attachment.name = attachment_name
	attachment.bone_name = target_bone
	skeleton.add_child(attachment)
	return attachment


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func get_socket(hand: String) -> Node3D:
	if hand == "left":
		return left_socket
	if hand == "right":
		return right_socket
	return null


func get_occupied_hands() -> PackedStringArray:
	var occupied := PackedStringArray()
	for item_id in held_items:
		var hand := str(held_items[item_id].get("hand", ""))
		if hand in ["left", "both"] and not occupied.has("left"):
			occupied.append("left")
		if hand in ["right", "both"] and not occupied.has("right"):
			occupied.append("right")
	occupied.sort()
	return occupied


func get_held_item_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for item_id in held_items:
		ids.append(str(item_id))
	ids.sort()
	return ids


func sync_inventory(force: bool = false) -> void:
	if profile == null:
		return
	var signature := _build_inventory_signature()
	if not force and signature == _inventory_signature:
		return
	_inventory_signature = signature
	for item_id in held_items.keys():
		if int(profile.inventory.get(item_id, 0)) <= 0 or profile.is_inventory_item_reserved(str(item_id)):
			detach_item(str(item_id))
	var preferred_item := profile.last_crafted_item_id
	if not preferred_item.is_empty() and not (preferred_item == "torch" and _torch_daylight_stowed) and not profile.is_inventory_item_reserved(preferred_item) and not (preferred_item == "sleeping_pad" and profile.is_item_equipped("sleeping_pad")) and int(profile.inventory.get(preferred_item, 0)) > 0 and ITEM_CONFIGS.has(preferred_item) and not held_items.has(preferred_item):
		_make_room_for_item(preferred_item)
		attach_item(preferred_item)
	for item_id in PRIORITY_ORDER:
		if item_id == "torch" and _torch_daylight_stowed:
			continue
		if profile.is_inventory_item_reserved(item_id) or (item_id == "sleeping_pad" and profile.is_item_equipped("sleeping_pad")):
			continue
		if int(profile.inventory.get(item_id, 0)) > 0 and ITEM_CONFIGS.has(item_id) and not held_items.has(item_id):
			attach_item(item_id)


## Torch use is an instinctive response to darkness, not a learned recipe.
## Hysteresis equips before dusk and keeps the flame lit until daylight is strong.
func update_environmental_equipment() -> void:
	if profile == null or world == null or not bool(profile.innate_environmental_knowledge.get("fire_provides_light", false)):
		return
	if int(profile.inventory.get("torch", 0)) <= 0:
		return
	var clock: Node = world.get("world_clock") as Node
	if clock == null:
		return
	var daylight := float(clock.call("get_daylight_factor"))
	var torch_is_held := held_items.has("torch")
	if should_hold_torch(daylight, torch_is_held):
		if not torch_is_held:
			_torch_daylight_stowed = false
			_make_room_for_item("torch")
			attach_item("torch")
	elif torch_is_held:
		_torch_daylight_stowed = true
		detach_item("torch")
		sync_inventory(true)


func should_hold_torch(daylight_factor: float, currently_held: bool) -> bool:
	return daylight_factor < (TORCH_STOW_DAYLIGHT_THRESHOLD if currently_held else TORCH_EQUIP_DAYLIGHT_THRESHOLD)


func _make_room_for_item(item_id: String) -> void:
	var desired_hand := str(ITEM_CONFIGS[item_id].get("hand", "right"))
	var conflicts: Array[String] = []
	for held_id in held_items:
		var held_hand := str(held_items[held_id].get("hand", ""))
		if desired_hand == "both" or held_hand == "both" or held_hand == desired_hand:
			conflicts.append(str(held_id))
	for held_id in conflicts:
		detach_item(held_id)


func _build_inventory_signature() -> String:
	var keys: Array = profile.inventory.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append("%s=%d" % [str(key), int(profile.inventory[key])])
	return ";".join(parts)


func _hand_is_available(hand: String) -> bool:
	var occupied := get_occupied_hands()
	if hand == "both":
		return occupied.is_empty()
	if hand == "left" or hand == "right":
		return not occupied.has(hand)
	return false


func attach_item(item_id: String) -> bool:
	if profile == null or int(profile.inventory.get(item_id, 0)) <= 0 or not ITEM_CONFIGS.has(item_id):
		return false
	if held_items.has(item_id):
		return true
	var configuration: Dictionary = ITEM_CONFIGS[item_id]
	var hand := str(configuration.get("hand", "right"))
	if not _hand_is_available(hand):
		return false
	var primary_hand := str(configuration.get("primary_hand", "right" if hand == "both" else hand))
	if holding_rig != null and not bool(holding_rig.call("can_hold", item_id)):
		return false
	var socket := get_socket(primary_hand)
	if holding_rig == null and socket == null:
		return false
	var model_path := str(configuration.get("model_path", ""))
	if model_path.is_empty():
		return false
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(model_path, state) != OK:
		push_warning("Meeple handheld item model could not be loaded: %s" % model_path)
		return false
	_repair_degenerate_gltf_source_transforms(state, model_path)
	var model := document.generate_scene(state) as Node3D
	if model == null:
		push_warning("Meeple handheld item model generated no Node3D: %s" % model_path)
		return false
	# Some imported GLBs can still produce degenerate transforms in the
	# generated scene hierarchy. Repair every Node3D before applying the
	# hand-held placement transform or allowing it to enter the live rig.
	_repair_degenerate_visual_transforms(model)
	model.name = "HeldItem_" + item_id
	var item_position: Vector3 = configuration.get("position", Vector3.ZERO)
	var item_rotation: Vector3 = configuration.get("rotation_degrees", Vector3.ZERO)
	var item_scale := float(configuration.get("scale", 1.0))
	model.set_meta("held_item_id", item_id)
	if holding_rig != null:
		if not holding_rig.call("hold_item", model, item_id, hand, item_scale):
			model.queue_free()
			return false
	else:
		var item_basis := Basis.from_euler(Vector3(
			deg_to_rad(item_rotation.x),
			deg_to_rad(item_rotation.y),
			deg_to_rad(item_rotation.z)
		))
		model.transform = Transform3D(item_basis.scaled(Vector3.ONE * item_scale), item_position)
		socket.add_child(model)
	_configure_item_animation(model, configuration)
	if item_id == "torch":
		_add_carried_torch_light(model)
	held_items[item_id] = {"visual": model, "hand": hand}
	# A sleeping pad only counts as equipped while deployed on the ground, not while carried.
	if item_id != "sleeping_pad":
		profile.set_item_equipped(item_id, true)
	_refresh_primary_item()
	_update_arm_pose()
	return true


func deploy_sleeping_pad() -> bool:
	if profile == null or meeple == null or world == null:
		return false
	if profile.is_inventory_item_reserved("sleeping_pad"):
		return false
	if deployed_sleeping_pad != null and is_instance_valid(deployed_sleeping_pad):
		return true

	# A placed pad is a shared sleeping spot while nobody is using it. Claiming
	# it prevents two Meeples from sleeping in the same place simultaneously.
	var nearby_pad := _find_nearby_sleeping_pad()
	if nearby_pad != null:
		nearby_pad.set_meta("sleeping_pad_claimed_by", profile.character_id)
		deployed_sleeping_pad = nearby_pad
		profile.set_item_equipped("sleeping_pad", true)
		return true

	# Do not duplicate an owned pad that is already deployed farther away or
	# temporarily occupied by another Meeple.
	var owned_pad := _find_owned_sleeping_pad()
	if profile.is_item_equipped("sleeping_pad") and owned_pad != null:
		var owner_pad_claimant := str(owned_pad.get_meta("sleeping_pad_claimed_by", ""))
		if not owner_pad_claimant.is_empty() and owner_pad_claimant != profile.character_id:
			return false
		if not pick_up_sleeping_pad():
			return false

	# If no placed pad is available, deploy the Meeple's own carried item.
	if int(profile.inventory.get("sleeping_pad", 0)) <= 0:
		return false
	if held_items.has("sleeping_pad"):
		detach_item("sleeping_pad")
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var model_path := "res://blender/sleeping_pad.glb"
	if document.append_from_file(model_path, state) != OK:
		push_warning("Sleeping mat model could not be loaded: %s" % model_path)
		return false
	var model := document.generate_scene(state) as Node3D
	if model == null:
		return false
	model.name = "DeployedSleepingMat_%s" % profile.character_id
	model.scale = Vector3.ONE * 0.85
	model.set_meta("deployed_sleeping_pad", true)
	model.set_meta("sleeping_pad_owner_id", profile.character_id)
	model.set_meta("sleeping_pad_claimed_by", profile.character_id)
	model.add_to_group("deployed_sleeping_pad")
	model.add_to_group("perceivable")
	world.add_child(model)
	var ground_height := float(world.call("get_terrain_height", meeple.global_position.x, meeple.global_position.z)) if world.has_method("get_terrain_height") else meeple.global_position.y
	model.global_position = Vector3(meeple.global_position.x, ground_height + 0.025, meeple.global_position.z)
	model.rotation.y = meeple.rotation.y
	deployed_sleeping_pad = model
	profile.set_item_equipped("sleeping_pad", true)
	return true


func stow_sleeping_pad() -> void:
	# Waking releases the sleeping spot but leaves it placed in the world.
	# Its owner can pick it up later; another Meeple may claim it in the meantime.
	if deployed_sleeping_pad != null and is_instance_valid(deployed_sleeping_pad):
		var owner_id := str(deployed_sleeping_pad.get_meta("sleeping_pad_owner_id", ""))
		var claimed_by := str(deployed_sleeping_pad.get_meta("sleeping_pad_claimed_by", ""))
		if profile != null and claimed_by == profile.character_id:
			deployed_sleeping_pad.set_meta("sleeping_pad_claimed_by", "")
			profile.set_item_equipped("sleeping_pad", owner_id == profile.character_id)
	deployed_sleeping_pad = null
	if profile != null and not profile.is_item_equipped("sleeping_pad") and int(profile.inventory.get("sleeping_pad", 0)) > 0:
		sync_inventory(true)


func pick_up_sleeping_pad() -> bool:
	if profile == null or world == null:
		return false
	var pad := _find_owned_sleeping_pad()
	if pad == null:
		# No placed copy means the item is already carried (or not owned).
		if not profile.is_item_equipped("sleeping_pad"):
			return int(profile.inventory.get("sleeping_pad", 0)) > 0
		return false
	var claimed_by := str(pad.get_meta("sleeping_pad_claimed_by", ""))
	if not claimed_by.is_empty() and claimed_by != profile.character_id:
		return false
	pad.queue_free()
	if deployed_sleeping_pad == pad:
		deployed_sleeping_pad = null
	profile.set_item_equipped("sleeping_pad", false)
	sync_inventory(true)
	return true


func _find_nearby_sleeping_pad() -> Node3D:
	if get_tree() == null:
		return null
	var nearest: Node3D
	var nearest_distance := SLEEPING_PAD_USE_DISTANCE_METRES
	for candidate in get_tree().get_nodes_in_group("deployed_sleeping_pad"):
		if not candidate is Node3D or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		var claimed_by := str(candidate.get_meta("sleeping_pad_claimed_by", ""))
		if not claimed_by.is_empty() and claimed_by != profile.character_id:
			continue
		var distance := Vector2(meeple.global_position.x, meeple.global_position.z).distance_to(Vector2(candidate.global_position.x, candidate.global_position.z))
		if distance <= nearest_distance:
			nearest = candidate as Node3D
			nearest_distance = distance
	return nearest


func _find_owned_sleeping_pad() -> Node3D:
	if get_tree() == null or profile == null:
		return null
	for candidate in get_tree().get_nodes_in_group("deployed_sleeping_pad"):
		if not candidate is Node3D or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if str(candidate.get_meta("sleeping_pad_owner_id", "")) == profile.character_id:
			return candidate as Node3D
	return null


func _configure_item_animation(model: Node, configuration: Dictionary) -> void:
	if not bool(configuration.get("play_animation", false)):
		return
	var players := model.find_children("*", "AnimationPlayer", true, false)
	for candidate in players:
		var player := candidate as AnimationPlayer
		if player == null:
			continue
		var animations := player.get_animation_list()
		if animations.is_empty():
			continue
		var animation_name := str(animations[0])
		var animation := player.get_animation(animation_name)
		if animation != null and bool(configuration.get("loop_animation", false)):
			animation.loop_mode = Animation.LOOP_LINEAR
		player.play(animation_name)
		return
	push_warning("Meeple handheld item has no playable embedded animation.")


func _add_carried_torch_light(model: Node3D) -> void:
	if model.has_node("TorchFlameLight"):
		return
	var light := OmniLight3D.new()
	light.name = "TorchFlameLight"
	light.position = Vector3(0.0, 0.62, 0.0)
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 1.3
	light.omni_range = 3.0
	light.omni_attenuation = 1.0
	model.add_child(light)
	model.add_to_group("torch_light_source")
	model.set_meta("torch_flame_local_position", light.position)


func detach_item(item_id: String = "") -> void:
	if item_id.is_empty():
		for held_id in held_items.keys():
			if holding_rig != null:
				holding_rig.call("release_item", str(held_id))
			else:
				var record: Dictionary = held_items[held_id]
				var visual: Node3D = record.get("visual") as Node3D
				if visual != null and is_instance_valid(visual):
					visual.queue_free()
		for held_id in held_items.keys():
			profile.set_item_equipped(str(held_id), false)
		held_items.clear()
	else:
		if not held_items.has(item_id):
			return
		if holding_rig != null:
			holding_rig.call("release_item", item_id)
		else:
			var record: Dictionary = held_items[item_id]
			var visual: Node3D = record.get("visual") as Node3D
			if visual != null and is_instance_valid(visual):
				visual.queue_free()
		held_items.erase(item_id)
		if profile != null:
			profile.set_item_equipped(item_id, false)
	_refresh_primary_item()
	_update_arm_pose()


func _update_arm_pose() -> void:
	if holding_rig != null:
		return
	if meeple == null:
		return
	var articulation: Node = meeple.get("meeple_articulation") as Node
	if articulation == null:
		return
	var left_held := false
	var right_held := false
	for record in held_items.values():
		var hand := str(record.get("hand", ""))
		left_held = left_held or hand in ["left", "both"]
		right_held = right_held or hand in ["right", "both"]
	# With no elbow joints, angle the whole arm diagonally outward and down.
	# This approximates the reference grip: hands clear the torso instead of
	# extending horizontally in a T-pose. Handheld items follow the arm angle.
	const HELD_ARM_OUTWARD_DEGREES := 45.0
	articulation.call("set_shoulder", MeepleArticulation.Side.LEFT, 0.0, HELD_ARM_OUTWARD_DEGREES if left_held else 0.0, 0.0)
	articulation.call("set_shoulder", MeepleArticulation.Side.RIGHT, 0.0, HELD_ARM_OUTWARD_DEGREES if right_held else 0.0, 0.0)
	# Apply immediately: display/test scenes may pause Meeple processing after setup,
	# which would otherwise prevent MeepleArticulation._process() from applying bones.
	articulation.call("_apply")


func _refresh_primary_item() -> void:
	held_item_id = ""
	held_visual = null
	held_hand = ""
	for item_id in PRIORITY_ORDER:
		if not held_items.has(item_id):
			continue
		var record: Dictionary = held_items[item_id]
		held_item_id = item_id
		held_visual = record.get("visual") as Node3D
		held_hand = str(record.get("hand", ""))
		break
	is_using = false


func begin_use(item_id: String = "") -> Dictionary:
	var target_id := item_id if not item_id.is_empty() else held_item_id
	if not held_items.has(target_id) or is_using:
		return {"success": false, "error": "No available held item."}
	is_using = true
	return {"success": true, "item_id": target_id}


func end_use() -> void:
	is_using = false


func drop_held_item(item_id: String = "") -> bool:
	if profile == null or world == null or meeple == null:
		return false
	var target_id := item_id if not item_id.is_empty() else held_item_id
	if not held_items.has(target_id) or int(profile.inventory.get(target_id, 0)) <= 0:
		return false
	if not world.has_method("spawn_resource_pickup"):
		return false
	var drop_position := meeple.global_position + (-meeple.global_transform.basis.z * 0.85) + Vector3.UP * 0.25
	var dropped: Node3D = world.call("spawn_resource_pickup", target_id, drop_position) as Node3D
	if dropped == null:
		return false
	var remaining := int(profile.inventory.get(target_id, 0)) - 1
	if remaining > 0:
		profile.inventory[target_id] = remaining
	else:
		profile.inventory.erase(target_id)
	detach_item(target_id)
	_inventory_signature = _build_inventory_signature()
	sync_inventory(true)
	return true


func _repair_degenerate_gltf_source_transforms(state: GLTFState, model_path: String) -> void:
	# GLTFDocument.generate_scene() converts source transforms to quaternions.
	# A zero-length source basis therefore must be repaired before generation.
	for gltf_node in state.get_nodes():
		var source_transform: Transform3D = gltf_node.xform
		if absf(source_transform.basis.determinant()) < 0.000001:
			push_warning("Meeple handheld GLB contained a degenerate source transform in %s; restored a valid basis." % model_path)
			source_transform.basis = Basis.IDENTITY
			gltf_node.xform = source_transform


func _repair_degenerate_visual_transforms(visual: Node3D) -> void:
	var nodes: Array[Node] = [visual]
	nodes.append_array(visual.find_children("*", "Node3D", true, false))
	for candidate in nodes:
		var node := candidate as Node3D
		if node == null:
			continue
		var node_transform := node.transform
		if absf(node_transform.basis.determinant()) < 0.000001:
			push_warning("Meeple handheld item contained a degenerate generated transform on %s; restored a valid basis." % node.name)
			node_transform.basis = Basis.IDENTITY
			node.transform = node_transform
