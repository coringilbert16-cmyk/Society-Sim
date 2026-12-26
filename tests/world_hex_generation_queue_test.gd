extends SceneTree

const QueueScript = preload("res://scripts/world_hex_generation_queue.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var queue: RefCounted = QueueScript.new()
	var initial_centers: Array[Vector2i] = [Vector2i.ZERO]
	queue.call("request", Vector2i(0, 0), true, initial_centers)
	queue.call("request", Vector2i(10, 0), true, initial_centers)
	queue.call("request", Vector2i(20, 0), true, initial_centers)

	var first: Dictionary = queue.call("pop_nearest", initial_centers)
	if first.is_empty() or first["cell"] != Vector2i(0, 0):
		_fail("The queue did not select the closest initial request first.")
		return
	var initial_diagnostics: Dictionary = queue.call("get_diagnostics")
	if int(initial_diagnostics.get("priority_calculation_count", 0)) != 3:
		_fail("Each new request should receive exactly one enqueue-time priority calculation.")
		return

	# Moving the Meeple must not trigger a rebuild/reprioritization pass over
	# every pending request. Existing work keeps its enqueue-time priority.
	var moved_centers: Array[Vector2i] = [Vector2i(20, 0)]
	var second: Dictionary = queue.call("pop_nearest", moved_centers)
	if second.is_empty() or second["cell"] != Vector2i(10, 0):
		_fail("Existing requests did not retain their enqueue-time priority.")
		return
	var third: Dictionary = queue.call("pop_nearest", moved_centers)
	if third.is_empty() or third["cell"] != Vector2i(20, 0):
		_fail("The queue failed to return the final pending request.")
		return
	var final_diagnostics: Dictionary = queue.call("get_diagnostics")
	if int(final_diagnostics.get("priority_calculation_count", 0)) != 3:
		_fail("Meeple movement unexpectedly recalculated priorities for queued requests.")
		return

	queue.call("request", Vector2i(19, 0), true, moved_centers)
	queue.call("request", Vector2i(30, 0), true, moved_centers)
	var newly_queued_nearest: Dictionary = queue.call("pop_nearest", moved_centers)
	if newly_queued_nearest.is_empty() or newly_queued_nearest["cell"] != Vector2i(19, 0):
		_fail("New requests were not prioritized using the latest Meeple centers.")
		return

	print("PASS: world hex generation queue enqueue-time priority tests")
	quit(0)


func _fail(message: String) -> void:
	push_error("FAIL: %s" % message)
	quit(1)
