extends SceneTree

var failures := 0


func _initialize() -> void:
	var vision_script: GDScript = load("res://scripts/characters/vision.gd") as GDScript
	if vision_script == null or not vision_script.can_instantiate():
		printerr("VISION TESTS ABORTED: vision.gd failed to compile")
		quit(1)
		return
	call_deferred("_run_tests", vision_script)


func _run_tests(vision_script: GDScript) -> void:
	var observer := Node3D.new()
	observer.name = "TestVillager"
	root.add_child(observer)

	var vision := vision_script.new() as Node3D
	vision.name = "Vision"
	vision.vision_range = 10.0
	vision.vision_angle_degrees = 110.0
	observer.add_child(vision)

	var in_front := _make_target("Berry", Vector3(0.0, 0.0, -5.0))
	var outside_angle := _make_target("Tree", Vector3(8.0, 0.0, -2.0))
	var behind := _make_target("Rock", Vector3(0.0, 0.0, 5.0))
	var out_of_range := _make_target("Bush", Vector3(0.0, 0.0, -12.0))

	_expect(vision.can_see(in_front), "Detects an object in front within range")
	_expect(not vision.can_see(outside_angle), "Excludes an object outside the vision angle")
	_expect(not vision.can_see(behind), "Excludes an object behind the villager")
	_expect(not vision.can_see(out_of_range), "Excludes an object beyond vision range")
	_expect(not vision.can_see(observer), "Does not detect its own villager")

	vision._update_visible_objects()
	_expect(vision.get_visible_objects().has(in_front), "Visible-object scan includes the object in front")
	_expect(not vision.get_visible_objects().has(outside_angle), "Visible-object scan excludes objects outside the cone")

	vision.rotation.y = PI / 2.0
	var after_turn := _make_target("TurnTarget", Vector3(-5.0, 0.0, 0.0))
	_expect(vision.can_see(after_turn), "Turning changes the direction of vision")
	_expect(not vision.can_see(in_front), "Turning removes the previous forward object from view")

	vision._update_visible_objects()
	_expect(vision.get_visible_objects().has(after_turn), "Updated scan detects objects in the new facing direction")
	_expect(not vision.get_visible_objects().has(in_front), "Updated scan removes objects no longer in view")

	if failures == 0:
		print("VISION TESTS PASSED")
		quit(0)
	else:
		printerr("VISION TESTS FAILED: ", failures, " failure(s)")
		quit(1)


func _make_target(target_name: String, target_position: Vector3) -> Node3D:
	var target := Node3D.new()
	target.name = target_name
	target.position = target_position
	target.add_to_group("perceivable")
	root.add_child(target)
	return target


func _expect(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		printerr("FAIL: ", description)
