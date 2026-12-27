extends RefCounted
## Pending per-hex visibility work. Requests are coalesced by cell so the
## latest desired state wins while a cell is waiting for its generation turn.
##
## Activations and deactivations use separate nearest-first heaps. A small
## weighted service rule prevents old deactivations from blocking newly
## visible terrain, while ensuring cleanup continues during ongoing movement.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const MAX_CONSECUTIVE_ACTIVATIONS := 3

var pending: Dictionary = {}
var _activation_heap: Array[Dictionary] = []
var _deactivation_heap: Array[Dictionary] = []
var _new_request_ids: Array[String] = []
var _new_request_id_set: Dictionary = {}
var _next_request_version := 0
var _next_sequence := 0
var _consecutive_activations := 0
var last_priority_insert_usec := 0
var priority_calculation_count := 0
var last_pop_usec := 0
var last_pop_examined_entries := 0
var total_stale_entries_skipped := 0
var total_requests_added := 0
var total_requests_retargeted := 0
var total_requests_processed_activations := 0
var total_requests_processed_deactivations := 0
var maximum_pending_count := 0


func request(cell: Vector2i, active: bool) -> void:
	var id := WorldHexGridScript.cell_id(cell)
	if pending.has(id):
		var existing: Dictionary = pending[id]
		if bool(existing.get("active", false)) == active:
			return
		existing["active"] = active
		total_requests_retargeted += 1
		_next_request_version += 1
		existing["version"] = _next_request_version
		pending[id] = existing
		_queue_for_priority(id)
		return

	total_requests_added += 1
	_next_request_version += 1
	pending[id] = {
		"cell": cell,
		"active": active,
		"version": _next_request_version
	}
	maximum_pending_count = maxi(maximum_pending_count, pending.size())
	_queue_for_priority(id)


func _queue_for_priority(id: String) -> void:
	if _new_request_id_set.has(id):
		return
	_new_request_id_set[id] = true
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


## Prioritize only requests added or changed since the previous pop.
## Existing requests keep their enqueue-time distance as Meeples move.
func pop_nearest(meeple_centers: Array[Vector2i]) -> Dictionary:
	var started_usec := Time.get_ticks_usec()
	last_pop_examined_entries = 0
	if pending.is_empty():
		_clear_order()
		last_pop_usec = Time.get_ticks_usec() - started_usec
		return {}

	_prioritize_new_requests(meeple_centers)
	while not _activation_heap.is_empty() or not _deactivation_heap.is_empty():
		var choose_deactivation := (
			not _deactivation_heap.is_empty()
			and (_activation_heap.is_empty() or _consecutive_activations >= MAX_CONSECUTIVE_ACTIVATIONS)
		)
		var entry: Dictionary = _heap_pop(_deactivation_heap if choose_deactivation else _activation_heap)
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
		if bool(request_data.get("active", false)):
			total_requests_processed_activations += 1
			_consecutive_activations += 1
		else:
			total_requests_processed_deactivations += 1
			_consecutive_activations = 0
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
		_new_request_id_set.erase(id)
		if not pending.has(id):
			continue
		var request_data: Dictionary = pending[id]
		var cell: Vector2i = request_data["cell"]
		var distance := _distance_to_centers(cell, meeple_centers)
		var version := int(request_data.get("version", -1))
		request_data["priority_distance"] = distance
		pending[id] = request_data
		_next_sequence += 1
		var entry := {
			"id": id,
			"version": version,
			"distance": distance,
			"sequence": _next_sequence
		}
		if bool(request_data.get("active", false)):
			_heap_push(_activation_heap, entry)
		else:
			_heap_push(_deactivation_heap, entry)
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


func _heap_push(heap: Array[Dictionary], entry: Dictionary) -> void:
	heap.append(entry)
	var index := heap.size() - 1
	while index > 0:
		var parent: int = floori(float(index - 1) / 2.0)
		if not _heap_entry_precedes(heap[index], heap[parent]):
			break
		var swap_entry := heap[parent]
		heap[parent] = heap[index]
		heap[index] = swap_entry
		index = parent


func _heap_pop(heap: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = heap[0]
	var last_entry: Dictionary = heap.pop_back()
	if heap.is_empty():
		return result
	heap[0] = last_entry
	var index := 0
	while true:
		var left := index * 2 + 1
		var right := left + 1
		var smallest := index
		if left < heap.size() and _heap_entry_precedes(heap[left], heap[smallest]):
			smallest = left
		if right < heap.size() and _heap_entry_precedes(heap[right], heap[smallest]):
			smallest = right
		if smallest == index:
			break
		var swap_entry := heap[index]
		heap[index] = heap[smallest]
		heap[smallest] = swap_entry
		index = smallest
	return result


func _heap_entry_precedes(a: Dictionary, b: Dictionary) -> bool:
	var a_distance := int(a.get("distance", 0))
	var b_distance := int(b.get("distance", 0))
	if a_distance != b_distance:
		return a_distance < b_distance
	return int(a.get("sequence", 0)) < int(b.get("sequence", 0))


func _clear_order() -> void:
	_activation_heap.clear()
	_deactivation_heap.clear()
	_new_request_ids.clear()
	_new_request_id_set.clear()
	_consecutive_activations = 0


func get_diagnostics() -> Dictionary:
	var pending_activations := 0
	var pending_deactivations := 0
	for request_data in pending.values():
		if bool(request_data.get("active", false)):
			pending_activations += 1
		else:
			pending_deactivations += 1
	return {
		"pending": pending.size(),
		"pending_activations": pending_activations,
		"pending_deactivations": pending_deactivations,
		"activation_heap_entries": _activation_heap.size(),
		"deactivation_heap_entries": _deactivation_heap.size(),
		"last_priority_insert_usec": last_priority_insert_usec,
		"priority_calculation_count": priority_calculation_count,
		"last_pop_usec": last_pop_usec,
		"last_pop_examined_entries": last_pop_examined_entries,
		"total_stale_entries_skipped": total_stale_entries_skipped,
		"total_requests_added": total_requests_added,
		"total_requests_retargeted": total_requests_retargeted,
		"total_requests_processed_activations": total_requests_processed_activations,
		"total_requests_processed_deactivations": total_requests_processed_deactivations,
		"maximum_pending_count": maximum_pending_count
	}
