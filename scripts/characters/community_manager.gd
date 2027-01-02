extends Node

## World-owned community membership and the single authoritative ledger for collective goals.
const GoalRecordScript = preload("res://scripts/characters/goal_record.gd")
const CommunityCoordinatorScript = preload("res://scripts/characters/community_coordinator.gd")
## Every active Meeple belongs to the world's single default community.
## Collective goals use the shared GoalRecord schema; one custodian profile
## stores the canonical community-owned records for persistence.

const UPDATE_INTERVAL := 5.0
const ATTACHMENT_GAIN_PER_UPDATE := 0.5
const GOAL_BONDING := "strengthen_community_bonds"
const GOAL_SHARED_KNOWLEDGE := "exchange_shared_knowledge"

var world: Node3D
var update_clock := 0.0
var communities: Dictionary = {}
var coordinators: Dictionary = {}
var stage_timings_usec: Dictionary = {}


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

	var stage_started := Time.get_ticks_usec()
	var meeples: Array[Node3D] = []
	var member_ids := PackedStringArray()
	for candidate in world.get_tree().get_nodes_in_group("meeple"):
		if not is_instance_valid(candidate) or not candidate is Node3D:
			continue
		var member := candidate as Node3D
		var profile := member.get("character_profile") as CharacterProfile
		if profile == null or profile.character_id.is_empty():
			continue
		meeples.append(member)
		if not member_ids.has(profile.character_id):
			member_ids.append(profile.character_id)
	member_ids.sort()
	_record_stage_timing("membership_scan", stage_started)

	stage_started = Time.get_ticks_usec()
	# Retain a previously established community ID where possible. This keeps
	# existing saved affiliations stable while consolidating any old proximity
	# clusters into one world community.
	var community_id := _get_default_community_id(member_ids)
	if community_id.is_empty():
		return

	var record: Dictionary = communities.get(community_id, {})
	if record.is_empty():
		record = _create_community_record(community_id, member_ids)

	# Preserve canonical collective goals from any former proximity clusters.
	var combined_goals: Array = record.get("collective_goals", []).duplicate(true)
	for old_community_id in communities:
		if str(old_community_id) == community_id:
			continue
		var old_record: Dictionary = communities[old_community_id]
		for old_goal in old_record.get("collective_goals", []):
			if old_goal is Dictionary:
				combined_goals.append(old_goal.duplicate(true))
	record["collective_goals"] = combined_goals

	# Membership is global by default: distance never splits or excludes Meeples.
	for member in meeples:
		var profile := member.get("character_profile") as CharacterProfile
		if profile != null:
			profile.community_id = community_id

	record["member_ids"] = Array(member_ids)
	record["last_updated_unix"] = int(Time.get_unix_time_from_system())
	record["collective_goals"] = _collect_canonical_community_goals(record, meeples, community_id)
	_update_collective_goals(record, member_ids)
	_record_stage_timing("goal_reconciliation", stage_started)

	# Reuse an existing coordinator when consolidating old proximity groups.
	# Reconfiguration updates its owner ID without resetting its development stage.
	var coordinator: RefCounted = coordinators.get(community_id) as RefCounted
	if coordinator == null:
		var previous_ids: Array = coordinators.keys()
		previous_ids.sort()
		for previous_id in previous_ids:
			coordinator = coordinators.get(previous_id) as RefCounted
			if coordinator != null:
				break
	var configure_coordinator := coordinator == null
	if coordinator == null:
		coordinator = CommunityCoordinatorScript.new() as RefCounted
	elif str(coordinator.get("community_id")) != community_id:
		configure_coordinator = true
	if configure_coordinator:
		coordinator.call("configure", world, community_id)
	stage_started = Time.get_ticks_usec()
	coordinator.call("update", Array(member_ids))
	record["society_state"] = coordinator.call("get_state")
	_record_stage_timing("coordinator_update", stage_started)

	stage_started = Time.get_ticks_usec()
	for member in meeples:
		var profile := member.get("character_profile") as CharacterProfile
		if profile == null:
			continue
		var attachment := float(profile.community_attachment.get(community_id, 0.0))
		profile.community_attachment[community_id] = clampf(attachment + ATTACHMENT_GAIN_PER_UPDATE, 0.0, 100.0)
	_record_stage_timing("attachment_updates", stage_started)

	stage_started = Time.get_ticks_usec()
	_persist_community_goals(community_id, member_ids, record.get("collective_goals", []))
	_record_stage_timing("goal_persistence", stage_started)
	communities = {community_id: record}
	coordinators = {community_id: coordinator}


