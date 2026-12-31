extends Node
## Models one internal body temperature, influenced by surrounding conditions over time.

const COLD_ONSET_C := 16.0
const HEAT_ONSET_C := 26.0
const NORMAL_BODY_TEMPERATURE_C := 37.0
const COLD_BODY_TEMPERATURE_C := 36.5
const HEAT_BODY_TEMPERATURE_C := 37.5
const BODY_TEMPERATURE_RESPONSE_RATE := 0.0003
const BODY_TEMPERATURE_RECOVERY_RATE := 0.0002
const STRESS_BUILD_RATE := 0.8
const STRESS_RECOVERY_RATE := 0.12
const STRESS_ENVIRONMENT_RANGE_C := 20.0
const STRESS_BODY_RANGE_C := 1.5
const MIN_BODY_TEMPERATURE_C := 34.0
const MAX_BODY_TEMPERATURE_C := 40.0
const MAX_SAFE_LOCAL_TEMPERATURE_C := 24.0
const EXPOSURE_BUILD_RATE_PER_SECOND := 0.5
const EXPOSURE_RECOVERY_RATE_PER_SECOND := 0.15
const EXPOSURE_TEMPERATURE_RANGE_C := 20.0

var world: Node
var state: CharacterState
var profile: CharacterProfile
# Environmental readings are calculated inputs, not per-Meeple temperature state.
var _ambient_temperature_c := 18.0
var _local_temperature_c := 18.0
var _shelter_protection_factor := 0.0
var cold_stress := 0.0
var heat_stress := 0.0
var thermal_condition := "comfortable"
# Protection integrations are intentionally conservative until the shelter and
# clothing systems expose stable APIs. Both remain false in the current build.
var is_sheltered := false
var has_clothing := false
var shelter_protection_factor := 0.0


func configure(world_node: Node, character_state: CharacterState, character_profile: CharacterProfile) -> void:
	world = world_node
	state = character_state
	profile = character_profile
	if state != null and state.body_temperature_c <= 0.0:
		state.body_temperature_c = NORMAL_BODY_TEMPERATURE_C


func _process(delta: float) -> void:
	if delta <= 0.0 or world == null or state == null:
		return
	_ambient_temperature_c = float(world.call("get_ambient_temperature_c"))
	var heat_sources: Array = world.call("get_thermal_heat_sources") if world.has_method("get_thermal_heat_sources") and profile != null and bool(profile.innate_environmental_knowledge.get("fire_provides_heat", false)) else []
	var meeple_node := get_parent() as Node3D
	var meeple_position := meeple_node.global_position if meeple_node != null else Vector3.ZERO
	_local_temperature_c = get_local_temperature_c(_ambient_temperature_c, meeple_position, heat_sources)
	_shelter_protection_factor = clampf(
		float(world.call("get_shelter_protection_factor", meeple_position))
		if world.has_method("get_shelter_protection_factor") else 0.0,
		0.0, 1.0
	)
	if _shelter_protection_factor > 0.0:
		state.reduce_exposure(0.15 * _shelter_protection_factor * delta)
	is_sheltered = _shelter_protection_factor > 0.0
	_update_body_temperature(delta)
	_update_exposure(delta)
	_update_thermal_stress(delta)
	_update_condition_and_effects(delta)
	state.cold_stress = cold_stress
	state.heat_stress = heat_stress
	state.thermal_condition = thermal_condition


## Nearby fires and torches modify the environmental temperature at this position.
## This value is transient and is never stored as a second Meeple temperature.
func get_local_temperature_c(ambient_c: float, position: Vector3, heat_sources: Array) -> float:
	var warmth_c := 0.0
	for source_variant in heat_sources:
		var source: Dictionary = source_variant
		var source_position: Vector3 = source.get("position", Vector3.ZERO)
		var radius := maxf(0.0, float(source.get("range", 0.0)))
		var output_c := maxf(0.0, float(source.get("heat_output_c", 0.0)))
		if radius <= 0.0 or output_c <= 0.0:
			continue
		var normalized_distance := clampf(position.distance_to(source_position) / radius, 0.0, 1.0)
		var smooth_falloff := normalized_distance * normalized_distance * (3.0 - 2.0 * normalized_distance)
		warmth_c += output_c * (1.0 - smooth_falloff)
	return minf(ambient_c + warmth_c, maxf(ambient_c, MAX_SAFE_LOCAL_TEMPERATURE_C))


