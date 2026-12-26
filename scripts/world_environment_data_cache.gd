extends RefCounted
## Owns deterministic environment records and their active-cell reference counts.
## Discovered trees, berry bushes, and rocks are retained permanently.

const WorldCoordinatesScript = preload("res://scripts/world_coordinates.gd")
const WorldGenerationScript = preload("res://scripts/world_generation.gd")
const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")

var records_by_chunk: Dictionary = {}
var records_by_cell: Dictionary = {}
var persistent_records_by_cell: Dictionary = {}
var cell_chunk_keys: Dictionary = {}
var active_chunk_refcounts: Dictionary = {}


func register_persistent_records(records: Array[Dictionary]) -> void:
	for record in records:
		_store_persistent_record(record)


func _store_persistent_record(record: Dictionary) -> void:
	var cell := WorldHexGridScript.world_to_hex(record.get("position", Vector3.ZERO))
	var cell_id := WorldHexGridScript.cell_id(cell)
	if not persistent_records_by_cell.has(cell_id):
		persistent_records_by_cell[cell_id] = []
	for existing in persistent_records_by_cell[cell_id]:
		if str(existing.get("id", "")) == str(record.get("id", "")):
			return
	persistent_records_by_cell[cell_id].append(record)


func get_or_generate_tree_records_for_cell(
	cell: Vector2i,
	world_seed: int,
	height_function: Callable
) -> Array[Dictionary]:
	return _get_or_generate_records_for_cell(
		cell,
		world_seed,
		height_function,
		"tree"
	)


func get_or_generate_berry_bush_records_for_cell(
	cell: Vector2i,
	world_seed: int,
	height_function: Callable
) -> Array[Dictionary]:
	return _get_or_generate_records_for_cell(
		cell,
		world_seed,
		height_function,
		"berry_bush"
	)


func get_or_generate_rock_records_for_cell(
	cell: Vector2i,
	world_seed: int,
	height_function: Callable
) -> Array[Dictionary]:
	return _get_or_generate_records_for_cell(
		cell,
		world_seed,
		height_function,
		"rock"
	)


func _get_or_generate_records_for_cell(
	cell: Vector2i,
	world_seed: int,
	height_function: Callable,
	object_type: String
) -> Array[Dictionary]:
	var cell_id := WorldHexGridScript.cell_id(cell)
	var already_generated := false
	for record in persistent_records_by_cell.get(cell_id, []):
		if str(record.get("type", "")) == object_type:
			already_generated = true
			break
	if not already_generated:
		var generated: Array[Dictionary] = []
		if object_type == "tree":
			generated = WorldGenerationScript.generate_tree_records_for_hex(
				world_seed, cell, height_function
			)
		elif object_type == "berry_bush":
			generated = WorldGenerationScript.generate_berry_bush_records_for_hex(
				world_seed, cell, height_function
			)
		elif object_type == "rock":
			generated = WorldGenerationScript.generate_rock_records_for_hex(
				world_seed, cell, height_function
			)
		for record in generated:
			_store_persistent_record(record)
	var result: Array[Dictionary] = []
	for record in persistent_records_by_cell.get(cell_id, []):
		if str(record.get("type", "")) == object_type:
			result.append(record)
	return result


func _get_cell_records(cell_id: String) -> Array:
	var result: Array = records_by_cell.get(cell_id, []).duplicate()
	for record in persistent_records_by_cell.get(cell_id, []):
		result.append(record)
	return result


func get_persistent_records_for_cell(cell: Vector2i) -> Array[Dictionary]:
	var cell_id := WorldHexGridScript.cell_id(cell)
	var result: Array[Dictionary] = []
	for record_variant in persistent_records_by_cell.get(cell_id, []):
		result.append(record_variant)
	return result


