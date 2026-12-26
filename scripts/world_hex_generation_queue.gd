extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.
##
## Priority is calculated once when a request enters the queue, using the
## current Meeple centers. Existing requests retain their enqueue-time
## priority; moving Meeples never triggers a full pending-queue rebuild.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var pending: Dictionary = {}
var _ordered_buckets: Array = []
var _ordered_distance_index := 0
var _ordered_bucket_index := 0
var _ordered_entry_count := 0
var last_priority_insert_usec := 0
var priority_calculation_count := 0
var _next_request_version := 0


func request(cell: Vector2i, active: bool, meeple_centers: Array[Vector2i] = []) -> void:
	var id := WorldHexGridScript.cell_id(cell)
	if pending.has(id):
		var existing: Dictionary = pending[id]
		if bool(existing.get("active", false)) != active:
			existing["active"] = active
			pending[id] = existing
		return

	var priority_started := Time.get_ticks_usec()
	var distance := _distance_to_centers(cell, meeple_centers)
	last_priority_insert_usec = Time.get_ticks_usec() - priority_started
	priority_calculation_count += 1

	_next_request_version += 1
	var version := _next_request_version
	pending[id] = {
		"cell": cell,
		"active": active,
		"version": version,
		"priority_distance": distance
	}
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


## Pop is amortized O(1). Priorities are approximate snapshots from enqueue
## time, avoiding O(queue size × Meeple count) rebuilds whenever Meeples move.
func pop_nearest(_meeple_centers: Array[Vector2i] = []) -> Dictionary:
	if pending.is_empty():
		_clear_order()
		return {}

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

	# All ordered entries were stale. Clear defensively rather than retaining
	# dead bucket storage indefinitely.
	_clear_order()
	return {}


func _distance_to_centers(cell: Vector2i, centers: Array[Vector2i]) -> int:
	if centers.is_empty():
		return 0
	var nearest := 2147483647
	for center in centers:
		nearest = mini(nearest, WorldHexGridScript.hex_distance(cell, center))
	return nearest


func _clear_order() -> void:
	_ordered_buckets.clear()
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
		"priority_calculation_count": priority_calculation_count
	}
