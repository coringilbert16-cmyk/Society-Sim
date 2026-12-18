extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_simulation")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)


func _run_simulation() -> void:
	print("SCENARIO: one hungry villager faces an undiscovered berry bush")
	var world := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(world)

	var villager := world.get_node("Villager_01") as Node3D
	# Remove every other perceivable object and individual so this is a clean,
	# previously unknown encounter rather than a continuation of world learning.
	for object in get_nodes_in_group("perceivable"):
		if object != villager:
			object.queue_free()

	var profile := villager.get("character_profile") as CharacterProfile
	var state := villager.get("character_state") as CharacterState
	var registry := world.get("world_knowledge") as WorldKnowledge
	villager.position = Vector3(0.0, world.call("get_terrain_height", 0.0, 0.0), 0.0)
	villager.rotation.y = 0.0
	villager.set("walk_speed", 0.0)
	villager.set("wander_target", villager.position + Vector3(0.0, 0.0, -2.0))
	villager.set("wander_clock", 1000.0)
	state.hunger = 80.0

	await process_frame

	var bush := Node3D.new()
	bush.set_script(load("res://scripts/berry_bush.gd"))
	bush.set("berries_remaining", 9)
	bush.name = "UndiscoveredBerryBush"
	bush.add_to_group("perceivable")
	bush.set_meta("object_type_id", "berry_bush")
	bush.set_meta("discovery_instance_id", "test_berry_bush_01")
	bush.set_meta("observation_data", {"visible_form": "A leafy shrub bearing small red fruits", "visual_hints": ["leafy", "woody"]})
	bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
	bush.set_meta("break_stage", "intact")
	bush.position = Vector3(0.0, world.call("get_terrain_height", 0.0, -1.5), -1.5)
	world.add_child(bush)
	world.call("_add_voxel_bush", bush)

	print("Initial hunger: ", state.hunger)
	print("Bush initially known: ", profile.knowledge.has("berry_bush"))
	print("Berry type initially known: ", profile.knowledge.has("berry"))

	# Let the real Villager and Vision _process loops run. Stop as soon as the
	# first berry experiment has produced evidence.
	for frame in range(180):
		await process_frame
		var berry_record: Dictionary = profile.knowledge.get("berry", {})
		var evidence: Array = berry_record.get("evidence", [])
		if not evidence.is_empty():
			break

	var berry_record: Dictionary = profile.knowledge.get("berry", {})
	var evidence: Array = berry_record.get("evidence", [])
	var outcome := ""
	if not evidence.is_empty():
		outcome = str(evidence[0].get("evidence", {}).get("outcome", ""))

	print("Observed berry-bush name: ", profile.knowledge.get("berry_bush", {}).get("known_name", "(not discovered)"))
	print("Observed berry name: ", profile.knowledge.get("berry", {}).get("known_name", "(not discovered)"))
	print("First berry experiment: ", outcome)
	print("Hunger after encounter: ", state.hunger)
	print("Bush still intact: ", is_instance_valid(bush) and not bush.is_queued_for_deletion())
	print("Berries remaining on bush: ", bush.get("berries_remaining") if is_instance_valid(bush) else 0)

	_check(profile.knowledge.has("berry_bush"), "villager notices and records the previously unknown bush type")
	_check(profile.knowledge.has("berry"), "villager notices and records the previously unknown berry type")
	_check(outcome == "nourishing", "hungry villager experiments by eating a berry and learns it is nourishing")
	_check(is_equal_approx(state.hunger, 65.0), "one berry reduces hunger from 80 to 65")
	_check(is_instance_valid(bush) and not bush.is_queued_for_deletion(), "villager leaves the bush intact rather than breaking it")
	_check(int(bush.get("berries_remaining")) == 8, "eating one berry harvests exactly one from the bush")

	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("BERRY ENCOUNTER SIMULATION PASSED")
		quit(0)
	else:
		push_error("%d simulation assertion(s) failed" % failures.size())
		quit(1)
