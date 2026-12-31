class_name CharacterExperience
extends Resource

## A record of an individual's experience.
## This stores what happened; learning and progression rules are handled elsewhere.

enum OutcomeType {
	NOT_ASSESSED,
	SUCCESSFUL,
	PARTIAL,
	FAILED,
	INCONCLUSIVE
}

@export var experience_id: String = ""
@export var activity_description: String = ""

## Open-ended context labels; these are not a fixed skill or occupation list.
@export var context_tags: Array[String] = []

## Explicit activity-interest categories; falls back to context_tags when empty.
@export var interest_tags: Array[String] = []

@export var actions_taken: Array[String] = []
@export var outcome_type: OutcomeType = OutcomeType.NOT_ASSESSED
## Optional freeform explanation of the result.
@export_multiline var outcome: String = ""

@export var tools_used: Array[String] = []
@export var materials_used: Array[String] = []
@export var participants: Array[String] = []
@export var observations: Array[String] = []

## Optional, open-ended snapshot of relevant circumstances at the time.
@export var conditions: Dictionary = {}

## Unix timestamp assigned when the profile accepts this record.
@export var recorded_at_unix: int = 0
