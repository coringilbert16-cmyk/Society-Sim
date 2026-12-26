extends Node3D
## Attach to the root of an inherited scene made from campfire.glb.
## Plays the fire loop, adds a flickering light, and can put the fire out.

@export var lit := true: set = set_lit
@export var light_energy := 1.6

var _anim: AnimationPlayer
var _light: OmniLight3D
var _time := 0.0

func _ready() -> void:
	var animation_players := find_children("*", "AnimationPlayer", true, false)
	if not animation_players.is_empty():
		_anim = animation_players[0] as AnimationPlayer
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.45, 0)
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.omni_range = 5.0
	add_child(_light)
	set_lit(lit)


func _process(delta: float) -> void:
	if not lit or _light == null:
		return
	_time += delta
	_light.light_energy = light_energy * (1.0 + 0.12 * sin(_time * 11.0) + 0.08 * sin(_time * 23.0))


func set_lit(value: bool) -> void:
	lit = value
	if not is_node_ready():
		return
	for group_name in ["Flames", "Embers", "Coals"]:
		var group_node := find_child(group_name, true, false)
		if group_node is Node3D:
			(group_node as Node3D).visible = lit
	if _light != null:
		_light.visible = lit
	set_process(lit)
	if _anim == null:
		return
	if lit:
		var clips := _anim.get_animation_list()
		if clips.is_empty():
			return
		var clip := clips[0]
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_anim.play(clip)
	else:
		_anim.stop()
