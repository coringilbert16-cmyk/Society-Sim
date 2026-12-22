# World Streaming and Rendering Architecture

**Status:** Approved target direction; migration tracked by [Issue #52](https://github.com/coringilbert16-cmyk/Society-Sim/issues/52).  
**Baseline reviewed:** `main` at `5fa246131061bede7d400c3f723c2830b26bd422`.

This document records the architectural review and the intended design before runtime refactoring. It is not a claim that the target architecture has already been implemented.

## 1. Review summary

The current runtime works, but its streaming path combines several distinct jobs inside `scripts/world.gd`. That makes it difficult to reason about ownership, scheduling, and the actual cost of one unit of work.

The most important confirmed rendering issue is that active/remembered state changes rebuild full 8×8-hex terrain meshes. The dirty set is coalesced within a frame, but it is flushed every frame while the hex queue is still processing. A tile that receives transitions over many frames can therefore be rebuilt repeatedly.

The generation queue is bounded by a count of hexes, not by elapsed work. One activation may:
- generate deterministic records for multiple 16 m data chunks;
- index those records by canonical hex;
- instantiate several environment objects;
- build tree or bush geometry and allocate materials;
- restore object mutations and dynamic resources;
- update object and perception indexes; and
- dirty a terrain render batch.

Eight such activations are not a predictable frame budget.

Repeated trees and bushes also construct equivalent voxel meshes for each instance. The current code creates new materials in object creation paths instead of sharing resources by object type.

Finally, two different scene-streaming models remain in the repository:
- the active runtime path uses canonical hex cells, a hex registry, and a hex work queue;
- `WorldChunkManager` / `WorldChunk` describe a separate square-chunk scene lifecycle.

The square coordinates used by deterministic environment generation can still be useful as a data/cache partition. They should not remain a second scene ownership and streaming system.

## 2. Target responsibilities

The world should have one authoritative streaming lifecycle, with clear boundaries between data, interest, simulation, scheduling, and rendering.

| System | Owns | Must not own |
|---|---|---|
| World data | Seeded terrain sampling, deterministic environment records, stable IDs, world mutations | Scene nodes, meshes, materials |
| Interest/state registry | Meeple ownership, discovered cells, Unknown / Remembered / Active transitions | Rendering or object creation |
| Streaming scheduler | Pending work, priorities, coalescing, per-category time budgets | World truth or mesh construction |
| Terrain renderer | Retained terrain sections and remembered-state visual overlays | Discovery ownership or object simulation |
| Environment lifecycle | Live object nodes for Active cells; object state save/restore on activation/eviction | Terrain section meshes |
| Perception index | Spatial index of live, active, perceivable objects | Generating or owning objects |
| World bootstrap | Construct systems and connect dependencies | Implementing each system's internal loops |

### Data flow

```text
Meeple positions
      |
      v
Interest / Hex State Registry -----> Streaming Scheduler
      |                                     |
      | state transitions                  | prioritized work
      v                                     v
Terrain Renderer                    World Data / Object Lifecycle
      |                                     |
retained sections                    live objects for Active cells
remembered overlays                         |
      |                                     v
      +------------------------------> Perception Index
```

The world data store remains authoritative. Scene nodes and render meshes are disposable projections of that data. The existing `WorldStateStore` is an in-session mutation store; durable save-game storage is a separate future concern.

## 3. Cell states and lifecycle

Keep the existing canonical axial hex identity and the three established discovery states:

- **Unknown:** no discovery record and no terrain presentation.
- **Remembered:** terrain has been discovered and remains rendered in its remembered appearance; live environmental objects are not instantiated.
- **Active:** at least one Meeple owns the cell; its environmental objects are instantiated and available to simulation/perception.

Shared ownership remains essential: a cell deactivates only when its final Meeple owner leaves.

Rendering state is a presentation of cell state, not the state authority. In particular, changing a cell from Active to Remembered must not regenerate its terrain columns.

## 4. Terrain rendering design

### Retain geometry independently of cell state

- Partition the axial grid into fixed render sections. The exact section dimensions are a measured implementation choice, not a design assumption.
- Generate terrain geometry from deterministic height data when a section first needs to be shown or when newly discovered cells extend it.
- Retain the resulting section geometry while any of its cells remain discovered.
- Represent Active versus Remembered appearance through a lightweight state layer, such as a top-surface overlay or another per-cell render attribute.
- Ordinary Active ↔ Remembered transitions update only that state layer. They do not rebuild the terrain columns or their side walls.
- Coalesce newly discovered cells by render section before building or extending section geometry.

The renderer must expose diagnostics for section creation, geometry updates, state-overlay updates, vertices, and pending render work.

### Why this matters

Terrain height and shape are deterministic and do not change when a Meeple walks away. The current implementation couples the remembered tint to the terrain batch mesh, forcing expensive geometry regeneration for a visual state change. The target design separates those concerns.

## 5. Streaming and scheduling design

A scheduler request represents a specific operation, not a vague “process one hex” instruction. Work categories should be separately visible and budgeted, including:
- deterministic data generation;
- terrain section creation/extension;
- terrain state-overlay updates;
- environment object instantiation;
- environment object eviction/state persistence; and
- perception-index updates.

The scheduler should:
- prioritize work near current Meeple interests;
- coalesce duplicate requests and discard stale requests;
- preserve shared ownership semantics;
- enforce elapsed-time budgets per category, with conservative caps on indivisible operations;
- avoid rebuilding the same render section repeatedly while a burst of cell transitions is still being applied; and
- report queued, completed, deferred, and cancelled work.

Pure deterministic data generation may later be moved to worker threads. SceneTree changes, Node creation, and rendering-resource operations must remain on Godot-safe execution paths. Threading is not a prerequisite for the first migration.

## 6. Environment object lifecycle

- Generate deterministic object records as plain data, keyed by stable IDs.
- Instantiate live object nodes only for Active cells.
- Persist mutations and dynamic-resource state before deactivating a cell.
- Restore state when a cell becomes Active again.
- Cache and reuse equivalent meshes and materials by object type. Per-instance variation should use transforms and instance data where possible.
- Keep the perception index limited to live objects and update it at lifecycle boundaries.

The first pass should preserve existing object behavior and IDs. Geometry redesign of the art itself is out of scope.

## 7. Migration sequence

1. **Inventory and contracts:** map all current call sites and tests; prove which chunk path is live; define subsystem interfaces and diagnostics.
2. **Separate orchestration:** extract interest/state handling and the scheduler from `world.gd` without changing visible behavior.
3. **Decouple terrain state:** retain static terrain section geometry and implement lightweight Active/Remembered presentation updates. Add tests proving that a state transition does not invoke full terrain geometry generation.
4. **Centralize object resources:** cache shared tree, bush, berry, and rock meshes/materials; keep per-instance state independent.
5. **Unify lifecycle:** remove the obsolete square-chunk scene lifecycle only after confirming it has no runtime or test consumers. Keep square coordinates only where they serve deterministic data partitioning.
6. **Validate and profile:** run headless regression tests, then record Godot runtime measurements at 5 Meeples before scaling population.

Do not combine this migration with unrelated Meeple AI, camera, or trait changes.

## 8. Required regression coverage

- Deterministic terrain and environment records are independent of generation order.
- Hex identity and shared active ownership remain stable.
- A cell stays Active while any Meeple owns it.
- Remembered terrain remains visible and dimmed after its last owner leaves.
- Active ↔ Remembered transitions do not rebuild full terrain geometry.
- Objects are removed from the scene and perception index on deactivation.
- Object mutations and dynamic pickups are restored correctly on reactivation.
- Stale queued work is cancelled and all work categories remain bounded.
- Repeated object instances reuse shared geometry/material resources.

## 9. Out of scope

- Persistent save files and world serialization.
- Changing the canonical hex grid or terrain generation formula.
- Redesigning Meeple behavior or perception rules.
- Adding new world content.
- Premature multithreading before the main-thread architecture is measured and stable.

Runtime profiling and measured frame-time acceptance remain tracked separately in [Issue #41](https://github.com/coringilbert16-cmyk/Society-Sim/issues/41).
