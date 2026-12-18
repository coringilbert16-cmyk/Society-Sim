class_name WorldKnowledge
extends Node

## Session-wide object discovery registry. Individual profiles retain their own
## knowledge; this registry only coordinates shared object identities and names.

var object_types: Dictionary = {}


## Records what one individual has observed about one object instance.
## The first individual to encounter a type receives the right to name it.
func observe_object(profile: CharacterProfile, object: Node3D) -> Dictionary:
	if profile == null or not is_instance_valid(object):
		return {}

	if not object.has_meta("object_type_id"):
		return {}

	var type_id := str(object.get_meta("object_type_id")).strip_edges()
	if type_id.is_empty():
		return {}

	var instance_id := str(object.get_meta("discovery_instance_id", object.get_instance_id()))
	var is_new_type := not object_types.has(type_id)
	if is_new_type:
		object_types[type_id] = {
			"object_type_id": type_id,
			"universal_name": "",
			"first_discoverer_id": profile.character_id,
			"evidence": []
		}

	var global_record: Dictionary = object_types[type_id]
	var personal_record: Dictionary = profile.knowledge.get(type_id, {
		"object_type_id": type_id,
		"known_name": "",
		"observed_instances": [],
		"observations": [],
		"evidence": [],
		"can_name": false
	})

	var new_instance := not personal_record["observed_instances"].has(instance_id)
	if new_instance:
		personal_record["observed_instances"].append(instance_id)
		var observation: Dictionary = {}
		if object.has_meta("observation_data"):
			var raw_observation: Variant = object.get_meta("observation_data")
			if raw_observation is Dictionary:
				observation = raw_observation.duplicate(true)
		observation["instance_id"] = instance_id
		observation["observed_at_unix"] = int(Time.get_unix_time_from_system())
		personal_record["observations"].append(observation)

		personal_record["can_name"] = (
			global_record["universal_name"].is_empty()
			and global_record["first_discoverer_id"] == profile.character_id
		)
		profile.knowledge[type_id] = personal_record

		global_record["evidence"].append({
			"individual_id": profile.character_id,
			"method": "observation",
			"instance_id": instance_id,
			"recorded_at_unix": int(Time.get_unix_time_from_system())
		})
		object_types[type_id] = global_record

	return {
		"object_type_id": type_id,
		"new_type": is_new_type,
		"new_instance": new_instance,
		"can_name": bool(personal_record["can_name"]),
		"known_name": str(personal_record["known_name"])
	}


## The first discoverer may establish the universal name exactly once.
func name_object_type(profile: CharacterProfile, type_id: String, proposed_name: String) -> bool:
	if profile == null or not object_types.has(type_id):
		return false

	var clean_name := proposed_name.strip_edges()
	if clean_name.is_empty():
		return false

	var global_record: Dictionary = object_types[type_id]
	if not str(global_record["universal_name"]).is_empty():
		return false
	if str(global_record["first_discoverer_id"]) != profile.character_id:
		return false

	global_record["universal_name"] = clean_name
	object_types[type_id] = global_record

	var personal_record: Dictionary = profile.knowledge.get(type_id, {})
	personal_record["known_name"] = clean_name
	personal_record["can_name"] = false
	profile.knowledge[type_id] = personal_record
	return true


## Explicitly transfers the universal name to an individual.
## Other discoveries remain private until a later sharing system is built.
func learn_object_name(profile: CharacterProfile, type_id: String) -> bool:
	if profile == null or not object_types.has(type_id):
		return false

	var global_record: Dictionary = object_types[type_id]
	var universal_name := str(global_record["universal_name"])
	if universal_name.is_empty():
		return false

	var personal_record: Dictionary = profile.knowledge.get(type_id, {
		"object_type_id": type_id,
		"known_name": "",
		"observed_instances": [],
		"observations": [],
		"evidence": [],
		"can_name": false
	})
	personal_record["known_name"] = universal_name
	personal_record["can_name"] = false
	profile.knowledge[type_id] = personal_record
	return true


## Stores an individual's evidence and a corresponding world-level record.
## method is intended for future breaking/eating interactions as well as observation.
func record_discovery_evidence(
	profile: CharacterProfile,
	type_id: String,
	method: String,
	evidence: Dictionary
) -> bool:
	if profile == null or not object_types.has(type_id):
		return false
	if method not in ["observation", "breaking", "eating"]:
		return false

	var timestamp := int(Time.get_unix_time_from_system())
	var entry := {
		"method": method,
		"evidence": evidence.duplicate(true),
		"recorded_at_unix": timestamp
	}
	var personal_record: Dictionary = profile.knowledge.get(type_id, {
		"object_type_id": type_id,
		"known_name": "",
		"observed_instances": [],
		"observations": [],
		"evidence": [],
		"can_name": false
	})
	personal_record["evidence"].append(entry)
	profile.knowledge[type_id] = personal_record

	var global_record: Dictionary = object_types[type_id]
	global_record["evidence"].append({
		"individual_id": profile.character_id,
		"method": method,
		"evidence": evidence.duplicate(true),
		"recorded_at_unix": timestamp
	})
	object_types[type_id] = global_record
	return true
