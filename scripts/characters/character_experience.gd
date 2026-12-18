class_name CharacterExperience
extends Resource

## A record of an individual's experience.
## This stores what happened; learning and progression rules are handled elsewhere.

@export var experience_id: String = ""
@export var activity_description: String = ""

## Open-ended context labels; these are not a fixed skill or occupation list.
@export var context_tags: Array[String] = []

@export var actions_taken: Array[String] = []
@export var outcome: String = ""

@export var tools_used: Array[String] = []
@export var materials_used: Array[String] = []
@export var participants: Array[String] = []
@export var observations: Array[String] = []