func acquire_cell(cell: Vector2i, world_seed: int, height_function: Callable) -> Dictionary:
	var cell_id := WorldHexGridScript.cell_id(cell)
	if cell_chunk_keys.has(cell_id):
		return {
			"cell_id": cell_id,
			"records": _get_cell_records(cell_id),
			"chunk_coordinates": _get_cell_chunk_coordinates(cell)
		}
	var chunk_coordinates := _get_cell_chunk_coordinates(cell)
	var retained_chunk_keys: Array[String] = []
	for chunk_coordinate in chunk_coordinates:
		var chunk_key := "%d,%d" % [chunk_coordinate.x, chunk_coordinate.y]
		retained_chunk_keys.append(chunk_key)
		active_chunk_refcounts[chunk_key] = int(active_chunk_refcounts.get(chunk_key, 0)) + 1
		if records_by_chunk.has(chunk_key):
			continue
		var generated_records: Array[Dictionary] = WorldGenerationScript.generate_environment_records(
			world_seed, chunk_coordinate, height_function
		)
		records_by_chunk[chunk_key] = generated_records
		for generated_record in generated_records:
			var record_cell: Vector2i = WorldHexGridScript.world_to_hex(generated_record["position"])
			var record_cell_id := WorldHexGridScript.cell_id(record_cell)
			if not records_by_cell.has(record_cell_id):
				records_by_cell[record_cell_id] = []
			records_by_cell[record_cell_id].append(generated_record)
	cell_chunk_keys[cell_id] = retained_chunk_keys
	return {
		"cell_id": cell_id,
		"records": _get_cell_records(cell_id),
		"chunk_coordinates": chunk_coordinates
	}


func release_cell(cell_id: String) -> void:
	var chunk_keys: Array = cell_chunk_keys.get(cell_id, [])
	cell_chunk_keys.erase(cell_id)
	for chunk_key_variant in chunk_keys:
		var chunk_key := str(chunk_key_variant)
		var remaining := maxi(0, int(active_chunk_refcounts.get(chunk_key, 0)) - 1)
		if remaining > 0:
			active_chunk_refcounts[chunk_key] = remaining
			continue
		active_chunk_refcounts.erase(chunk_key)
		if not records_by_chunk.has(chunk_key):
			continue
		var records: Array = records_by_chunk[chunk_key]
		records_by_chunk.erase(chunk_key)
		for record_variant in records:
			var record: Dictionary = record_variant
			var record_cell_id := WorldHexGridScript.cell_id(
				WorldHexGridScript.world_to_hex(record.get("position", Vector3.ZERO))
			)
			if not records_by_cell.has(record_cell_id):
				continue
			var indexed_records: Array = records_by_cell[record_cell_id]
			for index in range(indexed_records.size() - 1, -1, -1):
				if str(indexed_records[index].get("id", "")) == str(record.get("id", "")):
					indexed_records.remove_at(index)
			if indexed_records.is_empty():
				records_by_cell.erase(record_cell_id)
			else:
				records_by_cell[record_cell_id] = indexed_records


func _get_cell_chunk_coordinates(cell: Vector2i) -> Array[Vector2i]:
	var center := WorldHexGridScript.cell_center(cell)
	var coordinates_by_key: Dictionary = {}
	for offset_x in [-0.2, 0.0, 0.2]:
		for offset_z in [-0.2, 0.0, 0.2]:
			var coordinate := WorldCoordinatesScript.world_to_chunk(
				Vector3(center.x + offset_x, 0.0, center.y + offset_z)
			)
			coordinates_by_key["%d,%d" % [coordinate.x, coordinate.y]] = coordinate
	var result: Array[Vector2i] = []
	for coordinate_variant in coordinates_by_key.values():
		result.append(coordinate_variant)
	return result


func get_diagnostics() -> Dictionary:
	var persistent_tree_cells := 0
	var persistent_bush_cells := 0
	var persistent_rock_cells := 0
	for records in persistent_records_by_cell.values():
		for record in records:
			match str(record.get("type", "")):
				"tree":
					persistent_tree_cells += 1
				"berry_bush":
					persistent_bush_cells += 1
				"rock":
					persistent_rock_cells += 1
	return {
		"cached_environment_chunks": records_by_chunk.size(),
		"indexed_environment_cells": records_by_cell.size(),
		"active_environment_chunk_references": active_chunk_refcounts.size(),
		"active_chunk_refcounts": active_chunk_refcounts.duplicate(true),
		"active_cells": cell_chunk_keys.size(),
		"persistent_tree_records": persistent_tree_cells,
		"persistent_berry_bush_records": persistent_bush_cells,
		"persistent_rock_records": persistent_rock_cells
	}
