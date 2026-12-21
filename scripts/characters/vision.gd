extends Node3D

@export var vision_range: float = 12.0
@export_range(1.0, 360.0, 1.0) var vision_angle_degrees: float = 110.0
@export var scan_interval: float = 0.2
@export var debug_logging: bool = false

var visible_objects: Array[Node3D] = []
var scan_clock: float = 0.0


func _process(delta: float) -> void:
	scan_clock -= delta
	if scan_clock <= 0.0:
		scan_clock = scan_interval
		_update_visible_objects()


func get_visible_objects() -> Array[Node3D]:
	return visible_objects.duplicate()


func clear_visible_objects() -> void:
	visible_objects.clear()


func can_see(target: Node3D) -> bool:
	if not is_instance_valid(target) or target == self or target == get_parent():
		return false

	var offset := target.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance > vision_range or is_zero_approx(distance):
		return false

	var forward := -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var direction := offset / distance
	var minimum_dot := cos(deg_to_rad(vision_angle_degrees * 0.5))
	return forward.dot(direction) >= minimum_dot


func _update_visible_objects() -> void:
	var newly_visible: Array[Node3D] = []
	var observer := get_parent()
	var world_node: Node = null
	if observer != null:
		world_node = observer.get_parent()
	if world_node != null and world_node.has_method("get_active_perceivable_objects_near"):
		var candidates: Array[Node3D] = world_node.call(
			"get_active_perceivable_objects_near", global_position, vision_range
		)
		for object in candidates:
			if can_see(object):
				newly_visible.append(object)

	if debug_logging and newly_visible != visible_objects:
		var names := PackedStringArray()
		for object in newly_visible:
			names.append(object.name)
		var observer_name: String = str(get_parent().name) if get_parent() != null else name
		print("Vision [", observer_name, "] sees: ", ", ".join(names))
	visible_objects = newly_visible
