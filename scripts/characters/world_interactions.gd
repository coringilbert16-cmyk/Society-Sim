extends Node

## Physical interactions are kept separate from the discovery registry.
## The registry remains the public API used by meeples and tests.

var knowledge_registry: Node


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
	if stage == "standing_tree":
		if strength < resistance:
			_record_discovery_evidence(profile, type_id, "breaking", {
				"outcome": "could_not_knock_down",
				"required_force": resistance,
				"applied_force": strength,
				"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
			})
			return false
		object.rotation.z = PI * 0.5
		object.set_meta("break_stage", "fallen_tree")
		object.set_meta("observation_data", {"visible_form": "A fallen woody tree with exposed branches"})
		var tree_world: Node = knowledge_registry.get_parent()
		if tree_world != null and tree_world.has_method("persist_object_state"):
			tree_world.call("persist_object_state", object)
		_record_discovery_evidence(profile, type_id, "breaking", {
			"outcome": "tree_knocked_down",
			"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		})
		return true

	# Any object may declare a force threshold. Standing trees use the
	# threshold above to represent the force needed to knock them down;
	# subsequent breaking (and other breakable objects) uses this shared check.
	if stage != "standing_tree" and object.has_meta("break_resistance") and strength < resistance:
		_record_discovery_evidence(profile, type_id, "breaking", {
			"outcome": "insufficient_force",
			"required_force": resistance,
			"applied_force": strength,
			"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		})
		return false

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
				world.call("spawn_resource_pickup", str(material), object.global_position + offset)

	# Existing berries are real resource objects too; release them rather than
	# replacing them with inventory quantities or duplicating them.
	for child in object.get_children():
		if child is Node3D and str(child.get_meta("object_type_id", "")) == "berry":
			child.set_meta("resource_material_id", "berries")
			var chunk_owner := object.get_parent()
			if chunk_owner != null:
				child.reparent(chunk_owner, true)
			child.add_to_group("perceivable")
			child.add_to_group("resource_pickup")
			if world != null and world.has_method("register_dynamic_object"):
				world.call("register_dynamic_object", child)

	if released.is_empty() and object.get_child_count() == 0:
		return false
	_record_discovery_evidence(profile, type_id, "breaking", {
		"outcome": "resources_released",
		"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id())),
		"resources": released
	})
	if world != null and world.has_method("remove_world_object"):
		world.call("remove_world_object", object)
	object.queue_free()
	return true


func attempt_pickup(profile: CharacterProfile, object: Node3D, maximum_items: int = 1) -> int:
	if profile == null or not is_instance_valid(object):
		return 0
	var material_id := str(object.get_meta("resource_material_id", ""))
	if material_id.is_empty():
		return 0
	var amount := 0
	var world: Node = knowledge_registry.get_parent()
	if world == null:
		return 0
	for candidate in world.find_children("*", "Node3D", true, false):
		if not candidate is Node3D or not is_instance_valid(candidate):
			continue
		if not candidate.is_in_group("resource_pickup"):
			continue
		if str(candidate.get_meta("resource_material_id", "")) != material_id:
			continue
		if candidate.global_position.distance_to(object.global_position) > 1.25:
			continue
		if world.has_method("remove_dynamic_object"):
			world.call("remove_dynamic_object", candidate)
		candidate.queue_free()
		amount += 1
		if amount >= maxi(1, maximum_items):
			break
	if amount > 0:
		profile.inventory[material_id] = int(profile.inventory.get(material_id, 0)) + amount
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

	var effect: Dictionary = object.get_meta("consumption_effect", {})
	var nutrition := maxf(0.0, float(effect.get("nutrition", 0.0)))
	var damage := maxf(0.0, float(effect.get("damage", 0.0)))
	var poisonous := bool(effect.get("poisonous", damage > 0.0))
	state.hunger = maxf(0.0, state.hunger - nutrition)
	if damage > 0.0:
		state.apply_damage(damage, profile.get_constitution())

	var outcome := "no_nutritional_effect"
	if damage > 0.0 and nutrition > 0.0:
		outcome = "nourishing_and_harmful"
	elif damage > 0.0:
		outcome = "harmful"
	elif nutrition > 0.0:
		outcome = "nourishing"

	object.set_meta("consumed", true)
	var source_bush := object.get_parent()
	if source_bush != null and source_bush.has_method("harvest"):
		source_bush.call("harvest", 1)
		var world: Node = knowledge_registry.get_parent()
		if world != null and world.has_method("persist_object_state"):
			world.call("persist_object_state", source_bush)
	_record_discovery_evidence(profile, type_id, "eating", {
		"outcome": outcome,
		"nutrition": nutrition,
		"damage": damage,
		"poisonous": poisonous,
		"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
	})
	var world: Node = knowledge_registry.get_parent()
	if world != null and world.has_method("remove_world_object"):
		world.call("remove_world_object", object)
	object.queue_free()
	return true
