extends SceneTree

const QueueScript = preload("res://scripts/world_hex_generation_queue.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var queue: RefCounted = QueueScript.new()
	var initial_centers: Array[Vector2i] = [Vector2i.ZERO]
	queue.call("request", Vector2i(0, 0), true)
	queue.call("request", Vector2i(10, 0), true)
	queue.call("request", Vector2i(20, 0), true)

	var first: Dictionary = queue.call("pop_nearest", initial_centers)
	if first.is_empty() or first["cell"] != Vector2i(0, 0):
		_fail("The heap did not select the closest initial request first.")
		return
	var initial_diagnostics: Dictionary = queue.call("get_diagnostics")
	if int(initial_diagnostics.get("priority_calculation_count", 0)) != 3:
		_fail("Each new request should receive exactly one enqueue-time priority calculation.")
		return

	# Moving the Meeple must not reprioritize existing pending requests.
	var moved_centers: Array[Vector2i] = [Vector2i(20, 0)]
	var second: Dictionary = queue.call("pop_nearest", moved_centers)
	if second.is_empty() or second["cell"] != Vector2i(10, 0):
		_fail("Existing requests did not retain their enqueue-time priority.")
		return
	var third: Dictionary = queue.call("pop_nearest", moved_centers)
	if third.is_empty() or third["cell"] != Vector2i(20, 0):
		_fail("The heap failed to return the final pending request.")
		return
	var final_diagnostics: Dictionary = queue.call("get_diagnostics")
	if int(final_diagnostics.get("priority_calculation_count", 0)) != 3:
		_fail("Meeple movement unexpectedly recalculated priorities for queued requests.")
		return

	# A coalesced request must preserve its place in the heap while the latest
	# desired state wins when it is eventually processed.
	queue.call("request", Vector2i(5, 0), true)
	queue.call("request", Vector2i(8, 0), true)
	queue.call("request", Vector2i(5, 0), false)
	var coalesced_centers: Array[Vector2i] = [Vector2i(5, 0)]
	var coalesced: Dictionary = queue.call("pop_nearest", coalesced_centers)
	if coalesced.is_empty() or coalesced["cell"] != Vector2i(5, 0) or bool(coalesced["active"]):
		_fail("Coalescing did not preserve the latest desired state.")
		return
	var remaining_centers: Array[Vector2i] = [Vector2i(8, 0)]
	var remaining: Dictionary = queue.call("pop_nearest", remaining_centers)
	if remaining.is_empty() or remaining["cell"] != Vector2i(8, 0):
		_fail("The heap lost a second request while coalescing the first.")
		return

	# Stress a large pending set and verify every request is returned exactly once.
	var expected := {}
	for i in range(1000):
		var cell := Vector2i(i - 500, (i * 7) % 31)
		queue.call("request", cell, true)
		expected[str(cell)] = true
	var stress_centers: Array[Vector2i] = [Vector2i.ZERO]
	var consumed := {}
	while int(queue.call("get_pending_count")) > 0:
		var request_data: Dictionary = queue.call("pop_nearest", stress_centers)
		if request_data.is_empty():
			_fail("The heap stopped before all queued requests were returned.")
			return
		var id := str(request_data["cell"])
		if consumed.has(id):
			_fail("The heap returned a queued cell more than once.")
			return
		consumed[id] = true
	if consumed.size() != expected.size():
		_fail("The heap did not return the complete stress-test request set.")
		return
	for id in expected:
		if not consumed.has(id):
			_fail("The heap omitted a queued cell.")
			return

	print("PASS: world hex generation queue heap and coalescing tests")
	quit(0)


func _fail(message: String) -> void:
	push_error("FAIL: %s" % message)
	quit(1)
