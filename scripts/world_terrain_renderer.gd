extends Node3D
## Owns retained terrain section meshes and independent remembered-state overlays.
## Geometry is generated only when a section gains newly discovered cells.
## Active/Remembered transitions update only the lightweight overlay layer.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const SECTION_HEX_SIZE := 8

var voxel_terrain: Node3D
var height_function: Callable
var terrain_cells_by_section: Dictionary = {}
var terrain_section_nodes: Dictionary = {}
var remembered_overlay_nodes: Dictionary = {}
var dirty_geometry_sections: Dictionary = {}
var dirty_overlay_sections: Dictionary = {}
var geometry_build_count := 0
var overlay_build_count := 0


func configure(terrain_source: Node3D, height_source: Callable) -> void:
	voxel_terrain = terrain_source
	height_function = height_source


func set_cell_state(cell: Vector2i, remembered: bool) -> void:
	var section_key := _section_key(cell)
	if not terrain_cells_by_section.has(section_key):
		terrain_cells_by_section[section_key] = {}
	var section_cells: Dictionary = terrain_cells_by_section[section_key]
	var cell_id := WorldHexGridScript.cell_id(cell)
	var is_new := not section_cells.has(cell_id)
	var previous_remembered := bool(section_cells.get(cell_id, {}).get("remembered", false))
	section_cells[cell_id] = {"cell": cell, "remembered": remembered}
	if is_new:
		dirty_geometry_sections[section_key] = true
	if is_new or previous_remembered != remembered:
		dirty_overlay_sections[section_key] = true


## Wait until all queued transitions for a section finish before building it.
## This batches initial discovery across frames into one geometry build.
func flush_pending_geometry(
	pending_cells: Array,
	budget_usec: int = 2500,
	maximum_updates: int = 2
) -> Dictionary:
	var pending_sections: Dictionary = {}
	for cell_variant in pending_cells:
		if not cell_variant is Vector2i:
			continue
		var cell: Vector2i = cell_variant
		pending_sections[_section_key(cell)] = true
	var started_usec := Time.get_ticks_usec()
	var safe_budget := maxi(1, budget_usec)
	var safe_maximum := maxi(1, maximum_updates)
	var updates := 0
	var deferred_by_budget := false
	var geometry_keys: Array = dirty_geometry_sections.keys()
	for key_variant in geometry_keys:
		var section_key := str(key_variant)
		if pending_sections.has(section_key):
			continue
		if updates >= safe_maximum or (updates > 0 and Time.get_ticks_usec() - started_usec >= safe_budget):
			deferred_by_budget = true
			break
		_rebuild_geometry_section(section_key)
		updates += 1
	var overlay_keys: Array = dirty_overlay_sections.keys()
	for key_variant in overlay_keys:
		var section_key := str(key_variant)
		if pending_sections.has(section_key):
			continue
		if updates >= safe_maximum or (updates > 0 and Time.get_ticks_usec() - started_usec >= safe_budget):
			deferred_by_budget = true
			break
		_rebuild_overlay_section(section_key)
		updates += 1
	return {
		"updates": updates,
		"elapsed_usec": Time.get_ticks_usec() - started_usec,
		"deferred_by_budget": deferred_by_budget,
		"pending_geometry_sections": dirty_geometry_sections.size(),
		"pending_overlay_sections": dirty_overlay_sections.size()
	}


func _rebuild_geometry_section(section_key: String) -> void:
	var section_cells: Dictionary = terrain_cells_by_section.get(section_key, {})
	if section_cells.is_empty():
		return
	var cells: Array[Vector2i] = []
	for entry in section_cells.values():
		cells.append(entry["cell"])
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	var mesh := voxel_terrain.call("generate_hex_batch", cells, {}, height_function) as MeshInstance3D
	if mesh == null:
		return
	var previous: Node = terrain_section_nodes.get(section_key)
	if previous != null and is_instance_valid(previous):
		previous.queue_free()
	add_child(mesh)
	terrain_section_nodes[section_key] = mesh
	geometry_build_count += 1
	dirty_geometry_sections.erase(section_key)


func _rebuild_overlay_section(section_key: String) -> void:
	var section_cells: Dictionary = terrain_cells_by_section.get(section_key, {})
	var remembered_cells: Array[Vector2i] = []
	for entry in section_cells.values():
		if bool(entry.get("remembered", false)):
			remembered_cells.append(entry["cell"])
	remembered_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	var previous: Node = remembered_overlay_nodes.get(section_key)
	if previous != null and is_instance_valid(previous):
		previous.queue_free()
		remembered_overlay_nodes.erase(section_key)
	if not remembered_cells.is_empty():
		var overlay := voxel_terrain.call("generate_hex_overlay_batch", remembered_cells, height_function) as MeshInstance3D
		if overlay != null:
			add_child(overlay)
			remembered_overlay_nodes[section_key] = overlay
	overlay_build_count += 1
	dirty_overlay_sections.erase(section_key)


func _section_key(cell: Vector2i) -> String:
	var section_q := floori(float(cell.x) / float(SECTION_HEX_SIZE))
	var section_r := floori(float(cell.y) / float(SECTION_HEX_SIZE))
	return "%d,%d" % [section_q, section_r]


func get_batch_count() -> int:
	return terrain_section_nodes.size()


func get_diagnostics() -> Dictionary:
	var remembered_count := 0
	var discovered_count := 0
	for section_cells in terrain_cells_by_section.values():
		for entry in section_cells.values():
			discovered_count += 1
			if bool(entry.get("remembered", false)):
				remembered_count += 1
	return {
		"terrain_sections": terrain_section_nodes.size(),
		"remembered_overlay_sections": remembered_overlay_nodes.size(),
		"discovered_cells": discovered_count,
		"remembered_cells": remembered_count,
		"geometry_builds": geometry_build_count,
		"overlay_builds": overlay_build_count,
		"pending_geometry_sections": dirty_geometry_sections.size(),
		"pending_overlay_sections": dirty_overlay_sections.size()
	}
