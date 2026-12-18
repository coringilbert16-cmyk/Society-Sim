# Society Sim Blender asset workshop

Blender is used to create and export reusable visual assets, not to build the playable landscape.

## Asset direction

- Build individual voxel-style pieces and reusable props.
- Keep the visual block scale consistent with the game: **one terrain cube = 0.2 metres**.
- Props such as trees, bushes, rocks, and later environmental details are exported independently as GLB files.
- Godot instances and distributes those assets in the generated world.

## World generation

The playable terrain is generated in Godot by `scripts/voxel_terrain.gd`. It uses chunked meshes and a 0.2 metre voxel grid. The first prototype generates a compact valley section to establish the look and performance before expanding the world.

The old `build_voxel_valley.py` and `build_valley.py` scripts are retained as historical experiments. They are no longer the world-generation workflow.
