class_name CraftingWorldObject
extends Node3D

## Persistent, data-backed world-object projection. Visual behavior is supplied by
## the relevant feature later; this node establishes identity and state ownership.

var output_id: String = ""
var configuration: Dictionary = {}


func setup_from_record(record: Dictionary) -> void:
	var object_id := str(record.get("id", ""))
	output_id = str(record.get("output_id", ""))
	var stored_configuration: Variant = record.get("configuration", {})
	configuration = stored_configuration.duplicate(true) if stored_configuration is Dictionary else {}
	name = object_id
	position = record.get("position", Vector3.ZERO)
	set_meta("object_type_id", output_id)
	set_meta("discovery_instance_id", object_id)
	set_meta("crafting_output_id", output_id)
	set_meta("crafting_output_configuration", configuration.duplicate(true))
	set_meta("observation_data", {
		"visible_form": "A constructed " + output_id.replace("_", " "),
		"visual_hints": ["constructed", output_id]
	})
	add_to_group("perceivable")
	add_to_group("crafting_world_object")
