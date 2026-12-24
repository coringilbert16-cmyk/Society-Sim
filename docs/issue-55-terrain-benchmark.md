# Issue #55 — Stage 2 prototype performance benchmark

## Purpose
Collect repeatable runtime measurements from the isolated camera-centred terrain prototype before changing chunk size, adding LOD, or integrating it into the live world.

## Per-cell geometry allocation optimization
The builder now uses a constant six-direction corner table instead of calculating six trigonometric corner positions and allocating a packed corner array for every cell. It also removes the per-cell packed neighbor-height array; cached neighbor heights are read directly when side faces are emitted. Terrain geometry, cell dimensions, materials, and chunk size are unchanged. Compare the same stationary/travel benchmark and inspect the stage timings to determine whether geometry/buffer construction improved.

## Mesh construction optimization
The builder now uses indexed geometry. Each hex top has seven shared vertices (one center and six corners) for its six fan triangles; each side quad uses four vertices shared by its two triangles. Normals and colors remain separate at face boundaries so hard edges and material differences are preserved. The test checks vertex reuse, complete triangles, and index bounds.

## Preallocated mesh buffers

The chunk builder now allocates vertex, normal, color, and index buffers once at their proven per-cell upper bounds before geometry emission. Each cell can emit at most 31 vertices (7 top vertices plus 6 side quads × 4 vertices) and 54 indices (6 top triangles plus 6 side quads × 6 indices). Geometry is written directly by cursor into those buffers, then unused capacity is trimmed before mesh creation. The test asserts the allocation bounds. Terrain geometry, indexed topology, colors, normals, and chunk dimensions are unchanged.

Compare the same startup, stationary, and travel protocol against the preceding benchmark. The primary success measure is a reduction in geometry/buffer construction time and worst-case frame hitches without increasing visual defects or memory materially. The previous baseline was approximately 38.7 ms average geometry/buffer construction and 42.8 ms average total chunk build time. A single run is directional; repeat if results are close.

## Runtime telemetry
The prototype now displays and logs:
- Current FPS and overall average / maximum frame time.
- Separate startup, stationary, and travelling average / maximum frame times and sample counts. Startup ends after the initial chunk queue drains; subsequent frames are classified by camera movement input.
- Loaded and queued chunks; total chunks built and released.
- Average and maximum chunk build time.
- Per-chunk stage timings: terrain sampler calls, geometry plus packed-buffer construction, ArrayMesh object creation, and `add_surface_from_arrays` mesh upload. Both average and maximum stage times are reported.
- Cumulative generated cells, vertices, and triangles.
- Change in Godot static-memory usage since launch.

The static-memory figure is an engine-process estimate, not GPU/VRAM usage. Vertex and triangle totals are cumulative generation totals, not the current visible mesh totals. Triangle totals are calculated from the mesh index buffer. Stage timings isolate sampler-call duration from geometry/buffer work and mesh upload; they are instrumentation timings and include small timer overhead.

## Manual test protocol
1. Run `scenes/terrain_renderer_prototype.tscn` with F6 in the normal Godot editor/runtime configuration. Record the machine, resolution, renderer, and display mode.
2. Capture the initial startup period. Watch the pending-chunk queue drain and note any visible gaps or stalls.
3. Leave the camera still for at least 60 seconds after the queue reaches zero. Record the overlay and the `TERRAIN_BENCHMARK` output.
4. Move continuously with WASD across several chunk boundaries for at least two minutes. Rotate with Q/E and use Page Up/Page Down to vary camera height. Watch for gaps, repeated rebuilding, long frame times, and queue growth. The overlay and log now separate travelling frames from stationary frames.
5. Stop moving for 60 seconds. Confirm the queue drains and the loaded-chunk count stabilizes.
6. Record the final overlay and log output. Compare idle, travel, and post-travel behavior.

## Interpretation
- Startup generation and steady-state rendering must be assessed separately.
- A temporary queue during travel is expected; sustained queue growth while the camera is stopped is not.
- The maximum frame time helps expose single-frame chunk-build hitches that average FPS can hide.
- The current one-chunk-per-frame limit is a benchmark variable; do not tune it until measurements exist.
- Do not add LOD or change the 48×48 axial chunk candidate solely on intuition. Use measured frame/build costs and observed terrain quality.

## Scope boundary
This is measurement instrumentation and a repeatable manual test procedure only. It does not integrate the prototype with Meeples, discovery, mutations, or the live-world renderer. PR #57 remains draft until runtime results are reviewed.
