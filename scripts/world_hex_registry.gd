extends RefCounted
## Session-wide cell discovery and shared active ownership.
## This registry stores identities only; it does not create terrain or scene nodes.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var discovered_cells: Dictionary = {}
var active_owners: Dictionary = {}


## footprints maps stable Meeple IDs to Array[Vector2i] cells currently owned.
## Reconciliation replaces live ownership but never erases discovery history.
func reconcile_active_footprints(footprints: Dictionary) -> void:
	var next_owners: Dictionary = {}
	for owner_id_variant in footprints:
		var owner_id := str(owner_id_variant)
		var cells: Array = footprints[owner_id_variant]
		for cell_variant in cells:
			if not cell_variant is Vector2i:
				continue
			var cell: Vector2i = cell_variant
			var id := WorldHexGridScript.cell_id(cell)
			if not next_owners.has(id):
				next_owners[id] = {}
			next_owners[id][owner_id] = true
			discovered_cells[id] = cell
	active_owners = next_owners


func mark_discovered(cell: Vector2i) -> void:
	discovered_cells[WorldHexGridScript.cell_id(cell)] = cell


func get_cell_state(cell: Vector2i) -> String:
	var id := WorldHexGridScript.cell_id(cell)
	if active_owners.has(id) and not active_owners[id].is_empty():
		return "active"
	if discovered_cells.has(id):
		return "remembered"
	return "unknown"


func get_active_owner_ids(cell: Vector2i) -> Array[String]:
	var result: Array[String] = []
	var owners: Dictionary = active_owners.get(WorldHexGridScript.cell_id(cell), {})
	for owner_id in owners:
		result.append(str(owner_id))
	result.sort()
	return result


func get_discovered_cell_count() -> int:
	return discovered_cells.size()


func get_active_cell_count() -> int:
	return active_owners.size()
