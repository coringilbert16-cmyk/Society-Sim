extends Node3D
## Manual visual test for primitive crafted items in Meeple hand sockets.
## Open this scene and press F6. All five Meeples are intentionally stationary.

const MeepleScript = preload("res://scripts/meeple.gd")

const DISPLAY_LAYOUT: Array[Dictionary] = [
	{
		"name": "Meeple 1",
		"inventory": {"rope": 1, "stone_axe": 1},
		"expected_items": ["rope", "stone_axe"],
		"label": "Left: Rope     Right: Stone Axe"
	},
	{
		"name": "Meeple 2",
		"inventory": {"stone_knife": 1, "stone_hammer": 1},
		"expected_items": ["stone_knife", "stone_hammer"],
		"label": "Left: Stone Knife     Right: Stone Hammer"
	},
	{
		"name": "Meeple 3",
		"inventory": {"woven_basket": 1, "torch": 1},
			"expected_items": ["woven_basket", "torch"],
		"label": "Left: Woven Basket     Right: Torch"
	},
	{
		"name": "Meeple 4",
		"inventory": {"stone_axe": 1, "stone_knife": 1},
		"expected_items": ["stone_axe", "stone_knife"],
		"label": "Left: Stone Knife     Right: Stone Axe"
	},
	{
		"name": "Meeple 5",
		"inventory": {"rope": 1, "sticks": 1},
		"expected_items": ["rope", "sticks"],
		"label": "Left: Rope     Right: Stick Bundle"
	}
]

const MEEPLE_SPACING := 3.4
const CAMERA_MOUSE_SENSITIVITY := 0.003
const CAMERA_MOVE_SPEED := 9.0
const CAMERA_ZOOM_STEP := 2.0
const CAMERA_MIN_DISTANCE := 5.0
const CAMERA_MAX_DISTANCE := 35.0

var _camera_pivot: Node3D
var _display_camera: Camera3D
var _camera_distance := 21.0
var _camera_look_active := false


func _ready() -> void:
	_create_display_environment()
	_spawn_display_meeples()


func _process(delta: float) -> void:
	if _camera_pivot == null or _display_camera == null:
		return

	var movement := Vector2.ZERO
	if Input.is_key_pressed(KEY_D):
		movement.x += 1.0
	if Input.is_key_pressed(KEY_A):
		movement.x -= 1.0
	if Input.is_key_pressed(KEY_S):
		movement.y += 1.0
	if Input.is_key_pressed(KEY_W):
		movement.y -= 1.0
	var move_direction := Vector3(movement.x, 0.0, movement.y)
	if move_direction.length_squared() > 1.0:
		move_direction = move_direction.normalized()

	var horizontal_direction := Vector3(move_direction.x, 0.0, move_direction.z)
	horizontal_direction = horizontal_direction.rotated(Vector3.UP, _camera_pivot.rotation.y)
	_camera_pivot.position += horizontal_direction * CAMERA_MOVE_SPEED * delta

	var vertical := 0.0
	if Input.is_key_pressed(KEY_E):
		vertical += 1.0
	if Input.is_key_pressed(KEY_Q):
		vertical -= 1.0
	_camera_pivot.position.y += vertical * CAMERA_MOVE_SPEED * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			_camera_look_active = mouse_button.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _camera_look_active else Input.MOUSE_MODE_VISIBLE
		elif mouse_button.pressed and _display_camera != null:
			if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
				_set_camera_distance(_camera_distance - CAMERA_ZOOM_STEP)
			elif mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_set_camera_distance(_camera_distance + CAMERA_ZOOM_STEP)
	elif event is InputEventMouseMotion and _camera_look_active and _camera_pivot != null:
		var motion := event as InputEventMouseMotion
		_camera_pivot.rotation.y -= motion.relative.x * CAMERA_MOUSE_SENSITIVITY
		_camera_pivot.rotation.x = clampf(
			_camera_pivot.rotation.x - motion.relative.y * CAMERA_MOUSE_SENSITIVITY,
			deg_to_rad(-80.0),
			deg_to_rad(35.0)
		)


func _set_camera_distance(distance: float) -> void:
	_camera_distance = clampf(distance, CAMERA_MIN_DISTANCE, CAMERA_MAX_DISTANCE)
	if _display_camera != null:
		_display_camera.position.z = _camera_distance


