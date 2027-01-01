extends SceneTree

const Language = preload("res://scripts/characters/meeple_language_controller.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var vocabulary := Language.get_shared_vocabulary()
	_check(vocabulary.size() >= 20, "shared vocabulary covers the basic communication categories", failures)
	for concept_id in ["need.hunger", "intent.craft", "request.help", "info.danger", "social.greeting", "knowledge.discovery"]:
		_check(vocabulary.has(concept_id), "vocabulary includes %s" % concept_id, failures)

	var sender := CharacterProfile.new()
	sender.character_id = "sender"
	var recipient := CharacterProfile.new()
	recipient.character_id = "recipient"
	var meeple_node := Node3D.new()
	var controller := Language.new()
	controller.setup(meeple_node, sender)
	recipient.language_concepts = Language.get_shared_vocabulary()
	_check(Language.understands(sender, "request.help"), "new Meeples receive the shared vocabulary", failures)
	_check(controller.communicate_concept("request.help", recipient), "shared concepts can be communicated", failures)
	_check(int(sender.relationships.get("recipient", {}).get("communication_count", 0)) == 1, "sender relationship records communication", failures)
	_check(int(recipient.relationships.get("sender", {}).get("communication_count", 0)) == 1, "recipient relationship records communication", failures)
	_check(not controller.communicate_concept("unknown.concept", recipient), "unknown concepts are not communicated", failures)
	controller.free()
	meeple_node.free()

	if failures.is_empty():
		print("MEEPLE LANGUAGE TEST PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(1 if not failures.is_empty() else 0)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)

