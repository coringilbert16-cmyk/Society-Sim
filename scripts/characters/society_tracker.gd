extends RefCounted

## Read-only view of authoritative world/community facts.
## It deliberately stores no duplicate inventory, health, or world-object state.

var world: Node3D


func configure(world_node: Node3D) -> void:
	world = world_node


func capture(member_ids: Array) -> Dictionary:
	var members: Array[Node3D] = []
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return {"population": 0, "fire_count": 0, "lit_fire_count": 0, "shelter_count": 0, "usable_water_source_count": 0}
	var member_lookup: Dictionary = {}
	for member_id in member_ids:
		member_lookup[str(member_id)] = true
	for candidate in world.get_tree().get_nodes_in_group("meeple"):
		if not is_instance_valid(candidate) or not candidate is Node3D:
			continue
		var profile: CharacterProfile = candidate.get("character_profile") as CharacterProfile
		if profile != null and member_lookup.has(profile.character_id):
			members.append(candidate as Node3D)

	var fire_count := 0
	var lit_fire_count := 0
	for fire in world.get_tree().get_nodes_in_group("campfire"):
		if not is_instance_valid(fire) or not fire is Node3D or fire.is_queued_for_deletion():
			continue
		fire_count += 1
		var visual := fire.find_child("CampfireVisual", true, false)
		if visual != null and bool(visual.get("lit")):
			lit_fire_count += 1

	var shelter_count := 0
	for object in world.get_tree().get_nodes_in_group("crafting_world_object"):
		if not is_instance_valid(object) or object.is_queued_for_deletion():
			continue
		if str(object.get("output_id")) == "lean_to":
			shelter_count += 1

	var water_sources := _get_usable_water_sources()
	return {
		"community_id": "",
		"population": members.size(),
		"member_ids": member_ids.duplicate(),
		"fire_count": fire_count,
		"lit_fire_count": lit_fire_count,
		"shelter_count": shelter_count,
		"usable_water_source_count": water_sources.size(),
		"water_source_ids": water_sources
	}


func _get_usable_water_sources() -> Array[String]:
	var result: Array[String] = []
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return result
	var candidates: Array = []
	if world.has_method("get_usable_water_sources"):
		var provided: Variant = world.call("get_usable_water_sources")
		if provided is Array:
			candidates = provided
	else:
		candidates = world.get_tree().get_nodes_in_group("water_source")
	for candidate in candidates:
		var source_id := ""
		if candidate is String:
			# Procedural water bodies are stable world-data identifiers, not
			# scene nodes. Their usability was already checked by the world.
			source_id = str(candidate)
		else:
			if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
				continue
			var usable := true
			if candidate.has_method("is_usable_by_meeples"):
				usable = bool(candidate.call("is_usable_by_meeples"))
			elif candidate.has_meta("usable_by_meeples"):
				usable = bool(candidate.get_meta("usable_by_meeples"))
			if not usable:
				continue
			source_id = str(candidate.get_meta("water_source_id", candidate.name))
			if source_id.is_empty():
				source_id = str(candidate.get_instance_id())
		if source_id.is_empty():
			continue
		if not result.has(source_id):
			result.append(source_id)
	result.sort()
	return result

