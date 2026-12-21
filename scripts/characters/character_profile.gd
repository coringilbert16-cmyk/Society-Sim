class_name CharacterProfile
extends Resource

## Persistent characteristics and accumulated experience for one individual.
## Temporary needs, emotions, health conditions, and injuries belong in CharacterState.

const DEFAULT_GENERAL_PHYSICAL_TRAIT := 50
const DEFAULT_SPEED_METRES_PER_SECOND := 1.4

## Prototype inventory limits. A slot represents one distinct material stack.
const INVENTORY_MAX_WEIGHT := 10.0
const INVENTORY_MAX_VOLUME := 0.08
const INVENTORY_MAX_ITEM_DIMENSION := 0.5
const INVENTORY_MAX_SLOTS := 8

@export var character_id: String = ""
@export var display_name: String = ""
@export var innate_traits: Dictionary = {}
@export var developed_abilities: Array[DevelopedAbility] = []
@export var experience_records: Array[CharacterExperience] = []
@export var knowledge: Dictionary = {}
@export var memories: Array[Dictionary] = []
@export var relationships: Dictionary = {}

## Material carried by this individual, keyed by canonical material ID.
@export var inventory: Dictionary = {}

## Timestamped activity entries shown in the individual's activity HUD.
@export var activity_history: Array[Dictionary] = []


## Assigns supplied innate values without generating or changing unspecified traits.
func set_innate_traits(traits: Dictionary) -> bool:
	if not TraitGenerator.validate_trait_set(traits).is_empty():
		return false
	for trait_id in traits:
		innate_traits[trait_id] = traits[trait_id]
	return true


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


## Agility controls how quickly movement direction can change.
## 50 is the neutral reference: 180 degrees per second.
func get_turn_rate_degrees_per_second() -> float:
	return 90.0 + float(get_agility()) * 1.8


## Returns maximum natural movement pace in metres per second.
func get_speed() -> float:
	return float(innate_traits.get("speed", DEFAULT_SPEED_METRES_PER_SECOND))



## Physical inventory specifications use metres and prototype mass units.
## Long sticks and wood pieces are intentionally too large for storage; they
## remain eligible for physical carrying under the separate Strength limit.
static func get_inventory_item_spec(material_id: String) -> Dictionary:
	match material_id:
		"berries":
			return {"weight": 0.05, "volume": 0.007, "size": Vector3(0.24, 0.24, 0.24)}
		"plant_fiber":
			return {"weight": 0.08, "volume": 0.006, "size": Vector3(0.22, 0.12, 0.22)}
		"stone":
			return {"weight": 0.6, "volume": 0.007, "size": Vector3(0.24, 0.24, 0.24)}
		"sticks":
			return {"weight": 0.15, "volume": 0.005, "size": Vector3(0.75, 0.09, 0.09)}
		"wood":
			return {"weight": 0.8, "volume": 0.036, "size": Vector3(0.8, 0.24, 0.24)}
		_:
			return {"weight": 0.25, "volume": 0.007, "size": Vector3(0.24, 0.24, 0.24)}


func get_inventory_weight() -> float:
	var total := 0.0
	for material_id in inventory:
		var count := maxi(0, int(inventory[material_id]))
		total += float(get_inventory_item_spec(str(material_id))["weight"]) * count
	return total


func get_inventory_volume() -> float:
	var total := 0.0
	for material_id in inventory:
		var count := maxi(0, int(inventory[material_id]))
		total += float(get_inventory_item_spec(str(material_id))["volume"]) * count
	return total


func get_inventory_slot_count() -> int:
	var slots := 0
	for material_id in inventory:
		if int(inventory[material_id]) > 0:
			slots += 1
	return slots


func can_store_inventory_item(material_id: String) -> bool:
	if material_id.strip_edges().is_empty():
		return false
	var spec := get_inventory_item_spec(material_id)
	var size: Vector3 = spec["size"]
	if maxf(size.x, maxf(size.y, size.z)) > INVENTORY_MAX_ITEM_DIMENSION:
		return false
	if get_inventory_weight() + float(spec["weight"]) > INVENTORY_MAX_WEIGHT:
		return false
	if get_inventory_volume() + float(spec["volume"]) > INVENTORY_MAX_VOLUME:
		return false
	if not inventory.has(material_id) and get_inventory_slot_count() >= INVENTORY_MAX_SLOTS:
		return false
	return true


func add_inventory_item(material_id: String) -> bool:
	if not can_store_inventory_item(material_id):
		return false
	inventory[material_id] = int(inventory.get(material_id, 0)) + 1
	return true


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
	return true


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
