class_name MeepleArticulation
extends Node
## Minimal articulation controller for the meeple rig (bones: Waist, Shoulder_L, Shoulder_R).
##
## Usage: add as a child of the instanced meeple scene (or set `model_root`), then call
##   bend_waist_forward(60.0) / shoulder_forward(MeepleArticulation.Side.LEFT, 90.0) / return_to_neutral()
##
## It only writes bone POSE ROTATIONS on the Skeleton3D. It never touches any node transform,
## so hopping / positioning code is unaffected. "Left/right" are the meeple's own sides.
##
## Sign conventions (degrees):
##   waist     : +forward (max 100), -backward (max 15)
##   shoulder  : forward  +  / backward  -   (arm swings in front of / behind the body)
##               outward  +  (arm lifts away from the body; small negative = slightly inward)
## Shoulder order of operations is "outward first, then forward/back", relative to the torso.

## Pass Side.LEFT / Side.RIGHT (or 0 / 1) as the `side` argument.
enum Side { LEFT, RIGHT }

const BONE_WAIST := &"Waist"
const BONE_SHOULDER_L := &"Shoulder_L"
const BONE_SHOULDER_R := &"Shoulder_R"

## Node that contains the imported meeple. Defaults to this node's parent.
@export var model_root: Node
## Direction the meeple faces, in SKELETON space. glTF/Godot imports of a model that faces
## -Y in Blender have the skeleton facing +Z (Vector3.BACK). Flip these if poses look mirrored.
@export var forward_axis := Vector3.BACK
@export var up_axis := Vector3.UP
@export var default_duration := 0.25

@export_group("Limits (degrees)")
@export var waist_forward_max := 100.0
@export var waist_backward_max := 15.0
@export var shoulder_forward_max := 180.0
@export var shoulder_backward_max := 60.0
@export var shoulder_outward_max := 150.0
@export var shoulder_inward_max := 10.0

# Joint angles. These are the tweened properties; setters clamp to the limits above.
var waist_deg := 0.0:
	set(v):
		waist_deg = _clamped(&"waist_deg", v)
		_dirty = true
var left_forward_deg := 0.0:
	set(v):
		left_forward_deg = _clamped(&"left_forward_deg", v)
		_dirty = true
var left_outward_deg := 0.0:
	set(v):
		left_outward_deg = _clamped(&"left_outward_deg", v)
		_dirty = true
var right_forward_deg := 0.0:
	set(v):
		right_forward_deg = _clamped(&"right_forward_deg", v)
		_dirty = true
var right_outward_deg := 0.0:
	set(v):
		right_outward_deg = _clamped(&"right_outward_deg", v)
		_dirty = true

var _skeleton: Skeleton3D
var _waist := -1
var _shoulder_l := -1
var _shoulder_r := -1
var _bend_axis := Vector3.RIGHT   # = up x forward: the meeple's left; positive angle tips "up" forward
var _dirty := true
var _tweens := {}


func _ready() -> void:
	var root := model_root if model_root else get_parent()
	_skeleton = _find_skeleton(root)
	if _skeleton == null:
		push_error("MeepleArticulation: no Skeleton3D found under %s" % root.name)
		set_process(false)
		return
	_waist = _skeleton.find_bone(BONE_WAIST)
	_shoulder_l = _skeleton.find_bone(BONE_SHOULDER_L)
	_shoulder_r = _skeleton.find_bone(BONE_SHOULDER_R)
	if _waist < 0 or _shoulder_l < 0 or _shoulder_r < 0:
		push_error("MeepleArticulation: expected bones Waist, Shoulder_L, Shoulder_R (found: %s)"
				% [_bone_names()])
		set_process(false)
		return
	_bend_axis = up_axis.cross(forward_axis).normalized()
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		_apply()


# ---------------------------------------------------------------- movement primitives
# Each returns the Tween (await tween.finished) or null when duration == 0 (applied instantly).
# Passing duration < 0 uses `default_duration`.

func bend_waist_forward(deg: float, duration := -1.0) -> Tween:
	return _go(&"waist_deg", absf(deg), duration)

func bend_waist_backward(deg: float, duration := -1.0) -> Tween:
	return _go(&"waist_deg", -absf(deg), duration)

