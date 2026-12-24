# Issue #55 — Live-world terrain integration

This records the accepted live terrain integration. The standalone prototype and distance-LOD work are now connected to the existing Society Sim world.

## Accepted runtime contract (2026-12-24)

- One shared world camera; no per-Meeple cameras.
- Terrain base brightness: **85%**.
- Each Meeple contributes a circular full-brightness illumination area with a **5 m radius**.
- Each Meeple's existing Vision component supplies its cone direction, range, and field of view; the cone illuminates terrain to 100%.
- Overlapping illumination remains capped at 100%.
- Illumination is a rendering effect only. It does not alter terrain existence, discovery, object knowledge, or environmental-object activity.
- Bright yellow-green grass and the integrated terrain appearance have been validated in the user's Godot 4.8 runtime.

## Integration boundaries

1. The live chunk renderer owns camera-centred terrain mesh streaming, LOD selection, and terrain shading.
2. The existing world remains authoritative for the deterministic seed, terrain sampler, canonical axial hex identity, world mutations, and active/remembered cell state.
3. The existing Meeple Vision component remains authoritative for each observer's vision cone.
4. Existing world streaming continues to activate/deactivate environmental objects and persist mutations. Renderer chunk unload/reload must not delete world state.
5. The world bridge supplies Meeple positions and Vision snapshots to the renderer; the renderer does not discover or own Meeples.
6. The renderer uses the shared WorldCameraController camera.
7. The previous terrain renderer source is retained for now; removal is cleanup, not a blocker for returning to core simulation work.

## Performance acceptance

- Average FPS must remain at least **60**; this is a hard floor.
- Track average/maximum frame time, loaded and pending chunks, and chunk build costs when performance is revisited.
- Memory behavior is outside Issue #55.
- Do not resume the rejected boundary-skirt seam experiment or unrelated optimization work without explicit approval.

## Status

- [x] Standalone combined-mesh terrain prototype and deterministic chunk streaming.
- [x] Distance-based 1x/2x/4x/8x LOD integration.
- [x] Live-world integration through the shared camera and existing terrain sampler.
- [x] Standard vertex-color pipeline for terrain materials.
- [x] Meeple circle and existing Vision-cone illumination.
- [x] Preserve separation from discovery and environmental-object lifecycle.
- [x] User runtime check: terrain appearance and general behavior accepted as good enough to resume core simulation work.
- [ ] Revisit performance only if runtime testing shows average FPS below the 60 FPS floor or frame-time instability becomes disruptive.
