# Progressive hexagonal world visibility

**Status:** Milestone 3 runtime verification remains pending. Milestone 4's nearest-first, deduplicated per-hex queue, configurable per-frame cell budget, and active-cell perception queries pass headless CI [run #558](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50894415156). Runtime verification remains pending.
**Working branch:** `feature/procedural-world-streaming`
**Parent tracker:** [#30 — Build an unbounded procedural world with hex-based discovery and visibility](https://github.com/coringilbert16-cmyk/Society-Sim/issues/30)

## Runtime feedback

The first streaming attempt is visibly laggy, does not provide a seamless reveal, and did not visibly unload distant chunks. The current 24 m load radius and 40 m retention radius are too broad for the intended presentation.

A code review confirmed that `world.gd` does call `update_interest_sources()` after spawning Meeples and every 0.5 seconds. The issue is not missing wiring. The current 24 m load radius and 40 m retention radius are applied independently around all 30 Meeples, whose starting positions span a broad area; their combined retention footprint can therefore keep a large region loaded. Chunk creation is synchronous, and each created chunk immediately builds its full terrain mesh, river segment, and all environmental objects. Vision separately scans the global `perceivable` group every 0.2 seconds. The current system streams chunks, but it does not yet provide progressive visibility or bounded generation work.

## World model correction — unbounded procedural world

The finite starter valley is no longer the intended world model. The world must be an unbounded, continuous procedural landscape, not a preset valley or a finite map expanded by streaming.

- **No map bounds:** there is no fixed width, length, rectangle, edge, or pre-authored valley. Signed world coordinates continue in every direction.
- **Coordinate-deterministic generation:** terrain and environmental content are derived from the world seed and absolute world coordinates. Revisiting a coordinate reproduces the same baseline world, independent of generation order or which other regions have been visited.
- **No fixed geographic bands:** vegetation, rocks, water features, and other environmental content must not be constrained to hard-coded X/Z strips or a finite starter region. Their distribution should arise from seeded procedural rules.
- **Demand existence:** generation rules define the world, but terrain meshes and environmental scene objects do not need to be instantiated until a Meeple's vision reveals their locations.
- **Continuous boundaries:** generated terrain must meet seamlessly across cell, patch, and chunk boundaries. Chunk coordinates are internal storage/processing units, not map edges or visible map regions.
- **Shared discovery:** all Meeples reveal the same world. A location generated or discovered by one Meeple is the same location another Meeple can later revisit.
- **Camera independence:** moving or zooming the camera does not reveal or generate terrain. Discovery is driven by Meeple perception.
- **Initial population placement is not a world boundary:** Meeples may start in a compact initial area, but they must be able to wander indefinitely without coordinate clamping.

The existing terrain function is still a fixed valley/mountain profile, environmental placement still uses fixed X bands, and camera movement still clamps to the old map rectangle. Those are implementation gaps, not intended constraints. The old river path is also a fixed geographic feature; any retained water network must be generated deterministically from the seed rather than tied to the old valley.

## Desired world states

Visibility, discovery, rendering, and simulation must be separate concepts.

1. **Unknown**
   - Never observed by any Meeple.
   - No terrain or environmental objects are represented in the rendered world.
   - Deterministic generation rules still define what exists there, but scene nodes are not created yet.

2. **Remembered**
   - Previously revealed by at least one Meeple.
   - Terrain remains represented as map memory, but is dark/unilluminated.
   - Environmental objects may be represented only as remembered observations, not live scene nodes.
   - No ongoing object or environmental simulation occurs while outside every Meeple's active area.
   - Stored world mutations and discovery knowledge remain intact.

3. **Active / visible**
   - Within a Meeple's immediate surroundings or current vision.
   - Terrain and objects are fully represented and illuminated.
   - Environmental objects are instantiated and perception/interactions are updated.
   - Multiple Meeples share one active instance of a location.

The transition from Unknown to Remembered occurs only when a Meeple reveals that location. Remembered locations become Active when a Meeple returns and become Remembered again when no Meeple can currently see or actively use them.

## Spatial shape and scale

- The revealed/active footprint around each Meeple must be hexagonal, not circular or square.
- Use the existing hex terrain grid as the spatial reference; do not approximate the visible boundary with a square set of whole chunks.
- Keep 16 m chunks as storage/ownership units initially, but subdivide visibility work so a small reveal does not require building every object and every terrain cell in a full 16 m chunk.
- Reduce the current per-Meeple reveal footprint substantially. Make the radius configurable and tune it from runtime results rather than retaining the 24 m / 40 m defaults.
- The vision system's current 18 m range and 110-degree cone should be reconciled with the new hex reveal model. The revealed hex footprint is the map/terrain visibility boundary; individual perception can still determine which objects a Meeple actually notices.

## Performance and lifecycle

- Do not synchronously generate every newly required chunk in one frame.
- Split terrain and environment generation into bounded work batches, with a configurable per-frame generation budget.
- Prioritize work by proximity to Meeples; the nearest cells/tiles become visible first.
- Avoid global scans of every perceivable node. Query active chunk/cell registries so perception cost scales with active areas.
- On leaving sight, stop active updates and remove live scene objects from the active scene while retaining world state and remembered observations.
- On re-entry, restore deterministic terrain, remembered observations, and persistent mutations before making objects perceivable.
- A chunk may contain both active and remembered subregions. Whole-chunk load/unload alone is therefore not an adequate visibility model.
- Do not discard a chunk's world-state records or discovery history when its scene nodes are released.
- Keep shared-world semantics: overlapping Meeple reveal areas must share cells, object instances, and active work.

## Milestone 1 progress

- [x] Replace the fixed valley/mountain height profile with seed-driven continuous terrain sampling in absolute world coordinates.
- [x] Replace fixed geographic X/Z placement bands with deterministic chunk-coordinate-seeded content placement across the signed world.
- [x] Remove camera coordinate clamps to the former starter-map rectangle.
- [x] Remove the preset river path and its chunk mesh generation; water networks are deferred until they can be generated from world rules.
- [x] Keep terrain sampling and environment record generation separate from scene-node creation.
- [x] Add automated checks for deterministic terrain sampling at negative and distant coordinates, seed variation, continuity across chunk boundaries, and environmental content outside the former bands.
- [x] Run headless CI: [run #314](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50650781178).
- [x] Verify the new terrain appearance and unrestricted camera movement in the running Godot project (user-confirmed 2026-12-20).

## Implementation sequence

### Initial performance correction — implemented
- Reduced default chunk load radius from 24 m to 12 m and retention radius from 40 m to 16 m.
- Reduced Meeple vision range from 18 m to 12 m to keep perception aligned with the smaller reveal footprint.
- Changed interest updates to queue missing chunks nearest-first instead of synchronously generating every requested chunk in one update.
- Process one queued chunk per frame by default; queued work is cancelled when no Meeple retains that location.
- Added headless coverage that drains the queue and verifies overlapping/separated Meeple neighborhoods still share and release chunks.

This reduces the size and burstiness of chunk work, but one full chunk is still generated synchronously when its queue item is processed. It does not yet provide tile-level progressive reveal.

1. **Unbounded procedural terrain and content**
   - Replace the fixed valley/mountain height profile with a seed-driven continuous terrain function.
   - Remove finite X/Z placement bands; generate content from coordinate-seeded rules across the world.
   - Remove camera coordinate clamps and any other finite-world assumptions.
   - Replace or remove the fixed river path; any water network retained must be seed-driven and continuous across chunk boundaries.
   - Test negative and very distant coordinates, deterministic regeneration, generation-order independence, and seamless chunk boundaries.

2. **Instrumentation and unload verification**
   - Confirm the runtime build matches the tested branch revision.
   - Instrument active/remembered/unknown cells, queued generation work, and live chunks.
   - Confirm release occurs when the last Meeple leaves an area and tune the combined footprint.

3. **Hex visibility model**
   - Add world-grid coordinate helpers for hex distance and hexagonal footprints.
   - Track per-cell discovery and active ownership separately from 16 m chunk ownership.
   - Add tests for hex shape, overlap between Meeples, state transitions, and signed coordinates.

4. **Progressive reveal**
   - Queue terrain generation at sub-chunk resolution.
   - Process a bounded number of tiles per frame, nearest-first.
   - Reveal unknown cells only when requested by a Meeple.
   - Keep previously revealed cells as dark, non-updating memory.

5. **Active object representation**
   - Generate/instantiate environmental objects only for active revealed cells.
   - Restore persistent mutations before adding objects to perception registries.
   - Replace global perceivable-group scans with active spatial registries.

6. **Runtime tuning**
   - Tune the smaller hex footprint, generation budget, and transition behavior using the running simulation.
   - Verify no popping/stalls, correct darkness for remembered terrain, no representation of unknown terrain, correct deactivation/unloading, and shared areas for multiple Meeples.

## Milestone 4 progress

- [x] Generate terrain at sub-chunk/hex resolution; each requested hex is generated independently rather than building a full 16 m chunk.
- [x] Queue visibility transitions and prioritize pending cells by their current nearest Meeple distance.
- [x] Enforce a configurable per-frame cell budget (default: 8 cell transitions per frame).
- [x] Deduplicate overlapping requests by canonical hex ID; the newest desired state replaces older pending work.
- [x] Reprioritize using current Meeple positions and discard stale requests whose desired state no longer matches the shared registry.
- [x] Replace scene-wide perceivable-group scans with queries against the active-cell object registry, including nested berry/resource objects.
- [x] Add tests for nearest-first order, moving-observer reprioritization, batch limits, deduplication, and state coalescing.
- [ ] Verify progressive reveal, deactivation timing, and frame pacing in the running Godot project.

**Implementation note (2026-12-21):** The hex queue owns one pending request per cell and returns nearest-first requests. The world processes at most the configured number of cell transitions each frame (default 8); queued requests are coalesced when footprints overlap or visibility changes before processing. Vision now queries only live objects owned by active cells rather than scanning the global perceivable group. This bounds the number of cells transitioned per frame, not elapsed milliseconds or the number of child objects inside one cell. Headless Godot CI passed on commit [`d9a284d`](https://github.com/coringilbert16-cmyk/Society-Sim/commit/d9a284dc3bd53f5e097d7d953133460d4a160b24): [run #558](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50894415156). Runtime verification remains outstanding.

## Explicit non-goals

- Do not add biomes, new terrain styles, or new environmental content.
- Do not implement distant background simulation. Remembered regions are inactive until seen again.
- Do not add disk save/load as part of this visibility correction; the existing session-persistent world-state store remains the baseline.
- Do not merge to `main` before runtime verification.


## Milestone 2 progress

- [x] Add canonical axial hex identity matching the existing terrain mesh layout.
- [x] Add world-position conversion, stable cell IDs, six-neighbor lookup, hex distance, and bounded hex footprints.
- [x] Add a shared cell registry with persistent discovery records and active-owner reconciliation across multiple Meeples.
- [x] Add automated coverage for signed-coordinate round trips, shared boundaries, footprint shape, overlap, owner release, and remembered/unknown classification.
- [x] Headless Godot CI passed: [run #318](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50651480786).

**Implementation note:** The cell registry deliberately accepts per-Meeple footprints rather than choosing a reveal radius. Runtime footprint wiring and radius selection belong with the visibility behavior in Milestone 3; no arbitrary radius is being introduced here.


## Milestone 3 progress

- [x] Wire each Meeple's position to a configurable axial-hex footprint and reconcile all footprints through the shared world registry.
- [x] Expose deterministic activation/deactivation transition deltas and active/discovered cell lists for the presentation layer.
- [x] Replace chunk-wide visible scene creation with per-cell terrain and active-only environmental objects. Chunk records are cached as deterministic data; they do not create chunk scene nodes.
- [x] Retain remembered terrain with a dimmed material and release live object trees when the final Meeple owner leaves a cell.
- [x] Restore deterministic environmental records and session-persistent object/berry mutations before objects join the perceivable group.
- [x] Keep camera movement independent from discovery and activation; only Meeple footprints are reconciled.
- [x] Add headless coverage for per-hex activation, remembered terrain, deactivation cleanup, and reactivation.

Runtime lifecycle implementation is committed on `feature/procedural-world-streaming`: [`0fd36ab`](https://github.com/coringilbert16-cmyk/Society-Sim/commit/0fd36abe63fddca164d2e938267de9d108c58fc0), [`1aa480f`](https://github.com/coringilbert16-cmyk/Society-Sim/commit/1aa480f01646b974103807610dc805e0a9aa6120), [`879b12b`](https://github.com/coringilbert16-cmyk/Society-Sim/commit/879b12b2e86addae7f17e8045e1268674e430138), [`a97bd6b`](https://github.com/coringilbert16-cmyk/Society-Sim/commit/a97bd6b7799b4aefb68877673123d57072ff2a3f). Headless Godot CI passed: [run #330](https://github.com/coringilbert16-cmyk/Society-Sim/actions/runs/50809003196). User runtime verification remains outstanding. The initial reveal radius is configurable at 6 hexes; final tuning remains in Milestone 5.
