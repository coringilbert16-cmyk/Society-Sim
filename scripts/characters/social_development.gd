class_name SocialDevelopment
extends RefCounted

## Relationship state is personal and directional. Communication creates
## familiarity; positive/helpful concepts build affinity and trust gradually.

const POSITIVE_CONCEPTS := [
	"social.greeting", "social.thanks", "social.affection",
	"request.help", "request.share", "knowledge.discovery", "knowledge.crafting"
]
const NEGATIVE_CONCEPTS := ["social.disagreement"]


static func record_communication(profile: CharacterProfile, other: CharacterProfile, concept_id: String, now_unix: int = 0) -> void:
	if profile == null or other == null or profile == other:
		return
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var relationship: Dictionary = profile.relationships.get(other.character_id, {}).duplicate(true)
	var count := int(relationship.get("communication_count", 0)) + 1
	var affinity := float(relationship.get("affinity", 0.0))
	var trust := float(relationship.get("trust", 0.0))
	if POSITIVE_CONCEPTS.has(concept_id):
		affinity += 1.0 if concept_id in ["request.help", "request.share", "social.affection"] else 0.35
		trust += 0.5 if concept_id in ["request.help", "request.share", "knowledge.discovery", "knowledge.crafting"] else 0.15
	elif NEGATIVE_CONCEPTS.has(concept_id):
		affinity -= 0.6
		trust -= 0.3
	relationship["communication_count"] = count
	relationship["familiarity"] = clampf(float(relationship.get("familiarity", 0.0)) + 0.75, 0.0, 100.0)
	relationship["affinity"] = clampf(affinity, -100.0, 100.0)
	relationship["trust"] = clampf(trust, -100.0, 100.0)
	relationship["last_communicated_concept"] = concept_id
	relationship["last_communication_unix"] = now
	relationship["relationship_stage"] = _relationship_stage(float(relationship["familiarity"]), float(relationship["affinity"]))
	profile.relationships[other.character_id] = relationship


static func get_relationship_score(profile: CharacterProfile, other_id: String) -> float:
	if profile == null:
		return 0.0
	var relationship: Dictionary = profile.relationships.get(other_id, {})
	var familiarity := float(relationship.get("familiarity", 0.0))
	var affinity := float(relationship.get("affinity", 0.0))
	var trust := float(relationship.get("trust", 0.0))
	return clampf(familiarity * 0.5 + maxf(0.0, affinity) * 0.25 + maxf(0.0, trust) * 0.25, 0.0, 100.0)


static func _relationship_stage(familiarity: float, affinity: float) -> String:
	if familiarity >= 65.0 and affinity >= 15.0:
		return "friend"
	if familiarity >= 20.0:
		return "acquaintance"
	return "stranger"

