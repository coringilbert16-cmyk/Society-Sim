extends Node

var meeple: Node3D
var world: Node3D
var meeple_visual: Node3D
var meeple_articulation: Node
var action_animation_controller: Node
var walk_speed := 0.0

var hop_count := 0
var hop_duration := 0.30
var landing_pause := 0.09
var hop_height := 0.12
var hop_timer := 0.0
var hop_start := Vector3.ZERO
var hop_end := Vector3.ZERO
var is_landing := true
var movement_enabled := true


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
	if not movement_enabled:
		return
	if is_landing:
		hop_timer -= delta
		if hop_timer <= 0.0:
			_start_hop(wander_target)
		return

	hop_timer += delta
	var progress := clampf(hop_timer / hop_duration, 0.0, 1.0)
	meeple.position.x = lerpf(hop_start.x, hop_end.x, progress)
	meeple.position.z = lerpf(hop_start.z, hop_end.z, progress)
	meeple.position.y = world.get_terrain_height(meeple.position.x, meeple.position.z)
	if meeple_visual != null:
		meeple_visual.position.y = sin(progress * PI) * hop_height

	if progress >= 1.0:
		meeple.position.x = hop_end.x
		meeple.position.z = hop_end.z
		meeple.position.y = world.get_terrain_height(meeple.position.x, meeple.position.z)
		if meeple_visual != null:
			meeple_visual.position.y = 0.0
		is_landing = true
		hop_timer = landing_pause


func _start_hop(wander_target: Vector3) -> void:
	var direction := Vector3(wander_target.x - meeple.position.x, 0.0, wander_target.z - meeple.position.z)
	if direction.length() <= 0.1:
		hop_timer = landing_pause
		return
	direction = direction.normalized()
	meeple.rotation.y = atan2(-direction.x, -direction.z)
	hop_start = meeple.position
	var remaining_distance := Vector2(wander_target.x - meeple.position.x, wander_target.z - meeple.position.z).length()
	var hop_distance := minf(walk_speed * hop_duration, remaining_distance)
	hop_end = meeple.position + direction * hop_distance
	hop_end.y = world.get_terrain_height(hop_end.x, hop_end.z)
	hop_timer = 0.0
	is_landing = false
	hop_count += 1
	if meeple_articulation != null and (action_animation_controller == null or not action_animation_controller.call("is_active")):
		var swing := 20.0 if hop_count % 2 == 0 else -20.0
		meeple_articulation.call("shoulder_forward", 0, swing, 0.12)
		meeple_articulation.call("shoulder_forward", 1, -swing, 0.12)
