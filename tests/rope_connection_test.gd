extends SceneTree

const PROFILE_SCRIPT = preload("res://scripts/characters/character_profile.gd")
const KNOWLEDGE_SCRIPT = preload("res://scripts/characters/world_knowledge.gd")
const STORE_SCRIPT = preload("res://scripts/world_state_store.gd")


class TestWorld:
	extends Node3D
	var world_state_store: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := TestWorld.new()
	root.add_child(world)
	world.world_state_store = STORE_SCRIPT.new()
	world.add_child(world.world_state_store)
	var knowledge: Node = KNOWLEDGE_SCRIPT.new()
	world.add_child(knowledge)
	var first := Node3D.new()
	var second := Node3D.new()
	world.add_child(first)
	world.add_child(second)
	first.position = Vector3.ZERO
	second.position = Vector3(20.0, 0.0, 0.0)
	var profile: CharacterProfile = PROFILE_SCRIPT.new()
	profile.inventory["rope"] = 1

	assert(not bool(knowledge.call("attempt_attach_rope", profile, first, second)))
	assert(world.get_tree().get_nodes_in_group("rope_connection").is_empty())
	profile.set_item_equipped("rope", true)
	assert(bool(knowledge.call("attempt_attach_rope", profile, first, second)))
	assert(int(profile.inventory.get("rope", 0)) == 0)
	assert(not profile.is_item_equipped("rope"))
	assert(world.world_state_store.get("rope_connections").size() == 1)
	assert(world.get_tree().get_nodes_in_group("rope_connection").size() == 1)

	profile.inventory["rope"] = 1
	profile.set_item_equipped("rope", true)
	second.position = Vector3(20.1, 0.0, 0.0)
	assert(not bool(knowledge.call("attempt_attach_rope", profile, first, second)))
	assert(int(profile.inventory.get("rope", 0)) == 1)
	print("ROPE_CONNECTION_TEST_PASS")
	quit()
