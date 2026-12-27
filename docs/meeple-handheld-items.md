# Meeple hand-held item presentation

Each Meeple owns a `MeepleHandheldItemController`. It discovers the imported Skeleton3D and creates BoneAttachment3D nodes on the rig's existing `Shoulder_L` and `Shoulder_R` bones. The hand sockets are offset from those shoulder pivots because the current authored rig does not expose separate wrist/hand bones.

The controller loads GLB models from a centralized item configuration table. Each entry specifies its model path, hand usage, primary attachment hand, local position, rotation, scale, and display priority. Two-handed items reserve both sockets while using one primary attachment transform; the current rig has no independent wrist/hand bones or hand IK, so exact two-palm gripping and final alignment require in-engine visual tuning.

Inventory remains authoritative. The controller displays one representative item from the highest-priority supported inventory stack and never changes quantities merely by attaching or detaching a visual. The display synchronizes after resource pickup and periodically catches crafting output changes. Dropping creates a normal world resource pickup using the held item's inventory ID, then decrements exactly one inventory unit. The same pickup path can collect it again.

`use_held_item(action)` and `finish_using_held_item()` expose a distinct use lifecycle. Starting use can trigger an existing action animation, but does not yet implement item-specific tool effects or autonomous combat behavior.

## Current configuration

- Stone Axe, Stone Hammer, Stone Knife (stone cleaver model), Stone Spear, Torch, Woven Basket, Sleeping Pad, Rope (rope bundle).
- Raw sticks, plant fiber, and small stones.
- One displayed item at a time. The inventory may contain additional stacks not currently represented in a hand.
- The socket offsets and item transforms are initial values and must be visually calibrated in Godot with the authored model.
