extends RefCounted
## Creates and restores environment scene projections from deterministic records.
## The world-state store remains authoritative; this factory owns node construction.

const BerryBushScript = preload("res://scripts/berry_bush.gd")
const ResourcePickupScript = preload("res://scripts/resource_pickup.gd")
const CraftingWorldObjectScript = preload("res://scripts/crafting/crafting_world_object.gd")
const WorldEnvironmentLibraryScript = preload("res://scripts/world_environment_library.gd")
const WorldObjectTagCatalogScript = preload("res://scripts/world_object_tag_catalog.gd")
const TREE_MODEL_PATHS := {
	"oak": "res://blender/Trees/oak.glb",
	"pine": "res://blender/Trees/pine.glb",
	"poplar": "res://blender/Trees/poplar.glb",
	"birch": "res://blender/Trees/birch.glb"
}
const ROCK_CLASS_MODEL_PATHS := {
	"small": "res://blender/rocks/small/%s.glb",
	"medium": "res://blender/rocks/medium/%s.glb",
	"large": "res://blender/rocks/large/%s.glb",
	"huge": "res://blender/rocks/huge/%s.glb"
}

var world_state_store: Node
var environment_library: RefCounted
var berry_bush_scene: PackedScene
var berry_bush_scene_load_count := 0
var tree_scenes: Dictionary = {}
var tree_scene_load_counts: Dictionary = {}
var tree_scene_load_count := 0
var rock_scenes: Dictionary = {}
var rock_scene_load_counts: Dictionary = {}
var rock_scene_load_count := 0


func configure(state_store: Node) -> void:
	world_state_store = state_store
	environment_library = WorldEnvironmentLibraryScript.new()
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var parse_error: Error = gltf_document.append_from_file("res://blender/berry_bush.glb", gltf_state)
	if parse_error != OK:
		push_error("Could not load berry bush model (GLTF error %d)." % parse_error)
		return
	var source_scene := gltf_document.generate_scene(gltf_state) as Node3D
	if source_scene == null:
		push_error("Berry bush GLB did not generate a Node3D scene.")
		return
	berry_bush_scene = _pack_scene(source_scene, "berry bush")
	if berry_bush_scene != null:
		berry_bush_scene_load_count = 1


func _pack_scene(source_scene: Node3D, label: String) -> PackedScene:
	var packed := PackedScene.new()
	var pack_error := packed.pack(source_scene)
	source_scene.free()
	if pack_error != OK:
		push_error("Could not cache %s PackedScene (pack error %d)." % [label, pack_error])
		return null
	return packed


func _load_tree_scene(model_id: String) -> PackedScene:
	if tree_scenes.has(model_id):
		return tree_scenes[model_id] as PackedScene
	if not TREE_MODEL_PATHS.has(model_id):
		push_error("Unknown tree model id: %s" % model_id)
		return null
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var path := str(TREE_MODEL_PATHS[model_id])
	var parse_error: Error = gltf_document.append_from_file(path, gltf_state)
	if parse_error != OK:
		push_error("Could not load tree model %s (GLTF error %d)." % [model_id, parse_error])
		return null
	var source_scene := gltf_document.generate_scene(gltf_state) as Node3D
	if source_scene == null:
		push_error("Tree GLB %s did not generate a Node3D scene." % model_id)
		return null
	var packed := _pack_scene(source_scene, "tree model " + model_id)
	if packed == null:
		return null
	tree_scenes[model_id] = packed
	tree_scene_load_counts[model_id] = int(tree_scene_load_counts.get(model_id, 0)) + 1
	tree_scene_load_count += 1
	return packed



func _load_rock_scene(rock_class: String, model_id: String) -> PackedScene:
	var cache_key := rock_class + "/" + model_id
	if rock_scenes.has(cache_key):
		return rock_scenes[cache_key] as PackedScene
	if not ROCK_CLASS_MODEL_PATHS.has(rock_class):
		push_error("Unknown rock class: %s" % rock_class)
		return null
	var path := str(ROCK_CLASS_MODEL_PATHS[rock_class]) % model_id
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var parse_error: Error = gltf_document.append_from_file(path, gltf_state)
	if parse_error != OK:
		push_error("Could not load rock model %s (GLTF error %d)." % [path, parse_error])
		return null
	var source_scene := gltf_document.generate_scene(gltf_state) as Node3D
	if source_scene == null:
		push_error("Rock GLB %s did not generate a Node3D scene." % path)
		return null
	var packed := _pack_scene(source_scene, "rock model " + cache_key)
	if packed == null:
		return null
	rock_scenes[cache_key] = packed
	rock_scene_load_counts[cache_key] = int(rock_scene_load_counts.get(cache_key, 0)) + 1
	rock_scene_load_count += 1
	return packed


