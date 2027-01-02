class_name CharacterProfile
extends Resource

## Persistent characteristics and accumulated experience for one individual.
## Temporary needs, emotions, health conditions, and injuries belong in CharacterState.

const MotivationEvaluatorScript = preload("res://scripts/characters/motivation_evaluator.gd")
const InterestDevelopmentScript = preload("res://scripts/characters/interest_development.gd")
const GoalDevelopmentScript = preload("res://scripts/characters/goal_development.gd")
const GoalObjectivePlannerScript = preload("res://scripts/characters/goal_objective_planner.gd")
const GoalRecordScript = preload("res://scripts/characters/goal_record.gd")

const DEFAULT_GENERAL_PHYSICAL_TRAIT := 50
const DEFAULT_SPEED_METRES_PER_SECOND := 1.4
const BASE_INVENTORY_SLOTS := 10
const WOVEN_BASKET_BONUS_SLOTS := 5

@export var character_id: String = ""
@export var display_name: String = ""
@export var innate_traits: Dictionary = {}
## Stable, individually generated motivational tendencies; distinct from personality traits.
@export var innate_drives: Dictionary = {}
@export var developed_abilities: Array[DevelopedAbility] = []
## Persistent activity preferences learned from experience; not skill ratings.
@export var acquired_interests: Dictionary = {}
## Canonical persistent goals for individuals and communities. Legacy stores remain during migration.
@export var unified_goals: Array[Dictionary] = []
## Compatibility store: opportunity-driven goals, retained until all consumers migrate.
@export var long_term_goals: Array[Dictionary] = []
## Aspirational outcomes, distinct from the older opportunity-specific goal records.
@export var aspirational_goals: Array[Dictionary] = []
@export var experience_records: Array[CharacterExperience] = []
@export var knowledge: Dictionary = {}

## Instinctive environmental facts shared by every individual from birth.
@export var innate_environmental_knowledge: Dictionary = {
	"fire_provides_heat": true,
	"fire_provides_light": true
}

## Recipe knowledge is personal and kept separate from object/language knowledge.
@export var known_recipes: Dictionary = {}
@export var crafting_experiments: Array[Dictionary] = []
@export var memories: Array[Dictionary] = []
@export var relationships: Dictionary = {}

## Shared conceptual vocabulary understood from birth; separate from learned facts.
@export var language_concepts: Dictionary = {}

## Current community affiliation and persistent attachment to each community.
@export var community_id: String = ""
@export var community_attachment: Dictionary = {}
## Mirrored collective objectives for this individual community.
@export var community_goals: Array[Dictionary] = []

## Material carried by this individual, keyed by canonical material ID.
@export var inventory: Dictionary = {}

## Runtime equipment state. Inventory ownership alone never grants item effects.
var equipped_item_ids: Array[String] = []

## Items held back for an explicit project purpose. The item remains in inventory
## so the owning crafting job can consume it, but ordinary portable use is blocked.
@export var reserved_inventory_items: Dictionary = {}

## Presentation metadata for portable crafted items, keyed by inventory item ID.
## Quantity remains in inventory; this stores model/configuration data only.
@export var inventory_item_metadata: Dictionary = {}
@export var last_crafted_item_id: String = ""

## Timestamped activity entries shown in the individual's activity HUD.
@export var activity_history: Array[Dictionary] = []


