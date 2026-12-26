class_name CraftingRecipe
extends Resource

## Data-only recipe definition. Execution behavior belongs to crafting methods.

@export var recipe_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var ingredients: Array[CraftingIngredient] = []
@export var method_id: String = ""
@export var required_knowledge_id: String = ""
@export var requirements: Array[CraftingRequirement] = []
@export_range(0.0, 86400.0, 0.1) var work_duration_seconds: float = 10.0
@export_enum("solo", "cooperative", "either") var participation_mode: String = "either"
@export var output: CraftingOutputDefinition
@export var placement_requirements: Dictionary = {}
@export var discovery_data: Dictionary = {}
@export var initially_known_by_all: bool = false
@export var initial_knowledge_source: String = "innate"


func validate_definition() -> PackedStringArray:
	var errors := PackedStringArray()
	if recipe_id.strip_edges().is_empty():
		errors.append("Recipe recipe_id must not be empty.")
	if display_name.strip_edges().is_empty():
		errors.append("Recipe display_name must not be empty.")
	if method_id.strip_edges().is_empty():
		errors.append("Recipe method_id must not be empty.")
	if work_duration_seconds < 0.0:
		errors.append("Recipe work_duration_seconds cannot be negative.")
	if not ["solo", "cooperative", "either"].has(participation_mode):
		errors.append("Recipe participation_mode is invalid.")
	if ingredients.is_empty():
		errors.append("Recipe must define at least one ingredient.")

	var seen_materials: Dictionary = {}
	for ingredient in ingredients:
		if ingredient == null:
			errors.append("Recipe contains a null ingredient.")
			continue
		errors.append_array(ingredient.validate_definition())
		if not ingredient.material_id.is_empty():
			if seen_materials.has(ingredient.material_id):
				errors.append("Recipe contains duplicate ingredient '%s'." % ingredient.material_id)
			seen_materials[ingredient.material_id] = true

	for requirement in requirements:
		if requirement == null:
			errors.append("Recipe contains a null requirement.")
			continue
		errors.append_array(requirement.validate_definition())

	if output == null:
		errors.append("Recipe must define an output.")
	else:
		errors.append_array(output.validate_definition())

	if initially_known_by_all and initial_knowledge_source.strip_edges().is_empty():
		errors.append("An initially known recipe must define its knowledge source.")
	return errors


func get_ingredient_quantities() -> Dictionary:
	var quantities: Dictionary = {}
	for ingredient in ingredients:
		if ingredient == null or ingredient.material_id.is_empty():
			continue
		quantities[ingredient.material_id] = ingredient.quantity
	return quantities
