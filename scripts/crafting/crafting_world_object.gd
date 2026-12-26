class_name CraftingWorldObject
extends Node3D

## Persistent, data-backed world-object projection. Visual behavior is supplied by
## the relevant feature later; this node establishes identity and state ownership.

var output_id: String = ""
var configuration: Dictionary = {}


func setup_from_record(record: Dictionary) -> void:
	var object_id := str(record.get("id", ""))
	output_id = str(record.get("output_id", ""))
	var stored_configuration: Variant = record.get("configuration", {})
	configuration = stored_configuration.duplicate(true) if stored_configuration is Dictionary else {}
	name = object_id
	position = record.get("position", Vector3.ZERO)
	set_meta("object_type_id", output_id)
	set_meta("discovery_instance_id", object_id)
	set_meta("crafting_output_id", output_id)
	set_meta("crafting_output_configuration", configuration.duplicate(true))
	set_meta("observation_data", {
		"visible_form": "A constructed " + output_id.replace("_", " "),
		"visual_hints": ["constructed", output_id]
	})
	add_to_group("perceivable")
	add_to_group("crafting_world_object")
	if output_id == "campfire":
		add_to_group("campfire")
		_create_campfire_visual()


func _create_campfire_visual() -> void:
	const CAMPFIRE_MODEL_PATH := "res://blender/campfire/campfire.glb"
	const CAMPFIRE_SCRIPT_PATH := "res://blender/campfire/campfire.gd"
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(CAMPFIRE_MODEL_PATH, state)
	if parse_error != OK:
		push_error("Could not load campfire model (GLTF error %d)." % parse_error)
		return
	# Validate source GLTF quaternions before Godot converts them into Basis
	# values during generate_scene(). A zero quaternion becomes a zero Basis,
	# which fails before a post-instantiation transform repair can run.
	for gltf_node in state.get_nodes():
		if gltf_node.rotation.length_squared() < 0.000001:
			push_warning("Campfire GLB contained a zero rotation quaternion on %s; using identity rotation." % gltf_node.name)
			gltf_node.rotation = Quaternion.IDENTITY
		else:
			gltf_node.rotation = gltf_node.rotation.normalized()
		if is_zero_approx(gltf_node.scale.x):
			gltf_node.scale.x = 0.001
		if is_zero_approx(gltf_node.scale.y):
			gltf_node.scale.y = 0.001
		if is_zero_approx(gltf_node.scale.z):
			gltf_node.scale.z = 0.001
	var visual := document.generate_scene(state) as Node3D
	if visual == null:
		push_error("Campfire GLB did not generate a Node3D scene.")
		return
	var fire_script := load(CAMPFIRE_SCRIPT_PATH) as Script
	if fire_script == null:
		push_error("Campfire animation script could not be loaded.")
		visual.free()
		return
	_repair_degenerate_visual_transforms(visual)
	visual.set_script(fire_script)
	visual.set("lit", str(configuration.get("initial_state", "ignited")) == "ignited")
	visual.name = "CampfireVisual"
	add_child(visual)



func _repair_degenerate_visual_transforms(visual: Node3D) -> void:
	var nodes: Array[Node] = [visual]
	nodes.append_array(visual.find_children("*", "Node3D", true, false))
	for candidate in nodes:
		var node := candidate as Node3D
		if node == null:
			continue
		var node_transform := node.transform
		if absf(node_transform.basis.determinant()) < 0.000001:
			push_warning("Crafted world object contained a degenerate visual transform on %s; restored a valid basis." % node.name)
			node_transform.basis = Basis.IDENTITY
			node.transform = node_transform
