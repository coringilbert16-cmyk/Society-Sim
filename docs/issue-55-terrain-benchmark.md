# Issue #55 — Stage 2 prototype performance benchmark

## Purpose
Collect repeatable runtime measurements from the isolated camera-centred terrain prototype while validating camera-centred streaming and distance-based LOD before live-world integration. The prototype runs uncapped: VSync is disabled and the engine maximum-FPS setting is zero (unlimited). The optimization priority is memory reduction. Average FPS must remain at or above 60 as a hard minimum; do not spend effort chasing higher FPS once that requirement is met. Track memory use alongside average and maximum frame times.

## Geometry emission optimization

The current optimization removes the temporary per-cell top-corner index Array and inlines vertex/index emission for hex tops and exposed side quads. It also writes side-face normals and colors directly without a per-face attribute loop. It preserves the same indexed topology, vertex order, normals, colors, face inset, and exposed-wall rules. The goal is to reduce GDScript helper dispatch and per-cell temporary allocation in the measured geometry/buffer stage. Benchmark against the clean append-based baseline before retaining further optimization work.

## Neighbor-height reuse optimization
The builder now uses one reusable six-value packed buffer for the entire chunk build. Each cell's six neighbor heights are fetched once from the height cache, stored in that buffer, and reused for both slope classification and exposed-wall decisions. This removes the second set of six dictionary lookups per cell without allocating a new buffer for each cell. Terrain geometry, cell dimensions, materials, and chunk size are unchanged. Compare the same stationary/travel benchmark and inspect the geometry/buffer stage timings; reject the change if it regresses performance.

## Neighbor-height reuse benchmark result

The first runtime comparison after reusing the six neighbor heights per cell showed a clear improvement over the previous append-based geometry-emission build:

| Metric | Previous benchmark | Neighbor reuse |
|---|---:|---:|
| 60-second average frame time | 22.04 ms | 19.20 ms |
| Average chunk build | 31.96 ms | 25.23 ms |
| Geometry/buffer stage | 27.78 ms | 21.18 ms |
| Startup average frame time | 35.44 ms | 28.59 ms |
| Maximum frame time | 136.85 ms | 68.83 ms |
| Static memory delta | 6.2 MiB | 6.1 MiB |

The geometry/buffer stage improved by about 23.8%, and average chunk build time improved by about 21.1%. The change is retained. The latest run still averages about 19.2 ms per frame overall (approximately 52 FPS by frame-time calculation), with stationary frames averaging 16.71 ms and travel frames averaging 19.13 ms. The remaining performance work should focus on reducing chunk-build frame spikes and distributing generation work more evenly across frames, rather than further optimizing neighbor-height lookups.

## Incremental frame-budgeted chunk generation experiment

Chunk construction is now resumable. The renderer starts one chunk build at a time and asks the mesh builder to process cells for a maximum target budget of 5,000 microseconds per frame. The builder retains its cell cursor, height cache, neighbor-height buffer, and packed geometry arrays between frames; the completed chunk is uploaded and made visible only after all cells are emitted. This avoids exposing partial meshes and keeps the existing deterministic cell order and geometry.

The benchmark's average/max chunk-build metrics now represent accumulated CPU work across the frames used to complete a chunk, rather than wall-clock time from beginning to completion. Frame-time metrics remain the primary measure of whether the time budget is protecting responsiveness. The 5 ms target is experimental: validate actual per-frame hitches, chunk queue behavior during continuous travel, and startup completion. A budget that protects frame time but causes the pending queue to grow continuously is not acceptable.

A headless regression test compares the one-shot and incremental builders' generated vertices and indices for identical input cells.

## Chunk completion-frame profiling

The renderer now records the maximum frame time spent in three distinct parts of incremental chunk completion:
- Incremental cell-processing step (including the final step that reaches the end of the cell list).
- Finalization via `finish_chunk()`, including ArrayMesh creation and surface upload.
- Scene attachment and bookkeeping after the mesh is returned.

