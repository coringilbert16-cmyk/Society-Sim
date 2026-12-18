class_name DevelopedAbility
extends Resource

## A capability acquired by one individual through experience.
## Abilities are created dynamically; there is no required master skill catalog.

@export var ability_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""

## Contexts in which this capability has been demonstrated or learned.
@export var context_tags: Array[String] = []

## Experience record IDs that support this capability.
@export var supporting_experience_ids: Array[String] = []

## Other capabilities that may contribute to or relate to this one.
@export var related_ability_ids: Array[String] = []