func create_environment_object(parent: Node3D, record: Dictionary) -> Node3D:
	var object_id := str(record.get("id", ""))
	var object_type := str(record.get("type", ""))
	var at: Vector3 = record.get("position", Vector3.ZERO)
	match object_type:
		"berry_bush":
			return _create_berry_bush(parent, object_id, at)
		"tree":
			return _create_tree(parent, object_id, at, record)
		"rock":
			return _create_rock(parent, object_id, at, record)
		"crafting_world_object":
			return _create_crafting_world_object(parent, record)
	return null


func _create_berry_bush(parent: Node3D, object_id: String, at: Vector3) -> Node3D:
	if berry_bush_scene == null:
		return null
	var bush := berry_bush_scene.instantiate() as Node3D
	if bush == null:
		push_error("Berry bush PackedScene did not instantiate a Node3D root.")
		return null
	bush.set_script(BerryBushScript)
	bush.name = object_id
	bush.set_meta("object_type_id", "berry_bush")
	WorldObjectTagCatalogScript.apply(bush, "berry_bush")
	bush.set_meta("discovery_instance_id", object_id)
	bush.set_meta("observation_data", {"visible_form": "A faceted leafy shrub bearing clusters of red berries", "visual_hints": ["leafy", "woody", "red fruit"]})
	bush.set_meta("break_yields", {"sticks": 3, "plant_fiber": 5})
	bush.set_meta("break_stage", "intact")
	bush.position = at
	var clusters := bush.find_children("BerryCluster_*", "MeshInstance3D", true, false)
	for cluster_variant in clusters:
		var cluster := cluster_variant as MeshInstance3D
		if cluster == null:
			continue
		var cluster_id := "%s_%s" % [object_id, cluster.name]
		cluster.set_meta("object_type_id", "berry")
		WorldObjectTagCatalogScript.apply(cluster, "berry")
		cluster.set_meta("discovery_instance_id", cluster_id)
		cluster.set_meta("observation_data", {"visible_form": "A ripe cluster of small red berries", "visual_hints": ["small", "red", "fruit_like"]})
		cluster.set_meta("consumption_effect", {"nutrition": 15.0, "damage": 0.0})
		cluster.set_meta("resource_material_id", "berries")
		cluster.add_to_group("perceivable")
	bush.add_to_group("perceivable")
	parent.add_child(bush)
	if not _restore_object_state(bush, object_id):
		bush.queue_free()
		return null
	return bush


func _create_tree(parent: Node3D, object_id: String, at: Vector3, record: Dictionary) -> Node3D:
	var model_id := str(record.get("tree_model", "oak"))
	var packed_scene := _load_tree_scene(model_id)
	if packed_scene == null:
		return null
	var tree := packed_scene.instantiate() as Node3D
	if tree == null:
		push_error("Tree PackedScene %s did not instantiate a Node3D root." % model_id)
		return null
	tree.name = object_id
	tree.set_meta("object_type_id", "tree")
	WorldObjectTagCatalogScript.apply(tree, "tree", {"tree_model": model_id})
	tree.set_meta("tree_model", model_id)
	tree.set_meta("discovery_instance_id", object_id)
	tree.set_meta("observation_data", {"visible_form": "A %s tree with a woody trunk and distinctive crown" % model_id.replace("_", " "), "visual_hints": ["tall", "woody", "leafy", model_id]})
	tree.set_meta("break_yields", {"wood": 3, "sticks": 4, "plant_fiber": 2})
	tree.set_meta("break_stage", "standing_tree")
	tree.set_meta("break_resistance", 20.0)
	tree.position = at
	tree.scale = Vector3.ONE * float(record.get("scale", 1.0))
	tree.rotation.y = float(record.get("rotation", 0.0))
	tree.add_to_group("perceivable")
	tree.add_to_group("vision_illuminated_tree")
	if not _restore_object_state(tree, object_id):
		tree.free()
		return null
	parent.add_child(tree)
	return tree


