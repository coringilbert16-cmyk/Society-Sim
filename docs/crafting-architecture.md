# Crafting architecture

## Scope

Crafting is an independent, data-driven subsystem. Recipe definitions describe what is required and what is produced; registries make definitions available; future knowledge, evaluation, execution, participation, output, and persistence services own their respective behaviors.

The first milestone establishes the recipe data model and registry. The second milestone adds individual recipe knowledge and applies recipes marked as universal starting knowledge to each Meeple during initialization.

## Current data model

- `CraftingIngredient`: canonical material ID and required quantity.
- `CraftingRequirement`: extensible requirement category, key, expected value, and whether it is mandatory.
- `CraftingOutputDefinition`: output category, stable output ID, quantity, and configuration payload.
- `CraftingRecipe`: stable ID, display information, ingredients, method ID, knowledge key, requirements, work duration, participation mode, output, placement/discovery metadata, and initial-knowledge metadata.
- `CraftingRecipeRegistry`: validates and stores recipe resources by stable ID. It rejects invalid definitions and duplicate IDs.
- `CraftingKnowledge`: records recipe knowledge on an individual profile, including acquisition source and timestamp. It keeps recipe knowledge separate from object/language knowledge.
- `CraftingEligibilityEvaluator`: performs read-only checks for individual knowledge, ingredient availability, participation mode, method availability, recipe requirements, and placement conditions. It returns structured mandatory failures and optional warnings without consuming or reserving resources.
- `CraftingJob`: records one job lifecycle, progress, participants, contribution, resource reservation/consumption, output definition, and state history.
- `CraftingMethod` / `BasicTimedCraftingMethod`: method interface and a minimal elapsed-work implementation for the initial `fire_making` method ID.
- `CraftingMethodRegistry`: resolves method modules by stable ID.
- `CraftingJobManager`: owns job transitions, prevents double-allocation through per-profile reservations, consumes ingredients only on completion, releases reservations on interruption/cancellation, coordinates participants, and dispatches completed outputs to registered handlers.
- `CraftingOutputHandlerRegistry`: maps output destination types to independent handlers.
- `CraftingInventoryOutputHandler` / `CraftingWorldObjectOutputHandler`: demonstrate portable inventory results and persistent world-object results.
- `CraftingWorldObject`: a data-backed world-object projection with stable identity; feature-specific visuals and behavior remain separate.
- `CraftingLearningService`: scores experimentation interest from curiosity, creativity, learning, risk tolerance, patience, persistence, related knowledge, experience, goal relevance, resources, and circumstances. It records experiments and exposes separate observation, teaching, experience, and shared-knowledge pathways.
- `CharacterProfile.known_recipes`: the persistent per-individual recipe-knowledge record map.

Recipe assets live in `data/recipes/`. GDScript implementations live in `scripts/crafting/`.

## Primitive campfire reference recipe

`data/recipes/primitive_campfire.tres` defines:

| Field | Value |
|---|---|
| Recipe ID | `primitive_campfire` |
| Method ID | `fire_making` |
| Ingredients | 5 sticks, 3 plant fibers, 2 stones |
| Participation | Solo or cooperative |
| Initial knowledge | All Meeples; source `innate` |
| Output | World object `campfire` |
| Initial state | `ignited` |

The automatic ignition setting is specific to this initial output definition. It is not a global rule that all crafted outputs become active automatically.

Stone size, weight, and carrying restrictions are outside this milestone.

## Intended job lifecycle

The full job lifecycle will be implemented in later milestones. The planned boundary is:

1. Meeple behavior proposes an intentional activity.
2. Eligibility evaluation checks knowledge, ingredients, method, participation, and destination requirements.
3. A crafting job reserves or commits its required resources.
4. A method module performs work while the executor tracks state and progress.
5. Completion dispatches the recipe's output definition to a matching output handler.
6. The job and resulting world/inventory state are recorded through their owning persistence systems.

The executor must not contain recipe-specific branches. Recipe definitions must not contain references to live Meeple nodes or world nodes.

## Extension rules

To add a recipe, create a `CraftingRecipe` resource in `data/recipes/` and register it. Use ingredient, requirement, and output resources for structured data. New crafting behavior belongs in a method module, not in the recipe asset or generic executor. New output destinations belong in output handlers.

The recipe registry is intentionally separate from individual knowledge: a registered recipe is available to the simulation, but a Meeple only knows it when the knowledge service records it on that individual profile. During world initialization, recipes marked `initially_known_by_all` are granted to each Meeple with the configured source. The primitive campfire is therefore genuinely innate knowledge for every starting Meeple, not merely a UI or registry flag.

## Milestone boundary

This initial implementation covers the recipe/ingredient/requirement/output definitions, validation, registry, primitive campfire data asset, and focused tests. The eligibility evaluator accepts a supplied material pool and context so solo inventory and future pooled/cooperative resources use the same checks. It never changes inventory. The job manager reserves ingredients against concurrent jobs, advances work through a registered method module, consumes materials only on successful completion, and releases reservations when interrupted or cancelled. Completed jobs retain their output definition for a separate output handler; this milestone does not yet create the world object or inventory result. Cooperative participation now supports group material pooling, per-individual contributions, shared progress, and pausing when a cooperative-only job drops below its minimum participant count. Meeple and world APIs expose requests, joining, leaving, interruption, and resumption without moving crafting logic into `meeple.gd`. Inventory and world-object output handlers are registered separately from the executor. World objects are stored by the existing world-state store and re-instantiated when their owning streamed hex is activated again. Experimentation and individual/social learning interfaces now use per-profile experiment records and explicit acquisition provenance. The behavior planner remains responsible for choosing when to experiment or teach; these interfaces are not a player-facing crafting menu. The job manager now exposes versioned snapshot/restore APIs that rebuild participant references and reservations safely. These APIs are ready for a future save-game layer; the current project does not yet have a general disk save/load orchestrator to call them automatically. A combined end-to-end acceptance test now covers universal starting knowledge, Meeple experimentation-interest scoring, recipe request, reservation, world-driven job advancement, ingredient consumption, output dispatch, persistent world-object creation, and job snapshot visibility.
