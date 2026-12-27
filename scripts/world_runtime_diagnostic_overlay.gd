extends Node

const RUNTIME_DIAGNOSTIC_INTERVAL := 20.0

var world: Node
var runtime_diagnostic_clock := RUNTIME_DIAGNOSTIC_INTERVAL
var diagnostic_label: Label
var interval_frame_count := 0
var interval_fps_total := 0.0
var interval_fps_min := 100000.0
var interval_fps_max := 0.0
var interval_started_msec := 0
var previous_queue_counters: Dictionary = {}
var previous_timing_totals: Dictionary = {}


func configure(world_node: Node) -> void:
	world = world_node


func _ready() -> void:
	interval_started_msec = Time.get_ticks_msec()
	var canvas := CanvasLayer.new()
	canvas.name = "RuntimeDiagnosticOverlay"
	canvas.layer = 100
	canvas.add_to_group("hud_overlay")
	add_child(canvas)
	diagnostic_label = Label.new()
	diagnostic_label.name = "RuntimeDiagnosticText"
	diagnostic_label.position = Vector2(16.0, 16.0)
	diagnostic_label.add_theme_font_size_override("font_size", 14)
	diagnostic_label.add_theme_color_override("font_color", Color(1.0, 0.2, 1.0))
	diagnostic_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	diagnostic_label.add_theme_constant_override("shadow_offset_x", 2)
	diagnostic_label.add_theme_constant_override("shadow_offset_y", 2)
	canvas.add_child(diagnostic_label)


