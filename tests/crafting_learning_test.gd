extends SceneTree

const ProfileScript = preload("res://scripts/characters/character_profile.gd")
const ExperienceScript = preload("res://scripts/characters/character_experience.gd")
const TraitCatalogScript = preload("res://scripts/characters/trait_catalog.gd")
const TraitGeneratorScript = preload("res://scripts/characters/trait_generator.gd")
const RecipeRegistryScript = preload("res://scripts/crafting/crafting_recipe_registry.gd")
const KnowledgeScript = preload("res://scripts/crafting/crafting_knowledge.gd")
const LearningScript = preload("res://scripts/crafting/crafting_learning_service.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var registry: CraftingRecipeRegistry = RecipeRegistryScript.new()
	var loaded: Dictionary = registry.register_recipe_resources(["res://data/recipes/primitive_campfire.tres"])
	_check(bool(loaded.get("success", false)), "innate campfire recipe loads for learning-path tests", failures)
	var discoverable: CraftingRecipe = registry.get_recipe("primitive_campfire").duplicate(true) as CraftingRecipe
	discoverable.recipe_id = "experimental_fiber_lashing"
	discoverable.display_name = "Experimental Fiber Lashing"
	discoverable.required_knowledge_id = discoverable.recipe_id
	discoverable.discovery_data = {
		"discoverable": true,
		"method_id": "fiber_twisting",
		"ingredients": {"plant_fiber": 4, "sticks": 1},
		"minimum_confidence": 0.75
	}
	_check(bool(registry.register_recipe(discoverable).get("success", false)), "data-defined discoverable recipe registers", failures)

	var knowledge: CraftingKnowledge = KnowledgeScript.new()
	var learning: CraftingLearningService = LearningScript.new()
	learning.configure(registry, knowledge)
	var curious: CharacterProfile = ProfileScript.new()
	curious.character_id = "curious_meeple"
	curious.innate_traits = {
		"curiosity": 95,
		"creativity": 85,
		"learning": 90,
		"risk_tolerance": 70,
		"patience": 80,
		"persistence": 75
	}
	var cautious: CharacterProfile = ProfileScript.new()
	cautious.character_id = "cautious_meeple"
	cautious.innate_traits = {
		"curiosity": 10,
		"creativity": 20,
		"learning": 25,
		"risk_tolerance": 15,
		"patience": 20,
		"persistence": 20
	}
	var curious_interest: Dictionary = learning.get_experimentation_interest(curious, {
		"goal_relevance": 80,
		"related_knowledge": 70,
		"prior_experience": 60,
		"favorable_circumstances": 80,
		"resource_surplus": 75
	})
	var cautious_interest: Dictionary = learning.get_experimentation_interest(cautious)
	_check(float(curious_interest.get("score", 0.0)) > float(cautious_interest.get("score", 100.0)), "curiosity, creativity, learning, risk tolerance, patience, and persistence influence experimentation interest", failures)
	_check(bool(curious_interest.get("should_experiment", false)), "high-interest circumstances can make experimentation a viable behavior", failures)
	var blocked_interest: Dictionary = learning.get_experimentation_interest(curious, {"critical_need": true})
	_check(not bool(blocked_interest.get("should_experiment", true)) and float(blocked_interest.get("score", 1.0)) == 0.0, "critical needs block discretionary experimentation", failures)
	var unsafe_interest: Dictionary = learning.get_experimentation_interest(curious, {"safe_to_experiment": false})
	_check(not bool(unsafe_interest.get("should_experiment", true)), "unsafe circumstances block experimentation", failures)
	_check(TraitCatalogScript.has_trait("curiosity"), "curiosity is a supported innate cognitive trait", failures)
	_check(TraitGeneratorScript.validate_trait_set({"curiosity": 72}).is_empty(), "curiosity values pass innate trait validation", failures)

	var discovery: Dictionary = learning.record_experiment(
		curious,
		{"plant_fiber": 4, "sticks": 1},
		"fiber_twisting",
		{"successful": true, "confidence": 0.9, "observed_result": "strong_lashing"}
	)
	_check(bool(discovery.get("success", false)) and bool(discovery.get("discovered", false)), "successful matching experiment discovers a data-defined recipe", failures)
	_check(knowledge.has_recipe(curious, "experimental_fiber_lashing"), "discovered recipe is granted to the individual", failures)
	_check(knowledge.get_recipe_record(curious, "experimental_fiber_lashing").get("source", "") == "experimentation", "discovery provenance is recorded as experimentation", failures)
	_check(curious.crafting_experiments.size() == 1, "experiment evidence is retained on the individual's profile", failures)

	var failed_experimenter: CharacterProfile = ProfileScript.new()
	failed_experimenter.character_id = "failed_experimenter"
	var failed_discovery: Dictionary = learning.record_experiment(
		failed_experimenter,
		{"plant_fiber": 4, "sticks": 1},
		"fiber_twisting",
		{"successful": false, "confidence": 1.0}
	)
	_check(bool(failed_discovery.get("success", false)) and not bool(failed_discovery.get("discovered", true)), "failed experiment does not grant recipe knowledge", failures)
	_check(failed_experimenter.crafting_experiments.size() == 1, "unsuccessful experiment is still recorded as experience", failures)

	var low_confidence: CharacterProfile = ProfileScript.new()
	low_confidence.character_id = "low_confidence_experimenter"
	var low_confidence_result: Dictionary = learning.record_experiment(
		low_confidence,
		{"plant_fiber": 4, "sticks": 1},
		"fiber_twisting",
		{"successful": true, "confidence": 0.2}
	)
	_check(not bool(low_confidence_result.get("discovered", true)), "experiment confidence threshold is respected", failures)

	var teacher: CharacterProfile = ProfileScript.new()
	teacher.character_id = "recipe_teacher"
	knowledge.grant_recipe(teacher, "primitive_campfire", "innate")
	var observer: CharacterProfile = ProfileScript.new()
	observer.character_id = "recipe_observer"
	var observed: Dictionary = learning.learn_by_observation(observer, teacher, "primitive_campfire", {"watched_steps": 3})
	_check(bool(observed.get("success", false)), "observing a knowledgeable Meeple can teach a recipe", failures)
	_check(knowledge.get_recipe_record(observer, "primitive_campfire").get("source", "") == "observation", "observation provenance is distinct", failures)
	_check(knowledge.get_recipe_record(observer, "primitive_campfire").get("learned_from_character_id", "") == teacher.character_id, "observation records the demonstrator", failures)

	var learner: CharacterProfile = ProfileScript.new()
	learner.character_id = "taught_meeple"
	var taught: Dictionary = learning.teach_recipe(teacher, learner, "primitive_campfire", {"lesson_count": 1})
	_check(bool(taught.get("success", false)), "deliberate teaching transfers known recipe knowledge", failures)
	_check(knowledge.get_recipe_record(learner, "primitive_campfire").get("source", "") == "teaching", "teaching provenance is recorded separately", failures)

	var recipient: CharacterProfile = ProfileScript.new()
	recipient.character_id = "shared_meeple"
	var shared: Dictionary = learning.share_recipe(teacher, recipient, "primitive_campfire", {"community_context": true})
	_check(bool(shared.get("success", false)), "known recipes can diffuse through shared knowledge", failures)
	_check(knowledge.get_recipe_record(recipient, "primitive_campfire").get("source", "") == "shared", "shared knowledge has its own acquisition source", failures)

	var experienced: CharacterProfile = ProfileScript.new()
	experienced.character_id = "experienced_meeple"
	var success_experience: CharacterExperience = ExperienceScript.new()
	success_experience.experience_id = "successful_fire_experience"
	success_experience.activity_description = "Successfully helped construct a fire"
	success_experience.outcome_type = CharacterExperience.OutcomeType.SUCCESSFUL
	success_experience.observations = ["The materials formed a stable fire lay"]
	_check(experienced.add_experience_record(success_experience), "successful experience record is stored", failures)
	var learned_from_experience: Dictionary = learning.learn_from_experience(experienced, "primitive_campfire", success_experience.experience_id)
	_check(bool(learned_from_experience.get("success", false)), "successful personal experience can grant recipe knowledge", failures)
	_check(knowledge.get_recipe_record(experienced, "primitive_campfire").get("source", "") == "experience", "experience acquisition provenance is recorded", failures)

	var failed_experience_profile: CharacterProfile = ProfileScript.new()
	failed_experience_profile.character_id = "failed_experience_meeple"
	var failed_experience: CharacterExperience = ExperienceScript.new()
	failed_experience.experience_id = "failed_fire_experience"
	failed_experience.outcome_type = CharacterExperience.OutcomeType.FAILED
	failed_experience_profile.add_experience_record(failed_experience)
	_check(not bool(learning.learn_from_experience(failed_experience_profile, "primitive_campfire", failed_experience.experience_id).get("success", true)), "failed experience cannot grant recipe knowledge", failures)

	var unknown_teacher: CharacterProfile = ProfileScript.new()
	_check(not bool(learning.teach_recipe(unknown_teacher, ProfileScript.new(), "primitive_campfire").get("success", true)), "individual without recipe knowledge cannot teach it", failures)
	var copied_profile: CharacterProfile = curious.duplicate(true) as CharacterProfile
	_check(copied_profile.crafting_experiments.size() == 1 and copied_profile.known_recipes.has("experimental_fiber_lashing"), "experiment records and discovered knowledge persist with the profile resource", failures)

	if failures.is_empty():
		print("CRAFTING LEARNING TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		push_error("%d crafting learning test(s) failed." % failures.size())


func _check(condition: bool, message: String, failures: Array[String]) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)
