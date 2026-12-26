class_name CraftingLearningService
extends RefCounted

## Behavioral learning interfaces. The planner decides when to experiment, observe,
## teach, or share; this service records evidence and grants personal knowledge.

var recipe_registry: RefCounted
var knowledge_service: RefCounted
var _next_experiment_number_by_profile: Dictionary = {}


func configure(recipes: RefCounted, knowledge: RefCounted) -> void:
	recipe_registry = recipes
	knowledge_service = knowledge


func get_experimentation_interest(profile: CharacterProfile, context: Dictionary = {}) -> Dictionary:
	if profile == null:
		return {"score": 0.0, "should_experiment": false, "reason": "profile_missing"}
	var traits := profile.innate_traits
	var curiosity := _trait_value(traits, "curiosity", 50.0)
	var creativity := _trait_value(traits, "creativity", 50.0)
	var learning := _trait_value(traits, "learning", 50.0)
	var risk_tolerance := _trait_value(traits, "risk_tolerance", 50.0)
	var patience := _trait_value(traits, "patience", 50.0)
	var persistence := _trait_value(traits, "persistence", 50.0)
	var personal_score := (
		curiosity * 0.25
		+ creativity * 0.20
		+ learning * 0.20
		+ risk_tolerance * 0.10
		+ patience * 0.10
		+ persistence * 0.15
	)
	var goal_relevance := _context_score(context, "goal_relevance", 50.0)
	var related_knowledge := _context_score(context, "related_knowledge", 50.0)
	var prior_experience := _context_score(context, "prior_experience", 50.0)
	var favorable_circumstances := _context_score(context, "favorable_circumstances", 50.0)
	var resource_surplus := _context_score(context, "resource_surplus", 50.0)
	var contextual_score := (
		goal_relevance * 0.30
		+ related_knowledge * 0.20
		+ prior_experience * 0.15
		+ favorable_circumstances * 0.20
		+ resource_surplus * 0.15
	)
	var score := personal_score * 0.60 + contextual_score * 0.40
	var blocked := bool(context.get("critical_need", false)) or not bool(context.get("safe_to_experiment", true))
	if blocked:
		score = 0.0
	var minimum_score := clampf(float(context.get("minimum_interest_score", 50.0)), 0.0, 100.0)
	return {
		"score": clampf(score, 0.0, 100.0),
		"should_experiment": not blocked and score >= minimum_score,
		"blocked_by_circumstances": blocked,
		"factors": {
			"curiosity": curiosity,
			"creativity": creativity,
			"learning": learning,
			"risk_tolerance": risk_tolerance,
			"patience": patience,
			"persistence": persistence,
			"goal_relevance": goal_relevance,
			"related_knowledge": related_knowledge,
			"prior_experience": prior_experience,
			"favorable_circumstances": favorable_circumstances,
			"resource_surplus": resource_surplus
		}
	}


func record_experiment(
	profile: CharacterProfile,
	ingredient_quantities: Dictionary,
	method_id: String,
	evidence: Dictionary = {}
) -> Dictionary:
	if profile == null or recipe_registry == null or knowledge_service == null:
		return {"success": false, "error": "Learning services and a profile are required."}
	if method_id.strip_edges().is_empty() or ingredient_quantities.is_empty():
		return {"success": false, "error": "An experiment needs ingredients and a method."}
	var normalized_ingredients: Dictionary = {}
	for material_id in ingredient_quantities:
		var quantity := int(ingredient_quantities[material_id])
		if str(material_id).strip_edges().is_empty() or quantity <= 0:
			return {"success": false, "error": "Experiment ingredients must have positive quantities and valid IDs."}
		normalized_ingredients[str(material_id)] = quantity
	var sequence := int(_next_experiment_number_by_profile.get(profile.character_id, profile.crafting_experiments.size() + 1))
	var experiment_id := "%s_crafting_experiment_%04d" % [profile.character_id if not profile.character_id.is_empty() else "individual", sequence]
	while _has_experiment(profile, experiment_id):
		sequence += 1
		experiment_id = "%s_crafting_experiment_%04d" % [profile.character_id if not profile.character_id.is_empty() else "individual", sequence]
	_next_experiment_number_by_profile[profile.character_id] = sequence + 1
	var record := {
		"experiment_id": experiment_id,
		"ingredient_quantities": normalized_ingredients.duplicate(true),
		"method_id": method_id,
		"evidence": evidence.duplicate(true),
		"recorded_at_unix": int(Time.get_unix_time_from_system())
	}
	profile.crafting_experiments.append(record)
	if not bool(evidence.get("successful", false)):
		return {"success": true, "discovered": false, "experiment": record}
	var confidence := clampf(float(evidence.get("confidence", 1.0)), 0.0, 1.0)
	for recipe_id in recipe_registry.call("get_recipe_ids"):
		var recipe: CraftingRecipe = recipe_registry.call("get_recipe", recipe_id) as CraftingRecipe
		if recipe == null or profile.known_recipes.has(recipe.recipe_id):
			continue
		if not _matches_discovery_signature(recipe, normalized_ingredients, method_id, confidence):
			continue
		var granted: bool = knowledge_service.call(
			"grant_recipe",
			profile,
			recipe.recipe_id,
			"experimentation",
			"",
			{"experiment_id": experiment_id, "evidence": evidence.duplicate(true)}
		)
		if granted:
			return {"success": true, "discovered": true, "recipe_id": recipe.recipe_id, "experiment": record}
	return {"success": true, "discovered": false, "experiment": record}


