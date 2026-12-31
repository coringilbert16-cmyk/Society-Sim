class_name MotivationEvaluator
extends RefCounted

## Scores how strongly an individual is inclined toward a drive-relevant
## opportunity. This is a preference score, not an action priority or ability.
## Critical and routine needs remain governed by the decision controller.

const DRIVE_IDS := [
	"curiosity",
	"exploration",
	"acquisition",
	"comfort",
	"security",
	"social_connection",
	"creativity",
	"mastery",
	"community"
]

## Temperament-only modifiers. Each row is a normalized weighted blend;
## inverse entries represent a low value of the named trait.
const PERSONALITY_WEIGHTS := {
	"curiosity": [["persistence", 0.45, false], ["patience", 0.30, false], ["risk_tolerance", 0.25, false]],
	"exploration": [["risk_tolerance", 0.55, false], ["assertiveness", 0.25, false], ["persistence", 0.20, false]],
	"acquisition": [["selfishness", 0.45, false], ["persistence", 0.35, false], ["assertiveness", 0.20, false]],
	"comfort": [["patience", 0.40, false], ["agreeableness", 0.30, false], ["selfishness", 0.30, false]],
	"security": [["risk_tolerance", 0.55, true], ["patience", 0.25, false], ["persistence", 0.20, false]],
	"social_connection": [["sociability", 0.55, false], ["agreeableness", 0.25, false], ["assertiveness", 0.20, false]],
	"creativity": [["risk_tolerance", 0.40, false], ["persistence", 0.35, false], ["patience", 0.25, false]],
	"mastery": [["persistence", 0.50, false], ["patience", 0.35, false], ["assertiveness", 0.15, false]],
	"community": [["agreeableness", 0.40, false], ["generosity", 0.35, false], ["selfishness", 0.25, true]]
}

const DEFAULT_TRAIT_VALUE := 50.0
const PERSONALITY_INFLUENCE := 0.25


static func generate_drive_set(rng: RandomNumberGenerator = null) -> Dictionary:
	var source := rng
	if source == null:
		source = RandomNumberGenerator.new()
		source.randomize()
	var drives: Dictionary = {}
	for drive_id in DRIVE_IDS:
		# A triangular distribution centers most individuals near 50 while
		# preserving broad individual variation and avoiding fixed archetypes.
		drives[drive_id] = roundi((source.randf() + source.randf()) * 50.0)
	return drives


static func validate_drive_set(drives: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	for raw_drive_id in drives:
		var drive_id := str(raw_drive_id)
		var value: Variant = drives[raw_drive_id]
		if not DRIVE_IDS.has(drive_id):
			problems.append("Unknown innate drive: %s" % drive_id)
		elif typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			problems.append("Innate drive value must be numeric: %s" % drive_id)
		elif float(value) < 0.0 or float(value) > 100.0:
			problems.append("Innate drive must be between 0 and 100: %s" % drive_id)
	return problems


static func score_drive(drive_id: String, drives: Dictionary, personality_traits: Dictionary) -> float:
	if not DRIVE_IDS.has(drive_id):
		return 0.0
	var drive_strength := clampf(float(drives.get(drive_id, 50.0)), 0.0, 100.0)
	var weighted_personality := 0.0
	for entry in PERSONALITY_WEIGHTS[drive_id]:
		var trait_id: String = entry[0]
		var weight: float = entry[1]
		var inverse: bool = entry[2]
		var trait_value := clampf(float(personality_traits.get(trait_id, DEFAULT_TRAIT_VALUE)) / 100.0, 0.0, 1.0)
		if inverse:
			trait_value = 1.0 - trait_value
		weighted_personality += trait_value * weight
	# Personality can shift preference by at most +/-25%; it cannot erase or
	# manufacture an innate drive. Result is bounded to the 0-125 range.
	var personality_factor := 1.0 + (weighted_personality - 0.5) * 2.0 * PERSONALITY_INFLUENCE
	return drive_strength * personality_factor
