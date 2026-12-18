class_name HumanAnatomy
extends RefCounted

## Shared basic external anatomy for all current Society Sim individuals.
## Joints are connections between parts, not independently tracked body parts.

const BODY_PART_IDS := [
	"head",
	"neck",
	"chest",
	"abdomen",
	"pelvis",
	"back",
	"left_upper_arm",
	"left_forearm",
	"left_hand",
	"right_upper_arm",
	"right_forearm",
	"right_hand",
	"left_thigh",
	"left_lower_leg",
	"left_foot",
	"right_thigh",
	"right_lower_leg",
	"right_foot"
]

const BODY_PART_LABELS := {
	"head": "Head", "neck": "Neck", "chest": "Chest",
	"abdomen": "Abdomen", "pelvis": "Pelvis", "back": "Back",
	"left_upper_arm": "Left Upper Arm", "left_forearm": "Left Forearm", "left_hand": "Left Hand",
	"right_upper_arm": "Right Upper Arm", "right_forearm": "Right Forearm", "right_hand": "Right Hand",
	"left_thigh": "Left Thigh", "left_lower_leg": "Left Lower Leg", "left_foot": "Left Foot",
	"right_thigh": "Right Thigh", "right_lower_leg": "Right Lower Leg", "right_foot": "Right Foot"
}


static func has_body_part(part_id: String) -> bool:
	return BODY_PART_IDS.has(part_id)


static func get_body_part_label(part_id: String) -> String:
	return str(BODY_PART_LABELS.get(part_id, ""))
