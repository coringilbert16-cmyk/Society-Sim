extends SceneTree

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const WorldGenerationScript = preload("res://scripts/world_generation.gd")
const WorldTerrainGeneratorScript = preload("res://scripts/world_terrain_generator.gd")
const WorldChunkManagerScript = preload("res://scripts/world_chunk_manager.gd")
const WorldStateStoreScript = preload("res://scripts/world_state_store.gd")
const WorldScript = preload("res://scripts/world.gd")
const TraitGeneratorScript = preload("res://scripts/characters/trait_generator.gd")
const TraitCatalogScript = preload("res://scripts/characters/trait_catalog.gd")

class TestWorld:
	extends Node3D

	var promoted_resources: Array[String] = []
	var world_knowledge: Node

	func promote_resource_to_dynamic(object: Node3D) -> void:
		promoted_resources.append(str(object.get_meta("discovery_instance_id", "")))

	func get_terrain_height(_x: float, _z: float) -> float:
		return 0.0

	func spawn_resource_pickup(material_id: String, at: Vector3) -> Node3D:
		var pickup := Node3D.new()
		pickup.set_meta("resource_material_id", material_id)
		pickup.set_meta("object_type_id", "material_" + material_id)
		pickup.set_meta("discovery_instance_id", "test_resource_" + material_id + "_" + str(get_child_count()))
		pickup.set_meta("observation_data", {"visible_form": "A loose piece"})
		pickup.add_to_group("perceivable")
		pickup.add_to_group("resource_pickup")
		pickup.position = at
		add_child(pickup)
		return pickup



class TestChunkWorld:
	extends Node3D

	var state_store: Node

	func get_terrain_height(_x: float, _z: float) -> float:
		return 2.0

	func create_chunk_environment_object(chunk: Node3D, record: Dictionary) -> void:
		var object_id := str(record["id"])
		var generated := Node3D.new()
		generated.name = object_id
		generated.set_meta("discovery_instance_id", object_id)
		if state_store != null and not bool(state_store.call("apply_object_state", generated, object_id)):
			generated.free()
			return
		chunk.add_child(generated)

	func restore_chunk_dynamic_objects(chunk: Node3D, coordinate: Vector2i) -> void:
		if state_store == null:
			return
		var records: Array[Dictionary] = state_store.call("get_dynamic_objects_for_chunk", coordinate)
		for record in records:
			var dynamic := Node3D.new()
			dynamic.name = str(record["id"])
			dynamic.set_meta("discovery_instance_id", str(record["id"]))
			dynamic.set_meta("resource_material_id", str(record["material_id"]))
			chunk.add_child(dynamic)

	func clear_vision_references() -> void:
		pass

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _flat_test_height(_x: float, _z: float) -> float:
	return 2.0



func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)




class ElevatedTestWorld:
	extends Node3D

	func get_terrain_height(_x: float, _z: float) -> float:
		return 1.0


