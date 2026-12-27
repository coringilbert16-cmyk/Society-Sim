extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.
##
## Each request receives a nearest-Meeple distance when it first enters the
## queue. Existing requests keep that priority while Meeples move; newly
## queued requests are prioritized against the latest centers at the next pop.
## A binary min-heap keeps selection logarithmic without scanning sparse
## distance buckets or repeatedly walking old queue entries.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var pending: Dictionary = {}
var _priority_heap: Array[Dictionary] = []
var _new_request_ids: Array[String] = []
var _next_request_version := 0
var _next_sequence := 0
var last_priority_insert_usec := 0
var priority_calculation_count := 0
var last_pop_usec := 0
var last_pop_examined_entries := 0
var total_stale_entries_skipped := 0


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


## Prioritize only requests added since the previous pop. Existing requests
## retain their enqueue-time priority, even when Meeples move.
func pop_nearest(meeple_centers: Array[Vector2i]) -> Dictionary:
	var started_usec := Time.get_ticks_usec()
	last_pop_examined_entries = 0
	if pending.is_empty():
		_clear_order()
		last_pop_usec = Time.get_ticks_usec() - started_usec
		return {}

	_prioritize_new_requests(meeple_centers)
	while not _priority_heap.is_empty():
		var entry := _heap_pop()
		last_pop_examined_entries += 1
		var id := str(entry.get("id", ""))
		if not pending.has(id):
			total_stale_entries_skipped += 1
			continue
		var request_data: Dictionary = pending[id]
		if int(request_data.get("version", -1)) != int(entry.get("version", -2)):
			total_stale_entries_skipped += 1
			continue
		pending.erase(id)
		if pending.is_empty():
			_clear_order()
		last_pop_usec = Time.get_ticks_usec() - started_usec
		return request_data

	_clear_order()
	last_pop_usec = Time.get_ticks_usec() - started_usec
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
		_next_sequence += 1
		_heap_push({
			"id": id,
			"version": version,
			"distance": distance,
			"sequence": _next_sequence
		})
		priority_calculation_count += 1
	_new_request_ids.clear()
	last_priority_insert_usec = Time.get_ticks_usec() - started_usec


func _distance_to_centers(cell: Vector2i, centers: Array[Vector2i]) -> int:
	if centers.is_empty():
		return 0
	var nearest := 2147483647
	for center in centers:
		nearest = mini(nearest, WorldHexGridScript.hex_distance(cell, center))
	return nearest


func _heap_push(entry: Dictionary) -> void:
	_priority_heap.append(entry)
	var index := _priority_heap.size() - 1
	while index > 0:
		var parent: int = floori(float(index - 1) / 2.0)
		if not _heap_entry_precedes(_priority_heap[index], _priority_heap[parent]):
			break
		var swap_entry := _priority_heap[parent]
		_priority_heap[parent] = _priority_heap[index]
		_priority_heap[index] = swap_entry
		index = parent


func _heap_pop() -> Dictionary:
	var result: Dictionary = _priority_heap[0]
	var last_entry: Dictionary = _priority_heap.pop_back()
	if _priority_heap.is_empty():
		return result
	_priority_heap[0] = last_entry
	var index := 0
	while true:
		var left := index * 2 + 1
		var right := left + 1
		var smallest := index
		if left < _priority_heap.size() and _heap_entry_precedes(_priority_heap[left], _priority_heap[smallest]):
			smallest = left
		if right < _priority_heap.size() and _heap_entry_precedes(_priority_heap[right], _priority_heap[smallest]):
			smallest = right
		if smallest == index:
			break
		var swap_entry := _priority_heap[index]
		_priority_heap[index] = _priority_heap[smallest]
		_priority_heap[smallest] = swap_entry
		index = smallest
	return result


func _heap_entry_precedes(a: Dictionary, b: Dictionary) -> bool:
	var a_distance := int(a.get("distance", 0))
	var b_distance := int(b.get("distance", 0))
	if a_distance != b_distance:
		return a_distance < b_distance
	return int(a.get("sequence", 0)) < int(b.get("sequence", 0))


func _clear_order() -> void:
	_priority_heap.clear()
	_new_request_ids.clear()


func get_diagnostics() -> Dictionary:
	return {
		"pending": pending.size(),
		"heap_entries": _priority_heap.size(),
		"last_priority_insert_usec": last_priority_insert_usec,
		"priority_calculation_count": priority_calculation_count,
		"last_pop_usec": last_pop_usec,
		"last_pop_examined_entries": last_pop_examined_entries,
		"total_stale_entries_skipped": total_stale_entries_skipped
	}
