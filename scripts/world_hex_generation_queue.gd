extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.
##
## Pending work is grouped into integer-distance buckets. This preserves
## nearest-Meeple-first scheduling without sorting the entire queue or running
## a distance calculation repeatedly inside a comparison callback.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var pending: Dictionary = {}
var _ordered_buckets: Array = []
var _ordered_centers: Array[Vector2i] = []
var _ordered_distance_index := 0
var _ordered_bucket_index := 0
var _ordered_entry_count := 0
var _order_dirty := true
var _order_built := false
var last_order_rebuild_usec := 0
var order_rebuild_count := 0
var _next_request_version := 0


func request(cell: Vector2i, active: bool) -> void:
	var id := WorldHexGridScript.cell_id(cell)
	if pending.has(id):
		var existing: Dictionary = pending[id]
		if bool(existing.get("active", false)) != active:
			existing["active"] = active
			pending[id] = existing
		return
	_next_request_version += 1
	pending[id] = {
		"cell": cell,
		"active": active,
		"version": _next_request_version
	}
	if _order_built and not _order_dirty:
		_insert_ordered_request(id, cell, _next_request_version)
	else:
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


## Rebuild in O(n * Meeple count): calculate each cell's nearest distance once,
## then append it to that distance bucket. Popping work is O(1) amortized.
## Unlike comparison sorting, the rebuild does not repeatedly calculate
## nearest-center distance for the same cell.
func pop_nearest(meeple_centers: Array[Vector2i]) -> Dictionary:
	if pending.is_empty():
		_clear_order()
		return {}

	if _order_dirty or meeple_centers != _ordered_centers:
		_rebuild_order(meeple_centers)

	while _ordered_distance_index < _ordered_buckets.size():
		var bucket: Array = _ordered_buckets[_ordered_distance_index]
		while _ordered_bucket_index < bucket.size():
			var bucket_entry: Dictionary = bucket[_ordered_bucket_index]
			_ordered_bucket_index += 1
			var id := str(bucket_entry.get("id", ""))
			if not pending.has(id):
				continue
			var result: Dictionary = pending[id]
			if int(result.get("version", -1)) != int(bucket_entry.get("version", -2)):
				continue
			pending.erase(id)
			return result
		_ordered_distance_index += 1
		_ordered_bucket_index = 0

	_clear_order()
	return {}


func _insert_ordered_request(id: String, cell: Vector2i, version: int) -> void:
	var distance := _distance_to_centers(cell, _ordered_centers)
	while _ordered_buckets.size() <= distance:
		_ordered_buckets.append([])
	var bucket: Array = _ordered_buckets[distance]
	bucket.append({"id": id, "version": version})
	_ordered_buckets[distance] = bucket
	_ordered_entry_count += 1
	# A newly queued cell can be closer than the current cursor. Revisit that
	# bucket; stale IDs are skipped because popped requests leave pending.
	if distance < _ordered_distance_index:
		_ordered_distance_index = distance
		_ordered_bucket_index = 0


func _rebuild_order(meeple_centers: Array[Vector2i]) -> void:
	var rebuild_started := Time.get_ticks_usec()
	_ordered_buckets.clear()
	_ordered_centers = meeple_centers.duplicate()
	_ordered_entry_count = 0
	for id_variant in pending.keys():
		var id := str(id_variant)
		var request_data: Dictionary = pending[id]
		var cell: Vector2i = request_data["cell"]
		var distance := _distance_to_centers(cell, _ordered_centers)
		while _ordered_buckets.size() <= distance:
			_ordered_buckets.append([])
		var bucket: Array = _ordered_buckets[distance]
		bucket.append({"id": id, "version": int(request_data.get("version", -1))})
		_ordered_buckets[distance] = bucket
		_ordered_entry_count += 1
	_ordered_distance_index = 0
	_ordered_bucket_index = 0
	_order_dirty = false
	_order_built = true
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
	_ordered_buckets.clear()
	_ordered_centers.clear()
	_ordered_distance_index = 0
	_ordered_bucket_index = 0
	_ordered_entry_count = 0
	_order_dirty = true
	_order_built = false


func get_diagnostics() -> Dictionary:
	return {
		"pending": pending.size(),
		"ordered_entries": _ordered_entry_count,
		"ordered_distance_buckets": _ordered_buckets.size(),
		"ordered_distance_index": _ordered_distance_index,
		"order_dirty": _order_dirty,
		"order_built": _order_built,
		"last_order_rebuild_usec": last_order_rebuild_usec,
		"order_rebuild_count": order_rebuild_count
	}