func learn_by_observation(
	observer: CharacterProfile,
	demonstrator: CharacterProfile,
	recipe_id: String,
	evidence: Dictionary = {}
) -> Dictionary:
	if not _can_transfer_recipe(observer, demonstrator, recipe_id):
		return {"success": false, "error": "Demonstrator must know the recipe and observer must not already know it."}
	return {
		"success": bool(knowledge_service.call("grant_recipe", observer, recipe_id, "observation", demonstrator.character_id, evidence)),
		"source": "observation"
	}


func teach_recipe(
	teacher: CharacterProfile,
	learner: CharacterProfile,
	recipe_id: String,
	evidence: Dictionary = {}
) -> Dictionary:
	if not _can_transfer_recipe(learner, teacher, recipe_id):
		return {"success": false, "error": "Teacher must know the recipe and learner must not already know it."}
	return {
		"success": bool(knowledge_service.call("grant_recipe", learner, recipe_id, "teaching", teacher.character_id, evidence)),
		"source": "teaching"
	}


func share_recipe(
	source_profile: CharacterProfile,
	recipient_profile: CharacterProfile,
	recipe_id: String,
	evidence: Dictionary = {}
) -> Dictionary:
	if not _can_transfer_recipe(recipient_profile, source_profile, recipe_id):
		return {"success": false, "error": "Source individual must know the recipe and recipient must not already know it."}
	return {
		"success": bool(knowledge_service.call("grant_recipe", recipient_profile, recipe_id, "shared", source_profile.character_id, evidence)),
		"source": "shared"
	}


func learn_from_experience(profile: CharacterProfile, recipe_id: String, experience_id: String) -> Dictionary:
	if profile == null or not profile.has_experience_record(experience_id):
		return {"success": false, "error": "A matching personal experience record is required."}
	if profile.known_recipes.has(recipe_id):
		return {"success": false, "error": "Individual already knows this recipe."}
	var experience: CharacterExperience = profile.get_experience_record(experience_id)
	if experience == null or experience.outcome_type not in [
		CharacterExperience.OutcomeType.SUCCESSFUL,
		CharacterExperience.OutcomeType.PARTIAL
	]:
		return {"success": false, "error": "Only successful or partially successful experience can grant recipe knowledge."}
	var evidence := {
		"experience_id": experience_id,
		"activity_description": experience.activity_description,
		"outcome_type": experience.outcome_type,
		"observations": experience.observations.duplicate()
	}
	return {
		"success": bool(knowledge_service.call("grant_recipe", profile, recipe_id, "experience", "", evidence)),
		"source": "experience"
	}


func _can_transfer_recipe(recipient: CharacterProfile, source: CharacterProfile, recipe_id: String) -> bool:
	return (
		recipient != null
		and source != null
		and not recipient.known_recipes.has(recipe_id)
		and source.known_recipes.has(recipe_id)
		and recipe_registry != null
		and recipe_registry.call("has_recipe", recipe_id)
	)


func _matches_discovery_signature(
	recipe: CraftingRecipe,
	ingredients: Dictionary,
	method_id: String,
	confidence: float
) -> bool:
	if not bool(recipe.discovery_data.get("discoverable", false)):
		return false
	if str(recipe.discovery_data.get("method_id", "")) != method_id:
		return false
	var expected_ingredients: Variant = recipe.discovery_data.get("ingredients", {})
	if not expected_ingredients is Dictionary or expected_ingredients != ingredients:
		return false
	var minimum_confidence := clampf(float(recipe.discovery_data.get("minimum_confidence", 0.0)), 0.0, 1.0)
	return confidence >= minimum_confidence


func _trait_value(traits: Dictionary, trait_id: String, fallback: float) -> float:
	return clampf(float(traits.get(trait_id, fallback)), 0.0, 100.0)


func _context_score(context: Dictionary, key: String, fallback: float) -> float:
	return clampf(float(context.get(key, fallback)), 0.0, 100.0)


func _has_experiment(profile: CharacterProfile, experiment_id: String) -> bool:
	for experiment in profile.crafting_experiments:
		if str(experiment.get("experiment_id", "")) == experiment_id:
			return true
	return false
