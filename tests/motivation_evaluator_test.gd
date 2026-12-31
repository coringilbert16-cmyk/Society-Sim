extends SceneTree

const Evaluator = preload("res://scripts/characters/motivation_evaluator.gd")
const Profile = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 481516
	var first := Evaluator.generate_drive_set(rng)
	rng.seed = 481516
	var repeated := Evaluator.generate_drive_set(rng)
	_check(first == repeated, "drive generation is deterministic for a supplied random seed", failures)
	_check(first.size() == 9, "each individual receives all nine approved innate drives", failures)
	for drive_id in Evaluator.DRIVE_IDS:
		_check(float(first[drive_id]) >= 0.0 and float(first[drive_id]) <= 100.0, "drive %s remains within 0-100" % drive_id, failures)
	_check(Evaluator.validate_drive_set({"community": 101.0}).size() == 1, "out-of-range drive values are rejected", failures)
	_check(Evaluator.validate_drive_set({"unknown_drive": 50.0}).size() == 1, "unknown drive identifiers are rejected", failures)

	var profile: CharacterProfile = Profile.new()
	_check(profile.set_innate_drives({"community": 82.0, "social_connection": 18.0}), "profile stores independent social and community drives", failures)
	_check(is_equal_approx(profile.get_innate_drive("community"), 82.0), "profile returns the assigned community drive", failures)
	_check(is_equal_approx(profile.get_innate_drive("social_connection"), 18.0), "profile returns the assigned social connection drive", failures)
	_check(not profile.set_innate_drives({"community": 120.0}), "profile rejects invalid drive overrides", failures)

	var drive := {"community": 70.0}
	var warm_personality := {"agreeableness": 90.0, "generosity": 90.0, "selfishness": 10.0}
	var self_focused_personality := {"agreeableness": 10.0, "generosity": 10.0, "selfishness": 90.0}
	var warm_score := Evaluator.score_drive("community", drive, warm_personality)
	var self_focused_score := Evaluator.score_drive("community", drive, self_focused_personality)
	_check(warm_score > self_focused_score, "agreeableness, generosity, and selfishness independently shape community motivation", failures)
	_check(warm_score <= 87.5 and self_focused_score >= 52.5, "personality influence is bounded to plus or minus 25 percent", failures)
	_check(is_equal_approx(Evaluator.score_drive("community", drive, {}), 70.0), "missing personality values use a neutral midpoint", failures)
	_check(is_equal_approx(Evaluator.score_drive("not_a_drive", drive, {}), 0.0), "unknown drive scoring safely returns zero", failures)

	var equal_drives := {"exploration": 75.0}
	var cautious := {"risk_tolerance": 10.0, "assertiveness": 50.0, "persistence": 50.0}
	var adventurous := {"risk_tolerance": 90.0, "assertiveness": 50.0, "persistence": 50.0}
	_check(
		Evaluator.score_drive("exploration", equal_drives, adventurous) > Evaluator.score_drive("exploration", equal_drives, cautious),
		"equal innate exploration drives can produce different preferences through personality",
		failures
	)

	if failures.is_empty():
		print("MOTIVATION EVALUATOR TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
