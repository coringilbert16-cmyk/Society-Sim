extends Node
## Compact world-time and simulation-speed controls.

var world: Node
var clock: Node
var temperature_label: Label
var time_label: Label
var speed_buttons: Dictionary = {}
var pause_button: Button


func configure(world_node: Node, clock_node: Node) -> void:
	world = world_node
	clock = clock_node


func _ready() -> void:
	# The controls must remain interactive while the simulation tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.name = "WorldClockCanvas"
	layer.layer = 20
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16.0, 16.0)
	panel.custom_minimum_size = Vector2(220.0, 0.0)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	time_label = Label.new()
	time_label.add_theme_font_size_override("font_size", 18)
	column.add_child(time_label)
	temperature_label = Label.new()
	column.add_child(temperature_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	column.add_child(row)
	for speed in [1.0, 2.0, 3.0]:
		var button := Button.new()
		button.text = "%dx" % int(speed)
		button.pressed.connect(_select_speed.bind(speed))
		row.add_child(button)
		speed_buttons[speed] = button
	pause_button = Button.new()
	pause_button.text = "Pause"
	pause_button.pressed.connect(_toggle_pause)
	row.add_child(pause_button)
	_update_display()


func _process(_delta: float) -> void:
	_update_display()


func _toggle_pause() -> void:
	if clock != null and is_instance_valid(clock):
		clock.call("toggle_paused")
	_update_display()


func _select_speed(speed: float) -> void:
	if clock != null and is_instance_valid(clock):
		clock.call("set_speed", speed)
	_update_display()


func _update_display() -> void:
	if clock == null or not is_instance_valid(clock) or time_label == null:
		return
	var day := int(clock.call("get_day_index")) + 1
	time_label.text = "Day %d  %s" % [day, str(clock.call("get_time_string"))]
	var temperature := float(world.call("get_ambient_temperature_c")) if world != null and is_instance_valid(world) else 0.0
	temperature_label.text = "Ambient: %.1f °C" % temperature
	if pause_button != null:
		pause_button.text = "Resume" if bool(clock.call("get_is_paused")) else "Pause"
	for speed in speed_buttons:
		var button := speed_buttons[speed] as Button
		if button != null:
			button.disabled = is_equal_approx(float(clock.call("get_speed")), float(speed))