func _get_default_community_id(member_ids: PackedStringArray) -> String:
	# Keep the canonical ID stable across movement, membership changes, and
	# temporary population gaps. Prefer an existing record, then saved profile
	# affiliation, and only generate an ID for a genuinely new community.
	var existing_ids: Array = communities.keys()
	existing_ids.sort()
	if not existing_ids.is_empty():
		return str(existing_ids[0])

	var saved_ids := PackedStringArray()
	if world != null and world.is_inside_tree():
		for candidate in world.get_tree().get_nodes_in_group("meeple"):
			if not is_instance_valid(candidate):
				continue
			var profile := candidate.get("character_profile") as CharacterProfile
			if profile != null and not profile.community_id.is_empty() and not saved_ids.has(profile.community_id):
				saved_ids.append(profile.community_id)
	saved_ids.sort()
	if not saved_ids.is_empty():
		return saved_ids[0]

	if member_ids.is_empty():
		return ""
	return "community_" + str(member_ids[0])

func _create_community_record(community_id: String, member_ids: PackedStringArray) -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	return {
		"id": community_id,
		"member_ids": Array(member_ids),
		"formed_at_unix": now,
		"last_updated_unix": now,
		"collective_goals": _create_default_community_goals(community_id, now)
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
		var member_ids := PackedStringArray()
		for member_id in community.get("member_ids", []):
			member_ids.append(str(member_id))
		_persist_community_goals(profile.community_id, member_ids, goals)
		return true
	return false


func get_community_for_profile(profile: CharacterProfile) -> Dictionary:
	if profile == null or profile.community_id.is_empty():
		return {}
	var record: Dictionary = communities.get(profile.community_id, {})
	return record.duplicate(true)


func get_community_goals(profile: CharacterProfile) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if profile == null or profile.community_id.is_empty():
		return result
	var record: Dictionary = communities.get(profile.community_id, {})
	for goal in record.get("collective_goals", []):
		if goal is Dictionary:
			result.append((goal as Dictionary).duplicate(true))
	return result


## Returns the coordinator responsible for this profile's community.
func get_community_coordinator(profile: CharacterProfile) -> RefCounted:
	if profile == null or profile.community_id.is_empty():
		return null
	return coordinators.get(profile.community_id) as RefCounted


## Returns a copy of the latest Society Tracker and Stage 1 coordinator state.
func get_society_state(profile: CharacterProfile) -> Dictionary:
	var coordinator := get_community_coordinator(profile)
	if coordinator == null:
		return {}
	return coordinator.call("get_state")


func get_development_goals(profile: CharacterProfile) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var coordinator := get_community_coordinator(profile)
	if coordinator == null:
		return result
	return coordinator.call("get_goals")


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
	var tracker_timings: Dictionary = {}
	for coordinator_variant in coordinators.values():
		var coordinator := coordinator_variant as RefCounted
		if coordinator != null and coordinator.has_method("get_diagnostics"):
			var coordinator_diagnostics: Dictionary = coordinator.call("get_diagnostics")
			tracker_timings = coordinator_diagnostics.get("tracker_timings", {})
	return {
		"community_count": communities.size(),
		"member_count": member_count,
		"active_collective_goals": active_goal_count,
		"stage_timings_usec": stage_timings_usec.duplicate(true),
		"tracker_timings_usec": tracker_timings
	}


func _record_stage_timing(stage_id: String, started_usec: int) -> void:
	stage_timings_usec[stage_id] = Time.get_ticks_usec() - started_usec


func _collect_canonical_community_goals(record: Dictionary, members: Array[Node3D], community_id: String) -> Array[Dictionary]:
	var merged: Dictionary = {}
	for existing in record.get("collective_goals", []):
		if not existing is Dictionary:
			continue
		var normalized := GoalRecordScript.normalize_goal(
			existing, GoalRecordScript.OWNER_COMMUNITY, community_id, "community"
		)
		if not normalized.is_empty():
			_merge_canonical_goal(merged, normalized)
	for member in members:
		var member_profile := member.get("character_profile") as CharacterProfile
		if member_profile == null:
			continue
		member_profile.community_id = community_id
		member_profile.migrate_legacy_goals()
		for stored_goal in member_profile.unified_goals:
			if str(stored_goal.get("owner_type", "")) != GoalRecordScript.OWNER_COMMUNITY:
				continue
			if str(stored_goal.get("owner_id", "")) != community_id:
				continue
			var normalized := GoalRecordScript.normalize_goal(
				stored_goal, GoalRecordScript.OWNER_COMMUNITY, community_id, "community"
			)
			if not normalized.is_empty():
				_merge_canonical_goal(merged, normalized)
		for legacy_goal in member_profile.community_goals:
			var normalized := GoalRecordScript.normalize_goal(
				legacy_goal, GoalRecordScript.OWNER_COMMUNITY, community_id, "community"
			)
			if not normalized.is_empty():
				_merge_canonical_goal(merged, normalized)
	if merged.is_empty():
		for goal in _create_default_community_goals(community_id, int(Time.get_unix_time_from_system())):
			merged[GoalRecordScript.identity_key(goal)] = goal
	var result: Array[Dictionary] = []
	for goal in merged.values():
		result.append((goal as Dictionary).duplicate(true))
	return result


func _merge_canonical_goal(merged: Dictionary, incoming: Dictionary) -> void:
	var identity := GoalRecordScript.identity_key(incoming)
	if identity.is_empty():
		return
	if not merged.has(identity):
		merged[identity] = incoming.duplicate(true)
		return
	var existing: Dictionary = (merged[identity] as Dictionary).duplicate(true)
	existing["priority"] = maxf(float(existing.get("priority", 0.0)), float(incoming.get("priority", 0.0)))
	existing["progress"] = maxf(float(existing.get("progress", 0.0)), float(incoming.get("progress", 0.0)))
	existing["updated_at_unix"] = maxi(int(existing.get("updated_at_unix", 0)), int(incoming.get("updated_at_unix", 0)))
	if str(incoming.get("status", "")) == "completed":
		existing["status"] = "completed"
	var contributions: Dictionary = existing.get("contributions", {}).duplicate(true)
	for contributor_id in incoming.get("contributions", {}):
		contributions[contributor_id] = maxf(
			float(contributions.get(contributor_id, 0.0)),
			float(incoming.contributions.get(contributor_id, 0.0))
		)
	existing["contributions"] = contributions
	for field in incoming:
		if not existing.has(field) or existing[field] == null:
			existing[field] = incoming[field]
		elif typeof(existing[field]) == TYPE_STRING and str(existing[field]).is_empty():
			existing[field] = incoming[field]
	merged[identity] = existing


func _create_default_community_goals(community_id: String, now: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var definitions := [
		[GOAL_BONDING, "social", "Strengthen community bonds"],
		[GOAL_SHARED_KNOWLEDGE, "development", "Exchange useful discoveries"]
	]
	for definition in definitions:
		var goal_id := community_id + ":" + str(definition[0])
		var goal := GoalRecordScript.normalize_goal({
			"id": goal_id,
			"type": str(definition[1]),
			"category": "community",
			"title": str(definition[2]),
			"status": "active",
			"progress": 0.0,
			"target_progress": 100.0,
			"minimum_contributors": 2,
			"contributions": {},
			"created_at_unix": now,
			"motivation_source": {"source_system": "community", "reason": "shared_group_outcome"}
		}, GoalRecordScript.OWNER_COMMUNITY, community_id, "community", now)
		if not goal.is_empty():
			result.append(goal)
	return result


## Persist exactly one canonical copy: the first (stable, sorted) member is the
## custodian. Other profiles retain only their community affiliation/attachment.
## Legacy arrays are consumed above and then cleared after the canonical write.
func _persist_community_goals(community_id: String, member_ids: PackedStringArray, goals: Array) -> void:
	if world == null or not world.is_inside_tree() or member_ids.is_empty():
		return
	var custodian_id := str(member_ids[0])
	var custodian_profile: CharacterProfile
	var profiles: Array[CharacterProfile] = []
	for candidate in world.get_tree().get_nodes_in_group("meeple"):
		if not is_instance_valid(candidate):
			continue
		var member_profile := candidate.get("character_profile") as CharacterProfile
		if member_profile == null or member_profile.community_id != community_id:
			continue
		profiles.append(member_profile)
		if member_profile.character_id == custodian_id:
			custodian_profile = member_profile
	if custodian_profile == null:
		return
	for member_profile in profiles:
		var retained: Array[Dictionary] = []
		for stored_goal in member_profile.unified_goals:
			var is_this_community_goal := (
				str(stored_goal.get("owner_type", "")) == GoalRecordScript.OWNER_COMMUNITY
				and str(stored_goal.get("owner_id", "")) == community_id
			)
			if not is_this_community_goal:
				retained.append(stored_goal)
		member_profile.unified_goals = retained
		member_profile.community_goals.clear()
	for goal in goals:
		if goal is Dictionary:
			custodian_profile.upsert_unified_goal(goal)

