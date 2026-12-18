extends SceneTree

class TestWorld:
	extends Node

	func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
		var pickup := Node3D.new()
		pickup.set_meta("resource_material_id", material_id)
		pickup.set_meta("object_type_id", "material_" + material_id)
		pickup.set_meta("discovery_instance_id", "test_resource_" + material_id + "_" + str(get_child_count()))
		pickup.set_meta("observation_data", {"visible_form": "A loose piece"})
		pickup.add_to_group("perceivable")
		pickup.position = at
		add_child(pickup)
		return pickup


var failures: Array[String] = []


func _initialize() -> void:
	_run_tests()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)


func _run_tests() -> void:
	var physical_traits := TraitCatalog.get_trait_ids("physical")
	var perception_traits := TraitCatalog.get_trait_ids("perception")
	_check(physical_traits.has("strength") and physical_traits.has("endurance") and physical_traits.has("agility") and physical_traits.has("constitution") and physical_traits.has("speed"), "Strength, Endurance, Agility, Constitution, and Speed are physical traits")
	_check(not physical_traits.has("sight") and not physical_traits.has("hearing") and not physical_traits.has("smell"), "sensory traits are not classified as physical")
	_check(perception_traits.has("sight") and perception_traits.has("hearing") and perception_traits.has("smell"), "Sight, Hearing, and Smell belong to Perception")

	var strength_profile := CharacterProfile.new()
	strength_profile.innate_traits["strength"] = 4.5
	_check(is_equal_approx(strength_profile.get_strength(), 4.5), "character profile exposes its baseline Strength")
	var default_strength_profile := CharacterProfile.new()
	_check(is_equal_approx(default_strength_profile.get_strength(), 2.0), "Strength accessor preserves the existing prototype fallback")

	var endurance_profile := CharacterProfile.new()
	endurance_profile.innate_traits["endurance"] = 4.5
	_check(is_equal_approx(endurance_profile.get_endurance(), 4.5), "character profile exposes baseline Endurance")
	var default_endurance_profile := CharacterProfile.new()
	_check(is_equal_approx(default_endurance_profile.get_endurance(), 2.0), "Endurance accessor preserves the prototype fallback")

	var agility_profile := CharacterProfile.new()
	agility_profile.innate_traits["agility"] = 4.5
	_check(is_equal_approx(agility_profile.get_agility(), 4.5), "character profile exposes baseline Agility")
	var default_agility_profile := CharacterProfile.new()
	_check(is_equal_approx(default_agility_profile.get_agility(), 2.0), "Agility accessor preserves the prototype fallback")

	var speed_profile := CharacterProfile.new()
	speed_profile.innate_traits["speed"] = 4.5
	_check(is_equal_approx(speed_profile.get_speed(), 4.5), "character profile exposes baseline Speed")
	var default_speed_profile := CharacterProfile.new()
	_check(is_equal_approx(default_speed_profile.get_speed(), 2.0), "Speed accessor preserves the existing prototype fallback")

	var constitution_profile := CharacterProfile.new()
	constitution_profile.innate_traits["constitution"] = 4.5
	_check(is_equal_approx(constitution_profile.get_constitution(), 4.5), "character profile exposes baseline Constitution")
	var default_constitution_profile := CharacterProfile.new()
	_check(is_equal_approx(default_constitution_profile.get_constitution(), 2.0), "Constitution accessor preserves the existing prototype fallback")

	var world := TestWorld.new()
	root.add_child(world)
	var registry := WorldKnowledge.new()
	world.add_child(registry)

	var first := CharacterProfile.new()
	first.character_id = "meeple_a"
	var second := CharacterProfile.new()
	second.character_id = "meeple_b"

	var tree_a := Node3D.new()
	tree_a.set_meta("object_type_id", "tree")
	tree_a.set_meta("discovery_instance_id", "tree_a")
	tree_a.set_meta("observation_data", {"visible_form": "A tree"})
	world.add_child(tree_a)
	var first_discovery := registry.observe_object(first, tree_a)
	var universal_name := str(registry.object_types["tree"]["universal_name"])
	var tree_b := Node3D.new()
	tree_b.set_meta("object_type_id", "tree")
	tree_b.set_meta("discovery_instance_id", "tree_b")
	tree_b.set_meta("observation_data", {"visible_form": "Another tree"})
	world.add_child(tree_b)
	var second_discovery := registry.observe_object(second, tree_b)
	_check(bool(first_discovery["new_type"]), "first tree observation creates the species type")
	_check(not bool(second_discovery["new_type"]), "another tree instance does not create a new type")
	_check(str(second_discovery["known_name"]).is_empty(), "later observer does not automatically learn the universal name")
	_check(str(registry.object_types["tree"]["universal_name"]) == universal_name, "tree species keeps one universal name")

	var bush := Node3D.new()
	bush.set_meta("object_type_id", "berry_bush")
	bush.set_meta("discovery_instance_id", "bush_1")
	bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
	bush.set_meta("observation_data", {"visible_form": "A berry bush"})
	world.add_child(bush)
	registry.observe_object(first, bush)
	var berry := Node3D.new()
	berry.set_meta("object_type_id", "berry")
	berry.set_meta("discovery_instance_id", "berry_1")
	berry.set_meta("resource_material_id", "berries")
	berry.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	bush.add_child(berry)
	registry.observe_object(first, berry)
	var broke_bush := registry.attempt_break(first, bush)
	_check(broke_bush, "berry bush can be broken")
	_check(bush.is_queued_for_deletion(), "broken bush is removed")
	_check(not first.knowledge.has("material_plant_fiber"), "released material is not automatically understood")
	_check(int(first.inventory.get("plant_fiber", 0)) == 0, "breaking does not directly add inventory")
	var fiber_pickups := 0
	var stick_pickups := 0
	var released_berry: Node3D
	for child in world.get_children():
		if child is Node3D and child.has_meta("resource_material_id"):
			match str(child.get_meta("resource_material_id")):
				"plant_fiber": fiber_pickups += 1
				"sticks": stick_pickups += 1
				"berries": released_berry = child
	_check(fiber_pickups == 2 and stick_pickups == 3, "bush releases all configured fiber and stick pieces")
	_check(is_instance_valid(released_berry) and released_berry.get_parent() == world, "existing berries are released as world objects")

	var first_pickup: Node3D
	for child in world.get_children():
		if child is Node3D and str(child.get_meta("resource_material_id", "")) == "plant_fiber":
			first_pickup = child
			break
	var second_fiber := world.spawn_resource_pickup("plant_fiber", first_pickup.position + Vector3(0.2, 0.0, 0.2))
	var collected := registry.attempt_pickup(first, first_pickup, 2)
	_check(collected == 2, "stronger pickup batch collects two actual nearby pieces")
	_check(int(first.inventory.get("plant_fiber", 0)) == 2, "only collected pieces enter inventory")

	var tree := Node3D.new()
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", "tree_c")
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	world.add_child(tree)
	var weak_attempt := registry.attempt_break(first, tree, 1.0)
	_check(not weak_attempt and str(tree.get_meta("break_stage")) == "standing_tree", "insufficient strength cannot knock down a tree")
	var knockdown := registry.attempt_break(first, tree, 2.0)
	_check(knockdown and str(tree.get_meta("break_stage")) == "fallen_tree", "sufficient strength knocks down a tree without breaking it apart")
	var fell_break := registry.attempt_break(first, tree, 2.0)
	_check(fell_break and tree.is_queued_for_deletion(), "fallen tree can be broken separately")
	var wood_count := 0
	for child in world.get_children():
		if child is Node3D and str(child.get_meta("resource_material_id", "")) == "wood":
			wood_count += 1
	_check(wood_count == 3, "fallen tree releases its wood pieces")

	var food := Node3D.new()
	food.set_meta("object_type_id", "food_test")
	food.set_meta("discovery_instance_id", "food_1")
	food.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
	world.add_child(food)
	registry.observe_object(first, food)
	var state := CharacterState.new()
	state.hunger = 40.0
	var ate := registry.attempt_eat(first, state, food)
	_check(ate and food.is_queued_for_deletion(), "food can be eaten")
	_check(is_equal_approx(state.hunger, 25.0), "eating applies the nutrition effect")
	_check(first.knowledge["food_test"]["evidence"].size() == 1, "eating records individual evidence")

	world.free()
	if failures.is_empty():
		print("HEADLESS TESTS PASSED")
		quit(0)
	else:
		push_error("%d headless test(s) failed" % failures.size())
		quit(1)
