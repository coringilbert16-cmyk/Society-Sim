extends SceneTree

class FakeEnvironmentDataCache:
	extends RefCounted

	func get_persistent_records_for_cell(_cell: Vector2i) -> Array[Dictionary]:
		return []


class BreakTestWorld:
	extends Node3D
	var spawned_by_material: Dictionary = {}

	func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
		var pickup := Node3D.new()
		pickup.position = at
		pickup.set_meta("resource_material_id", material_id)
		add_child(pickup)
		spawned_by_material[material_id] = int(spawned_by_material.get(material_id, 0)) + 1
		return pickup

	func remove_world_object(_object: Node3D) -> void:
		pass


const WorldKnowledgeScript = preload("res://scripts/characters/world_knowledge.gd")
const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const ResourcePickupScript = preload("res://scripts/resource_pickup.gd")
const LifecycleScript = preload("res://scripts/world_environment_lifecycle.gd")
const PerceptionIndexScript = preload("res://scripts/world_perception_index.gd")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)


func _flat_height(_x: float, _z: float) -> float:
	return 0.0


func _noop_terrain_state(_cell: Vector2i, _remembered: bool) -> void:
	pass


func _noop_clear_vision_references() -> void:
	pass


func _load_bush() -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file("res://blender/berry_bush.glb", state)
	if error != OK:
		push_error("Could not parse berry_bush.glb: %d" % error)
		return null
	var scene := document.generate_scene(state) as Node3D
	if scene == null:
		push_error("Berry bush GLB did not generate a Node3D root.")
		return null
	scene.set_script(load("res://scripts/berry_bush.gd"))
	scene.set("regrow_seconds", 0.0)
	scene.set_meta("discovery_instance_id", "test_berry_bush")
	return scene


