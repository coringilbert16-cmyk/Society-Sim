# Meeple hand-held item presentation

Each Meeple owns a `MeepleHandheldItemController`. It discovers the imported Skeleton3D and creates BoneAttachment3D nodes on the rig's existing `Shoulder_L` and `Shoulder_R` bones. The hand sockets are offset from those shoulder pivots because the current authored rig does not expose separate wrist/hand bones.

The controller loads GLB models from a centralized item configuration table. Each entry specifies its model path, hand usage, local position, rotation, scale, and display priority. It can display one one-handed item in each hand, or a two-handed item that reserves both sockets. Two-handed models use one primary attachment transform; the current rig has no independent wrist/hand bones or hand IK, so exact two-palm gripping and final alignment require in-engine visual tuning.

Inventory remains authoritative. The controller presents supported items from the highest-priority inventory stacks and never changes quantities merely by attaching or detaching a visual. It synchronizes after resource pickup and periodically catches crafting output changes. Dropping an item creates a normal world resource pickup using that item's inventory ID, then decrements exactly one inventory unit. The same pickup path can collect it again. A caller can target a particular held item when using or dropping it; omitting the ID targets the primary held item.

`use_held_item(action, item_id)` and `finish_using_held_item()` expose a distinct use lifecycle. The Torch configuration also starts and loops its embedded GLB animation when attached. Starting use can trigger an existing action animation, but does not yet implement item-specific tool effects or autonomous combat behavior.

## Current configuration

- Stone Axe, Stone Hammer, Stone Knife (stone cleaver model), Stone Spear, Torch, Woven Basket, Sleeping Pad, Rope (rope bundle).
- Raw sticks, plant fiber, and small stones.
- One-handed items can occupy both hands simultaneously. Two-handed items reserve both.
- The socket offsets and per-model grip transforms are initial values and must be visually calibrated in Godot with the authored model.
