# Society Sim — Character Trait Framework

## Approved innate traits

All 22 proposed traits are approved. Trait values are represented on a normalized 0-100 scale. The scale is a storage convention; actual distributions and population averages are not yet defined.

### Physical

| Trait | Intended influence |
|---|---|
| Strength | Physical force and lifting/carrying capacity |
| Endurance | Sustained activity and fatigue resistance |
| Agility | Coordination, balance, and maneuverability |
| Constitution | Resilience to illness and injury, and recovery |
| Sight | Visual detection of detail and distance |
| Hearing | Sound detection, including faint sounds and direction |
| Smell | Detection and distinction of scents |

Physical traits may affect both what an individual can do and how well they withstand environmental and survival pressures.

### Cognitive

| Trait | Intended influence |
|---|---|
| Reasoning | Understanding situations and solving problems |
| Learning | Acquiring skills and adapting through experience |
| Memory | Retaining and recalling information |
| Planning | Anticipating needs and organizing future actions |
| Perception | Interpreting information detected by the senses |
| Creativity | Developing novel ideas and approaches |

Sight, hearing, and smell govern sensory detection. Perception governs interpretation of detected information.

### Temperament

| Trait | Intended influence |
|---|---|
| Sociability | Desire for social interaction |
| Agreeableness | Willingness to cooperate and accommodate |
| Assertiveness | Tendency to initiate and press for decisions |
| Aggressiveness | Tendency toward hostile or confrontational responses |
| Risk Tolerance | Willingness to accept uncertainty or danger |
| Patience | Tolerance for waiting and delayed results |
| Persistence | Willingness to continue despite difficulty |
| Generosity | Willingness to give or share resources |
| Selfishness | Tendency to prioritize personal interests |

Generosity and Selfishness are separate traits, not opposite ends of one value.

## Separate data layers

- **Innate traits:** relatively stable characteristics assigned to an individual.
- **Developed characteristics:** skills, knowledge, and learned habits accumulated through experience.
- **Current state:** changing needs, emotions, stress, fatigue, and injuries.

These layers must remain distinct in storage and behavior calculations.

## Correlations and generation

Traits may be statistically correlated, but correlations must remain tendencies rather than hard constraints. Unusual combinations must remain possible. No correlation strengths, latent factors, or population distributions have been selected yet.

The current TraitGenerator only creates a neutral 50-value set and validates trait data. It does not randomly generate individuals or assume correlations.

## Implementation boundary

This is a data foundation only. It does not yet connect traits to villager movement, survival needs, decisions, actions, social behavior, or visual appearance. Those systems will consume the profile later.
