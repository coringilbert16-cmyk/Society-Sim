extends CharacterBody3D
class_name BisonMob
## World-resident bison. Visual visibility follows the terrain cell beneath each animal.

const MODEL_PATH := "res://blender/bison.glb"
const PACK_SIZE := 5
const PACK_SPAWN_RADIUS_METRES := 3.0
const BODY_RADIUS_METRES := 0.78
const BODY_LENGTH_METRES := 2.8
const WALK_SPEED_METRES_PER_SECOND := 1.25
const WANDER_RADIUS_METRES := 9.0
const PACK_COHESION_RADIUS_METRES := 12.0
const TARGET_REACHED_METRES := 1.5
const TURN_ACCELERATION := 3.0
const MAX_HEALTH := 100.0
const FLEE_SPEED_MULTIPLIER := 2.4
const FLEE_DURATION_SECONDS := 8.0
const RAW_MEAT_DROP_COUNT := 10

static var _cached_model_scene: PackedScene

var world_context: Node3D
var pack_center := Vector3.ZERO
var pack_group_name := ""
var rng := RandomNumberGenerator.new()
var target_position := Vector3.ZERO
var animation_player: AnimationPlayer
var walk_animation := ""
var idle_animation := ""
var _model_root: Node3D
var health := MAX_HEALTH
var is_dead := false
var flee_timer := 0.0
var flee_direction := Vector3.ZERO


static func spawn_pack(
	parent: Node3D,
	world_node: Node3D,
	center: Vector3,
	world_seed: int,
	pack_index: int = 0
) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	for i in range(PACK_SIZE):
		var angle := TAU * float(i) / float(PACK_SIZE)
		var offset := Vector3(cos(angle) * PACK_SPAWN_RADIUS_METRES, 0.0, sin(angle) * PACK_SPAWN_RADIUS_METRES)
		var spawn_position := center + offset
		if world_node != null and world_node.has_method("get_terrain_height"):
			spawn_position.y = float(world_node.call("get_terrain_height", spawn_position.x, spawn_position.z))
		var bison := BisonMob.new()
		bison.name = "Bison_Pack_%02d_%02d" % [pack_index + 1, i + 1]
		bison.configure(world_node, spawn_position, center, world_seed + pack_index * 1009 + i * 7919, "bison_pack_%02d" % (pack_index + 1))
		parent.add_child(bison)
		spawned.append(bison)
	return spawned


func configure(world_node: Node3D, spawn_position: Vector3, home_position: Vector3, random_seed: int, group_name: String) -> void:
	world_context = world_node
	pack_center = home_position
	pack_group_name = group_name
	position = spawn_position
	rng.seed = maxi(1, random_seed)
	collision_layer = 2
	collision_mask = 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	floor_snap_length = 0.0
	add_to_group("wildlife")
	add_to_group("bison")
	add_to_group("terrain_discovered_wildlife")
	if not pack_group_name.is_empty():
		add_to_group(pack_group_name)
	_create_body_collision()
	_create_model()
	_choose_new_target()


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if world_context == null or not is_instance_valid(world_context):
		return
	if flee_timer > 0.0:
		flee_timer = maxf(0.0, flee_timer - delta)
		var flee_velocity := flee_direction * WALK_SPEED_METRES_PER_SECOND * FLEE_SPEED_MULTIPLIER
		velocity = velocity.move_toward(flee_velocity, TURN_ACCELERATION * 2.0 * delta)
		move_and_slide()
		global_position.y = float(world_context.call("get_terrain_height", global_position.x, global_position.z))
		if Vector2(velocity.x, velocity.z).length() > 0.12:
			look_at(global_position + Vector3(velocity.x, 0.0, velocity.z).normalized(), Vector3.UP)
		_update_animation(true)
		return
	var offset := target_position - global_position
	offset.y = 0.0
	if offset.length() <= TARGET_REACHED_METRES:
		_choose_new_target()
		offset = target_position - global_position
		offset.y = 0.0
	var live_pack_center := _get_pack_center()
	var home_offset := live_pack_center - global_position
	home_offset.y = 0.0
	var direction := offset.normalized() if offset.length_squared() > 0.0001 else Vector3.ZERO
	if home_offset.length() > PACK_COHESION_RADIUS_METRES:
		direction = home_offset.normalized()
	var desired_velocity := direction * WALK_SPEED_METRES_PER_SECOND
	velocity = velocity.move_toward(desired_velocity, TURN_ACCELERATION * delta)
	move_and_slide()
	global_position.y = float(world_context.call("get_terrain_height", global_position.x, global_position.z))
	var moving := Vector2(velocity.x, velocity.z).length() > 0.12
	if moving:
		var facing := Vector3(velocity.x, 0.0, velocity.z).normalized()
		look_at(global_position + facing, Vector3.UP)
	_update_animation(moving)


