class_name PhysicalActionRules
extends RefCounted

## Shared, deterministic performance rules for foundational physical actions.
## These are intentionally simple prototype units, not real-world biomechanics.

static func handling_mass(object: Node3D) -> float:
	if object == null or not is_instance_valid(object):
		return INF
	if object.has_meta("handling_mass"):
		return maxf(0.0, float(object.get_meta("handling_mass")))
	if object.has_meta("resource_material_id"):
		return 0.25
	if str(object.get_meta("break_stage", "")) == "fallen_tree":
		return 12.0
	if str(object.get_meta("object_type_id", "")) == "rock":
		if object is MeshInstance3D and object.mesh is BoxMesh:
			var size: Vector3 = (object.mesh as BoxMesh).size * object.scale
			return maxf(1.0, size.x * size.y * size.z * 8.0)
		return 8.0
	return INF


## Strength 50 supports a 6.5-unit carried load; values scale linearly.
static func lifting_capacity(strength: int) -> float:
	return 0.5 + float(clampi(strength, 0, 100)) * 0.12


static func pull_progress_multiplier(strength: int, mass: float) -> float:
	if mass <= 0.0:
		return 1.0
	return clampf(float(clampi(strength, 0, 100)) / (mass * 25.0), 0.05, 1.0)


## Intentional jump reach is separate from the standard hopping stride.
static func jump_horizontal_limit(agility: int) -> float:
	return 0.75 + float(clampi(agility, 0, 100)) * 0.025


static func jump_vertical_limit(agility: int) -> float:
	return 0.2 + float(clampi(agility, 0, 100)) * 0.02


static func climb_vertical_limit(agility: int) -> float:
	return 0.4 + float(clampi(agility, 0, 100)) * 0.035


static func dodge_distance(agility: int) -> float:
	return 0.4 + float(clampi(agility, 0, 100)) * 0.012


static func strike_damage(strength: int) -> float:
	return 2.0 + float(clampi(strength, 0, 100)) / 25.0 * 2.0


static func dodge_success_probability(agility: int, attacker_strength: int) -> float:
	return clampf(0.25 + float(clampi(agility, 0, 100)) * 0.006 - float(clampi(attacker_strength, 0, 100)) * 0.003, 0.1, 0.85)


static func block_damage_multiplier(endurance: int) -> float:
	# A block reduces damage but never nullifies it.
	return clampf(0.75 - float(clampi(endurance, 0, 100)) * 0.004, 0.35, 0.75)


static func exertion_cost(action: String, mass: float = 0.0) -> float:
	match action:
		"lift": return 0.8 + mass * 0.12
		"carry": return 0.12 + mass * 0.025
		"pull": return 0.5 + mass * 0.08
		"jump": return 0.7
		"climb": return 1.0
		"dodge": return 0.45
		"strike": return 0.6
		"block": return 0.35
	return 0.0
