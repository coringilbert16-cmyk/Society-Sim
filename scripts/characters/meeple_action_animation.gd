extends Node

var meeple_articulation: Node
var action_animation_token := 0
var action_animation_active := false


func setup(articulation: Node) -> void:
	meeple_articulation = articulation


func is_active() -> bool:
	return action_animation_active


func play(action: String) -> void:
	if meeple_articulation == null or not is_instance_valid(meeple_articulation):
		return
	action_animation_token += 1
	var token := action_animation_token
	action_animation_active = true
	match action:
		"move":
			meeple_articulation.call("shoulder_forward", 0, 20.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, -20.0, 0.16)
		"change_direction":
			meeple_articulation.call("shoulder_forward", 0, -10.0, 0.12)
			meeple_articulation.call("shoulder_forward", 1, 10.0, 0.12)
		"navigate_terrain":
			meeple_articulation.call("bend_waist_forward", 15.0, 0.18)
			meeple_articulation.call("shoulder_outward", 0, 12.0, 0.18)
			meeple_articulation.call("shoulder_outward", 1, 12.0, 0.18)
		"jump":
			meeple_articulation.call("bend_waist_forward", 10.0, 0.12)
			meeple_articulation.call("shoulder_outward", 0, 35.0, 0.12)
			meeple_articulation.call("shoulder_outward", 1, 35.0, 0.12)
		"climb":
			meeple_articulation.call("bend_waist_forward", 20.0, 0.18)
			meeple_articulation.call("shoulder_forward", 0, 55.0, 0.18)
			meeple_articulation.call("shoulder_forward", 1, 25.0, 0.18)
		"pick_up":
			meeple_articulation.call("bend_waist_forward", 60.0, 0.2)
			meeple_articulation.call("shoulder_forward", 0, 45.0, 0.2)
			meeple_articulation.call("shoulder_forward", 1, 45.0, 0.2)
		"carry":
			meeple_articulation.call("bend_waist_forward", 5.0, 0.18)
			meeple_articulation.call("shoulder_forward", 0, 30.0, 0.18)
			meeple_articulation.call("shoulder_forward", 1, 30.0, 0.18)
			meeple_articulation.call("shoulder_outward", 0, 8.0, 0.18)
			meeple_articulation.call("shoulder_outward", 1, 8.0, 0.18)
		"put_down":
			meeple_articulation.call("bend_waist_forward", 60.0, 0.2)
			meeple_articulation.call("shoulder_forward", 0, 35.0, 0.2)
			meeple_articulation.call("shoulder_forward", 1, 35.0, 0.2)
		"push":
			meeple_articulation.call("bend_waist_forward", 20.0, 0.16)
			meeple_articulation.call("shoulder_forward", 0, 70.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 70.0, 0.16)
		"pull":
			meeple_articulation.call("bend_waist_backward", 8.0, 0.16)
			meeple_articulation.call("shoulder_backward", 0, 50.0, 0.16)
			meeple_articulation.call("shoulder_backward", 1, 50.0, 0.16)
		"break":
			meeple_articulation.call("bend_waist_forward", 10.0, 0.12)
			meeple_articulation.call("shoulder_outward", 1, 25.0, 0.12)
			meeple_articulation.call("shoulder_forward", 1, 65.0, 0.12)
		"gather":
			meeple_articulation.call("bend_waist_forward", 25.0, 0.18)
			meeple_articulation.call("shoulder_forward", 0, 40.0, 0.18)
			meeple_articulation.call("shoulder_forward", 1, 30.0, 0.18)
		"harvest":
			meeple_articulation.call("bend_waist_forward", 20.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 55.0, 0.16)
		"eat", "drink":
			meeple_articulation.call("bend_waist_forward", 5.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 35.0, 0.16)
			meeple_articulation.call("shoulder_outward", 1, 8.0, 0.16)
		"rest":
			meeple_articulation.call("return_to_neutral", 0.2)
		"sleep_side", "sleep_back":
			meeple_articulation.call("return_to_neutral", 0.3)
		"withstand_stress", "withstand_physical_stress":
			meeple_articulation.call("bend_waist_forward", 8.0, 0.16)
			meeple_articulation.call("shoulder_outward", 0, 30.0, 0.16)
			meeple_articulation.call("shoulder_outward", 1, 30.0, 0.16)
		"strike":
			meeple_articulation.call("bend_waist_forward", 8.0, 0.1)
			meeple_articulation.call("shoulder_forward", 1, 80.0, 0.1)
		"block":
			meeple_articulation.call("shoulder_forward", 0, 25.0, 0.16)
			meeple_articulation.call("shoulder_forward", 1, 25.0, 0.16)
			meeple_articulation.call("shoulder_outward", 0, 45.0, 0.16)
			meeple_articulation.call("shoulder_outward", 1, 45.0, 0.16)
		"struggle":
			meeple_articulation.call("shoulder_forward", 0, 45.0, 0.12)
			meeple_articulation.call("shoulder_backward", 1, 35.0, 0.12)
			meeple_articulation.call("shoulder_outward", 0, 15.0, 0.12)
			meeple_articulation.call("shoulder_outward", 1, 15.0, 0.12)
		_:
			action_animation_active = false
			return
	await get_tree().create_timer(0.38).timeout
	if token != action_animation_token or not is_instance_valid(meeple_articulation):
		return
	meeple_articulation.call("return_to_neutral", 0.2)
	await get_tree().create_timer(0.2).timeout
	if token == action_animation_token:
		action_animation_active = false

