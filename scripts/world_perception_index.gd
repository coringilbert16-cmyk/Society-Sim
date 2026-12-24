extends RefCounted
## Spatial index of live, perceivable objects owned by active hexes.
## Stores Node references only for active scene projections; world data lives elsewhere.

const BUCKET_SIZE := 4.0

var cell_objects: Dictionary = {}
var objects_by_bucket: Dictionary = {}
var object_bucket_keys: Dictionary = {}


func cache_cell_objects(cell_id: String, objects: Array) -> void:
	unindex_cell(cell_id)
	var perceivable: Array[Node3D] = []
	for object_variant in objects:
		# Scene objects may be freed before their owning cell is unindexed.
		# Check the Variant before casting so stale Object references are safe.
		if not is_instance_valid(object_variant):
			continue
		var object := object_variant as Node3D
		if object == null:
			continue
		if object.is_in_group("perceivable"):
			perceivable.append(object)
			_index_object(object)
		for child_variant in object.find_children("*", "Node3D", true, false):
			var child := child_variant as Node3D
			if child != null and is_instance_valid(child) and child.is_in_group("perceivable"):
				perceivable.append(child)
				_index_object(child)
	cell_objects[cell_id] = perceivable


func track_cell_object(cell_id: String, object: Node3D) -> void:
	if object == null or not is_instance_valid(object) or not object.is_in_group("perceivable"):
		return
	if not cell_objects.has(cell_id):
		cell_objects[cell_id] = []
	var perceivable: Array = cell_objects[cell_id]
	if object not in perceivable:
		perceivable.append(object)
		_index_object(object)


func unindex_cell(cell_id: String) -> void:
	var objects: Array = cell_objects.get(cell_id, [])
	for object_variant in objects:
		# Validate before casting: a freed Node reference cannot be cast safely.
		if not is_instance_valid(object_variant):
			continue
		var object := object_variant as Node3D
		if object == null:
			continue
		var object_id := object.get_instance_id()
		var bucket_key := str(object_bucket_keys.get(object_id, _bucket_key(_object_position(object))))
		if not objects_by_bucket.has(bucket_key):
			object_bucket_keys.erase(object_id)
			continue
		var bucket: Dictionary = objects_by_bucket[bucket_key]
		bucket.erase(object_id)
		object_bucket_keys.erase(object_id)
		if bucket.is_empty():
			objects_by_bucket.erase(bucket_key)
	cell_objects.erase(cell_id)


func get_objects_near(observer_position: Vector3, max_distance: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var max_distance_squared := max_distance * max_distance
	var minimum_x := floori((observer_position.x - max_distance) / BUCKET_SIZE)
	var maximum_x := floori((observer_position.x + max_distance) / BUCKET_SIZE)
	var minimum_z := floori((observer_position.z - max_distance) / BUCKET_SIZE)
	var maximum_z := floori((observer_position.z + max_distance) / BUCKET_SIZE)
	for bucket_x in range(minimum_x, maximum_x + 1):
		for bucket_z in range(minimum_z, maximum_z + 1):
			var bucket_key := "%d,%d" % [bucket_x, bucket_z]
			var bucket: Dictionary = objects_by_bucket.get(bucket_key, {})
			for object_id_variant in bucket.keys():
				var object_variant: Variant = bucket[object_id_variant]
				if not is_instance_valid(object_variant):
					bucket.erase(object_id_variant)
					object_bucket_keys.erase(object_id_variant)
					continue
				var object := object_variant as Node3D
				if object == null:
					bucket.erase(object_id_variant)
					object_bucket_keys.erase(object_id_variant)
					continue
				var offset := _object_position(object) - observer_position
				offset.y = 0.0
				if offset.length_squared() <= max_distance_squared:
					result.append(object)
	return result


func get_indexed_object_count() -> int:
	return object_bucket_keys.size()


func get_bucket_count() -> int:
	return objects_by_bucket.size()


func _index_object(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := object.get_instance_id()
	var bucket_key := _bucket_key(_object_position(object))
	if not objects_by_bucket.has(bucket_key):
		objects_by_bucket[bucket_key] = {}
	var bucket: Dictionary = objects_by_bucket[bucket_key]
	bucket[object_id] = object
	object_bucket_keys[object_id] = bucket_key


func _object_position(object: Node3D) -> Vector3:
	return object.global_position if object.is_inside_tree() else object.position


func _bucket_key(position: Vector3) -> String:
	var bucket_x := floori(position.x / BUCKET_SIZE)
	var bucket_z := floori(position.z / BUCKET_SIZE)
	return "%d,%d" % [bucket_x, bucket_z]
