# Procedural world streaming plan

**Status:** Deterministic generation and chunk ownership are implemented; runtime streaming and unloading remain disabled.  
**Tracking issue:** [#24 — Implement persistent procedural world streaming around Meeples](https://github.com/coringilbert16-cmyk/Society-Sim/issues/24)  
**Working branch:** `feature/procedural-world-streaming`

## Goal

Replace the current always-generated finite map with one persistent, deterministic world that only instantiates terrain and environmental objects near active Meeples. Every Meeple explores the same world. Their positions determine which chunks are loaded; they do not determine what the world contains.

The initial implementation is about reliable streaming and persistence, not new terrain art or more elaborate environmental simulation.

## Current implementation baseline

Inspected on `main` before planning:

- `scripts/world.gd` is the runtime orchestrator. It currently creates the terrain, all environmental objects, all 30 Meeples, camera, and selection UI in `_ready()`.
- `scripts/voxel_terrain.gd` already builds terrain meshes in chunks of **16 metres**, but eagerly builds a fixed **12 × 8** grid (192 × 128 metres) at startup. Chunk indices are currently non-negative and bounded.
- The river is built as one mesh spanning the current finite world.
- Berry bushes, their berry children, trees, and rocks are created globally by `world.gd`, not owned by terrain chunks.
- Terrain and river formulas contain assumptions tied to the current finite bounds. These need to become coordinate-based rules that remain valid as the player explores beyond the initial rectangle.
- Environmental placement uses one sequential world RNG. Regenerating a chunk independently would change placements unless random streams are derived from the world seed and chunk coordinates.
- Some discovery/object IDs use runtime instance IDs. These are not stable across unload/reload.
- Meeple vision and interaction code works with live scene nodes. Unloading an object while an interaction or knowledge operation still holds a reference needs to be handled deliberately.
- `docs/architecture.md` identifies `world.gd` as the current integration point and notes that its responsibilities are broad. Keep this feature focused; do not refactor unrelated world orchestration as part of it.

## Target architecture

### 1. World definition

- One world seed belongs to the world, not to an individual Meeple.
- World generation is a pure function of the seed, world coordinates, and generation rules wherever practical.
- Use signed chunk coordinates so the world can expand in every direction.
- Keep the existing 16 m chunk size as the starting point.
- The same seed and coordinates must always reproduce the same initial terrain and environmental placement.
- Generation must not depend on which Meeple visits first or on the order in which chunks are requested.

### 2. Chunk coordinates and generation

- Convert world positions to signed chunk coordinates using floor-based division (including negative coordinates).
- Each chunk owns its terrain mesh and the environmental scene objects placed within its bounds.
- Terrain generation samples the same global height function on both sides of a chunk boundary. Neighboring chunks must not independently invent incompatible edge heights.
- Convert the river into chunk-owned segments rather than one full-world mesh. River position and surface height must be derived from world coordinates so adjacent segments meet.
- Generate environmental placement with a chunk-local RNG seeded from a stable combination of world seed and chunk coordinates.
- Give each generated object a stable world ID based on its type and deterministic chunk-local identity/coordinates. Do not use runtime instance IDs as persistent identities.

### 3. Chunk manager and streaming

- A single world-level chunk manager owns the loaded-chunk registry.
- Each active Meeple requests chunks within a configurable load radius.
- The required set is the **union** of all Meeple neighborhoods. A chunk needed by two or more Meeples is still instantiated only once.
- Generate missing chunks and attach them to the world. Release chunks no longer needed by any Meeple.
- Use a configurable unload/retention margin beyond the load radius if needed to prevent rapid load/unload churn at chunk edges.
- Chunk generation and release should be incremental enough to avoid a large one-frame stall when several chunks are needed.
- The camera may view beyond the currently simulated region; camera movement must not silently redefine world generation. Camera-driven visual prefetch can be considered later if required.

### 4. Persistent world changes

Rendered chunk nodes are disposable. World state is not.

- Store changes in a world-level state store keyed by stable object/world IDs.
- On chunk generation, apply saved state to generated objects before they become available to Meeple vision/interactions.
- On chunk unload, ensure all mutations have already been written to the state store.
- Preserve at minimum: depleted/harvested resources, removed or broken objects, and later construction/damage state.
- Keep persistent records independent of live Node references.
- Define how discovery/knowledge records refer to stable world IDs so unloading a node does not invalidate an individual's learned information.
- Dynamic pickups and objects created by interactions must also have stable ownership/location and persistence semantics; do not accidentally discard them when their source chunk unloads.

### 5. Rendering and simulation scope

Initial delivery:
- Stream terrain and environmental object visuals.
- Keep the current nearby Meeple perception and interaction behavior working.
- Ensure multiple Meeples share loaded chunks.
- Persist changes across unload/reload.

Later optimization, not part of the first delivery:
- Reduce simulation update frequency or suspend nonessential simulation in distant areas.
- Add visual LOD or other rendering optimizations.
- Add background simulation for unloaded regions.

Do not conflate unloading rendered nodes with deleting or resetting the world state.

## Implementation stages and acceptance checks

### Stage 0 — integration audit

- [x] Inspect current world startup, terrain generation, environmental placement, Meeple movement, vision, discovery, and interactions.
- [x] Record current ownership boundaries and streaming hazards in this document and issue #24.
- [x] Confirm the object lifecycle and references held by vision/interaction systems before implementing unload behavior.

**Exit condition:** A small implementation design identifies the chunk owner, chunk manager API, persistent-state API, and safe unload boundary.

### Stage 1 — deterministic coordinate generation

- [x] Introduce signed world chunk coordinates and coordinate conversion helpers.
- [x] Make terrain generation request one chunk at arbitrary signed coordinates instead of building a fixed grid.
- [x] Make terrain generation coordinate-based at arbitrary signed chunks and replace the finite river centerline with an equivalent world-coordinate formula. Chunk-addressable river mesh generation is implemented.
- [x] Move resource/vegetation placement to deterministic chunk-local generation records, and use those records to populate the current initial map.
- [x] Replace runtime-instance-based IDs for generated trees and use stable chunk-local IDs for bushes, berries, and rocks.
- [x] Add tests for repeatability, negative coordinates, and adjacent river chunk boundaries. Headless CI passed on the Stage 1 implementation.

**Exit condition:** Requesting chunks in a different order produces identical terrain and object placement, with no visible seams.

### Stage 2 — single-Meeple streaming

- [x] Add a world-level chunk manager and loaded-chunk registry.
- [x] Give each chunk ownership of its terrain mesh, river segment, and generated environmental objects.
- [x] Build the existing initial 12 × 8 region through the chunk manager without changing its visible extent.
- [x] Add headless checks for signed chunk ownership, terrain/river attachment, and duplicate-request reuse.
- [ ] Load the configured neighborhood around one Meeple.
- [ ] Unload chunks outside its retention area.
- [x] Include terrain, river segments, and environmental objects in chunk ownership.
- [ ] Keep camera controls and nearby discovery/interactions functional.
- [x] Add manager accessors for loaded chunk count and coordinates.
- [ ] Add a runtime debug readout for loaded chunk count and coordinates.

**Guardrail:** Do not enable unloading until Stage 4 mutation persistence is implemented. Dynamic pickups and interaction mutations still need stable chunk ownership.

**Exit condition:** One Meeple can cross chunk boundaries indefinitely; only nearby chunks are instantiated and previously visited terrain regenerates consistently.

### Stage 3 — multi-Meeple sharing

- [ ] Register every Meeple as a chunk-interest source.
- [ ] Compute the union of all required chunk neighborhoods.
- [ ] Avoid duplicate generation when Meeple neighborhoods overlap.
- [ ] Release a chunk only after no Meeple requires it.
- [ ] Test Meeples moving apart and coming back together.

**Exit condition:** Multiple Meeples can explore independently while sharing a single world and a single loaded instance of each required chunk.

### Stage 4 — persistent mutations

- [ ] Add world-state storage keyed by stable IDs.
- [ ] Persist resource depletion, berry harvest, object removal/breakage, and interaction changes.
- [ ] Restore mutations during chunk generation before objects are discoverable.
- [ ] Ensure discovery/knowledge references remain valid when scene nodes are unloaded.
- [ ] Test unload/reload after mutations, including dynamic pickups.

**Exit condition:** Leaving and revisiting a chunk does not reset any world changes or lose individual knowledge.

### Stage 5 — verification and tuning

- [ ] Test deterministic generation across request orders and repeated runs.
- [ ] Test chunk boundaries, negative coordinates, and river continuity.
- [ ] Test movement across chunk boundaries.
- [ ] Test overlapping and separated Meeple neighborhoods.
- [ ] Test unload/reload persistence for each mutable object type.
- [ ] Confirm loaded node/mesh counts remain bounded by active Meeple neighborhoods.
- [ ] Tune load radius, unload margin, and generation budget based on runtime behavior.

**Exit condition:** The world streams reliably, retains its history, and avoids recreating the entire map.

## Constraints and non-goals

- Do not create a separate world for each Meeple.
- Do not generate terrain differently depending on which Meeple visits an area.
- Do not redesign the current terrain style, add biomes, or expand environmental variety in this feature.
- Do not introduce advanced LOD or distant background simulation before basic streaming and persistence work.
- Do not refactor unrelated camera, HUD, articulation, or character systems.
- Preserve existing discovery and interaction behavior while transitioning object ownership.
- Do not merge to `main` until the feature has been tested in the running Godot project.

## Continuation log

Update this section and issue #24 whenever work pauses or changes stage. Keep commits small and on the working branch.

- **Planning baseline:** `main` inspected; existing terrain is mesh-chunked but all 96 chunks are eagerly generated. River and environmental objects are not streamed. See issue #24 for the initial audit.
- **Current stage:** Stage 2 — chunk ownership implemented; single-Meeple interest-driven streaming is not enabled.
- **Current branch:** `feature/procedural-world-streaming`
- **Recent implementation:** `world_chunk.gd` owns one coordinate's terrain, river, and generated environment; `world_chunk_manager.gd` owns the loaded-chunk registry. `world.gd` builds the original 12 × 8 starting region through that manager.
- **Tests:** headless checks now cover chunk owner creation, terrain/river attachment, and duplicate-request reuse. CI passed for the latest ownership commit (`a2de62c`); [run #272](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50646643226).
- **Safety:** chunks are not unloaded. Interaction-created pickups still spawn at the world root, and mutations are not yet stored outside scene nodes.
- **Next action:** implement a world-state store and route dynamic objects/interactions through chunk ownership before enabling unload/reload.


### Stage 0 findings — object lifecycle and safe ownership boundaries

Confirmed from the current scripts:

- `Vision` scans the global `perceivable` group every 0.2 seconds and stores a short-lived `Array[Node3D]` of visible objects. It is the main persistent-in-memory cache of world-object Node references. A chunk unload must invalidate/clear any cached references before freeing its nodes; consumers already check `is_instance_valid`, but explicit clearing is safer.
- Meeples do not retain a world-object Node as their long-term movement target. Investigation targets are copied into `wander_target: Vector3`. Per-object experiment history is keyed by `discovery_instance_id`, not by Node reference.
- `WorldKnowledge.observe_object` stores stable instance identity and observation data in character-profile dictionaries; it does not retain the observed Node. The global registry groups discoveries by object type.
- `WorldInteractions.attempt_break` mutates live objects. When a bush is broken, its berry child nodes are reparented to the world root. Loose resource pickups are also spawned under the world root. Both behaviors must change when chunks own dynamic objects, otherwise objects escape chunk ownership and cannot be unloaded/persisted with their location.
- `attempt_pickup` currently searches only the world's direct children for nearby pickups of the same material. It must become a chunk/world spatial query or group/registry query once pickups are parented under chunks.
- `attempt_eat` marks a berry consumed, calls `harvest` on its parent bush, and queues the berry for deletion. The bush's `berries_remaining` and each berry's consumed/existence state must be persisted.
- Generated bushes, rocks, and berries already have deterministic-looking IDs, but trees currently use runtime instance IDs and loose pickups always use runtime instance IDs. All generated and interaction-created objects need stable IDs.
- The current terrain is finite in practice: the river centerline uses normalized coordinates across the existing z bounds, and Meeple wandering targets are clamped to a small fixed rectangle. Both must be addressed for genuinely unbounded exploration.
- The current terrain height function itself is coordinate-based and can be sampled outside the current map bounds, but its peak placement is authored around the existing valley/mountain region. That is acceptable as an initial procedural region only if we explicitly decide how the pattern continues beyond it; it must not silently clamp or change at chunk edges.

### Initial interface direction

These are implementation boundaries to validate in Stage 1, not a commitment to over-engineer:

- **WorldChunkManager** (one per world): owns the loaded-chunk dictionary, tracks Meeple interest sources, calculates the union of required chunk coordinates, creates missing chunks, and releases unneeded chunks.
- **WorldChunk** (one per coordinate): owns that coordinate's terrain mesh, river segment, generated environmental objects, and dynamic objects currently located there.
- **WorldStateStore** (one per world): stores persistent mutation records keyed by stable world-object ID. Chunk nodes are disposable views/instances reconstructed from deterministic generation plus saved mutations.
- **World coordinate utilities:** one canonical world-position-to-signed-chunk-coordinate conversion using floor semantics, including negative positions.
- **Interest radius:** must cover the full 18 m vision range even when a Meeple stands near a chunk edge. Keep load radius and unload/retention margin configurable; select exact values after checking runtime load counts.
- **Object access:** keep the existing discovery/interaction APIs where possible, but route dynamic object creation and nearby pickup queries through world/chunk ownership rather than direct world-root children.

**Stage 0 exit:** ownership and reference hazards are now understood. Stage 1 can begin with coordinate utilities and deterministic generation; do not start unloading live objects until chunk ownership and mutation restoration exist.


### Stage 1 progress — deterministic generation

- `scripts/world_coordinates.gd` provides canonical floor-based signed chunk conversion, origins/centers, and circle-vs-chunk interest queries.
- `scripts/voxel_terrain.gd` exposes `generate_chunk(Vector2i, Callable)` for terrain and `generate_river_chunk(Vector2i, Callable, Callable)` for independently owned river segments. Both return unattached mesh nodes for the owning chunk.
- River cells use a world-zero-anchored 0.2 m grid and are assigned to one chunk by cell center. This lets segments meet exactly at chunk boundaries without gaps or duplicate cells. The river centerline formula is now defined directly in world coordinates and is algebraically equivalent to the old line inside the original [-64, 64] range.
- Added `scripts/world_generation.gd` for deterministic, chunk-local environment records. Separate random streams are derived from the world seed, signed chunk coordinate, and placement band, so requesting chunks in a different order does not change their contents.
- The initial 12 × 8 map still loads eagerly, but `world.gd` now builds it through `WorldChunkManager`. Each `WorldChunk` owns its terrain mesh, river segment, and generated bushes, trees, and rocks. Generated environmental objects use stable IDs.
- Tests cover signed coordinate conversion, repeatable terrain and river meshes, chunk-local/stable environment records, and river continuity across signed X/Z chunk boundaries.
- The manager currently loads the original initial region and deduplicates requests. Interest-driven loading/unloading is not enabled. Dynamic interaction-created pickups still spawn at the world root, and mutable object state is not yet persistent.
- **Latest Stage 1 verified code:** `d74baaa` (headless CI passed, including deterministic terrain/environment generation and river continuity across X/Z chunk boundaries).
- **Stage 2 ownership commits:** `f15c3d4` (world integration), `6b6201a` (chunk owner), `5253c7a` (chunk manager), `a2de62c` (ownership tests). Latest ownership CI is pending.
- **Runtime check:** user launched the simulation and reported that it looks unchanged, as intended; the starting region and appearance are preserved.
- **Next action:** implement persistent mutation storage and dynamic-object ownership before enabling chunk unloading.
