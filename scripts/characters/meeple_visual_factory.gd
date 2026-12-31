extends RefCounted

const MEEPLE_SCENE_PATH := "res://blender/Meeple/meeple_holding.glb"


func create_visual() -> Dictionary:
	var visual: Node3D = _load_meeple_glb_directly(MEEPLE_SCENE_PATH)
	if visual == null and ResourceLoader.exists(MEEPLE_SCENE_PATH):
		var meeple_scene := load(MEEPLE_SCENE_PATH) as PackedScene
		if meeple_scene != null:
			visual = meeple_scene.instantiate() as Node3D
	var model_source := "blender_glb"
	var mesh_count := 0
	if visual != null:
		mesh_count = _count_renderable_meshes(visual)
		if mesh_count == 0:
			push_error("Meeple GLB loaded but contains no MeshInstance3D geometry: %s" % MEEPLE_SCENE_PATH)
			visual.free()
			visual = null
	if visual == null:
		model_source = "fallback"
		visual = _create_fallback_appearance()
		if visual == null:
			push_error("Meeple fallback appearance could not be created.")
			return {"visual": null, "source": model_source, "mesh_count": 0, "has_skeleton": false}
		mesh_count = _count_renderable_meshes(visual)
		push_warning("Meeple GLB was not instantiated; using fallback. path=%s exists=%s" % [
			MEEPLE_SCENE_PATH,
			str(ResourceLoader.exists(MEEPLE_SCENE_PATH))
		])
	else:
		visual.name = "MeepleVisual"
		visual.scale = Vector3.ONE * 0.7
		visual.position = Vector3.ZERO

	if model_source == "blender_glb":
		visual.set_script(load("res://scripts/characters/meeple_holding_rig_adapter.gd"))

	# Imported scenes can contain hidden nodes inherited from the source file.
	# Explicitly enable the complete visual hierarchy before returning it.
	_force_visual_hierarchy_visible(visual)
	_force_visual_hierarchy_unshaded(visual)
	mesh_count = _count_renderable_meshes(visual)
	return {
		"visual": visual,
		"source": model_source,
		"mesh_count": mesh_count,
		"has_skeleton": _find_skeleton(visual) != null
	}


func _load_meeple_glb_directly(path: String) -> Node3D:
	# Load the committed GLB through Godot's runtime glTF parser. This avoids
	# depending on an editor-generated .godot/imported cache being present.
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var parse_error: Error = gltf_document.append_from_file(path, gltf_state)
	if parse_error != OK:
		push_warning("Direct Meeple GLB parsing failed: %s (error %d)" % [path, parse_error])
		return null
	var generated_scene := gltf_document.generate_scene(gltf_state)
	if generated_scene == null:
		push_warning("Direct Meeple GLB parsing produced no scene: %s" % path)
		return null
	return generated_scene as Node3D


func _count_renderable_meshes(root: Node) -> int:
	var count := 0
	for candidate in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			count += 1
	return count


func _force_visual_hierarchy_visible(root: Node) -> void:
	if root is VisualInstance3D:
		(root as VisualInstance3D).visible = true
	for child in root.get_children():
		_force_visual_hierarchy_visible(child)


func _force_visual_hierarchy_unshaded(root: Node) -> void:
	var mesh_instance := root as MeshInstance3D
	if mesh_instance != null and mesh_instance.mesh != null:
		if mesh_instance.material_override is StandardMaterial3D:
			var override_material := (mesh_instance.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			override_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh_instance.material_override = override_material
		else:
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var active_material := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
				if active_material == null:
					continue
				var unshaded_material := active_material.duplicate() as StandardMaterial3D
				unshaded_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mesh_instance.set_surface_override_material(surface_index, unshaded_material)
	for child in root.get_children():
		_force_visual_hierarchy_unshaded(child)


func _create_fallback_appearance() -> Node3D:
	var visual := Node3D.new()
	visual.name = "MeepleVisual"

	var body := MeshInstance3D.new()
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.34
	body_mesh.bottom_radius = 0.22
	body_mesh.height = 1.25
	body_mesh.radial_segments = 8
	body.mesh = body_mesh
	body.position.y = 0.92
	body.material_override = _material(Color(0.22, 0.48, 0.72))
	visual.add_child(body)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.43
	head_mesh.height = 0.78
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	head.mesh = head_mesh
	head.position.y = 1.86
	head.material_override = _material(Color(0.86, 0.68, 0.49))
	visual.add_child(head)

	for side in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var arm_mesh := CylinderMesh.new()
		arm_mesh.top_radius = 0.11
		arm_mesh.bottom_radius = 0.13
		arm_mesh.height = 0.78
		arm_mesh.radial_segments = 6
		arm.mesh = arm_mesh
		arm.position = Vector3(side * 0.43, 1.12, 0.0)
		arm.rotation.z = side * deg_to_rad(-18.0)
		arm.material_override = _material(Color(0.86, 0.68, 0.49))
		visual.add_child(arm)

	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.045
		eye_mesh.height = 0.09
		eye_mesh.radial_segments = 6
		eye_mesh.rings = 3
		eye.mesh = eye_mesh
		eye.position = Vector3(side * 0.15, 1.94, -0.365)
		eye.material_override = _material(Color(0.08, 0.07, 0.06))
		visual.add_child(eye)

	return visual


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