func shoulder_forward(side: int, deg: float, duration := -1.0) -> Tween:
	return _go(_side_prop(side, "forward"), absf(deg), duration)

func shoulder_backward(side: int, deg: float, duration := -1.0) -> Tween:
	return _go(_side_prop(side, "forward"), -absf(deg), duration)

func shoulder_outward(side: int, deg: float, duration := -1.0) -> Tween:
	return _go(_side_prop(side, "outward"), deg, duration)

## Set both shoulder angles at once (forward may be negative for backward).
func set_shoulder(side: int, forward_deg: float, outward_deg: float, duration := -1.0) -> Tween:
	shoulder_outward(side, outward_deg, duration)
	return shoulder_forward(side, forward_deg, duration)

## Signed waist angle: positive forward, negative backward (clamped to the limits).
func set_waist(deg: float, duration := -1.0) -> Tween:
	return _go(&"waist_deg", deg, duration)

func return_to_neutral(duration := -1.0) -> Tween:
	var last: Tween = null
	for prop in [&"waist_deg", &"left_forward_deg", &"left_outward_deg",
			&"right_forward_deg", &"right_outward_deg"]:
		last = _go(prop, 0.0, duration)
	return last


# ---------------------------------------------------------------- internals

func _go(prop: StringName, target: float, duration: float) -> Tween:
	target = _clamped(prop, target)
	var old: Tween = _tweens.get(prop)
	if old and old.is_valid():
		old.kill()
	var d := default_duration if duration < 0.0 else duration
	if d <= 0.0:
		set(prop, target)
		return null
	var tw := create_tween()
	tw.tween_property(self, NodePath(prop), target, d) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tweens[prop] = tw
	return tw


func _side_prop(side: int, kind: String) -> StringName:
	return StringName(("left_" if side == Side.LEFT else "right_") + kind + "_deg")


func _range(prop: StringName) -> Vector2:
	match prop:
		&"waist_deg":
			return Vector2(-waist_backward_max, waist_forward_max)
		&"left_forward_deg", &"right_forward_deg":
			return Vector2(-shoulder_backward_max, shoulder_forward_max)
		_:
			return Vector2(-shoulder_inward_max, shoulder_outward_max)


func _clamped(prop: StringName, v: float) -> float:
	var r := _range(prop)
	return clampf(v, r.x, r.y)


func _apply() -> void:
	_set_bone_rotation(_waist, Basis(_bend_axis, deg_to_rad(waist_deg)))
	_set_bone_rotation(_shoulder_l, _shoulder_basis(1.0, left_forward_deg, left_outward_deg))
	_set_bone_rotation(_shoulder_r, _shoulder_basis(-1.0, right_forward_deg, right_outward_deg))


## Rotation of a hanging arm, in skeleton space (before the torso's own motion).
## Outward = swing toward the meeple's side (about the forward axis); forward = swing about the
## left/right axis. Outward is applied first, then forward/back.
func _shoulder_basis(side_sign: float, forward_deg: float, outward_deg: float) -> Basis:
	var outward := Basis(forward_axis.normalized(), side_sign * deg_to_rad(outward_deg))
	var forward := Basis(_bend_axis, -deg_to_rad(forward_deg))
	return forward * outward


## Applies a skeleton-space rotation `q` about the bone's own pivot, whatever the bone's
## rest orientation (bone roll) happens to be after the glTF import.
func _set_bone_rotation(bone: int, q: Basis) -> void:
	var parent := _skeleton.get_bone_parent(bone)
	var p := Basis.IDENTITY
	if parent >= 0:
		p = _skeleton.get_bone_global_rest(parent).basis.orthonormalized()
	var r := _skeleton.get_bone_rest(bone).basis.orthonormalized()
	var pose := r.inverse() * (p.inverse() * q * p) * r
	_skeleton.set_bone_pose_rotation(bone, pose.get_rotation_quaternion())


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found:
			return found
	return null


func _bone_names() -> PackedStringArray:
	var names := PackedStringArray()
	for i in _skeleton.get_bone_count():
		names.append(_skeleton.get_bone_name(i))
	return names
