extends Node

## World-owned, lightweight community formation and collective objective ledger.
## Groups are proximity-based; attachment and contributions are stored on each
## CharacterProfile so they can be included in profile persistence.

const COMMUNITY_RANGE := 14.0
const UPDATE_INTERVAL := 5.0
const ATTACHMENT_GAIN_PER_UPDATE := 0.5
const MINIMUM_COMMUNITY_SIZE := 2
const GOAL_BONDING := "strengthen_community_bonds"
const GOAL_SHARED_KNOWLEDGE := "exchange_shared_knowledge"

var world: Node3D
var update_clock := 0.0
var communities: Dictionary = {}


func configure(world_node: Node3D) -> void:
	world = world_node


func update(delta: float) -> void:
	update_clock -= delta
	if update_clock > 0.0:
		return
	update_clock = UPDATE_INTERVAL
	_reconcile_communities()


func _reconcile_communities() -> void:
	if world == null or not world.is_inside_tree():
		return
	var meeples: Array[Node3D] = []
	for candidate in world.get_tree().get_nodes_in_group("meeple"):
		if candidate is Node3D and is_instance_valid(candidate):
			meeples.append(candidate as Node3D)
	var unvisited: Dictionary = {}
	for index in range(meeples.size()):
		unvisited[index] = true
	var next_communities: Dictionary = {}
	while not unvisited.is_empty():
		var first_index := int(unvisited.keys()[0])
		unvisited.erase(first_index)
		var cluster: Array[Node3D] = [meeples[first_index]]
		var frontier: Array[int] = [first_index]
		while not frontier.is_empty():
			var current_index: int = frontier.pop_front()
			for other_index in unvisited.keys():
				var candidate_index := int(other_index)
				if meeples[current_index].global_position.distance_to(meeples[candidate_index].global_position) <= COMMUNITY_RANGE:
					unvisited.erase(candidate_index)
					cluster.append(meeples[candidate_index])
					frontier.append(candidate_index)
		if cluster.size() < MINIMUM_COMMUNITY_SIZE:
			var singleton_profile := cluster[0].get("character_profile") as CharacterProfile
			if singleton_profile != null:
				singleton_profile.community_id = ""
				singleton_profile.community_goals.clear()
			continue
		var member_ids := PackedStringArray()
		for member in cluster:
			var member_profile := member.get("character_profile") as CharacterProfile
			if member_profile != null:
				member_ids.append(member_profile.character_id)
		member_ids.sort()
		var community_id := "community_" + member_ids[0]
		var record: Dictionary = communities.get(community_id, {})
		if record.is_empty():
			record = _create_community_record(community_id, member_ids)
			# Rehydrate collective progress from any member profile that persisted it.
			for member in cluster:
				var saved_profile := member.get("character_profile") as CharacterProfile
				if saved_profile != null and saved_profile.community_id == community_id and not saved_profile.community_goals.is_empty():
					record["collective_goals"] = _copy_goals(saved_profile.community_goals)
					break
		record["member_ids"] = Array(member_ids)
		record["last_updated_unix"] = int(Time.get_unix_time_from_system())
		_update_collective_goals(record, member_ids)
		next_communities[community_id] = record
		for member in cluster:
			var member_profile := member.get("character_profile") as CharacterProfile
			if member_profile == null:
				continue
			member_profile.community_id = community_id
			var attachment := float(member_profile.community_attachment.get(community_id, 0.0))
			member_profile.community_attachment[community_id] = clampf(attachment + ATTACHMENT_GAIN_PER_UPDATE, 0.0, 100.0)
			member_profile.community_goals = _copy_goals(record.get("collective_goals", []))
	communities = next_communities


func _create_community_record(community_id: String, member_ids: PackedStringArray) -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	return {
		"id": community_id,
		"member_ids": Array(member_ids),
		"formed_at_unix": now,
		"last_updated_unix": now,
		"collective_goals": [
			{
				"id": community_id + ":" + GOAL_BONDING,
				"type": "social",
				"category": "community",
				"title": "Strengthen community bonds",
				"status": "active",
				"progress": 0.0,
				"target_progress": 100.0,
				"minimum_contributors": 2,
				"contributions": {},
				"created_at_unix": now
			},
			{
				"id": community_id + ":" + GOAL_SHARED_KNOWLEDGE,
				"type": "development",
				"category": "community",
				"title": "Exchange useful discoveries",
				"status": "active",
				"progress": 0.0,
				"target_progress": 100.0,
				"minimum_contributors": 2,
				"contributions": {},
				"created_at_unix": now
			}
		]
	}


