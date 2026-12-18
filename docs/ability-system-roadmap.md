# Society Sim — Emergent Abilities Roadmap

## Design principles

- No predefined occupations, career paths, or fixed catalog of occupation skills.
- Villagers may attempt unfamiliar tasks; task feasibility is evaluated rather than gated by skill unlocks.
- Innate traits influence learning and performance but do not individually determine what a villager can attempt.
- Developed abilities emerge through practice, observation, experimentation, and experience.
- Successful and unsuccessful attempts can both produce learning.
- Individuals develop at different rates; abilities may deteriorate through disuse.
- Learning may transfer between related activities, and villagers may share knowledge and techniques.
- Knowledge (what an individual understands) remains distinct from practical ability (what they can do).
- Complex activities such as hunting and farming are combinations of relevant traits, abilities, knowledge, tools, and circumstances—not standalone skills.
- Different methods may achieve the same goal.

## Character capability layers

1. **Innate traits:** Stable individual characteristics, including the approved physical, cognitive, and temperament traits.
2. **Developed abilities:** Open-ended capabilities acquired over an individual's life. Records are created dynamically; there is no required master ability catalog.
3. **Knowledge:** Information and understanding acquired through experience, observation, or other individuals.
4. **Experience:** Contextual records of what the individual attempted, the circumstances, and what happened.
5. **Task performance:** The result of combining the above with current condition, available tools and materials, environment, and task demands.

## Implementation stages

### Stage 1 — Data foundation

**Scope**
- Add a resource representing one dynamically acquired ability.
- Add a resource representing one contextual experience.
- Extend the character profile to store acquired abilities and experience records.
- Keep knowledge separate from practical abilities.
- Document the system boundaries.

**Acceptance criteria**
- A character can store zero or many acquired abilities.
- An ability can be recorded without registering it in a global catalog.
- An ability can reference supporting experience records and related abilities.
- An experience can describe an unfamiliar activity without requiring a predefined activity or occupation ID.
- No learning formulas, numeric proficiency scale, skill gates, or automatic progression are introduced.

### Stage 2 — Experience tracking

**Scope**
- Record attempts and their context consistently.
- Capture actions, outcomes, tools, materials, participants, and observations.
- Associate relevant experience with abilities and knowledge where justified.

**Acceptance criteria**
- Successful, partial, failed, and inconclusive attempts can be represented.
- Experience is recorded independently of whether an ability already exists.
- Records preserve enough context for later learning systems without assuming that every attempt teaches something.

### Stage 3 — Ability development

**Scope**
- Develop capabilities from accumulated experience, practice, observation, and experimentation.
- Let innate traits influence learning and performance without hard gates.
- Support individual differences, learning transfer, and deterioration through disuse.

**Acceptance criteria**
- No predefined occupation or complete ability catalog is required.
- Development is gradual and individual.
- Both successful and unsuccessful experiences can contribute, depending on what was learned.
- Exact formulas and rates are designed and tested before being selected.

### Stage 4 — Task evaluation and experimentation

**Scope**
- Evaluate unfamiliar tasks from their requirements and the individual's traits, abilities, knowledge, condition, tools, materials, and environment.
- Support multiple approaches to the same goal.
- Allow experimentation with unfamiliar combinations and techniques.

**Acceptance criteria**
- No ability-unlock check prevents an attempt.
- The evaluator can represent uncertainty, partial success, and failure.
- Task definitions describe goals and requirements without prescribing one universal method.

### Stage 5 — Knowledge transfer

**Scope**
- Support learning through observation, demonstration, explanation, and shared experience.
- Distinguish receiving information from acquiring the practical ability to perform an action.

**Acceptance criteria**
- Shared knowledge does not instantly grant practical mastery.
- The learner's traits, prior knowledge, practice, and circumstances influence what is acquired.
- Social interaction can result in no learning, partial learning, or useful learning.

### Stage 6 — Autonomous villager use

**Scope**
- Let villagers identify needs and opportunities, generate possible tasks, evaluate approaches, and choose actions.
- Use acquired abilities and knowledge as influences, not rigid role assignments.
- Allow specialization and new activities to emerge from individual and social histories.

**Acceptance criteria**
- Villagers are not assigned fixed occupations.
- They can attempt unfamiliar tasks when circumstances and motivations support doing so.
- Different individuals can choose different approaches to similar problems.
- Observed specialization emerges from behavior rather than predefined roles.

## Explicitly out of scope until later stages

- Fixed occupation or career systems.
- A mandatory master list of abilities.
- A universal numeric proficiency scale.
- Specific learning rates, decay rates, or success formulas before testing.
- Automatic invention of a capability merely because an action was attempted.
- Treating hunting, farming, construction, or crafting as single unlockable skills.