## Imports all legacy goal stores into the canonical goal collection.
## Safe to call repeatedly: existing canonical records are retained and legacy
## records are only added when their owner-scoped ID is not already present.
func migrate_legacy_goals(now_unix: int = 0) -> int:
	var imported := 0
	var known: Dictionary = {}
	for index in range(unified_goals.size()):
		var normalized := GoalRecordScript.normalize_goal(
			unified_goals[index], str(unified_goals[index].get("owner_type", GoalRecordScript.OWNER_INDIVIDUAL)),
			str(unified_goals[index].get("owner_id", character_id)),
			str(unified_goals[index].get("source_system", "unified")), now_unix
		)
		if normalized.is_empty():
			continue
		unified_goals[index] = normalized
		known[GoalRecordScript.identity_key(normalized)] = true
	var sources: Array[Dictionary] = []
	for legacy_goal in long_term_goals:
		sources.append({"goal": legacy_goal, "owner_type": GoalRecordScript.OWNER_INDIVIDUAL, "owner_id": character_id, "source": "opportunity"})
	for aspirational_goal in aspirational_goals:
		sources.append({"goal": aspirational_goal, "owner_type": GoalRecordScript.OWNER_INDIVIDUAL, "owner_id": character_id, "source": "aspirational"})
	for community_goal in community_goals:
		var owner_id := community_id
		if owner_id.is_empty():
			owner_id = str(community_goal.get("owner_id", "legacy_community"))
		sources.append({"goal": community_goal, "owner_type": GoalRecordScript.OWNER_COMMUNITY, "owner_id": owner_id, "source": "community"})
	for source_entry in sources:
		var legacy_goal: Dictionary = source_entry.get("goal", {})
		var normalized := GoalRecordScript.normalize_goal(
			legacy_goal, str(source_entry.get("owner_type", GoalRecordScript.OWNER_INDIVIDUAL)),
			str(source_entry.get("owner_id", character_id)), str(source_entry.get("source", "legacy")), now_unix
		)
		if normalized.is_empty():
			continue
		var identity := GoalRecordScript.identity_key(normalized)
		if known.has(identity):
			continue
		known[identity] = true
		unified_goals.append(normalized)
		imported += 1
	return imported


## Returns canonical goal records after importing any legacy records added since
## the previous call. Returned dictionaries are copies, not mutable references.
func get_unified_goals() -> Array[Dictionary]:
	migrate_legacy_goals()
	var result: Array[Dictionary] = []
	for goal in unified_goals:
		result.append(goal.duplicate(true))
	return result


func get_unified_goal(goal_id: String, owner_type: String = "", owner_id: String = "") -> Dictionary:
	migrate_legacy_goals()
	for goal in unified_goals:
		if str(goal.get("id", "")) != goal_id:
			continue
		if not owner_type.is_empty() and str(goal.get("owner_type", "")) != owner_type:
			continue
		if not owner_id.is_empty() and str(goal.get("owner_id", "")) != owner_id:
			continue
		return goal.duplicate(true)
	return {}


func upsert_unified_goal(goal: Dictionary) -> bool:
	var normalized := GoalRecordScript.normalize_goal(
		goal, str(goal.get("owner_type", GoalRecordScript.OWNER_INDIVIDUAL)),
		str(goal.get("owner_id", character_id)), str(goal.get("source_system", "unified"))
	)
	if normalized.is_empty():
		return false
	var identity := GoalRecordScript.identity_key(normalized)
	for index in range(unified_goals.size()):
		if GoalRecordScript.identity_key(unified_goals[index]) == identity:
			unified_goals[index] = normalized
			return true
	unified_goals.append(normalized)
	return true


## Assigns supplied innate values without generating or changing unspecified traits.
func set_innate_traits(traits: Dictionary) -> bool:
	if not TraitGenerator.validate_trait_set(traits).is_empty():
		return false
	for trait_id in traits:
		innate_traits[trait_id] = traits[trait_id]
	return true



## Assigns supplied innate drive values without changing unspecified drives.
func set_innate_drives(drives: Dictionary) -> bool:
	if not MotivationEvaluatorScript.validate_drive_set(drives).is_empty():
		return false
	for drive_id in drives:
		innate_drives[drive_id] = clampf(float(drives[drive_id]), 0.0, 100.0)
	return true


func get_innate_drive(drive_id: String) -> float:
	return clampf(float(innate_drives.get(drive_id, 50.0)), 0.0, 100.0)


## Preference score for an opportunity associated with a drive. This is not
## an action priority and must never be used to bypass critical-need tiers.
func get_motivation_score(drive_id: String) -> float:
	return MotivationEvaluatorScript.score_drive(drive_id, innate_drives, innate_traits)


## Returns baseline Strength on the shared integer 0–100 scale.
func get_strength() -> int:
	return int(innate_traits.get("strength", DEFAULT_GENERAL_PHYSICAL_TRAIT))


## Returns baseline Endurance on the shared integer 0–100 scale.
func get_endurance() -> int:
	return int(innate_traits.get("endurance", DEFAULT_GENERAL_PHYSICAL_TRAIT))


## Returns baseline Agility on the shared integer 0–100 scale.
func get_agility() -> int:
	return int(innate_traits.get("agility", DEFAULT_GENERAL_PHYSICAL_TRAIT))


## Returns baseline Constitution on the shared integer 0–100 scale.
func get_constitution() -> int:
	return int(innate_traits.get("constitution", DEFAULT_GENERAL_PHYSICAL_TRAIT))


