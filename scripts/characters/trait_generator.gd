class_name TraitGenerator
extends RefCounted

## Trait population generation will be implemented after correlation rules
## and population distributions are designed. No correlations are assumed here.

static func make_neutral_trait_set() -> Dictionary:
	var traits := {}
	for trait_id in TraitCatalog.DEFINITIONS:
		traits[trait_id] = TraitCatalog.NEUTRAL_VALUE
	return traits

static func validate_trait_set(traits: Dictionary) -> Array[String]:
	var problems: Array[String] = []

	for trait_id in traits:
		if not TraitCatalog.has_trait(str(trait_id)):
			problems.append("Unknown trait: %s" % str(trait_id))
		elif typeof(traits[trait_id]) != TYPE_INT and typeof(traits[trait_id]) != TYPE_FLOAT:
			problems.append("Trait value must be numeric: %s" % str(trait_id))
		else:
			var value := float(traits[trait_id])
			if value < TraitCatalog.MIN_VALUE or value > TraitCatalog.MAX_VALUE:
				problems.append("Trait value outside 0-100 range: %s" % str(trait_id))

	for trait_id in TraitCatalog.DEFINITIONS:
		if not traits.has(trait_id):
			problems.append("Missing trait: %s" % trait_id)

	return problems
