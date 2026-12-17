# Society Sim

A Godot 4 project for a persistent, emergent human society simulation.

## First milestone: populated valley

The initial scene procedurally creates:
- A non-flat valley roughly 35 acres in relative scale, bounded by mountain ridges.
- A river running from the northern mountain side through the valley.
- 48 berry bushes, each with a finite harvest stock.
- Decorative trees and rocks.
- 30 individual villagers with distinct visual variations and simple local wandering.

The terrain, resources, and villagers are generated from scripts; no external art assets are required.

## Run

1. Clone or download this repository.
2. Open Godot 4.3 or newer.
3. Import the folder containing `project.godot`.
4. Open the project and run the main scene (F6 is not required; press F5).

## Current limits

This is the first visual population pass. Villagers are present and move around the valley, but they do not yet seek food or water, and their hunger, thirst, health, and exposure systems are not implemented. Berry bushes expose a finite harvest function, but villager harvesting is a later step. Trees and rocks are decorative.
