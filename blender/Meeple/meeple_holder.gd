extends Node3D
## Attach to the root of an inherited scene made from meeple_holding.glb.
##   $Meeple.hold($StoneAxe)                     # id is read from the item's file name
##   $Meeple.hold(rock, "rock_03_small")         # or give the id yourself
##   var item = $Meeple.release(get_parent())    # hand it back to the world

const HOLDS := {
	"stone_hammer": {"p": Vector3(0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stone_axe": {"p": Vector3(0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stone_cleaver": {"p": Vector3(0.64, 0.78, -0.4), "q": Quaternion(-0.13492, -0.69412, 0.13492, 0.69412), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stone_spear": {"p": Vector3(0.66, 0.82, -0.3), "q": Quaternion(-0.0, -0.70711, -0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"torch": {"p": Vector3(0.72, 0.98, -0.4), "q": Quaternion(-0.12096, 0.01485, -0.12096, 0.98515), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"woven_basket": {"p": Vector3(0.68, 0.295, -0.24), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stick_01": {"p": Vector3(0.5766, 0.628, -0.2973), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stick_02": {"p": Vector3(0.6257, 0.6357, -0.3002), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stick_03": {"p": Vector3(0.5222, 0.6345, -0.3081), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stick_04": {"p": Vector3(0.5823, 0.6397, -0.2955), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stick_05": {"p": Vector3(0.6318, 0.6359, -0.3005), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"stick_06": {"p": Vector3(0.6532, 0.5894, -0.2703), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"plant_fiber_bundle": {"p": Vector3(0.62, 0.7, -0.28), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rope_coil": {"p": Vector3(0.4972, 0.59, -0.2), "q": Quaternion(0.0, 0.0, -0.70711, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rope_bundle": {"p": Vector3(0.64, 0.439, -0.26), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_01_small": {"p": Vector3(0.62, 0.7155, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_01_medium": {"p": Vector3(0.0, 0.2446, -0.7), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_02_small": {"p": Vector3(0.62, 0.7341, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_02_medium": {"p": Vector3(0.0, 0.3273, -0.64), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_03_small": {"p": Vector3(0.62, 0.71, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_03_medium": {"p": Vector3(0.0, 0.22, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_04_small": {"p": Vector3(0.62, 0.7745, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_04_medium": {"p": Vector3(0.0, 0.5067, -0.625), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_05_small": {"p": Vector3(0.62, 0.7509, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_05_medium": {"p": Vector3(0.0, 0.4018, -0.595), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_06_small": {"p": Vector3(0.62, 0.7276, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_06_medium": {"p": Vector3(0.0, 0.298, -0.64), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_07_small": {"p": Vector3(0.62, 0.7351, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_07_medium": {"p": Vector3(0.0, 0.3315, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_08_small": {"p": Vector3(0.62, 0.7457, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_08_medium": {"p": Vector3(0.0, 0.3785, -0.61), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_09_small": {"p": Vector3(0.62, 0.7624, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_09_medium": {"p": Vector3(0.0, 0.4527, -0.565), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"rock_10_small": {"p": Vector3(0.62, 0.7136, -0.36), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L"]},
	"rock_10_medium": {"p": Vector3(0.0, 0.2362, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"plant_fiber_loose": {"p": Vector3(0.0, 0.8062, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"berry_pile": {"p": Vector3(0.0, 0.6379, -0.55), "q": Quaternion(0.0, 0.0, 0.0, 1.0), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]},
	"sleeping_pad": {"p": Vector3(-0.0505, 0.5418, -0.9008), "q": Quaternion(0.0, 0.70711, 0.0, 0.70711), "bone": "Hand_L", "hands": ["Mitt_L", "Mitt_R"]}
}

var held: Node3D = null
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _socket: BoneAttachment3D

func _ready() -> void:
	_anim = find_children("*", "AnimationPlayer", true, false)[0]
	_skel = find_children("*", "Skeleton3D", true, false)[0]
	_socket = BoneAttachment3D.new()
	_skel.add_child(_socket)
	_show_hands([])
	_pose("empty_handed")

func can_hold(id: String) -> bool:
	return HOLDS.has(id)

## Poses the arms for this item and puts it in the meeple's grip.
## Returns false if there is no hold for the id or the hands are full.
func hold(item: Node3D, id: String = "") -> bool:
	if id.is_empty():
		id = item.scene_file_path.get_file().get_basename()
	if held != null or not HOLDS.has(id):
		return false
	var h: Dictionary = HOLDS[id]
	_pose(id)
	var bone := _skel.find_bone(h.bone)
	_socket.bone_name = h.bone
	_socket.transform = _skel.get_bone_global_pose(bone)
	var hand_world := _skel.global_transform * _skel.get_bone_global_pose(bone)
	var item_world := global_transform * Transform3D(Basis(h.q.normalized()), h.p)
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	_socket.add_child(item)
	item.transform = hand_world.affine_inverse() * item_world
	held = item
	_show_hands(h.hands)
	return true

## Lets go. The item is moved to new_parent (where it was in the hand) and returned.
func release(new_parent: Node) -> Node3D:
	var item := held
	if item == null:
		return null
	var at := item.global_transform
	_socket.remove_child(item)
	new_parent.add_child(item)
	item.global_transform = at
	held = null
	_show_hands([])
	_pose("empty_handed")
	return item

func _pose(clip: String) -> void:
	_anim.play(clip)
	_anim.advance(0.0)
	_anim.pause()
	_skel.force_update_all_bone_transforms()

func _show_hands(names: Array) -> void:
	for hand in ["Mitt_L", "Mitt_R"]:
		(find_child(hand, true, false) as Node3D).visible = hand in names
