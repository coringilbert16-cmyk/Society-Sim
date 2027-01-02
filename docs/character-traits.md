# Society Sim — Character Trait Framework

## Approved innate traits

All 22 proposed traits are approved. Trait values represent an individual's natural baseline characteristics. Health conditions and other temporary states affect actual performance separately; they do not overwrite the baseline trait.

### Physical trait scales

- **Strength, Endurance, Agility, Constitution:** shared integer scale from **0 to 100**, inclusive. Decimal values are invalid.
- **Speed:** metres per second (**m/s**), using real human movement speeds as the reference. The current reference range is **0–12.4 m/s**; unlike the four ratings, Speed is a physical pace, not a score.

For context, ordinary adult walking is approximately 1.4 m/s, brisk walking around 1.8 m/s, jogging around 2.8 m/s, and running commonly falls around 5 m/s or higher. Elite sprinting approaches the upper end of the reference range. These are reference points, not movement modes or behavioral rules.

The terrain's spatial coordinates are measured in metres, so a Speed value in m/s can be used directly as the maximum movement distance per second. An individual may move more slowly, but never faster than their innate Speed. Health, fatigue, agility, terrain, weather, injury, and other conditions may reduce current movement pace without changing the baseline Speed.

A newly created profile uses a neutral midpoint of **50** for an unassigned general physical trait and **1.4 m/s** for unassigned Speed. These are fallback values only; they do not generate a population distribution or prevent callers from assigning explicit individual values.

### Physical

| Trait | Intended influence |
|---|---|
| Strength | Capacity to exert physical force; lifting/carrying capacity; force applied when pushing, pulling, breaking, or physically attacking |
| Endurance | Capacity to sustain physical exertion over time, resist fatigue, and maintain performance as fatigue increases |
| Agility | Coordination and controlled maneuverability, including dodging, navigating difficult terrain and narrow spaces, jumping, and climbing |
| Constitution | Resistance to illness and disease; resilience to physical injury; recovery from illness and injury; general physical resilience under adverse conditions; rate at which the exposure meter fills and drains |
| Speed | Maximum natural movement pace in metres per second |

Strength directly influences the force an individual can inflict. It also contributes to their ability to withstand physical damage, but is not the sole determinant of damage resistance.

#### Endurance

Endurance is an innate baseline trait. It influences:
- How long an individual can perform physically demanding activities before becoming fatigued.
- How quickly fatigue accumulates during physical exertion.
- How effectively an individual maintains performance as fatigue increases.

Fatigue is a health condition stored on CharacterState on a 0–100 scale. It accumulates continuously while a Meeple is not resting, including while idle, with activity-specific multipliers applied to a shared baseline rate. Basic rest reduces fatigue; fire-assisted rest and sleeping increase recovery. Rest is continuously prioritized by current fatigue severity and can be interrupted when another feasible objective becomes more important; it has no fixed start or finish threshold. Endurance modifies accumulation through a bounded inverse curve (0 = 2x, 50 = 1x, 100 = 2/3x). Fatigue recovery also accounts for Endurance, Strength, Constitution, and current fatigue: Endurance uses the reciprocal of its accumulation multiplier; Strength and Constitution each contribute a centered 0.8–1.2 factor; and the current-fatigue factor rises from 0.8 at zero fatigue to 1.2 at maximum fatigue. The combined trait factor weights Endurance at 40%, Strength at 20%, and Constitution at 40%. All factors are neutral at trait/fatigue value 50.

#### Agility

Agility is an innate baseline trait describing coordination and controlled maneuverability. It influences:
- **Dodging:** ability to evade incoming physical attacks.
- **Terrain navigation:** ability to move through uneven, obstructed, or difficult terrain.
- **Maneuverability:** ability to change direction and adjust movement quickly.
- **Coordination:** ability to execute complex or precise physical movements.
- **Movement recovery:** ability to regain control after stumbling, being displaced, or making an awkward movement.
- **Jumping and climbing:** ability to perform these movements effectively.
- **Narrow-space navigation:** ability to maneuver through tight or confined spaces.

Agility does not define movement speed, physical force, or endurance.

#### Constitution

Constitution is an innate baseline trait describing general physical resilience. It influences:
- **Illness and disease resistance:** how resistant an individual is to becoming ill when exposed to disease or illness-causing conditions.
- **Injury resilience:** ability to withstand and remain functional under physical injury.
- **Recovery:** ability to recover from illness and physical injury.
- **General resilience:** ability to withstand adverse physical conditions.
- **Exposure meter:** how quickly exposure accumulates (fills) and dissipates (drains).

The exposure meter's specific meaning and mechanics, as well as Constitution's exact influence on its fill and drain rates, remain to be defined.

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

## Individual assignment and validation

Each CharacterProfile stores its own innate trait values. Callers can supply different dictionaries when creating individuals; only supplied traits are changed. The world exposes an optional per-meeple profile array, indexed by spawn order, so individual values can be entered without code changes. No random trait generation, correlation, or population distribution is assumed.

