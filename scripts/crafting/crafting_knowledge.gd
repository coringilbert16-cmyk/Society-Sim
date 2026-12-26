class_name CraftingKnowledge
extends RefCounted

## Stores recipe knowledge on each individual profile, never on the shared registry.

const VALID_SOURCES := ["innate", "experimentation", "observation", "teaching", "experience", "shared"]


func grant_recipe(
	profile: CharacterProfile,
	recipe_id: String,
	source: String,
	learned_from_character_id: String = "",
	evidence: Dictionary = {}
) -> bool:
	if profile == null or recipe_id.strip_edges().is_empty() or source not in VALID_SOURCES:
		return false
	if profile.known_recipes.has(recipe_id):
		return false
	profile.known_recipes[recipe_id] = {
		"recipe_id": recipe_id,
		"source": source,
		"learned_at_unix": int(Time.get_unix_time_from_system()),
		"learned_from_character_id": learned_from_character_id,
		"evidence": evidence.duplicate(true)
	}
	return true


func has_recipe(profile: CharacterProfile, recipe_id: String) -> bool:
	return profile != null and profile.known_recipes.has(recipe_id)


func get_recipe_record(profile: CharacterProfile, recipe_id: String) -> Dictionary:
	if profile == null:
		return {}
	var record: Variant = profile.known_recipes.get(recipe_id, {})
	return record.duplicate(true) if record is Dictionary else {}


func get_known_recipe_ids(profile: CharacterProfile) -> PackedStringArray:
	var result := PackedStringArray()
	if profile == null:
		return result
	for recipe_id in profile.known_recipes.keys():
		result.append(str(recipe_id))
	result.sort()
	return result
