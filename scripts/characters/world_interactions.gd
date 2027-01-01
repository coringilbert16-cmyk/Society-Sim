extends Node

## Physical interactions are kept separate from the discovery registry.
## The registry remains the public API used by meeples and tests.

var knowledge_registry: Node

const STONE_AXE_BREAK_FORCE_MULTIPLIER := 1.5


func _node_world_position(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position


func _get_object_types() -> Dictionary:
	if knowledge_registry == null:
		return {}
	var records: Dictionary = knowledge_registry.get("object_types")
	return records


func _record_discovery_evidence(
	profile: CharacterProfile,
	type_id: String,
	method: String,
	evidence: Dictionary
) -> bool:
	if knowledge_registry == null:
		return false
	return bool(knowledge_registry.call(
		"record_discovery_evidence", profile, type_id, method, evidence
	))


func attempt_break(profile: CharacterProfile, object: Node3D, strength: float = 1.0) -> bool:
	if profile == null or not is_instance_valid(object):
		return false
	var type_id := str(object.get_meta("object_type_id", ""))
	if type_id.is_empty() or not _get_object_types().has(type_id):
		return false

	var stage := str(object.get_meta("break_stage", "intact"))
	var resistance := float(object.get_meta("break_resistance", 0.0))
	var effective_strength := strength
	if type_id == "tree" and profile.is_item_equipped("stone_axe"):
		effective_strength *= STONE_AXE_BREAK_FORCE_MULTIPLIER
	if stage == "standing_tree":
		if effective_strength < resistance:
			_record_discovery_evidence(profile, type_id, "breaking", {
				"outcome": "could_not_knock_down",
				"required_force": resistance,
				"applied_force": effective_strength,
				"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
			})
			return false
		object.rotation.z = PI * 0.5
		object.set_meta("break_stage", "fallen_tree")
		object.set_meta("observation_data", {"visible_form": "A fallen woody tree with exposed branches"})
		_record_discovery_evidence(profile, type_id, "breaking", {
			"outcome": "tree_knocked_down",
			"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		})
		return true

	var yields: Dictionary = object.get_meta("break_yields", {})
	if yields.is_empty():
		_record_discovery_evidence(profile, type_id, "breaking", {
			"outcome": "could_not_break",
			"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		})
		return false

	var world: Node = knowledge_registry.get_parent()
	var released: Dictionary = {}
	for material in yields:
		var amount := int(yields[material])
		if amount <= 0:
			continue
		released[str(material)] = amount
		for index in range(amount):
			var offset := Vector3(randf_range(-0.8, 0.8), 0.15, randf_range(-0.8, 0.8))
			if world != null and world.has_method("spawn_resource_pickup"):
				world.call("spawn_resource_pickup", str(material), _node_world_position(object) + offset)

	# Breaking a bush gathers all still-attached berries into one ground pile.
	# Individual clusters remain visible while the bush is intact; only the
	# remaining count is converted when the whole bush is destroyed.
	if type_id == "berry_bush" and object.has_method("available_count"):
		var remaining_berries := int(object.call("available_count"))
		if remaining_berries > 0 and world != null and world.has_method("spawn_resource_pickup"):
			var pile_position := _node_world_position(object) + Vector3(0.0, 0.12, 0.0)
			var pickup: Node3D = world.call("spawn_resource_pickup", "berries", pile_position) as Node3D
			if pickup != null:
				released["berries"] = remaining_berries

	# Legacy berry objects are separate resource nodes. The current Blender bush
	# uses harvestable mesh clusters, which must remain attached to its controller.
	if not object.has_method("get_harvest_state"):
		for child in object.get_children():
			if child is Node3D and str(child.get_meta("object_type_id", "")) == "berry":
				child.set_meta("resource_material_id", "berries")
				var berry_world_position := _node_world_position(child)
				child.reparent(world, false)
				if world is Node3D:
					var world_node := world as Node3D
					child.position = world_node.to_local(berry_world_position) if world_node.is_inside_tree() else berry_world_position
				child.add_to_group("perceivable")

	if released.is_empty() and object.get_child_count() == 0:
		return false
	_record_discovery_evidence(profile, type_id, "breaking", {
		"outcome": "resources_released",
		"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id())),
		"resources": released
	})
	if type_id == "berry_bush" and world != null and world.has_method("remove_world_object"):
		world.call("remove_world_object", object)
	object.queue_free()
	return true


## Harvests a small, harvestable plant without destroying the plant itself.
## A stone knife doubles the number of ripe clusters gathered per interaction.
func attempt_harvest_plant(profile: CharacterProfile, plant: Node3D, base_amount: int = 1) -> int:
	if profile == null or not is_instance_valid(plant):
		return 0
	if not plant.has_method("harvest") or not plant.has_method("available_count"):
		return 0
	if not profile.can_add_inventory_item("berries"):
		return 0
	var requested := maxi(1, base_amount)
	if profile.is_item_equipped("stone_knife"):
		requested *= 2
	var harvested := mini(requested, int(plant.call("available_count")))
	if harvested <= 0:
		return 0
	var actual := int(plant.call("harvest", harvested))
	if actual > 0:
		profile.add_inventory_items("berries", actual)
	return actual


## Uses an equipped rope to connect two fixed world points, up to its full 20 m span.
## The placed connection becomes a world-owned object and consumes the carried rope.
func attempt_attach_rope(profile: CharacterProfile, first_point: Node3D, second_point: Node3D) -> bool:
	if profile == null or not profile.is_item_equipped("rope"):
		return false
	if not is_instance_valid(first_point) or not is_instance_valid(second_point):
		return false
	var start_position := _node_world_position(first_point)
	var end_position := _node_world_position(second_point)
	var span := start_position.distance_to(end_position)
	if span <= 0.01 or span > 20.0:
		return false
	var world: Node3D = knowledge_registry.get_parent() as Node3D
	if world == null:
		return false
	var state_store: Node = world.get("world_state_store") as Node
	if state_store == null or not state_store.has_method("create_rope_connection"):
		return false
	var connection_id := str(state_store.call("create_rope_connection", start_position, end_position))
	if connection_id.is_empty():
		return false

	var rope_visual := MeshInstance3D.new()
	rope_visual.name = connection_id
	rope_visual.set_meta("rope_connection_id", connection_id)
	rope_visual.add_to_group("rope_connection")
	var rope_mesh := CylinderMesh.new()
	rope_mesh.top_radius = 0.035
	rope_mesh.bottom_radius = 0.035
	rope_mesh.height = span
	rope_mesh.radial_segments = 6
	rope_visual.mesh = rope_mesh
	var rope_material := StandardMaterial3D.new()
	rope_material.albedo_color = Color(0.42, 0.27, 0.13)
	rope_material.roughness = 1.0
	rope_visual.material_override = rope_material
	world.add_child(rope_visual)
	rope_visual.global_position = (start_position + end_position) * 0.5
	rope_visual.global_basis = Basis(Quaternion(Vector3.UP, (end_position - start_position).normalized()))

	var remaining := int(profile.inventory.get("rope", 0)) - 1
	if remaining > 0:
		profile.inventory["rope"] = remaining
	else:
		profile.inventory.erase("rope")
	profile.set_item_equipped("rope", false)
	return true


func attempt_pickup(profile: CharacterProfile, object: Node3D, maximum_items: int = 1) -> int:
	if profile == null or not is_instance_valid(object):
		return 0
	var material_id := str(object.get_meta("resource_material_id", ""))
	if material_id.is_empty():
		return 0
	if not profile.can_add_inventory_item(material_id):
		return 0
	var amount := 0
	var world: Node = knowledge_registry.get_parent()
	if world == null:
		return 0
	for candidate in world.get_children():
		if not candidate is Node3D or not is_instance_valid(candidate):
			continue
		if str(candidate.get_meta("resource_material_id", "")) != material_id:
			continue
		if _node_world_position(candidate).distance_to(_node_world_position(object)) > 1.25:
			continue
		# Remove the persistent chunk record as well as the live node so
		# a deliberately collected resource cannot respawn after streaming.
		if world.has_method("remove_dynamic_object"):
			world.call("remove_dynamic_object", candidate)
		candidate.queue_free()
		amount += 1
		if amount >= maxi(1, maximum_items):
			break
	if amount > 0:
		profile.add_inventory_items(material_id, amount)
	return amount


func attempt_eat(profile: CharacterProfile, state: CharacterState, object: Node3D) -> bool:
	if profile == null or state == null or not is_instance_valid(object):
		return false
	var type_id := str(object.get_meta("object_type_id", ""))
	if type_id.is_empty() or not _get_object_types().has(type_id):
		return false
	if bool(object.get_meta("consumed", false)):
		return false

	if not object.has_meta("consumption_effect"):
		_record_discovery_evidence(profile, type_id, "eating", {
			"outcome": "inedible",
			"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		})
		return false

	var source_bush: Node = object.get_parent()
	var cluster_controller: Node = source_bush
	while cluster_controller != null and not cluster_controller.has_method("harvest_cluster"):
		cluster_controller = cluster_controller.get_parent()
	var harvested_cluster := false
	if cluster_controller != null:
		source_bush = cluster_controller
		harvested_cluster = bool(cluster_controller.call("harvest_cluster", object))
		if not harvested_cluster:
			return false

	var effect: Dictionary = object.get_meta("consumption_effect", {})
	var nutrition := maxf(0.0, float(effect.get("nutrition", 0.0)))
	var damage := maxf(0.0, float(effect.get("damage", 0.0)))
	var poisonous := bool(effect.get("poisonous", damage > 0.0))
	state.hunger = maxf(0.0, state.hunger - nutrition)
	if damage > 0.0:
		state.apply_damage(damage)

	var outcome := "no_nutritional_effect"
	if damage > 0.0 and nutrition > 0.0:
		outcome = "nourishing_and_harmful"
	elif damage > 0.0:
		outcome = "harmful"
	elif nutrition > 0.0:
		outcome = "nourishing"

	if not harvested_cluster:
		object.set_meta("consumed", true)
		if source_bush != null and source_bush.has_method("harvest"):
			source_bush.call("harvest", 1)
	_record_discovery_evidence(profile, type_id, "eating", {
		"outcome": outcome,
		"nutrition": nutrition,
		"damage": damage,
		"poisonous": poisonous,
		"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
	})
	if not harvested_cluster:
		object.queue_free()
	return true

## Drinks from a generated environmental water cell while standing on its dry
## shoreline. The generator remains authoritative for whether the source exists.
func attempt_drink_from_water(
	profile: CharacterProfile,
	state: CharacterState,
	cell: Vector2i,
	meeple_position: Vector3
) -> bool:
	if profile == null or state == null or knowledge_registry == null:
		return false
	var world := knowledge_registry.get_parent()
	if world == null or not world.has_method("sample_water_at_cell") or not world.has_method("get_water_access_position"):
		return false
	var source: Dictionary = world.call("sample_water_at_cell", cell)
	if source.is_empty() or str(source.get("kind", "")) not in ["lake", "stream"]:
		return false
	var access: Dictionary = world.call("get_water_access_position", cell, meeple_position)
	if access.is_empty():
		return false
	var access_position: Vector3 = access.get("position", Vector3.ZERO)
	if Vector2(meeple_position.x, meeple_position.z).distance_to(Vector2(access_position.x, access_position.z)) > 0.8:
		return false
	state.thirst = maxf(0.0, state.thirst - 65.0)
	return true

