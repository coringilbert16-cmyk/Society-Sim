class_name TraitGenerator
extends RefCounted

## Creates distinct, plausible starting profiles. Trait correlations are not
## modeled yet; each trait is sampled independently around a human baseline.

const GENERAL_TRAIT_MEAN := 50.0
const GENERAL_TRAIT_DEVIATION := 15.0
const SPEED_MEAN_METRES_PER_SECOND := 1.4
const SPEED_DEVIATION_METRES_PER_SECOND := 0.25
const SPEED_PLAUSIBLE_MIN := 0.7
const SPEED_PLAUSIBLE_MAX := 2.2


static func generate_random_trait_set(rng: RandomNumberGenerator) -> Dictionary:
	var traits: Dictionary = {}
	if rng == null:
		return traits

	for trait_id_variant in TraitCatalog.get_trait_ids():
		var trait_id := str(trait_id_variant)
		if trait_id == "speed":
			traits[trait_id] = snappedf(
				clampf(
					rng.randfn(SPEED_MEAN_METRES_PER_SECOND, SPEED_DEVIATION_METRES_PER_SECOND),
					SPEED_PLAUSIBLE_MIN,
					SPEED_PLAUSIBLE_MAX
				),
				0.01
			)
		else:
			traits[trait_id] = clampi(
				int(round(rng.randfn(GENERAL_TRAIT_MEAN, GENERAL_TRAIT_DEVIATION))),
				TraitCatalog.GENERAL_PHYSICAL_MIN,
				TraitCatalog.GENERAL_PHYSICAL_MAX
			)

	return traits


## Validates supplied innate values.
static func validate_trait_set(traits: Dictionary) -> Array[String]:
	var problems: Array[String] = []

	for raw_trait_id in traits:
		var trait_id := str(raw_trait_id)
		var value: Variant = traits[raw_trait_id]
		if not TraitCatalog.has_trait(trait_id):
			problems.append("Unknown trait: %s" % trait_id)
			continue

		if trait_id in TraitCatalog.GENERAL_PHYSICAL_TRAITS:
			if typeof(value) != TYPE_INT:
				problems.append("%s must be an integer from 0 to 100" % trait_id.capitalize())
			elif int(value) < TraitCatalog.GENERAL_PHYSICAL_MIN or int(value) > TraitCatalog.GENERAL_PHYSICAL_MAX:
				problems.append("%s must be between 0 and 100" % trait_id.capitalize())
		elif trait_id == "speed":
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				problems.append("Speed must be a numeric value in metres per second")
			elif float(value) < TraitCatalog.SPEED_MIN_METRES_PER_SECOND or float(value) > TraitCatalog.SPEED_MAX_METRES_PER_SECOND:
				problems.append("Speed must be between 0 and 12.4 metres per second")
		elif typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			problems.append("Trait value must be numeric: %s" % trait_id)

	return problems
