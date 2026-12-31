extends SceneTree

const Development = preload("res://scripts/characters/interest_development.gd")
const Experience = preload("res://scripts/characters/character_experience.gd")
const Profile = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var profile: CharacterProfile = Profile.new()
	profile.character_id = "interest_test"
	var first := _experience("gathering", Experience.OutcomeType.SUCCESSFUL, 1_000_000)
	_check(profile.add_experience_record(first), "profile accepts a new experience record", failures)
	_check(profile.acquired_interests.has("gathering"), "recorded experience creates an acquired interest", failures)
	var initial_strength := profile.get_interest_strength("gathering")
	_check(initial_strength > 5.0, "positive experience strengthens an interest", failures)
	_check(profile.get_interest_experience_count("gathering") == 1, "interest tracks supporting experience count", failures)

	var repeat := _experience("foraging", Experience.OutcomeType.SUCCESSFUL, 1_000_100)
	_check(profile.add_experience_record(repeat), "profile accepts repeated experience", failures)
	_check(profile.get_interest_strength("gathering") > initial_strength, "repeated positive exposure further strengthens the same normalized interest", failures)
	_check(profile.get_interest_experience_count("gathering") == 2, "repeated experience increments the interest history", failures)

	var failure_low_persistence := _experience("construction", Experience.OutcomeType.FAILED, 1_000_200)
	profile.innate_traits["persistence"] = 0.0
	profile.innate_traits["patience"] = 0.0
	profile.add_experience_record(failure_low_persistence)
	var low_resilience := profile.get_interest_strength("construction")
	var failure_high_persistence := _experience("construction", Experience.OutcomeType.FAILED, 1_000_300)
	profile.innate_traits["persistence"] = 100.0
	profile.innate_traits["patience"] = 100.0
	profile.add_experience_record(failure_high_persistence)
	_check(profile.get_interest_strength("construction") > low_resilience - 2.0, "persistence and patience reduce the discouraging effect of failure", failures)
	_check(profile.get_interest_failure_count("construction") == 2, "failed experiences are tracked without converting interest into skill", failures)

	var unknown_tag := _experience("bee keeping", Experience.OutcomeType.PARTIAL, 1_000_400)
	profile.add_experience_record(unknown_tag)
	_check(profile.acquired_interests.has("bee_keeping"), "unknown activity tags remain extensible interest categories", failures)

	var social := _experience("socializing", Experience.OutcomeType.INCONCLUSIVE, 1_000_500)
	profile.add_experience_record(social)
	_check(profile.acquired_interests.has("socializing"), "explicit interest tags are supported", failures)
	_check(profile.get_interest_strength("socializing") > 0.0, "inconclusive exposure can establish a small interest", failures)

	var invalid := Experience.new()
	invalid.experience_id = "interest_test_experience_0001"
	_check(not profile.add_experience_record(invalid), "duplicate experience IDs do not change interests", failures)

	var stale := {"exploration": {"strength": 50.0, "experience_count": 1, "last_experienced_at_unix": 1_000_000}}
	var decayed := Development.apply_experience(stale, _experience("gathering", Experience.OutcomeType.NOT_ASSESSED, 1_000_000 + 30 * 86400), {})
	_check(float(decayed["exploration"]["strength"]) < 50.0, "interests fade gradually after disuse", failures)
	_check(float(decayed["exploration"]["strength"]) > 40.0, "interest decay is gradual rather than immediate deletion", failures)
	var daily := stale.duplicate(true)
	for day in range(1, 24):
		daily = Development.apply_experience(daily, _experience("", Experience.OutcomeType.NOT_ASSESSED, 1_000_000 + day * 86400), {})
	_check(is_equal_approx(float(daily["exploration"]["strength"]), float(decayed["exploration"]["strength"])), "repeated periodic decay matches elapsed-time decay without compounding", failures)

	if failures.is_empty():
		print("ACQUIRED INTEREST DEVELOPMENT TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _experience(tag: String, outcome: int, timestamp: int) -> CharacterExperience:
	var record: CharacterExperience = Experience.new()
	record.activity_description = tag
	record.interest_tags = [tag]
	record.outcome_type = outcome
	record.recorded_at_unix = timestamp
	return record


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
