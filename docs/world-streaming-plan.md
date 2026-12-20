# Procedural world streaming plan

**Status:** Deterministic generation and mutation persistence are implemented. The first shared circular streaming implementation failed runtime expectations for reveal shape and loading smoothness; the revised hexagonal, visibility-driven model is now the active implementation target.  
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
- [x] Load the configured neighborhood around Meeple interest sources; the 24 m default load radius covers the 18 m Vision range.
- [x] Release chunks outside the union of all Meeple retention areas; default retention radius is 40 m.
- [x] Add an explicit chunk-release API that invalidates Meeple Vision caches before freeing nodes.
- [x] Include terrain, river segments, and environmental objects in chunk ownership.
- [ ] Verify camera controls and nearby discovery/interactions in a running simulation.
- [x] Add manager accessors for loaded chunk count and coordinates.
- [ ] Add a runtime debug readout for loaded chunk count and coordinates.

**Guardrail:** The explicit release API is available, but do not enable automatic interest-driven unloading until unload/reload tests cover mutations and dynamic pickups together.

**Exit condition:** One Meeple can cross chunk boundaries indefinitely; only nearby chunks are instantiated and previously visited terrain regenerates consistently.

### Stage 3 — multi-Meeple sharing

- [x] Register every Meeple as a chunk-interest source.
- [x] Compute the union of all required chunk neighborhoods.
- [x] Avoid duplicate generation when Meeple neighborhoods overlap.
- [x] Release a chunk only after no Meeple requires it.
- [x] Test overlapping neighborhoods, separated Meeples, and reuniting them in the headless manager tests.

**Exit condition:** Multiple Meeples can explore independently while sharing a single world and a single loaded instance of each required chunk.

### Stage 4 — persistent mutations

