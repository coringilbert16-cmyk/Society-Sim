extends RefCounted
## Canonical, reusable metadata for world objects.
## Tags describe identity, supported capabilities, available resources, and context.
## They do not grant actions; action controllers remain the source of eligibility.

const SCHEMA_VERSION := 1

static func definition_for(type_id: String, context: Dictionary = {}) -> Dictionary:
	var definition: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"identity": [],
		"capabilities": ["observe"],
		"resources": [],
		"context": [],
		"goal_affinities": []
	}
	match type_id:
		"tree":
			definition["identity"] = ["nature.tree", "nature.wood_source"]
			definition["capabilities"] = ["observe", "chop", "break_down", "gather_wood"]
			definition["resources"] = ["wood", "sticks", "plant_fiber"]
			definition["goal_affinities"] = ["gathering", "crafting", "construction", "exploration"]
			definition["context"] = ["renewable", "natural"]
		"berry_bush":
			definition["identity"] = ["nature.bush", "nature.food_source"]
			definition["capabilities"] = ["observe", "harvest", "gather_food", "break_down"]
			definition["resources"] = ["berries", "sticks", "plant_fiber"]
			definition["goal_affinities"] = ["gathering", "food", "agriculture", "exploration"]
			definition["context"] = ["edible", "renewable", "natural"]
		"berry":
			definition["identity"] = ["nature.fruit", "nature.food"]
			definition["capabilities"] = ["observe", "eat", "collect"]
			definition["resources"] = ["berries"]
			definition["goal_affinities"] = ["food", "gathering"]
			definition["context"] = ["edible", "perishable", "natural"]
		"rock":
			definition["identity"] = ["nature.rock", "nature.stone_source"]
			definition["capabilities"] = ["observe", "break_down", "gather_stone"]
			definition["resources"] = ["stone"]
			definition["goal_affinities"] = ["gathering", "crafting", "construction", "exploration"]
			definition["context"] = ["natural", "heavy" if str(context.get("rock_class", "small")) != "small" else "portable"]
		"meeple":
			definition["identity"] = ["social.individual", "living.individual"]
			definition["capabilities"] = ["observe", "communicate", "socialize", "cooperate"]
			definition["goal_affinities"] = ["socializing", "community", "learning"]
			definition["context"] = ["living", "social"]
		"bison":
			definition["identity"] = ["wildlife.animal", "wildlife.large_animal"]
			definition["capabilities"] = ["observe"]
			definition["goal_affinities"] = ["observation", "exploration"]
			definition["context"] = ["living", "mobile", "wildlife"]
		"resource_pickup":
			var material_id := str(context.get("material_id", "unknown"))
			definition["identity"] = ["resource.pickup", "resource." + material_id]
			definition["capabilities"] = ["observe", "collect"]
			definition["resources"] = [material_id]
			definition["goal_affinities"] = ["gathering", "crafting", "construction"]
			definition["context"] = ["loose", "collectible"]
		"crafting_world_object":
			var output_id := str(context.get("output_id", "constructed_object"))
			definition["identity"] = ["constructed.object", "constructed." + output_id]
			definition["capabilities"] = ["observe"]
			definition["goal_affinities"] = ["construction", "community", "maintenance"]
			definition["context"] = ["constructed", "persistent"]
			if output_id == "campfire":
				definition["capabilities"] = ["observe", "use_for_warmth", "use_for_light"]
				definition["context"].append_array(["heat_source", "light_source"])
			elif output_id == "lean_to":
				definition["capabilities"] = ["observe", "use_for_shelter"]
				definition["context"].append("shelter")
	return definition


static func apply(object: Node, type_id: String, context: Dictionary = {}) -> void:
	if object == null or not is_instance_valid(object):
		return
	var definition := definition_for(type_id, context)
	object.set_meta("world_tags", definition)


static func has_capability(object: Node, capability: String) -> bool:
	if object == null or not is_instance_valid(object):
		return false
	var tags: Variant = object.get_meta("world_tags", {})
	if not tags is Dictionary:
		return false
	return (tags.get("capabilities", []) as Array).has(capability)


static func get_resources(object: Node) -> Array:
	if object == null or not is_instance_valid(object):
		return []
	var tags: Variant = object.get_meta("world_tags", {})
	if not tags is Dictionary:
		return []
	return (tags.get("resources", []) as Array).duplicate()