Validation enforces the approved integer range for the four general physical traits and the m/s reference range for Speed. Other traits remain numeric until their own scales are defined.

## Innate drives and motivational preference

Innate drives are stored separately from the approved innate trait dictionary. They represent broad motivational tendencies, not physical or cognitive ability, and are generated independently for each Meeple at creation. The nine drives are curiosity, exploration, acquisition, comfort, security, social connection, creativity, mastery, and community. Each uses a continuous 0–100 scale with a triangular population distribution centered near 50; no fixed archetypes or hard correlations are imposed.

Personality traits remain the existing temperament traits. The first motivation evaluator uses a documented weighted mapping from relevant temperament traits to each drive. This changes the preference score by at most +/-25% and cannot erase or create a drive. Missing temperament values use a neutral midpoint of 50. The score is an opportunity-preference input, not an action priority or capability score; critical and routine need tiers remain authoritative.

World setup can optionally provide per-Meeple drive overrides by spawn order, independently of the existing innate trait overrides. Generated drive values are stored on CharacterProfile so they persist with the individual's profile.

## Acquired interests and experience

Acquired interests are persistent activity preferences stored on each CharacterProfile, separate from innate drives, temperament, developed abilities, and current needs. They describe what activities an individual is drawn toward, not how proficient they are.

CharacterExperience records may supply explicit `interest_tags`. When those are absent, the existing open-ended `context_tags` are used as a backward-compatible source. Common synonyms normalize into shared categories (for example, forage/foraging becomes gathering and build/building becomes construction). Unknown non-empty tags remain valid categories, so the interest system does not require a closed activity catalog.

A first recorded experience establishes a small interest. Successful experiences strengthen it more, partial and inconclusive experiences provide smaller growth, and failure can reduce it. Persistence and patience temper the discouraging effect of failure. Repeated experience is accumulated in each interest's supporting counts and timestamps. Interests gradually fade after a seven-day period without related experience; the profile exposes a time-based decay method for periodic motivation updates.

Each interest stores its strength, experience count, outcome counts, first and most recent experience times, most recent outcome, and source tags. Interest strength is a 0–100 preference value and must not be treated as skill, knowledge, or action competence. The experience record remains the source of what happened; the acquired interest is the resulting preference summary.

## Dynamic goals and long-term objectives

Long-term goals are stored separately from innate drives, acquired interests, and developed abilities. The goal-development layer evaluates known opportunities against relevant drive strength, acquired-interest strength, and expected opportunity value. It records the motivation source, target, requirements, expected benefit, progress, persistence, lifecycle state, and optional hierarchical stages.

Goal refresh is designed for periodic or event-triggered calls, not per-frame evaluation. It limits the number of active goals, suspends goals when their opportunity has been absent for an extended period, and does not regenerate completed or deliberately abandoned goals for the same target. Goal progress can be advanced or a goal deliberately abandoned through the CharacterProfile API.

The decision controller periodically refreshes goals from currently visible world objects that explicitly expose `goal_category` (or `interest_category`) metadata. Optional `goal_value`, `goal_type`, `goal_requirements`, and `goal_persistence` metadata describe the opportunity. Active goals whose targets are currently visible can become low-priority movement objectives; critical and routine needs always outrank them. Reaching the opportunity advances goal progress. The existing decision controller and action systems remain responsible for need precedence and immediate execution. Hierarchical stage definitions describe dependencies (for example, gathering and transporting materials before construction); automatic multi-stage project execution remains a subsequent integration step.

## Separate data layers

- **Innate traits:** relatively stable baseline characteristics assigned to an individual.
- **Developed characteristics:** skills, knowledge, and learned habits accumulated through experience.
- **Current state and health conditions:** changing needs, conditions, emotions, and injuries.

These layers must remain distinct in storage and behavior calculations.

## Correlations and generation

Traits may be statistically correlated, but correlations must remain tendencies rather than hard constraints. Unusual combinations must remain possible. No correlation strengths, latent factors, or population distributions have been selected.

The current TraitGenerator validates supplied trait data. It does not randomly generate individuals or assume correlations.

## Implementation boundary

Trait definitions establish intended influences, not numerical formulas. Strength currently feeds the prototype's force-based breaking and carrying behavior, with its new 0–100 rating converted to the existing force units. Speed directly establishes the current movement ceiling. Endurance, Agility, and Constitution still require their related fatigue, movement, illness, injury, and exposure systems before their full effects can be implemented accurately.

Combat damage, damage resistance, fatigue mechanics, and exposure-meter mechanics remain undefined. Strength must remain a contributing factor rather than the only determinant of damage resistance.


#### Fatigue and sleep

Fatigue accumulates through a sigmoid rate curve, with its steepest rise between 60 and 85. After 16 waking hours, sleep deprivation raises the minimum possible fatigue by 3 points for every additional waking hour. The floor persists through ordinary rest and clears only after the individual completes their randomized 6–8-hour sleep requirement. Meeples autonomously seek sleep after 16 waking hours and collapse into sleep in place if fatigue reaches 100.
