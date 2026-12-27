extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	var failures: Array[String] = []

	# A singular GLTF source basis must be repaired through xform before
	# GLTFNode.rotation/scale are read, because those properties decompose it.
	var crafting_object: Node = load("res://scripts/crafting/crafting_world_object.gd").new()
	var broken_gltf_node := GLTFNode.new()
	broken_gltf_node.original_name = "BrokenCampfireNode"
	broken_gltf_node.xform = Transform3D(
		Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO),
		Vector3(1.0, 2.0, 3.0)
	)
	crafting_object.call("_sanitize_gltf_node_transform", broken_gltf_node)
	_check(
		absf(broken_gltf_node.xform.basis.determinant()) > 0.99,
		"campfire GLTF sanitizer repairs a zero source basis before decomposition",
		failures
	)
	_check(
		broken_gltf_node.xform.origin.is_equal_approx(Vector3(1.0, 2.0, 3.0)),
		"campfire GLTF sanitizer preserves source node position",
		failures
	)
	crafting_object.free()

	var lean_to_object: Node = load("res://scripts/crafting/crafting_world_object.gd").new()
	lean_to_object.call("setup_from_record", {
		"id": "crafted_lean_to_visual_test",
		"output_id": "lean_to",
		"position": Vector3.ZERO,
		"configuration": {"model_path": "res://blender/lean_to_shelter.glb"}
	})
	var lean_to_visual := lean_to_object.get_node_or_null("CraftedVisual")
	_check(lean_to_visual != null, "crafted Lean-to loads its authored GLB model", failures)
	_check(
		lean_to_visual != null and lean_to_visual.find_children("*", "MeshInstance3D", true, false).size() > 0,
		"crafted Lean-to model contains visible mesh geometry",
		failures
	)
	lean_to_object.free()

	var world: Node3D = load("res://scripts/world.gd").new()
	world.call("_setup_crafting")
	var registry: RefCounted = world.get("crafting_recipe_registry")
	var recipe: CraftingRecipe = registry.call("get_recipe", "primitive_campfire") as CraftingRecipe
	recipe.participation_mode = "cooperative"

	var first: CharacterProfile = ProfileScript.new()
	first.character_id = "world_crafting_meeple_a"
	first.inventory = {"sticks": 3, "plant_fiber": 1, "stone": 2}
	world.call("initialize_meeple_crafting_knowledge", first)
	var second: CharacterProfile = ProfileScript.new()
	second.character_id = "world_crafting_meeple_b"
	second.inventory = {"sticks": 2, "plant_fiber": 2}
	world.call("initialize_meeple_crafting_knowledge", second)

	var started: Dictionary = world.call("request_crafting_job", first, "primitive_campfire")
	_check(bool(started.get("success", false)), "world exposes a Meeple crafting-job request", failures)
	var job: CraftingJob = started.get("job") as CraftingJob
	_check(job != null and job.state == "waiting_for_participants", "world request creates a waiting cooperative job", failures)
	var joined: Dictionary = world.call("join_crafting_job", second, job.job_id)
	_check(bool(joined.get("success", false)) and bool(joined.get("started", false)), "world exposes cooperative job joining", failures)
	_check(world.call("get_crafting_job", job.job_id) == job, "world exposes stable job lookup", failures)
	_check(bool(world.call("interrupt_crafting_job_participant", second, job.job_id)), "world exposes participant interruption", failures)
	_check(job.state == "waiting_for_participants", "world participant interruption pauses the cooperative job", failures)
	var resumed: Dictionary = world.call("resume_crafting_job_participant", second, job.job_id)
	_check(bool(resumed.get("success", false)) and job.state == "in_progress", "world exposes participant resumption", failures)
	_check(bool(world.call("leave_crafting_job", second, job.job_id)), "world exposes participant departure", failures)
	_check(job.state == "waiting_for_participants", "world participant departure pauses a cooperative-only job", failures)

	if failures.is_empty():
		print("CRAFTING WORLD INTEGRATION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting world integration test(s) failed." % failures.size())


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
