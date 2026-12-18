# Blender environment tools

These scripts generate reusable environment assets for Society Sim.

## Build the valley

1. Open this repository's `blender/scripts/build_valley.py` in Blender's Scripting workspace.
2. Run the script.
3. It generates a low-poly, 2.5D-inspired valley and exports:
   `assets/environment/valley.glb`
4. Godot imports the GLB automatically when the project is open.

The generated scene includes a broad valley floor, raised mountain shoulders, a winding river descending from the rear ridge, gravel banks, berry bushes, trees, and rocks.

The Blender camera and light are preview-only; the exported GLB contains the environment meshes. This is a first visual blockout, intended for review and iteration rather than a finished level.

Requires Blender with the glTF 2.0 exporter enabled.
