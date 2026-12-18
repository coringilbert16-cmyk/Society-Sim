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
- **Conditions:** descriptive entries associated with that body part.

Integrity and efficiency are stored independently. No automatic conversion or multiplier between them is implemented.

Condition entries are currently opaque dictionaries. Their schema, severity, stacking, duration, and effects have not been defined.

## Separation from innate traits

Innate traits remain in CharacterProfile. Body-part condition records belong to CharacterState. Health conditions must not overwrite baseline Strength, Endurance, Agility, Constitution, or Speed.

## Deliberately unimplemented

The following require additional design decisions:

- Damage types, localization, severity, and how damage changes integrity.
- Whether and how integrity affects efficiency.
- Injury and illness condition definitions and their relationship to body parts.
- Which capabilities depend on which body parts.
- Health summaries and any weighting of body parts.
- Fatigue mechanics and their relationship to Endurance.
- Resistance, recovery, healing, and treatment calculations.
- How general damage sources (such as harmful food) are assigned to anatomy.

The existing prototype-wide health meter and its generic damage/heal methods are retained temporarily for compatibility with current behavior. They are not yet derived from body-part condition and must not be treated as the final health model.
