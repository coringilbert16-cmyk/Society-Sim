class_name CraftingJob
extends Resource

## Runtime state for one data-defined crafting attempt.

const ALLOWED_TRANSITIONS := {
	"proposed": ["waiting_for_resources", "waiting_for_participants", "ready", "cancelled", "failed"],
	"waiting_for_resources": ["waiting_for_participants", "ready", "cancelled", "failed"],
	"waiting_for_participants": ["waiting_for_resources", "ready", "cancelled", "failed"],
	"ready": ["in_progress", "cancelled", "failed"],
	"in_progress": ["interrupted", "waiting_for_participants", "completed", "cancelled", "failed"],
	"interrupted": ["ready", "waiting_for_participants", "cancelled", "failed"],
	"completed": [],
	"cancelled": [],
	"failed": []
}

@export var job_id: String = ""
@export var recipe_id: String = ""
@export var profile_id: String = ""
@export var method_id: String = ""
@export var participation_mode: String = "either"
@export var state: String = "proposed"
@export var progress_seconds: float = 0.0
@export var required_duration_seconds: float = 0.0
@export var reserved_materials: Dictionary = {}
@export var reserved_materials_by_participant: Dictionary = {}
@export var consumed_materials_by_participant: Dictionary = {}
@export var resources_reserved: bool = false
@export var consumed_materials: Dictionary = {}
@export var participant_ids: Array[String] = []
@export var participant_states: Dictionary = {}
@export var contributions: Dictionary = {}
@export var output_definition: CraftingOutputDefinition
@export var output_context: Dictionary = {}
@export var output_result: Dictionary = {}
@export var failure_reason: String = ""
@export var created_at_unix: int = 0
@export var updated_at_unix: int = 0
@export var history: Array[Dictionary] = []


func can_transition_to(next_state: String) -> bool:
	return ALLOWED_TRANSITIONS.get(state, []).has(next_state)


func transition_to(next_state: String, reason: String = "") -> bool:
	if not can_transition_to(next_state):
		return false
	state = next_state
	updated_at_unix = int(Time.get_unix_time_from_system())
	if next_state == "failed":
		failure_reason = reason
	history.append({
		"state": state,
		"reason": reason,
		"recorded_at_unix": updated_at_unix
	})
	return true


func record_contribution(individual_id: String, work_seconds: float) -> void:
	if individual_id.is_empty() or work_seconds <= 0.0:
		return
	contributions[individual_id] = float(contributions.get(individual_id, 0.0)) + work_seconds
	updated_at_unix = int(Time.get_unix_time_from_system())