func _update_collective_goals(record: Dictionary, member_ids: PackedStringArray) -> void:
	var goals: Array = record.get("collective_goals", [])
	for goal_variant in goals:
		var goal: Dictionary = goal_variant
		goal["member_count"] = member_ids.size()
	record["collective_goals"] = goals


func record_communication_contribution(sender: CharacterProfile, recipient: CharacterProfile, concept_id: String) -> void:
	if sender == null or recipient == null:
		return
	if sender.community_id.is_empty() or sender.community_id != recipient.community_id:
		return
	var community: Dictionary = communities.get(sender.community_id, {})
	if community.is_empty():
		return
	var goal_id := GOAL_SHARED_KNOWLEDGE if concept_id.begins_with("knowledge.") or concept_id.begins_with("info.") else GOAL_BONDING
	record_contribution(sender, goal_id, 1.0)
	record_contribution(recipient, goal_id, 1.0)


func record_contribution(profile: CharacterProfile, goal_type: String, amount: float) -> bool:
	if profile == null or profile.community_id.is_empty() or amount <= 0.0:
		return false
	var community: Dictionary = communities.get(profile.community_id, {})
	if community.is_empty():
		return false
	var goal_id := goal_type
	if not goal_type.begins_with(profile.community_id + ":"):
		goal_id = profile.community_id + ":" + goal_type
	var goals: Array = community.get("collective_goals", [])
	for index in range(goals.size()):
		var goal: Dictionary = goals[index]
		if str(goal.get("id", "")) != goal_id or str(goal.get("status", "")) != "active":
			continue
		var contributions: Dictionary = goal.get("contributions", {})
		contributions[profile.character_id] = float(contributions.get(profile.character_id, 0.0)) + amount
		goal["contributions"] = contributions
		var total := 0.0
		for value in contributions.values():
			total += float(value)
		goal["progress"] = clampf(total, 0.0, 100.0)
		var enough_contributors := contributions.size() >= int(goal.get("minimum_contributors", 2))
		if enough_contributors and float(goal["progress"]) >= float(goal.get("target_progress", 100.0)):
			goal["status"] = "completed"
			goal["completed_at_unix"] = int(Time.get_unix_time_from_system())
		goals[index] = goal
		community["collective_goals"] = goals
		communities[profile.community_id] = community
		_sync_community_goals(profile.community_id)
		return true
	return false


func get_community_for_profile(profile: CharacterProfile) -> Dictionary:
	if profile == null or profile.community_id.is_empty():
		return {}
	var record: Dictionary = communities.get(profile.community_id, {})
	return record.duplicate(true)


func get_diagnostics() -> Dictionary:
	var member_count := 0
	var active_goal_count := 0
	for record_variant in communities.values():
		var record: Dictionary = record_variant
		member_count += (record.get("member_ids", []) as Array).size()
		for goal_variant in record.get("collective_goals", []):
			var goal: Dictionary = goal_variant
			if str(goal.get("status", "")) == "active":
				active_goal_count += 1
	return {
		"community_count": communities.size(),
		"member_count": member_count,
		"active_collective_goals": active_goal_count
	}


func _sync_community_goals(community_id: String) -> void:
	var record: Dictionary = communities.get(community_id, {})
	var goals := _copy_goals(record.get("collective_goals", []))
	if world == null or not world.is_inside_tree():
		return
	for candidate in world.get_tree().get_nodes_in_group("meeple"):
		if not is_instance_valid(candidate):
			continue
		var profile := candidate.get("character_profile") as CharacterProfile
		if profile != null and profile.community_id == community_id:
			profile.community_goals = goals.duplicate(true)


func _copy_goals(source: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in source:
		if item is Dictionary:
			result.append((item as Dictionary).duplicate(true))
	return result

