# Issue #55 — Live-world integration contract

This document supersedes the earlier Stage 5 lighting/appearance proposal in the standalone renderer plan.

## User-approved integration decisions (2026-12-24)

- Standalone terrain visual detail and all three LOD tiers are accepted; do not block integration on further visual/LOD review.
- Use one shared world camera. Do not create a camera per Meeple.
- The terrain's base appearance is 15% darker than its normal full-brightness material color (brightness multiplier 0.85).
- Every Meeple contributes an independent circular illumination region with a **0.5 m radius**, centered on that Meeple's world position.
- Every Meeple's existing vision cone also illuminates terrain to full brightness, using the existing Vision component's direction, range, and 110-degree field of view.
- Circle and cone illumination combine as a union/max operation. Overlap does not add brightness beyond 100%.
- Illumination is rendering-only. It must not change terrain existence, discovery state, object knowledge, or environmental-object activity.

## Integration boundaries

1. The new chunk renderer owns camera-centered terrain mesh streaming, LOD selection, and terrain shading only.
2. The existing world remains authoritative for the deterministic seed, terrain sampler, canonical axial hex identity, world mutations, and active/remembered cell state.
3. The existing Meeple Vision component remains authoritative for each observer's cone direction, range, and angle. Do not create a second vision system.
4. Existing world streaming continues to activate/deactivate environmental objects and persist mutations. Renderer chunk unload/reload must never delete world state.
5. Renderer illumination inputs are snapshots supplied by the world bridge: Meeple position plus Vision direction/range/angle. The renderer must not discover or own Meeples.
6. Retain the shared camera from WorldCameraController and use it as the renderer's streaming center and view direction.
7. Do not remove the old renderer or terrain source until the replacement passes headless tests and the user's actual Godot 4.8 runtime check.

## Implementation sequence

- [ ] Add a live-world adapter mode to the standalone chunk renderer: external camera, external terrain sampler, no prototype camera controls/environment/HUD.
- [ ] Add shader-driven 0.85 base shading and up to the current live Meeple population's circle/cone illumination inputs. Update uniforms without rebuilding chunk geometry.
- [ ] Connect the adapter from World.gd after Meeples and the shared camera exist; keep the existing world discovery/object lifecycle untouched.
- [ ] Ensure camera-centered chunk streaming and LOD continue to use the existing canonical grid and seed.
- [ ] Confirm terrain mutations are represented by the authoritative sampler/state on chunk creation and rebuild.
- [ ] Add focused tests for 0.5 m circles, vision-cone boundaries, overlapping lights, 0.85 base shade, and separation from discovery/object lifecycle.
- [ ] Run Godot 4.8 headless CI; user validates the five-Meeple live scene before deleting old rendering paths.

## Performance constraints

- Average FPS must remain at least 60; this is a hard floor.
- Prioritize memory use while preserving that floor.
- Track average/maximum frame time, loaded and pending chunks, mesh payload, static memory delta, and chunk build costs.
- Do not resume the rejected boundary-skirt seam experiment or unrelated optimization work without explicit approval.
