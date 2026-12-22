extends RefCounted
## Creates and restores environment scene projections from deterministic records.
## The world-state store remains authoritative; this factory owns node construction.

const BerryBushScript = preload("res://scripts/berry_bush.gd")
const ResourcePickupScript = preload("res://scripts/resource_pickup.gd")
const WorldEnvironmentLibraryScript = preload("res://scripts/world_environment_library.gd")

var world_state_store: Node
var environment_library: RefCounted


func configure(state_store: Node) -> void:
	world_state_store = state_store
	environment_library = WorldEnvironmentLibraryScript.new()


func create_environment_object(parent: Node3D, record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	var object_type := str(record.get("type", ""))
	var at: Vector3 = record.get("position", Vector3.ZERO)
	match object_type:
		"berry_bush":
			return _create_berry_bush(parent, object_id, at)
		"tree":
			return _create_tree(parent, object_id, at, float(record.get("scale", 1.0)))
		"rock":
			return _create_rock(parent, object_id, at, record)
	return null


func _create_berry_bush(parent: Node3D, object_id: String, at: Vector3) -> Node3D:
	var bush := Node3D.new()
	bush.set_script(BerryBushScript)
	bush.set("berries_remaining", 9)
	bush.name = object_id
	bush.set_meta("object_type_id", "berry_bush")
	bush.set_meta("discovery_instance_id", object_id)
	bush.set_meta("observation_data", {"visible_form": "A leafy shrub bearing small red fruits", "visual_hints": ["leafy", "woody"]})
	bush.set_meta("break_yields", {"plant_fiber": 2, "sticks": 3})
	bush.set_meta("break_stage", "intact")
	bush.position = at
	if not _restore_object_state(bush, object_id):
		bush.free()
		return null
	bush.add_to_group("perceivable")
	parent.add_child(bush)
	_add_voxel_bush(bush)
	return bush


func _create_tree(parent: Node3D, object_id: String, at: Vector3, scale_factor: float) -> Node3D:
	var tree := Node3D.new()
	tree.name = object_id
	tree.add_to_group("perceivable")
	tree.set_meta("object_type_id", "tree")
	tree.set_meta("discovery_instance_id", object_id)
	tree.set_meta("observation_data", {"visible_form": "A tall plant with a woody trunk and leafy crown", "visual_hints": ["tall", "woody", "leafy"]})
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 2.0)
	tree.position = at
	tree.scale = Vector3.ONE * scale_factor
	if not _restore_object_state(tree, object_id):
		tree.free()
		return null
	parent.add_child(tree)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = environment_library.call("get_tree_mesh")
	mesh_instance.material_override = environment_library.call("get_voxel_material")
	tree.add_child(mesh_instance)
	return tree


func _create_rock(parent: Node3D, object_id: String, at: Vector3, record: Dictionary) -> Node3D:
	var rock := MeshInstance3D.new()
	rock.name = object_id
	rock.mesh = environment_library.call("get_rock_mesh")
	rock.scale = record.get("size", Vector3.ONE)
	rock.set_meta("object_type_id", "rock")
	rock.set_meta("discovery_instance_id", object_id)
	rock.set_meta("observation_data", {"visible_form": "A hard, irregular solid", "visual_hints": ["hard", "irregular"]})
	rock.set_meta("break_yields", {"stone": 2})
	rock.material_override = environment_library.call("get_rock_material")
	rock.position = at + Vector3(0.0, 0.35, 0.0)
	rock.rotation.y = float(record.get("rotation", 0.0))
	if not _restore_object_state(rock, object_id):
		rock.free()
		return null
	rock.add_to_group("perceivable")
	parent.add_child(rock)
	return rock


func _add_voxel_bush(parent: Node3D) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = environment_library.call("get_bush_mesh")
	mesh_instance.material_override = environment_library.call("get_voxel_material")
	parent.add_child(mesh_instance)
	var berry_material: Material = environment_library.call("get_berry_material")
	for berry_index in range(9):
		var angle := float(berry_index) * TAU / 9.0
		var berry := MeshInstance3D.new()
		berry.name = "Berry_%02d" % (berry_index + 1)
		berry.add_to_group("perceivable")
		berry.set_meta("object_type_id", "berry")
		berry.set_meta("discovery_instance_id", "%s_berry_%02d" % [str(parent.get_meta("discovery_instance_id")), berry_index + 1])
		berry.set_meta("observation_data", {"visible_form": "A small red spherical fruit", "visual_hints": ["small", "red", "fruit_like"]})
		berry.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
		berry.set_meta("resource_material_id", "berries")
		berry.mesh = environment_library.call("get_berry_mesh")
		berry.material_override = berry_material
		berry.position = Vector3(cos(angle) * 0.62, 0.48 + float(berry_index % 3) * 0.28, sin(angle) * 0.62)
		if not _restore_object_state(berry, str(berry.get_meta("discovery_instance_id"))):
			berry.free()
			continue
		parent.add_child(berry)


func instantiate_resource_pickup(parent: Node3D, object_id: String, material_id: String, at: Vector3) -> Node3D:
	var pickup := Node3D.new()
	pickup.name = "Resource_%s" % material_id.capitalize()
	pickup.set_script(ResourcePickupScript)
	pickup.set_meta("resource_material_id", material_id)
	pickup.set_meta("object_type_id", "material_" + material_id)
	pickup.set_meta("discovery_instance_id", object_id)
	pickup.set_meta("observation_data", {"visible_form": "A loose piece of " + material_id.replace("_", " ")})
	pickup.add_to_group("perceivable")
	pickup.add_to_group("resource_pickup")
	parent.add_child(pickup)
	if parent.is_inside_tree():
		pickup.global_position = at
	else:
		pickup.position = at
	return pickup


func _restore_object_state(object: Node3D, object_id: String) -> bool:
	return bool(world_state_store.call("apply_object_state", object, object_id))
