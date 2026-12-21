class_name TraitCatalog
extends RefCounted

## Shared scale for general physical traits.
const GENERAL_PHYSICAL_MIN := 0
const GENERAL_PHYSICAL_MAX := 100
## Approximate peak human sprint speed; used as the upper reference bound.
const SPEED_MIN_METRES_PER_SECOND := 0.0
const SPEED_MAX_METRES_PER_SECOND := 12.4

const GENERAL_PHYSICAL_TRAITS := ["strength", "endurance", "agility", "constitution"]

## Only currently implemented physical traits are catalogued here.
const CATEGORIES := {
	"physical": ["strength", "endurance", "agility", "constitution", "speed"]
}

const DEFINITIONS := {
	"strength": {"display_name": "Strength", "category": "physical", "description": "Natural capacity to exert physical force, including lifting, carrying, pushing, pulling, breaking, and force applied in physical attacks. It also contributes to physical damage resistance, but is not its sole determinant.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"endurance": {"display_name": "Endurance", "category": "physical", "description": "Natural capacity to sustain physical exertion over time, resist fatigue, and maintain performance as fatigue increases.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"agility": {"display_name": "Agility", "category": "physical", "description": "Natural capacity for coordination and controlled maneuverability, including dodging attacks, navigating difficult terrain and narrow spaces, jumping, climbing, changing direction, and recovering control of movement.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"constitution": {"display_name": "Constitution", "category": "physical", "description": "Natural physical resilience: resistance to illness and disease, resilience to physical injury, recovery from illness and injury, and general resilience under adverse conditions. It also influences how quickly the exposure meter fills and drains.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"speed": {"display_name": "Speed", "category": "physical", "description": "Maximum natural movement pace in metres per second, using real human movement speeds as its reference.", "value_type": "float", "unit": "m/s", "minimum": 0.0, "maximum": 12.4}
}

static func get_trait_ids(category: String = "") -> Array:
	if category.is_empty():
		return DEFINITIONS.keys()
	return CATEGORIES.get(category, []).duplicate()


static func has_trait(trait_id: String) -> bool:
	return DEFINITIONS.has(trait_id)
