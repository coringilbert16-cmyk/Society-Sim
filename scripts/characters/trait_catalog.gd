class_name TraitCatalog
extends RefCounted

## Shared scale for general physical traits.
const GENERAL_PHYSICAL_MIN := 0
const GENERAL_PHYSICAL_MAX := 100
## Approximate peak human sprint speed; used as the upper reference bound.
const SPEED_MIN_METRES_PER_SECOND := 0.0
const SPEED_MAX_METRES_PER_SECOND := 12.4

const GENERAL_PHYSICAL_TRAITS := ["strength", "endurance", "agility", "constitution"]

## Approved innate trait definitions for Society Sim.
const CATEGORIES := {
	"physical": ["strength", "endurance", "agility", "constitution", "speed"],
	"perception": ["sight", "hearing", "smell"],
	"cognitive": ["reasoning", "learning", "memory", "planning", "perception", "creativity", "curiosity"],
	"temperament": ["sociability", "agreeableness", "assertiveness", "aggressiveness", "risk_tolerance", "patience", "persistence", "generosity", "selfishness"]
}

const DEFINITIONS := {
	"strength": {"display_name": "Strength", "category": "physical", "description": "Natural capacity to exert physical force, including lifting, carrying, pushing, pulling, breaking, and force applied in physical attacks. It also contributes to physical damage resistance, but is not its sole determinant.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"endurance": {"display_name": "Endurance", "category": "physical", "description": "Natural capacity to sustain physical exertion over time, resist fatigue, and maintain performance as fatigue increases.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"agility": {"display_name": "Agility", "category": "physical", "description": "Natural capacity for coordination and controlled maneuverability, including dodging attacks, navigating difficult terrain and narrow spaces, jumping, climbing, changing direction, and recovering control of movement.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"constitution": {"display_name": "Constitution", "category": "physical", "description": "Natural physical resilience: resistance to illness and disease, resilience to physical injury, recovery from illness and injury, and general resilience under adverse conditions. It also influences how quickly the exposure meter fills and drains.", "value_type": "integer", "minimum": 0, "maximum": 100},
	"speed": {"display_name": "Speed", "category": "physical", "description": "Maximum natural movement pace in metres per second, using real human movement speeds as its reference.", "value_type": "float", "unit": "m/s", "minimum": 0.0, "maximum": 12.4},
	"sight": {"display_name": "Sight", "category": "perception", "description": "Ability to visually detect details and objects at a distance."},
	"hearing": {"display_name": "Hearing", "category": "perception", "description": "Ability to detect sounds, including faint sounds and their direction."},
	"smell": {"display_name": "Smell", "category": "perception", "description": "Ability to detect and distinguish scents in the environment."},
	"reasoning": {"display_name": "Reasoning", "category": "cognitive", "description": "Ability to understand situations, connect information, and solve problems."},
	"learning": {"display_name": "Learning", "category": "cognitive", "description": "Ability to acquire skills and adapt based on experience."},
	"memory": {"display_name": "Memory", "category": "cognitive", "description": "Ability to retain and recall information and past experiences."},
	"planning": {"display_name": "Planning", "category": "cognitive", "description": "Ability to anticipate future needs and organize actions toward goals."},
	"perception": {"display_name": "Perception", "category": "cognitive", "description": "Ability to interpret and make sense of information detected by the senses."},
	"creativity": {"display_name": "Creativity", "category": "cognitive", "description": "Ability to form novel ideas and find unfamiliar approaches to problems."},
	"curiosity": {"display_name": "Curiosity", "category": "cognitive", "description": "Tendency to seek unfamiliar information, explore possibilities, and investigate how things work."},
	"sociability": {"display_name": "Sociability", "category": "temperament", "description": "Tendency to seek and enjoy interaction with other individuals."},
	"agreeableness": {"display_name": "Agreeableness", "category": "temperament", "description": "Tendency to cooperate, accommodate others, and avoid unnecessary conflict."},
	"assertiveness": {"display_name": "Assertiveness", "category": "temperament", "description": "Tendency to initiate interaction, express preferences, and press for decisions."},
	"aggressiveness": {"display_name": "Aggressiveness", "category": "temperament", "description": "Tendency toward hostile, confrontational, or forceful responses."},
	"risk_tolerance": {"display_name": "Risk Tolerance", "category": "temperament", "description": "Willingness to accept uncertainty or possible harm when choosing an action."},
	"patience": {"display_name": "Patience", "category": "temperament", "description": "Ability to tolerate waiting, delay, and slow progress."},
	"persistence": {"display_name": "Persistence", "category": "temperament", "description": "Tendency to continue working toward a goal despite difficulty or setbacks."},
	"generosity": {"display_name": "Generosity", "category": "temperament", "description": "Willingness to give, share, or use personal resources to benefit others."},
	"selfishness": {"display_name": "Selfishness", "category": "temperament", "description": "Tendency to prioritize personal interests and needs over those of others."}
}

static func get_trait_ids(category: String = "") -> Array:
	if category.is_empty():
		return DEFINITIONS.keys()
	return CATEGORIES.get(category, []).duplicate()


static func has_trait(trait_id: String) -> bool:
	return DEFINITIONS.has(trait_id)
