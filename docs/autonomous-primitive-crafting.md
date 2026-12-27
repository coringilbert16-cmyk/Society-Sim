# Autonomous primitive crafting

## Runtime behavior

Each Meeple runs a lightweight crafting behavior controller on a staggered decision interval. The controller reads the registered recipe catalogue and the nearby society's unreserved inventories, then selects a useful primitive recipe in a stable priority order.

Before starting a recipe, it resolves dependencies:
- Missing intermediate materials are produced through their own recipes (for example, rope).
- Missing non-consumable tools are pursued through the recipe that creates the tool.
- Raw sticks and plant fibers are gathered from nearby loose pickups or by breaking suitable berry bushes.
- Small inventory-eligible rocks can be broken to release stone.
- Nearby Meeples pool ingredient quantities through the existing cooperative job manager. Tool requirements remain on the initiating Meeple, matching the crafting eligibility rules.

The behavior respects recipe knowledge, existing outputs, active jobs, reserved inventory, and critical hunger, thirst, and fatigue. It uses the existing world-owned crafting job lifecycle; it does not bypass eligibility, reservations, work progress, or output handlers.

## Item presentation

The handheld-item controller is integrated with the same branch as the recipe expansion. It periodically synchronizes against authoritative inventory, attaches supported authored GLBs to the current Meeple rig sockets, and starts the Torch's embedded animation. A crafted inventory item is therefore eligible for display as soon as the output handler adds it to inventory.

The current character rig still exposes shoulder bones rather than dedicated hand/wrist bones. Socket offsets and model grip transforms remain initial values that require visual calibration in Godot. Two-handed items reserve both hands but currently attach to one primary socket.

## Validation

Headless coverage exercises recipe registration and innate knowledge, autonomous pickup, autonomous job creation and completion, recipe/tool dependency resolution, authored inventory metadata, and handheld attachment/drop behavior.
