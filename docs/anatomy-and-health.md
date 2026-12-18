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

Integrity and base efficiency are stored independently. Each condition can specify an efficiency impact at full severity. Effective efficiency applies each condition's severity-scaled impact multiplicatively, so multiple conditions compound without changing the stored base efficiency. No automatic integrity-to-efficiency conversion is used.

## Health conditions

A condition belongs to an individual and can affect one or more body parts, or be systemic.

- A localized condition references every affected body part.
- The same condition instance is shared by all body parts it affects.
- A systemic condition is tracked on the individual rather than requiring a body-part location.
- Multiple conditions can affect the same body part.
- Each condition stores its identity, severity, and progression rate.

Condition severity is normalized from 0 to 100. Progression is a signed change in severity per second: positive values worsen a condition, negative values improve it, and zero leaves it stable. Severity is clamped to the 0–100 range. The detailed effect of severity on body-part efficiency remains deferred.

## Fatigue and exposure

Fatigue and exposure are systemic health conditions owned by the individual, not innate traits. Both use the shared 0–100 condition-severity scale.

Fatigue increases when an action uses physical traits, not because an activity is classified as labor. Each action supplies the demand placed on each physical trait it uses, expressed in that trait's native units. Each demand is divided by the individual's actual capability in that trait, not by the maximum possible trait score. The resulting ratios are averaged into one combined exertion value; elapsed action time converts that value into fatigue. Demands above an individual's capability remain above a 1.0 exertion ratio. Endurance contributes through its own demand/capability ratio when the action uses it. The current aggregation is an unweighted arithmetic mean and is an initial implementation, not a final activity-specific calibration.

The state API accepts a dictionary of trait demands, elapsed time, and the individual's CharacterProfile. CharacterProfile exposes the individual's actual Strength, Endurance, Agility, Constitution, and Speed capabilities. Actions must report only the traits they meaningfully use. Existing action systems do not yet provide consistent exertion demands and durations, so they will be connected as those action mechanics are implemented. Rest, food, and water each reduce fatigue through separate recovery inputs. Food items can specify a `fatigue_recovery` amount in their consumption effect. Water recovery is exposed through the same state API; a drinking interaction is not yet implemented.

Exposure is also stored as a systemic health condition. Environmental systems change its severity; detailed environmental and Constitution-based rate calculations remain deferred.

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
- How conditions alter efficiency and how multiple effects combine.
- Context-specific localization rules for each damage source.
- A derived overall-health calculation from condition severity.
- Which capabilities depend on which body parts.
- Resistance, recovery, healing, and treatment calculations.
- Joint condition modeling.