func _process(delta: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	if diagnostic_label == null or not is_instance_valid(diagnostic_label):
		return

	var fps := float(Engine.get_frames_per_second())
	interval_frame_count += 1
	interval_fps_total += fps
	interval_fps_min = minf(interval_fps_min, fps)
	interval_fps_max = maxf(interval_fps_max, fps)

	runtime_diagnostic_clock -= delta
	if runtime_diagnostic_clock > 0.0:
		return
	runtime_diagnostic_clock = RUNTIME_DIAGNOSTIC_INTERVAL
	_emit_interval_snapshot()


func _emit_interval_snapshot() -> void:
	var diagnostics: Dictionary = world.call("get_performance_diagnostics")
	var live_meeples := world.get_tree().get_nodes_in_group("meeple")
	var perceivable_nodes := world.get_tree().get_nodes_in_group("perceivable")
	var renderer_data: Dictionary = diagnostics.get("terrain_rendering", {})
	var world_data: Dictionary = world.call("get_hex_visibility_diagnostics")
	var timing_data: Dictionary = diagnostics.get("timings", {})
	var scheduler_data: Dictionary = diagnostics.get("streaming_scheduler", {})
	var queue_data: Dictionary = scheduler_data.get("queue_diagnostics", {})
	var performance_metrics: Dictionary = world.get("performance_metrics")
	var spread: Dictionary = world.call("_get_meeple_spread_diagnostics")
	var elapsed_seconds := maxf(float(Time.get_ticks_msec() - interval_started_msec) / 1000.0, 0.001)
	var fps_average := interval_fps_total / float(maxi(1, interval_frame_count))
	var queue_added := _counter_delta(queue_data, "total_requests_added")
	var queue_retargeted := _counter_delta(queue_data, "total_requests_retargeted")
	var queue_activated := _counter_delta(queue_data, "total_requests_processed_activations")
	var queue_deactivated := _counter_delta(queue_data, "total_requests_processed_deactivations")
	var stale_skipped := _counter_delta(queue_data, "total_stale_entries_skipped")
	var backlog_delta := int(queue_data.get("pending", 0)) - int(previous_queue_counters.get("pending", 0))
	var snapshot := "RUNTIME 20S t=%.1fs fps_avg=%.1f fps_min=%.0f fps_max=%.0f frames=%d nodes=%d meeples=%d perceivable=%d indexed=%d buckets=%d visible_objects=%d vision_scans=%d candidates=%d slowest_scan_ms=%.2f" % [
		Time.get_ticks_msec() / 1000.0,
		fps_average,
		interval_fps_min if interval_frame_count > 0 else 0.0,
		interval_fps_max,
		interval_frame_count,
		world.get_tree().get_node_count(),
		live_meeples.size(),
		perceivable_nodes.size(),
		int(diagnostics.get("active_perceivable_objects", 0)),
		int(diagnostics.get("perceivable_spatial_buckets", 0)),
		int(diagnostics.get("currently_visible_objects", 0)),
		int(diagnostics.get("vision_scans", 0)),
		int(diagnostics.get("vision_candidate_checks", 0)),
		float(diagnostics.get("slowest_vision_scan_usec", 0)) / 1000.0
	]
	var world_line := "WORLD active_hex=%d remembered_hex=%d live_objects=%d cached_chunks=%d chunk_refs=%d terrain_batches=%d renderer_chunks=%d" % [
		int(world_data.get("active_hexes", 0)),
		int(world_data.get("remembered_hexes", 0)),
		int(world_data.get("live_environment_objects", 0)),
		int(diagnostics.get("cached_environment_chunks", 0)),
		int(diagnostics.get("active_environment_chunk_references", 0)),
		int(diagnostics.get("active_terrain_batches", 0)),
		int(renderer_data.get("loaded_chunks", 0))
	]
	var queue_line := "QUEUE pending=%d active=%d deactive=%d backlog_delta=%+d add_per_s=%.1f retarget_per_s=%.1f processed_active=%d processed_deactive=%d active_per_s=%.1f deactive_per_s=%.1f max_pending=%d stale_skipped=%d heap_active=%d heap_deactive=%d" % [
		int(queue_data.get("pending", scheduler_data.get("remaining", 0))),
		int(queue_data.get("pending_activations", 0)),
		int(queue_data.get("pending_deactivations", 0)),
		backlog_delta,
		float(queue_added) / elapsed_seconds,
		float(queue_retargeted) / elapsed_seconds,
		queue_activated,
		queue_deactivated,
		float(queue_activated) / elapsed_seconds,
		float(queue_deactivated) / elapsed_seconds,
		int(queue_data.get("maximum_pending_count", 0)),
		stale_skipped,
		int(queue_data.get("activation_heap_entries", 0)),
		int(queue_data.get("deactivation_heap_entries", 0))
	]
	var timing_line := "TIMING avg_ms visibility=%.2f streaming=%.2f cone_build=%.2f cell_process=%.2f active_reconcile=%.2f terrain_state=%.2f tree_discovery=%.2f bush_discovery=%.2f rock_discovery=%.2f scheduler=%.2f activate=%.2f deactivate=%.2f" % [
		_interval_average_ms("visibility_reconciliation", timing_data),
		_interval_average_ms("streaming_work", timing_data),
		_interval_average_ms("visibility_vision_footprint_build", timing_data),
		_interval_average_ms("visibility_vision_cell_processing", timing_data),
		_interval_average_ms("visibility_active_registry_reconcile", timing_data),
		_interval_average_ms("visibility_terrain_state", timing_data),
		_interval_average_ms("visibility_tree_discovery", timing_data),
		_interval_average_ms("visibility_bush_discovery", timing_data),
		_interval_average_ms("visibility_rock_discovery", timing_data),
		_interval_average_ms("streaming_scheduler", timing_data),
		_interval_average_ms("hex_activation", timing_data),
		_interval_average_ms("hex_deactivation", timing_data)
	]
	var timing_max_line := "TIMING_MAX_MS visibility=%.2f streaming=%.2f cone_build=%.2f cell_process=%.2f scheduler=%.2f activate=%.2f deactivate=%.2f queue_pop=%.2f queue_priority=%.2f handler=%.2f" % [
		_metric_max_ms("visibility_reconciliation", timing_data),
		_metric_max_ms("streaming_work", timing_data),
		_metric_max_ms("visibility_vision_footprint_build", timing_data),
		_metric_max_ms("visibility_vision_cell_processing", timing_data),
		_metric_max_ms("streaming_scheduler", timing_data),
		_metric_max_ms("hex_activation", timing_data),
		_metric_max_ms("hex_deactivation", timing_data),
		float(scheduler_data.get("queue_pop_usec", 0)) / 1000.0,
		float(queue_data.get("last_priority_insert_usec", 0)) / 1000.0,
		float(scheduler_data.get("maximum_handler_usec", 0)) / 1000.0
	]
	var visibility_line := "VISIBILITY cells=%d new=%d registry_writes=%d spread_avg_m=%.1f spread_max_m=%.1f footprint=%d unique_active=%d overlap_pct=%.1f" % [
		int(performance_metrics.get("visibility_cells_visited", 0)),
		int(performance_metrics.get("visibility_new_cells", 0)),
		int(performance_metrics.get("visibility_registry_writes", 0)),
		float(spread.get("average_pair_distance_m", 0.0)),
		float(spread.get("maximum_pair_distance_m", 0.0)),
		int(spread.get("theoretical_footprint_cells", 0)),
		int(spread.get("unique_active_cells", 0)),
		float(spread.get("overlap_fraction", 0.0)) * 100.0
	]
	var first_position := "none"
	if not live_meeples.is_empty() and is_instance_valid(live_meeples[0]) and live_meeples[0] is Node3D:
		first_position = str((live_meeples[0] as Node3D).global_position)
	var camera_state := "missing"
	var world_camera := world.get("world_camera") as Camera3D
	if world_camera != null and is_instance_valid(world_camera):
		camera_state = "current=%s pos=%s" % [str(world_camera.current), str(world_camera.global_position)]
	diagnostic_label.text = "%s\n%s\n%s\n%s\n%s\nMeeple0: %s\nCamera: %s" % [snapshot, world_line, queue_line, timing_line, timing_max_line, visibility_line, first_position + " | " + camera_state]
	print(snapshot)
	print(world_line)
	print(queue_line)
	print(timing_line)
	print(timing_max_line)
	print(visibility_line)

	previous_queue_counters = queue_data.duplicate(true)
	interval_frame_count = 0
	interval_fps_total = 0.0
	interval_fps_min = 100000.0
	interval_fps_max = 0.0
	interval_started_msec = Time.get_ticks_msec()


func _counter_delta(current: Dictionary, key: String) -> int:
	var current_value := int(current.get(key, 0))
	var previous_value := int(previous_queue_counters.get(key, 0))
	return maxi(0, current_value - previous_value)


func _interval_average_ms(metric_name: String, timing_data: Dictionary) -> float:
	var metric: Dictionary = timing_data.get(metric_name, {})
	var current_total := int(metric.get("total_usec", 0))
	var current_samples := int(metric.get("samples", 0))
	var previous: Dictionary = previous_timing_totals.get(metric_name, {"total_usec": 0, "samples": 0})
	var delta_total := current_total - int(previous.get("total_usec", 0))
	var delta_samples := current_samples - int(previous.get("samples", 0))
	previous_timing_totals[metric_name] = {"total_usec": current_total, "samples": current_samples}
	if delta_samples <= 0:
		return 0.0
	return float(delta_total) / float(delta_samples) / 1000.0


func _metric_max_ms(metric_name: String, timing_data: Dictionary) -> float:
	var metric: Dictionary = timing_data.get(metric_name, {})
	return float(metric.get("max_usec", 0)) / 1000.0
