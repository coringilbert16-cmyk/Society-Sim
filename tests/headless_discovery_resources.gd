extends SceneTree

class TestWorld:
	extends Node3D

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
	var anatomy_state := CharacterState.new()
	_check(anatomy_state.body_parts.size() == 18, "each individual receives all 18 shared basic body parts")
	_check(anatomy_state.get_body_part("left_hand") != null and anatomy_state.get_body_part("right_hand") != null, "left and right limbs are represented separately")
	_check(anatomy_state.get_body_part("left_knee") == null, "joints are not tracked as body parts")
	_check(anatomy_state.get_body_part("heart") == null, "internal organs are not included in the starting anatomy")
	var left_hand = anatomy_state.get_body_part("left_hand")
	_check(is_equal_approx(left_hand.integrity, 1.0) and is_equal_approx(left_hand.efficiency, 1.0), "new body parts start at the unimpeded reference state")
	var condition_state := CharacterState.new()
	var fall_condition := HealthConditionState.new()
	fall_condition.condition_id = "fall_injury"
	fall_condition.severity = 50.0
	fall_condition.efficiency_impact = 0.4
	fall_condition.progression_rate = 0.0
	fall_condition.affected_body_parts = ["left_thigh", "left_lower_leg", "left_foot", "right_thigh", "right_lower_leg", "right_foot"]
	_check(condition_state.add_health_condition(fall_condition), "a context-specific condition can affect the body parts identified by its source")
	_check(condition_state.get_body_part("left_foot").conditions.has(fall_condition) and condition_state.get_body_part("right_foot").conditions.has(fall_condition), "one condition instance can be shared by multiple affected body parts")
	_check(condition_state.get_body_part("left_hand").conditions.is_empty(), "a fall condition does not automatically affect unrelated body parts")
	_check(is_equal_approx(condition_state.get_body_part("left_foot").get_effective_efficiency(), 0.8), "condition severity and impact reduce affected body-part efficiency")
	var second_part_condition := HealthConditionState.new()
	second_part_condition.condition_id = "swelling"
	second_part_condition.severity = 50.0
	second_part_condition.efficiency_impact = 0.2
	second_part_condition.affected_body_parts = ["left_foot"]
	_check(condition_state.add_health_condition(second_part_condition), "multiple conditions can affect the same body part")
	_check(is_equal_approx(condition_state.get_body_part("left_foot").get_effective_efficiency(), 0.72), "multiple condition effects combine multiplicatively")
	_check(condition_state.remove_health_condition(2), "a multi-part condition can be removed from the individual")
	_check(condition_state.get_body_part("left_foot").conditions.has(second_part_condition) and condition_state.get_body_part("right_foot").conditions.is_empty(), "removing one condition preserves other conditions on the same part")
	_check(condition_state.remove_health_condition(2), "the remaining body-part condition can be removed")
	_check(condition_state.get_body_part("left_foot").conditions.is_empty(), "removing all conditions clears the body-part references")
	var systemic_condition := HealthConditionState.new()
	systemic_condition.condition_id = "systemic_illness"
	systemic_condition.is_systemic = true
	_check(condition_state.add_health_condition(systemic_condition), "systemic conditions can exist without a localized body part")
	_check(condition_state.health_conditions.size() == 3 and condition_state.get_body_part("left_foot").conditions.is_empty(), "systemic conditions are tracked at individual level")
	_check(not condition_state.add_health_condition(HealthConditionState.new()), "a condition without a location must be explicitly systemic")
	_check(condition_state.remove_health_condition(2), "systemic conditions can be removed")
	var invalid_condition := HealthConditionState.new()
	invalid_condition.affected_body_parts = ["unknown_part"]
	_check(not condition_state.add_health_condition(invalid_condition), "conditions cannot reference undefined anatomy")
	left_hand.set_integrity(-0.5)
	left_hand.set_efficiency(1.5)
	_check(is_equal_approx(left_hand.integrity, 0.0) and is_equal_approx(left_hand.efficiency, 1.0), "integrity and efficiency remain within their normalized bounds")
	var second_anatomy_state := CharacterState.new()
	second_anatomy_state.get_body_part("left_hand").set_integrity(0.4)
	_check(is_equal_approx(anatomy_state.get_body_part("left_hand").integrity, 0.0), "body-part condition state is independent between individuals")
	_check(is_equal_approx(anatomy_state.get_health_summary(), 100.0), "health summary is not a life/death qualifier and remains separate from anatomy until aggregation is defined")


	_check(anatomy_state.health_conditions.size() == 2, "fatigue and exposure are initialized as systemic health conditions")
	_check(anatomy_state.health_conditions[0].condition_id == "fatigue" and anatomy_state.health_conditions[0].is_systemic, "fatigue is represented as a systemic health condition")
	_check(anatomy_state.health_conditions[1].condition_id == "exposure" and anatomy_state.health_conditions[1].is_systemic, "exposure is represented as a systemic health condition")
	anatomy_state.fatigue = 40.0
	_check(is_equal_approx(anatomy_state.fatigue, 40.0), "fatigue compatibility property reads and writes its health condition severity")
	anatomy_state.exposure = 25.0
	_check(is_equal_approx(anatomy_state.exposure, 25.0), "exposure compatibility property reads and writes its health condition severity")
	var low_capacity_profile := CharacterProfile.new()
	_check(low_capacity_profile.set_innate_traits({"strength": 20, "endurance": 50}), "low-capacity profile accepts physical traits")
	var high_capacity_profile := CharacterProfile.new()
	_check(high_capacity_profile.set_innate_traits({"strength": 80, "endurance": 100}), "high-capacity profile accepts physical traits")
	anatomy_state.fatigue = 0.0
	var low_exertion := anatomy_state.apply_physical_exertion({"strength": 10.0}, 10.0, low_capacity_profile)
	_check(is_equal_approx(low_exertion, 0.5) and is_equal_approx(anatomy_state.fatigue, 5.0), "Endurance 50 leaves exertion-generated fatigue unchanged")
	anatomy_state.fatigue = 0.0
	var high_exertion := anatomy_state.apply_physical_exertion({"strength": 10.0}, 10.0, high_capacity_profile)
	_check(is_equal_approx(high_exertion, 0.125) and is_equal_approx(anatomy_state.fatigue, 0.625), "higher Strength lowers relative exertion and Endurance 100 halves the resulting fatigue")
	_check(is_equal_approx(low_capacity_profile.get_endurance_fatigue_multiplier(), 1.0), "Endurance 50 produces the neutral fatigue multiplier")
	var endurance_zero := CharacterProfile.new()
	endurance_zero.set_innate_traits({"endurance": 0})
	var endurance_twenty_five := CharacterProfile.new()
	endurance_twenty_five.set_innate_traits({"endurance": 25})
	var endurance_seventy_five := CharacterProfile.new()
	endurance_seventy_five.set_innate_traits({"endurance": 75})
	_check(is_equal_approx(endurance_zero.get_endurance_fatigue_multiplier(), 2.0), "Endurance 0 doubles exertion-generated fatigue")
	_check(is_equal_approx(endurance_twenty_five.get_endurance_fatigue_multiplier(), sqrt(2.0)), "Endurance 25 applies the inverse-curve multiplier")
	_check(is_equal_approx(endurance_seventy_five.get_endurance_fatigue_multiplier(), 1.0 / sqrt(2.0)), "Endurance 75 applies the inverse-curve multiplier")
	_check(is_equal_approx(high_capacity_profile.get_endurance_fatigue_multiplier(), 0.5), "Endurance 100 halves exertion-generated fatigue")
	anatomy_state.fatigue = 0.0
	var strength_only_exertion := anatomy_state.apply_physical_exertion({"strength": 10.0}, 10.0, low_capacity_profile)
	_check(is_equal_approx(strength_only_exertion, 0.5) and is_equal_approx(anatomy_state.fatigue, 5.0), "single-trait actions use demand relative to that individual's capability")
	anatomy_state.fatigue = 0.0
	var over_capacity_exertion := anatomy_state.apply_physical_exertion({"strength": 30.0}, 2.0, low_capacity_profile)
	_check(over_capacity_exertion > 1.0 and anatomy_state.fatigue > 2.0, "demand exceeding capability remains above full exertion rather than being silently capped")
	anatomy_state.fatigue = 0.0
	_check(is_equal_approx(anatomy_state.apply_physical_exertion({"unknown_trait": 10.0}, 10.0, low_capacity_profile), 0.0) and is_equal_approx(anatomy_state.fatigue, 0.0), "unknown trait demands do not generate fatigue")
	_check(is_equal_approx(anatomy_state.apply_physical_exertion({"strength": 10.0}, 0.0, low_capacity_profile), 0.0), "zero-duration actions do not generate fatigue")
	anatomy_state.fatigue = 20.0
	anatomy_state.recover_fatigue(2.0, 3.0, 4.0)
	_check(is_equal_approx(anatomy_state.fatigue, 11.0), "rest, food, and water each reduce fatigue independently of exertion")
	anatomy_state.fatigue = 98.0
	anatomy_state.recover_fatigue(10.0)
	_check(is_equal_approx(anatomy_state.fatigue, 88.0), "rest reduces accumulated fatigue")
	anatomy_state.recover_fatigue(200.0)
	_check(is_equal_approx(anatomy_state.fatigue, 0.0), "fatigue recovery is clamped at zero")
	anatomy_state.fatigue = 0.0
	var progressing_condition := HealthConditionState.new()
	progressing_condition.condition_id = "test_progression"
	progressing_condition.is_systemic = true
	progressing_condition.severity = 20.0
	progressing_condition.progression_rate = 2.0
	_check(anatomy_state.add_health_condition(progressing_condition), "systemic conditions can be added with a progression rate")
	anatomy_state.advance_time(5.0)
	_check(is_equal_approx(progressing_condition.severity, 30.0), "condition progression advances severity per second")
	progressing_condition.progression_rate = -1.0
	anatomy_state.advance_time(5.0)
	_check(is_equal_approx(progressing_condition.severity, 25.0), "negative condition progression improves severity")
	progressing_condition.severity = 98.0
	progressing_condition.progression_rate = 2.0
	anatomy_state.advance_time(5.0)
	_check(is_equal_approx(progressing_condition.severity, 100.0), "condition severity is capped at 100")
	progressing_condition.set_severity(-5.0)
	_check(is_equal_approx(progressing_condition.severity, 0.0), "condition severity is bounded at zero")


	var physical_traits := TraitCatalog.get_trait_ids("physical")
	var perception_traits := TraitCatalog.get_trait_ids("perception")
	_check(physical_traits.has("strength") and physical_traits.has("endurance") and physical_traits.has("agility") and physical_traits.has("constitution") and physical_traits.has("speed"), "Strength, Endurance, Agility, Constitution, and Speed are physical traits")
	_check(not physical_traits.has("sight") and not physical_traits.has("hearing") and not physical_traits.has("smell"), "sensory traits are not classified as physical")
	_check(perception_traits.has("sight") and perception_traits.has("hearing") and perception_traits.has("smell"), "Sight, Hearing, and Smell belong to Perception")

	var baseline_profile := CharacterProfile.new()
	_check(baseline_profile.get_strength() == 50 and baseline_profile.get_endurance() == 50 and baseline_profile.get_agility() == 50 and baseline_profile.get_constitution() == 50, "unassigned general physical traits use the neutral midpoint")
	_check(is_equal_approx(baseline_profile.get_speed(), 1.4), "unassigned Speed uses the ordinary walking reference pace")

	var assigned_profile := CharacterProfile.new()
	_check(assigned_profile.set_innate_traits({"strength": 83, "endurance": 61, "agility": 42, "constitution": 95, "speed": 5.2}), "individual physical trait values pass validation")
	_check(assigned_profile.get_strength() == 83 and assigned_profile.get_endurance() == 61 and assigned_profile.get_agility() == 42 and assigned_profile.get_constitution() == 95, "profile retains its individual integer physical values")
	_check(is_equal_approx(assigned_profile.get_speed(), 5.2), "profile retains Speed as metres per second")

	var other_profile := CharacterProfile.new()
	_check(other_profile.set_innate_traits({"strength": 17, "speed": 1.0}), "a second individual can receive different partial trait values")
	_check(other_profile.get_strength() == 17 and assigned_profile.get_strength() == 83, "individual trait values remain separate between profiles")
	_check(not other_profile.set_innate_traits({"strength": 17.5}), "decimal values are rejected for 0–100 physical ratings")
	_check(not other_profile.set_innate_traits({"agility": 101}), "general physical ratings above 100 are rejected")
	_check(not other_profile.set_innate_traits({"constitution": -1}), "general physical ratings below zero are rejected")
	_check(not other_profile.set_innate_traits({"speed": 12.5}), "Speed above the human reference ceiling is rejected")
	_check(not other_profile.set_innate_traits({"speed": -0.1}), "negative Speed is rejected")

	var faster_meeple := Node3D.new()
	faster_meeple.set_script(load("res://scripts/villager.gd"))
	root.add_child(faster_meeple)
	faster_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 100, {"speed": 4.0, "strength": 75})
	_check(is_equal_approx(float(faster_meeple.get("walk_speed")), 4.0), "meeple movement ceiling uses its assigned Speed in metres per second")
	_check(is_equal_approx(float(faster_meeple.call("_get_physical_strength")), 3.0), "Strength ratings convert to the existing physical force scale")
	faster_meeple.queue_free()

	var strength_profile := CharacterProfile.new()
	_check(strength_profile.set_innate_traits({"strength": 75}), "Strength can be assigned independently")
	_check(strength_profile.get_strength() == 75, "character profile exposes baseline Strength as an integer")
	var endurance_profile := CharacterProfile.new()
	_check(endurance_profile.set_innate_traits({"endurance": 65}), "Endurance can be assigned independently")
	_check(endurance_profile.get_endurance() == 65, "character profile exposes baseline Endurance as an integer")
	var agility_profile := CharacterProfile.new()
	_check(agility_profile.set_innate_traits({"agility": 55}), "Agility can be assigned independently")
	_check(agility_profile.get_agility() == 55, "character profile exposes baseline Agility as an integer")
	var speed_profile := CharacterProfile.new()
	_check(speed_profile.set_innate_traits({"speed": 3.6}), "Speed can be assigned independently")
	_check(is_equal_approx(speed_profile.get_speed(), 3.6), "character profile exposes baseline Speed in metres per second")
	var constitution_profile := CharacterProfile.new()
	_check(constitution_profile.set_innate_traits({"constitution": 45}), "Constitution can be assigned independently")
	_check(constitution_profile.get_constitution() == 45, "character profile exposes baseline Constitution as an integer")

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
	food.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0, "fatigue_recovery": 5.0})
	world.add_child(food)
	registry.observe_object(first, food)
	var state := CharacterState.new()
	state.hunger = 40.0
	state.fatigue = 10.0
	var ate := registry.attempt_eat(first, state, food)
	_check(ate and food.is_queued_for_deletion(), "food can be eaten")
	_check(is_equal_approx(state.hunger, 25.0), "eating applies the nutrition effect")
	_check(is_equal_approx(state.fatigue, 5.0), "food applies its configured fatigue recovery")
	_check(first.knowledge["food_test"]["evidence"].size() == 1, "eating records individual evidence")

	world.free()
	if failures.is_empty():
		print("HEADLESS TESTS PASSED")
		quit(0)
	else:
		push_error("%d headless test(s) failed" % failures.size())
		quit(1)
