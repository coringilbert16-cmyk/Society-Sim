extends Node

## Stage 1 deliberately limits autonomous interactions to verified, useful
## actions. Object observation is safe; physical experiments are not goals.
## Eating, breaking, and gathering are selected by goal-specific controllers.


var meeple: Node3D
var vision: Node3D
var world: Node3D
var character_state: CharacterState
var character_profile: CharacterProfile
var last_processed_vision_scan: int = -1


func setup(meeple_node: Node3D, vision_node: Node3D, world_node: Node3D,
		profile: CharacterProfile, state: CharacterState) -> void:
	meeple = meeple_node
	vision = vision_node
	world = world_node
	character_profile = profile
	character_state = state


func update(_delta: float) -> void:
	_record_visible_discoveries()


func _record_visible_discoveries() -> void:
	if vision == null or character_profile == null or world == null:
		return
	var current_scan := int(vision.call("get_scan_count"))
	if current_scan == last_processed_vision_scan:
		return
	last_processed_vision_scan = current_scan
	var registry := world.get("world_knowledge") as Node
	if registry == null:
		return

	var visible_objects: Array[Node3D] = vision.call("get_visible_objects")
	for object in visible_objects:
		if is_instance_valid(object) and not object.is_queued_for_deletion():
			registry.observe_object(character_profile, object)
