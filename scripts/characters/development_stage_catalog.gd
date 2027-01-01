extends RefCounted

## Declarative development-stage definitions. New stages can be added here
## without changing CommunityManager or the individual Meeple systems.

const STAGES := {
	"establish_settlement": {
		"title": "Establish a settlement",
		"requirements": [
			{
				"id": "establish_fire",
				"title": "Establish a dependable communal fire",
				"evaluator": "lit_fire_count",
				"target": 1
			},
			{
				"id": "provide_shelter_for_every_member",
				"title": "Provide one suitable shelter for every community member",
				"evaluator": "shelter_count",
				"target": "population"
			},
			{
				"id": "establish_water_source",
				"title": "Establish reliable access to an environmental water source",
				"evaluator": "usable_water_source_count",
				"target": 1
			}
		]
	}
}


static func get_stage(stage_id: String) -> Dictionary:
	var definition: Dictionary = STAGES.get(stage_id, {})
	return definition.duplicate(true)


static func get_stage_ids() -> PackedStringArray:
	var result := PackedStringArray()
	for stage_id in STAGES:
		result.append(str(stage_id))
	return result

