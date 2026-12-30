extends Node
## Converts ambient temperature into accumulated cold/heat stress and consequences.

const COLD_ONSET_C := 16.0
const HEAT_ONSET_C := 26.0
const STRESS_BUILD_RATE := 0.08
const STRESS_RECOVERY_RATE := 0.12

var world: Node
var state: CharacterState
var profile: CharacterProfile
var ambient_temperature_c := 18.0
var cold_stress := 0.0
var heat_stress := 0.0
var thermal_condition := "comfortable"


func configure(world_node: Node, character_state: CharacterState, character_profile: CharacterProfile) -> void:
	world = world_node
	state = character_state
	profile = character_profile


func _process(delta: float) -> void:
	if delta <= 0.0 or world == null or state == null:
		return
	ambient_temperature_c = float(world.call("get_ambient_temperature_c"))
	state.ambient_temperature_c = ambient_temperature_c
	var constitution_factor := 1.0
	if profile != null:
		constitution_factor = 1.25 - float(profile.get_constitution()) / 200.0
	if ambient_temperature_c < COLD_ONSET_C:
		cold_stress = clampf(cold_stress + (COLD_ONSET_C - ambient_temperature_c) * STRESS_BUILD_RATE * constitution_factor * delta, 0.0, 100.0)
	else:
		cold_stress = maxf(0.0, cold_stress - STRESS_RECOVERY_RATE * delta)
	if ambient_temperature_c > HEAT_ONSET_C:
		heat_stress = clampf(heat_stress + (ambient_temperature_c - HEAT_ONSET_C) * STRESS_BUILD_RATE * constitution_factor * delta, 0.0, 100.0)
	else:
		heat_stress = maxf(0.0, heat_stress - STRESS_RECOVERY_RATE * delta)
	state.cold_stress = cold_stress
	state.heat_stress = heat_stress
	_update_condition_and_effects(delta)
	state.thermal_condition = thermal_condition


func _update_condition_and_effects(delta: float) -> void:
	var cold_tier := _stress_tier(cold_stress)
	var heat_tier := _stress_tier(heat_stress)
	if cold_tier >= heat_tier and cold_tier > 0:
		thermal_condition = ["comfortable", "slightly_cold", "cold", "very_cold", "hypothermic"][cold_tier]
		state.fatigue = clampf(state.fatigue + float(cold_tier) * 0.025 * delta, 0.0, 100.0)
		if cold_tier == 4:
			state.apply_damage(0.08 * delta)
	elif heat_tier > 0:
		thermal_condition = ["comfortable", "slightly_warm", "hot", "very_hot", "heatstroke"][heat_tier]
		state.fatigue = clampf(state.fatigue + float(heat_tier) * 0.025 * delta, 0.0, 100.0)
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
		"ambient_temperature_c": ambient_temperature_c,
		"cold_stress": cold_stress,
		"heat_stress": heat_stress,
		"condition": thermal_condition
	}
