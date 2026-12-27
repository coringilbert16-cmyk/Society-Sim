extends SceneTree

const FactoryScript = preload("res://scripts/crafting/crafting_item_visual_factory.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var failures: Array[String] = []
	var factory: CraftingItemVisualFactory = FactoryScript.new()
	var models := {
		"stone_hammer": "res://blender/stone_hammer.glb",
		"stone_axe": "res://blender/stone_axe.glb",
		"stone_spear": "res://blender/stone_spear.glb",
		"rope": "res://blender/rope_bundle.glb",
		"stone_knife": "res://blender/stone_cleaver.glb",
		"torch": "res://blender/torch.glb",
		"woven_basket": "res://blender/woven_basket.glb",
		"sleeping_pad": "res://blender/sleeping_pad.glb",
		"lean_to": "res://blender/lean_to_shelter.glb"
	}
	for item_id in models:
		var configuration := {"model_path": models[item_id]}
		if item_id == "torch":
			configuration["play_animation"] = true
			configuration["loop_animation"] = true
		var result: Dictionary = factory.create_visual(configuration)
		if not bool(result.get("success", false)):
			print("MODEL LOAD ERROR [%s]: %s" % [item_id, str(result.get("error", "unknown error"))])
		_check(bool(result.get("success", false)), "%s GLB loads and creates a renderable item visual" % item_id, failures)
		if not bool(result.get("success", false)):
			continue
		var visual := result.get("visual") as Node3D
		root.add_child(visual)
		_check(int(result.get("mesh_count", 0)) > 0, "%s model contains visible mesh geometry" % item_id, failures)
		if item_id == "torch":
			var animation_player := result.get("animation_player") as AnimationPlayer
			_check(animation_player != null, "Torch visual exposes its embedded AnimationPlayer", failures)
			_check(not str(result.get("animation_name", "")).is_empty(), "Torch visual selects an embedded animation clip", failures)
			_check(animation_player != null and animation_player.is_playing(), "Torch embedded animation starts automatically", failures)
			if animation_player != null and animation_player.current_animation != "":
				var animation := animation_player.get_animation(animation_player.current_animation)
				_check(animation.loop_mode == Animation.LOOP_LINEAR, "Torch animation is configured to loop", failures)
		visual.queue_free()
	await process_frame
	if failures.is_empty():
		print("CRAFTED ITEM VISUAL FACTORY TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafted item visual test(s) failed." % failures.size())
		quit(1)


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
