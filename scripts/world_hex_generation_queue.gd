extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var pending: Dictionary = {}
var _ordered_ids: Array[String] = []
var _ordered_centers: Array[Vector2i] = []
var _ordered_index := 0
var _order_dirty := true
var last_order_rebuild_usec := 0
var order_rebuild_count := 0


func request(cell: Vector2i, active: bool) -> void:
	pending[WorldHexGridScript.cell_id(cell)] = {
		"cell": cell,
		"active": active
	}
	_order_dirty = true


func has_request(cell: Vector2i) -> bool:
	return pending.has(WorldHexGridScript.cell_id(cell))


func get_pending_count() -> int:
	return pending.size()


func get_pending_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for request_data in pending.values():
		var cell: Vector2i = request_data["cell"]
		cells.append(cell)
	return cells


## Sort pending work once for a stable set of Meeple centers. Subsequent pops
## are O(1), rather than rescanning the entire pending dictionary per hex.
## A new request or changed center set invalidates the cached ordering.
func pop_nearest(meeple_centers: Array[Vector2i]) -> Dictionary:
	if pending.is_empty():
		_clear_order()
		return {}

	if _order_dirty or meeple_centers != _ordered_centers:
		_rebuild_order(meeple_centers)

	while _ordered_index < _ordered_ids.size():
		var id := _ordered_ids[_ordered_index]
		_ordered_index += 1
		if not pending.has(id):
			continue
		var result: Dictionary = pending[id]
		pending.erase(id)
		return result

	_clear_order()
	return {}


func _rebuild_order(meeple_centers: Array[Vector2i]) -> void:
	var rebuild_started := Time.get_ticks_usec()
	_ordered_ids.clear()
	for id_variant in pending.keys():
		_ordered_ids.append(str(id_variant))
	_ordered_centers = meeple_centers.duplicate()
	_ordered_ids.sort_custom(func(a: String, b: String) -> bool:
		var request_a: Dictionary = pending[a]
		var request_b: Dictionary = pending[b]
		var cell_a: Vector2i = request_a["cell"]
		var cell_b: Vector2i = request_b["cell"]
		var distance_a := _distance_to_centers(cell_a, _ordered_centers)
		var distance_b := _distance_to_centers(cell_b, _ordered_centers)
		if distance_a != distance_b:
			return distance_a < distance_b
		return cell_a.x < cell_b.x or (cell_a.x == cell_b.x and cell_a.y < cell_b.y)
	)
	_ordered_index = 0
	_order_dirty = false
	last_order_rebuild_usec = Time.get_ticks_usec() - rebuild_started
	order_rebuild_count += 1


func _distance_to_centers(cell: Vector2i, centers: Array[Vector2i]) -> int:
	if centers.is_empty():
		return 0
	var nearest := 2147483647
	for center in centers:
		nearest = mini(nearest, WorldHexGridScript.hex_distance(cell, center))
	return nearest


func _clear_order() -> void:
	_ordered_ids.clear()
	_ordered_centers.clear()
	_ordered_index = 0
	_order_dirty = true


func get_diagnostics() -> Dictionary:
	return {
		"pending": pending.size(),
		"ordered_entries": _ordered_ids.size(),
		"ordered_index": _ordered_index,
		"order_dirty": _order_dirty,
		"last_order_rebuild_usec": last_order_rebuild_usec,
		"order_rebuild_count": order_rebuild_count
	}
