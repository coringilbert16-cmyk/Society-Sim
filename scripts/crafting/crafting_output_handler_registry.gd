class_name CraftingOutputHandlerRegistry
extends RefCounted

## Resolves output handlers by destination type.

var _handlers: Dictionary = {}


func register_handler(handler: CraftingOutputHandler) -> Dictionary:
	if handler == null:
		return {"success": false, "error": "Output handler is null."}
	var output_type := handler.get_output_type().strip_edges()
	if output_type.is_empty():
		return {"success": false, "error": "Output handler type must not be empty."}
	if _handlers.has(output_type):
		return {"success": false, "error": "Output handler '%s' is already registered." % output_type}
	_handlers[output_type] = handler
	return {"success": true, "error": ""}


func get_handler(output_type: String) -> CraftingOutputHandler:
	return _handlers.get(output_type) as CraftingOutputHandler


func get_output_types() -> PackedStringArray:
	var output_types := PackedStringArray()
	for output_type in _handlers:
		output_types.append(str(output_type))
	output_types.sort()
	return output_types