func _update_exposure(delta: float) -> void:
	var cold_severity := clampf((COLD_ONSET_C - _local_temperature_c) / EXPOSURE_TEMPERATURE_RANGE_C, 0.0, 1.0)
	var heat_severity := clampf((_local_temperature_c - HEAT_ONSET_C) / EXPOSURE_TEMPERATURE_RANGE_C, 0.0, 1.0)
	var weather_severity := maxf(cold_severity, heat_severity)
	var protection_multiplier := lerpf(1.0, 0.25, shelter_protection_factor)
	if is_sheltered and is_zero_approx(shelter_protection_factor):
		protection_multiplier *= 0.25
	if has_clothing:
		protection_multiplier *= 0.5
	if weather_severity > 0.0:
		state.add_exposure(EXPOSURE_BUILD_RATE_PER_SECOND * weather_severity * protection_multiplier * delta)
	else:
		state.reduce_exposure(EXPOSURE_RECOVERY_RATE_PER_SECOND * delta)


func _update_body_temperature(delta: float) -> void:
	var thermal_load := 0.0
	if _local_temperature_c < COLD_ONSET_C:
		thermal_load = _local_temperature_c - COLD_ONSET_C
	elif _local_temperature_c > HEAT_ONSET_C:
		thermal_load = _local_temperature_c - HEAT_ONSET_C
	var constitution_factor := 1.0
	if profile != null:
		constitution_factor = 1.25 - float(profile.get_constitution()) / 200.0
	var temperature_change := thermal_load * BODY_TEMPERATURE_RESPONSE_RATE * constitution_factor
	if is_zero_approx(thermal_load):
		temperature_change = (NORMAL_BODY_TEMPERATURE_C - state.body_temperature_c) * BODY_TEMPERATURE_RECOVERY_RATE
	state.body_temperature_c = clampf(
		state.body_temperature_c + temperature_change * delta,
		MIN_BODY_TEMPERATURE_C,
		MAX_BODY_TEMPERATURE_C
	)


func _update_thermal_stress(delta: float) -> void:
	var body_temperature := state.body_temperature_c
	# Stress responds to both internal temperature and the severity of the
	# surrounding environment. Nonlinear scaling makes extreme exposure
	# accelerate sharply instead of using a nearly constant rate.
	var cold_environment_severity := maxf(0.0, (COLD_ONSET_C - _local_temperature_c) / STRESS_ENVIRONMENT_RANGE_C)
	var cold_body_severity := maxf(0.0, (COLD_BODY_TEMPERATURE_C - body_temperature) / STRESS_BODY_RANGE_C)
	var cold_severity := maxf(cold_environment_severity, cold_body_severity)
	if cold_severity > 0.0:
		cold_stress = clampf(cold_stress + pow(cold_severity, 1.5) * STRESS_BUILD_RATE * (1.0 - 0.6 * _shelter_protection_factor) * delta, 0.0, 100.0)
	else:
		cold_stress = maxf(0.0, cold_stress - STRESS_RECOVERY_RATE * delta)
	var heat_environment_severity := maxf(0.0, (_local_temperature_c - HEAT_ONSET_C) / STRESS_ENVIRONMENT_RANGE_C)
	var heat_body_severity := maxf(0.0, (body_temperature - HEAT_BODY_TEMPERATURE_C) / STRESS_BODY_RANGE_C)
	var heat_severity := maxf(heat_environment_severity, heat_body_severity)
	if heat_severity > 0.0:
		heat_stress = clampf(heat_stress + pow(heat_severity, 1.5) * STRESS_BUILD_RATE * (1.0 - 0.6 * _shelter_protection_factor) * delta, 0.0, 100.0)
	else:
		heat_stress = maxf(0.0, heat_stress - STRESS_RECOVERY_RATE * delta)


func _update_condition_and_effects(delta: float) -> void:
	var cold_tier := _stress_tier(cold_stress)
	var heat_tier := _stress_tier(heat_stress)
	if cold_tier >= heat_tier and cold_tier > 0:
		thermal_condition = ["comfortable", "slightly_cold", "cold", "very_cold", "hypothermic"][cold_tier]
		state.add_fatigue(float(cold_tier) * 0.025 * delta)
		if cold_tier == 4:
			state.apply_damage(0.08 * delta)
	elif heat_tier > 0:
		thermal_condition = ["comfortable", "slightly_warm", "hot", "very_hot", "heatstroke"][heat_tier]
		state.add_fatigue(float(heat_tier) * 0.025 * delta)
		state.thirst = clampf(state.thirst + float(heat_tier) * 0.035 * delta, 0.0, 100.0)
		if heat_tier == 4:
			state.apply_damage(0.08 * delta)
	else:
		thermal_condition = "comfortable"


func _stress_tier(stress: float) -> int:
	if stress >= 80.0:
		return 4
	if stress >= 50.0:
		return 3
	if stress >= 25.0:
		return 2
	if stress >= 10.0:
		return 1
	return 0


func get_diagnostics() -> Dictionary:
	return {
		"body_temperature_c": state.body_temperature_c if state != null else NORMAL_BODY_TEMPERATURE_C,
		"cold_stress": cold_stress,
		"heat_stress": heat_stress,
		"condition": thermal_condition
	}