## Returns maximum natural movement pace in metres per second.
func get_speed() -> float:
	return float(innate_traits.get("speed", DEFAULT_SPEED_METRES_PER_SECOND))


func is_item_equipped(item_id: String) -> bool:
	return equipped_item_ids.has(item_id)


func set_item_equipped(item_id: String, equipped: bool) -> void:
	if item_id.is_empty():
		return
	if equipped:
		if not equipped_item_ids.has(item_id):
			equipped_item_ids.append(item_id)
	else:
		equipped_item_ids.erase(item_id)


func reserve_inventory_item(item_id: String, quantity: int = 1, purpose: String = "") -> void:
	if item_id.strip_edges().is_empty() or quantity <= 0:
		return
	reserved_inventory_items[item_id] = {"quantity": quantity, "purpose": purpose}


func release_inventory_item(item_id: String, purpose: String = "") -> void:
	if not reserved_inventory_items.has(item_id):
		return
	var reservation: Dictionary = reserved_inventory_items[item_id]
	if not purpose.is_empty() and str(reservation.get("purpose", "")) != purpose:
		return
	reserved_inventory_items.erase(item_id)


func is_inventory_item_reserved(item_id: String) -> bool:
	return reserved_inventory_items.has(item_id)


func get_reserved_inventory_quantity(item_id: String) -> int:
	var reservation: Variant = reserved_inventory_items.get(item_id, {})
	return maxi(0, int(reservation.get("quantity", 0))) if reservation is Dictionary else 0


## Inventory slots count distinct material stacks, not individual units.
## A woven basket expands capacity only while it is equipped.
func get_inventory_slot_capacity() -> int:
	return BASE_INVENTORY_SLOTS + (WOVEN_BASKET_BONUS_SLOTS if is_item_equipped("woven_basket") else 0)


func get_used_inventory_slots() -> int:
	var used := 0
	for material_id in inventory:
		if int(inventory[material_id]) > 0:
			used += 1
	return used


func can_add_inventory_item(material_id: String) -> bool:
	if material_id.is_empty():
		return false
	if int(inventory.get(material_id, 0)) > 0:
		return true
	return get_used_inventory_slots() < get_inventory_slot_capacity()


func add_inventory_items(material_id: String, amount: int) -> int:
	if amount <= 0 or not can_add_inventory_item(material_id):
		return 0
	inventory[material_id] = int(inventory.get(material_id, 0)) + amount
	return amount


func add_experience_record(experience: CharacterExperience) -> bool:
	if experience == null:
		return false
	if experience.experience_id.strip_edges().is_empty():
		var sequence := experience_records.size() + 1
		var prefix := character_id if not character_id.is_empty() else "character"
		var generated_id := "%s_experience_%04d" % [prefix, sequence]
		while has_experience_record(generated_id):
			sequence += 1
			generated_id = "%s_experience_%04d" % [prefix, sequence]
		experience.experience_id = generated_id
	elif has_experience_record(experience.experience_id):
		return false
	if experience.recorded_at_unix <= 0:
		experience.recorded_at_unix = int(Time.get_unix_time_from_system())
	experience_records.append(experience)
	acquired_interests = InterestDevelopmentScript.apply_experience(acquired_interests, experience, innate_traits)
	if experience.outcome_type == CharacterExperience.OutcomeType.SUCCESSFUL:
		for tag_variant in experience.interest_tags:
			var category := str(tag_variant).strip_edges().to_lower()
			var progress_delta := 5.0
			if category == "gathering":
				progress_delta = 8.0
			elif category == "crafting":
				progress_delta = 12.0
			elif category == "socializing":
				progress_delta = 10.0
			advance_long_term_goals_for_category(category, progress_delta)
	return true



func get_interest_strength(category: String) -> float:
	var normalized := InterestDevelopmentScript.normalize_category(category)
	var entry: Dictionary = acquired_interests.get(normalized, {})
	return clampf(float(entry.get("strength", 0.0)), 0.0, 100.0)


func get_interest_experience_count(category: String) -> int:
	var normalized := InterestDevelopmentScript.normalize_category(category)
	var entry: Dictionary = acquired_interests.get(normalized, {})
	return int(entry.get("experience_count", 0))


func get_interest_failure_count(category: String) -> int:
	var normalized := InterestDevelopmentScript.normalize_category(category)
	var entry: Dictionary = acquired_interests.get(normalized, {})
	return int(entry.get("failed_experiences", 0))