## Called by weapon/action systems when an attack lands.
func take_damage(amount: float, attacker_position: Vector3 = Vector3.ZERO) -> bool:
	if is_dead or amount <= 0.0:
		return false
	health = maxf(0.0, health - amount)
	if health <= 0.0:
		_die()
	else:
		flee_direction = global_position - attacker_position
		flee_direction.y = 0.0
		if flee_direction.length_squared() < 0.001:
			flee_direction = Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(0.0, TAU))
		flee_direction = flee_direction.normalized()
		flee_timer = FLEE_DURATION_SECONDS
		_choose_new_target()
	return true


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	health = 0.0
	velocity = Vector3.ZERO
	set_physics_process(false)
	if animation_player != null:
		var death_animation := ""
		for animation_name in animation_player.get_animation_list():
			var normalized := str(animation_name).to_lower()
			if normalized.contains("death") or normalized.contains("die") or normalized.contains("fall"):
				death_animation = str(animation_name)
				break
		if not death_animation.is_empty():
			animation_player.play(death_animation)
		else:
			_model_root.rotation.z = PI * 0.5
	else:
		rotation.z = PI * 0.5
		_model_root.rotation.z = 0.0 if _model_root != null else 0.0
	if world_context != null and world_context.has_method("spawn_resource_pickup"):
		for index in range(RAW_MEAT_DROP_COUNT):
			var offset := Vector3(rng.randf_range(-1.2, 1.2), 0.12, rng.randf_range(-1.2, 1.2))
			world_context.call("spawn_resource_pickup", "raw_meat", global_position + offset)
		add_to_group("dead_wildlife")


func _create_body_collision() -> void:
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = BODY_RADIUS_METRES
	body_shape.height = BODY_LENGTH_METRES
	var collision := CollisionShape3D.new()
	collision.name = "BodyCollision"
	collision.shape = body_shape
	collision.position.y = 0.95
	collision.rotation.x = PI * 0.5
	add_child(collision)


func _create_model() -> void:
	var packed_scene := _load_model_scene()
	if packed_scene == null:
		push_error("Bison model could not be loaded from %s." % MODEL_PATH)
		return
	_model_root = packed_scene.instantiate() as Node3D
	if _model_root == null:
		push_error("Bison GLB did not instantiate a Node3D root.")
		return
	_model_root.name = "BisonModel"
	add_child(_model_root)
	var players := _model_root.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		animation_player = players[0] as AnimationPlayer
		_resolve_animations()


func _resolve_animations() -> void:
	if animation_player == null:
		return
	var animation_names := animation_player.get_animation_list()
	for animation_name in animation_names:
		var normalized := str(animation_name).to_lower()
		if walk_animation.is_empty() and (normalized.contains("walk") or normalized.contains("run")):
			walk_animation = str(animation_name)
		if idle_animation.is_empty() and (normalized.contains("idle") or normalized.contains("stand")):
			idle_animation = str(animation_name)
	if walk_animation.is_empty() and not animation_names.is_empty():
		walk_animation = str(animation_names[0])


func _update_animation(moving: bool) -> void:
	if animation_player == null:
		return
	var desired_animation := walk_animation if moving else idle_animation
	if desired_animation.is_empty():
		if not moving:
			animation_player.stop()
		return
	if animation_player.current_animation != desired_animation:
		animation_player.play(desired_animation)


func _choose_new_target() -> void:
	var angle := rng.randf_range(0.0, TAU)
	var distance := rng.randf_range(3.5, WANDER_RADIUS_METRES)
	var center := _get_pack_center()
	target_position = center + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
	if world_context != null and world_context.has_method("get_terrain_height"):
		target_position.y = float(world_context.call("get_terrain_height", target_position.x, target_position.z))


func _get_pack_center() -> Vector3:
	if not is_inside_tree() or pack_group_name.is_empty():
		return pack_center
	var members := get_tree().get_nodes_in_group(pack_group_name)
	if members.is_empty():
		return pack_center
	var total := Vector3.ZERO
	var count := 0
	for member_variant in members:
		var member := member_variant as Node3D
		if member == null or not is_instance_valid(member):
			continue
		total += member.global_position
		count += 1
	return total / float(count) if count > 0 else pack_center


static func _load_model_scene() -> PackedScene:
	if _cached_model_scene != null:
		return _cached_model_scene
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(MODEL_PATH, state)
	if parse_error != OK:
		push_error("Could not parse bison GLB (GLTF error %d)." % parse_error)
		return null
	var source_scene := document.generate_scene(state) as Node3D
	if source_scene == null:
		push_error("Bison GLB did not generate a Node3D scene.")
		return null
	var packed := PackedScene.new()
	var pack_error := packed.pack(source_scene)
	source_scene.free()
	if pack_error != OK:
		push_error("Could not cache bison scene (pack error %d)." % pack_error)
		return null
	_cached_model_scene = packed
	return _cached_model_scene
