class_name CraftingItemVisualFactory
extends RefCounted

## Creates portable crafted-item visuals from recipe output configuration.
## Inventory quantities and ownership remain separate from their visual instances.


func create_visual(configuration: Dictionary) -> Dictionary:
	var model_path := str(configuration.get("model_path", "")).strip_edges()
	if model_path.is_empty():
		return {"success": false, "error": "Crafted item configuration has no model_path."}
	if not ResourceLoader.exists(model_path):
		return {"success": false, "error": "Crafted item model does not exist: %s" % model_path}

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(model_path, state)
	if parse_error != OK:
		return {"success": false, "error": "Could not parse crafted item model %s (GLTF error %d)." % [model_path, parse_error]}
	for gltf_node in state.get_nodes():
		_sanitize_gltf_node_transform(gltf_node)

	var visual := document.generate_scene(state) as Node3D
	if visual == null:
		return {"success": false, "error": "Crafted item model did not generate a Node3D scene: %s" % model_path}
	_repair_degenerate_visual_transforms(visual)
	visual.name = "CraftedItemVisual"

	var mesh_count := 1 if visual is MeshInstance3D and (visual as MeshInstance3D).mesh != null else 0
	mesh_count += visual.find_children("*", "MeshInstance3D", true, false).size()
	if mesh_count == 0:
		visual.free()
		return {"success": false, "error": "Crafted item model contains no MeshInstance3D geometry: %s" % model_path}

	var animation_player: AnimationPlayer
	var animation_name := ""
	if bool(configuration.get("play_animation", false)):
		var players := visual.find_children("*", "AnimationPlayer", true, false)
		if players.is_empty():
			visual.free()
			return {"success": false, "error": "Animated crafted item has no AnimationPlayer: %s" % model_path}
		animation_player = players[0] as AnimationPlayer
		var requested_animation := str(configuration.get("animation_name", "")).strip_edges()
		var animation_names := animation_player.get_animation_list()
		if requested_animation.is_empty():
			if animation_names.is_empty():
				visual.free()
				return {"success": false, "error": "Animated crafted item contains no animation clips: %s" % model_path}
			animation_name = animation_names[0]
		elif animation_names.has(requested_animation):
			animation_name = requested_animation
		else:
			visual.free()
			return {"success": false, "error": "Animation '%s' was not found in %s." % [requested_animation, model_path]}
		var animation := animation_player.get_animation(animation_name)
		if bool(configuration.get("loop_animation", true)):
			animation.loop_mode = Animation.LOOP_LINEAR
		animation_player.play(animation_name)

	return {
		"success": true,
		"visual": visual,
		"model_path": model_path,
		"mesh_count": mesh_count,
		"animation_player": animation_player,
		"animation_name": animation_name
	}


func _sanitize_gltf_node_transform(gltf_node: GLTFNode) -> void:
	var node_transform: Transform3D = gltf_node.xform
	if absf(node_transform.basis.determinant()) < 0.000001:
		push_warning("Crafted item GLB contained a degenerate source transform on %s; restored a valid basis." % gltf_node.original_name)
		node_transform.basis = Basis.IDENTITY
	gltf_node.xform = node_transform


func _repair_degenerate_visual_transforms(visual: Node3D) -> void:
	var nodes: Array[Node] = [visual]
	nodes.append_array(visual.find_children("*", "Node3D", true, false))
	for candidate in nodes:
		var node := candidate as Node3D
		if node == null:
			continue
		var node_transform := node.transform
		if absf(node_transform.basis.determinant()) < 0.000001:
			push_warning("Crafted item model contained a degenerate visual transform on %s; restored a valid basis." % node.name)
			node_transform.basis = Basis.IDENTITY
			node.transform = node_transform
