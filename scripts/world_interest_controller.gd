extends RefCounted
## Owns canonical hex discovery and Meeple interest reconciliation.
## Returns only state transitions; it never creates scene nodes or render meshes.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const WorldHexRegistryScript = preload("res://scripts/world_hex_registry.gd")

var registry: RefCounted = WorldHexRegistryScript.new()
var last_meeple_centers: Dictionary = {}


func reconcile_meeples(meeples: Array, reveal_radius: int) -> Dictionary:
	var current_centers: Dictionary = {}
	for meeple_variant in meeples:
		if not meeple_variant is Node3D or not is_instance_valid(meeple_variant):
			continue
		var meeple := meeple_variant as Node3D
		var stable_id := str(meeple.get_meta("discovery_instance_id", meeple.name))
		var world_position := meeple.global_position if meeple.is_inside_tree() else meeple.position
		current_centers[stable_id] = WorldHexGridScript.world_to_hex(world_position)
	if current_centers == last_meeple_centers:
		return {}
	var footprints: Dictionary = {}
	for owner_id in current_centers:
		var center: Vector2i = current_centers[owner_id]
		footprints[owner_id] = WorldHexGridScript.hex_footprint(center, reveal_radius)
	last_meeple_centers = current_centers.duplicate()
	return registry.call("reconcile_active_footprints", footprints)


func get_cell_state(cell: Vector2i) -> String:
	return str(registry.call("get_cell_state", cell))


func get_discovered_cell_count() -> int:
	return int(registry.call("get_discovered_cell_count"))


func get_active_cell_count() -> int:
	return int(registry.call("get_active_cell_count"))


func get_active_owner_ids(cell: Vector2i) -> Array[String]:
	return registry.call("get_active_owner_ids", cell)


func get_discovered_cells() -> Array[Vector2i]:
	return registry.call("get_discovered_cells")


func get_active_cells() -> Array[Vector2i]:
	return registry.call("get_active_cells")
