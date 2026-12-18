extends Node3D

const VisionScript = preload("res://scripts/characters/vision.gd")

var vision: Node3D
var world: Node3D
var character_state: CharacterState
var character_profile: CharacterProfile
var wander_target := Vector3.ZERO
var wander_clock := 0.0
var walk_speed := 2.0
var villager_id := 0

func setup(world_node: Node3D, spawn: Vector3, id: int) -> void:
	add_to_group("perceivable")
	world = world_node
	villager_id = id
	position = spawn
	walk_speed = 1.5 + float(id % 5) * 0.16
	character_state = CharacterState.new()
	character_profile = CharacterProfile.new()
	character_profile.character_id = "meeple_%02d" % (id + 1)
	character_profile.display_name = "Meeple %02d" % (id + 1)
	set_meta("object_type_id", "meeple")
	set_meta("discovery_instance_id", character_profile.character_id)
	set_meta("observation_data", {"visible_form": "A living individual"})
	_create_appearance()
	vision = VisionScript.new() as Node3D
	vision.name = "Vision"
	add_child(vision)
	_choose_new_target()


func _process(delta: float) -> void:
	character_state.advance_time(delta)
	wander_clock -= delta
	if wander_clock <= 0.0 or Vector2(position.x, position.z).distance_to(Vector2(wander_target.x, wander_target.z)) < 1.5:
		_choose_new_target()

	var direction := Vector3(wander_target.x - position.x, 0.0, wander_target.z - position.z)
	if direction.length() > 0.1:
		direction = direction.normalized()
		position.x += direction.x * walk_speed * delta
		position.z += direction.z * walk_speed * delta
		position.y = world.get_terrain_height(position.x, position.z)
		rotation.y = atan2(-direction.x, -direction.z)

	_record_visible_discoveries()


func _record_visible_discoveries() -> void:
	if vision == null or character_profile == null:
		return
	var registry := world.get("world_knowledge") as WorldKnowledge
	if registry == null:
		return
	var visible_objects: Array[Node3D] = vision.call("get_visible_objects")
	for object in visible_objects:
		registry.observe_object(character_profile, object)


func _choose_new_target() -> void:
	wander_clock = randf_range(3.0, 8.0)
	wander_target = Vector3(
		clampf(position.x + randf_range(-12.0, 12.0), -55.0, 55.0),
		0.0,
		clampf(position.z + randf_range(-10.0, 10.0), -27.0, 27.0)
	)


func _create_appearance() -> void:
	var clothing_colors := [
		Color(0.48, 0.24, 0.17),
		Color(0.25, 0.34, 0.48),
		Color(0.55, 0.43, 0.22),
		Color(0.32, 0.42, 0.31),
		Color(0.48, 0.36, 0.43),
		Color(0.62, 0.49, 0.34)
	]
	var clothing := _material(clothing_colors[villager_id % clothing_colors.size()])
	var skin := _material(Color(0.72, 0.53, 0.39).lerp(Color(0.36, 0.23, 0.17), float(villager_id % 4) / 5.0))
	var hair := _material(Color(0.16, 0.12, 0.09))

	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.38
	body_mesh.height = 1.35
	body.mesh = body_mesh
	body.material_override = clothing
	body.position.y = 0.88
	add_child(body)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.29
	head_mesh.height = 0.58
	head.mesh = head_mesh
	head.material_override = skin
	head.position.y = 1.78
	add_child(head)

	var hair_cap := MeshInstance3D.new()
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.30
	hair_mesh.height = 0.30
	hair_cap.mesh = hair_mesh
	hair_cap.material_override = hair
	hair_cap.position = Vector3(0.0, 1.99, -0.025)
	add_child(hair_cap)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
