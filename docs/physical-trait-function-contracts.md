# Physical Trait Function Contracts

Issue: [#32 — Connect base physical traits to actual physical functions](https://github.com/coringilbert16-cmyk/Society-Sim/issues/32)

This document records the Milestone 1 audit against the Issue #32 implementation branch. It is a contract for the implementation; it does not change trait scales or add unsupported gameplay systems.

## Current implementation audit

| Trait | Existing connection | Gap |
|---|---|---|
| Strength | Converts to prototype force for breaking; controls lift/carry capacity, pull progress, and melee strike force. | Pushing and force resistance are not implemented in this scope. |
| Endurance | Shared inverse fatigue multiplier applies to breaking, loose-resource gathering, lifting, sustained carrying, pulling, jumping, climbing, dodging, striking, and blocking. | Rest integration remains open. Harvesting and resisting are explicitly deferred. |
| Agility | Controls turning, hop heading, intentional jump reach, climb reach, dodge distance, and dodge success probability. | Narrow/difficult-terrain traversal beyond explicit climbing remains deferred. |
| Constitution | Scales exposure, general damage/healing, and localized body-part damage/recovery, including melee injuries. | Disease simulation and disease resistance remain deferred. |
| Speed | Natural movement pace and hop cadence preserve each Meeple's m/s value. Carried load and leg condition apply separate movement modifiers without changing innate Speed. | Terrain-specific movement modifiers remain deferred. |

## Functional ownership contracts

- **TraitCatalog / CharacterProfile:** remain the source of innate trait values and validated scales. No gameplay formulas belong in HUD code.
- **Physical performance calculations:** shared, deterministic calculations should convert innate ratings into action modifiers. Keep formulas centralized rather than re-implementing them in each action.
- **WorldInteractions:** owns outcomes for object interactions (break, pickup, and future force-based object actions). It should receive a profile or explicit performance result, not duplicate trait scaling.
- **Meeple movement:** owns movement pace and maneuver execution. Natural Speed is the baseline pace; terrain and temporary conditions, when implemented, must compose as modifiers.
- **CharacterState:** owns temporary fatigue, exposure, health, and injury state. Trait-dependent accumulation/recovery should be applied at the point those state changes occur, using the profile's innate traits.
- **Action systems:** should request a functional performance value and use it to determine success, capacity, duration, or cost. Animation remains presentation-only.

## Intended outcomes by trait

### Strength
- Force available for breaking and other implemented force actions.
- Capacity for lifting/carrying and force for pulling are implemented; pushing remains deferred.
- May contribute to resisting applied physical force, but is not the only defensive factor.
- Do not use strength as a generic bonus to unrelated gathering or perception. Inventory storage is constrained by total weight, total volume, maximum individual item dimensions, and occupied material-stack slots. Storage requires physical pickup first; objects that do not fit remain carried world objects.

### Endurance
- Scales fatigue cost for sustained physical exertion using a bounded inverse curve: rating 50 is neutral; 0 doubles baseline cost; 100 reduces it to two-thirds.
- Breaking attempts apply base fatigue costs scaled by Endurance. Loose-resource inventory pickup now uses the shared lift exertion cost, also scaled by Endurance.
- `CharacterState` exposes shared exertion and fatigue-recovery methods; recovery is not yet wired to an in-game rest action.
- Applies to exertion from striking and blocking. Harvesting and resisting remain explicitly deferred.
- Does not replace Strength's force contribution.

### Agility
- Controls direction-change performance through turn rate: 0 = 90 degrees/second, 50 = 180 degrees/second, 100 = 270 degrees/second.
- Meeple hop direction uses current facing, so the turn-rate difference changes actual travel direction rather than only model rotation.
- Intentional jumping, climbing, and Dodge are implemented. Narrow/difficult-terrain traversal beyond climbing remains deferred.
- Dodge remains a distinct combat ability; Agility may contribute without replacing it.

### Constitution
- Uses a resilience multiplier for exposure accumulation and damage: 0 = 1.5x, 50 = 1x, 100 = 0.5x.
- Uses a recovery multiplier for exposure reduction and healing: 0 = 0.5x, 50 = 1x, 100 = 1.5x.
- Harmful food consumption now applies the individual's Constitution to damage.
- Localized injury damage and recovery are implemented. Disease simulation and disease resistance remain deferred.
- Must not make a Meeple immune or invulnerable, and must not duplicate Endurance's exertion/fatigue role.

### Speed
- Remains the natural maximum movement pace in metres per second.
- Hop cadence and average travel distance preserve the same natural speed; headless tests verify cycle duration and flight/landing proportions.
- Any terrain, fatigue, or injury effects must be applied as explicit modifiers to natural Speed, not by mutating or replacing the innate trait.

## Scope guardrails

- Preserve integer 0–100 scales for Strength, Endurance, Agility, and Constitution; preserve Speed in m/s.
- Do not add occupations, skill trees, a full combat system, disease simulation, or advanced carrying mechanics in this issue.
- Where an underlying action does not exist, define the integration point and defer functional implementation until that action exists. Basic melee strike/block are included; advanced combat remains out of scope.
- Tests should exercise observable calculations/outcomes, including low, neutral (50), and high trait values; avoid tests that only confirm getters return stored values.
- Strength headless coverage verifies that low- and high-Strength Meeple profiles produce different break outcomes.
- Agility headless coverage verifies low/neutral/high turn rates and confirms that turn-rate differences change actual hop travel direction.
- Endurance headless coverage checks the low/neutral/high multiplier, fatigue accumulation, recovery, and Meeple breaking/gathering exertion. Constitution headless coverage checks low/neutral/high resilience and recovery, exposure fill/drain, and actual harmful-food damage.


## Issue #32 expanded action implementation

The following foundational actions now have callable Meeple APIs in `scripts/villager.gd`. Shared deterministic formulas live in `scripts/characters/physical_action_rules.gd`.

### Object handling
- `attempt_lift_object(object)` accepts any node with `resource_material_id`, rocks, and fallen trees. A berry lifted directly from a bush decrements the source bush count and becomes an independent dynamic resource. Standing trees and unrelated nodes are not liftable.
- Resource pieces use a shared light mass (0.25 handling units); rocks use declared `handling_mass` or their box volume; fallen trees use 12 handling units. Objects may override mass with metadata.
- `lifting_capacity(strength)` is 0.5 + Strength × 0.12. Current carried mass is included before accepting another object.
- `drop_carried_object(object)` returns an object to its original parent where possible, retaining its stable ID.
- `attempt_pull_object(object, distance)` moves supported objects toward the Meeple without carrying them. Progress scales with Strength relative to mass; zero Strength produces no movement.
- Carried mass reduces natural movement pace and adds continuous Endurance-scaled fatigue. Lift, pull, and drop are separate action costs.
- The world state store records carried status and position. Carried objects are omitted from chunk restoration. Rocks and fallen trees are promoted from their original generated records into persistent dynamic world-object records; resources detached from source objects are promoted into dynamic resource records. Their original generated instances remain suppressed, and the moved object is restored in its destination hex. Dropping or pulling transfers cell ownership; objects outside active hex footprints are persisted and released until rediscovered.

### Intentional traversal
- `attempt_jump(destination)` is a deliberate point-to-point jump with its own timed airborne arc, separate from ordinary rhythmic hopping. Agility sets horizontal and vertical reach; leg condition scales the limits.
- `attempt_climb(destination)` is a deliberate short upward transition with a timed movement phase. Agility sets vertical reach; arm and leg condition constrain it.
- Unsupported, too-distant, or unreachable destinations fail without movement.
- `attempt_dodge(direction)` moves laterally and opens a short evasion window. Dodge distance scales with Agility and leg condition.
- A strike during the dodge window resolves against a deterministic probability based on defender Agility and attacker Strength. A dodge is therefore not guaranteed.

### Basic melee and location damage
- `attempt_strike(target, location)` is a close-range Meeple-versus-Meeple action. Strength controls baseline damage; arm condition reduces delivered force; Endurance controls exertion.
- `attempt_block()` opens a short defensive window. Endurance controls damage reduction, and arm condition controls how effectively the block is performed. A block never nullifies all damage.
- A strike selects one of six shared body locations: head, torso, left/right arm, or left/right leg.
- `CharacterState.apply_location_damage(location, amount, constitution)` updates both the selected part's condition and the overall health summary. `get_body_part_efficiency(location)` exposes the resulting functional factor.
- Head condition reduces vision range and field of view; torso condition scales whole-body physical function; arm condition affects lifting, pulling, striking, and blocking; leg condition affects natural movement speed, jumping, climbing, and dodge distance.
- `heal_location(location, amount, constitution)` restores the same part and overall health using the existing Constitution recovery multiplier.

### Inventory and physical pickup
- Inventory is a set of material stacks with four independent constraints: maximum total weight (5.0 prototype units), maximum total volume (0.25 m³), maximum individual item dimension (0.5 m), and eight occupied material slots. Adding to an existing stack does not consume another slot.
- Material specifications define prototype weight, volume, and dimensions. Berries, stone, and plant fiber fit the current item-size rule; sticks and wood pieces are too long and cannot be stored.
- `Meeple.attempt_pickup_into_inventory(object)` first calls the physical lift action. Only an object marked as carried by that same Meeple can then be stored. Storage removes the world object and increments its material stack.
- If inventory weight, volume, dimensions, or slots prevent storage, the item remains a real object in `carried_objects` and continues to use the existing Strength-based handling capacity, movement slowdown, and Endurance-scaled fatigue. It is not converted into an inventory count.
- Loose-resource gathering now uses the lift-then-store path. Rocks and fallen trees remain eligible for the separate lift/carry/drop APIs and are not inventory items.

### Behavior activation boundary
- Physical action APIs are available and testable, but their existence does not authorize autonomous behavior. Strike, block, and dodge remain untriggered until psychology governs combat decisions. Jump and climb also remain explicit callable actions, not newly autonomous decisions. No aggression, threat-response, or combat target-selection rules are introduced here.


### Deliberately deferred
Harvesting and resisting actions are not implemented or newly wired to Endurance. Disease simulation and disease resistance remain deferred. There are no weapons, armor, ranged attacks, advanced combat tactics, or death rules in this implementation.

### Validation status
Focused headless assertions cover formulas, body-part damage/recovery, lifting/carrying/pulling, resource detachment, cell relocation, carried-object persistence, intentional jump/climb phases, dodge, strike, and block. GitHub Actions headless CI passes on the current PR head. In-game verification remains outstanding.


### Hex-streaming ownership safeguards
- Carried objects are not deleted when their source hex becomes remembered; their persistent record remains marked carried, preventing duplicate regeneration.
- Dropped/pulled objects are removed from their previous cell ownership list and assigned to the destination cell when it is active.
- If the destination is outside active Meeple footprints, the moved object is written to world state and its scene node is released. It is recreated when that destination hex becomes active.
- Rocks and fallen trees retain their stable IDs, break stage/yields, rotation, scale, and relevant mesh metadata through dynamic restoration.


### Integrated condition audit
- Natural Speed is initialized from the profile once. Effective movement composes one leg-condition multiplier and one carried-load multiplier; neither overwrites the innate Speed value. Fatigue and exposure do not currently add separate movement penalties.
- Constitution is applied once to each damage event. Local body-part condition and the overall health summary receive the same adjusted damage amount as parallel representations; the amount is not subtracted twice from overall health.
- Endurance scales exertion accumulation. Existing fatigue recovery subtracts its requested amount without resetting fatigue or altering the accumulated Endurance difference; focused tests cover this.
- Terrain height is used to validate jump/climb destinations and landing height. A separate terrain-speed modifier does not yet exist, so terrain cannot double-apply a movement penalty.
