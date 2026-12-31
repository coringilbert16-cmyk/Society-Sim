extends Node

var meeple: Node3D
var world: Node3D
var meeple_visual: Node3D
var meeple_articulation: Node
var action_animation_controller: Node
var walk_speed := 0.0

var hop_count := 0
var hop_duration := 0.30
var unfatigued_hop_duration := 0.30
var landing_pause := 0.09
var hop_height := 0.12
var hop_timer := 0.0
var hop_start := Vector3.ZERO
var hop_end := Vector3.ZERO
var is_landing := true
var movement_enabled := true
const MIN_MEEPLE_SEPARATION_METRES := 1.0


func setup(meeple_node: Node3D, world_node: Node3D, visual_node: Node3D,
		articulation: Node, action_animation: Node, movement_speed: float) -> void:
	meeple = meeple_node
	world = world_node
	meeple_visual = visual_node
	meeple_articulation = articulation
	action_animation_controller = action_animation
	walk_speed = movement_speed
	# Give each individual a stable, distinct hopping rhythm. Meeples are
	# spawned together, so shared timing values otherwise make every landing
	# pause line up and the whole group appears to stop in unison.
	var rhythm_rng := RandomNumberGenerator.new()
	rhythm_rng.seed = meeple_node.get_instance_id()
	hop_duration = rhythm_rng.randf_range(0.27, 0.33)
	landing_pause = rhythm_rng.randf_range(0.05, 0.13)
	unfatigued_hop_duration = hop_duration
	hop_timer = rhythm_rng.randf_range(0.0, hop_duration + landing_pause)


func set_movement_enabled(enabled: bool) -> void:
	movement_enabled = enabled
	if not movement_enabled:
		is_landing = true
		hop_timer = landing_pause
		if meeple_visual != null:
			meeple_visual.position.y = 0.0


func is_moving(wander_target: Vector3 = Vector3.ZERO) -> bool:
	if not movement_enabled or meeple == null:
		return false
	if not is_landing:
		return true
	return Vector2(meeple.global_position.x, meeple.global_position.z).distance_to(Vector2(wander_target.x, wander_target.z)) > 1.5


func update_hopping_movement(delta: float, wander_target: Vector3) -> void:
	if meeple == null:
		return
	# Resolve even while stationary so spawn-time or externally introduced
	# overlaps cannot persist.
	var separated_position := resolve_separation_position(meeple.global_position)
	if separated_position.distance_squared_to(meeple.global_position) > 0.000001:
		meeple.global_position = separated_position
		meeple.global_position.y = world.get_terrain_height(separated_position.x, separated_position.z)
	if not movement_enabled:
		return
	if is_landing:
		hop_timer -= delta
		if hop_timer <= 0.0:
			_start_hop(wander_target)
		return

	hop_timer += delta
	var progress := clampf(hop_timer / hop_duration, 0.0, 1.0)
	var proposed_position := Vector3(
		lerpf(hop_start.x, hop_end.x, progress),
		meeple.global_position.y,
		lerpf(hop_start.z, hop_end.z, progress)
	)
	proposed_position = resolve_separation_position(proposed_position)
	proposed_position.y = world.get_terrain_height(proposed_position.x, proposed_position.z)
	meeple.global_position = proposed_position
	if meeple_visual != null:
		meeple_visual.position.y = sin(progress * PI) * hop_height

	if progress >= 1.0:
		var landing_position := resolve_separation_position(hop_end)
		landing_position.y = world.get_terrain_height(landing_position.x, landing_position.z)
		meeple.global_position = landing_position
		if meeple_visual != null:
			meeple_visual.position.y = 0.0
		is_landing = true
		hop_timer = landing_pause


func _start_hop(wander_target: Vector3) -> void:
	var direction := Vector3(wander_target.x - meeple.global_position.x, 0.0, wander_target.z - meeple.global_position.z)
	if direction.length() <= 0.1:
		hop_timer = landing_pause
		return
	direction = direction.normalized()
	meeple.rotation.y = atan2(-direction.x, -direction.z)
	hop_start = meeple.global_position
	var fatigue_performance := float(meeple.call("get_fatigue_performance_multiplier")) if meeple.has_method("get_fatigue_performance_multiplier") else 1.0
	hop_duration = unfatigued_hop_duration / maxf(fatigue_performance, 0.5)
	var remaining_distance := Vector2(wander_target.x - meeple.global_position.x, wander_target.z - meeple.global_position.z).length()
	var hop_distance := minf(walk_speed * hop_duration, remaining_distance)
	hop_end = meeple.global_position + direction * hop_distance
	hop_end = resolve_separation_position(hop_end)
	hop_end.y = world.get_terrain_height(hop_end.x, hop_end.z)
	hop_timer = 0.0
	is_landing = false
	hop_count += 1
	if meeple_articulation != null and (action_animation_controller == null or not action_animation_controller.call("is_active")):
		var swing := 20.0 if hop_count % 2 == 0 else -20.0
		meeple_articulation.call("shoulder_forward", 0, swing, 0.12)
		meeple_articulation.call("shoulder_forward", 1, -swing, 0.12)



func resolve_separation_position(candidate_position: Vector3) -> Vector3:
	if meeple == null or not is_instance_valid(meeple) or not meeple.is_inside_tree():
		return candidate_position
	var resolved := candidate_position
	var neighbors: Array[Node] = meeple.get_tree().get_nodes_in_group("meeple")
	# A few passes handle crowded clusters where resolving one neighbor moves
	# the candidate into another neighbor's personal space.
	for _pass in range(4):
		for neighbor in neighbors:
			if neighbor == meeple or not is_instance_valid(neighbor) or not neighbor is Node3D:
				continue
			var other := neighbor as Node3D
			var offset := Vector2(resolved.x - other.global_position.x, resolved.z - other.global_position.z)
			var distance := offset.length()
			if distance >= MIN_MEEPLE_SEPARATION_METRES:
				continue
			var direction: Vector2
			if distance > 0.0001:
				direction = offset / distance
			else:
				var identity_seed := int(meeple.get_instance_id()) ^ int(other.get_instance_id())
				var angle := fposmod(float(identity_seed), 6283.185) / 1000.0
				direction = Vector2(cos(angle), sin(angle))
			resolved.x = other.global_position.x + direction.x * MIN_MEEPLE_SEPARATION_METRES
			resolved.z = other.global_position.z + direction.y * MIN_MEEPLE_SEPARATION_METRES
	return resolved
