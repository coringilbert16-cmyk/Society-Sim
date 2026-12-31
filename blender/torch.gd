extends Node3D
## Attach to the root of an inherited scene made from torch.glb.
## Plays the fire loop, adds a flickering light, and can put the torch out.

@export var lit := true: set = set_lit
@export var light_energy := 1.3

var _anim: AnimationPlayer
var _light: OmniLight3D
var _time := 0.0

func _ready() -> void:
	_anim = find_children("*", "AnimationPlayer", true, false)[0]
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.62, 0)
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.omni_range = 3.0
	_light.omni_attenuation = 1.0
	add_child(_light)
	set_lit(lit)

func _process(delta: float) -> void:
	_time += delta
	_light.light_energy = light_energy * (1.0 + 0.12 * sin(_time * 11.0) + 0.08 * sin(_time * 23.0))

func set_lit(value: bool) -> void:
	lit = value
	if not is_node_ready():
		return
	for group in ["Flames", "Embers"]:
		(find_child(group, true, false) as Node3D).visible = lit
	_light.visible = lit
	set_process(lit)
	if lit:
		var clip := _anim.get_animation_list()[0]
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_anim.play(clip)
	else:
		_anim.stop()
