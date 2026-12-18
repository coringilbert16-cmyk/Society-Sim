class_name WorldKnowledge
extends Node

const LanguageScript = preload("res://scripts/characters/discovery_language.gd")

## Session-wide object discovery registry. Individual profiles retain their own
## knowledge; this registry coordinates stable identities and universal names.

var object_types: Dictionary = {}


func _generate_unique_name(seed_text: String) -> String:
	var candidate := LanguageScript.generate_object_name(seed_text)
	var attempt := 1
	while _name_is_used(candidate):
		candidate = LanguageScript.generate_object_name(seed_text + ":" + str(attempt))
		attempt += 1
	return candidate


func _name_is_used(candidate: String) -> bool:
	for record in object_types.values():
		if str(record.get("universal_name", "")).to_lower() == candidate.to_lower():
			return true
	return false


func _empty_personal_record(type_id: String) -> Dictionary:
	return {
		"object_type_id": type_id,
		"known_name": "",
		"observed_instances": [],
		"observations": [],
		"evidence": []
	}


## Each individual records its own observation. The first observer creates the
## universal name; later observers do not automatically learn that name.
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
		var generated_name := _generate_unique_name(profile.character_id + ":" + type_id)
		object_types[type_id] = {
			"object_type_id": type_id,
			"universal_name": generated_name,
			"first_discoverer_id": profile.character_id,
			"evidence": []
		}

	var global_record: Dictionary = object_types[type_id]
	var personal_record: Dictionary = profile.knowledge.get(
		type_id, _empty_personal_record(type_id)
	)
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

		# The first discoverer knows the word they just created. Others do not.
		if is_new_type:
			personal_record["known_name"] = str(global_record["universal_name"])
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
		"known_name": str(personal_record["known_name"])
	}


## Kept as an explicit API for later language/renaming experiments. Once named,
## a global object type cannot be renamed by another individual.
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
	var personal_record: Dictionary = profile.knowledge.get(type_id, _empty_personal_record(type_id))
	personal_record["known_name"] = clean_name
	profile.knowledge[type_id] = personal_record
	return true


func learn_object_name(profile: CharacterProfile, type_id: String) -> bool:
	if profile == null or not object_types.has(type_id):
		return false
	var universal_name := str(object_types[type_id]["universal_name"])
	if universal_name.is_empty():
		return false
	var personal_record: Dictionary = profile.knowledge.get(type_id, _empty_personal_record(type_id))
	personal_record["known_name"] = universal_name
	profile.knowledge[type_id] = personal_record
	return true


## A physical experiment produces an individual's evidence and a global record
## of that evidence. The global registry does not turn one result into certainty.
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
	var personal_record: Dictionary = profile.knowledge.get(type_id, _empty_personal_record(type_id))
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


func _record_material_discovery(profile: CharacterProfile, material_id: String) -> String:
	var type_id := "material_" + material_id
	var is_new_type := not object_types.has(type_id)
	if is_new_type:
		object_types[type_id] = {
			"object_type_id": type_id,
			"universal_name": _generate_unique_name(profile.character_id + ":" + type_id),
			"first_discoverer_id": profile.character_id,
			"evidence": []
		}
	var personal_record: Dictionary = profile.knowledge.get(type_id, _empty_personal_record(type_id))
	if is_new_type:
		personal_record["known_name"] = str(object_types[type_id]["universal_name"])
	var observation := {
		"visible_form": "A recovered constituent material",
		"material_id": material_id,
		"observed_at_unix": int(Time.get_unix_time_from_system())
	}
	personal_record["observations"].append(observation)
	profile.knowledge[type_id] = personal_record
	var global_record: Dictionary = object_types[type_id]
	global_record["evidence"].append({
		"individual_id": profile.character_id,
		"method": "breaking",
		"material_observed": material_id,
		"recorded_at_unix": int(Time.get_unix_time_from_system())
	})
	object_types[type_id] = global_record
	return str(personal_record["known_name"])


func attempt_break(profile: CharacterProfile, object: Node3D) -> bool:
	if profile == null or not is_instance_valid(object):
		return false
	var type_id := str(object.get_meta("object_type_id", ""))
	if type_id.is_empty() or not object_types.has(type_id):
		return false
	if bool(object.get_meta("broken", false)):
		return false

	var yields: Dictionary = object.get_meta("break_yields", {})
	if yields.is_empty():
		record_discovery_evidence(profile, type_id, "breaking", {
			"outcome": "could_not_break",
			"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
		})
		return false

	var recovered: Dictionary = {}
	var discovered_part_names: Dictionary = {}
	for material in yields:
		var amount := int(yields[material])
		if amount <= 0:
			continue
		var current := int(profile.inventory.get(str(material), 0))
		profile.inventory[str(material)] = current + amount
		recovered[str(material)] = amount
		discovered_part_names[str(material)] = _record_material_discovery(profile, str(material))

	if recovered.is_empty():
		return false

	object.set_meta("broken", true)
	record_discovery_evidence(profile, type_id, "breaking", {
		"outcome": "parts_recovered",
		"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id())),
		"parts": recovered,
		"part_names": discovered_part_names
	})
	object.queue_free()
	return true


func attempt_eat(profile: CharacterProfile, state: CharacterState, object: Node3D) -> bool:
	if profile == null or state == null or not is_instance_valid(object):
		return false
	var type_id := str(object.get_meta("object_type_id", ""))
	if type_id.is_empty() or not object_types.has(type_id):
		return false
	if bool(object.get_meta("consumed", false)):
		return false

	if not object.has_meta("consumption_effect"):
		record_discovery_evidence(profile, type_id, "eating", {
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
		state.apply_damage(damage)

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
	record_discovery_evidence(profile, type_id, "eating", {
		"outcome": outcome,
		"nutrition": nutrition,
		"damage": damage,
		"poisonous": poisonous,
		"instance_id": str(object.get_meta("discovery_instance_id", object.get_instance_id()))
	})
	object.queue_free()
	return true
