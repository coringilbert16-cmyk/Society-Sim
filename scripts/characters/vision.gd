extends Node3D

@export var vision_range: float = 18.0
@export_range(1.0, 360.0, 1.0) var vision_angle_degrees: float = 110.0
@export var scan_interval: float = 0.2
@export var debug_logging: bool = false

var visible_objects: Array[Node3D] = []
var scan_clock: float = 0.0
var scan_count: int = 0
var last_candidate_count: int = 0
var total_candidate_checks: int = 0
var last_scan_duration_usec: int = 0


func configure_schedule(identity: String) -> void:
	# Spread population perception across frames instead of making every
	# newly spawned Meeple scan on the same first frame and cadence.
	var schedule_rng := RandomNumberGenerator.new()
	schedule_rng.seed = absi(identity.hash())
	scan_interval = schedule_rng.randf_range(0.18, 0.24)
	scan_clock = schedule_rng.randf_range(0.0, scan_interval)


func _process(delta: float) -> void:
	scan_clock -= delta
	if scan_clock <= 0.0:
		scan_clock = scan_interval
		_update_visible_objects()


func get_scan_count() -> int:
	return scan_count


func get_visible_objects() -> Array[Node3D]:
	return visible_objects.duplicate()


func clear_visible_objects() -> void:
	visible_objects.clear()


func get_effective_vision_range() -> float:
	var base_range := maxf(0.0, vision_range)
	var observer := get_parent()
	var world_node := observer.get_parent() if observer != null else null
	if world_node != null and world_node.has_method("get_effective_vision_range"):
		return float(world_node.call("get_effective_vision_range", global_position if is_inside_tree() else position, base_range))
	return base_range


func can_see(target: Node3D) -> bool:
	if not is_instance_valid(target) or target == self or target == get_parent():
		return false

	var observer_position := global_position if is_inside_tree() else position
	var target_position := target.global_position if target.is_inside_tree() else target.position
	var offset := target_position - observer_position
	offset.y = 0.0
	var distance := offset.length()
	if distance > get_effective_vision_range() or is_zero_approx(distance):
		return false

	var forward := -global_basis.z if is_inside_tree() else -basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var direction := offset / distance
	var minimum_dot := cos(deg_to_rad(vision_angle_degrees * 0.5))
	return forward.dot(direction) >= minimum_dot


func _update_visible_objects() -> void:
	var scan_started := Time.get_ticks_usec()
	var newly_visible: Array[Node3D] = []
	last_candidate_count = 0
	var observer := get_parent()
	var world_node: Node = null
	if observer != null:
		world_node = observer.get_parent()
	if world_node != null and world_node.has_method("get_active_perceivable_objects_near"):
		var candidates: Array[Node3D] = world_node.call(
			"get_active_perceivable_objects_near", global_position if is_inside_tree() else position, get_effective_vision_range()
		)
		last_candidate_count = candidates.size()
		total_candidate_checks += candidates.size()
		for object in candidates:
			if can_see(object):
				newly_visible.append(object)

	if debug_logging and newly_visible != visible_objects:
		var names := PackedStringArray()
		for object in newly_visible:
			names.append(object.name)
		var observer_name: String = name
		if get_parent() != null:
			observer_name = str(get_parent().name)
		print("Vision [", observer_name, "] sees: ", ", ".join(names))
	visible_objects = newly_visible
	scan_count += 1
	last_scan_duration_usec = Time.get_ticks_usec() - scan_started


func get_scan_diagnostics() -> Dictionary:
	return {
		"scans": scan_count,
		"last_candidate_count": last_candidate_count,
		"total_candidate_checks": total_candidate_checks,
		"last_scan_duration_usec": last_scan_duration_usec,
		"currently_visible_objects": visible_objects.size(),
		"effective_vision_range": get_effective_vision_range()
	}