func _run_tests() -> void:
	var generation = load("res://scripts/world_generation.gd")
	var generated_bush_records: Array[Dictionary] = []
	var generated_bush_count := 0
	var bushes_inside_clearing := 0
	var first_bush_cell := Vector2i.ZERO
	for q in range(-140, 141):
		for r in range(-30, 31):
			var cell := Vector2i(q, r)
			var center: Vector2 = load("res://scripts/world_hex_grid.gd").cell_center(cell)
			var records: Array[Dictionary] = generation.generate_berry_bush_records_for_hex(
				481516, cell, Callable(self, "_flat_height")
			)
			if center.length() <= generation.STARTING_CLEARING_RADIUS_METRES and not records.is_empty():
				bushes_inside_clearing += records.size()
			if not records.is_empty():
				generated_bush_count += records.size()
				if generated_bush_records.is_empty():
					first_bush_cell = cell
					generated_bush_records = records
	_check(generated_bush_count > 10, "procedural berry placement grows beyond the former ten-bush starting population")
	_check(generated_bush_count < 1000, "berry bushes remain sparse across the sampled world")
	_check(bushes_inside_clearing == 0, "the starting clearing contains no berry bushes")
	var repeated_bush_records: Array[Dictionary] = generation.generate_berry_bush_records_for_hex(
		481516, first_bush_cell, Callable(self, "_flat_height")
	)
	_check(
		generated_bush_records.size() == repeated_bush_records.size()
		and generated_bush_records[0]["id"] == repeated_bush_records[0]["id"]
		and generated_bush_records[0]["position"] == repeated_bush_records[0]["position"],
		"berry bush placement is deterministic for a given world seed and hex"
	)

	var generated_any_bush := false
	for chunk in [Vector2i.ZERO, Vector2i(1, -1), Vector2i(-4, 3)]:
		var records: Array[Dictionary] = generation.generate_environment_records(
			481516, chunk, Callable(self, "_flat_height")
		)
		for record in records:
			if str(record.get("type", "")) == "berry_bush":
				generated_any_bush = true
	_check(not generated_any_bush, "berry bushes are generated on visual hex discovery, not chunk activation")

	# The world factory reuses one imported PackedScene for all discovered bushes.
	var cache_state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(cache_state_store)
	var factory = load("res://scripts/world_environment_factory.gd").new()
	factory.call("configure", cache_state_store)
	var factory_parent := Node3D.new()
	root.add_child(factory_parent)
	var factory_bushes: Array[Node3D] = []
	for index in range(12):
		var record: Dictionary = {
			"id": "factory_bush_%d" % index,
			"type": "berry_bush",
			"position": Vector3(float(index), 0.0, 0.0),
			"scale": 1.0,
			"rotation": 0.0
		}
		var created := factory.call("create_environment_object", factory_parent, record) as Node3D
		if created != null:
			factory_bushes.append(created)
	_check(factory_bushes.size() == 12, "the factory instantiates multiple procedurally discovered bushes")
	var factory_diagnostics: Dictionary = factory.call("get_diagnostics")
	_check(bool(factory_diagnostics.get("berry_bush_scene_loaded", false)), "the factory loads the berry bush scene")
	_check(int(factory_diagnostics.get("berry_bush_scene_load_count", 0)) == 1, "the factory loads the GLB exactly once for all discovered bushes")
	var factory_clusters_valid := true
	for created_bush in factory_bushes:
		if int(created_bush.call("available_count")) != 12:
			factory_clusters_valid = false
	_check(factory_clusters_valid, "all factory instances retain their twelve harvestable clusters")

	var bush := _load_bush()
	_check(bush != null, "the committed Blender berry bush GLB loads")
	if bush == null:
		quit(1)
		return
	root.add_child(bush)
	await process_frame
	_check(int(bush.call("available_count")) == 12, "the imported bush exposes all twelve named berry clusters")
	_check(int(bush.call("harvest", 3)) == 3, "harvesting removes the requested number of berry clusters")
	_check(int(bush.call("available_count")) == 9, "harvested clusters become unavailable without deleting their mesh nodes")

	var state_store: Node = load("res://scripts/world_state_store.gd").new()
	root.add_child(state_store)
	state_store.call("record_object_state", bush)
	var restored_bush := _load_bush()
	root.add_child(restored_bush)
	await process_frame
	_check(bool(state_store.call("apply_object_state", restored_bush, "test_berry_bush")), "world state accepts the bush mutation record")
	_check(int(restored_bush.call("available_count")) == 9, "world state restores harvested clusters after bush re-instantiation")

	var cluster_candidates := restored_bush.find_children("BerryCluster_*", "MeshInstance3D", true, false)
	var visible_cluster: Node3D = null
	for candidate in cluster_candidates:
		if candidate is Node3D and candidate.visible:
			visible_cluster = candidate
			break
	_check(visible_cluster != null, "restored bush retains visible clusters as interaction targets")
	if visible_cluster != null:
		_check(bool(restored_bush.call("harvest_cluster", visible_cluster)), "an individual berry cluster can be consumed through the bush controller")
		_check(int(restored_bush.call("available_count")) == 8, "individual cluster harvesting updates the available berry count")

	# The stone knife improves harvesting yield without damaging the bush.
	var knife_world := Node3D.new()
	root.add_child(knife_world)
	var knife_knowledge: Node = WorldKnowledgeScript.new()
	knife_world.add_child(knife_knowledge)
	var knife_profile: CharacterProfile = ProfileScript.new()
	knife_profile.character_id = "knife_harvest_test"
	knife_profile.inventory["stone_knife"] = 1
	var un_equipped_bush := _load_bush()
	knife_world.add_child(un_equipped_bush)
	await process_frame
	var un_equipped_harvest := int(knife_knowledge.call("attempt_harvest_plant", knife_profile, un_equipped_bush, 1))
	_check(un_equipped_harvest == 1, "a knife in inventory does not improve harvesting while unequipped")
	knife_profile.set_item_equipped("stone_knife", true)
	var knife_bush := _load_bush()
	knife_world.add_child(knife_bush)
	await process_frame
	var knife_harvested := int(knife_knowledge.call("attempt_harvest_plant", knife_profile, knife_bush, 1))
	_check(knife_harvested == 2, "an equipped stone knife doubles small-plant clusters harvested per interaction")
	_check(int(knife_profile.inventory.get("berries", 0)) == 3, "harvested berries are added to the Meeple inventory")
	_check(int(knife_bush.call("available_count")) == 10, "knife harvesting leaves the plant alive with its remaining clusters")


	# Inventory ownership alone does not grant the axe's tree-breaking bonus.
	var axe_world := Node3D.new()
	root.add_child(axe_world)
	var axe_knowledge: Node = WorldKnowledgeScript.new()
	axe_world.add_child(axe_knowledge)
	var axe_profile: CharacterProfile = ProfileScript.new()
	axe_profile.character_id = "axe_equipment_test"
	axe_profile.inventory["stone_axe"] = 1
	var test_tree := Node3D.new()
	test_tree.set_meta("object_type_id", "tree")
	test_tree.set_meta("break_stage", "standing_tree")
	test_tree.set_meta("break_resistance", 1.2)
	test_tree.set_meta("observation_data", {"visible_form": "A standing tree"})
	axe_world.add_child(test_tree)
	axe_knowledge.call("observe_object", axe_profile, test_tree)
	_check(not bool(axe_knowledge.call("attempt_break", axe_profile, test_tree, 1.0)), "a stone axe in inventory does not improve tree breaking while unequipped")
	axe_profile.set_item_equipped("stone_axe", true)
	_check(bool(axe_knowledge.call("attempt_break", axe_profile, test_tree, 1.0)), "an equipped stone axe increases tree-breaking force")


	# Breaking a bush converts all remaining visible berries into one ground pile.
	var break_world := BreakTestWorld.new()
	root.add_child(break_world)
	var knowledge: Node = WorldKnowledgeScript.new()
	break_world.add_child(knowledge)
	var break_profile: CharacterProfile = ProfileScript.new()
	break_profile.character_id = "berry_bush_break_test"
	var break_bush := _load_bush()
	break_bush.set_meta("object_type_id", "berry_bush")
	break_bush.set_meta("break_yields", {"sticks": 3, "plant_fiber": 5})
	break_world.add_child(break_bush)
	await process_frame
	knowledge.call("observe_object", break_profile, break_bush)
	_check(int(break_bush.call("harvest", 4)) == 4, "test bush has already had four berries harvested before breaking")
	_check(bool(knowledge.call("attempt_break", break_profile, break_bush, 1.0)), "a berry bush can be broken after partial harvesting")
	_check(int(break_world.spawned_by_material.get("berries", 0)) == 1, "breaking a bush creates exactly one berry pile from its eight remaining berries")
	_check(int(break_world.spawned_by_material.get("sticks", 0)) == 3 and int(break_world.spawned_by_material.get("plant_fiber", 0)) == 5, "breaking a bush still releases its normal stick and fiber yields")

	# The berries produced by that break use the authored berry pile model.
	var berry_pickup := Node3D.new()
	berry_pickup.set_script(ResourcePickupScript)
	berry_pickup.set_meta("resource_material_id", "berries")
	root.add_child(berry_pickup)
	await process_frame
	var berry_model_meshes := berry_pickup.find_children("*", "MeshInstance3D", true, false)
	_check(not berry_model_meshes.is_empty(), "a dropped berry pickup loads the authored berry_pile.glb model")

	# A created loose pickup remains instantiated and perceivable when its
	# original streamed cell is remembered/deactivated.
	var lifecycle = LifecycleScript.new()
	var lifecycle_world := Node3D.new()
	root.add_child(lifecycle_world)
	var lifecycle_perception = PerceptionIndexScript.new()
	lifecycle.call(
		"configure",
		lifecycle_world,
		FakeEnvironmentDataCache.new(),
		state_store,
		lifecycle_perception,
		{},
		481516,
		Callable(self, "_noop_terrain_state"),
		Callable(self, "_flat_height"),
		Callable(),
		Callable(),
		Callable(),
		Callable(),
		Callable(self, "_noop_clear_vision_references"),
		Callable()
	)
	lifecycle.cell_object_nodes["0,0"] = []
	var persistent_pickup := Node3D.new()
	persistent_pickup.set_meta("discovery_instance_id", "persistent_pickup_test")
	persistent_pickup.set_meta("resource_material_id", "berries")
	persistent_pickup.add_to_group("perceivable")
	persistent_pickup.add_to_group("resource_pickup")
	root.add_child(persistent_pickup)
	lifecycle.call("track_dynamic_pickup", persistent_pickup)
	lifecycle.call("remember_hex", Vector2i.ZERO)
	_check(is_instance_valid(persistent_pickup) and persistent_pickup.is_inside_tree(), "a created pickup survives deactivation of its original hex")
	_check(lifecycle_perception.call("get_objects_near", Vector3.ZERO, 2.0).has(persistent_pickup), "a persistent pickup remains available to Meeple perception after hex deactivation")

	if failures.is_empty():
		print("BERRY BUSH INTEGRATION TESTS PASSED")
		quit(0)
	else:
		push_error("%d berry bush integration test(s) failed" % failures.size())
		quit(1)
