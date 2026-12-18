class_name CharacterProfile
extends Resource

## Persistent characteristics and accumulated experience for one individual.
## Temporary needs, emotions, fatigue, and injuries belong in CharacterState.

@export var character_id: String = ""
@export var display_name: String = ""

## Stable, innate characteristics. Keys are TraitCatalog trait IDs.
## The numeric scale and population distributions have not been selected.
@export var innate_traits: Dictionary = {}

## Acquired capabilities. Ability records are created dynamically; there is
## no required global catalog of skills or occupations.
@export var developed_abilities: Array[DevelopedAbility] = []

## Contextual records of what this individual has attempted and experienced.
@export var experience_records: Array[CharacterExperience] = []

## Information the individual has learned about the world.
## Knowledge is distinct from practical ability.
@export var knowledge: Dictionary = {}

## Personal memories are distinct from raw experience records.
@export var memories: Array[Dictionary] = []

## Relationship records keyed by another character's ID.
@export var relationships: Dictionary = []


## Adds an experience record without requiring an existing ability.
## Missing IDs are generated per character; duplicate IDs are rejected.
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
