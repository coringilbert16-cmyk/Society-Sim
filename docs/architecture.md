# Architecture overview

**Status:** Current implementation guide; consolidation work is tracked by [Issue #99](https://github.com/coringilbert16-cmyk/Society-Sim/issues/99).

This document describes the known runtime boundaries and the intended direction for ongoing cleanup. It distinguishes the live runtime from isolated prototypes and tooling. It is not a claim that every planned system is complete.

## Runtime entry point

- `project.godot` selects `scenes/main.tscn`.
- `scenes/main.tscn` creates the root node and attaches `scripts/world.gd`.
- `scripts/world.gd` currently constructs and connects the live world systems, spawns Meeples, and coordinates world lifecycle operations.

The world script remains a broad integration point. Its long-term role is composition and high-level coordination; subsystem-specific loops and lifecycle details should live with the subsystem that owns them. Refactoring must preserve existing behavior and be performed in tested stages.

## Authoritative runtime boundaries

| Area | Current implementation | Ownership |
|---|---|---|
| World composition | `scripts/world.gd` | Constructs systems, connects dependencies, coordinates high-level runtime lifecycle |
| Canonical world coordinates | `scripts/world_hex_grid.gd` and related hex registry code | Hex identity and coordinate conversion |
| Terrain data | `scripts/world_terrain_generator.gd` | Deterministic terrain sampling and terrain data inputs |
| Live terrain presentation | `scripts/world_hex_terrain_renderer.gd`, `scripts/world_hex_terrain_mesh_builder.gd` | Streamed terrain sections, shared mesh construction, LOD and terrain visual state |
| Interest and discovery state | `scripts/world_interest_controller.gd` | Meeple interest reconciliation and hex state transitions |
| Streaming work | `scripts/world_streaming_scheduler.gd` | Prioritized, bounded dispatch of world transition work |
| Environment records | `scripts/world_environment_data_cache.gd` | Deterministic plain-data environment records and cell/chunk indexing |
| Environment node lifecycle | `scripts/world_environment_lifecycle.gd`, `scripts/world_environment_factory.gd`, `scripts/world_environment_library.gd` | Active-cell ownership, persistent discovered-object registries, activation/deactivation ordering, object creation and shared resources |
| World mutations | `scripts/world_state_store.gd` | In-session authoritative mutation and dynamic-resource state |
| Perception | `scripts/world_perception_index.gd` | Spatial indexing of live perceivable objects |
| Meeple runtime | `scripts/meeple.gd` | Individual character node and coordination of its data and delegated controllers |
| Character data | `scripts/characters/character_profile.gd`, `character_state.gd`, `character_experience.gd` | Individual profile, current state, and accumulated experience |
| Traits and abilities | `scripts/characters/trait_catalog.gd`, `trait_generator.gd`, `developed_ability.gd` | Trait definitions, generation, and developed abilities |
| Movement and animation | `scripts/characters/meeple_movement_controller.gd`, `meeple_action_animation.gd`, `meeple_articulation.gd` | Movement timing, action poses, and imported-rig articulation |
| Vision and knowledge | `scripts/characters/vision.gd`, `world_knowledge.gd`, `discovery_language.gd` | Observation, individual knowledge, and discovery language |
| Physical interactions | `scripts/characters/world_interactions.gd` | Breaking, pickup, eating, and resulting interaction effects |
| Crafting | `scripts/crafting/` | Recipe definitions/registry, eligibility, knowledge, learning, methods, jobs, participation, and outputs |
| Camera | `scripts/world_camera_controller.gd` | Shared world camera, input, movement, zoom, and terrain clearance |
| Selection and HUD | `scripts/meeple_selection_controller.gd` | Meeple hit testing, selection, highlighting, and information panel |
| Environment visuals | `scripts/berry_bush.gd`, `scripts/resource_pickup.gd`, and environment library/factory | Live environmental object behavior and presentation |
| Meeple interactions | `scripts/characters/meeple_interaction_controller.gd` | Per-Meeple visible-object discovery, target selection, gathering/eating/breaking attempts, and interaction cooldown/state |

The table is an ownership guide, not an exhaustive call graph. Verify actual call sites before moving or deleting code.

## World data, lifecycle, and presentation

The world uses canonical hex identity and deterministic procedural generation. The live streaming path is hex-based. Square coordinates may be used as deterministic data/cache partitions; they are not a second scene ownership system.

The intended separation is:

- **World data** describes deterministic terrain, environment records, stable IDs, and mutations. It should not require scene nodes or rendering resources.
- **Interest/state** tracks which cells are unknown, remembered, or active based on Meeple ownership.
- **Streaming scheduler** dispatches prioritized work within measured budgets.
- **Environment lifecycle** creates live object nodes for active cells and persists/restores their mutable state across activation.
- **Perception index** indexes live perceivable objects and changes with their lifecycle.
- **Terrain renderer** presents terrain independently of environmental object ownership and Meeple perception.

Scene nodes and render meshes are projections of world data, not the authority for persistent world state. See [World Streaming and Rendering Architecture](world-streaming-architecture.md) for the detailed contract and regression requirements.


### Renderer and articulation comparison (2026-12-27)

The complete tracked source-tree consumer check resolved the renderer duplication:

- `scripts/world.gd` constructs `scripts/world_hex_terrain_renderer.gd` for the live world.
- `scripts/terrain_renderer_prototype.gd` is loaded only by `scenes/terrain_renderer_prototype.tscn` and its benchmark test; it remains an intentional isolated benchmark.
- Both renderers use `scripts/world_hex_terrain_mesh_builder.gd`. The builder was renamed from `terrain_prototype_mesh_builder.gd` because it is shared by production and benchmark paths.
- `scripts/world_terrain_renderer.gd` and `scripts/voxel_terrain.gd` were referenced only by a legacy test block in `tests/headless_discovery_resources.gd`. That test exercised a retired renderer rather than the live renderer and was removed. Dedicated live-renderer and prototype tests remain.
- The Blender-folder copy was an unused GDScript duplicate, not a Blender tool. The tracked scenes, scripts, tests, and import settings contained no consumer for it; Blender cannot execute Godot GDScript as a Blender script. Git history shows it was added beside the model assets, then had its `class_name` removed to avoid duplicate Godot global-class registration. The duplicate and its unused `.uid` sidecar have now been removed. `scripts/characters/meeple_articulation.gd` remains the sole runtime implementation and is covered by the articulation integration test.

**Disposition:** one production renderer, one isolated benchmark renderer, one shared mesh builder, and one authoritative runtime articulation script remain. Both duplicate-implementation audits are complete.

## Terrain renderer status

`scripts/world_hex_terrain_renderer.gd` is the live renderer referenced by the world composition script. It shares `scripts/world_hex_terrain_mesh_builder.gd` with the isolated `scripts/terrain_renderer_prototype.gd` benchmark scene. The builder is production code despite the benchmark's separate scene and telemetry; the prototype renderer itself is not part of the live world.

The former `scripts/world_terrain_renderer.gd` and `scripts/voxel_terrain.gd` path was retired after a complete source-tree consumer check found only an obsolete test block using it. That test block was removed; current live-renderer and prototype tests remain.

## Character responsibilities

`scripts/meeple.gd` represents an individual Meeple and coordinates its authoritative profile/state, movement, crafting participation, fire-rest behavior, activity history, and controller setup. Visible-object discovery and environmental interaction decisions live in `scripts/characters/meeple_interaction_controller.gd`; movement and presentation remain in their existing controllers/factory. The interaction controller owns its per-individual scan cursor, cooldown, and attempted-interaction history while using the Meeple's authoritative profile/state and public activity/animation methods.

Avoid creating a separate script for every action or trivial helper. Keep individual profile/state/experience authoritative and preserve existing behavior and animation contracts.

`scripts/characters/meeple_articulation.gd` is the sole authoritative runtime articulation script. A duplicate GDScript file formerly stored beside the Blender model assets was removed after confirming it had no project consumers and was not part of a Blender execution workflow.

## Update scheduling and performance

World streaming has dedicated interest and scheduling components. Other periodic or per-frame work, including character perception, crafting progression, terrain illumination, and environment lighting, may have independent update schedules.

Do not centralize all updates merely for uniformity. First identify the actual loops and measure their cost. Prefer change-driven updates when a source value changes, but preserve visual and simulation timing. Performance changes require focused regression tests and runtime measurements.

### Current update-loop inventory (2026-12-27)

This is a source-level inventory of the active runtime loops and event timers. It records where work currently happens; it is not a performance profile and does not establish that any loop is a bottleneck.

| Owner | Cadence | Current work |
|---|---|---|
| `world.gd::_process` | Every frame | Dispatches budgeted streaming work and advances active crafting jobs. Reconciles Meeple visibility every 0.2 seconds. |
| `meeple.gd::_process` | Every frame per Meeple | Advances character state, crafting-job synchronization, rest/wandering and movement, visible discoveries, and fire-crafting consideration. The movement controller is called from this loop rather than running its own process callback. |
| `vision.gd::_process` | Every 0.2 seconds per Meeple | Queries nearby active perceivable objects and applies the vision-cone test. |
| `world_hex_terrain_renderer.gd::_process` | Every frame | Updates terrain illumination shader uniforms, advances incremental chunk construction, and refreshes camera-based streaming every 0.25 seconds. Tree illumination/material traversal runs every 0.2 seconds. |
| `world_camera_controller.gd::_process` | Every frame | Handles camera movement/rotation input and terrain-clearance correction. |
| `meeple_selection_controller.gd::_process` | Every frame | Checks the selected Meeple HUD; content is rebuilt only while a selection and visible panel exist. |
| `meeple_articulation.gd::_process` | Every frame while enabled | Applies skeleton pose rotations only when its dirty flag is set; it is not continuously recomputing poses. |
| `world_runtime_diagnostic_overlay.gd::_process` | Every frame, with a 2-second refresh gate | Collects and formats the diagnostic snapshot. |
| `berry_bush.gd` timer | One-shot on harvest/restoration | Schedules regrowth at the stored deadline; no per-frame polling loop. |
| `meeple_action_animation.gd` | Awaited timers | Sequences action-pose return using 0.38-second and 0.2-second waits; no separate process loop. |

The standalone `terrain_renderer_prototype.gd` has its own per-frame camera/benchmark loop, 0.25-second streaming refresh, 0.5-second HUD refresh, and 30-second benchmark summary. It is isolated to the benchmark scene and is not part of the live game's runtime workload.

**Profiling candidates, not approved optimizations:** the live terrain renderer's per-frame illumination uniform writes; its 0.2-second traversal of illuminated tree nodes and their mesh/material surfaces; per-Meeple vision scans; per-Meeple decision/discovery work; and the per-frame selected-HUD refresh. Measure these under representative five-Meeple sessions before changing cadence, caching, or event scheduling. Preserve current simulation, visibility, and visual response timing unless measurements and regression tests justify a change.

Shared geometry/material resources should be owned by reusable libraries or caches where appropriate. Per-instance mutable state belongs to the instance or world-state record, not to shared resources.

## Repository conventions

- `scenes/`: Godot scene files.
- `scripts/`: runtime GDScript and isolated prototype scripts.
- `scripts/characters/`: character-specific data and behavior.
- `scripts/crafting/`: crafting subsystem.
- `tests/`: automated/headless verification scripts.
- `blender/`: Blender source assets and Blender-side workflows.
- `assets/`: authored content such as terrain textures.
- `docs/`: maintained architecture, implementation, and design references.
- Godot-generated import/cache files are not authoritative source content.
- Blender backup files (for example, `.blend1`) are local working artifacts and should not be committed unless deliberately required.

Use `meeple` terminology consistently in runtime script names, identifiers, and user-facing text.

## Validation

The GitHub Actions workflow at `.github/workflows/headless-tests.yml` imports the project with Godot 4.8 and runs the individual headless test scripts declared there. Coverage includes crafting architecture and lifecycle, knowledge/learning, resource interactions, rock models, terrain rendering, and related world integration.

Headless tests do not validate all live rendering, camera, lighting, long-session performance, or editor-import behavior. Run the live game in Godot for changes affecting those systems. Record measured results rather than assuming that architectural simplification automatically improves performance.


## Verified cleanup findings (2026-12-26)

The first source-level pass confirmed the following:

- `scenes/main.tscn` instantiates `scripts/world.gd`; `world.gd` constructs the production `world_hex_terrain_renderer.gd` in its startup path.
- `scenes/terrain_renderer_prototype.tscn` explicitly instantiates `terrain_renderer_prototype.gd`. The prototype is therefore an intentional standalone benchmark scene, not a second live-world renderer.
- `world.gd` also contained a legacy `_create_terrain()` path that instantiated `voxel_terrain.gd`, but startup never called it and no other reference to its private field/helper existed in that script. The unused preload, field, and helper have been removed.
- `_flush_terrain_render_work()` was an empty method called once after each streaming scheduler pass. The live renderer owns and processes its own bounded chunk-build queue, so the no-op call and method have been removed.
- The unused `world_terrain_renderer.gd` and its `voxel_terrain.gd` geometry dependency were removed after the full scene/script/test consumer inventory found only an obsolete legacy-renderer test block. That block was removed; live-renderer and standalone-prototype coverage remain.
- The Blender-tree articulation copy and runtime articulation script are near-duplicates, but their small differences and possible Blender-side consumers have not yet been resolved. Neither copy has been deleted.

### Coordinator responsibility map

`world.gd` currently acts as both composition root and runtime facade. Its functions cluster into these domains:

| Domain | Current responsibilities |
| --- | --- |
| Composition/startup | Seed and service setup, lighting, camera, Meeple creation, terrain renderer construction |
| Crafting facade | Recipe registration, individual knowledge initialization, job lifecycle, learning/experimentation, persistence |
| Interest and streaming | Meeple footprint reconciliation, activation/deactivation scheduling, frame-budgeted work |
| Environment lifecycle | Procedural record discovery, tree/bush/rock node creation, dynamic object restoration, persistence and cleanup |
| Perception | Per-cell object indexing and observer-local queries |
| Diagnostics | Population, visibility, cache, performance, and runtime overlay reporting |

The largest safe next extraction is the environment lifecycle, but it must preserve the current ordering between state persistence, node cleanup, perception unindexing, cache release, and terrain state changes. This is a dependency-sensitive extraction, not a mechanical file split.

### Measurement guardrail

The terrain renderer currently uploads Meeple illumination uniforms every frame and scans illuminated tree nodes on a 0.2-second cadence. The tree scan also lazily duplicates imported surface materials once per mesh and then updates cached material colors. These are candidates for profiling, not confirmed bottlenecks. No scheduling or rendering behavior has been changed as part of this pass.


### Redundant persistent-node registries removed

The world coordinator previously held both ID-keyed dictionaries and parallel arrays for persistent berry bushes and trees. The arrays duplicated the same node references: the berry-bush array had no readers, and the tree array was used only for deactivation-time persistence. The unused berry-bush array was removed; tree persistence now iterates the authoritative ID-keyed tree registry directly. This removes redundant mutable state without changing object ownership, IDs, creation, discovery, or persistence order.


### Runtime diagnostics component

The on-screen runtime snapshot and its two-second refresh loop now live in `scripts/world_runtime_diagnostic_overlay.gd`, a dedicated child component configured by the world at startup. The world retains ownership of the underlying diagnostic queries and performance counters; the overlay is a presentation consumer. This keeps diagnostic UI construction, formatting, and refresh scheduling out of the world composition/streaming coordinator without duplicating the metrics source. The live terrain integration test now checks that the component and label are created.


### Meeple visual asset boundary

GLB loading, direct runtime glTF parsing, fallback geometry construction, imported-visibility normalization, mesh counting, and skeleton detection now live in `scripts/characters/meeple_visual_factory.gd`. `meeple.gd` consumes the returned visual and metadata, then remains responsible for attaching the existing articulation, action-animation, and movement controllers. Model diagnostics and world-space bounds remain on Meeple because they inspect the live instantiated node hierarchy. This is a presentation/asset-loading extraction; it does not change the authored model, scale, fallback shape, controller setup, or movement behavior.

### Environment lifecycle service extraction (2026-12-27)

The lifecycle boundary is now implemented in `scripts/world_environment_lifecycle.gd`. The service owns the active-cell node lists and persistent discovered tree, bush, and rock registries together. `world.gd` remains the composition root and exposes narrow compatibility facades for existing world systems and tests.

The service receives explicit collaborators from `world.gd`: deterministic environment-data cache, world-state store, perception index, shared performance metrics, and callbacks for terrain state, terrain sampling, object creation, pickup creation, state persistence, dynamic-object registration, vision clearing, and timing samples. It does not take ownership of those collaborators.

**Activation sequence remains unchanged:**

1. Mark the hex Active in the terrain renderer.
2. Create the per-cell live-node list and return early if the cell already has one.
3. Acquire deterministic environment records and contributing chunk coordinates.
4. Instantiate non-tree records; discovered trees remain world-resident.
5. Restore dynamic pickups and persistent crafting world objects, filtering records to the canonical hex.
6. Index the completed active-cell objects and perceivable descendants.
7. Publish activation timings and counts through the shared metrics dictionary.

**Deactivation sequence remains unchanged:**

1. Clear Meeple visible-object references before disposing active-cell nodes.
2. Persist pickups and other mutable objects, including relevant child state.
3. Persist world-resident trees and rocks belonging to the departing hex without freeing or unindexing them.
4. Queue-free active-cell nodes and erase the cell ownership entry.
5. Unindex active-cell objects from perception.
6. Release environment-cache references.
7. Mark terrain Remembered and publish deactivation metrics.

The new `tests/world_environment_lifecycle_test.gd` exercises activation and reactivation, dynamic pickup mutation and stable-ID restoration, persistence-before-cleanup, vision-reference clearing, active-object unindexing, persistent-tree retention, terrain-state changes, and cache-reference release. It is included in the Godot 4.8 headless workflow.

**Boundary decision:** lifecycle state and operations now have one cohesive owner. `world.gd` retains the integration facade and the independent world-wide callbacks; cache, state store, factory, perception, renderer, and diagnostics remain their own subsystems. No update scheduling or terrain behavior was changed by this extraction.

## Consolidation summary (2026-12-27)

| Area | Before | Current |
|---|---|---|
| World composition | `world.gd` held active-cell and persistent discovered-object registries plus lifecycle implementation. | `world.gd` remains the composition root; `world_environment_lifecycle.gd` owns those registries and the activation/deactivation lifecycle behind narrow world facades. |
| Terrain rendering | Live hex renderer coexisted with an unused legacy renderer and its old `voxel_terrain.gd` dependency. | `world_hex_terrain_renderer.gd` is the sole production renderer. The unused legacy path and its obsolete test-only coverage are removed. |
| Terrain mesh building | Shared production/benchmark builder had a prototype-only filename. | `world_hex_terrain_mesh_builder.gd` is explicitly shared by the live renderer and isolated benchmark. |
| Meeple articulation | Equivalent GDScript implementations existed in runtime and Blender asset folders. | `scripts/characters/meeple_articulation.gd` is the sole runtime implementation; the unused asset-folder copy and UID sidecar are removed. |
| Other cohesive responsibilities | Diagnostics UI and GLB/fallback visual construction were embedded in their coordinators. | Runtime diagnostics and Meeple visual asset construction have dedicated components. |

**Intentionally retained prototype:** `scenes/terrain_renderer_prototype.tscn` with `scripts/terrain_renderer_prototype.gd` and `tests/terrain_renderer_prototype_test.gd`. This is a standalone camera/LOD benchmark with frame, memory, and chunk-build telemetry; it is not an alternate live-world renderer. It shares the production mesh builder.

The headless Godot 4.8 workflow passed after the lifecycle extraction (run #1652). This establishes source/import and automated regression coverage, not a substitute for testing the live renderer and simulation in the Windows Godot editor. Runtime profiling remains intentionally pending; no scheduling or illumination cadence was changed without measured evidence.



### Meeple interaction boundary (2026-12-27)

Visible-object discovery and interaction selection have been extracted from `meeple.gd` into `scripts/characters/meeple_interaction_controller.gd`. The controller owns the scan cursor, interaction cooldown, per-instance attempted-method tracking, target selection, and calls to the world-knowledge registry for gathering, eating, and breaking. It receives the owning Meeple, vision component, world, profile, and state during setup; it does not duplicate character data. The Meeple remains the composition point and exposes activity recording and action-animation entry points. This is one cohesive interaction subsystem, not a separate script per action. The headless discovery/resource test verifies controller construction and that it uses the authoritative character profile. No interaction rules, scan cadence, animation names, or resource effects were intentionally changed.