The benchmark log also reports how many cell-processing frames exceeded the nominal 5 ms budget. This is expected occasionally because at least one cell is processed per call and timer checks occur between cells; the counter quantifies the overshoot. Compare these stage maxima with `max_frame_ms` to identify whether the long hitch coincides with chunk completion or occurs elsewhere (for example initial scene/render setup). This is diagnostic instrumentation only; geometry and scheduling behavior are unchanged.

## Mesh construction optimization
The builder now uses indexed geometry. Each hex top has seven shared vertices (one center and six corners) for its six fan triangles; each side quad uses four vertices shared by its two triangles. Normals and colors remain separate at face boundaries so hard edges and material differences are preserved. The test checks vertex reuse, complete triangles, and index bounds.

## Preallocated mesh buffer experiment — rejected

An experiment allocated maximum-capacity vertex, normal, color, and index buffers per chunk, wrote directly by cursor, then trimmed unused capacity. The 30/60-second runtime benchmark showed a regression: average geometry/buffer construction increased from approximately 38.68 ms to 43.24 ms, average chunk build increased from 42.79 ms to 47.80 ms, and average frame time increased from approximately 26–27 ms to 31.14 ms. The experiment was reverted. The append-based indexed mesh builder remains the baseline.

## Runtime telemetry
The prototype now displays and logs:
- Current FPS and overall average / maximum frame time; average FPS must remain at least 60.
- Separate startup, stationary, and travelling average / maximum frame times and sample counts. Startup ends after the initial chunk queue drains; subsequent frames are classified by camera movement input.
- Loaded and queued chunks; total chunks built and released.
- Average and maximum chunk build time.
- Per-chunk stage timings: terrain sampler calls, geometry plus packed-buffer construction, ArrayMesh object creation, and `add_surface_from_arrays` mesh upload. Both average and maximum stage times are reported.
- Cumulative generated cells, vertices, and triangles.
- Current and peak change in Godot static-memory usage since launch.
- Estimated current and peak packed mesh payload for all loaded chunks.

The static-memory figure is an engine-process estimate, not GPU/VRAM usage. Current loaded mesh payload is an estimate based on packed vertex (12 bytes), normal (12 bytes), compact RGBA8 custom color (4 bytes), and index (4 bytes) data for currently loaded chunks; it excludes driver/GPU allocation overhead. Peak loaded mesh payload records the highest simultaneously loaded estimate. Vertex and triangle totals are cumulative generation totals, not the current visible mesh totals. Triangle totals are calculated from the mesh index buffer. Stage timings isolate sampler-call duration from geometry/buffer work and mesh upload; they are instrumentation timings and include small timer overhead.

## Manual test protocol
1. Run `scenes/terrain_renderer_prototype.tscn` with F6 in the normal Godot editor/runtime configuration. Record the machine, resolution, renderer, and display mode.
2. Capture the initial startup period. Watch the pending-chunk queue drain and note any visible gaps or stalls.
3. Leave the camera still for at least 60 seconds after the queue reaches zero. Record the overlay and the `TERRAIN_BENCHMARK` output.
4. Move continuously with WASD across several chunk boundaries for at least two minutes. Rotate with Q/E and use Page Up/Page Down to vary camera height. Watch for gaps, repeated rebuilding, memory growth, long frame times, and queue growth. The overlay and log now separate travelling frames from stationary frames.
5. Stop moving for 60 seconds. Confirm the queue drains and the loaded-chunk count stabilizes.
6. Record the final overlay and log output. Compare idle, travel, and post-travel behavior.

## Interpretation
- Startup generation and steady-state rendering must be assessed separately.
- A temporary queue during travel is expected; sustained queue growth while the camera is stopped is not.
- The maximum frame time helps expose single-frame chunk-build hitches that average FPS can hide.
- The current one-chunk-per-frame limit is a benchmark variable; do not tune it until measurements exist.
- Evaluate distance LOD using measured frame/build costs, loaded mesh payload, and visible terrain quality. Keep the 48×48 axial chunk ownership grid stable while varying the sampling density within each chunk.

