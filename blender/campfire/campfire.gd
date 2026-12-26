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
	_repair_degenerate_ember_transform()
	_repair_degenerate_ember_animation_scale()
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


func _repair_degenerate_ember_transform() -> void:
	var ember := find_child("Ember_01", true, false) as Node3D
	if ember == null:
		return
	var safe_scale := ember.scale
	if is_zero_approx(safe_scale.x):
		safe_scale.x = 0.001
	if is_zero_approx(safe_scale.y):
		safe_scale.y = 0.001
	if is_zero_approx(safe_scale.z):
		safe_scale.z = 0.001
	if safe_scale != ember.scale:
		push_warning("Campfire GLB contained a zero-scale Ember_01 transform; corrected it before animation playback.")
		ember.scale = safe_scale


func _repair_degenerate_ember_animation_scale() -> void:
	if _anim == null:
		return
	for clip_name in _anim.get_animation_list():
		var animation := _anim.get_animation(clip_name)
		for track_index in range(animation.get_track_count()):
			var track_path := str(animation.track_get_path(track_index))
			if not track_path.contains("Ember_01") or not track_path.ends_with(":scale"):
				continue
			for key_index in range(animation.track_get_key_count(track_index)):
				var key_value: Variant = animation.track_get_key_value(track_index, key_index)
				if not key_value is Vector3:
					continue
				var safe_scale: Vector3 = key_value
				if is_zero_approx(safe_scale.x):
					safe_scale.x = 0.001
				if is_zero_approx(safe_scale.y):
					safe_scale.y = 0.001
				if is_zero_approx(safe_scale.z):
					safe_scale.z = 0.001
				if safe_scale != key_value:
					animation.track_set_key_value(track_index, key_index, safe_scale)
