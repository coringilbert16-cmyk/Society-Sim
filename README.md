# Society Sim

Society Sim is a Godot 4.8 project exploring a persistent, emergent human society simulation. Its world and inhabitants are generated and updated through simulation systems rather than a fixed scenario.

## Current project

The live game uses an unbounded, deterministic procedural hex world. Terrain is rendered as combined, streamed hex-voxel sections with distance-based levels of detail. Meeples discover and activate areas of the world; environmental objects are instantiated for active areas and their mutations are retained when those objects are unloaded.

The current starting population is five Meeples. Characters have individual profiles, traits, state, experience, perception, and knowledge. They can move through the world, observe and interact with environmental objects, collect resources, and participate in crafting and learning systems.

Environmental content includes trees, rocks, berry bushes, and loose resource pickups. Content and population values are controlled by the current runtime configuration and generation systems; this README intentionally avoids treating prototype-era counts as fixed design constants.

## Run

1. Clone or download this repository.
2. Open the folder containing `project.godot` in Godot 4.8.
3. Import the project and run the main scene with F5.

The project uses the Godot 4.8 GL Compatibility renderer. The main scene is `scenes/main.tscn`.

## Important project boundaries

- `scripts/world.gd` is the current runtime composition and coordination point.
- `scripts/world_hex_terrain_renderer.gd` is the live hex terrain renderer.
- `scripts/world_terrain_generator.gd` provides deterministic terrain data. `scripts/world_hex_terrain_mesh_builder.gd` builds meshes shared by the live renderer and the standalone terrain benchmark.
- `scripts/world_interest_controller.gd`, `scripts/world_streaming_scheduler.gd`, `scripts/world_environment_lifecycle.gd`, `scripts/world_environment_data_cache.gd`, `scripts/world_environment_factory.gd`, and `scripts/world_perception_index.gd` implement the extracted world streaming and environment responsibilities.
- `scripts/characters/` contains character data and delegated character behavior systems.
- `scripts/crafting/` contains the crafting subsystem.
- `blender/` contains source assets and Blender-side workflows; imported runtime assets are referenced by their project paths.

See [the architecture overview](docs/architecture.md) for current ownership, dependencies, and known consolidation work. See [the world streaming architecture](docs/world-streaming-architecture.md) for the streaming/data/rendering contract.

## Tests and current limitations

The `.github/workflows/headless-tests.yml` workflow imports the project with Godot 4.8 and runs the headless regression scripts listed in that workflow. The suite covers several important crafting, resource, environment, terrain, and streaming behaviors, but it is not a substitute for testing the live game in Godot.

Some systems remain under active development. An action or catalog entry should not be assumed to imply that every planned mechanic is complete. Runtime-sensitive changes should be checked in the Godot editor/game as well as through headless tests.
