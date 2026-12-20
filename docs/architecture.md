# Architecture overview

This document describes the current implementation boundaries. It is an orientation guide, not a target design or a promise that every planned system exists.

## Runtime entry point

- `project.godot` selects `scenes/main.tscn`.
- `scenes/main.tscn` provides the scene root.
- `scripts/world.gd` coordinates world startup, terrain and resource creation, meeple spawning, and setup of the camera and selection controllers.

The world controller is intentionally the current integration point. Its responsibilities are known to be broad; splitting them should preserve behavior and happen as a separate, tested change.

## Current system ownership

- `scripts/characters/world_knowledge.gd` owns discovery records, naming, and evidence. It exposes the existing interaction API as a compatibility facade.
- `scripts/characters/world_interactions.gd` owns physical breaking, pickup, and eating effects; it reports resulting evidence through the discovery registry.


| Area | Current location | Responsibility |
|---|---|---|
| World orchestration | `scripts/world.gd` | Creates and connects the runtime world, population, camera, and selection UI |
| Terrain | `scripts/voxel_terrain.gd` | Builds chunked hex-prism terrain and the river surface |
| Meeple runtime | `scripts/meeple.gd` | Initializes an individual and coordinates perception, interaction decisions, and delegated behavior controllers |
| Camera controls | `scripts/world_camera_controller.gd` | Owns camera setup, input, movement, zoom, terrain clearance, and world-boundary clamping |
| Meeple selection and HUD | `scripts/meeple_selection_controller.gd` | Owns meeple hit testing, selection state, highlight beam, and information panel |
| Meeple movement | `scripts/characters/meeple_movement_controller.gd` | Owns hop timing, interpolation, terrain following, and movement arm-swing coordination |
| Meeple action animation | `scripts/characters/meeple_action_animation.gd` | Owns action poses, animation timing, and return to neutral |
| Meeple articulation | `scripts/characters/meeple_articulation.gd` | Applies simple waist and shoulder poses to the imported skeleton |
| Character data | `scripts/characters/character_profile.gd`, `character_state.gd`, `character_experience.gd` | Stores profile, current state, and accumulated experience |
| Traits and abilities | `scripts/characters/trait_catalog.gd`, `trait_generator.gd`, `developed_ability.gd` | Defines and generates traits and stores developed abilities |
| Vision and knowledge | `scripts/characters/vision.gd`, `world_knowledge.gd`, `discovery_language.gd` | Observes objects and maintains individual discovery/knowledge records |
| Physical interactions | `scripts/characters/world_interactions.gd` | Applies breaking, pickup, and eating effects while sending evidence to the discovery registry |
| World objects | `scripts/berry_bush.gd`, `scripts/resource_pickup.gd` | Implements berry harvesting and loose material pickup visuals |
| Automated checks | `tests/` | Contains headless discovery/resource checks and meeple articulation verification |

## Current interaction flow

1. The world creates terrain and environmental objects, then spawns meeples.
2. A meeple observes nearby perceivable objects through its vision and knowledge code.
3. Interactions can change object state or release collectible resources.
4. Resource pickups are represented as individual world nodes.
5. Character data and activity/knowledge records are updated by the current interaction code.

Some of these responsibilities still cross script boundaries through node metadata, groups, dictionaries, and method calls. Those interfaces are part of the current implementation and should not be changed casually.

## Repository conventions

- `scenes/`: Godot scene files.
- `scripts/`: runtime GDScript.
- `scripts/characters/`: character-specific data and behavior.
- `tests/`: scripts used for automated or manual verification.
- `blender/`: Blender-side asset workflow and source scripts. Godot runtime assets must be committed at the paths referenced by the project.
- `docs/`: maintained project explanations and design references.
- `.godot/`: local Godot editor/import cache; do not commit it.
- Blender backup files (for example, `.blend1`) are local working artifacts; do not commit them.

Use `meeple` terminology consistently in runtime script names, identifiers, and user-facing text.

## Validation

The GitHub Actions workflow currently imports the Godot project and runs `tests/headless_discovery_resources.gd`. The articulation script is a separate verification entry point. Automated coverage does not yet represent a full runtime or integration test suite.
