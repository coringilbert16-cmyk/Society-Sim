extends RefCounted
## Schedules hex activation/deactivation work by nearest Meeple interest.
## A time budget limits how many heterogeneous cell operations begin per frame.

const WorldHexGenerationQueueScript = preload("res://scripts/world_hex_generation_queue.gd")

var hex_queue: RefCounted = WorldHexGenerationQueueScript.new()


func request(cell: Vector2i, active: bool, meeple_centers: Array[Vector2i] = []) -> void:
	hex_queue.call("request", cell, active, meeple_centers)


func get_pending_count() -> int:
	return int(hex_queue.call("get_pending_count"))


func get_pending_cells() -> Array[Vector2i]:
	return hex_queue.call("get_pending_cells")


func process_budget(
	meeple_centers: Array[Vector2i],
	budget_usec: int,
	maximum_requests: int,
	request_handler: Callable
) -> Dictionary:
	var started_usec := Time.get_ticks_usec()
	var processed := 0
	var deferred_by_budget := false
	var queue_pop_usec := 0
	var handler_usec := 0
	var maximum_handler_usec := 0
	var safe_budget := maxi(1, budget_usec)
	var safe_maximum := maxi(1, maximum_requests)
	while processed < safe_maximum:
		# Always permit one indivisible operation so the queue cannot starve.
		# After that, do not begin another operation once the time budget expires.
		if processed > 0 and Time.get_ticks_usec() - started_usec >= safe_budget:
			deferred_by_budget = true
			break
		var pop_started := Time.get_ticks_usec()
		var request_data: Dictionary = hex_queue.call("pop_nearest", meeple_centers)
		queue_pop_usec += Time.get_ticks_usec() - pop_started
		if request_data.is_empty():
			break
		var handler_started := Time.get_ticks_usec()
		request_handler.call(request_data)
		var one_handler_usec := Time.get_ticks_usec() - handler_started
		handler_usec += one_handler_usec
		maximum_handler_usec = maxi(maximum_handler_usec, one_handler_usec)
		processed += 1
	var elapsed_usec := Time.get_ticks_usec() - started_usec
	return {
		"processed": processed,
		"remaining": get_pending_count(),
		"elapsed_usec": elapsed_usec,
		"deferred_by_budget": deferred_by_budget,
		"queue_pop_usec": queue_pop_usec,
		"handler_usec": handler_usec,
		"maximum_handler_usec": maximum_handler_usec,
		"queue_diagnostics": hex_queue.call("get_diagnostics")
	}
