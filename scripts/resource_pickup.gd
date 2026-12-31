extends Node3D

## A loose, individually collectible material piece.
## Sticks are selected from the interchangeable authored model set per pickup.

const STICK_MODEL_PATHS: Array[String] = [
	"res://blender/Sticks/stick_01.glb",
	"res://blender/Sticks/stick_02.glb",
	"res://blender/Sticks/stick_03.glb",
	"res://blender/Sticks/stick_04.glb",
	"res://blender/Sticks/stick_05.glb",
	"res://blender/Sticks/stick_06.glb"
]
const LOOSE_FIBER_MODEL_PATH := "res://blender/plant_fiber_loose.glb"
const BERRY_PILE_MODEL_PATH := "res://blender/berry_pile.glb"


func _ready() -> void:
	var material_id := str(get_meta("resource_material_id", "unknown"))
	var model_path := ""
	match material_id:
		"sticks":
			model_path = STICK_MODEL_PATHS[randi_range(0, STICK_MODEL_PATHS.size() - 1)]
		"plant_fiber":
			model_path = LOOSE_FIBER_MODEL_PATH
		"berries":
			model_path = BERRY_PILE_MODEL_PATH
		"wood":
			model_path = "res://blender/log.glb"
		"raw_meat":
			model_path = "res://blender/meat.glb"
		"stone_axe":
			model_path = "res://blender/stone_axe.glb"
		"stone_hammer":
			model_path = "res://blender/stone_hammer.glb"
		"stone_knife":
			model_path = "res://blender/stone_cleaver.glb"
		"stone_spear":
			model_path = "res://blender/stone_spear.glb"
		"torch":
			model_path = "res://blender/torch.glb"
		"woven_basket":
			model_path = "res://blender/woven_basket.glb"
		"sleeping_pad":
			model_path = "res://blender/sleeping_pad.glb"
		"rope":
			model_path = "res://blender/rope_bundle.glb"
		"stone", "stones":
			model_path = "res://blender/rocks/small/rock_01_small.glb"
	if not model_path.is_empty() and _add_gltf_model(model_path):
		return
	_add_fallback_visual(material_id)


func _add_gltf_model(path: String) -> bool:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var parse_error := document.append_from_file(path, state)
	if parse_error != OK:
		push_error("Could not load resource model %s (GLTF error %d)." % [path, parse_error])
		return false
	var model := document.generate_scene(state) as Node3D
	if model == null:
		push_error("Resource model %s did not generate a Node3D scene." % path)
		return false
	add_child(model)
	return true


func _add_fallback_visual(material_id: String) -> void:
	var visual := MeshInstance3D.new()
	var mesh: Mesh
	match material_id:
		"wood":
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.12
			log_mesh.bottom_radius = 0.12
			log_mesh.height = 0.8
			mesh = log_mesh
		"berries":
			var berry := SphereMesh.new()
			berry.radius = 0.12
			berry.height = 0.24
			mesh = berry
		_:
			var piece := SphereMesh.new()
			piece.radius = 0.12
			piece.height = 0.24
			mesh = piece
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	match material_id:
		"wood": material.albedo_color = Color(0.38, 0.23, 0.12)
		"berries": material.albedo_color = Color(0.58, 0.10, 0.24)
		_: material.albedo_color = Color(0.45, 0.45, 0.45)
	material.roughness = 1.0
	visual.material_override = material
	add_child(visual)
