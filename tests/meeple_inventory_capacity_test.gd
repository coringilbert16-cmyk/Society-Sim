extends SceneTree

const PROFILE_SCRIPT = preload("res://scripts/characters/character_profile.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile: CharacterProfile = PROFILE_SCRIPT.new()
	assert(profile.get_inventory_slot_capacity() == 10)
	for index in range(10):
		assert(profile.add_inventory_items("material_%02d" % index, 1) == 1)
	assert(profile.get_used_inventory_slots() == 10)
	assert(not profile.can_add_inventory_item("new_material"))
	assert(profile.can_add_inventory_item("material_00"))
	profile.set_item_equipped("woven_basket", true)
	assert(profile.get_inventory_slot_capacity() == 15)
	assert(profile.add_inventory_items("new_material", 1) == 1)
	profile.set_item_equipped("woven_basket", false)
	assert(profile.get_inventory_slot_capacity() == 10)
	assert(not profile.can_add_inventory_item("another_material"))
	print("Meeple inventory capacity test passed.")
	quit()
