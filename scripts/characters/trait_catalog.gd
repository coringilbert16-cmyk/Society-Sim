class_name TraitCatalog
extends RefCounted

## Approved innate trait definitions for Society Sim.
## Trait values use a normalized 0-100 scale. 50 is a neutral reference,
## not a claim that every population trait should average exactly 50.

const MIN_VALUE := 0.0
const MAX_VALUE := 100.0
const NEUTRAL_VALUE := 50.0

const CATEGORIES := {
	"physical": ["strength", "endurance", "agility", "constitution", "sight", "hearing", "smell"],
	"cognitive": ["reasoning", "learning", "memory", "planning", "perception", "creativity"],
	"temperament": ["sociability", "agreeableness", "assertiveness", "aggressiveness", "risk_tolerance", "patience", "persistence", "generosity", "selfishness"]
}

const DEFINITIONS := {
	"strength": {"display_name": "Strength", "category": "physical", "description": "Physical force and the ability to move, lift, or carry heavy loads."},
	"endurance": {"display_name": "Endurance", "category": "physical", "description": "Ability to sustain physical activity and resist fatigue."},
	"agility": {"display_name": "Agility", "category": "physical", "description": "Coordination, balance, and ability to move quickly or maneuver."},
	"constitution": {"display_name": "Constitution", "category": "physical", "description": "Baseline resilience to illness and injury, and capacity to recover."},
	"sight": {"display_name": "Sight", "category": "physical", "description": "Ability to visually detect details and objects at a distance."},
	"hearing": {"display_name": "Hearing", "category": "physical", "description": "Ability to detect sounds, including faint sounds and their direction."},
	"smell": {"display_name": "Smell", "category": "physical", "description": "Ability to detect and distinguish scents in the environment."},
	"reasoning": {"display_name": "Reasoning", "category": "cognitive", "description": "Ability to understand situations, connect information, and solve problems."},
	"learning": {"display_name": "Learning", "category": "cognitive", "description": "Ability to acquire skills and adapt based on experience."},
	"memory": {"display_name": "Memory", "category": "cognitive", "description": "Ability to retain and recall information and past experiences."},
	"planning": {"display_name": "Planning", "category": "cognitive", "description": "Ability to anticipate future needs and organize actions toward goals."},
	"perception": {"display_name": "Perception", "category": "cognitive", "description": "Ability to interpret and make sense of information detected by the senses."},
	"creativity": {"display_name": "Creativity", "category": "cognitive", "description": "Ability to form novel ideas and find unfamiliar approaches to problems."},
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

static func clamp_value(value: float) -> float:
	return clampf(value, MIN_VALUE, MAX_VALUE)