- [x] Add a world-owned state store keyed by stable IDs.
- [x] Persist berry harvest counts/visibility, fallen-tree state, removed generated objects, and dynamic resource pickup records.
- [x] Restore saved object mutations before generated objects join the perceivable group; restore dynamic pickups under their owning chunk.
- [x] Keep knowledge records keyed by stable world IDs and clear all Meeple Vision node caches before chunk release.
- [x] Add an end-to-end unload/reload test that mutates a generated object, releases its chunk, reloads it, and verifies both mutation and dynamic pickup restoration. CI passed: [run #292](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50647508011).

**Scope note:** the state store currently persists for the lifetime of the running world session. Disk save/load across application restarts is not implemented.

**Exit condition:** Leaving and revisiting a chunk does not reset any world changes or lose individual knowledge.

### Stage 5 — verification and tuning

- [x] Test deterministic generation across request orders and repeated runs.
- [x] Test chunk boundaries, negative coordinates, and river continuity.
- [ ] Verify live Meeple movement across chunk boundaries in the running simulation.
- [x] Test overlapping and separated Meeple neighborhoods.
- [x] Test unload/reload persistence for generated mutations and dynamic pickups.
- [ ] Confirm loaded node/mesh counts remain bounded by active Meeple neighborhoods in runtime.
- [ ] Tune load radius, unload margin, and generation budget based on runtime behavior.

**Exit condition:** The world streams reliably, retains its history, and avoids recreating the entire map.

## Revised reveal and simulation model (runtime feedback, 2026-12-20)

The first runtime test confirmed that chunks appear, but reveal is visibly laggy, the active area is too large, and unloading is not apparent. Replace the original circular load/retention model with a visibility-driven model.

### Three world-representation states

1. **Visible / active:** A compact hexagonal reveal footprint centered on each Meeple. Terrain and environmental objects are fully represented and illuminated. Only this state receives normal nearby simulation updates.
2. **Explored / inactive:** Content previously revealed remains part of the world's remembered map, but is dark and receives no ongoing local simulation updates while outside every Meeple's visible footprint. Keep this representation lightweight; do not retain full interactive scene trees merely to remember a place.
3. **Unexplored:** No terrain or environmental objects are instantiated or displayed until a Meeple reveals the location. Generation remains deterministic, so first reveal is reproducible.

The visible set is the union of all Meeple hex footprints. Shared chunks are represented once. A chunk leaves the active set only when no Meeple's visible footprint includes it. The camera does not reveal or activate the world.

### Reveal shape and scale

- Replace circular per-Meeple interest with a hexagonal footprint.
- Make the footprint materially smaller than the previous 24 m load radius; tune its exact world-space size against the existing 18 m Vision range rather than assuming a full circular radius is needed.
- Keep the reveal boundary hexagonal in world space; do not approximate it by loading a large square or circular neighborhood.
- Keep chunk size at 16 m for now. If chunk granularity makes the visible edge too coarse, add a reveal mask/visibility layer rather than increasing the loaded radius.

### Incremental work and state transitions

- Reconcile desired visibility when Meeple positions change, not by synchronously generating every required chunk in one update.
- Queue newly revealed chunks and prioritize the chunks nearest an observing Meeple.
- Process a bounded number of chunk builds per frame (or a small time budget) to prevent reveal stalls.
- Promote a chunk to visible/active only when its terrain and objects are fully generated and restored from persistent state.
- When a chunk leaves all visible footprints, stop its local simulation and remove its full interactive representation. Preserve its explored marker and world mutations in world-owned data.
- Re-entering an explored area restores its remembered/deterministic representation without resetting mutations.
- Keep dynamic interactions and Vision references safe across transitions.

### Acceptance checks

- A single Meeple reveals a clearly hexagonal, compact area.
- The area is fully lit and active; previously explored areas outside sight are dark and inactive; unexplored areas remain absent.
- A Meeple moving reveals new chunks progressively without a noticeable frame hitch.
- Chunks outside every Meeple's footprint become inactive/unloaded; the loaded count falls when Meeples separate or move away.
- Multiple Meeples share overlapping visible chunks without duplicate generation.
- Previously explored areas restore the same layout and all persistent mutations.
- Automated tests cover hex membership/boundaries, visibility union, queue priority/budget, explored-vs-unexplored state, and activation/deactivation.
- Runtime checks verify the reveal shape, lighting, loading smoothness, and visible unloading before merge.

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
- **Current stage:** Rework streaming around three reveal states (visible/active, explored/inactive, unexplored) with a compact hexagonal visible footprint and incremental generation.
- **Current branch:** `feature/procedural-world-streaming`
- **Recent implementation:** the manager reconciles the union of all 30 Meeple interest areas every 0.5 seconds. Load radius defaults to 24 m; retention radius defaults to 40 m. Meeple wandering is no longer clamped to the starter rectangle. Chunk release clears all Vision caches.
- **Persistence:** mutations and dynamic pickups survive chunk release/reload for the running world session. Disk save/load across application restarts is not implemented.
- **Tests:** headless CI covers single-source loading, overlapping and separated Meeple neighborhoods, retention release, unbounded wandering, and mutation/pickup restoration: [run #301](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50647931134).
- **Runtime feedback (2026-12-20):** chunks appear but reveal is laggy; the per-Meeple area is too large; unloading was not apparent. Replace circular interest with hexagonal visibility, separate explored memory from active scene/simulation, and incrementally generate newly revealed chunks. See the revised model and acceptance checks above.


### Stage 0 findings — object lifecycle and safe ownership boundaries

Confirmed from the current scripts:

- `Vision` scans the global `perceivable` group every 0.2 seconds and stores a short-lived `Array[Node3D]` of visible objects. It is the main persistent-in-memory cache of world-object Node references. A chunk unload must invalidate/clear any cached references before freeing its nodes; consumers already check `is_instance_valid`, but explicit clearing is safer.
- Meeples do not retain a world-object Node as their long-term movement target. Investigation targets are copied into `wander_target: Vector3`. Per-object experiment history is keyed by `discovery_instance_id`, not by Node reference.
- `WorldKnowledge.observe_object` stores stable instance identity and observation data in character-profile dictionaries; it does not retain the observed Node. The global registry groups discoveries by object type.
- `WorldInteractions.attempt_break` now records mutations, reparents released berries to their owning chunk, and creates loose resource pickups under chunk ownership.
- `attempt_pickup` now searches the world's `resource_pickup` group recursively, so it finds objects owned by any loaded chunk.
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
- The manager still builds the original initial region; automatic interest-driven loading/unloading is not enabled. It now exposes an explicit release API that clears Vision caches before freeing a chunk.
- Dynamic interaction-created pickups and released berries are owned by their coordinate chunk. The world state store retains object mutations and dynamic resource records for the running session.
- **Latest verified persistence/release code:** `f47dd69`; headless CI passed: [run #285](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50647321787).
- **Runtime check:** the existing starting region and appearance remain unchanged; the new unload/reload path has automated coverage but has not yet been exercised in the running project.
- **Next action:** test mutation and dynamic-pickup restoration across an actual chunk release/reload, then implement configurable single-Meeple interest streaming.
