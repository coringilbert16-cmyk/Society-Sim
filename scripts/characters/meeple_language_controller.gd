extends Node
## Primitive shared conceptual language. This is a small semantic layer, not
## free-form dialogue, grammar, or a replacement for practical knowledge.

const SHARED_VOCABULARY := {
	"need.hunger": "Need: hunger",
	"need.thirst": "Need: thirst",
	"need.fatigue": "Need: fatigue",
	"need.injury": "Need: injury",
	"intent.gather": "Intention: gather",
	"intent.craft": "Intention: craft",
	"intent.build": "Intention: build",
	"intent.explore": "Intention: explore",
	"intent.rest": "Intention: rest",
	"request.help": "Request: help",
	"request.follow": "Request: follow",
	"request.share": "Request: share",
	"request.approach": "Request: come closer",
	"info.food_nearby": "Information: food nearby",
	"info.danger": "Information: danger",
	"info.resource": "Information: resource location",
	"info.resource_depleted": "Information: resource depleted",
	"social.greeting": "Social: greeting",
	"social.thanks": "Social: gratitude",
	"social.disagreement": "Social: disagreement",
	"social.affection": "Social: affection",
	"knowledge.discovery": "Knowledge: discovery",
	"knowledge.crafting": "Knowledge: crafting"
}

const COMMUNICATION_RANGE := 8.0
const SCAN_INTERVAL := 2.5
const PAIR_COOLDOWN := 12.0

var meeple: Node3D
var character_profile: CharacterProfile
var scan_clock := 0.0
var pair_cooldowns: Dictionary = {}


static func get_shared_vocabulary() -> Dictionary:
	return SHARED_VOCABULARY.duplicate(true)


static func understands(profile: CharacterProfile, concept_id: String) -> bool:
	return profile != null and bool(profile.language_concepts.get(concept_id, false))


func setup(meeple_node: Node3D, profile: CharacterProfile) -> void:
	meeple = meeple_node
	character_profile = profile
	if character_profile != null and character_profile.language_concepts.is_empty():
		character_profile.language_concepts = get_shared_vocabulary()


func _process(delta: float) -> void:
	scan_clock -= delta
	if scan_clock > 0.0:
		return
	scan_clock = SCAN_INTERVAL
	_try_nearby_communication()


func _try_nearby_communication() -> void:
	if meeple == null or character_profile == null or not meeple.is_inside_tree():
		return
	var tree := meeple.get_tree()
	if tree == null:
		return
	for candidate in tree.get_nodes_in_group("meeple"):
		if candidate == meeple or not candidate is Node3D or not is_instance_valid(candidate):
			continue
		var other := candidate as Node3D
		if meeple.global_position.distance_to(other.global_position) > COMMUNICATION_RANGE:
			continue
		var other_profile := other.get("character_profile") as CharacterProfile
		if other_profile == null:
			continue
		var pair_id := other_profile.character_id
		if float(pair_cooldowns.get(pair_id, 0.0)) > 0.0:
			pair_cooldowns[pair_id] = maxf(0.0, float(pair_cooldowns[pair_id]) - SCAN_INTERVAL)
			continue
		var concept_id := _select_concept_to_share()
		communicate_concept(concept_id, other_profile)
		pair_cooldowns[pair_id] = PAIR_COOLDOWN


func _select_concept_to_share() -> String:
	if meeple == null:
		return "social.greeting"
	var activity := str(meeple.get("current_activity")).to_lower()
	if activity.contains("craft"):
		return "intent.craft"
	if activity.contains("gather") or activity.contains("harvest"):
		return "intent.gather"
	if activity.contains("build") or activity.contains("construct"):
		return "intent.build"
	if activity.contains("explor"):
		return "intent.explore"
	if activity.contains("rest") or activity.contains("sleep") or activity.contains("warm"):
		return "intent.rest"
	return "social.greeting"


## Delivers one understood concept and strengthens the pair's communication
## familiarity. It does not transfer skills, recipes, or factual knowledge.
func communicate_concept(concept_id: String, recipient_profile: CharacterProfile) -> bool:
	if not understands(character_profile, concept_id):
		return false
	if not understands(recipient_profile, concept_id):
		return false
	if recipient_profile == character_profile:
		return false
	_record_communication(character_profile, recipient_profile, concept_id)
	_record_communication(recipient_profile, character_profile, concept_id)
	return true


func _record_communication(profile: CharacterProfile, other: CharacterProfile, concept_id: String) -> void:
	var relationship: Dictionary = profile.relationships.get(other.character_id, {})
	relationship["communication_count"] = int(relationship.get("communication_count", 0)) + 1
	relationship["last_communicated_concept"] = concept_id
	relationship["last_communication_unix"] = int(Time.get_unix_time_from_system())
	profile.relationships[other.character_id] = relationship
