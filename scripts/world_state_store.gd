extends Node
## Persistent, world-owned mutations. Scene nodes are disposable projections of
## these records; this store deliberately keeps no live Node references.

var object_states: Dictionary = {}
var removed_objects: Dictionary = {}
var dynamic_objects: Dictionary = {}
var persistent_world_objects: Dictionary = {}
var rope_connections: Dictionary = {}
var next_rope_connection_id := 1
var next_crafting_object_id := 1
var next_dynamic_id := 1


func promote_world_object_to_dynamic(record: Dictionary) -> void:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return
	object_states.erase(object_id)
	removed_objects[object_id] = true
	dynamic_objects[object_id] = record.duplicate(true)


func register_dynamic_world_object(record: Dictionary) -> void:
	var object_id := str(record.get("id", ""))
	if object_id.is_empty():
		return
	dynamic_objects[object_id] = record.duplicate(true)


func promote_resource_to_dynamic(object_id: String, material_id: String, position: Vector3) -> void:
	if object_id.is_empty() or material_id.is_empty():
		return
	object_states.erase(object_id)
	removed_objects[object_id] = true
	dynamic_objects[object_id] = {
		"id": object_id,
		"material_id": material_id,
		"position": position
	}


func set_object_carried(object_id: String, carried: bool, position: Vector3) -> void:
	if object_id.is_empty():
		return
	if dynamic_objects.has(object_id):
		var dynamic_record: Dictionary = dynamic_objects[object_id]
		dynamic_record["carried"] = carried
		dynamic_record["position"] = position
		dynamic_objects[object_id] = dynamic_record
	else:
		var state: Dictionary = object_states.get(object_id, {})
		state["carried"] = carried
		state["position"] = position
		object_states[object_id] = state


func record_object_state(object: Node3D) -> void:
	if object == null or not is_instance_valid(object):
		return
	var object_id := str(object.get_meta("discovery_instance_id", ""))
	if object_id.is_empty():
		return
	var state := {
		"visible": object.visible,
		"position": object.position,
		"rotation": object.rotation,
		"break_stage": str(object.get_meta("break_stage", "")),
		"berries_remaining": int(object.get("berries_remaining")) if object.has_method("harvest") and object.has_method("get_harvest_state") == false else -1,
		"berry_bush_state": object.call("get_harvest_state") if object.has_method("get_harvest_state") else {},
		"observation_data": object.get_meta("observation_data", {})
	}
	object_states[object_id] = state


func mark_object_removed(object_id: String) -> void:
	if object_id.is_empty():
		return
	removed_objects[object_id] = true
	object_states.erase(object_id)
	dynamic_objects.erase(object_id)
	persistent_world_objects.erase(object_id)


func is_object_removed(object_id: String) -> bool:
	return bool(removed_objects.get(object_id, false))


func apply_object_state(object: Node3D, object_id: String) -> bool:
	if is_object_removed(object_id):
		return false
	if not object_states.has(object_id):
		return true
	var state: Dictionary = object_states[object_id]
	if bool(state.get("carried", false)):
		return false
	object.visible = bool(state.get("visible", true))
	object.position = state.get("position", object.position)
	object.rotation = state.get("rotation", object.rotation)
	var break_stage := str(state.get("break_stage", ""))
	if not break_stage.is_empty():
		object.set_meta("break_stage", break_stage)
	var berries_remaining := int(state.get("berries_remaining", -1))
	if berries_remaining >= 0 and object.has_method("harvest") and object.has_method("set"):
		object.set("berries_remaining", berries_remaining)
	var berry_bush_state: Dictionary = state.get("berry_bush_state", {})
	if not berry_bush_state.is_empty() and object.has_method("restore_harvest_state"):
		object.call("restore_harvest_state", berry_bush_state)
	object.set_meta("observation_data", state.get("observation_data", object.get_meta("observation_data", {})))
	return true


func create_dynamic_object(material_id: String, position: Vector3) -> String:
	var object_id := "dynamic_resource_%08d" % next_dynamic_id
	next_dynamic_id += 1
	dynamic_objects[object_id] = {
		"id": object_id,
		"material_id": material_id,
		"position": position
	}
	return object_id

func register_dynamic_object(object_id: String, material_id: String, position: Vector3) -> void:
	if object_id.is_empty():
		return
	dynamic_objects[object_id] = {
		"id": object_id,
		"material_id": material_id,
		"position": position
	}


func get_dynamic_objects_for_chunk(chunk_coordinate: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for object_id in dynamic_objects:
		var record: Dictionary = dynamic_objects[object_id]
		if bool(record.get("carried", false)):
			continue
		var position: Vector3 = record.get("position", Vector3.ZERO)
		if floori(position.x / 16.0) == chunk_coordinate.x and floori(position.z / 16.0) == chunk_coordinate.y:
			result.append(record.duplicate(true))
	return result


func update_dynamic_object_position(object_id: String, position: Vector3) -> void:
	if not dynamic_objects.has(object_id):
		return
	var record: Dictionary = dynamic_objects[object_id]
	record["position"] = position
	dynamic_objects[object_id] = record


func remove_dynamic_object(object_id: String) -> void:
	dynamic_objects.erase(object_id)
	removed_objects[object_id] = true


func create_persistent_world_object(output_id: String, position: Vector3, configuration: Dictionary) -> Dictionary:
	if output_id.strip_edges().is_empty():
		return {}
	var object_id := "craft_world_object_%08d" % next_crafting_object_id
	next_crafting_object_id += 1
	var record := {
		"id": object_id,
		"type": "crafting_world_object",
		"output_id": output_id,
		"position": position,
		"configuration": configuration.duplicate(true)
	}
	persistent_world_objects[object_id] = record.duplicate(true)
	return record


func get_persistent_world_objects_for_chunk(chunk_coordinate: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for object_id in persistent_world_objects:
		var record: Dictionary = persistent_world_objects[object_id]
		var position: Vector3 = record.get("position", Vector3.ZERO)
		if floori(position.x / 16.0) == chunk_coordinate.x and floori(position.z / 16.0) == chunk_coordinate.y:
			result.append(record.duplicate(true))
	return result


func create_rope_connection(start_position: Vector3, end_position: Vector3) -> String:
	var connection_id := "rope_connection_%08d" % next_rope_connection_id
	next_rope_connection_id += 1
	rope_connections[connection_id] = {
		"id": connection_id,
		"start_position": start_position,
		"end_position": end_position
	}
	return connection_id


func remove_persistent_world_object(object_id: String) -> void:
	if object_id.is_empty():
		return
	persistent_world_objects.erase(object_id)
	object_states.erase(object_id)
	removed_objects[object_id] = true
