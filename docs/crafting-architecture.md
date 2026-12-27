# Crafting architecture

## Scope

Crafting is an independent, data-driven subsystem. Recipe definitions describe what is required and what is produced; registries make definitions available; dedicated knowledge, evaluation, execution, participation, output, and persistence services own their respective behaviors. The eight architecture milestones are implemented and covered by the headless test suite. The remaining boundary is integration with a future disk save/load orchestrator. The first autonomous fire-crafting loop is now connected to Meeple behavior.

## Current data model

- `CraftingIngredient`: canonical material ID and required quantity.
- `CraftingRequirement`: extensible requirement category, key, expected value, and whether it is mandatory.
- `CraftingOutputDefinition`: output destination, item category, stable output ID, quantity, and configuration payload.
- `CraftingRecipe`: stable ID, display information, ingredients, method ID, knowledge key, requirements, work duration, participation mode, output, placement/discovery metadata, and initial-knowledge metadata.
- `CraftingRecipeRegistry`: validates and stores recipe resources by stable ID. It rejects invalid definitions and duplicate IDs.
- `CraftingKnowledge`: records recipe knowledge on an individual profile, including acquisition source and timestamp. It keeps recipe knowledge separate from object/language knowledge.
- `CraftingEligibilityEvaluator`: performs read-only checks for individual knowledge, ingredient availability, participation mode, method availability, recipe requirements, and placement conditions. It returns structured mandatory failures and optional warnings without consuming or reserving resources. When an output-handler catalogue is supplied, it also rejects recipes whose destination has no registered handler.
- `CraftingJob`: records one job lifecycle, progress, participants, contribution, resource reservation/consumption, output definition, and state history.
- `CraftingMethod` / `BasicTimedCraftingMethod`: method interface and a minimal elapsed-work implementation for the initial `fire_making` method ID.
- `CraftingMethodRegistry`: resolves method modules by stable ID.
- `CraftingJobManager`: owns job transitions, prevents double-allocation through per-profile reservations, consumes ingredients only on completion, releases reservations on interruption/cancellation, coordinates participants, dispatches completed outputs, and exposes versioned snapshot/restore APIs.
- `CraftingOutputHandlerRegistry`: maps output destination types to independent handlers.
- `CraftingInventoryOutputHandler` / `CraftingWorldObjectOutputHandler`: demonstrate portable inventory results and persistent world-object results.
- `CraftingWorldObject`: a data-backed world-object projection with stable identity; feature-specific visuals and behavior remain separate.
- `CraftingLearningService`: scores experimentation interest from curiosity, creativity, learning, risk tolerance, patience, persistence, related knowledge, experience, goal relevance, resources, and circumstances. It records experiments and exposes separate observation, teaching, experience, and shared-knowledge pathways.
- `CharacterProfile.known_recipes` / `crafting_experiments`: per-individual recipe-knowledge and experiment-evidence records, retained with the profile Resource.

Recipe assets live in `data/recipes/`. GDScript implementations live in `scripts/crafting/`.

## Primitive crafting expansion

The following nine data-driven recipes extend the primitive campfire. They are registered at world initialization but are not granted as innate knowledge; each Meeple must acquire each recipe individually through the existing learning, observation, teaching, or experimentation pathways.

| Recipe | Ingredients | Required tools (not consumed) | Method ID | Output category |
|---|---|---|---|---|
| Stone Hammer | 1 stone, 1 stick, 1 rope | None | `binding` | Tool |
| Rope | 5 plant fibers | None | `weaving` | Tool |
| Stone Knife | 1 stone, 1 stick, 1 rope | Stone Hammer | `stone_shaping_binding` | Tool |
| Stone Axe | 1 stone, 1 stick, 2 ropes | Stone Hammer | `stone_shaping_binding` | Tool |
| Stone Spear | 1 stone, 1 stick, 1 rope | Stone Hammer | `stone_shaping_binding` | Weapon |
| Torch | 1 stick, 3 plant fibers | None | `wrapping_ignition` | Lighting |
| Woven Basket | 12 plant fibers, 4 sticks | None | `weaving_binding` | Tool |
| Sleeping Pad | 20 plant fibers, 4 sticks, 2 ropes | Stone Knife | `weaving` | Furniture |
| Lean-to | 25 sticks, 40 plant fibers, 5 ropes, 1 Sleeping Pad | Stone Axe and Stone Hammer | `building_binding_weaving` | Shelter |