func _create_rock(parent: Node3D, object_id: String, at: Vector3, record: Dictionary) -> Node3D:
	var rock_class := str(record.get("rock_class", "small"))
	var model_id := str(record.get("rock_model", "rock_01_" + rock_class))
	var packed_scene := _load_rock_scene(rock_class, model_id)
	if packed_scene == null:
		return null
	var rock := packed_scene.instantiate() as Node3D
	if rock == null:
		push_error("Rock PackedScene %s did not instantiate a Node3D root." % model_id)
		return null
	var mass_kg := float(record.get("mass_kg", 1.0))
	rock.name = object_id
	rock.scale = Vector3.ONE * float(record.get("scale", 1.0))
	rock.set_meta("object_type_id", "rock")
	WorldObjectTagCatalogScript.apply(rock, "rock", {"rock_class": rock_class, "inventory_eligible": bool(record.get("inventory_eligible", rock_class == "small"))})
	rock.set_meta("discovery_instance_id", object_id)
	rock.set_meta("rock_class", rock_class)
	rock.set_meta("rock_model", model_id)
	rock.set_meta("mass_kg", mass_kg)
	rock.set_meta("required_combined_force", float(record.get("required_combined_force", mass_kg / 15.0)))
	rock.set_meta("inventory_eligible", bool(record.get("inventory_eligible", rock_class == "small")))
	rock.set_meta("handling_class", rock_class)
	rock.set_meta("observation_data", {
		"visible_form": "A %s rock, heavy and irregular" % rock_class,
		"visual_hints": ["hard", "irregular", "stone", rock_class]
	})
	rock.set_meta("break_yields", {"stone": 2})
	rock.position = at
	rock.rotation.y = float(record.get("rotation", 0.0))
	if not _restore_object_state(rock, object_id):
		rock.free()
		return null
	rock.add_to_group("perceivable")
	parent.add_child(rock)
	_add_rock_collision(rock)
	return rock


func _add_rock_collision(rock: Node3D) -> void:
	var combined_bounds := AABB()
	var has_bounds := false
	for candidate in rock.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var relative_transform := rock.global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_instance.get_aabb() * relative_transform
		if not has_bounds:
			combined_bounds = mesh_bounds
			has_bounds = true
		else:
			combined_bounds = combined_bounds.merge(mesh_bounds)
	if not has_bounds:
		push_warning("Rock %s has no mesh bounds; no collision shape was generated." % rock.name)
		return
	var collision_size := combined_bounds.size * 0.9
	collision_size.x = maxf(collision_size.x, 0.05)
	collision_size.y = maxf(collision_size.y, 0.05)
	collision_size.z = maxf(collision_size.z, 0.05)
	var body := StaticBody3D.new()
	body.name = "RockCollisionBody"
	var collision := CollisionShape3D.new()
	collision.name = "RockCollisionShape"
	var box := BoxShape3D.new()
	box.size = collision_size
	collision.shape = box
	collision.position = combined_bounds.get_center()
	body.add_child(collision)
	rock.add_child(body)
	rock.set_meta("collision_size", collision_size)
	rock.set_meta("collision_approximation", "authored_model_aabb")


func instantiate_resource_pickup(parent: Node3D, object_id: String, material_id: String, at: Vector3) -> Node3D:
	var pickup := Node3D.new()
	pickup.name = "Resource_%s" % material_id.capitalize()
	pickup.set_script(ResourcePickupScript)
	pickup.set_meta("resource_material_id", material_id)
	pickup.set_meta("object_type_id", "material_" + material_id)
	WorldObjectTagCatalogScript.apply(pickup, "resource_pickup", {"material_id": material_id})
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


func get_diagnostics() -> Dictionary:
	return {
		"berry_bush_scene_loaded": berry_bush_scene != null,
		"berry_bush_scene_load_count": berry_bush_scene_load_count,
		"tree_model_scenes_loaded": tree_scenes.size(),
		"tree_scene_load_count": tree_scene_load_count,
		"tree_scene_load_counts": tree_scene_load_counts.duplicate(true),
		"rock_model_scenes_loaded": rock_scenes.size(),
		"rock_scene_load_count": rock_scene_load_count,
		"rock_scene_load_counts": rock_scene_load_counts.duplicate(true)
	}


func _create_crafting_world_object(parent: Node3D, record: Dictionary) -> Node3D:
	var object := Node3D.new()
	object.set_script(CraftingWorldObjectScript)
	object.call("setup_from_record", record)
	WorldObjectTagCatalogScript.apply(object, "crafting_world_object", {"output_id": str(record.get("output_id", ""))})
	if not _restore_object_state(object, str(record.get("id", ""))):
		object.free()
		return null
	parent.add_child(object)
	return object
