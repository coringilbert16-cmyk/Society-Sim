class_name CharacterProfile
extends Resource

## Persistent characteristics and accumulated experience for one individual.
## Temporary needs, emotions, health conditions, and injuries belong in CharacterState.

@export var character_id: String = ""
@export var display_name: String = ""
@export var innate_traits: Dictionary = {}
@export var developed_abilities: Array[DevelopedAbility] = []
@export var experience_records: Array[CharacterExperience] = []
@export var knowledge: Dictionary = {}
@export var memories: Array[Dictionary] = []
@export var relationships: Dictionary = {}

## Material carried by this individual, keyed by canonical material ID.
@export var inventory: Dictionary = {}


## Returns baseline Strength; temporary condition effects are handled elsewhere.
## The fallback preserves the prototype value until trait generation is implemented.
func get_strength() -> float:
	return float(innate_traits.get("strength", 2.0))


## Returns baseline Endurance; health conditions are separate.
## The fallback preserves the prototype default until trait generation is implemented.
func get_endurance() -> float:
	return float(innate_traits.get("endurance", 2.0))


## Returns baseline Agility; temporary condition effects are handled elsewhere.
## The fallback preserves the prototype default until trait generation is implemented.
func get_agility() -> float:
	return float(innate_traits.get("agility", 2.0))


## Returns baseline Constitution; current health conditions are separate.
## The fallback preserves the prototype default until trait generation is implemented.
func get_constitution() -> float:
	return float(innate_traits.get("constitution", 2.0))


## Returns baseline Speed; current movement limits are handled elsewhere.
## The fallback preserves the prototype default until trait generation is implemented.
func get_speed() -> float:
	return float(innate_traits.get("speed", 2.0))


func add_experience_record(experience: CharacterExperience) -> bool:
	if experience == null:
		return false
	if experience.experience_id.strip_edges().is_empty():
		var sequence := experience_records.size() + 1
		var prefix := character_id if not character_id.is_empty() else "character"
		var generated_id := "%s_experience_%04d" % [prefix, sequence]
		while has_experience_record(generated_id):
			sequence += 1
			generated_id = "%s_experience_%04d" % [prefix, sequence]
		experience.experience_id = generated_id
	elif has_experience_record(experience.experience_id):
		return false
	if experience.recorded_at_unix <= 0:
		experience.recorded_at_unix = int(Time.get_unix_time_from_system())
	experience_records.append(experience)
	return true


func has_experience_record(experience_id: String) -> bool:
	for record in experience_records:
		if record != null and record.experience_id == experience_id:
			return true
	return false


func get_experience_record(experience_id: String) -> CharacterExperience:
	for record in experience_records:
		if record != null and record.experience_id == experience_id:
			return record
	return null
