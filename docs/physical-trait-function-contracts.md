# Physical Trait Function Contracts

Issue: [#32 — Connect base physical traits to actual physical functions](https://github.com/coringilbert16-cmyk/Society-Sim/issues/32)

This document records the Milestone 1 audit against the Issue #32 implementation branch. It is a contract for the implementation; it does not change trait scales or add unsupported gameplay systems.

## Current implementation audit

| Trait | Existing connection | Gap |
|---|---|---|
| Strength | `CharacterProfile.get_strength()` is converted to prototype force in `Meeple._get_physical_strength()`. The resulting force is checked against declared break resistance for standing and fallen objects. | The unrelated pickup-batch bonus has been removed. No lift, carry, push, or pull actions currently exist; physical-force defense is also deferred until combat exists. |
| Endurance | Fatigue cost now uses an inverse multiplier derived from Endurance; existing breaking and loose-resource gathering actions apply fatigue through that shared calculation. | Other sustained actions and actual rest behavior do not yet exist or are not connected. |
| Agility | Getter and trait description exist. Action animation labels include movement/navigation/jump actions. | No runtime performance calculation reads Agility. Animation selection is not a functional effect. No supported jump/climb traversal action has a trait-based result yet. |
| Constitution | `CharacterState` scales exposure accumulation, exposure reduction, damage, and healing using Constitution. Harmful food consumption passes the individual's Constitution into damage handling. | No disease simulation or injury-specific recovery system exists yet. Other future sources of damage/exposure must pass the individual's Constitution. |
| Speed | `CharacterProfile.get_speed()` initializes `Meeple.walk_speed`; hop cycle duration and distance preserve that natural pace. | Speed is copied once during setup. There is no separate condition/terrain movement modifier in this path; future effects must compose with rather than overwrite natural Speed. |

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
- Capacity for lifting/carrying/pushing/pulling only when those action systems exist.
- May contribute to resisting applied physical force, but is not the only defensive factor.
- Do not use strength as a generic bonus to unrelated gathering or perception. The old pickup-count shortcut is removed; add a real capacity rule only when the inventory/carrying model supports it.

### Endurance
- Scales fatigue cost for sustained physical exertion using a bounded inverse curve: rating 50 is neutral; 0 doubles baseline cost; 100 reduces it to two-thirds.
- Existing breaking attempts and loose-resource gathering apply base fatigue costs scaled by the Meeple's Endurance.
- `CharacterState` exposes shared exertion and fatigue-recovery methods; recovery is not yet wired to an in-game rest action.
- Applies to exertion from harvesting, striking, blocking, and resisting when those actions exist.
- Does not replace Strength's force contribution.

### Agility
- Influences successful execution or performance of jumping, climbing, narrow/difficult-terrain navigation, and maneuvering when those movement actions exist.
- May contribute to Dodge, which remains a distinct combat ability.
- Must affect a functional result (e.g. traversal feasibility, time, or maneuver outcome), not merely animation.

### Constitution
- Uses a resilience multiplier for exposure accumulation and damage: 0 = 1.5x, 50 = 1x, 100 = 0.5x.
- Uses a recovery multiplier for exposure reduction and healing: 0 = 0.5x, 50 = 1x, 100 = 1.5x.
- Harmful food consumption now applies the individual's Constitution to damage.
- Disease simulation and injury-specific recovery remain deferred until those systems exist.
- Must not make a Meeple immune or invulnerable, and must not duplicate Endurance's exertion/fatigue role.

### Speed
- Remains the natural maximum movement pace in metres per second.
- Hop cadence and average travel distance preserve the same natural speed; headless tests verify cycle duration and flight/landing proportions.
- Any terrain, fatigue, or injury effects must be applied as explicit modifiers to natural Speed, not by mutating or replacing the innate trait.

## Scope guardrails

- Preserve integer 0–100 scales for Strength, Endurance, Agility, and Constitution; preserve Speed in m/s.
- Do not add occupations, skill trees, a full combat system, disease simulation, or advanced carrying mechanics in this issue.
- Where an underlying action does not exist, define the integration point and defer functional implementation until that action exists.
- Tests should exercise observable calculations/outcomes, including low, neutral (50), and high trait values; avoid tests that only confirm getters return stored values.
- Strength headless coverage verifies that low- and high-Strength Meeple profiles produce different break outcomes.
- Endurance headless coverage checks the low/neutral/high multiplier, fatigue accumulation, recovery, and Meeple breaking/gathering exertion. Constitution headless coverage checks low/neutral/high resilience and recovery, exposure fill/drain, and actual harmful-food damage.