func _test_physical_actions() -> void:
	const Rules = preload("res://scripts/characters/physical_action_rules.gd")
	_check(is_inf(Rules.handling_mass(Node3D.new())), "untyped generic nodes are not considered liftable")
	_check(is_equal_approx(Rules.lifting_capacity(0), 0.5) and is_equal_approx(Rules.lifting_capacity(50), 6.5) and is_equal_approx(Rules.lifting_capacity(100), 12.5), "low, neutral, and high Strength change lifting capacity")
	_check(Rules.jump_horizontal_limit(100) > Rules.jump_horizontal_limit(0), "Agility changes intentional jump reach")
	_check(Rules.climb_vertical_limit(100) > Rules.climb_vertical_limit(0), "Agility changes climbing limit")
	_check(Rules.dodge_distance(100) > Rules.dodge_distance(0), "Agility changes deliberate dodge distance")
	_check(Rules.strike_damage(100) > Rules.strike_damage(0), "Strength changes melee strike damage")
	_check(Rules.block_damage_multiplier(100) < Rules.block_damage_multiplier(0), "Endurance improves block damage reduction")
	_check(is_equal_approx(Rules.dodge_success_probability(0, 100), 0.1) and Rules.dodge_success_probability(100, 0) > 0.8, "Agility improves dodge odds while attacker Strength makes evasion harder")
	_check(is_equal_approx(Rules.pull_progress_multiplier(0, 10.0), 0.0), "zero Strength cannot move a heavy object by pulling")


	var low_endurance_state := CharacterState.new()
	var high_endurance_state := CharacterState.new()
	low_endurance_state.apply_exertion(10.0, 0)
	high_endurance_state.apply_exertion(10.0, 100)
	low_endurance_state.recover_fatigue(2.0)
	high_endurance_state.recover_fatigue(2.0)
	_check(float(low_endurance_state.fatigue) > float(high_endurance_state.fatigue), "fatigue recovery preserves the difference created by Endurance-scaled exertion")

	var low_state := CharacterState.new()
	var high_state := CharacterState.new()
	low_state.apply_location_damage("left_arm", 10.0, 0)
	high_state.apply_location_damage("left_arm", 10.0, 100)
	_check(is_equal_approx(low_state.get_body_part_condition("left_arm"), 85.0), "low Constitution increases localized body-part damage")
	_check(is_equal_approx(high_state.get_body_part_condition("left_arm"), 95.0), "high Constitution reduces localized body-part damage")
	_check(is_equal_approx(low_state.health, 85.0) and is_equal_approx(high_state.health, 95.0), "localized damage also updates the overall health summary")
	_check(is_equal_approx(low_state.get_body_part_efficiency("left_arm"), 0.85), "damaged body-part condition reduces its functional efficiency")
	_check(is_equal_approx(low_state.heal_location("left_arm", 10.0, 100), 15.0), "Constitution improves location-specific recovery")
	_check(is_equal_approx(low_state.get_body_part_condition("left_arm"), 100.0), "location recovery restores the same anatomical part")
	_check(is_equal_approx(low_state.health, 100.0), "location recovery also restores the overall health summary")
	_check(is_equal_approx(low_state.apply_location_damage("unknown", 10.0), 0.0), "invalid body locations cannot receive damage")
	low_state.apply_location_damage("left_leg", 5.0, 50)
	_check(is_equal_approx(low_state.get_body_part_condition("left_leg"), 95.0) and is_equal_approx(low_state.get_body_part_condition("left_arm"), 100.0), "damage remains localized to the selected body part")
	var limb_profile := CharacterProfile.new()
	var limb_state := CharacterState.new()
	limb_state.apply_location_damage("right_arm", 50.0, 50)
	_check(is_equal_approx(limb_state.get_body_part_efficiency("right_arm"), 0.5), "arm injury reduces arm efficiency for physical actions")


	var persistence := WorldStateStoreScript.new()
	var dynamic_id := str(persistence.call("create_dynamic_object", "wood", Vector3(2.0, 0.0, 2.0)))
	persistence.call("set_object_carried", dynamic_id, true, Vector3(2.0, 0.0, 2.0))
	_check((persistence.call("get_dynamic_objects_for_chunk", Vector2i.ZERO) as Array).is_empty(), "carried dynamic resources are excluded from chunk restoration")
	persistence.call("set_object_carried", dynamic_id, false, Vector3(2.0, 0.0, 2.0))
	_check((persistence.call("get_dynamic_objects_for_chunk", Vector2i.ZERO) as Array).size() == 1, "dropped dynamic resources return to chunk restoration")

	var moved_rock_record := {
		"id": "moved_rock_test",
		"kind": "world_object",
		"object_type_id": "rock",
		"position": Vector3(4.0, 0.0, 4.0),
		"mesh_size": Vector3.ONE,
		"break_yields": {"stone": 2}
	}
	persistence.call("promote_world_object_to_dynamic", moved_rock_record)
	_check(bool(persistence.call("is_object_removed", "moved_rock_test")), "promoted rock is suppressed at its original generated location")
	_check((persistence.call("get_dynamic_objects_for_chunk", Vector2i.ZERO) as Array).size() == 2, "promoted rock is restored as a dynamic world object at its new position")
	persistence.call("set_object_carried", "moved_rock_test", true, Vector3(4.0, 0.0, 4.0))
	_check((persistence.call("get_dynamic_objects_for_chunk", Vector2i.ZERO) as Array).size() == 1, "carried rocks are excluded from chunk restoration")
	persistence.call("set_object_carried", "moved_rock_test", false, Vector3(4.0, 0.0, 4.0))

	var static_object := Node3D.new()
	static_object.set_meta("discovery_instance_id", "carried_static_test")
	persistence.call("set_object_carried", "carried_static_test", true, Vector3.ZERO)
	_check(not bool(persistence.call("apply_object_state", static_object, "carried_static_test")), "carried static objects are not regenerated by terrain chunks")
	persistence.call("set_object_carried", "carried_static_test", false, Vector3.ZERO)
	_check(bool(persistence.call("apply_object_state", static_object, "carried_static_test")), "dropped static objects can be restored from persistent world state")
	static_object.free()
	persistence.free()


	const HexGridForHandling = preload("res://scripts/world_hex_grid.gd")
	const HexRegistryForHandling = preload("res://scripts/world_hex_registry.gd")
	var relocation_world := WorldScript.new()
	var active_registry := HexRegistryForHandling.new()
	var destination_cell := HexGridForHandling.world_to_hex(Vector3(4.0, 0.0, 0.0))
	active_registry.reconcile_active_footprints({"test_owner": [Vector2i.ZERO, destination_cell]})
	relocation_world.set("world_hex_registry", active_registry)
	var relocated_object := Node3D.new()
	root.add_child(relocated_object)
	relocated_object.global_position = Vector3.ZERO
	relocation_world.call("_track_cell_object", Vector2i.ZERO, relocated_object)
	relocated_object.global_position = Vector3(4.0, 0.0, 0.0)
	relocation_world.call("relocate_cell_object", relocated_object)
	var relocation_records: Dictionary = relocation_world.get("cell_object_nodes")
	var old_cell_id := HexGridForHandling.cell_id(Vector2i.ZERO)
	var new_cell_id := HexGridForHandling.cell_id(HexGridForHandling.world_to_hex(relocated_object.global_position))
	_check(not (relocation_records[old_cell_id] as Array).has(relocated_object) and (relocation_records[new_cell_id] as Array).has(relocated_object), "moved world objects transfer ownership to their destination hex cell")
	relocated_object.free()
	relocation_world.free()

	var test_world := TestWorld.new()
	root.add_child(test_world)
	var carrier := Node3D.new()
	carrier.set_script(load("res://scripts/villager.gd"))
	root.add_child(carrier)
	carrier.call("setup", test_world, Vector3.ZERO, 901, {"strength": 100, "endurance": 100, "agility": 100})
	var fiber := Node3D.new()
	fiber.set_meta("resource_material_id", "plant_fiber")
	fiber.set_meta("discovery_instance_id", "carry_fiber_test")
	test_world.add_child(fiber)
	_check(bool(carrier.call("attempt_lift_object", fiber)), "Meeple can lift a loose resource pickup")
	_check(fiber.get_parent() == carrier and carrier.get("carried_objects").size() == 1, "lifted resource remains a single world object attached to its carrier")
	var fatigue_before_carry := float((carrier.get("character_state") as CharacterState).fatigue)
	carrier.call("_apply_carry_exertion", 1.0)
	_check(float((carrier.get("character_state") as CharacterState).fatigue) > fatigue_before_carry, "sustained carrying accumulates Endurance-scaled fatigue")
	var loaded_speed := float(carrier.call("_get_effective_walk_speed"))
	_check(loaded_speed < float(carrier.get("walk_speed")), "carried load reduces actual movement speed")
	(carrier.get("character_state") as CharacterState).apply_location_damage("left_leg", 100.0, 50)
	_check(float(carrier.call("_get_effective_walk_speed")) < loaded_speed, "leg damage further reduces actual movement speed")
	var leg_injured_speed := float(carrier.call("_get_effective_walk_speed"))
	(carrier.get("character_state") as CharacterState).apply_location_damage("torso", 50.0, 50)
	_check(float(carrier.call("_get_effective_walk_speed")) < leg_injured_speed, "torso damage further reduces whole-body physical performance")
	_check(bool(carrier.call("drop_carried_object", fiber)), "Meeple can drop a carried resource")
	_check(fiber.get_parent() == test_world and not fiber.has_meta("carried_by"), "dropped resource returns to its original world owner")
	var heavy_rock := Node3D.new()
	heavy_rock.set_meta("object_type_id", "rock")
	heavy_rock.set_meta("handling_mass", 100.0)
	heavy_rock.position = Vector3(2.0, 0.0, 0.0)
	test_world.add_child(heavy_rock)
	_check(not bool(carrier.call("attempt_lift_object", heavy_rock)), "Strength capacity prevents lifting an excessively heavy rock")
	var pull_start := heavy_rock.global_position
	var pulled_distance := float(carrier.call("attempt_pull_object", heavy_rock, 1.0))
	_check(pulled_distance > 0.0 and heavy_rock.global_position.distance_to(pull_start) > 0.0, "Meeple can pull a heavy rock without carrying it")
	var weak_puller := Node3D.new()
	weak_puller.set_script(load("res://scripts/villager.gd"))
	root.add_child(weak_puller)
	weak_puller.call("setup", test_world, Vector3.ZERO, 905, {"strength": 10})
	var weak_pull_start := heavy_rock.global_position
	var weak_pull_distance := float(weak_puller.call("attempt_pull_object", heavy_rock, 1.0))
	_check(weak_pull_distance < pulled_distance and weak_pull_distance > 0.0, "higher Strength produces more progress pulling the same rock")


	var berry_bush := Node3D.new()
	berry_bush.set_script(load("res://scripts/berry_bush.gd"))
	berry_bush.set("berries_remaining", 4)
	test_world.add_child(berry_bush)
	var attached_berry := Node3D.new()
	attached_berry.set_meta("resource_material_id", "berries")
	attached_berry.set_meta("discovery_instance_id", "attached_berry_test")
	berry_bush.add_child(attached_berry)
	_check(bool(carrier.call("attempt_lift_object", attached_berry)), "Meeple can lift a berry directly from a source bush")
	_check(int(berry_bush.get("berries_remaining")) == 3, "lifting an attached berry updates its source bush count")
	_check(attached_berry.get_parent() == carrier and attached_berry.is_in_group("resource_pickup"), "lifted berry becomes an independent carried resource")
	_check(test_world.promoted_resources.has("attached_berry_test"), "detached berry receives persistent dynamic-resource ownership")
	_check(bool(carrier.call("drop_carried_object", attached_berry)) and attached_berry.get_parent() == test_world, "detached berry can be dropped as a world resource")

	var handler := Node3D.new()
	handler.set_script(load("res://scripts/villager.gd"))
	root.add_child(handler)
	handler.call("setup", test_world, Vector3.ZERO, 907, {"strength": 100, "endurance": 100})
	var liftable_rock := Node3D.new()
	liftable_rock.set_meta("object_type_id", "rock")
	liftable_rock.set_meta("handling_mass", 10.0)
	test_world.add_child(liftable_rock)
	_check(bool(handler.call("attempt_lift_object", liftable_rock)), "healthy high-Strength Meeple can lift a rock within its capacity")
	_check(bool(handler.call("drop_carried_object", liftable_rock)), "lifted rock can be dropped without losing its identity")
	var berry_resource := Node3D.new()
	berry_resource.set_meta("resource_material_id", "berries")
	berry_resource.set_meta("discovery_instance_id", "carry_berry_test")
	test_world.add_child(berry_resource)
	_check(bool(carrier.call("attempt_lift_object", berry_resource)), "Meeple can lift a food resource as well as construction materials")
	_check(bool(carrier.call("drop_carried_object", berry_resource)), "food resource can be dropped after carrying")

	var fallen_log := Node3D.new()
	fallen_log.set_meta("break_stage", "fallen_tree")
	test_world.add_child(fallen_log)
	_check(is_equal_approx(Rules.handling_mass(fallen_log), 12.0), "fallen trees share the object-handling mass contract")
	_check(bool(handler.call("attempt_lift_object", fallen_log)), "healthy high-Strength Meeple can lift a fallen tree within capacity")
	_check(bool(handler.call("drop_carried_object", fallen_log)), "fallen tree can be dropped back into the world")
	var sticks := Node3D.new()
	sticks.set_meta("resource_material_id", "sticks")
	_check(is_equal_approx(Rules.handling_mass(sticks), 0.25), "loose resources use the shared light handling mass")
	var berries := Node3D.new()
	berries.set_meta("resource_material_id", "berries")
	_check(is_equal_approx(Rules.handling_mass(berries), 0.25), "food resources use the same handling contract")

	var elevated_world := ElevatedTestWorld.new()
	root.add_child(elevated_world)
	var climber := Node3D.new()
	climber.set_script(load("res://scripts/villager.gd"))
	root.add_child(climber)
	climber.call("setup", elevated_world, Vector3.ZERO, 902, {"agility": 100})
	(climber.get("character_state") as CharacterState).apply_location_damage("head", 50.0, 50)
	climber.call("_update_vision_condition")
	_check(float(climber.get("vision").get("vision_range")) < 12.0, "head injury reduces actual vision range")
	_check(bool(climber.call("attempt_jump", Vector3(1.0, 0.0, 0.0))), "high-Agility Meeple can intentionally jump within its reach")
	_check(bool(climber.get("special_movement_active")), "intentional jump enters its own airborne movement phase")
	climber.call("_update_special_movement", 1.0)
	_check(is_equal_approx(climber.position.y, 1.0), "intentional jump lands at the sampled terrain height")
	climber.position = Vector3.ZERO
	var low_agility_climber := Node3D.new()
	low_agility_climber.set_script(load("res://scripts/villager.gd"))
	root.add_child(low_agility_climber)
	low_agility_climber.call("setup", elevated_world, Vector3.ZERO, 906, {"agility": 0})
	_check(not bool(low_agility_climber.call("attempt_jump", Vector3(1.0, 0.0, 0.0))), "low Agility Meeple fails a jump beyond its reach")
	_check(not bool(low_agility_climber.call("attempt_climb", Vector3(0.0, 0.0, 1.0))), "low Agility Meeple fails a climb beyond its vertical reach")
	_check(bool(climber.call("attempt_climb", Vector3(0.0, 0.0, 1.0))), "high-Agility Meeple can climb a supported short vertical transition")
	climber.call("_update_special_movement", 1.0)
	_check(is_equal_approx(climber.position.y, 1.0), "climbing reaches the destination after its own movement phase")
	var before_dodge := climber.position
	_check(bool(climber.call("attempt_dodge", Vector3(1.0, 0.0, 0.0))), "Meeple can perform a deliberate dodge")
	_check(climber.position.distance_to(before_dodge) > 0.0 and float(climber.get("dodge_window_remaining")) > 0.0, "dodge changes position and opens a brief evasion window")

	var attacker := Node3D.new()
	attacker.set_script(load("res://scripts/villager.gd"))
	root.add_child(attacker)
	attacker.call("setup", test_world, Vector3.ZERO, 903, {"strength": 100, "endurance": 50})
	var defender := Node3D.new()
	defender.set_script(load("res://scripts/villager.gd"))
	root.add_child(defender)
	defender.call("setup", test_world, Vector3(0.2, 0.0, 0.0), 904, {"endurance": 100, "constitution": 50, "agility": 100})
	_check(bool(defender.call("attempt_block")), "Meeple can deliberately enter a block window")
	var health_before_blocked_strike := float(defender.get("character_state").get("health"))
	_check(bool(attacker.call("attempt_strike", defender, "left_arm")), "close-range melee strike resolves against a Meeple")
	var defender_state := defender.get("character_state") as CharacterState
	_check(defender_state.get_body_part_condition("left_arm") < 100.0, "melee strike damages the selected body location")
	_check(health_before_blocked_strike - defender_state.health < Rules.strike_damage(100), "block reduces incoming strike damage without nullifying it")
	var health_before_dodge := defender_state.health
	_check(bool(defender.call("attempt_dodge", Vector3(0.0, 0.0, 1.0))), "defender can dodge independently of blocking")
	_check(not bool(attacker.call("attempt_strike", defender, "torso")), "active dodge causes a melee strike to miss")
	_check(is_equal_approx(defender_state.health, health_before_dodge), "dodged strike causes no location damage")

	carrier.free()
	handler.free()
	low_agility_climber.free()
	weak_puller.free()
	climber.free()
	attacker.free()
	defender.free()
	elevated_world.free()
	test_world.free()

