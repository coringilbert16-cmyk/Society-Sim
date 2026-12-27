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
| Terrain data | `scripts/world_terrain_generator.gd`, `scripts/voxel_terrain.gd` | Deterministic terrain sampling and terrain data/geometry inputs |
| Live terrain presentation | `scripts/world_hex_terrain_renderer.gd` | Streamed terrain sections, mesh presentation, LOD and terrain visual state |
| Interest and discovery state | `scripts/world_interest_controller.gd` | Meeple interest reconciliation and hex state transitions |
| Streaming work | `scripts/world_streaming_scheduler.gd` | Prioritized, bounded dispatch of world transition work |
| Environment records | `scripts/world_environment_data_cache.gd` | Deterministic plain-data environment records and cell/chunk indexing |
| Environment node lifecycle | `scripts/world_environment_factory.gd`, `scripts/world_environment_library.gd` | Creation/restoration of live environment objects and shared object resources |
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


### Renderer and articulation comparison (2026-12-26)

A targeted source comparison confirms the production renderer selection and narrows the remaining cleanup decisions:

- `scripts/world.gd` preloads `scripts/world_hex_terrain_renderer.gd`; this is the renderer constructed by the live world. The main scene starts `world.gd`.
- `scripts/terrain_renderer_prototype.gd` remains an isolated camera/LOD benchmark implementation. Its documented standalone scene and benchmark telemetry are intentional; it is not the live world's renderer.
- `scripts/world_terrain_renderer.gd` is not preloaded or called by `world.gd`. It is a separate retained-section/remembered-overlay implementation. Its repository-wide scene, test, and tooling consumers have not yet been conclusively inventoried, so it remains untouched.
- The two articulation files have equivalent executable logic after excluding comments and the runtime-only `class_name MeepleArticulation` declaration. The Blender-tree copy is therefore not currently a distinct implementation; however, its actual Blender authoring/tooling use has not been established. Keep the copy until that workflow is confirmed, rather than deleting a potentially useful authoring-side reference.

**Disposition:** the live renderer is unambiguous, and the standalone benchmark has a clear purpose. The full renderer/build-path consumer audit and Blender-side articulation workflow audit remain open; no candidate implementation was deleted in this comparison. The related Issue #99 checklist items should remain unchecked until those remaining consumers are verified.

## Terrain renderer status

`scripts/world_hex_terrain_renderer.gd` is the live renderer referenced by the world composition script. `scripts/terrain_renderer_prototype.gd` and `scripts/terrain_prototype_mesh_builder.gd` support the isolated prototype scene and its tests. They must not be treated as alternate live renderers without an explicit integration change.

`scripts/world_terrain_renderer.gd` is a separate renderer implementation that remains in the repository. Its current consumers and test value must be verified before deciding whether it should be retained, adapted, or retired. Do not delete it solely because another renderer is live.

## Character responsibilities

`scripts/meeple.gd` represents an individual Meeple and coordinates multiple concerns. Its long-term role should be limited to owning individual state, initializing its controllers, and providing a narrow public interface. Cohesive responsibilities may be delegated to controllers/services where doing so reduces coupling.

Avoid creating a separate script for every action or trivial helper. Keep individual profile/state/experience authoritative and preserve existing behavior and animation contracts.

There are two articulation script files in the repository:
- `scripts/characters/meeple_articulation.gd` is the runtime script.
- `blender/Meeple/meeple_articulation.gd` is in the Blender asset workflow tree.

Their overlap is known. The Blender-side copy must be checked for actual tooling consumers before it is removed or replaced with a documented shared source. Do not assume identical-looking files are interchangeable.

## Update scheduling and performance

World streaming has dedicated interest and scheduling components. Other periodic or per-frame work, including character perception, crafting progression, terrain illumination, and environment lighting, may have independent update schedules.

