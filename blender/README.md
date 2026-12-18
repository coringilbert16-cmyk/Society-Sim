# Society Sim Blender assets

## Voxel valley generator

Run `blender/scripts/build_voxel_valley.py` from Blender's Text Editor after opening the saved file from this synced repository.

The script generates a small-voxel landscape with a broad playable basin, layered distant mountain masses, a stepped river, and scattered reusable props. It exports:

- `assets/environment/voxel_valley.glb` — terrain, river, and distant mountain ranges
- `assets/vegetation/berry_bush.glb`
- `assets/vegetation/deciduous_tree.glb`
- `assets/vegetation/pine_tree.glb`
- `assets/props/rock_cluster.glb`

Each vegetation/prop model is exported as its own GLB so Godot can instance and distribute it independently. The preview scene also scatters copies to show the composition.

The older `build_valley.py` is retained for reference; use `build_voxel_valley.py` for the voxel direction.

This is the first voxel-art foundation. Review the render before replacing the existing Godot environment.
