extends SceneTree

const BisonMobScript = preload("res://scripts/wildlife/bison_mob.gd")
const TerrainRendererScript = preload("res://scripts/world_hex_terrain_renderer.gd")

var failures: Array[String] = []


class TestWorld:
	extends Node3D

	func get_terrain_height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)


func _run_tests() -> void:
	var world := TestWorld.new()
	root.add_child(world)
	var bison_nodes: Array[Node3D] = BisonMobScript.spawn_pack(world, world, Vector3.ZERO, 481516)
	_check(bison_nodes.size() == 5, "wildlife spawns in packs of exactly five bison")
	var all_rigged := true
	var all_have_collision := true
	var all_start_visible := true
	for bison in bison_nodes:
		_check(bison.is_in_group("bison") and bison.is_in_group("wildlife"), "each spawned animal registers as wildlife")
		_check(bison.is_in_group("terrain_discovered_wildlife"), "each bison uses the shared terrain-discovery visibility group")
		_check(bison.collision_layer == 2 and bison.collision_mask == 2, "bison have mutual physical collision enabled")
		var body_collision := bison.get_node_or_null("BodyCollision") as CollisionShape3D
		all_have_collision = all_have_collision and body_collision != null and body_collision.shape is CapsuleShape3D
		all_start_visible = all_start_visible and bison.visible
		var model := bison.get_node_or_null("BisonModel") as Node3D
		if model == null:
			all_rigged = false
		else:
			all_rigged = all_rigged and (model is Skeleton3D or not model.find_children("*", "Skeleton3D", true, false).is_empty())
	_check(all_have_collision, "every bison has a capsule-shaped hard body")
	_check(all_start_visible, "bison visuals do not start with an independent illumination hide state")
	_check(all_rigged, "the bison GLB loads its skeletal rig")
	var minimum_separation := INF
	for i in range(bison_nodes.size()):
		for j in range(i + 1, bison_nodes.size()):
			minimum_separation = minf(minimum_separation, bison_nodes[i].global_position.distance_to(bison_nodes[j].global_position))
	_check(minimum_separation > BisonMobScript.BODY_RADIUS_METRES * 2.0, "pack spawn positions do not overlap body collision radii")
	var bison_cell: Vector2i = TerrainRendererScript.GRID.world_to_hex(bison_nodes[0].global_position)
	var bison_cell_id: String = TerrainRendererScript.GRID.cell_id(bison_cell)
	var remembered_state: Dictionary = {}
	remembered_state[bison_cell_id] = {"cell": bison_cell, "remembered": true}
	var active_state: Dictionary = {}
	active_state[bison_cell_id] = {"cell": bison_cell, "remembered": false}
	var unknown_visibility: Dictionary = TerrainRendererScript._get_wildlife_terrain_visibility(bison_nodes[0].global_position, {})
	var remembered_visibility: Dictionary = TerrainRendererScript._get_wildlife_terrain_visibility(bison_nodes[0].global_position, remembered_state)
	var active_visibility: Dictionary = TerrainRendererScript._get_wildlife_terrain_visibility(bison_nodes[0].global_position, active_state)
	_check(not bool(unknown_visibility.visible), "bison remain hidden over undiscovered terrain")
	_check(bool(remembered_visibility.visible) and is_equal_approx(float(remembered_visibility.brightness), 0.42), "bison remain visible but dim over remembered terrain")
	_check(bool(active_visibility.visible) and is_equal_approx(float(active_visibility.brightness), 1.0), "bison are fully visible over active terrain")
	world.queue_free()
	if failures.is_empty():
		print("BISON WILDLIFE INTEGRATION TESTS PASSED")
		quit(0)
	else:
		push_error("%d bison wildlife integration test(s) failed" % failures.size())
		quit(1)
