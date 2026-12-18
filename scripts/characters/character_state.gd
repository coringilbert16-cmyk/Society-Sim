class_name CharacterState
extends Resource

const HumanAnatomyScript = preload("res://scripts/characters/human_anatomy.gd")
const BodyPartStateScript = preload("res://scripts/characters/body_part_state.gd")

## Mutable, time-dependent condition of an individual.
## Hunger and thirst remain needs. Fatigue and exposure are systemic health
## conditions with severity from 0 to 100. The legacy health summary remains
## separate from life/death state.

@export_range(0.0, 100.0, 0.1) var hunger: float = 0.0
@export_range(0.0, 100.0, 0.1) var thirst: float = 0.0
@export_range(0.0, 100.0, 0.1) var health: float = 100.0

## Prototype accumulation rates. Exposure is changed by environmental systems.
@export var hunger_rate_per_second: float = 0.02
@export var thirst_rate_per_second: float = 0.03

@export var emotions: Dictionary = {}
@export var stress: float = 0.0
@export var injuries: Array[Dictionary] = []

## Individual health conditions may be local to multiple parts or systemic.
@export var health_conditions: Array[HealthConditionState] = []

## One independent condition record per shared anatomical body part.
@export var body_parts: Dictionary = {}


var fatigue: float:
	get:
		return _get_systemic_condition_severity("fatigue")
	set(value):
		_set_systemic_condition_severity("fatigue", value)

var exposure: float:
	get:
		return _get_systemic_condition_severity("exposure")
	set(value):
		_set_systemic_condition_severity("exposure", value)


func _init() -> void:
	initialize_anatomy()
	_ensure_systemic_condition("fatigue")
	_ensure_systemic_condition("exposure")


## Creates missing body-part records without overwriting existing condition data.
func initialize_anatomy() -> void:
	for part_id in HumanAnatomyScript.BODY_PART_IDS:
		if body_parts.has(part_id):
			continue
		var part = BodyPartStateScript.new()
		part.part_id = part_id
		body_parts[part_id] = part


func get_body_part(part_id: String) -> BodyPartState:
	if not HumanAnatomyScript.has_body_part(part_id):
		return null
	return body_parts.get(part_id) as BodyPartState


func add_health_condition(condition: HealthConditionState) -> bool:
	if condition == null or health_conditions.has(condition):
		return false
	if not condition.is_systemic and condition.affected_body_parts.is_empty():
		return false
	for part_id in condition.affected_body_parts:
		if not HumanAnatomyScript.has_body_part(part_id):
			return false
	health_conditions.append(condition)
	for part_id in condition.affected_body_parts:
		get_body_part(part_id).add_condition(condition)
	return true


func remove_health_condition(condition_index: int) -> bool:
	if condition_index < 0 or condition_index >= health_conditions.size():
		return false
	var condition := health_conditions[condition_index]
	for part_id in condition.affected_body_parts:
		var part := get_body_part(part_id)
		if part != null:
			part.conditions.erase(condition)
	health_conditions.remove_at(condition_index)
	return true


func get_health_summary() -> float:
	## Compatibility summary only; health aggregation is intentionally separate
	## from the life/death state and will be refined with condition effects.
	return health


func _find_health_condition(condition_id: String) -> HealthConditionState:
	for condition in health_conditions:
		if condition != null and condition.condition_id == condition_id:
			return condition
	return null


func _ensure_systemic_condition(condition_id: String) -> HealthConditionState:
	var condition := _find_health_condition(condition_id)
	if condition != null:
		condition.is_systemic = true
		return condition
	condition = HealthConditionState.new()
	condition.condition_id = condition_id
	condition.is_systemic = true
	add_health_condition(condition)
	return condition


func _get_systemic_condition_severity(condition_id: String) -> float:
	var condition := _find_health_condition(condition_id)
	return condition.severity if condition != null else 0.0


func _set_systemic_condition_severity(condition_id: String, value: float) -> void:
	var condition := _ensure_systemic_condition(condition_id)
	condition.set_severity(value)


## Adds fatigue from the physical traits used by an action.
## Each demand is expressed in that trait's native units and divided by this
## individual's actual capability. The resulting ratios are averaged into one
## exertion value; duration converts exertion into base fatigue. Endurance then
## modifies that fatigue using the individual's inverse-curve multiplier.
## Endurance is not itself an action-demand ratio.
## Returns the combined exertion value, or zero when no valid demand is supplied.
func apply_physical_exertion(
	trait_demands: Dictionary,
	delta_seconds: float,
	profile: CharacterProfile
) -> float:
	if profile == null or delta_seconds <= 0.0 or trait_demands.is_empty():
		return 0.0
	var capabilities := profile.get_physical_trait_capabilities()
	var total_relative_demand := 0.0
	var contributing_traits := 0
	for trait_id in trait_demands:
		if not capabilities.has(trait_id):
			continue
		var demand := maxf(float(trait_demands[trait_id]), 0.0)
		if demand <= 0.0:
			continue
		var capability := maxf(float(capabilities[trait_id]), 0.0)
		# A positive demand against zero capability represents extreme exertion.
		var relative_demand := demand / maxf(capability, 0.01)
		total_relative_demand += relative_demand
		contributing_traits += 1
	if contributing_traits == 0:
		return 0.0
	var combined_exertion := total_relative_demand / float(contributing_traits)
	var endurance_multiplier := profile.get_endurance_fatigue_multiplier()
	fatigue += combined_exertion * delta_seconds * endurance_multiplier
	return combined_exertion


## Rest, food, and water each contribute direct fatigue recovery. Amounts are
## supplied by the relevant activity/consumption systems; no rates are assumed here.
func recover_fatigue(rest_amount: float = 0.0, food_amount: float = 0.0, water_amount: float = 0.0) -> void:
	fatigue -= maxf(rest_amount, 0.0) + maxf(food_amount, 0.0) + maxf(water_amount, 0.0)


func advance_time(delta: float) -> void:
	if delta <= 0.0:
		return
	hunger = clampf(hunger + hunger_rate_per_second * delta, 0.0, 100.0)
	thirst = clampf(thirst + thirst_rate_per_second * delta, 0.0, 100.0)
	for condition in health_conditions:
		if condition != null and condition.progression_rate != 0.0:
			condition.set_severity(condition.severity + condition.progression_rate * delta)


func add_exposure(amount: float) -> void:
	exposure += maxf(amount, 0.0)


func reduce_exposure(amount: float) -> void:
	exposure -= maxf(amount, 0.0)


func apply_damage(amount: float) -> void:
	health = clampf(health - maxf(amount, 0.0), 0.0, 100.0)


func heal(amount: float) -> void:
	health = clampf(health + maxf(amount, 0.0), 0.0, 100.0)
