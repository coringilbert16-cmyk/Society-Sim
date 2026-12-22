extends RefCounted
## Shared, immutable geometry and materials for repeated environment object types.
## Per-instance state belongs to scene nodes; meshes/materials are built once.

var _tree_mesh: ArrayMesh
var _bush_mesh: ArrayMesh
var _berry_mesh: SphereMesh
var _rock_mesh: BoxMesh
var _voxel_material: StandardMaterial3D
var _berry_material: StandardMaterial3D
var _rock_material: StandardMaterial3D
var _materials_by_color: Dictionary = {}


func get_tree_mesh() -> ArrayMesh:
	if _tree_mesh != null:
		return _tree_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in range(10):
		_add_voxel_block(surface, Vector3(0.0, 0.2 + float(y) * 0.38, 0.0), Vector3(0.42, 0.42, 0.42), Color(0.34, 0.20, 0.11))
	for branch in range(4):
		var angle := float(branch) * PI * 0.5
		var offset := Vector3(cos(angle) * 0.42, 2.5 + float(branch % 2) * 0.35, sin(angle) * 0.42)
		_add_voxel_block(surface, offset, Vector3(0.38, 0.38, 0.38), Color(0.38, 0.23, 0.12))
	for layer in range(5):
		var y := 2.7 + float(layer) * 0.48
		var extent := 2 - int(absf(float(layer) - 2.0) * 0.5)
		for ix in range(-extent, extent + 1):
			for iz in range(-extent, extent + 1):
				if absf(float(ix)) + absf(float(iz)) > float(extent * 2) - 0.5:
					continue
				if (ix * 7 + iz * 11 + layer * 5) % 7 == 0:
					continue
				var color := Color(0.16, 0.42, 0.18) if posmod(ix + iz + layer, 3) == 0 else Color(0.24, 0.53, 0.21)
				_add_voxel_block(surface, Vector3(float(ix) * 0.58, y, float(iz) * 0.58), Vector3.ONE * 0.62, color)
	surface.generate_normals()
	_tree_mesh = surface.commit()
	return _tree_mesh


func get_bush_mesh() -> ArrayMesh:
	if _bush_mesh != null:
		return _bush_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_colors := [Color(0.19, 0.43, 0.16), Color(0.25, 0.53, 0.19), Color(0.32, 0.59, 0.22)]
	for layer in range(4):
		var y := 0.25 + float(layer) * 0.35
		for ix in range(-2, 3):
			for iz in range(-2, 3):
				if absf(float(ix)) + absf(float(iz)) > (4.0 if layer < 2 else 3.0):
					continue
				var center := Vector3(float(ix) * 0.32, y, float(iz) * 0.32)
				var color: Color = leaf_colors[posmod(ix * 3 + iz * 5 + layer, leaf_colors.size())]
				_add_voxel_block(surface, center, Vector3.ONE * 0.34, color)
	surface.generate_normals()
	_bush_mesh = surface.commit()
	return _bush_mesh


func get_berry_mesh() -> SphereMesh:
	if _berry_mesh == null:
		_berry_mesh = SphereMesh.new()
		_berry_mesh.radius = 0.09
		_berry_mesh.height = 0.18
	return _berry_mesh


func get_rock_mesh() -> BoxMesh:
	if _rock_mesh == null:
		_rock_mesh = BoxMesh.new()
		_rock_mesh.size = Vector3.ONE
	return _rock_mesh


func get_voxel_material() -> StandardMaterial3D:
	if _voxel_material == null:
		_voxel_material = StandardMaterial3D.new()
		_voxel_material.vertex_color_use_as_albedo = true
		_voxel_material.roughness = 1.0
		_voxel_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _voxel_material


func get_berry_material() -> StandardMaterial3D:
	if _berry_material == null:
		_berry_material = get_material(Color(0.58, 0.10, 0.24))
	return _berry_material


func get_rock_material() -> StandardMaterial3D:
	if _rock_material == null:
		_rock_material = get_material(Color(0.43, 0.46, 0.45))
	return _rock_material


func get_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _materials_by_color.has(key):
		return _materials_by_color[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	_materials_by_color[key] = material
	return material


func _add_voxel_block(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p000 := center + Vector3(-h.x, -h.y, -h.z)
	var p001 := center + Vector3(-h.x, -h.y, h.z)
	var p010 := center + Vector3(-h.x, h.y, -h.z)
	var p011 := center + Vector3(-h.x, h.y, h.z)
	var p100 := center + Vector3(h.x, -h.y, -h.z)
	var p101 := center + Vector3(h.x, -h.y, h.z)
	var p110 := center + Vector3(h.x, h.y, -h.z)
	var p111 := center + Vector3(h.x, h.y, h.z)
	_add_colored_quad(surface, p001, p101, p111, p011, color)
	_add_colored_quad(surface, p100, p000, p010, p110, color * 0.78)
	_add_colored_quad(surface, p000, p001, p011, p010, color * 0.88)
	_add_colored_quad(surface, p101, p100, p110, p111, color * 0.72)
	_add_colored_quad(surface, p010, p011, p111, p110, color * 1.08)
	_add_colored_quad(surface, p000, p100, p101, p001, color * 0.68)


func _add_colored_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.add_vertex(d)
