extends Node3D
## Adapter for the authored Meeple holding rig; source GLB and grip script stay untouched.
const HolderScript = preload("res://blender/Meeple/meeple_holder.gd")
const HOLDS: Dictionary = HolderScript.HOLDS
const ANIMATION_LIBRARY_NAME := "RuntimeHandHolds"
const ANIMATION_IDS := {"stone_knife":"stone_cleaver","rope":"rope_bundle","sticks":"stick_01","plant_fiber":"plant_fiber_bundle","stone":"rock_01_small","stones":"rock_01_small"}
var _skeleton: Skeleton3D
var _animation_player: AnimationPlayer
var _left_attachment: BoneAttachment3D
var _right_attachment: BoneAttachment3D
var _held: Dictionary = {}

func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> bool:
	# The visual factory attaches this script to a runtime-generated GLTF root.
	# Resolve the rig lazily as well as in _ready so first-use attachment does
	# not depend on the generated scene's exact tree-entry lifecycle.
	if _skeleton == null or not is_instance_valid(_skeleton):
		_skeleton = _find_skeleton(self)
	if _animation_player == null or not is_instance_valid(_animation_player):
		_animation_player = _find_animation_player(self)
	if _skeleton == null or _animation_player == null:
		return false
	if _left_attachment == null or not is_instance_valid(_left_attachment):
		_left_attachment = _make_attachment("Hand_L")
	if _right_attachment == null or not is_instance_valid(_right_attachment):
		_right_attachment = _make_attachment("Hand_R")
	if _left_attachment == null or _right_attachment == null:
		return false
	_set_visible_hands(false, false)
	return true

func can_hold(item_id: String) -> bool:
	return HOLDS.has(_animation_id(item_id))

func hold_item(item: Node3D, item_id: String, hand: String, item_scale: float = 1.0) -> bool:
	var animation_id := _animation_id(item_id)
	if not _ensure_initialized():
		push_error("Meeple holding rig could not initialize its hand attachments.")
		return false
	if item == null or not HOLDS.has(animation_id) or _held.has(item_id) or hand not in ["left", "right", "both"]:
		return false
	for occupied in _held.values():
		var occupied_hand := str(occupied.get("hand", ""))
		if hand == "both" or occupied_hand == "both" or occupied_hand == hand:
			return false
	var target_bone := "Hand_R" if hand == "right" else "Hand_L"
	var attachment := _right_attachment if target_bone == "Hand_R" else _left_attachment
	if attachment == null:
		return false
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	attachment.add_child(item)
	_held[item_id] = {"visual":item,"hand":hand,"animation":animation_id,"scale":item_scale}
	_set_visible_hands(_hand_is_occupied("left"), _hand_is_occupied("right"))
	_apply_combined_pose()
	return true

func release_item(item_id: String) -> Node3D:
	if not _held.has(item_id):
		return null
	var item := _held[item_id].get("visual") as Node3D
	if item != null and is_instance_valid(item):
		if item.get_parent() != null:
			item.get_parent().remove_child(item)
		item.queue_free()
	_held.erase(item_id)
	_set_visible_hands(_hand_is_occupied("left"), _hand_is_occupied("right"))
	_apply_combined_pose()
	return item

func _animation_id(item_id: String) -> String:
	return str(ANIMATION_IDS.get(item_id, item_id))

func _hand_is_occupied(hand: String) -> bool:
	for record in _held.values():
		var occupied := str(record.get("hand", ""))
		if occupied == "both" or occupied == hand:
			return true
	return false

func _make_attachment(bone_name: String) -> BoneAttachment3D:
	if _skeleton.find_bone(bone_name) < 0:
		push_error("Meeple holding rig is missing expected bone: " + bone_name)
		return null
	var attachment := BoneAttachment3D.new()
	attachment.name = bone_name + "ItemAttachment"
	attachment.bone_name = bone_name
	_skeleton.add_child(attachment)
	return attachment

func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _set_visible_hands(left_visible: bool, right_visible: bool) -> void:
	var left := find_child("Mitt_L", true, false) as Node3D
	var right := find_child("Mitt_R", true, false) as Node3D
	if left != null:
		left.visible = left_visible
	if right != null:
		right.visible = right_visible

