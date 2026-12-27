extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.
##
## Each request receives a nearest-Meeple distance when it first enters the
## queue. Existing requests keep that priority while Meeples move; newly
## queued requests are prioritized against the latest centers at the next pop.
## This avoids rebuilding thousands of pending entries every movement update.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var pending: Dictionary = {}
var _ordered_buckets: Array = []
var _new_request_ids: Array[String] = []
var _ordered_distance_index := 0
var _ordered_bucket_index := 0
var _ordered_entry_count := 0
var last_priority_insert_usec := 0
var priority_calculation_count := 0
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
	_new_request_ids.append(id)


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


## Prioritize only requests added since the previous pop, then pop in
## amortized O(1). Movement never triggers a scan of the existing backlog.
func pop_nearest(meeple_centers: Array[Vector2i]) -> Dictionary:
	if pending.is_empty():
		_clear_order()
		return {}

	_prioritize_new_requests(meeple_centers)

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


func _prioritize_new_requests(meeple_centers: Array[Vector2i]) -> void:
	if _new_request_ids.is_empty():
		last_priority_insert_usec = 0
		return

	var started_usec := Time.get_ticks_usec()
	for id in _new_request_ids:
		if not pending.has(id):
			continue
		var request_data: Dictionary = pending[id]
		var cell: Vector2i = request_data["cell"]
		var distance := _distance_to_centers(cell, meeple_centers)
		var version := int(request_data.get("version", -1))
		request_data["priority_distance"] = distance
		pending[id] = request_data
		while _ordered_buckets.size() <= distance:
			_ordered_buckets.append([])
		var bucket: Array = _ordered_buckets[distance]
		bucket.append({"id": id, "version": version})
		_ordered_buckets[distance] = bucket
		_ordered_entry_count += 1
		priority_calculation_count += 1
		# A new request can be closer than the current cursor. Revisit that
		# bucket; stale entries are skipped by their request version.
		if distance < _ordered_distance_index:
			_ordered_distance_index = distance
			_ordered_bucket_index = 0
	_new_request_ids.clear()
	last_priority_insert_usec = Time.get_ticks_usec() - started_usec


func _distance_to_centers(cell: Vector2i, centers: Array[Vector2i]) -> int:
	if centers.is_empty():
		return 0
	var nearest := 2147483647
	for center in centers:
		nearest = mini(nearest, WorldHexGridScript.hex_distance(cell, center))
	return nearest


func _clear_order() -> void:
	_ordered_buckets.clear()
	_new_request_ids.clear()
	_ordered_distance_index = 0
	_ordered_bucket_index = 0
	_ordered_entry_count = 0


func get_diagnostics() -> Dictionary:
	return {
		"pending": pending.size(),
		"ordered_entries": _ordered_entry_count,
		"ordered_distance_buckets": _ordered_buckets.size(),
		"ordered_distance_index": _ordered_distance_index,
		"last_priority_insert_usec": last_priority_insert_usec,
		"priority_calculation_count": priority_calculation_count,
		# Kept for the existing runtime overlay while full rebuilds are removed.
		"last_order_rebuild_usec": 0,
		"order_rebuild_count": 0
	}
