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
	else:
		_create_configured_visual()


func _create_configured_visual() -> void:
	var model_path := str(configuration.get("model_path", "")).strip_edges()
	if model_path.is_empty():
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(model_path, state)
	if parse_error != OK:
		push_error("Could not load crafted model %s (GLTF error %d)." % [model_path, parse_error])
		return
	for gltf_node in state.get_nodes():
		_sanitize_gltf_node_transform(gltf_node)
	var visual := document.generate_scene(state) as Node3D
	if visual == null:
		push_error("Crafted model %s did not generate a Node3D scene." % model_path)
		return
	_repair_degenerate_visual_transforms(visual)
	visual.name = "CraftedVisual"
	add_child(visual)


func _create_campfire_visual() -> void:
	const CAMPFIRE_MODEL_PATH := "res://blender/campfire/campfire.glb"
	const CAMPFIRE_SCRIPT_PATH := "res://blender/campfire/campfire.gd"
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(CAMPFIRE_MODEL_PATH, state)
	if parse_error != OK:
		push_error("Could not load campfire model (GLTF error %d)." % parse_error)
		return
	# GLTFNode.rotation and GLTFNode.scale are derived from xform. Reading
	# either property on a singular source basis asks Godot to decompose a
	# zero basis into a quaternion, which raises before generate_scene().
	# Inspect and repair the raw transform first, without touching those getters.
	for gltf_node in state.get_nodes():
		_sanitize_gltf_node_transform(gltf_node)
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


func _sanitize_gltf_node_transform(gltf_node: GLTFNode) -> void:
	var node_transform: Transform3D = gltf_node.xform
	if absf(node_transform.basis.determinant()) < 0.000001:
		push_warning("Crafted GLB contained a degenerate source transform on %s; restored a valid basis." % gltf_node.original_name)
		node_transform.basis = Basis.IDENTITY
	gltf_node.xform = node_transform
