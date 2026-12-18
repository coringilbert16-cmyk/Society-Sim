class_name CharacterProfile
extends Resource

## Persistent characteristics and accumulated experience for one individual.
## Temporary needs, emotions, fatigue, and injuries belong in CharacterState.

@export var character_id: String = ""
@export var display_name: String = ""

## Stable, innate characteristics. Keys are TraitCatalog trait IDs;
## values use the 0-100 scale defined by TraitCatalog.
@export var innate_traits: Dictionary = {}

## Acquired capabilities, kept separate from innate traits.
## Values and progression rules will be defined with the skill system.
@export var developed_skills: Dictionary = {}

## Information the individual has learned about the world.
@export var knowledge: Dictionary = {}

## Recorded experiences. Memory selection, decay, and retrieval are future systems.
@export var memories: Array[Dictionary] = []

## Relationship records keyed by another character's ID.
@export var relationships: Dictionary = {}
