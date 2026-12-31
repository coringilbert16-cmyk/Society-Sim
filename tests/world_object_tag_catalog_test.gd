extends SceneTree

const TagCatalog = preload("res://scripts/world_object_tag_catalog.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var tree := Node.new()
	TagCatalog.apply(tree, "tree")
	_check(tree.has_meta("world_tags"), "tree receives canonical tags", failures)
	var tree_tags: Dictionary = tree.get_meta("world_tags", {})
	_check((tree_tags.get("identity", []) as Array).has("nature.wood_source"), "tree identity includes its wood-source role", failures)
	_check((tree_tags.get("capabilities", []) as Array).has("chop"), "tree exposes its supported chopping capability", failures)
	_check((tree_tags.get("resources", []) as Array).has("wood"), "tree advertises wood output", failures)
	_check((tree_tags.get("goal_affinities", []) as Array).has("construction"), "tree can inform construction opportunities", failures)

	var bush := Node.new()
	TagCatalog.apply(bush, "berry_bush")
	_check(TagCatalog.has_capability(bush, "harvest"), "berry bush exposes harvesting", failures)
	_check(TagCatalog.get_resources(bush).has("berries"), "berry bush exposes berry resource", failures)

	var heavy_rock := Node.new()
	TagCatalog.apply(heavy_rock, "rock", {"rock_class": "large"})
	var heavy_tags: Dictionary = heavy_rock.get_meta("world_tags", {})
	_check((heavy_tags.get("context", []) as Array).has("heavy"), "large rocks are marked heavy", failures)

	var small_rock := Node.new()
	TagCatalog.apply(small_rock, "rock", {"rock_class": "small"})
	var small_tags: Dictionary = small_rock.get_meta("world_tags", {})
	_check((small_tags.get("context", []) as Array).has("portable"), "small rocks are marked portable", failures)

	var bison := Node.new()
	TagCatalog.apply(bison, "bison")
	_check(not TagCatalog.has_capability(bison, "hunt"), "tags do not claim unsupported hunting behavior", failures)

	var meeple := Node.new()
	TagCatalog.apply(meeple, "meeple")
	_check(TagCatalog.has_capability(meeple, "socialize"), "Meeples expose social capability", failures)

	tree.free()
	bush.free()
	heavy_rock.free()
	small_rock.free()
	bison.free()
	meeple.free()
	if failures.is_empty():
		print("WORLD OBJECT TAG CATALOG TEST PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, description: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(description)
