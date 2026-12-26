class_name TraitGenerator
extends RefCounted

## Generates varied but bounded innate traits and validates supplied values.

static func generate_trait_set(rng: RandomNumberGenerator = null) -> Dictionary:
	var source := rng
	if source == null:
		source = RandomNumberGenerator.new()
		source.randomize()
	var traits: Dictionary = {}
	for trait_id in TraitCatalog.get_trait_ids():
		if trait_id == "speed":
			traits[trait_id] = snappedf(source.randf_range(1.0, 2.0), 0.01)
		else:
			# Triangular distribution keeps most values near the middle while
			# allowing genuinely distinct individuals across the 0-100 scale.
			traits[trait_id] = roundi((source.randf() + source.randf()) * 50.0)
	return traits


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
