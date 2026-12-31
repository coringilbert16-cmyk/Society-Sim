extends Node3D
## Attach to the root of an inherited scene made from meeple_holding.glb.
##   $Meeple.hold($Spear)                      # right hand if free, otherwise left
##   $Meeple.hold($Torch, "", "left")          # choose the hand ("left" or "right")
##   $Meeple.hold(rock, "rock_03_small")       # give the id if the file name differs
##   $Meeple.release(get_parent(), "left")     # returns the item that was let go
##   $Meeple.release_all(get_parent())
## Left and right are the meeple's own. Big items take both hands.

const SUFFIX := {"right": "L", "left": "R"}   # which arm bones each hand uses
const TWO_HANDED := ["stone_spear", "rock_01_medium", "rock_02_medium", "rock_03_medium", "rock_04_medium", "rock_05_medium", "rock_06_medium", "rock_07_medium", "rock_08_medium", "rock_09_medium", "rock_10_medium", "plant_fiber_loose", "berry_pile", "sleeping_pad"]
const HOLDS := {
	"stone_hammer": {"p": Vector3(0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412)},
	"stone_hammer_left": {"p": Vector3(-0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412)},
	"stone_axe": {"p": Vector3(0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412)},
	"stone_axe_left": {"p": Vector3(-0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412)},
	"stone_cleaver": {"p": Vector3(0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412)},
	"stone_cleaver_left": {"p": Vector3(-0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412)},
	"stone_spear": {"p": Vector3(0.66, 0.82, -0.3), "q": Quaternion(-0.0, -0.70711, -0.0, 0.70711)},
	"stone_spear_left": {"p": Vector3(-0.66, 0.82, -0.3), "q": Quaternion(-0.0, -0.70711, -0.0, 0.70711)},
	"torch": {"p": Vector3(0.72, 0.98, -0.4), "q": Quaternion(-0.12096, 0.01485, -0.12096, 0.98515)},
	"torch_left": {"p": Vector3(-0.72, 0.98, -0.4), "q": Quaternion(-0.12096, -0.01485, 0.12096, 0.98515)},
	"woven_basket": {"p": Vector3(0.68, 0.295, -0.24), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"woven_basket_left": {"p": Vector3(-0.68, 0.295, -0.24), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_01": {"p": Vector3(0.5766, 0.628, -0.2973), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_01_left": {"p": Vector3(-0.6634, 0.628, -0.2973), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_02": {"p": Vector3(0.6257, 0.6357, -0.3002), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_02_left": {"p": Vector3(-0.6143, 0.6357, -0.3002), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_03": {"p": Vector3(0.5222, 0.6345, -0.3081), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_03_left": {"p": Vector3(-0.7178, 0.6345, -0.3081), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_04": {"p": Vector3(0.5823, 0.6397, -0.2955), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_04_left": {"p": Vector3(-0.6577, 0.6397, -0.2955), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_05": {"p": Vector3(0.6318, 0.6359, -0.3005), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_05_left": {"p": Vector3(-0.6082, 0.6359, -0.3005), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_06": {"p": Vector3(0.6532, 0.5894, -0.2703), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"stick_06_left": {"p": Vector3(-0.6228, 0.5894, -0.2823), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"plant_fiber_bundle": {"p": Vector3(0.62, 0.7, -0.28), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"plant_fiber_bundle_left": {"p": Vector3(-0.62, 0.7, -0.28), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"rope_coil": {"p": Vector3(0.4972, 0.59, -0.2), "q": Quaternion(0.0, 0.0, -0.70711, 0.70711)},
	"rope_coil_left": {"p": Vector3(-0.8228, 0.59, -0.2), "q": Quaternion(0.0, 0.0, -0.70711, 0.70711)},
	"rope_bundle": {"p": Vector3(0.64, 0.439, -0.26), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"rope_bundle_left": {"p": Vector3(-0.64, 0.439, -0.26), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)},
	"rock_01_small": {"p": Vector3(0.62, 0.7155, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_01_small_left": {"p": Vector3(-0.62, 0.7155, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_01_medium": {"p": Vector3(0.0, 0.2446, -0.7), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_02_small": {"p": Vector3(0.62, 0.7341, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_02_small_left": {"p": Vector3(-0.62, 0.7341, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_02_medium": {"p": Vector3(0.0, 0.3273, -0.64), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_03_small": {"p": Vector3(0.62, 0.71, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_03_small_left": {"p": Vector3(-0.62, 0.71, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_03_medium": {"p": Vector3(0.0, 0.22, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_04_small": {"p": Vector3(0.62, 0.7745, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_04_small_left": {"p": Vector3(-0.62, 0.7745, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_04_medium": {"p": Vector3(0.0, 0.5067, -0.625), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_05_small": {"p": Vector3(0.62, 0.7509, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_05_small_left": {"p": Vector3(-0.62, 0.7509, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_05_medium": {"p": Vector3(0.0, 0.4018, -0.595), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_06_small": {"p": Vector3(0.62, 0.7276, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_06_small_left": {"p": Vector3(-0.62, 0.7276, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_06_medium": {"p": Vector3(0.0, 0.298, -0.64), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_07_small": {"p": Vector3(0.62, 0.7351, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_07_small_left": {"p": Vector3(-0.62, 0.7351, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_07_medium": {"p": Vector3(0.0, 0.3315, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_08_small": {"p": Vector3(0.62, 0.7457, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_08_small_left": {"p": Vector3(-0.62, 0.7457, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_08_medium": {"p": Vector3(0.0, 0.3785, -0.61), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_09_small": {"p": Vector3(0.62, 0.7624, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_09_small_left": {"p": Vector3(-0.62, 0.7624, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_09_medium": {"p": Vector3(0.0, 0.4527, -0.565), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_10_small": {"p": Vector3(0.62, 0.7136, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_10_small_left": {"p": Vector3(-0.62, 0.7136, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"rock_10_medium": {"p": Vector3(0.0, 0.2362, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"plant_fiber_loose": {"p": Vector3(0.0, 0.8062, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"berry_pile": {"p": Vector3(0.0, 0.6379, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0)},
	"sleeping_pad": {"p": Vector3(-0.0505, 0.5418, -0.9008), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711)}
}

var held := {"right": null, "left": null}
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _sockets := {}

func _ready() -> void:
	_anim = find_children("*", "AnimationPlayer", true, false)[0]
	_anim.stop()
	_skel = find_children("*", "Skeleton3D", true, false)[0]
	for hand in SUFFIX:
		var socket := BoneAttachment3D.new()
		_skel.add_child(socket)
		socket.bone_name = "Hand_" + SUFFIX[hand]
		_sockets[hand] = socket
		_pose_arm(hand, "")
		_show_hand(hand, false)

func can_hold(id: String) -> bool:
	return HOLDS.has(id)

func is_free(hand: String) -> bool:
	return held[hand] == null

## Returns false if the id is unknown or the needed hand (or hands) are full.
func hold(item: Node3D, id: String = "", hand: String = "") -> bool:
	if id.is_empty():
		id = item.scene_file_path.get_file().get_basename()
	if not HOLDS.has(id) or item == held.right or item == held.left:
		return false
	var two: bool = id in TWO_HANDED
	var hands: Array = ["right", "left"]
	if not two:
		if hand.is_empty():
			hand = "right" if is_free("right") else "left"
		if not held.has(hand):
			return false
		hands = [hand]
	for h in hands:
		if not is_free(h):
			return false
	var clip: String = id + ("_left" if not two and hand == "left" else "")
	for h in hands:
		_pose_arm(h, clip)
		_show_hand(h, true)
		held[h] = item
	_skel.force_update_all_bone_transforms()

	var main: String = hands[0]
	var bone := _skel.find_bone("Hand_" + SUFFIX[main])
	var socket: BoneAttachment3D = _sockets[main]
	socket.transform = _skel.get_bone_global_pose(bone)
	var hand_world := _skel.global_transform * _skel.get_bone_global_pose(bone)
	var data: Dictionary = HOLDS[clip]
	var item_world := global_transform * Transform3D(Basis(data.q.normalized()), data.p)
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	socket.add_child(item)
	item.transform = hand_world.affine_inverse() * item_world
	return true

## Lets go of what is in that hand (right first if no hand is given).
## The item moves to new_parent, staying where it was, and is returned.
func release(new_parent: Node, hand: String = "") -> Node3D:
	if hand.is_empty():
		hand = "right" if not is_free("right") else "left"
	var item: Node3D = held.get(hand)
	if item == null:
		return null
	var at := item.global_transform
	item.get_parent().remove_child(item)
	new_parent.add_child(item)
	item.global_transform = at
	for h in held:
		if held[h] == item:
			held[h] = null
			_pose_arm(h, "")
			_show_hand(h, false)
	return item

func release_all(new_parent: Node) -> void:
	release(new_parent, "right")
	release(new_parent, "left")

# Poses one arm only, so the other hand keeps what it is doing.
func _pose_arm(hand: String, clip: String) -> void:
	var anim: Animation = null if clip.is_empty() else _anim.get_animation(clip)
	for part in ["Shoulder_", "Elbow_", "Hand_"]:
		var bone_name: String = part + SUFFIX[hand]
		var bone := _skel.find_bone(bone_name)
		_skel.reset_bone_pose(bone)
		if anim == null:
			continue
		for t in anim.get_track_count():
			if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and str(anim.track_get_path(t)).ends_with(":" + bone_name):
				_skel.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(t, 0.0))

func _show_hand(hand: String, shown: bool) -> void:
	(find_child("Mitt_" + SUFFIX[hand], true, false) as Node3D).visible = shown
