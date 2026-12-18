class_name CharacterProfile
extends Resource

## Persistent characteristics and accumulated experience for one individual.
## Temporary needs, emotions, fatigue, and injuries belong in CharacterState.

@export var character_id: String = ""
@export var display_name: String = ""

## Stable, innate characteristics. Keys are TraitCatalog trait IDs.
## The numeric scale and population distributions have not been selected.
@export var innate_traits: Dictionary = {}

## Acquired capabilities. Ability records are created dynamically; there is
## no required global catalog of skills or occupations.
@export var developed_abilities: Array[DevelopedAbility] = []

## Contextual records of what this individual has attempted and experienced.
@export var experience_records: Array[CharacterExperience] = []

## Information the individual has learned about the world.
## Knowledge is distinct from practical ability.
@export var knowledge: Dictionary = {}

## Personal memories are distinct from raw experience records.
@export var memories: Array[Dictionary] = []

## Relationship records keyed by another character's ID.
@export var relationships: Dictionary = {}