func _create_display_environment() -> void:
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.15, 0.18)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.82, 0.88)
	environment.ambient_light_energy = 0.85
	environment_node.environment = environment
	add_child(environment_node)

	var floor := MeshInstance3D.new()
	floor.name = "DisplayFloor"
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(22.0, 8.0)
	floor.mesh = floor_mesh
	floor.position = Vector3(0.0, -0.035, 0.0)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.28, 0.32, 0.29)
	floor_material.roughness = 1.0
	floor.material_override = floor_material
	add_child(floor)

	var key_light := DirectionalLight3D.new()
	key_light.name = "DisplayKeyLight"
	key_light.rotation_degrees = Vector3(-48.0, -24.0, 0.0)
	key_light.light_energy = 1.35
	add_child(key_light)

	_camera_pivot = Node3D.new()
	_camera_pivot.name = "DisplayCameraPivot"
	_camera_pivot.position = Vector3(0.0, 1.1, 0.0)
	_camera_pivot.rotation.x = deg_to_rad(-7.5)
	add_child(_camera_pivot)

	_display_camera = Camera3D.new()
	_display_camera.name = "DisplayCamera"
	_display_camera.fov = 38.0
	_display_camera.position = Vector3(0.0, 0.0, _camera_distance)
	_camera_pivot.add_child(_display_camera)
	_display_camera.current = true

	var title := Label3D.new()
	title.name = "TestTitle"
	title.text = "HANDHELD ITEM DISPLAY TEST"
	title.position = Vector3(0.0, 3.8, 0.0)
	title.font_size = 42
	title.pixel_size = 0.006
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.modulate = Color(0.96, 0.97, 0.91)
	title.outline_size = 8
	title.outline_modulate = Color(0.08, 0.09, 0.10)
	add_child(title)

	var note := Label3D.new()
	note.name = "TestNote"
	note.text = "Right-drag: look | WASD: move | Q/E: down/up | Wheel: zoom"
	note.position = Vector3(0.0, 3.35, 0.0)
	note.font_size = 24
	note.pixel_size = 0.006
	note.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	note.modulate = Color(0.86, 0.89, 0.88)
	note.outline_size = 5
	note.outline_modulate = Color(0.08, 0.09, 0.10)
	add_child(note)


func _spawn_display_meeples() -> void:
	# A lightweight world stub is sufficient: this scene presents existing
	# inventory items and deliberately does not run world simulation.
	var display_world := Node3D.new()
	display_world.name = "DisplayWorldStub"
	add_child(display_world)

	var all_slots_filled := true
	for index in range(DISPLAY_LAYOUT.size()):
		var layout: Dictionary = DISPLAY_LAYOUT[index]
		var meeple := MeepleScript.new() as Node3D
		meeple.name = "DisplayMeeple_%02d" % (index + 1)
		add_child(meeple)
		var spawn := Vector3((float(index) - 2.0) * MEEPLE_SPACING, 0.0, 0.0)
		meeple.call("setup", display_world, spawn, index)
		# The model faces local -Z; turn it toward the display camera at +Z.
		meeple.rotation.y = PI

		var profile: CharacterProfile = meeple.get("character_profile") as CharacterProfile
		var starting_inventory: Dictionary = layout["inventory"]
		profile.inventory = starting_inventory.duplicate(true)
		profile.last_crafted_item_id = ""
		meeple.call("refresh_held_item")
		meeple.call("stop_moving")
		# Freeze the Meeple simulation after setup while leaving child visuals
		# (including the torch AnimationPlayer) active.
		meeple.set_process(false)
		meeple.set_physics_process(false)
		meeple.process_mode = Node.PROCESS_MODE_DISABLED

		var controller := meeple.get("handheld_item_controller") as Node
		var actual_items: PackedStringArray = controller.call("get_held_item_ids")
		actual_items.sort()
		var expected_items := PackedStringArray(layout["expected_items"])
		expected_items.sort()
		var occupied_hands: PackedStringArray = controller.call("get_occupied_hands")
		var visible_item_meshes := 0
		for held_record in controller.get("held_items").values():
			var held_visual := held_record.get("visual") as Node3D
			if held_visual == null or not held_visual.is_visible_in_tree():
				continue
			visible_item_meshes += held_visual.find_children("*", "MeshInstance3D", true, false).size()
		if actual_items != expected_items or occupied_hands != PackedStringArray(["left", "right"]) or visible_item_meshes == 0:
			all_slots_filled = false
			push_error("%s hand setup mismatch. Items=%s hands=%s visible_meshes=%d" % [
				layout["name"], str(actual_items), str(occupied_hands), visible_item_meshes
			])

		var label := Label3D.new()
		label.name = "ItemLabel_%02d" % (index + 1)
		label.text = "%s\n%s" % [layout["name"], layout["label"]]
		label.position = spawn + Vector3(0.0, 2.65, 0.0)
		label.font_size = 25
		label.pixel_size = 0.006
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(0.96, 0.97, 0.91)
		label.outline_size = 6
		label.outline_modulate = Color(0.08, 0.09, 0.10)
		add_child(label)

	if all_slots_filled:
		print("HANDHELD_ITEM_DISPLAY_TEST_READY: 5 stationary Meeples, all 10 hand slots occupied.")
	else:
		get_tree().quit(1)
