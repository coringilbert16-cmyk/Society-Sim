extends Node

const INITIAL_CAMERA_POSITION := Vector3(0.0, 78.0, 105.0)
const CAMERA_MOVE_SPEED := 48.0
const CAMERA_ROTATE_SPEED := 1.4
const MOUSE_LOOK_SENSITIVITY := 0.005
const MIN_CAMERA_DISTANCE := 75.0
const MAX_CAMERA_DISTANCE := 900.0
const MIN_CAMERA_PITCH := -1.35
const MAX_CAMERA_PITCH := 1.35
const CAMERA_ZOOM_STEP := 24.0

var camera_rig: Node3D
var camera_pivot: Node3D
var world_camera: Camera3D
var terrain_height_callback: Callable
var world_half_width: float
var world_half_length: float
var camera_dragging: bool = false
var camera_pitch: float = 0.0
var camera_distance: float = 132.0
var follow_target: Node3D
var follow_offset := Vector3.ZERO


func setup(
	terrain_height: Callable,
	half_width: float,
	half_length: float
) -> void:
	terrain_height_callback = terrain_height
	world_half_width = half_width
	world_half_length = half_length

	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	# The rig is positioned at the camera itself, so yaw rotates in place
	# instead of orbiting the world or making the map appear to spin.
	camera_rig.top_level = true
	camera_rig.global_position = INITIAL_CAMERA_POSITION

	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_rig.add_child(camera_pivot)

	world_camera = Camera3D.new()
	world_camera.name = "WorldCamera"
	world_camera.position = Vector3.ZERO
	world_camera.fov = 48.0
	# Keep the camera at the rig's elevated world position. look_at_from_position()
	# would move this child camera to the world origin, below the terrain surface.
	# Attach the camera first so look_at() uses its final world position.
	# Calling look_at() before parenting aims from the origin and can point the
	# elevated camera away from the Meeples and terrain.
	camera_pivot.add_child(world_camera)
	world_camera.look_at(Vector3(0.0, 12.0, 0.0), Vector3.UP)
	world_camera.current = true


func get_camera() -> Camera3D:
	return world_camera


func follow_meeple(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		clear_follow_target()
		return
	follow_target = target
	follow_offset = camera_rig.global_position - target.global_position


func clear_follow_target() -> void:
	follow_target = null
	follow_offset = Vector3.ZERO


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			camera_dragging = mouse_button.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if camera_dragging else Input.MOUSE_MODE_VISIBLE
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera(-CAMERA_ZOOM_STEP)
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera(CAMERA_ZOOM_STEP)
	elif event is InputEventMouseMotion and camera_dragging:
		var mouse_motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-mouse_motion.relative.x * MOUSE_LOOK_SENSITIVITY)
		camera_pitch = clampf(camera_pitch - mouse_motion.relative.y * MOUSE_LOOK_SENSITIVITY, MIN_CAMERA_PITCH, MAX_CAMERA_PITCH)
		camera_pivot.rotation.x = camera_pitch


func _zoom_camera(amount: float) -> void:
	camera_distance = clampf(camera_distance + amount, MIN_CAMERA_DISTANCE, MAX_CAMERA_DISTANCE)
	camera_rig.global_position += world_camera.global_basis * Vector3(0.0, 0.0, amount)
	if follow_target != null and is_instance_valid(follow_target):
		follow_offset = camera_rig.global_position - follow_target.global_position


func _process(delta: float) -> void:
	if camera_rig == null or world_camera == null:
		return
	var movement := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		movement.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		movement.z += 1.0
	if Input.is_key_pressed(KEY_A):
		movement.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		movement.x += 1.0
	if movement.length_squared() > 0.0:
		movement = movement.normalized()
		camera_rig.global_position += camera_rig.global_basis * Vector3(movement.x, 0.0, movement.z) * CAMERA_MOVE_SPEED * delta
	if Input.is_key_pressed(KEY_PAGEUP):
		camera_rig.position.y += CAMERA_MOVE_SPEED * delta
	if Input.is_key_pressed(KEY_PAGEDOWN):
		camera_rig.position.y -= CAMERA_MOVE_SPEED * delta
	var rotation_input := 0.0
	if Input.is_key_pressed(KEY_Q):
		rotation_input += 1.0
	if Input.is_key_pressed(KEY_E):
		rotation_input -= 1.0
	if rotation_input != 0.0:
		var rotation_amount := rotation_input * CAMERA_ROTATE_SPEED * delta
		if follow_target != null and is_instance_valid(follow_target):
			# While locked, orbit the rig around the target and rotate the rig
			# by the same amount so the camera continues looking at the target.
			var target_position := follow_target.global_position
			var target_relative_position := camera_rig.global_position - target_position
			camera_rig.global_position = target_position + target_relative_position.rotated(Vector3.UP, rotation_amount)
			camera_rig.rotate_y(rotation_amount)
			follow_offset = camera_rig.global_position - target_position
		else:
			# Without a lock target, retain the existing in-place yaw behavior.
			camera_rig.rotate_y(rotation_amount)

	var camera_position: Vector3 = world_camera.global_position
	var ground_height := float(terrain_height_callback.call(camera_position.x, camera_position.z))
	if camera_position.y < ground_height + 3.0:
		camera_rig.global_position.y += ground_height + 3.0 - camera_position.y
	if world_half_width > 0.0:
		camera_rig.position.x = clampf(camera_rig.position.x, -world_half_width + 8.0, world_half_width - 8.0)
	if world_half_length > 0.0:
		camera_rig.position.z = clampf(camera_rig.position.z, -world_half_length + 8.0, world_half_length - 8.0)
	if follow_target != null:
		if not is_instance_valid(follow_target):
			clear_follow_target()
		else:
			var follow_destination := follow_target.global_position + follow_offset
			var follow_weight := 1.0 - exp(-8.0 * delta)
			camera_rig.global_position = camera_rig.global_position.lerp(follow_destination, follow_weight)