## Scope boundary
This is measurement instrumentation and a repeatable manual test procedure only. It does not integrate the prototype with Meeples, discovery, mutations, or the live-world renderer. PR #57 remains draft until runtime results are reviewed.

## Memory-first optimization baseline

The mesh builder now releases its temporary packed geometry arrays and per-chunk height cache immediately after the completed ArrayMesh has accepted the surface data. Previously, those arrays remained referenced by the builder until the next chunk began, retaining a full chunk's CPU-side geometry after upload and overlapping with the next chunk's allocations. The builder records the packed mesh payload size before releasing those arrays.

The renderer tracks estimated packed mesh payload for currently loaded chunks and its peak, subtracting a chunk's estimate when that chunk is released. It also records current and peak Godot static-memory deltas. These are separate measurements: the packed payload is a useful estimate of retained mesh data, while static memory is process-wide and does not include a reliable GPU/VRAM total. Validate memory after startup, during sustained travel, and after stopping to allow distant chunks to be released. Average FPS must remain >=60.

## Compact RGBA8 terrain color experiment

Terrain vertex colors are now stored in custom vertex channel 0 as four normalized 8-bit channels (RGBA8), rather than Godot's full-width PackedColorArray representation. A small spatial shader forwards CUSTOM0 into COLOR so the existing terrain colors continue through the normal lighting pipeline. Vertex positions, normals, indices, face boundaries, and terrain color calculations are unchanged; color precision is quantized to 256 levels per channel.

The builder's retained mesh-payload estimate now uses 12 bytes per position, 12 bytes per normal, 4 bytes per RGBA8 color, and 4 bytes per index. This reduces the estimated per-vertex attribute payload from 40 bytes to 28 bytes (before indices), a 30% reduction in vertex attributes. The percentage reduction in combined vertex-plus-index payload is lower and depends on the chunk's index-to-vertex ratio; indices are unchanged. The temporary color buffer is also four bytes per vertex rather than sixteen.

Treat this as an experiment until a Godot 4.8 runtime check confirms the terrain renders with correct colors and lighting. Compare loaded and peak mesh payload against the previous 76.9–79.8 MiB range, check static-memory deltas, and confirm average FPS remains at least 60. The benchmark estimate now describes the compact mesh data format, not the former PackedColorArray format. Do not merge this experiment solely on the theoretical byte reduction.

## Avoiding mesh-array readback copies

The renderer now reads vertex and index counts captured by the builder before it releases the packed arrays. It no longer calls `ArrayMesh.surface_get_arrays()` after upload just to count geometry, which could create another full set of temporary packed-array copies for every completed chunk. This changes telemetry only and avoids a potentially large transient memory allocation.
\n\n## Distance-based terrain LOD experiment\n\nThe standalone renderer now targets a 100 m load radius and 118 m retention radius. Chunk geometry uses three deterministic detail tiers selected by chunk-center distance: full-resolution hexes inside 58 m (1x), 2x-spaced larger hexes from 58–80 m, and 4x-spaced larger hexes from 80–100 m. The coarse tiers sample the same deterministic terrain generator at canonical world coordinates; they reduce cells and mesh geometry rather than hiding terrain. Chunks are rebuilt only when crossing a tier boundary, and the benchmark HUD reports loaded chunk counts by tier. This first pass intentionally uses hard LOD boundaries; inspect for visible seams or abrupt silhouette changes. Validate average FPS >=60, frame-time stability, memory, startup completion, and continuous travel before retaining it.\n

## LOD chunk-boundary seam correction

The distance-LOD prototype now emits deterministic boundary skirts only where adjacent chunks select different LOD sampling sizes. Each shared axial edge has one owner (positive axial directions only), preventing duplicate coplanar skirts; same-LOD chunk boundaries do not receive skirts. Skirts extend to the shared terrain floor to cover T-junction gaps. A focused flat-height headless test confirms boundary geometry is emitted. This is a visual correctness fix, not a general performance optimization. Validate in Godot 4.8 while crossing chunk boundaries at 1x/2x/4x LOD and check the added boundary geometry's memory/frame-time impact.
