extends Node
## Primitive shared conceptual language.
## This is a small semantic layer, not
## free-form dialogue, grammar, or a replacement for practical knowledge.
const SocialDevelopmentScript = preload("res://scripts/characters/social_development.gd")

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
const ITEM_TRANSFER_RANGE := 1.5
const ITEM_TRANSFER_COOLDOWN := 15.0
const CRAFTABLE_ITEM_IDS: Array[String] = [
	"torch", "woven_basket", "rope", "stone_hammer", "stone_knife",
	"stone_axe", "stone_spear", "sleeping_pad"
]

var meeple: Node3D
var character_profile: CharacterProfile
var scan_clock := 0.0
var pair_cooldowns: Dictionary = {}
var item_transfer_cooldowns: Dictionary = {}


static func get_shared_vocabulary() -> Dictionary:
	return SHARED_VOCABULARY.duplicate(true)


static func understands(profile: CharacterProfile, concept_id: String) -> bool:
	return profile != null and profile.language_concepts.has(concept_id)


func setup(meeple_node: Node3D, profile: CharacterProfile) -> void:
	meeple = meeple_node
	character_profile = profile
	if character_profile != null and character_profile.language_concepts.is_empty():
		character_profile.language_concepts = get_shared_vocabulary()


func _process(delta: float) -> void:
	for pair_id in item_transfer_cooldowns.keys():
		item_transfer_cooldowns[pair_id] = maxf(0.0, float(item_transfer_cooldowns[pair_id]) - delta)
	scan_clock -= delta
	if scan_clock > 0.0:
		return
	scan_clock = _get_scan_interval()
	_try_nearby_communication()


func _get_scan_interval() -> float:
	if character_profile == null:
		return SCAN_INTERVAL
	var sociability := clampf(float(character_profile.innate_traits.get("sociability", 50.0)) / 100.0, 0.0, 1.0)
	return lerpf(5.0, 1.5, sociability)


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
		if meeple.global_position.distance_to(other.global_position) <= ITEM_TRANSFER_RANGE and float(item_transfer_cooldowns.get(pair_id, 0.0)) <= 0.0:
			if _try_transfer_craftable_item(other, other_profile):
				item_transfer_cooldowns[pair_id] = ITEM_TRANSFER_COOLDOWN
		if float(pair_cooldowns.get(pair_id, 0.0)) > 0.0:
			pair_cooldowns[pair_id] = maxf(0.0, float(pair_cooldowns[pair_id]) - _get_scan_interval())
			continue
		var concept_id := _select_concept_to_share()
		communicate_concept(concept_id, other_profile)
		pair_cooldowns[pair_id] = PAIR_COOLDOWN


func _select_concept_to_share() -> String:
	if meeple == null:
		return "social.greeting"
	var state := meeple.get("character_state") as CharacterState
	if state != null:
		if state.thirst >= 70.0:
			return "need.thirst"
		if state.hunger >= 70.0:
			return "need.hunger"
		if state.fatigue >= 75.0:
			return "need.fatigue"
		if not state.injuries.is_empty():
			return "need.injury"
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
	if character_profile != null and not character_profile.knowledge.is_empty():
		return "knowledge.discovery"
	if character_profile != null and not character_profile.known_recipes.is_empty():
		return "knowledge.crafting"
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
	SocialDevelopmentScript.record_communication(character_profile, recipient_profile, concept_id)
	SocialDevelopmentScript.record_communication(recipient_profile, character_profile, concept_id)
	var community_manager: Node = meeple.get_parent().get_node_or_null("CommunityManager") if meeple.get_parent() != null else null
	if community_manager != null:
		community_manager.call("record_communication_contribution", character_profile, recipient_profile, concept_id)
	return true



## Passes one surplus craftable item to a nearby Meeple who does not own
## one yet. The giver keeps at least one copy; reserved or equipped items
## remain with their owner. Physical proximity is checked by the caller.
func transfer_craftable_item_to(recipient_profile: CharacterProfile, item_id: String) -> bool:
	if character_profile == null or recipient_profile == null or recipient_profile == character_profile:
		return false
	if not CRAFTABLE_ITEM_IDS.has(item_id):
		return false
	if int(character_profile.inventory.get(item_id, 0)) <= 1:
		return false
	if int(recipient_profile.inventory.get(item_id, 0)) > 0:
		return false
	if character_profile.is_inventory_item_reserved(item_id) or character_profile.is_item_equipped(item_id):
		return false
	if not recipient_profile.can_add_inventory_item(item_id):
		return false
	if recipient_profile.add_inventory_items(item_id, 1) != 1:
		return false
	var remaining := int(character_profile.inventory.get(item_id, 0)) - 1
	if remaining > 0:
		character_profile.inventory[item_id] = remaining
	else:
		character_profile.inventory.erase(item_id)
	if character_profile.inventory_item_metadata.has(item_id):
		recipient_profile.inventory_item_metadata[item_id] = character_profile.inventory_item_metadata[item_id].duplicate(true)
	if recipient_profile.last_crafted_item_id.is_empty():
		recipient_profile.last_crafted_item_id = item_id
	var giver_handheld: Node = meeple.get("handheld_item_controller") as Node if meeple != null else null
	if giver_handheld != null and giver_handheld.has_method("sync_inventory"):
		giver_handheld.call("sync_inventory", true)
	var recipient_meeple: Node3D = _find_meeple_for_profile(recipient_profile)
	if recipient_meeple != null:
		var recipient_handheld: Node = recipient_meeple.get("handheld_item_controller") as Node
		if recipient_handheld != null and recipient_handheld.has_method("sync_inventory"):
			recipient_handheld.call("sync_inventory", true)
		if recipient_meeple.has_method("_record_activity"):
			recipient_meeple.call("_record_activity", "Received " + item_id.replace("_", " "))
	if meeple != null and meeple.has_method("_record_activity"):
		meeple.call("_record_activity", "Shared " + item_id.replace("_", " "))
	return true


func _try_transfer_craftable_item(other: Node3D, recipient_profile: CharacterProfile) -> bool:
	if other == null or recipient_profile == null:
		return false
	for item_id in CRAFTABLE_ITEM_IDS:
		if transfer_craftable_item_to(recipient_profile, item_id):
			return true
	return false


func _find_meeple_for_profile(target_profile: CharacterProfile) -> Node3D:
	if meeple == null or not meeple.is_inside_tree():
		return null
	for candidate in meeple.get_tree().get_nodes_in_group("meeple"):
		if candidate is Node3D and is_instance_valid(candidate) and candidate.get("character_profile") == target_profile:
			return candidate as Node3D
	return null
