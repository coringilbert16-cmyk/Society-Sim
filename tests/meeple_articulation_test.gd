extends Node3D
## Throw-away verification scene script. Attach to a Node3D in a scene that has a Camera3D and a
## light, then run it. Watch the meeple (and the Output panel) step through every joint.
## Adjust MEEPLE_PATH to wherever the exported GLB lives in the project.

const MEEPLE_PATH := "res://blender/Meeple/Meeple Base.glb"
const MeepleArticulationScript = preload("res://scripts/characters/meeple_articulation.gd")

var meeple: Node
var rig: Node


func _ready() -> void:
	var packed := load(MEEPLE_PATH) as PackedScene
	if packed == null:
		push_error("Could not load meeple model at %s" % MEEPLE_PATH)
		return
	meeple = packed.instantiate()
	add_child(meeple)
	rig = MeepleArticulationScript.new()
	meeple.add_child(rig)
	await get_tree().process_frame
	if not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	await _run()


func _wait(tw: Tween) -> void:
	if tw:
		await tw.finished
	await get_tree().create_timer(0.4).timeout


func _run() -> void:
	var L: int = 0
	var R: int = 1

	print("-- neutral (compare with the original model)")
	await _wait(rig.return_to_neutral(0.0))

	print("-- waist forward 100 / backward 15")
	await _wait(rig.bend_waist_forward(100.0))
	await _wait(rig.return_to_neutral())
	await _wait(rig.bend_waist_backward(15.0))
	await _wait(rig.return_to_neutral())

	print("-- waist limit check: asking for 150 fwd / 40 back")
	rig.bend_waist_forward(150.0, 0.0)
	print("   waist_deg = ", rig.waist_deg, " (expect 100)")
	rig.bend_waist_backward(40.0, 0.0)
	print("   waist_deg = ", rig.waist_deg, " (expect -15)")
	await _wait(rig.return_to_neutral())

	for side in [L, R]:
		var label := "LEFT" if side == L else "RIGHT"
		print("-- %s shoulder forward / backward / outward" % label)
		await _wait(rig.shoulder_forward(side, 90.0))
		await _wait(rig.shoulder_backward(side, 45.0))
		await _wait(rig.shoulder_outward(side, 0.0, 0.0))
		await _wait(rig.return_to_neutral())
		await _wait(rig.shoulder_outward(side, 90.0))
		await _wait(rig.return_to_neutral())

	print("-- independent arms + waist together")
	rig.shoulder_forward(L, 80.0)
	rig.shoulder_outward(R, 70.0)
	await _wait(rig.bend_waist_forward(45.0))
	await _wait(rig.return_to_neutral())
	print("-- done")
