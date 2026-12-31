class_name InterestDevelopment
extends RefCounted

## Converts recorded experiences into persistent activity preferences.
## Interests are preferences, never skill or proficiency measurements.

const MIN_STRENGTH := 0.0
const MAX_STRENGTH := 100.0
const DECAY_GRACE_DAYS := 7.0
const DECAY_PER_DAY := 0.08
const MAX_DECAY_DAYS_PER_UPDATE := 365.0

## Maps common experience tags to stable, extensible interest categories.
## Unknown non-empty tags remain valid categories using their normalized form.
const TAG_ALIASES := {
	"craft": "crafting",
	"crafting": "crafting",
	"make": "crafting",
	"making": "crafting",
	"gather": "gathering",
	"gathering": "gathering",
	"forage": "gathering",
	"foraging": "gathering",
	"hunt": "hunting",
	"hunting": "hunting",
	"fish": "fishing",
	"fishing": "fishing",
	"build": "construction",
	"building": "construction",
	"construction": "construction",
	"explore": "exploration",
	"exploring": "exploration",
	"exploration": "exploration",
	"farm": "agriculture",
	"farming": "agriculture",
	"agriculture": "agriculture",
	"social": "socializing",
	"socializing": "socializing",
	"conversation": "socializing",
	"observe": "observation",
	"observing": "observation",
	"observation": "observation"
}


static func normalize_category(raw_tag: String) -> String:
	var normalized := raw_tag.strip_edges().to_lower().replace(" ", "_").replace("-", "_")
	while normalized.contains("__"):
		normalized = normalized.replace("__", "_")
	return str(TAG_ALIASES.get(normalized, normalized))


static func apply_experience(
	interests: Dictionary,
	experience: CharacterExperience,
	personality_traits: Dictionary
) -> Dictionary:
	var updated := interests.duplicate(true)
	if experience == null:
		return updated
	var now := experience.recorded_at_unix
	if now <= 0:
		now = int(Time.get_unix_time_from_system())
	_decay_all(updated, now)
	var tags: Array[String] = []
	for raw_tag in experience.interest_tags:
		var category := normalize_category(raw_tag)
		if not category.is_empty() and not tags.has(category):
			tags.append(category)
	# Existing experience context tags remain a backward-compatible source.
	if tags.is_empty():
		for raw_tag in experience.context_tags:
			var category := normalize_category(raw_tag)
			if not category.is_empty() and not tags.has(category):
				tags.append(category)
	if tags.is_empty():
		return updated

	var persistence := clampf(float(personality_traits.get("persistence", 50.0)), 0.0, 100.0)
	var patience := clampf(float(personality_traits.get("patience", 50.0)), 0.0, 100.0)
	var failure_resilience := 1.0 - 0.5 * ((persistence + patience) / 200.0)
	var change := _outcome_change(experience.outcome_type, failure_resilience)
	for category in tags:
		var entry: Dictionary = updated.get(category, {}).duplicate(true)
		if entry.is_empty():
			entry = {
				"strength": 5.0,
				"experience_count": 0,
				"successful_experiences": 0,
				"failed_experiences": 0,
				"first_experienced_at_unix": now,
				"last_experienced_at_unix": now,
				"last_decay_at_unix": now,
				"last_outcome": "not_assessed",
				"source_tags": []
			}
		# Discovery creates a small initial interest; meaningful outcomes and
		# repeated exposure then determine whether it grows or fades.
		entry["strength"] = clampf(float(entry.get("strength", 5.0)) + change, MIN_STRENGTH, MAX_STRENGTH)
		entry["experience_count"] = int(entry.get("experience_count", 0)) + 1
		if experience.outcome_type == CharacterExperience.OutcomeType.SUCCESSFUL:
			entry["successful_experiences"] = int(entry.get("successful_experiences", 0)) + 1
		elif experience.outcome_type == CharacterExperience.OutcomeType.FAILED:
			entry["failed_experiences"] = int(entry.get("failed_experiences", 0)) + 1
		entry["last_experienced_at_unix"] = now
		entry["last_decay_at_unix"] = now
		entry["last_outcome"] = _outcome_name(experience.outcome_type)
		var source_tags: Array = entry.get("source_tags", [])
		var source_interest_tags: Array[String] = experience.interest_tags if not experience.interest_tags.is_empty() else experience.context_tags
		for raw_tag in source_interest_tags:
			if not source_tags.has(raw_tag):
				source_tags.append(raw_tag)
		entry["source_tags"] = source_tags
		updated[category] = entry
	return updated


static func _outcome_change(outcome: int, failure_resilience: float) -> float:
	match outcome:
		CharacterExperience.OutcomeType.SUCCESSFUL:
			return 4.0
		CharacterExperience.OutcomeType.PARTIAL:
			return 2.0
		CharacterExperience.OutcomeType.FAILED:
			return -2.0 * failure_resilience
		CharacterExperience.OutcomeType.INCONCLUSIVE:
			return 1.0
		_:
			return 1.5


static func _decay_all(interests: Dictionary, now: int) -> void:
	for category in interests.keys():
		var entry: Dictionary = interests[category].duplicate(true)
		var last_experienced := int(entry.get("last_experienced_at_unix", now))
		var decay_start := last_experienced + int(DECAY_GRACE_DAYS * 86400.0)
		var last_decay := int(entry.get("last_decay_at_unix", decay_start))
		var decay_from := maxi(last_decay, decay_start)
		var elapsed_days := maxf(0.0, float(now - decay_from) / 86400.0)
		var decay_days := minf(elapsed_days, MAX_DECAY_DAYS_PER_UPDATE)
		if decay_days > 0.0:
			entry["strength"] = maxf(MIN_STRENGTH, float(entry.get("strength", 0.0)) - decay_days * DECAY_PER_DAY)
		entry["last_decay_at_unix"] = now
		interests[category] = entry


static func _outcome_name(outcome: int) -> String:
	match outcome:
		CharacterExperience.OutcomeType.SUCCESSFUL: return "successful"
		CharacterExperience.OutcomeType.PARTIAL: return "partial"
		CharacterExperience.OutcomeType.FAILED: return "failed"
		CharacterExperience.OutcomeType.INCONCLUSIVE: return "inconclusive"
		_: return "not_assessed"
