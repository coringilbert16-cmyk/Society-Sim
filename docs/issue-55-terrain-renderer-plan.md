# Issue #55 — Clean-Slate Hex Terrain Renderer

## Approved baseline

- Horizontal hex width across flats: 1/3 m (approximately 0.333333 m).
- Vertical terrain increment: 1/3 m.
- Regular-hex circumradius: 1/(3√3) m (approximately 0.192450 m), preserving the existing flat-top orientation.
- Canonical axial center mapping: X step = √3/6 m (approximately 0.288675 m); Z step = 1/3 m, with the existing half-row offset of Z step / 2 for each q step.
- Fixed prototype field: approximately 64 m × 64 m.
- Existing world seed, canonical hex identity, coordinate conventions, and terrain sampling remain authoritative.
- Prototype is isolated from Meeples, discovery, environmental objects, and live world streaming.

The 1/3 m scale replaces the previous 0.2 m scale for both horizontal hex dimensions and vertical terrain increments. Do not silently mix the old and new scales. Before implementation, verify the orientation and exact coordinate mapping against the canonical grid implementation.

## Audit findings

1. The current live rendering pipeline is driven primarily by Meeple visibility and streaming, not by camera coverage. This does not satisfy the broad continuous landscape requirement.
2. Current mesh construction relies on high-level GDScript/SurfaceTool work and repeated terrain sampling. It can rebuild large sections in response to discovery changes.
3. A per-frame work budget cannot interrupt one expensive mesh build, so chunk size and build scheduling must be benchmarked.
4. There is no dedicated standalone terrain prototype scene or focused terrain mesh test suite.
5. The project uses Godot's GL Compatibility renderer. The prototype must remain compatible with that backend.
6. PR #54 (camera-centered terrain visibility) is closed and unmerged; treat it as reference only.
7. At 1/3 m scale, a 64 m × 64 m field has an estimated ~42,600 hex columns, versus ~118,000 at 0.2 m, before boundary effects. This is an estimate; the exact count depends on canonical grid orientation and field clipping.

## Architecture contract

Keep the following responsibilities independent:

- **Sampler:** deterministic terrain height and material inputs only; no scene nodes or rendering resources.
- **Chunk data/cache:** canonical hex coordinates and sampled cell data; explicit invalidation when source terrain data changes.
- **Mesh builder:** batch geometry into packed arrays and combined chunk surfaces; emit top faces and only exposed side faces.
- **LOD selector:** optional, introduced only if full-resolution measurements justify it; preserve the underlying canonical terrain data.
- **Renderer:** owns mesh resources and camera-centered render lifecycle; does not own discovery, Meeple logic, object spawning, or world mutations.
- **Visibility input:** Unknown / Remembered / Active appearance is supplied separately from geometry. State changes should update appearance without rebuilding unchanged geometry.

## Geometry and chunk rules

- Each canonical hex belongs to exactly one render chunk.
- Chunks may sample a one-cell neighbor halo to determine exposed side faces.
- Only the owning chunk emits a cell's geometry; boundary faces must have deterministic ownership to prevent cracks or duplicates.
- Equal-height neighbors share no exposed wall. A cell emits a side only where its neighbor is lower; higher-neighbor walls are emitted by the higher cell.
- Use shared materials and as few surfaces per chunk as practical.
- Benchmark candidate chunk dimensions; 16 m × 16 m is a starting candidate, not a fixed decision.
- Do not create a scene node per hex, face, or vertical terrain increment.

## Implementation sequence

### A. Establish coordinate and data contracts
- Verify canonical hex orientation, dimensions, coordinate-to-world mapping, vertical quantization, material classification, seed access, and mutation interfaces.
- Define chunk key derivation and deterministic cell ownership using canonical hex coordinates.
- Confirm how existing world mutations affect terrain heights/materials, if at all.
- Add no rendering code until these contracts are documented and verified.

### B. Build isolated fixed-field prototype
- Add a standalone scene and dedicated scripts that do not instantiate the live world systems.
- Reuse the existing sampler only after confirming its coordinate and scale assumptions.
- Generate the fixed 64 m × 64 m test field at the approved 1/3 m scale.
- Build combined chunk meshes using packed arrays / ArrayMesh as the leading candidate.
- Use the representative game camera and verify visual continuity at chunk edges.

### C. Benchmark and select mesh strategy
Record hardware, resolution, renderer backend, startup time, sampling time, mesh-build time, chunk count, vertices, triangles, memory where practical, and steady-state frame time/FPS.
Compare chunk sizes and, where useful, ArrayMesh packed-array construction against the existing SurfaceTool approach in the isolated prototype.
Separate data preparation from main-thread resource creation. Do not assume mesh/resource APIs are thread-safe; only move safe pure-data work to worker threads after verification.
Camera movement and rotation must not regenerate unchanged terrain.

### D. Add only justified LOD and streaming
- First measure the fixed full-resolution field.
- Add distance-based LOD only if measured performance or coverage requires it.
- If needed, preserve silhouette and use stable transitions/hysteresis.
- Stream render chunks around the camera with bounded work and reusable caches.
- Release distant render resources without deleting canonical world data.

### E. Integrate only after prototype acceptance
- Connect the renderer to existing unbounded world coordinates, seed, canonical hex identities, sampler, and mutation interfaces.
- Supply Unknown / Remembered / Active as appearance state, independently of geometry.
- Keep environmental object lifecycle under existing active-Meeple visibility rules.
- Remove old rendering paths only after the new renderer passes visual, performance, and runtime validation.

## Validation gates

1. **Coordinate gate:** new 1/3 m scale matches canonical hex identity and world-coordinate mapping; no old-scale assumptions leak into the prototype.
2. **Visual gate:** continuous terrain, expected materials/elevation, no holes/seams/duplicate walls.
3. **Determinism gate:** same seed and canonical coordinates produce identical sampled terrain and mesh input.
4. **Performance gate:** startup and steady-state costs are separately measured; ordinary camera movement does not rebuild unchanged chunks.
5. **Integration gate:** mutation persistence and visibility appearance work; live environmental objects remain independent.
6. **Runtime gate:** Godot 4.8 headless tests and actual editor/game test pass before old renderer removal.

## Explicit exclusions

No Meeple AI, discovery, perception, environmental object spawning, unrelated optimization, or changes to Meeple population to conceal renderer cost. Do not incrementally migrate the old renderer into the prototype.