Do not centralize all updates merely for uniformity. First identify the actual loops and measure their cost. Prefer change-driven updates when a source value changes, but preserve visual and simulation timing. Performance changes require focused regression tests and runtime measurements.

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
- `world_terrain_renderer.gd` remains in the repository pending a complete consumer/reference inventory. It is not selected by the main scene's production startup path; absence from that one path is not sufficient evidence to delete it.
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

### Environment lifecycle dependency audit

The activation/deactivation path was traced before extracting it. The current call order is intentionally preserved until a lifecycle component can own the shared state it mutates.

**Activation sequence (`_activate_hex`):**

1. Mark the hex Active in the terrain renderer.
2. Create the per-cell live-node list and return early if the cell already has one.
3. Acquire the deterministic environment-data cache entry and its contributing chunk coordinates.
4. Instantiate the cell's non-tree records through `WorldEnvironmentFactory`; discovered trees remain world-resident and are not recreated as streamed objects.
5. Restore dynamic pickups and persistent crafting world objects from `WorldStateStore`, filtering chunk records back to the canonical hex.
6. Index the completed live-node list and its perceivable descendants in `WorldPerceptionIndex`.
7. Publish activation diagnostics and timings through the world's performance metrics.

**Deactivation sequence (`_remember_hex`):**

1. Clear every Meeple's visible-object references before disposing any active-cell nodes.
2. Persist each live pickup back into the dynamic-object store; persist other mutable objects and separately discovered child instances where required.
3. Persist world-resident trees and rocks belonging to the departing hex without deleting or unindexing those permanent nodes.
4. Queue-free the active-cell node list and remove its ownership entry.
5. Unindex the active-cell objects from perception.
6. Release the cell's cache references, allowing unreferenced generated data chunks to be discarded.
7. Change the terrain presentation to Remembered and publish deactivation diagnostics.

**Ownership and coupling found:**

| Concern | Current owner | Lifecycle dependency |
| --- | --- | --- |
| Active-cell node ownership | `world.gd: cell_object_nodes` | Activation creates; deactivation persists, frees, and erases |
| Persistent discovered trees/bushes/rocks | `world.gd: persistent_*_nodes_by_id` | Deactivation must persist trees/rocks by their owning hex but leave nodes alive |
| Deterministic records and chunk reference counts | `world_environment_data_cache.gd` | Acquired once per cell and released only after node cleanup and perception unindex |
| Mutable object state and dynamic/persistent objects | `world_state_store.gd` | Factory restore on creation; world callbacks persist or register live mutations |
| Node construction and resource pickup creation | `world_environment_factory.gd` | Called by both streamed and persistent-discovery paths |
| Spatial perception index | `world_perception_index.gd` | Active-cell index is removed after nodes are queued for deletion; permanent objects use separate owner keys |
| Terrain state | `world_hex_terrain_renderer.gd` via `world.gd` | Must be set Active before activation and Remembered after deactivation |
| Vision references and performance metrics | Meeple Vision nodes and `world.gd` | World-wide clear and per-stage timing remain coordinator responsibilities |

This audit shows that activation/deactivation is not yet a self-contained service: the same registries and factories also serve first-discovery creation, crafting outputs, resource interactions, and persistent world objects. Moving the two methods alone would leave lifecycle ownership split between the new component and the world facade. The safe next boundary is a cohesive environment-world service that owns active-cell node lists and persistent discovered-object registries together, with explicit collaborators for cache, state store, factory, perception, terrain-state updates, vision clearing, and diagnostics. That is a larger ownership change than a method extraction.

**Decision:** do not extract the lifecycle methods in this pass. Keep their current implementation and ordering intact. Before that ownership change, add focused integration coverage for: activation restoring generated and dynamic objects; deactivation persisting pickup/object mutations before cleanup; perception unindexing after cleanup while persistent trees/rocks remain indexed; cache reference release; and reactivation restoring the same stable IDs and state. Existing coverage exercises deterministic cache records, persistent tree/bush discovery, and portions of the live scene, but does not directly assert this complete activation/deactivation contract.