func _apply_combined_pose() -> void:
	if _animation_player == null or _skeleton == null:
		return
	var left_animation := "empty_handed"
	var right_animation := "empty_handed"
	var base_animation := "empty_handed"
	for record in _held.values():
		var held_hand := str(record.get("hand", ""))
		var animation_id := str(record.get("animation", ""))
		if held_hand in ["left", "both"]:
			left_animation = animation_id
			base_animation = animation_id
		if held_hand in ["right", "both"]:
			right_animation = animation_id
			if base_animation == "empty_handed":
				base_animation = animation_id
	var merged := _merge_animations(base_animation, left_animation, right_animation)
	if merged == null:
		return
	if _animation_player.has_animation_library(ANIMATION_LIBRARY_NAME):
		_animation_player.remove_animation_library(ANIMATION_LIBRARY_NAME)
	var library := AnimationLibrary.new()
	library.add_animation("combined", merged)
	_animation_player.add_animation_library(ANIMATION_LIBRARY_NAME, library)
	_animation_player.play(ANIMATION_LIBRARY_NAME + "/combined")
	_animation_player.advance(0.0)
	_animation_player.pause()
	_skeleton.force_update_all_bone_transforms()
	_reposition_held_items()

func _reposition_held_items() -> void:
	for item_id in _held:
		var record: Dictionary = _held[item_id]
		var item := record.get("visual") as Node3D
		if item == null or not is_instance_valid(item):
			continue
		var hand := str(record.get("hand", ""))
		var bone_name := "Hand_R" if hand == "right" else "Hand_L"
		var bone_index := _skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue
		var definition: Dictionary = HOLDS[str(record.get("animation", ""))]
		var grip_position: Vector3 = definition["p"]
		var grip_rotation: Quaternion = definition["q"]
		if hand == "right":
			var mirror := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
			grip_position.x = -grip_position.x
			grip_rotation = (mirror * Basis(grip_rotation) * mirror).get_rotation_quaternion()
		var hand_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone_index)
		var item_world := global_transform * Transform3D(Basis(grip_rotation).scaled(Vector3.ONE * float(record.get("scale", 1.0))), grip_position)
		item.transform = hand_world.affine_inverse() * item_world

func _merge_animations(base_id: String, left_id: String, right_id: String) -> Animation:
	var base := _get_animation(base_id)
	var left := _get_animation(left_id)
	var right := _get_animation(right_id)
	if base == null or left == null or right == null:
		push_warning("Meeple holding rig could not resolve a requested grip animation.")
		return null
	var merged := Animation.new()
	merged.length = maxf(base.length, maxf(left.length, right.length))
	_copy_animation_tracks(base, merged, ["MeepleRoot", "Waist"])
	# The authored right-hand pose is the canonical one. Build the left-hand
	# pose by mirroring those same right-arm tracks instead of trusting the
	# independently authored left-arm tracks, which do not match the grip.
	_copy_mirrored_right_arm_tracks(left, merged)
	_copy_animation_tracks(right, merged, ["Shoulder_R", "Elbow_R", "Hand_R"])
	return merged

func _copy_mirrored_right_arm_tracks(source: Animation, destination: Animation) -> void:
	for track_index in range(source.get_track_count()):
		var path_text := str(source.track_get_path(track_index))
		if not any([path_text.contains("Shoulder_R"), path_text.contains("Elbow_R"), path_text.contains("Hand_R")]):
			continue
		var new_track := destination.add_track(source.track_get_type(track_index))
		var mirrored_path := path_text.replace("Shoulder_R", "Shoulder_L").replace("Elbow_R", "Elbow_L").replace("Hand_R", "Hand_L")
		destination.track_set_path(new_track, NodePath(mirrored_path))
		destination.track_set_interpolation_type(new_track, source.track_get_interpolation_type(track_index))
		for key_index in range(source.track_get_key_count(track_index)):
			var value: Variant = source.track_get_key_value(track_index, key_index)
			if value is Vector3:
				value.x = -value.x
			elif value is Quaternion:
				value = Quaternion(value.x, -value.y, -value.z, value.w).normalized()
			destination.track_insert_key(new_track, source.track_get_key_time(track_index, key_index), value, source.track_get_key_transition(track_index, key_index))

func _get_animation(animation_id: String) -> Animation:
	if not _animation_player.has_animation(animation_id):
		return null
	return _animation_player.get_animation(animation_id)

func _copy_animation_tracks(source: Animation, destination: Animation, targets: Array[String]) -> void:
	for track_index in range(source.get_track_count()):
		var path_text := str(source.track_get_path(track_index))
		var matches := false
		for target in targets:
			if path_text.contains(target):
				matches = true
				break
		if not matches:
			continue
		var new_track := destination.add_track(source.track_get_type(track_index))
		destination.track_set_path(new_track, source.track_get_path(track_index))
		destination.track_set_interpolation_type(new_track, source.track_get_interpolation_type(track_index))
		for key_index in range(source.track_get_key_count(track_index)):
			destination.track_insert_key(new_track, source.track_get_key_time(track_index, key_index), source.track_get_key_value(track_index, key_index), source.track_get_key_transition(track_index, key_index))
