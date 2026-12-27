extends Node
## Presents one inventory-owned item at a time in the Meeple's hand sockets.
## The visual never owns or mutates inventory quantities; the profile remains authoritative.

const ITEM_CONFIGS := {
	"stone_axe": {"model_path": "res://blender/stone_axe.glb", "hand": "right", "position": Vector3(0.0, -0.28, 0.04), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.32, "priority": 100},
	"stone_spear": {"model_path": "res://blender/stone_spear.glb", "hand": "both", "primary_hand": "right", "position": Vector3(0.0, -0.12, 0.0), "rotation_degrees": Vector3(0.0, 0.0, 0.0), "scale": 0.30, "priority": 95},
	"stone_hammer": {"model_path": "res://blender/stone_hammer.glb", "hand": "right", "position": Vector3(0.0, -0.25, 0.03), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.32, "priority": 90},
	"stone_knife": {"model_path": "res://blender/stone_cleaver.glb", "hand": "right", "position": Vector3(0.0, -0.18, 0.04), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.28, "priority": 85},
	"torch": {"model_path": "res://blender/torch.glb", "hand": "right", "position": Vector3(0.0, -0.18, 0.02), "rotation_degrees": Vector3(0.0, 0.0, 0.0), "scale": 0.30, "priority": 80},
	"woven_basket": {"model_path": "res://blender/woven_basket.glb", "hand": "right", "position": Vector3(0.0, -0.28, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.30, "priority": 70},
	"sleeping_pad": {"model_path": "res://blender/sleeping_pad.glb", "hand": "both", "primary_hand": "right", "position": Vector3(0.0, -0.20, 0.0), "rotation_degrees": Vector3.ZERO, "scale": 0.24, "priority": 65},
	"rope": {"model_path": "res://blender/rope_bundle.glb", "hand": "left", "position": Vector3(0.0, -0.22, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.30, "priority": 60},
	"sticks": {"model_path": "res://blender/Sticks/stick_01.glb", "hand": "right", "position": Vector3(0.0, -0.18, 0.02), "rotation_degrees": Vector3(0.0, 0.0, 90.0), "scale": 0.28, "priority": 20},
	"plant_fiber": {"model_path": "res://blender/plant_fiber_bundle.glb", "hand": "left", "position": Vector3(0.0, -0.20, 0.02), "rotation_degrees": Vector3.ZERO, "scale": 0.28, "priority": 15},
	"stone": {"model_path": "res://blender/rocks/small/rock_01_small.glb", "hand": "right", "position": Vector3(0.0, -0.16, 0.0), "rotation_degrees": Vector3.ZERO, "scale": 0.25, "priority": 10},
	"stones": {"model_path": "res://blender/rocks/small/rock_01_small.glb", "hand": "right", "position": Vector3(0.0, -0.16, 0.0), "rotation_degrees": Vector3.ZERO, "scale": 0.25, "priority": 10}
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
var held_visual: Node3D
var held_item_id := ""
var held_hand := ""
var is_using := false
var _inventory_signature := ""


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
	if held_hand == "both":
		return PackedStringArray(["left", "right"])
	if held_hand in ["left", "right"]:
		return PackedStringArray([held_hand])
	return PackedStringArray()


func sync_inventory(force: bool = false) -> void:
	if profile == null:
		return
	var signature := _build_inventory_signature()
	if not force and signature == _inventory_signature:
		return
	_inventory_signature = signature
	if not held_item_id.is_empty() and int(profile.inventory.get(held_item_id, 0)) > 0:
		return
	detach_item()
	for item_id in PRIORITY_ORDER:
		if int(profile.inventory.get(item_id, 0)) > 0 and ITEM_CONFIGS.has(item_id):
			attach_item(item_id)
			return


func _build_inventory_signature() -> String:
	var keys: Array = profile.inventory.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append("%s=%d" % [str(key), int(profile.inventory[key])])
	return ";".join(parts)


func attach_item(item_id: String) -> bool:
	if profile == null or int(profile.inventory.get(item_id, 0)) <= 0 or not ITEM_CONFIGS.has(item_id):
		return false
	if held_item_id == item_id and held_visual != null and is_instance_valid(held_visual):
		return true
	var configuration: Dictionary = ITEM_CONFIGS[item_id]
	var hand := str(configuration.get("primary_hand", configuration.get("hand", "right")))
	var socket := get_socket(hand)
	if socket == null:
		return false
	var model_path := str(configuration.get("model_path", ""))
	if model_path.is_empty():
		return false
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(model_path, state) != OK:
		push_warning("Meeple handheld item model could not be loaded: %s" % model_path)
		return false
	var model := document.generate_scene(state) as Node3D
	if model == null:
		push_warning("Meeple handheld item model generated no Node3D: %s" % model_path)
		return false
	detach_item()
	model.name = "HeldItem_" + item_id
	model.position = configuration.get("position", Vector3.ZERO)
	model.rotation_degrees = configuration.get("rotation_degrees", Vector3.ZERO)
	model.scale = Vector3.ONE * float(configuration.get("scale", 1.0))
	model.set_meta("held_item_id", item_id)
	socket.add_child(model)
	held_visual = model
	held_item_id = item_id
	held_hand = str(configuration.get("hand", hand))
	is_using = false
	return true


func detach_item() -> void:
	if held_visual != null and is_instance_valid(held_visual):
		held_visual.queue_free()
	held_visual = null
	held_item_id = ""
	held_hand = ""
	is_using = false


func begin_use() -> Dictionary:
	if held_item_id.is_empty() or held_visual == null or not is_instance_valid(held_visual) or is_using:
		return {"success": false, "error": "No available held item."}
	is_using = true
	return {"success": true, "item_id": held_item_id}


func end_use() -> void:
	is_using = false


func drop_held_item() -> bool:
	if profile == null or world == null or meeple == null or held_item_id.is_empty():
		return false
	if int(profile.inventory.get(held_item_id, 0)) <= 0 or not world.has_method("spawn_resource_pickup"):
		return false
	var item_id := held_item_id
	var drop_position := meeple.global_position + (-meeple.global_transform.basis.z * 0.85) + Vector3.UP * 0.25
	var dropped: Node3D = world.call("spawn_resource_pickup", item_id, drop_position) as Node3D
	if dropped == null:
		return false
	var remaining := int(profile.inventory.get(item_id, 0)) - 1
	if remaining > 0:
		profile.inventory[item_id] = remaining
	else:
		profile.inventory.erase(item_id)
	detach_item()
	_inventory_signature = _build_inventory_signature()
	sync_inventory(true)
	return true