## Allows a periodic motivation update to apply time-based fading even when
## no new experience is recorded. Stored state remains part of the profile.
func decay_acquired_interests(now_unix: int = 0) -> void:
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var marker := CharacterExperience.new()
	marker.recorded_at_unix = now
	acquired_interests = InterestDevelopmentScript.apply_experience(acquired_interests, marker, innate_traits)


## Re-evaluates long-term ambitions against currently known opportunities.
## Call periodically or when meaningful world/profile changes occur, not per frame.
func refresh_long_term_goals(opportunities: Array[Dictionary], now_unix: int = 0) -> void:
	long_term_goals = GoalDevelopmentScript.refresh_goals(
		long_term_goals, innate_drives, acquired_interests, opportunities, now_unix
	)


## Creates persistent life-outcome goals from stable drives. Existing goal
## graphs are retained so objective progress survives refreshes and saves.
func refresh_aspirational_goals(now_unix: int = 0) -> void:
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var candidates := {
		"comfort": get_motivation_score("comfort"),
		"security": get_motivation_score("security"),
		"knowledge": maxf(get_motivation_score("curiosity"), get_motivation_score("mastery"))
	}
	var by_id: Dictionary = {}
	for goal in aspirational_goals:
		if not goal.is_empty():
			by_id[str(goal.get("id", ""))] = goal.duplicate(true)
	for goal_id in candidates:
		var priority := float(candidates[goal_id])
		if priority < 55.0 and not by_id.has(goal_id):
			continue
		if by_id.has(goal_id):
			var existing: Dictionary = by_id[goal_id]
			if str(existing.get("status", "")) == "active":
				existing["priority"] = priority
				existing["updated_at_unix"] = now
				by_id[goal_id] = existing
			continue
		var created: Dictionary = GoalObjectivePlannerScript.create_goal(str(goal_id), priority, now)
		if not created.is_empty():
			by_id[goal_id] = created
	aspirational_goals.clear()
	for goal_id in by_id:
		aspirational_goals.append(by_id[goal_id])


func begin_aspirational_objective(goal_id: String, objective_id: String) -> bool:
	for index in range(aspirational_goals.size()):
		if str(aspirational_goals[index].get("id", "")) != goal_id:
			continue
		var updated: Dictionary = GoalObjectivePlannerScript.begin_objective(aspirational_goals[index], objective_id)
		if updated.is_empty():
			return false
		aspirational_goals[index] = updated
		return true
	return false


func complete_aspirational_objective(goal_id: String, objective_id: String, contributor_ids: Array[String] = []) -> bool:
	for index in range(aspirational_goals.size()):
		if str(aspirational_goals[index].get("id", "")) != goal_id:
			continue
		var goal: Dictionary = aspirational_goals[index]
		var objective: Dictionary = {}
		for entry in goal.get("objectives", []):
			if str(entry.get("id", "")) == objective_id:
				objective = entry
				break
		var updated: Dictionary
		if bool(objective.get("collective", false)):
			updated = GoalObjectivePlannerScript.record_contributions(goal, objective_id, contributor_ids)
		else:
			updated = GoalObjectivePlannerScript.complete_objective(goal, objective_id, character_id)
		if updated.is_empty():
			return false
		aspirational_goals[index] = updated
		return true
	return false


func get_aspirational_goal(goal_id: String) -> Dictionary:
	for goal in aspirational_goals:
		if str(goal.get("id", "")) == goal_id:
			return goal.duplicate(true)
	return {}


func advance_long_term_goal(goal_id: String, progress_delta: float) -> void:
	long_term_goals = GoalDevelopmentScript.advance_goal(long_term_goals, goal_id, progress_delta)


func advance_long_term_goals_for_category(category: String, progress_delta: float) -> void:
	long_term_goals = GoalDevelopmentScript.advance_category_goals(long_term_goals, category, progress_delta)


func abandon_long_term_goal(goal_id: String, now_unix: int = 0) -> void:
	long_term_goals = GoalDevelopmentScript.abandon_goal(long_term_goals, goal_id, now_unix)


func has_experience_record(experience_id: String) -> bool:
	for record in experience_records:
		if record != null and record.experience_id == experience_id:
			return true
	return false


func get_experience_record(experience_id: String) -> CharacterExperience:
	for record in experience_records:
		if record != null and record.experience_id == experience_id:
			return record
	return null
