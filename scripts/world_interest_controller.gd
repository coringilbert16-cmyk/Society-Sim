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
## Number of permanently new cells first revealed by each Meeple.
var vision_discovered_by_owner: Dictionary = {}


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
		var vision_range := float(vision.call("get_effective_vision_range")) if vision != null and vision.has_method("get_effective_vision_range") else (float(vision.get("vision_range")) if vision != null else 0.0)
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
	var active_footprint_build_usec := 0
	var vision_footprint_build_usec := 0
	var vision_cell_processing_usec := 0
	var vision_cells_considered := 0
	var vision_cells_visited := 0
	var vision_cells_already_discovered := 0
	var registry_discovery_writes := 0
	for owner_id in current_signatures:
		var data: Dictionary = meeple_data[owner_id]
		var center: Vector2i = data["center"]
		var active_signature := "%d,%d|%d" % [center.x, center.y, reveal_radius]
		next_active_signatures[owner_id] = active_signature
		var active_footprint: Array[Vector2i]
		if last_meeple_active_signatures.get(owner_id, "") == active_signature and last_meeple_active_footprints.has(owner_id):
			active_footprint = last_meeple_active_footprints[owner_id]
		else:
			var active_build_started := Time.get_ticks_usec()
			active_footprint = WorldHexGridScript.hex_footprint(center, reveal_radius)
			active_footprint_build_usec += Time.get_ticks_usec() - active_build_started
			active_footprints_changed = true
		next_active_footprints[owner_id] = active_footprint
		footprints[owner_id] = active_footprint

		var previous_vision_footprint: Dictionary = last_meeple_vision_footprints.get(owner_id, {})
		var vision_footprint_unchanged: bool = (
			last_meeple_signatures.get(owner_id, "") == current_signatures[owner_id]
			and last_meeple_vision_footprints.has(owner_id)
		)
		if vision_footprint_unchanged:
			# Reuse the owner's exact cell set. Do not traverse it when another
			# Meeple moves or turns; its contribution to shared discovery is unchanged.
			next_vision_footprints[owner_id] = previous_vision_footprint
		else:
			var vision_build_started := Time.get_ticks_usec()
			var cone_cells := _get_vision_footprint(
				data["position"], data["facing"],
				float(data["vision_range"]), float(data["vision_angle"])
			)
			vision_footprint_build_usec += Time.get_ticks_usec() - vision_build_started
			var cell_processing_started := Time.get_ticks_usec()
			var next_vision_footprint: Dictionary = {}
			for cell in cone_cells:
				vision_cells_considered += 1
				var cell_id := cell
				next_vision_footprint[cell_id] = cell
				# Only cells newly entering this owner's cone can add new shared
				# discoveries. Cells retained from its previous cone need no work.
				if previous_vision_footprint.has(cell_id):
					continue
				vision_cells_visited += 1
				if vision_discovered_cells.has(cell_id):
					vision_cells_already_discovered += 1
					continue
				vision_discovered_cells[cell_id] = true
				newly_discovered_by_vision.append(cell)
				vision_discovered_by_owner[owner_id] = int(vision_discovered_by_owner.get(owner_id, 0)) + 1
				# Only write to the general registry on the first visual discovery.
				# Active footprints may already have registered this cell.
				if registry.call("mark_discovered", cell):
					registry_discovery_writes += 1
			next_vision_footprints[owner_id] = next_vision_footprint
			vision_cell_processing_usec += Time.get_ticks_usec() - cell_processing_started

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
	var active_reconcile_usec := 0
	if active_footprints_changed:
		var active_reconcile_started := Time.get_ticks_usec()
		transitions = registry.call("reconcile_active_footprints", footprints, false)
		active_reconcile_usec = Time.get_ticks_usec() - active_reconcile_started
	transitions["active_reconcile_usec"] = active_reconcile_usec
	transitions["vision_discovered"] = newly_discovered_by_vision
	transitions["visibility_stages_usec"] = {
		"active_footprint_build": active_footprint_build_usec,
		"vision_footprint_build": vision_footprint_build_usec,
		"vision_cell_processing": vision_cell_processing_usec,
		"active_registry_reconcile": int(transitions.get("active_reconcile_usec", 0))
	}
	transitions["visibility_stage_counts"] = {
		"vision_cells_considered": vision_cells_considered,
		"vision_cells_visited": vision_cells_visited,
		"vision_cells_already_discovered": vision_cells_already_discovered,
		"newly_vision_discovered": newly_discovered_by_vision.size(),
		"registry_discovery_writes": registry_discovery_writes
	}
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
	var max_distance := vision_range + WorldHexGridScript.HEX_WIDTH_METRES * 0.65
	var max_distance_squared := max_distance * max_distance
	var minimum_dot := cos(deg_to_rad(clampf(vision_angle_degrees * 0.5 + 5.0, 0.0, 180.0)))
	var minimum_dot_squared := minimum_dot * minimum_dot
	var x_step := WorldHexGridScript.HEX_X_STEP_METRES
	var z_step := WorldHexGridScript.HEX_Z_STEP_METRES
	var center_offset := WorldHexGridScript.cell_center(center) - origin
	var half_z_step := z_step * 0.5

	# Restrict enumeration to axial columns intersecting the vision circle.
	# Work in squared distances and unnormalized dot products: this preserves
	# the same circular/cone boundary without a square root and vector
	# normalization for every candidate cell.
	var minimum_column_offset := int(ceil((-max_distance - center_offset.x) / x_step)) - 1
	var maximum_column_offset := int(floor((max_distance - center_offset.x) / x_step)) + 1
	for dq in range(minimum_column_offset, maximum_column_offset + 1):
		var offset_x := center_offset.x + float(dq) * x_step
		var row_center_offset := center_offset.y + float(dq) * half_z_step
		var remaining_z_squared := max_distance_squared - offset_x * offset_x
		var z_extent := sqrt(maxf(remaining_z_squared, 0.0))
		var minimum_dr := int(ceil((-z_extent - row_center_offset) / z_step)) - 1
		var maximum_dr := int(floor((z_extent - row_center_offset) / z_step)) + 1
		for dr in range(minimum_dr, maximum_dr + 1):
			var offset_z := row_center_offset + float(dr) * z_step
			var distance_squared := offset_x * offset_x + offset_z * offset_z
			if distance_squared > max_distance_squared:
				continue
			if distance_squared > 0.000001:
				var dot_product := forward.x * offset_x + forward.y * offset_z
				if minimum_dot >= 0.0:
					if dot_product < 0.0 or dot_product * dot_product < minimum_dot_squared * distance_squared:
						continue
				elif dot_product < 0.0 and dot_product * dot_product > minimum_dot_squared * distance_squared:
					continue
			result.append(center + Vector2i(dq, dr))
	return result

func get_cell_state(cell: Vector2i) -> String:
	return str(registry.call("get_cell_state", cell))


func get_meeple_discovered_cell_count(meeple_id: String) -> int:
	return int(vision_discovered_by_owner.get(meeple_id, 0))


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
