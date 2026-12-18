# Society Sim — Character Trait Framework

## Approved innate traits

All 22 proposed traits are approved. The trait value scale has not yet been selected. The catalog defines which traits exist, not their numeric ranges or population distributions.

Trait values represent an individual's natural baseline characteristics. Health conditions and other temporary states affect actual performance separately; they do not overwrite the baseline trait.

### Physical

| Trait | Intended influence |
|---|---|
| Strength | Capacity to exert physical force; lifting/carrying capacity; force applied when pushing, pulling, breaking, or physically attacking |
| Endurance | Capacity to sustain physical exertion over time, resist fatigue, and maintain performance as fatigue increases |
| Agility | Coordination and controlled maneuverability, including dodging, navigating difficult terrain and narrow spaces, jumping, and climbing |
| Constitution | Resistance to illness and disease; resilience to physical injury; recovery from illness and injury; general physical resilience under adverse conditions; rate at which the exposure meter fills and drains |
| Speed | Maximum natural movement pace; establishes the upper limit on how quickly an individual can move |

Strength directly influences the force an individual can inflict. It also contributes to their ability to withstand physical damage, but is not the sole determinant of damage resistance.

#### Endurance

Endurance is an innate baseline trait. It influences:
- How long an individual can perform physically demanding activities before becoming fatigued.
- How quickly fatigue accumulates during physical exertion.
- How effectively an individual maintains performance as fatigue increases.

Fatigue is a health condition. Its definition and mechanics have not yet been designed. Endurance's influence on exertion and fatigue remains an intended trait relationship; it does not establish the definition, storage, or mechanics of fatigue.

#### Agility

Agility is an innate baseline trait describing coordination and controlled maneuverability. It influences:
- **Dodging:** ability to evade incoming physical attacks.
- **Terrain navigation:** ability to move through uneven, obstructed, or difficult terrain.
- **Maneuverability:** ability to change direction and adjust movement quickly.
- **Coordination:** ability to execute complex or precise physical movements.
- **Movement recovery:** ability to regain control after stumbling, being displaced, or making an awkward movement.
- **Jumping and climbing:** ability to perform these movements effectively.
- **Narrow-space navigation:** ability to maneuver through tight or confined spaces.

Agility does not define movement speed, physical force, or endurance. No numeric scale, weighting, or action formula has been selected.

#### Constitution

Constitution is an innate baseline trait describing general physical resilience. It influences:
- **Illness and disease resistance:** how resistant an individual is to becoming ill when exposed to disease or illness-causing conditions.
- **Injury resilience:** ability to withstand and remain functional under physical injury.
- **Recovery:** ability to recover from illness and physical injury.
- **General resilience:** ability to withstand adverse physical conditions.
- **Exposure meter:** how quickly exposure accumulates (fills) and dissipates (drains).

The exposure meter's specific meaning and mechanics, as well as Constitution's exact influence on its fill and drain rates, remain to be defined. No numeric scale, weighting, or formula has been selected.

#### Speed

Speed is an innate baseline trait defining an individual's **maximum movement pace**. It establishes the upper limit on how quickly a meeple can move; an individual may move at any slower pace but cannot exceed this limit.

Current movement speed may be lower than this maximum due to factors including health, fatigue, agility, terrain, weather, and injury. These factors affect current performance, not the underlying Speed trait. Agility may influence how effectively an individual maneuvers and uses available movement capacity, but it does not raise the Speed ceiling.

Speed does not define acceleration, deceleration, or maneuverability. No numeric scale, weighting, or movement formula has been selected.

### Perception

| Trait | Intended influence |
|---|---|
| Sight | Visual detection of detail and objects at a distance |
| Hearing | Detection of sounds, including faint sounds and their direction |
| Smell | Detection and distinction of scents |

Sensory traits govern what information an individual can detect. The cognitive trait Perception governs interpretation and understanding of detected information.

### Cognitive

| Trait | Intended influence |
|---|---|
| Reasoning | Understanding situations and solving problems |
| Learning | Acquiring skills and adapting through experience |
| Memory | Retaining and recalling information |
| Planning | Anticipating needs and organizing future actions |
| Perception | Interpreting information detected by the senses |
| Creativity | Developing novel ideas and approaches |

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

- **Innate traits:** relatively stable baseline characteristics assigned to an individual.
- **Developed characteristics:** skills, knowledge, and learned habits accumulated through experience.
- **Current state and health conditions:** changing needs, conditions, emotions, and injuries.

These layers must remain distinct in storage and behavior calculations.

## Correlations and generation

Traits may be statistically correlated, but correlations must remain tendencies rather than hard constraints. Unusual combinations must remain possible. No correlation strengths, latent factors, or population distributions have been selected yet.

The current TraitGenerator only validates supplied trait data. It does not assign defaults, randomly generate individuals, or assume correlations.

## Implementation boundary

Trait definitions establish intended influences, not numerical formulas. No trait scale, combat damage formula, damage-resistance formula, fatigue mechanics, exposure-meter formula, or population distribution has been selected.

The current implementation may consume Strength where a system already uses physical force (such as breaking resistance and carrying capacity). Combat and damage-resistance systems will consume Strength when those systems are implemented; Strength must remain a contributing factor rather than the only determinant of resistance.
