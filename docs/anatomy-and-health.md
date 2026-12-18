# Basic Anatomy and Health Foundation

## Scope

All current individuals share one standard human anatomy. Species variation is out of scope.

The initial anatomy contains only 18 basic external body parts:

- Head: head.
- Torso: neck, chest, abdomen, pelvis, back.
- Left arm: upper arm, forearm, hand.
- Right arm: upper arm, forearm, hand.
- Left leg: thigh, lower leg, foot.
- Right leg: thigh, lower leg, foot.

Shoulders, elbows, wrists, hips, knees, and ankles are joints connecting body parts. They are not independently tracked parts in this foundation.

No organs, internal anatomy, substructures, or functional systems are included.

## Body-part condition records

Each individual owns a separate state record for every basic body part. Each record contains:

- **Integrity:** normalized from 0.0 to 1.0, where 1.0 is the unimpeded reference state.
- **Efficiency:** normalized from 0.0 to 1.0, where 1.0 is the unimpeded reference state.
- **Conditions:** references to condition instances that affect that part.

Integrity and efficiency are stored independently. Conditions can influence efficiency; however, no automatic integrity-to-efficiency conversion or condition-effect formula has been selected.

## Health conditions

A condition belongs to an individual and can affect one or more body parts, or be systemic.

- A localized condition references every affected body part.
- The same condition instance is shared by all body parts it affects.
- A systemic condition is tracked on the individual rather than requiring a body-part location.
- Multiple conditions can affect the same body part.
- Each condition stores its identity, severity, and progression rate.

The severity scale, progression units, progression rules, and method for combining condition effects on efficiency remain to be defined. These values are stored but not automatically advanced or applied yet.

## Context-specific damage localization

Damage sources are responsible for identifying affected body parts based on their context. There is no universal random body-part selector.

For example, a fall event can identify the legs as affected. Other events can identify different parts according to their circumstances. The event-specific localization rules and damage calculations remain to be implemented.

## Overall health

Health is a summary of an individual's condition, not a life/death qualifier. It does not determine whether an individual is alive or dead.

The legacy coarse health value remains temporarily for compatibility. It is not yet calculated from body-part integrity, efficiency, or conditions. A meaningful summary calculation requires decisions about how different conditions and affected parts contribute.

## Separation from innate traits

Innate traits remain in CharacterProfile. Body-part condition records and health conditions belong in CharacterState. Health conditions must not overwrite baseline Strength, Endurance, Agility, Constitution, or Speed.

## Deliberately deferred

- Damage types, severity, and how damage changes integrity.
- How condition severity and progression work over time.
- How conditions alter efficiency and how multiple effects combine.
- Context-specific localization rules for each damage source.
- How overall health is summarized from individual conditions.
- Which capabilities depend on which body parts.
- Fatigue mechanics and their relationship to Endurance.
- Resistance, recovery, healing, and treatment calculations.
- Joint condition modeling.