func _test_trait_generation() -> void:
	var generator_rng := RandomNumberGenerator.new()
	generator_rng.seed = 123456
	var first_profile: Dictionary = TraitGeneratorScript.generate_random_trait_set(generator_rng)
	var has_distinct_profile := false
	for index in range(1, 30):
		var profile: Dictionary = TraitGeneratorScript.generate_random_trait_set(generator_rng)
		if profile != first_profile:
			has_distinct_profile = true
		_check(profile.size() == TraitCatalogScript.get_trait_ids().size(), "generated Meeple receives every defined innate trait")
		_check(TraitGeneratorScript.validate_trait_set(profile).is_empty(), "generated innate trait values pass validation")
	_check(has_distinct_profile, "separately generated Meeples receive different innate profiles")
	_check(first_profile.has("speed") and float(first_profile["speed"]) >= 0.7 and float(first_profile["speed"]) <= 2.2, "generated movement speed stays within the plausible starting range")


func _run_tests() -> void:
	_test_trait_generation()
	_test_physical_actions()
	_check(WorldCoordinatesScript.world_to_chunk(Vector3.ZERO) == Vector2i.ZERO, "world origin maps to chunk zero")
	_check(WorldCoordinatesScript.world_to_chunk(Vector3(15.999, 0.0, -0.001)) == Vector2i(0, -1), "chunk conversion uses floor semantics across negative coordinates")
	_check(WorldCoordinatesScript.world_to_chunk(Vector3(16.0, 0.0, -16.0)) == Vector2i(1, -1), "exact chunk boundaries map consistently")
	_check(WorldCoordinatesScript.world_to_chunk(Vector3(-16.001, 0.0, 0.0)) == Vector2i(-2, 0), "positions beyond a negative chunk boundary map to the next negative chunk")
	_check(WorldCoordinatesScript.chunk_origin(Vector2i(-2, 3)) == Vector2(-32.0, 48.0), "signed chunk coordinates produce correct world origins")
	_check(WorldCoordinatesScript.chunk_center(Vector2i(-2, 3)) == Vector2(-24.0, 56.0), "signed chunk coordinates produce correct world centers")
	var edge_chunks: Array[Vector2i] = WorldCoordinatesScript.chunks_intersecting_circle(Vector3(15.0, 0.0, 8.0), 2.0)
	_check(edge_chunks.size() == 2 and edge_chunks.has(Vector2i(0, 0)) and edge_chunks.has(Vector2i(1, 0)), "interest-radius query includes chunks intersecting a circle across a boundary")
	var negative_edge_chunks: Array[Vector2i] = WorldCoordinatesScript.chunks_intersecting_circle(Vector3(-0.5, 0.0, 8.0), 1.0)
	_check(negative_edge_chunks.size() == 2 and negative_edge_chunks.has(Vector2i(-1, 0)) and negative_edge_chunks.has(Vector2i(0, 0)), "interest-radius query works across negative chunk coordinates")
	const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
	const WorldHexRegistryScript = preload("res://scripts/world_hex_registry.gd")
	var hex_samples := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 1), Vector2i(12, -7), Vector2i(-31, -19)]
	for hex_cell in hex_samples:
		var hex_center: Vector2 = WorldHexGridScript.cell_center(hex_cell)
		_check(WorldHexGridScript.world_to_hex(Vector3(hex_center.x, 0.0, hex_center.y)) == hex_cell, "hex center round-trips at signed coordinate %s" % WorldHexGridScript.cell_id(hex_cell))
	_check(WorldHexGridScript.hex_distance(Vector2i.ZERO, Vector2i(3, -2)) == 3, "axial hex distance uses the canonical six-neighbor metric")
	_check(WorldHexGridScript.neighbors(Vector2i.ZERO).size() == 6, "every hex has six canonical neighbors")
	var origin_neighbors := WorldHexGridScript.neighbors(Vector2i.ZERO)
	for neighbor in origin_neighbors:
		_check(WorldHexGridScript.hex_distance(Vector2i.ZERO, neighbor) == 1, "neighbor offsets are exactly one hex from the origin")
	var radius_two_footprint := WorldHexGridScript.hex_footprint(Vector2i.ZERO, 2)
	_check(radius_two_footprint.size() == 19, "radius-two hex footprint contains 19 cells")
	var footprint_is_hexagonal := true
	for cell in radius_two_footprint:
		if WorldHexGridScript.hex_distance(Vector2i.ZERO, cell) > 2:
			footprint_is_hexagonal = false
	_check(footprint_is_hexagonal, "hex footprint contains no cells outside its requested radius")
	var shared_edge_midpoint := WorldHexGridScript.cell_center(Vector2i.ZERO).lerp(WorldHexGridScript.cell_center(Vector2i(1, 0)), 0.5)
	var toward_origin := shared_edge_midpoint.lerp(WorldHexGridScript.cell_center(Vector2i.ZERO), 0.01)
	var toward_neighbor := shared_edge_midpoint.lerp(WorldHexGridScript.cell_center(Vector2i(1, 0)), 0.01)
	_check(WorldHexGridScript.world_to_hex(Vector3(toward_origin.x, 0.0, toward_origin.y)) == Vector2i.ZERO, "world-to-hex resolves positions on one side of a shared boundary")
	_check(WorldHexGridScript.world_to_hex(Vector3(toward_neighbor.x, 0.0, toward_neighbor.y)) == Vector2i(1, 0), "world-to-hex resolves positions on the opposite side of a shared boundary")
	var hex_registry := WorldHexRegistryScript.new()
	var meeple_a_cells := WorldHexGridScript.hex_footprint(Vector2i.ZERO, 2)
	var meeple_b_cells := WorldHexGridScript.hex_footprint(Vector2i(2, 0), 2)
	var initial_transitions: Dictionary = hex_registry.reconcile_active_footprints({"meeple_a": meeple_a_cells, "meeple_b": meeple_b_cells})
	_check(initial_transitions["activated"].size() == hex_registry.get_active_cell_count(), "first reveal reports every newly active cell")
	_check(hex_registry.get_discovered_cells().size() == hex_registry.get_discovered_cell_count(), "registry exposes stable remembered-cell identities")
	var overlap_cell := Vector2i(1, 0)
	_check(hex_registry.get_cell_state(overlap_cell) == "active", "a cell in overlapping Meeple footprints is active")
	_check(hex_registry.get_active_owner_ids(overlap_cell).size() == 2, "overlapping Meeples share one cell with two active owners")
	var discovered_before_release := hex_registry.get_discovered_cell_count()
	var partial_release: Dictionary = hex_registry.reconcile_active_footprints({"meeple_b": meeple_b_cells})
	_check(partial_release["deactivated"].size() > 0, "leaving one footprint reports cells that lost their final owner")
	_check(not partial_release["deactivated"].has(overlap_cell), "overlapping cells are not reported as deactivated")
	_check(hex_registry.get_cell_state(overlap_cell) == "active", "a shared cell remains active while one Meeple still owns it")
	_check(hex_registry.get_active_owner_ids(overlap_cell) == ["meeple_b"], "reconciliation releases only the departed Meeple's ownership")
	var final_release: Dictionary = hex_registry.reconcile_active_footprints({})
	_check(final_release["deactivated"].has(overlap_cell), "final owner departure reports the shared cell for deactivation")
	_check(hex_registry.get_active_cells().is_empty(), "registry exposes no active cells after all owners leave")
	_check(hex_registry.get_cell_state(overlap_cell) == "remembered", "a discovered cell becomes remembered after its final owner leaves")
	_check(hex_registry.get_discovered_cell_count() == discovered_before_release, "discovery history persists after all active owners leave")
	_check(hex_registry.get_cell_state(Vector2i(1000, -1000)) == "unknown", "unvisited signed world cells remain unknown")

	var terrain_generator_a := WorldTerrainGeneratorScript.new()
	terrain_generator_a.configure(481516)
	var terrain_generator_b := WorldTerrainGeneratorScript.new()
	terrain_generator_b.configure(481516)
	var terrain_generator_other_seed := WorldTerrainGeneratorScript.new()
	terrain_generator_other_seed.configure(481517)
	var sample_points := [Vector2(-16000.0, 9200.0), Vector2(0.0, 0.0), Vector2(16000.0, -12000.0)]
	var terrain_samples_repeat := true
	var different_seed_changes_terrain := false
	for point in sample_points:
		var first_sample: float = terrain_generator_a.sample_height(point.x, point.y)
		var repeated_sample: float = terrain_generator_b.sample_height(point.x, point.y)
		var other_seed_sample: float = terrain_generator_other_seed.sample_height(point.x, point.y)
		if not is_equal_approx(first_sample, repeated_sample):
			terrain_samples_repeat = false
		if not is_equal_approx(first_sample, other_seed_sample):
			different_seed_changes_terrain = true
	_check(terrain_samples_repeat, "seeded terrain sampling repeats at negative, origin, and distant positive coordinates")
	_check(different_seed_changes_terrain, "changing the world seed changes terrain")
	var terrain_generator_reverse := WorldTerrainGeneratorScript.new()
	terrain_generator_reverse.configure(481516)
	var generation_order_is_irrelevant := true
	for point_index in range(sample_points.size() - 1, -1, -1):
		var point: Vector2 = sample_points[point_index]
		if not is_equal_approx(terrain_generator_a.sample_height(point.x, point.y), terrain_generator_reverse.sample_height(point.x, point.y)):
			generation_order_is_irrelevant = false
	_check(generation_order_is_irrelevant, "terrain samples are independent of coordinate request order")
	var terrain_seams_are_continuous := true
	for boundary_x in [0.17320508, 8.0, 16.0]:
		var height_before: float = terrain_generator_a.sample_height(boundary_x - 0.01, -32.0)
		var height_after: float = terrain_generator_a.sample_height(boundary_x + 0.01, -32.0)
		if absf(height_before - height_after) >= 0.2:
			terrain_seams_are_continuous = false
	_check(terrain_seams_are_continuous, "terrain sampling remains continuous across hex-cell, patch-scale, and chunk-scale boundaries")
	var far_height: float = terrain_generator_a.sample_height(-100000.0, 85000.0)
	_check(far_height >= 0.2 and is_finite(far_height), "terrain can be sampled at distant signed coordinates without map bounds")

	var terrain_script: Script = load("res://scripts/voxel_terrain.gd")
	var terrain := terrain_script.new() as Node3D
	root.add_child(terrain)
	var generated_chunk := terrain.call(
		"generate_chunk",
		Vector2i(-1, 0),
		Callable(self, "_flat_test_height")
	) as MeshInstance3D
	_check(generated_chunk != null and generated_chunk.name == "HexTerrain_-1_0", "terrain can generate a chunk at a signed coordinate")
	_check(generated_chunk != null and generated_chunk.mesh != null, "on-demand terrain generation returns a mesh")
	_check(generated_chunk != null and generated_chunk.get_parent() == null, "generated terrain mesh is returned for its chunk owner to attach")
	var generated_chunk_repeat := terrain.call(
		"generate_chunk",
		Vector2i(-1, 0),
		Callable(self, "_flat_test_height")
	) as MeshInstance3D
	if generated_chunk != null and generated_chunk_repeat != null:
		_check(
			generated_chunk.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			== generated_chunk_repeat.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			"terrain geometry is repeatable for the same signed chunk"
		)
	var active_hex := terrain.call(
		"generate_hex_cell",
		Vector2i(-31, 19),
		Callable(self, "_flat_test_height"),
		false
	) as MeshInstance3D
	var remembered_hex := terrain.call(
		"generate_hex_cell",
		Vector2i(-31, 19),
		Callable(self, "_flat_test_height"),
		true
	) as MeshInstance3D
	_check(active_hex != null and active_hex.name == "HexTerrain_-31_19" and active_hex.mesh != null, "one active terrain hex can be generated independently at signed coordinates")
	_check(remembered_hex != null and remembered_hex.mesh != null, "one remembered terrain hex retains its terrain geometry")
	_check(active_hex != null and remembered_hex != null and active_hex.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == remembered_hex.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "active and remembered hexes share identical deterministic geometry")
	_check(active_hex != null and remembered_hex != null and active_hex.material_override != remembered_hex.material_override, "remembered terrain receives a separate dimmed material without changing active terrain")
	if active_hex != null:
		active_hex.free()
	if remembered_hex != null:
		remembered_hex.free()

	# Exercise the runtime presentation lifecycle without starting the full simulation.
	var visibility_world := WorldScript.new() as Node3D
	visibility_world.terrain_generator = terrain_generator_a
	var visibility_terrain := terrain_script.new() as Node3D
	visibility_world.voxel_terrain = visibility_terrain
	visibility_world.add_child(visibility_terrain)
	visibility_world.world_state_store = WorldStateStoreScript.new() as Node
	visibility_world.add_child(visibility_world.world_state_store)
	var lifecycle_cell := Vector2i(100000, -100000)
	visibility_world.call("_activate_hex", lifecycle_cell)
	var lifecycle_id: String = WorldHexGridScript.cell_id(lifecycle_cell)
	var active_lifecycle_mesh: MeshInstance3D = visibility_world.cell_terrain_nodes.get(lifecycle_id)
	_check(active_lifecycle_mesh != null and active_lifecycle_mesh.mesh != null, "runtime activation creates terrain for an individual discovered hex")
	_check(visibility_world.cell_object_nodes.has(lifecycle_id), "runtime activation creates a per-hex live-object ownership record")
	var active_lifecycle_material: Material = active_lifecycle_mesh.material_override if active_lifecycle_mesh != null else null
	visibility_world.call("_remember_hex", lifecycle_cell)
	var remembered_lifecycle_mesh: MeshInstance3D = visibility_world.cell_terrain_nodes.get(lifecycle_id)
	_check(remembered_lifecycle_mesh != null and remembered_lifecycle_mesh.mesh != null, "deactivation retains terrain as remembered map geometry")
	_check(remembered_lifecycle_mesh != null and remembered_lifecycle_mesh.material_override != active_lifecycle_material, "deactivation replaces active terrain with the dimmed remembered material")
	_check(not visibility_world.cell_object_nodes.has(lifecycle_id), "deactivation releases the cell's live-object ownership list")
	visibility_world.call("_activate_hex", lifecycle_cell)
	var reactivated_lifecycle_mesh: MeshInstance3D = visibility_world.cell_terrain_nodes.get(lifecycle_id)
	_check(reactivated_lifecycle_mesh != null and reactivated_lifecycle_mesh.material_override != remembered_lifecycle_mesh.material_override, "re-entering a remembered hex restores its active terrain presentation")
	visibility_world.free()
	var test_chunk_world := TestChunkWorld.new()
	root.add_child(test_chunk_world)
	var chunk_manager := WorldChunkManagerScript.new()
	root.add_child(chunk_manager)
	chunk_manager.setup(test_chunk_world, terrain, 481516)
	var owned_chunk := chunk_manager.load_chunk(Vector2i(-1, 0))
	_check(owned_chunk != null and owned_chunk.name == "WorldChunk_-1_0", "chunk manager creates an owner for a signed chunk")
	_check(
		owned_chunk != null and owned_chunk.get_node_or_null("HexTerrain_-1_0") != null,
		"chunk owner contains its terrain mesh"
	)
	_check(
		owned_chunk != null and owned_chunk.get_node_or_null("River_-1_0") == null,
		"chunk generation no longer creates a preset river segment"
	)
	var owned_chunk_again := chunk_manager.load_chunk(Vector2i(-1, 0))
	_check(owned_chunk_again == owned_chunk and chunk_manager.get_loaded_chunk_count() == 1, "repeated chunk requests reuse one owned instance")
	_check(chunk_manager.get_chunk(Vector2i(-1, 0)) == owned_chunk, "chunk registry resolves the owner by coordinate")

	var original_chunk_instance_id := owned_chunk.get_instance_id()
	_check(chunk_manager.unload_chunk(Vector2i(-1, 0)), "chunk manager releases a requested chunk")
	_check(chunk_manager.get_loaded_chunk_count() == 0 and chunk_manager.get_chunk(Vector2i(-1, 0)) == null, "released chunks are removed from the registry")
	var reloaded_chunk := chunk_manager.load_chunk(Vector2i(-1, 0))
	_check(reloaded_chunk != null and reloaded_chunk.get_instance_id() != original_chunk_instance_id, "a released chunk can be regenerated as a fresh scene instance")

	chunk_manager.set("load_radius_metres", 18.0)
	chunk_manager.set("retention_radius_metres", 34.0)
	var single_source_positions: Array[Vector3] = [Vector3(15.0, 0.0, 8.0)]
	chunk_manager.call("update_interest_sources", single_source_positions)
	while int(chunk_manager.call("get_pending_chunk_count")) > 0:
		chunk_manager.call("process_generation_budget")
	var single_source_chunk := chunk_manager.get_chunk(Vector2i(2, 0))
	_check(single_source_chunk != null, "single-Meeple interest loads chunks intersecting the full Vision radius across boundaries")
	var shared_chunk_before := chunk_manager.get_chunk(Vector2i(1, 0))
	var overlapping_positions: Array[Vector3] = [Vector3(15.0, 0.0, 8.0), Vector3(17.0, 0.0, 8.0)]
	chunk_manager.call("update_interest_sources", overlapping_positions)
	while int(chunk_manager.call("get_pending_chunk_count")) > 0:
		chunk_manager.call("process_generation_budget")
	while int(chunk_manager.call("get_pending_chunk_count")) > 0:
		chunk_manager.call("process_generation_budget")
	var shared_chunk_after := chunk_manager.get_chunk(Vector2i(1, 0))
	_check(shared_chunk_before != null and shared_chunk_after == shared_chunk_before, "overlapping Meeple interest sources share one chunk instance")
	var separated_positions: Array[Vector3] = [Vector3(15.0, 0.0, 8.0), Vector3(160.0, 0.0, 160.0)]
	chunk_manager.call("update_interest_sources", separated_positions)
	while int(chunk_manager.call("get_pending_chunk_count")) > 0:
		chunk_manager.call("process_generation_budget")
	_check(chunk_manager.get_chunk(Vector2i(0, 0)) != null and chunk_manager.get_chunk(Vector2i(10, 10)) != null, "separated Meeples retain both independent neighborhoods")
	_check(chunk_manager.get_chunk(Vector2i(5, 5)) == null, "chunks between separated Meeples are not retained unnecessarily")
	chunk_manager.call("update_interest_sources", overlapping_positions)
	_check(chunk_manager.get_chunk(Vector2i(10, 10)) == null, "reuniting Meeples releases the abandoned distant neighborhood")
	var distant_positions: Array[Vector3] = [Vector3(160.0, 0.0, 160.0)]
	chunk_manager.call("update_interest_sources", distant_positions)
	while int(chunk_manager.call("get_pending_chunk_count")) > 0:
		chunk_manager.call("process_generation_budget")
	_check(chunk_manager.get_chunk(Vector2i(0, 0)) == null, "chunks outside every Meeple retention area are released")
	_check(chunk_manager.get_chunk(Vector2i(10, 10)) != null, "moving an interest source loads its new neighborhood")
	chunk_manager.free()
	test_chunk_world.free()

	terrain.free()

	var generated_records_a := WorldGenerationScript.generate_environment_records(
		481516, Vector2i(-4, 1), Callable(self, "_flat_test_height")
	)
	WorldGenerationScript.generate_environment_records(
		481516, Vector2i(3, -2), Callable(self, "_flat_test_height")
	)
	var generated_records_a_again := WorldGenerationScript.generate_environment_records(
		481516, Vector2i(-4, 1), Callable(self, "_flat_test_height")
	)
	_check(generated_records_a == generated_records_a_again, "environment placement is unchanged when chunk request order changes")
	var distant_types: Dictionary = {}
	for chunk_x in range(120, 125):
		for chunk_z in range(-90, -85):
			var distant_records := WorldGenerationScript.generate_environment_records(
				481516, Vector2i(chunk_x, chunk_z), Callable(self, "_flat_test_height")
			)
			for record in distant_records:
				distant_types[str(record["type"])] = true
	_check(distant_types.has("berry_bush") and distant_types.has("tree") and distant_types.has("rock"), "all environmental content types generate in distant chunks without geographic bands")

	var generated_ids: Dictionary = {}
	var records_stay_in_chunk := true
	for record in generated_records_a:
		var record_id := str(record["id"])
		if generated_ids.has(record_id):
			records_stay_in_chunk = false
		generated_ids[record_id] = true
		var record_position: Vector3 = record["position"]
		if WorldCoordinatesScript.world_to_chunk(record_position) != Vector2i(-4, 1):
			records_stay_in_chunk = false
	_check(records_stay_in_chunk, "environment records have unique stable IDs and belong to their requested chunk")
	_check(
		WorldGenerationScript.generate_environment_records(
			481516, Vector2i(-5, 1), Callable(self, "_flat_test_height")
		) != generated_records_a,
		"neighboring chunks generate independent environment records"
	)

	# Exercise the actual chunk lifecycle with the same world-state API used by
	# the runtime world: a mutation and a loose resource must survive release.
	if not generated_records_a.is_empty():
		var integration_store := WorldStateStoreScript.new()
		root.add_child(integration_store)
		var integration_world := TestChunkWorld.new()
		integration_world.state_store = integration_store
		root.add_child(integration_world)
		var generated_id := str(generated_records_a[0]["id"])
		var changed_object := Node3D.new()
		changed_object.set_meta("discovery_instance_id", generated_id)
		changed_object.visible = false
		changed_object.rotation.z = 0.6
		integration_store.call("record_object_state", changed_object)
		changed_object.free()
		var dynamic_position := Vector3(-63.0, 0.0, 20.0)
		var persistent_pickup_id := str(integration_store.call("create_dynamic_object", "sticks", dynamic_position))
		var integration_terrain := terrain_script.new() as Node3D
		root.add_child(integration_terrain)
		var integration_manager := WorldChunkManagerScript.new()
		root.add_child(integration_manager)
		integration_manager.setup(integration_world, integration_terrain, 481516)
		var first_load := integration_manager.load_chunk(Vector2i(-4, 1))
		var first_restored_object := first_load.get_node_or_null(generated_id)
		var first_restored_pickup := first_load.get_node_or_null(persistent_pickup_id)
		_check(first_restored_object != null and not first_restored_object.visible, "chunk generation applies saved object mutations before exposure")
		_check(first_restored_pickup != null, "chunk generation restores dynamic pickups from world state")
		integration_manager.unload_chunk(Vector2i(-4, 1))
		var second_load := integration_manager.load_chunk(Vector2i(-4, 1))
		var second_restored_object := second_load.get_node_or_null(generated_id)
		var second_restored_pickup := second_load.get_node_or_null(persistent_pickup_id)
		_check(second_restored_object != null and not second_restored_object.visible, "mutated generated objects retain state after chunk release and reload")
		_check(second_restored_pickup != null, "dynamic pickups survive chunk release and reload")
		integration_manager.free()
		integration_terrain.free()
		integration_world.free()
		integration_store.free()

	var state_store := WorldStateStoreScript.new()
	root.add_child(state_store)
	var mutable_bush := Node3D.new()
	mutable_bush.set_script(load("res://scripts/berry_bush.gd"))
	mutable_bush.set_meta("discovery_instance_id", "test_bush_state")
	mutable_bush.set_meta("break_stage", "fallen")
	mutable_bush.set_meta("observation_data", {"visible_form": "Harvested bush"})
	mutable_bush.set("berries_remaining", 4)
	mutable_bush.visible = false
	mutable_bush.rotation.z = 0.5
	state_store.call("record_object_state", mutable_bush)
	mutable_bush.set("berries_remaining", 9)
	mutable_bush.visible = true
	mutable_bush.rotation.z = 0.0
	_check(bool(state_store.call("apply_object_state", mutable_bush, "test_bush_state")), "world state restores a mutated object")
	_check(int(mutable_bush.get("berries_remaining")) == 4 and not mutable_bush.visible, "world state restores bush harvest count and visibility")
	_check(is_equal_approx(mutable_bush.rotation.z, 0.5), "world state restores object rotation")
	state_store.call("mark_object_removed", "test_bush_state")
	_check(not bool(state_store.call("apply_object_state", mutable_bush, "test_bush_state")), "removed generated objects are suppressed during regeneration")
	var dynamic_id := str(state_store.call("create_dynamic_object", "sticks", Vector3(-17.0, 0.0, 3.0)))
	var dynamic_records: Array[Dictionary] = state_store.call("get_dynamic_objects_for_chunk", Vector2i(-2, 0))
	_check(dynamic_records.size() == 1 and str(dynamic_records[0]["id"]) == dynamic_id, "dynamic resources are stored under their signed world chunk")
	state_store.call("remove_dynamic_object", dynamic_id)
	_check((state_store.call("get_dynamic_objects_for_chunk", Vector2i(-2, 0)) as Array).is_empty(), "collected dynamic resources are removed from persistent chunk state")
	mutable_bush.free()
	state_store.free()

	var physical_traits := TraitCatalog.get_trait_ids("physical")
	var perception_traits := TraitCatalog.get_trait_ids("perception")
	_check(physical_traits.has("strength") and physical_traits.has("endurance") and physical_traits.has("agility") and physical_traits.has("constitution") and physical_traits.has("speed"), "Strength, Endurance, Agility, Constitution, and Speed are physical traits")
	_check(not physical_traits.has("sight") and not physical_traits.has("hearing") and not physical_traits.has("smell"), "sensory traits are not classified as physical")
	_check(perception_traits.has("sight") and perception_traits.has("hearing") and perception_traits.has("smell"), "Sight, Hearing, and Smell belong to Perception")

	var baseline_profile := CharacterProfile.new()
	_check(baseline_profile.get_strength() == 50 and baseline_profile.get_endurance() == 50 and baseline_profile.get_agility() == 50 and baseline_profile.get_constitution() == 50, "unassigned general physical traits use the neutral midpoint")

	_check(is_equal_approx(CharacterState.endurance_fatigue_multiplier(0), 2.0), "zero Endurance doubles the baseline fatigue cost")
	_check(is_equal_approx(CharacterState.endurance_fatigue_multiplier(50), 1.0), "Endurance 50 leaves baseline fatigue cost unchanged")
	_check(is_equal_approx(CharacterState.endurance_fatigue_multiplier(100), 2.0 / 3.0), "maximum Endurance reduces baseline fatigue cost along the inverse curve")
	var endurance_state := CharacterState.new()
	_check(is_equal_approx(endurance_state.apply_exertion(3.0, 50), 3.0), "neutral Endurance adds the unmodified physical exertion cost")
	endurance_state.fatigue = 0.0
	_check(is_equal_approx(endurance_state.apply_exertion(3.0, 0), 6.0), "low Endurance increases fatigue from the same exertion")
	endurance_state.fatigue = 0.0
	_check(is_equal_approx(endurance_state.apply_exertion(3.0, 100), 2.0), "high Endurance reduces fatigue from the same exertion")
	_check(is_equal_approx(endurance_state.recover_fatigue(1.0), 1.0) and is_equal_approx(endurance_state.fatigue, 1.0), "shared fatigue recovery reduces accumulated fatigue")

	_check(is_equal_approx(CharacterState.constitution_resilience_multiplier(0), 1.5), "low Constitution increases adverse-condition accumulation and damage")
	_check(is_equal_approx(CharacterState.constitution_resilience_multiplier(50), 1.0), "Constitution 50 leaves adverse-condition accumulation and damage unchanged")
	_check(is_equal_approx(CharacterState.constitution_resilience_multiplier(100), 0.5), "high Constitution halves adverse-condition accumulation and damage")
	_check(is_equal_approx(CharacterState.constitution_recovery_multiplier(0), 0.5), "low Constitution halves recovery")
	_check(is_equal_approx(CharacterState.constitution_recovery_multiplier(50), 1.0), "Constitution 50 leaves recovery unchanged")
	_check(is_equal_approx(CharacterState.constitution_recovery_multiplier(100), 1.5), "high Constitution increases recovery by 50 percent")
	var low_constitution_state := CharacterState.new()
	low_constitution_state.add_exposure(10.0, 0)
	_check(is_equal_approx(low_constitution_state.exposure, 15.0), "low Constitution increases exposure accumulation")
	low_constitution_state.reduce_exposure(10.0, 0)
	_check(is_equal_approx(low_constitution_state.exposure, 10.0), "low Constitution slows exposure reduction")
	var high_constitution_state := CharacterState.new()
	high_constitution_state.add_exposure(10.0, 100)
	_check(is_equal_approx(high_constitution_state.exposure, 5.0), "high Constitution reduces exposure accumulation")
	high_constitution_state.reduce_exposure(2.0, 100)
	_check(is_equal_approx(high_constitution_state.exposure, 2.0), "high Constitution accelerates exposure reduction")
	low_constitution_state.apply_damage(20.0, 0)
	_check(is_equal_approx(low_constitution_state.health, 70.0), "low Constitution increases damage received")
	high_constitution_state.apply_damage(20.0, 100)
	_check(is_equal_approx(high_constitution_state.health, 90.0), "high Constitution reduces damage received")
	high_constitution_state.health = 50.0
	high_constitution_state.heal(10.0, 100)
	_check(is_equal_approx(high_constitution_state.health, 65.0), "high Constitution improves recovery from damage")


	_check(is_equal_approx(baseline_profile.get_speed(), 1.4), "unassigned Speed uses the ordinary walking reference pace")

	var assigned_profile := CharacterProfile.new()
	_check(assigned_profile.set_innate_traits({"strength": 83, "endurance": 61, "agility": 42, "constitution": 95, "speed": 5.2}), "individual physical trait values pass validation")
	_check(assigned_profile.get_strength() == 83 and assigned_profile.get_endurance() == 61 and assigned_profile.get_agility() == 42 and assigned_profile.get_constitution() == 95, "profile retains its individual integer physical values")

	var low_agility_profile := CharacterProfile.new()
	_check(low_agility_profile.set_innate_traits({"agility": 0}), "minimum Agility profile is accepted")
	var neutral_agility_profile := CharacterProfile.new()
	_check(neutral_agility_profile.set_innate_traits({"agility": 50}), "neutral Agility profile is accepted")
	var high_agility_profile := CharacterProfile.new()
	_check(high_agility_profile.set_innate_traits({"agility": 100}), "maximum Agility profile is accepted")
	_check(is_equal_approx(low_agility_profile.get_turn_rate_degrees_per_second(), 90.0), "minimum Agility produces the slowest supported turn rate")
	_check(is_equal_approx(neutral_agility_profile.get_turn_rate_degrees_per_second(), 180.0), "Agility 50 produces the neutral turn rate")
	_check(is_equal_approx(high_agility_profile.get_turn_rate_degrees_per_second(), 270.0), "maximum Agility produces the fastest supported turn rate")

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
	faster_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 100, {"speed": 4.0, "strength": 75, "endurance": 25})
	_check(is_equal_approx(float(faster_meeple.get("walk_speed")), 4.0), "meeple movement ceiling uses its assigned Speed in metres per second")
	_check(is_equal_approx(float(faster_meeple.get("hop_duration")) + float(faster_meeple.get("landing_pause")), 0.55 / 4.0), "hop cycle duration preserves the assigned natural Speed")
	_check(is_equal_approx(float(faster_meeple.get("hop_duration")) / (float(faster_meeple.get("hop_duration")) + float(faster_meeple.get("landing_pause"))), 0.77), "hop flight and landing proportions remain consistent across individual speeds")
	_check(is_equal_approx(float(faster_meeple.call("_get_physical_strength")), 3.0), "Strength ratings convert to the existing physical force scale")
	faster_meeple.call("_apply_physical_exertion", 1.0)
	_check(is_equal_approx(float(faster_meeple.get("character_state").get("fatigue")), 4.0 / 3.0), "Meeple breaking exertion uses its individual Endurance value")
	faster_meeple.call("_apply_physical_exertion", 0.15)
	_check(is_equal_approx(float(faster_meeple.get("character_state").get("fatigue")), 4.0 / 3.0 + 0.2), "light gathering exertion also uses the individual Endurance value")
	faster_meeple.position = Vector3(100.0, 2.0, 100.0)
	faster_meeple.call("_choose_new_target")
	var distant_wander_target: Vector3 = faster_meeple.get("wander_target")
	_check(absf(distant_wander_target.x) > 55.0 and absf(distant_wander_target.z) > 27.0, "Meeple wandering is no longer clamped to the original finite map")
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

	var low_agility_meeple := Node3D.new()
	low_agility_meeple.set_script(load("res://scripts/villager.gd"))
	root.add_child(low_agility_meeple)
	low_agility_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 301, {"agility": 0})
	low_agility_meeple.set("wander_target", Vector3(10.0, 0.0, 0.0))
	low_agility_meeple.call("_update_facing", 0.1)
	low_agility_meeple.call("_start_hop")
	var low_agility_hop_end: Vector3 = low_agility_meeple.get("hop_end")
	var high_agility_meeple := Node3D.new()
	high_agility_meeple.set_script(load("res://scripts/villager.gd"))
	root.add_child(high_agility_meeple)
	high_agility_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 302, {"agility": 100})
	high_agility_meeple.set("wander_target", Vector3(10.0, 0.0, 0.0))
	high_agility_meeple.call("_update_facing", 0.1)
	high_agility_meeple.call("_start_hop")
	var high_agility_hop_end: Vector3 = high_agility_meeple.get("hop_end")
	_check(high_agility_hop_end.x > low_agility_hop_end.x, "high Agility redirects actual hop travel farther toward a new direction than low Agility")
	low_agility_meeple.free()
	high_agility_meeple.free()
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
	_check(registry.attempt_pickup(first, first_pickup, 2) == 0, "loose resources cannot enter inventory before physical pickup")
	first_pickup.set_meta("carried_by", first.character_id)
	var collected := registry.attempt_pickup(first, first_pickup, 2)
	_check(collected == 1, "one physically lifted resource is stored per inventory operation")
	second_fiber.set_meta("carried_by", first.character_id)
	var collected_second := registry.attempt_pickup(first, second_fiber, 2)
	_check(collected_second == 1, "a second physical pickup stores one additional resource")
	_check(int(first.inventory.get("plant_fiber", 0)) == 2, "only physically picked-up pieces enter inventory")

	var inventory_limits := CharacterProfile.new()
	_check(inventory_limits.add_inventory_item("stone"), "small stone fits the inventory")
	_check(not inventory_limits.can_store_inventory_item("sticks"), "oversized sticks are excluded by item dimensions")
	_check(not inventory_limits.can_store_inventory_item("wood"), "oversized wood pieces are excluded by item dimensions")
	var weight_limited := CharacterProfile.new()
	for _index in range(8):
		weight_limited.add_inventory_item("stone")
	_check(is_equal_approx(weight_limited.get_inventory_weight(), 4.8), "inventory tracks aggregate carried weight")
	_check(not weight_limited.can_store_inventory_item("stone"), "inventory weight capacity blocks the next heavy stone")
	var volume_limited := CharacterProfile.new()
	for _index in range(35):
		volume_limited.add_inventory_item("berries")
	_check(is_equal_approx(volume_limited.get_inventory_volume(), 0.245), "inventory tracks aggregate occupied volume")
	_check(not volume_limited.can_store_inventory_item("berries"), "inventory volume capacity blocks the next berry")
	var slot_limited := CharacterProfile.new()
	for material_id in ["berries", "plant_fiber", "stone", "clay", "seeds", "shells", "sand", "leaves"]:
		slot_limited.add_inventory_item(material_id)
	_check(slot_limited.get_inventory_slot_count() == 8, "inventory counts occupied material stacks as slots")
	_check(not slot_limited.can_store_inventory_item("water"), "inventory slot capacity blocks a ninth material stack")
	_check(slot_limited.can_store_inventory_item("berries"), "existing stack can accept items without consuming another slot")


	world.world_knowledge = registry
	var inventory_meeple := Node3D.new()
	inventory_meeple.set_script(load("res://scripts/villager.gd"))
	root.add_child(inventory_meeple)
	inventory_meeple.call("setup", world, Vector3.ZERO, 208, {"strength": 100})
	var storable_berry := world.spawn_resource_pickup("berries", Vector3(0.5, 0.0, 0.0))
	_check(bool(inventory_meeple.call("attempt_pickup_into_inventory", storable_berry)), "Meeple physically lifts and stores a resource that fits inventory")
	_check(int(inventory_meeple.get("character_profile").inventory.get("berries", 0)) == 1, "stored resource becomes one inventory stack item")
	var oversized_sticks := world.spawn_resource_pickup("sticks", Vector3(0.5, 0.0, 0.0))
	_check(not bool(inventory_meeple.call("attempt_pickup_into_inventory", oversized_sticks)), "oversized resource is lifted but cannot be stored")
	_check((inventory_meeple.get("carried_objects") as Array).has(oversized_sticks) and oversized_sticks.get_parent() == inventory_meeple, "resource that fails inventory limits remains a carried world object")
	inventory_meeple.free()

	var weak_strength_meeple := Node3D.new()
	weak_strength_meeple.set_script(load("res://scripts/villager.gd"))
	root.add_child(weak_strength_meeple)
	weak_strength_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 201, {"strength": 25})
	var strong_strength_meeple := Node3D.new()
	strong_strength_meeple.set_script(load("res://scripts/villager.gd"))
	root.add_child(strong_strength_meeple)
	strong_strength_meeple.call("setup", TestWorld.new(), Vector3.ZERO, 202, {"strength": 75})

	var tree := Node3D.new()
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", "tree_c")
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	world.add_child(tree)
	var weak_attempt := registry.attempt_break(first, tree, float(weak_strength_meeple.call("_get_physical_strength")))
	_check(not weak_attempt and str(tree.get_meta("break_stage")) == "standing_tree", "insufficient strength cannot knock down a tree")
	var knockdown := registry.attempt_break(first, tree, float(strong_strength_meeple.call("_get_physical_strength")))
	_check(knockdown and str(tree.get_meta("break_stage")) == "fallen_tree", "sufficient strength knocks down a tree without breaking it apart")
	var fell_break := registry.attempt_break(first, tree, float(strong_strength_meeple.call("_get_physical_strength")))
	_check(fell_break and tree.is_queued_for_deletion(), "fallen tree can be broken separately")
	var wood_count := 0
	for child in world.get_children():
		if child is Node3D and str(child.get_meta("resource_material_id", "")) == "wood":
			wood_count += 1

	_check(wood_count == 3, "fallen tree releases its wood pieces")

	var resistant_object := Node3D.new()
	resistant_object.set_meta("object_type_id", "tree")
	resistant_object.set_meta("discovery_instance_id", "resistant_break_test")
	resistant_object.set_meta("break_stage", "fallen_tree")
	resistant_object.set_meta("break_resistance", 2.0)
	resistant_object.set_meta("break_yields", {"stone": 1})
	world.add_child(resistant_object)
	_check(not registry.attempt_break(first, resistant_object, 1.0), "insufficient Strength cannot break an object with a declared resistance")
	_check(is_equal_approx(float(resistant_object.get_meta("break_resistance")), 2.0), "failed force attempt leaves the object's resistance unchanged")
	_check(registry.attempt_break(first, resistant_object, 2.0), "sufficient Strength breaks a resistant object")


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

	var low_constitution_profile := CharacterProfile.new()
	_check(low_constitution_profile.set_innate_traits({"constitution": 0}), "low Constitution profile is accepted")
	var high_constitution_profile := CharacterProfile.new()
	_check(high_constitution_profile.set_innate_traits({"constitution": 100}), "high Constitution profile is accepted")
	var low_constitution_food := Node3D.new()
	low_constitution_food.set_meta("object_type_id", "food_test")
	low_constitution_food.set_meta("discovery_instance_id", "low_constitution_food")
	low_constitution_food.set_meta("consumption_effect", {"nutrition": 0.0, "damage": 20.0})
	world.add_child(low_constitution_food)
	var high_constitution_food := Node3D.new()
	high_constitution_food.set_meta("object_type_id", "food_test")
	high_constitution_food.set_meta("discovery_instance_id", "high_constitution_food")
	high_constitution_food.set_meta("consumption_effect", {"nutrition": 0.0, "damage": 20.0})
	world.add_child(high_constitution_food)
	var low_constitution_health := CharacterState.new()
	var high_constitution_health := CharacterState.new()
	_check(registry.attempt_eat(low_constitution_profile, low_constitution_health, low_constitution_food), "low-Constitution Meeple can consume harmful food")
	_check(registry.attempt_eat(high_constitution_profile, high_constitution_health, high_constitution_food), "high-Constitution Meeple can consume harmful food")
	_check(is_equal_approx(low_constitution_health.health, 70.0) and is_equal_approx(high_constitution_health.health, 90.0), "Constitution changes the actual damage from the same harmful food")


	weak_strength_meeple.free()
	strong_strength_meeple.free()
	world.free()
	if failures.is_empty():
		print("HEADLESS TESTS PASSED")
		quit(0)
	else:
		push_error("%d headless test(s) failed" % failures.size())
		quit(1)
