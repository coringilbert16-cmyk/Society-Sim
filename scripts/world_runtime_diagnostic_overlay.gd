extends Node

const RUNTIME_DIAGNOSTIC_INTERVAL := 2.0

var world: Node
var runtime_diagnostic_clock := 0.0
var diagnostic_label: Label


func configure(world_node: Node) -> void:
	world = world_node


func _ready() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "RuntimeDiagnosticOverlay"
	canvas.layer = 100
	add_child(canvas)
	diagnostic_label = Label.new()
	diagnostic_label.name = "RuntimeDiagnosticText"
	diagnostic_label.position = Vector2(16.0, 16.0)
	diagnostic_label.add_theme_font_size_override("font_size", 18)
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
	runtime_diagnostic_clock -= delta
	if runtime_diagnostic_clock > 0.0:
		return
	runtime_diagnostic_clock = RUNTIME_DIAGNOSTIC_INTERVAL

	var diagnostics: Dictionary = world.call("get_performance_diagnostics")
	var live_meeples := world.get_tree().get_nodes_in_group("meeple")
	var perceivable_nodes := world.get_tree().get_nodes_in_group("perceivable")
	var first_position := "none"
	if not live_meeples.is_empty() and is_instance_valid(live_meeples[0]) and live_meeples[0] is Node3D:
		first_position = str((live_meeples[0] as Node3D).global_position)
	var camera_state := "missing"
	var world_camera := world.get("world_camera") as Camera3D
	if world_camera != null and is_instance_valid(world_camera):
		camera_state = "current=%s pos=%s" % [str(world_camera.current), str(world_camera.global_position)]
	var renderer_data: Dictionary = diagnostics.get("terrain_rendering", {})
	var world_data: Dictionary = world.call("get_hex_visibility_diagnostics")
	var timing_data: Dictionary = diagnostics.get("timings", {})
	var visibility_data: Dictionary = timing_data.get("visibility_reconciliation", {})
	var streaming_data: Dictionary = timing_data.get("streaming_work", {})
	var scheduler_data: Dictionary = diagnostics.get("streaming_scheduler", {})
	var queue_data: Dictionary = scheduler_data.get("queue_diagnostics", {})
	var performance_metrics: Dictionary = world.get("performance_metrics")
	var snapshot := "RUNTIME SNAPSHOT t=%.1fs fps=%d nodes=%d meeples=%d perceivable=%d indexed=%d buckets=%d vision_scans=%d candidates=%d slowest_scan_ms=%.2f active_hex_objects=%d cached_chunks=%d chunk_refs=%d terrain_batches=%d renderer_chunks=%d visibility_ms=%.2f streaming_ms=%.2f q_pending=%d q_active=%d q_deactive=%d q_processed=%d q_pop_ms=%.2f q_priority_ms=%.2f handler_ms=%.2f handler_max_ms=%.2f act_cache_ms=%.2f act_create_ms=%.2f act_dynamic_ms=%.2f act_index_ms=%.2f deact_vision_ms=%.2f deact_persist_ms=%.2f deact_cleanup_ms=%.2f deact_unindex_ms=%.2f deact_release_ms=%.2f last_objects=%d last_dynamic=%d" % [
		Time.get_ticks_msec() / 1000.0,
		Engine.get_frames_per_second(),
		world.get_tree().get_node_count(),
		live_meeples.size(),
		perceivable_nodes.size(),
		int(diagnostics.get("active_perceivable_objects", 0)),
		int(diagnostics.get("perceivable_spatial_buckets", 0)),
		int(diagnostics.get("vision_scans", 0)),
		int(diagnostics.get("vision_candidate_checks", 0)),
		float(diagnostics.get("slowest_vision_scan_usec", 0)) / 1000.0,
		int(world_data.get("live_environment_objects", 0)),
		int(diagnostics.get("cached_environment_chunks", 0)),
		int(diagnostics.get("active_environment_chunk_references", 0)),
		int(diagnostics.get("active_terrain_batches", 0)),
		int(renderer_data.get("loaded_chunks", 0)),
		float(visibility_data.get("last_usec", 0)) / 1000.0,
		float(streaming_data.get("last_usec", 0)) / 1000.0,
		int(scheduler_data.get("remaining", 0)),
		int(queue_data.get("pending_activations", 0)),
		int(queue_data.get("pending_deactivations", 0)),
		int(scheduler_data.get("processed", 0)),
		float(scheduler_data.get("queue_pop_usec", 0)) / 1000.0,
		float(queue_data.get("last_priority_insert_usec", 0)) / 1000.0,
		float(scheduler_data.get("handler_usec", 0)) / 1000.0,
		float(scheduler_data.get("maximum_handler_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_cache_acquire", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_object_creation", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_dynamic_restore", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_perception_index", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_vision_clear", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_state_persistence", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_node_cleanup", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_perception_unindex", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("stream_cache_release", {}).get("last_usec", 0)) / 1000.0,
		int(performance_metrics.get("stream_last_activation_objects", 0)) + int(performance_metrics.get("stream_last_deactivation_objects", 0)),
		int(performance_metrics.get("stream_last_dynamic_restored", 0))
	]
	var visibility_stages := "VISIBILITY STAGES cone_build_ms=%.2f cell_process_ms=%.2f active_reconcile_ms=%.2f terrain_state_ms=%.2f trees_ms=%.2f bushes_ms=%.2f rocks_ms=%.2f queue_request_ms=%.2f cells=%d new=%d registry_writes=%d" % [
		float(performance_metrics.get("visibility_vision_footprint_build", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_vision_cell_processing", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_active_registry_reconcile", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_terrain_state", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_tree_discovery", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_bush_discovery", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_rock_discovery", {}).get("last_usec", 0)) / 1000.0,
		float(performance_metrics.get("visibility_queue_requests", {}).get("last_usec", 0)) / 1000.0,
		int(performance_metrics.get("visibility_cells_visited", 0)),
		int(performance_metrics.get("visibility_new_cells", 0)),
		int(performance_metrics.get("visibility_registry_writes", 0))
	]
	diagnostic_label.text = "%s\n%s\nFirst Meeple: %s\nCamera: %s" % [snapshot, visibility_stages, first_position, camera_state]
	print(snapshot)
	print(visibility_stages)
	var spread: Dictionary = world.call("_get_meeple_spread_diagnostics")
	print("MEEPLE_SPREAD count=%d avg_pair_m=%.2f max_pair_m=%.2f footprint_cells=%d unique_active=%d overlap_pct=%.1f" % [int(spread.get("meeple_count", 0)), float(spread.get("average_pair_distance_m", 0.0)), float(spread.get("maximum_pair_distance_m", 0.0)), int(spread.get("theoretical_footprint_cells", 0)), int(spread.get("unique_active_cells", 0)), float(spread.get("overlap_fraction", 0.0)) * 100.0])
