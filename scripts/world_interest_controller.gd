extends RefCounted
## Owns canonical hex discovery and Meeple interest reconciliation.
## Returns only state transitions; it never creates scene nodes or render meshes.

const WorldHexGridScript = preload("res://scripts/world_hex_grid.gd")
const WorldHexRegistryScript = preload("res://scripts/world_hex_registry.gd")

var registry: RefCounted = WorldHexRegistryScript.new()
var last_meeple_signatures: Dictionary = {}
var last_meeple_active_signatures: Dictionary = {}
var last_meeple_active_footprints: Dictionary = {}
var last_meeple_vision_footprints: Dictionary = {}
## Separate from general hex discovery: active simulation range is not visual sight.
var vision_discovered_cells: Dictionary = {}


func reconcile_meeples(meeples: Array, reveal_radius: int) -> Dictionary:
	var current_signatures: Dictionary = {}
	var meeple_data: Dictionary = {}
	for meeple_variant in meeples:
		if not meeple_variant is Node3D or not is_instance_valid(meeple_variant):
			continue
		var meeple := meeple_variant as Node3D
		var stable_id := str(meeple.get_meta("discovery_instance_id", meeple.name))
		var world_position := meeple.global_position if meeple.is_inside_tree() else meeple.position
		var facing := -meeple.global_basis.z if meeple.is_inside_tree() else -meeple.basis.z
		facing.y = 0.0
		facing = facing.normalized()
		var vision := meeple.get("vision") as Node3D
		if vision == null:
			vision = meeple.get_node_or_null("Vision") as Node3D
		var vision_range := float(vision.get("vision_range")) if vision != null else 0.0
		var vision_angle := float(vision.get("vision_angle_degrees")) if vision != null else 0.0
		var center := WorldHexGridScript.world_to_hex(world_position)
		# Quantization avoids rescanning the cone for insignificant transform noise,
		# while still following movement and facing changes during normal hops.
		var signature := "%d,%d|%.2f,%.2f|%.2f,%.2f|%.1f,%.1f" % [
			center.x, center.y,
			snappedf(world_position.x, 0.25), snappedf(world_position.z, 0.25),
			snappedf(facing.x, 0.05), snappedf(facing.z, 0.05),
			vision_range, vision_angle
		]
		current_signatures[stable_id] = signature
		meeple_data[stable_id] = {
			"center": center,
			"position": world_position,
			"facing": facing,
			"vision_range": vision_range,
			"vision_angle": vision_angle
		}
	if current_signatures == last_meeple_signatures:
		return {}

	var footprints: Dictionary = {}
	var next_active_signatures: Dictionary = {}
	var next_active_footprints: Dictionary = {}
	var active_footprints_changed := false
	var next_vision_footprints: Dictionary = {}
	var newly_discovered_by_vision: Array[Vector2i] = []
	for owner_id in current_signatures:
		var data: Dictionary = meeple_data[owner_id]
		var center: Vector2i = data["center"]
		var active_signature := "%d,%d|%d" % [center.x, center.y, reveal_radius]
		next_active_signatures[owner_id] = active_signature
		var active_footprint: Array[Vector2i]
		if last_meeple_active_signatures.get(owner_id, "") == active_signature and last_meeple_active_footprints.has(owner_id):
			active_footprint = last_meeple_active_footprints[owner_id]
		else:
			active_footprint = WorldHexGridScript.hex_footprint(center, reveal_radius)
			active_footprints_changed = true
		next_active_footprints[owner_id] = active_footprint
		footprints[owner_id] = active_footprint

		var cone_cells: Array[Vector2i]
		if last_meeple_signatures.get(owner_id, "") == current_signatures[owner_id] and last_meeple_vision_footprints.has(owner_id):
			cone_cells = last_meeple_vision_footprints[owner_id]
		else:
			cone_cells = _get_vision_footprint(
				data["position"], data["facing"],
				float(data["vision_range"]), float(data["vision_angle"])
			)
		next_vision_footprints[owner_id] = cone_cells
		for cell in cone_cells:
			var cell_id := WorldHexGridScript.cell_id(cell)
			if not vision_discovered_cells.has(cell_id):
				vision_discovered_cells[cell_id] = true
				newly_discovered_by_vision.append(cell)
			# Keep general discovery independent from active simulation ownership.
			registry.call("mark_discovered", cell)

	# Remove cached footprints for Meeples that left the live population.
	for previous_owner_id in last_meeple_active_signatures:
		if not current_signatures.has(previous_owner_id):
			active_footprints_changed = true
	for previous_owner_id in last_meeple_vision_footprints:
		if not current_signatures.has(previous_owner_id):
			next_vision_footprints.erase(previous_owner_id)

	last_meeple_signatures = current_signatures.duplicate()
	last_meeple_active_signatures = next_active_signatures
	last_meeple_active_footprints = next_active_footprints
	last_meeple_vision_footprints = next_vision_footprints
	var transitions: Dictionary = {"activated": [], "deactivated": []}
	if active_footprints_changed:
		transitions = registry.call("reconcile_active_footprints", footprints, false)
	transitions["vision_discovered"] = newly_discovered_by_vision
	return transitions


func _get_vision_footprint(
	world_position: Vector3,
	facing: Vector3,
	vision_range: float,
	vision_angle_degrees: float
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if vision_range <= 0.0 or facing.length_squared() < 0.0001:
		return result
	var origin := Vector2(world_position.x, world_position.z)
	var forward := Vector2(facing.x, facing.z).normalized()
	var center := WorldHexGridScript.world_to_hex(world_position)
	var axial_radius := int(ceil(vision_range / WorldHexGridScript.HEX_X_STEP_METRES)) + 2
	var max_distance := vision_range + WorldHexGridScript.HEX_WIDTH_METRES * 0.65
	var minimum_dot := cos(deg_to_rad(clampf(vision_angle_degrees * 0.5 + 5.0, 0.0, 180.0)))
	for dq in range(-axial_radius, axial_radius + 1):
		var minimum_dr := maxi(-axial_radius, -dq - axial_radius)
		var maximum_dr := mini(axial_radius, -dq + axial_radius)
		for dr in range(minimum_dr, maximum_dr + 1):
			var cell := center + Vector2i(dq, dr)
			var offset := WorldHexGridScript.cell_center(cell) - origin
			var distance := offset.length()
			if distance > max_distance:
				continue
			if distance > 0.001 and forward.dot(offset / distance) < minimum_dot:
				continue
			result.append(cell)
	return result


func get_cell_state(cell: Vector2i) -> String:
	return str(registry.call("get_cell_state", cell))


func get_discovered_cell_count() -> int:
	return int(registry.call("get_discovered_cell_count"))


func get_active_cell_count() -> int:
	return int(registry.call("get_active_cell_count"))


func get_active_owner_ids(cell: Vector2i) -> Array[String]:
	return registry.call("get_active_owner_ids", cell)


func get_discovered_cells() -> Array[Vector2i]:
	return registry.call("get_discovered_cells")


func get_active_cells() -> Array[Vector2i]:
	return registry.call("get_active_cells")
