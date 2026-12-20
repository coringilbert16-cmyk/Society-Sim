# Progressive hexagonal world visibility

**Status:** Design correction following runtime testing of issue #24.
**Working branch:** `feature/procedural-world-streaming`
**Parent tracker:** [#24 — Implement persistent procedural world streaming around Meeples](https://github.com/coringilbert16-cmyk/Society-Sim/issues/24)

## Runtime feedback

The first streaming attempt is visibly laggy, does not provide a seamless reveal, and did not visibly unload distant chunks. The current 24 m load radius and 40 m retention radius are too broad for the intended presentation.

A code review confirmed that `world.gd` does call `update_interest_sources()` after spawning Meeples and every 0.5 seconds. The issue is not missing wiring. The current 24 m load radius and 40 m retention radius are applied independently around all 30 Meeples, whose starting positions span a broad area; their combined retention footprint can therefore keep a large region loaded. Chunk creation is synchronous, and each created chunk immediately builds its full terrain mesh, river segment, and all environmental objects. Vision separately scans the global `perceivable` group every 0.2 seconds. The current system streams chunks, but it does not yet provide progressive visibility or bounded generation work.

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

## Implementation sequence

### Initial performance correction — implemented, awaiting CI/runtime check
- Reduced default chunk load radius from 24 m to 12 m and retention radius from 40 m to 16 m.
- Reduced Meeple vision range from 18 m to 12 m to keep perception aligned with the smaller reveal footprint.
- Changed interest updates to queue missing chunks nearest-first instead of synchronously generating every requested chunk in one update.
- Runtime generation budget defaults to one chunk per frame; queued work is cancelled when no Meeple retains that location.
- Added headless coverage that drains the queue and verifies overlapping/separated Meeple neighborhoods still share and release chunks.

This reduces the size and burstiness of chunk work, but one full chunk is still generated synchronously when its queue item is processed. It does not yet provide tile-level progressive reveal.

1. **Instrumentation and unload verification**
   - Confirm the runtime build matches the tested branch revision.
   - Instrument active/remembered/unknown cells, queued generation work, and live chunks.
   - Confirm release occurs when the last Meeple leaves an area and tune the combined footprint.

2. **Hex visibility model**
   - Add world-grid coordinate helpers for hex distance and hexagonal footprints.
   - Track per-cell discovery and active ownership separately from 16 m chunk ownership.
   - Add tests for hex shape, overlap between Meeples, state transitions, and signed coordinates.

3. **Progressive reveal**
   - Queue terrain generation at sub-chunk resolution.
   - Process a bounded number of tiles per frame, nearest-first.
   - Reveal unknown cells only when requested by a Meeple.
   - Keep previously revealed cells as dark, non-updating memory.

4. **Active object representation**
   - Generate/instantiate environmental objects only for active revealed cells.
   - Restore persistent mutations before adding objects to perception registries.
   - Replace global perceivable-group scans with active spatial registries.

5. **Runtime tuning**
   - Tune the smaller hex footprint, generation budget, and transition behavior using the running simulation.
   - Verify no popping/stalls, correct darkness for remembered terrain, no representation of unknown terrain, correct unloading/deactivation, and shared areas for multiple Meeples.

## Explicit non-goals

- Do not add biomes, new terrain styles, or new environmental content.
- Do not implement distant background simulation. Remembered regions are inactive until seen again.
- Do not add disk save/load as part of this visibility correction; the existing session-persistent world-state store remains the baseline.
- Do not merge to `main` before runtime verification.
