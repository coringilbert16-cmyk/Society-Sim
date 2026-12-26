class_name CraftingMethodRegistry
extends RefCounted

## Registry of independent method modules, keyed by stable method ID.

var _methods: Dictionary = {}


func register_method(method: CraftingMethod) -> Dictionary:
	if method == null:
		return {"success": false, "error": "Method is null."}
	var method_id := method.get_method_id().strip_edges()
	if method_id.is_empty():
		return {"success": false, "error": "Method ID must not be empty."}
	if _methods.has(method_id):
		return {"success": false, "error": "Method ID '%s' is already registered." % method_id}
	_methods[method_id] = method
	return {"success": true, "error": ""}


func get_method(method_id: String) -> CraftingMethod:
	return _methods.get(method_id) as CraftingMethod


func has_method_id(method_id: String) -> bool:
	return _methods.has(method_id)


func get_method_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for method_id in _methods.keys():
		ids.append(str(method_id))
	ids.sort()
	return ids
