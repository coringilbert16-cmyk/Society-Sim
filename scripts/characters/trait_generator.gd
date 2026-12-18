class_name TraitGenerator
extends RefCounted

## Trait population generation will be implemented after the value scale,
## correlation rules, and population distributions are designed.
## This scaffold validates supplied values but does not invent defaults.

static func validate_trait_set(traits: Dictionary) -> Array[String]:
	var problems: Array[String] = []

	for trait_id in traits:
		if not TraitCatalog.has_trait(str(trait_id)):
			problems.append("Unknown trait: %s" % str(trait_id))
		elif typeof(traits[trait_id]) != TYPE_INT and typeof(traits[trait_id]) != TYPE_FLOAT:
			problems.append("Trait value must be numeric: %s" % str(trait_id))

	for trait_id in TraitCatalog.DEFINITIONS:
		if not traits.has(trait_id):
			problems.append("Missing trait: %s" % trait_id)

	return problems
