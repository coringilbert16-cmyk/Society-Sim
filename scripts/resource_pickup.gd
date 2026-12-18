extends Node3D

## A loose, individually collectible material piece.

func _ready() -> void:
	var material_id := str(get_meta("resource_material_id", "unknown"))
	var visual := MeshInstance3D.new()
	var mesh: Mesh
	match material_id:
		"sticks":
			var stick_mesh := CylinderMesh.new()
			stick_mesh.top_radius = 0.045
			stick_mesh.bottom_radius = 0.045
			stick_mesh.height = 0.75
			mesh = stick_mesh
		"wood":
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.12
			log_mesh.bottom_radius = 0.12
			log_mesh.height = 0.8
			mesh = log_mesh
		"plant_fiber":
			var fiber := BoxMesh.new()
			fiber.size = Vector3(0.22, 0.12, 0.22)
			mesh = fiber
		_:
			var piece := SphereMesh.new()
			piece.radius = 0.12
			piece.height = 0.24
			mesh = piece
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	match material_id:
		"sticks", "wood": material.albedo_color = Color(0.38, 0.23, 0.12)
		"plant_fiber": material.albedo_color = Color(0.65, 0.57, 0.34)
		"berries": material.albedo_color = Color(0.58, 0.10, 0.24)
		_: material.albedo_color = Color(0.45, 0.45, 0.45)
	material.roughness = 1.0
	visual.material_override = material
	add_child(visual)
