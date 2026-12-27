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

	# Coalescing must preserve the latest desired state.
	queue.call("request", Vector2i(5, 0), true)
	queue.call("request", Vector2i(8, 0), true)
	queue.call("request", Vector2i(5, 0), false)
	var coalesced_centers: Array[Vector2i] = [Vector2i(5, 0)]
	var coalesced: Dictionary = queue.call("pop_nearest", coalesced_centers)
	if coalesced.is_empty() or coalesced["cell"] != Vector2i(8, 0) or not bool(coalesced["active"]):
		_fail("The activation heap did not prioritize the still-active request.")
		return
	var remaining_centers: Array[Vector2i] = [Vector2i(5, 0)]
	var remaining: Dictionary = queue.call("pop_nearest", remaining_centers)
	if remaining.is_empty() or remaining["cell"] != Vector2i(5, 0) or bool(remaining["active"]):
		_fail("Coalescing did not preserve the latest desired state.")
		return

	# Newly visible terrain must not wait behind old deactivation requests.
	queue.call("request", Vector2i(0, 0), false)
	queue.call("request", Vector2i(20, 0), true)
	var active_first: Dictionary = queue.call("pop_nearest", initial_centers)
	if active_first.is_empty() or active_first["cell"] != Vector2i(20, 0) or not bool(active_first["active"]):
		_fail("A deactivation request blocked a newly visible activation.")
		return
	var deactivate_second: Dictionary = queue.call("pop_nearest", initial_centers)
	if deactivate_second.is_empty() or deactivate_second["cell"] != Vector2i(0, 0) or bool(deactivate_second["active"]):
		_fail("The scheduler did not service a pending deactivation after activations drained.")
		return

	# A request that changes direction must invalidate its old heap entry.
	queue.call("request", Vector2i(10, 0), false)
	queue.call("request", Vector2i(15, 0), true)
	queue.call("request", Vector2i(10, 0), true)
	var updated_centers: Array[Vector2i] = [Vector2i(10, 0)]
	var updated: Dictionary = queue.call("pop_nearest", updated_centers)
	if updated.is_empty() or updated["cell"] != Vector2i(10, 0) or not bool(updated["active"]):
		_fail("A coalesced activation retained its stale deactivation priority.")
		return
	var next_active: Dictionary = queue.call("pop_nearest", updated_centers)
	if next_active.is_empty() or next_active["cell"] != Vector2i(15, 0) or not bool(next_active["active"]):
		_fail("A stale heap entry consumed or duplicated a pending request.")
		return

	# Verify deactivations continue to receive service during sustained activation.
	queue.call("request", Vector2i(-20, 0), false)
	for i in range(4):
		queue.call("request", Vector2i(30 + i, 0), true)
	var fairness_centers: Array[Vector2i] = [Vector2i(30, 0)]
	for i in range(3):
		var activation: Dictionary = queue.call("pop_nearest", fairness_centers)
		if activation.is_empty() or not bool(activation["active"]):
			_fail("An activation was not selected during the activation service window.")
			return
	var fair_deactivation: Dictionary = queue.call("pop_nearest", fairness_centers)
	if fair_deactivation.is_empty() or bool(fair_deactivation["active"]):
		_fail("Deactivation service starved behind sustained activation requests.")
		return
	var final_activation: Dictionary = queue.call("pop_nearest", fairness_centers)
	if final_activation.is_empty() or not bool(final_activation["active"]):
		_fail("The queue did not resume activation service after a deactivation.")
		return

	# Repeated retargeting must not let stale heap entries grow without bound.
	queue.call("request", Vector2i(77, 0), true)
	queue.call("request", Vector2i(0, 0), true)
	var churn_sentinel: Dictionary = queue.call("pop_nearest", initial_centers)
	if churn_sentinel.is_empty() or churn_sentinel["cell"] != Vector2i(0, 0):
		_fail("Could not establish a prioritized heap entry for the compaction test.")
		return
	for i in range(200):
		queue.call("request", Vector2i(77, 0), i % 2 == 0)
		queue.call("request", Vector2i(0, 0), true)
		var churn_sentinel_next: Dictionary = queue.call("pop_nearest", initial_centers)
		if churn_sentinel_next.is_empty() or churn_sentinel_next["cell"] != Vector2i(0, 0):
			_fail("The queue did not prioritize the nearby sentinel during repeated retargeting.")
			return
	var churn_diagnostics: Dictionary = queue.call("get_diagnostics")
	if int(churn_diagnostics.get("pending_activations", -1)) + int(churn_diagnostics.get("pending_deactivations", -1)) != int(churn_diagnostics.get("pending", -2)):
		_fail("Incremental pending-state counters do not match the queue size.")
		return
	if int(churn_diagnostics.get("activation_heap_entries", 0)) + int(churn_diagnostics.get("deactivation_heap_entries", 0)) > 128:
		_fail("Stale heap compaction did not bound repeated-retarget growth.")
		return
	var churn_result: Dictionary = queue.call("pop_nearest", initial_centers)
	if churn_result.is_empty() or bool(churn_result.get("active", true)):
		_fail("Heap compaction lost the latest desired state for a retargeted request.")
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

	var final_diagnostics: Dictionary = queue.call("get_diagnostics")
	var processed_total := int(final_diagnostics.get("total_requests_processed_activations", 0)) + int(final_diagnostics.get("total_requests_processed_deactivations", 0))
	if processed_total != int(final_diagnostics.get("total_requests_added", -1)):
		_fail("Cumulative processed queue counters did not balance newly added requests.")
		return
	if int(final_diagnostics.get("total_requests_retargeted", 0)) <= 0:
		_fail("Cumulative queue diagnostics did not record coalesced state changes.")
		return
	if int(final_diagnostics.get("maximum_pending_count", 0)) < 1000:
		_fail("Cumulative queue diagnostics did not retain the maximum backlog.")
		return

	print("PASS: world hex generation queue priority, fairness, coalescing, and cumulative diagnostics tests")
	quit(0)


func _fail(message: String) -> void:
	push_error("FAIL: %s" % message)
	quit(1)
