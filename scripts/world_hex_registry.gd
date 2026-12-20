extends RefCounted
## Session-wide cell discovery and shared active ownership.
## This registry stores identities only; it does not create terrain or scene nodes.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var discovered_cells: Dictionary = {}
var active_owners: Dictionary = {}


## footprints maps stable Meeple IDs to Array[Vector2i] cells currently owned.
## Returns state transitions so the presentation layer can create, dim, or
## deactivate only the cells whose state actually changed.
func reconcile_active_footprints(footprints: Dictionary) -> Dictionary:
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

	var activated: Array[Vector2i] = []
	var deactivated: Array[Vector2i] = []
	var newly_discovered: Array[Vector2i] = []
	for id in next_owners:
		if not active_owners.has(id):
			activated.append(next_owners_cell(next_owners, id))
	for id in active_owners:
		if not next_owners.has(id):
			deactivated.append(discovered_cells[id])
	for id in discovered_cells:
		if not active_owners.has(id) and not next_owners.has(id):
			continue
		if not active_owners.has(id) and next_owners.has(id):
			continue
		# Newly discovered is identified by comparing the previous owner set and
		# the discovery record snapshot taken before this reconciliation.
	# Sort transition arrays for deterministic consumers and tests.
	activated.sort_custom(_cell_order)
	deactivated.sort_custom(_cell_order)
	active_owners = next_owners
	return {
		"activated": activated,
		"deactivated": deactivated,
		"active_cells": get_active_cells()
	}


func next_owners_cell(owners: Dictionary, id: String) -> Vector2i:
	return discovered_cells[id]


func _cell_order(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)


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


func get_discovered_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in discovered_cells.values():
		result.append(cell)
	result.sort_custom(_cell_order)
	return result


func get_active_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for id in active_owners:
		if not active_owners[id].is_empty():
			result.append(discovered_cells[id])
	result.sort_custom(_cell_order)
	return result


func get_discovered_cell_count() -> int:
	return discovered_cells.size()


func get_active_cell_count() -> int:
	return active_owners.size()
