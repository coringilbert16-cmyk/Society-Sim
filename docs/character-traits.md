# Society Sim — Physical Trait Framework

This document defines only the physical traits currently implemented in Society Sim. It does not define any non-physical traits or psychological systems.

## Physical trait scales

- **Strength, Endurance, Agility, Constitution:** shared integer scale from **0 to 100**, inclusive. Decimal values are invalid.
- **Speed:** metres per second (**m/s**), using real human movement speeds as the reference. The current reference range is **0–12.4 m/s**; unlike the four ratings, Speed is a physical pace, not a score.

For context, ordinary adult walking is approximately 1.4 m/s, brisk walking around 1.8 m/s, jogging around 2.8 m/s, and running commonly falls around 5 m/s or higher. Elite sprinting approaches the upper end of the reference range. These are reference points, not movement modes or behavioral rules.

The terrain's spatial coordinates are measured in metres, so a Speed value in m/s can be used directly as the maximum movement distance per second. An individual may move more slowly, but never faster than their innate Speed. Health, fatigue, agility, terrain, weather, injury, and other conditions may reduce current movement pace without changing the baseline Speed.

A newly created profile uses a neutral midpoint of **50** for an unassigned general physical trait and **1.4 m/s** for unassigned Speed. These are fallback values only; they do not generate a population distribution or prevent callers from assigning explicit individual values.

## Physical traits

| Trait | Intended influence |
|---|---|
| Strength | Capacity to exert physical force; lifting/carrying capacity; force applied when pushing, pulling, breaking, or physically attacking |
| Endurance | Capacity to sustain physical exertion over time, resist fatigue, and maintain performance as fatigue increases |
| Agility | Coordination and controlled maneuverability, including dodging, navigating difficult terrain and narrow spaces, jumping, and climbing |
| Constitution | Resistance to illness and disease; resilience to physical injury; recovery from illness and injury; general physical resilience under adverse conditions; rate at which the exposure meter fills and drains |
| Speed | Maximum natural movement pace in metres per second |

Strength directly influences the force an individual can inflict. It also contributes to their ability to withstand physical damage, but is not the sole determinant of damage resistance.

### Endurance

Endurance is an innate baseline trait. It influences:
- How long an individual can perform physically demanding activities before becoming fatigued.
- How quickly fatigue accumulates during physical exertion.
- How effectively an individual maintains performance as fatigue increases.

Fatigue is a health condition. Its definition and mechanics have not yet been designed. Endurance's influence on exertion and fatigue remains an intended trait relationship; it does not establish the definition, storage, or mechanics of fatigue.

### Agility

Agility is an innate baseline trait describing coordination and controlled maneuverability. It influences:
- **Dodging:** ability to evade incoming physical attacks.
- **Terrain navigation:** ability to move through uneven, obstructed, or difficult terrain.
- **Maneuverability:** ability to change direction and adjust movement quickly.
- **Coordination:** ability to execute complex or precise physical movements.
- **Movement recovery:** ability to regain control after stumbling, being displaced, or making an awkward movement.
- **Jumping and climbing:** ability to perform these movements effectively.
- **Narrow-space navigation:** ability to maneuver through tight or confined spaces.

Agility does not define movement speed, physical force, or endurance.

### Constitution

Constitution is an innate baseline trait describing general physical resilience. It influences:
- **Illness and disease resistance:** how resistant an individual is to becoming ill when exposed to disease or illness-causing conditions.
- **Injury resilience:** ability to withstand and remain functional under physical injury.
- **Recovery:** ability to recover from illness and physical injury.
- **General resilience:** ability to withstand adverse physical conditions.
- **Exposure meter:** how quickly exposure accumulates (fills) and dissipates (drains).

The exposure meter's specific meaning and mechanics, as well as Constitution's exact influence on its fill and drain rates, remain to be defined.

## Individual assignment and validation

Each CharacterProfile stores its own innate physical trait values. Callers can supply different dictionaries when creating individuals; only supplied traits are changed. The world exposes an optional per-meeple profile array, indexed by spawn order, so individual values can be entered without code changes.

Validation enforces the approved integer range for the four general physical traits and the m/s reference range for Speed.

## Separate data layers

- **Innate physical traits:** relatively stable baseline physical characteristics assigned to an individual.
- **Developed abilities:** skills and learned capabilities accumulated through experience.
- **Current state and health conditions:** changing needs, conditions, and injuries.

These layers must remain distinct in storage and behavior calculations.

## Implementation boundary

Trait definitions establish intended influences, not numerical formulas. Strength currently feeds the prototype's force-based breaking and carrying behavior, with its new 0–100 rating converted to the existing force units. Speed directly establishes the current movement ceiling. Endurance, Agility, and Constitution have connected effects across exertion, movement, resilience, and recovery as documented in `docs/physical-trait-function-contracts.md`.

Combat damage, damage resistance, fatigue mechanics, and exposure-meter mechanics remain subject to their documented implementation boundaries. Strength must remain a contributing factor rather than the only determinant of damage resistance.