Tool requirements are checked against the available inventory of the participating Meeples. They are not ingredient reservations and are not consumed when crafting completes. Cooperative jobs may use tools pooled from their active participants. Recipes without a listed tool have no additional tool requirement.

The Stone Hammer is the foundation for stone shaping. Rope is crafted from plant fibers and is an ingredient in the hammer, knife, axe, spear, and lean-to. The Stone Knife gates the Sleeping Pad; the Sleeping Pad and both the Stone Axe and Stone Hammer gate the Lean-to. The Lean-to is a persistent world-object output and references the authored `res://blender/lean_to_shelter.glb` model. Portable inventory items retain their model configuration in each Meeple profile so inventory/equipment presentation can instantiate the correct GLB without changing the quantity-based inventory representation. Current asset mappings are Stone Hammer → `res://blender/stone_hammer.glb`, Stone Knife → `res://blender/stone_cleaver.glb`, Stone Axe → `res://blender/stone_axe.glb`, Stone Spear → `res://blender/stone_spear.glb`, Rope → `res://blender/rope_bundle.glb`, Torch → `res://blender/torch.glb`, Woven Basket → `res://blender/woven_basket.glb`, and Sleeping Pad → `res://blender/sleeping_pad.glb`. The Torch GLB is configured to loop its embedded animation whenever its visual is instantiated. The rope bundle model is the current presentation for crafted Rope; the separate rope coil remains unused. Output categories classify the item independently of its inventory/world-object destination. `CraftingItemVisualFactory` loads portable item models directly from GLB files, repairs degenerate source transforms, and optionally starts a looping embedded animation. This is the rendering entry point for inventory/equipment presentation; the current quantity inventory does not itself create held-item attachments.

The method IDs represent each recipe's complete named process sequence. They currently use the existing generic elapsed-work method implementation; detailed physical tool behavior and item features remain deferred for later individual design.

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

## Implemented job lifecycle

The current job manager implements this lifecycle:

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

## Current implementation boundary

The framework now covers all eight architecture milestones: data-driven recipes and method modules; individual knowledge and acquisition provenance; structured eligibility; safe job execution and reservations; solo/cooperative participation; inventory and persistent world-object outputs; behavior-facing experimentation and learning interfaces; and end-to-end/extensibility validation.

The primitive campfire output is a persistent data-backed `CraftingWorldObject` node with stable identity and its configured `initial_state`. It now instantiates the existing animated `blender/campfire/campfire.glb` and its flickering-light script. Nearby Meeples pool their inventories, stop to work together, and autonomously start the recipe when the required materials are available. A Meeple resting within 4.5 metres of a lit fire recovers fatigue at 0.15 points per second.

Completed world objects are stored in `WorldStateStore` and restored with their streamed hex. Profile Resources retain recipe knowledge and experiment evidence. `CraftingJobManager` exposes versioned snapshot/restore methods that rebuild participant references and reservations; these methods are ready for a future save-game layer, but the project does not yet have a general disk save/load orchestrator to call them automatically.

Meeple and world APIs expose crafting requests, participation, experimentation-interest scoring, experiment recording, observation, teaching, experience-based learning, and sharing. The initial campfire is now autonomously pursued when the nearby society has enough pooled materials; other crafting and learning choices remain behavior-planner decisions. There is no player-facing crafting menu or forced experimentation. The registry/handler/method extensibility test verifies that a new recipe and a new method can execute without modifying the generic job manager.

Only inventory-item and world-object output handlers are currently implemented. Structure, consumable, transformation, and environmental-effect handlers remain explicit extension points. Stone size, weight, and carrying restrictions remain out of scope.
