# Puppy Companion RPG — Neighborhood AI, NPC Memory & Routine System

> Source of truth from the design team (received 2026-11-05). Design Update v2. Extends
> `01-technical-handoff.md` and `02-encounter-spec-v1.md`. Do not edit; record deviations
> in `docs/decision-log.md`.

**Design Update v2 — Approved Gameplay Direction**

This specification extends the previous project handoff and interactive greeting specification.

We have finalized the neighborhood direction: **small NPC routines, persistent individual memories, and personality-driven interactions**.

Implement these as reusable systems that integrate with the existing exploration, dialogue, puppy state, and encounter mechanics.

## 1. Core Objective

Create a small, believable neighborhood where characters:

- Move between predefined locations.
- Perform simple ambient activities.
- Notice and react to the player and puppy.
- Remember previous interactions.
- Behave consistently with individual personalities.
- Change dialogue based on remembered events.
- Resume their activities after conversations.
- Occasionally initiate friendly interactions.

The system should make the neighborhood feel alive without requiring complex autonomous-agent AI, full daily schedules, or LLM-generated dialogue.

## 2. NPC Categories

Support three categories.

### Dog-owner NPCs

Three initial characters:

**Emma and Cooper**

- Friendly, outgoing, patient.
- Emma can be overconfident about Cooper's sociability.
- Cooper is enthusiastic and sometimes approaches too quickly.
- Emma generally responds cooperatively when asked for space.
- Example routine: park bench → short park walk → sidewalk.

**Daniel and Bruno**

- Confident, somewhat assertive.
- More likely to question cautious decisions.
- Can be defensive but is not automatically malicious or dishonest.
- Example routine: sidewalk patrol → park entrance → neighborhood loop.

**Maya and Luna**

- Reserved, observant, and careful.
- Respects boundaries and appreciates patience.
- Luna may prefer keeping her distance.
- Example routine: quiet grassy area → bench → walking path.

These profiles are initial design guidance. Their complete encounters are still being developed.

### Interactive pedestrians

Initially support two:

**Mrs. Wilson**

- Friendly neighbor without a dog.
- May ask permission to pet the player's puppy.
- Can remember the puppy's name and earlier reactions.
- Routine: watering plants → sitting on porch → short walk.

**Alex**

- Distracted pedestrian who sometimes walks while looking at his phone.
- May accidentally startle the puppy.
- Responds to the player's reaction.
- Routine: sidewalk walk → short pause → return route.

These NPCs should use the same fundamental dialogue, memory, and interaction architecture as dog owners.

### Background residents

Include approximately four to six lightweight residents who:

- Follow short walking routes.
- Sit, stand, or perform simple ambient actions.
- Occasionally display brief speech bubbles.
- Avoid blocking important routes.

If a resident is interactable, give them an individual stable NPC ID and persistent interaction memory, even if their dialogue is simple.

Do not create full dialogue trees for every background character.

## 3. NPC Personality Model

Each NPC should have a persistent personality profile.

Suggested internal traits:

- Warmth
- Patience
- Assertiveness
- Attentiveness

Traits influence behavior and dialogue selection.

For example, a patient NPC may readily accommodate a request for space. A more assertive NPC may challenge the request verbally before accepting it.

Personality should influence **how** someone responds, not make them automatically trustworthy or dangerous.

These are internal gameplay variables. Do not display numerical personality ratings to players.

For the MVP, prefer authored personality profiles and conditional behavior rules over complex probabilistic systems.

## 4. NPC Memory System

Every interactable NPC must have persistent, individual memory.

Store meaningful events rather than complete conversation transcripts.

Suggested memory information:

- NPC ID
- Whether the NPC has met the player
- Player and puppy names learned
- Number of interactions
- Most recent interaction outcome
- Important event tags
- Relationship or familiarity state
- Relevant puppy reaction history
- Completed interaction flags

Example event tags:

- `met_player`
- `learned_puppy_name`
- `greeting_declined_politely`
- `requested_more_space`
- `successful_dog_greeting`
- `puppy_became_overwhelmed`
- `owner_intervened`
- `puppy_enjoyed_petting`
- `puppy_avoided_petting`
- `pedestrian_startled_puppy`

Keep event tags extensible and avoid exposing raw flags throughout unrelated game code.

NPCs should remember how interactions ended, not merely whether an encounter occurred.

Do not reward repeated identical conversations with unlimited stat gains.

## 5. Relationship and Familiarity

Support a simple per-NPC relationship state.

Suggested categories:

- Stranger
- Acquaintance
- Familiar
- Friendly

A separate optional familiarity record can track how the puppy reacts to particular humans or dogs.

Relationships and puppy familiarity are different concepts.

For example, the player might have a friendly relationship with Emma while the puppy remains uncomfortable around Cooper.

Polite boundary-setting should not automatically damage relationships.

Personality affects social reactions, but the game should never punish the player merely for declining an unsafe interaction.

Exact relationship progression formulas remain provisional.

## 6. NPC Routine System

Implement a lightweight routine state machine.

Suggested states:

- `IDLE`
- `MOVING_TO_WAYPOINT`
- `AMBIENT_ACTIVITY`
- `NOTICING_PLAYER`
- `INTERACTING`
- `RETURNING_TO_ROUTINE`
- `COOLDOWN`

Each important NPC has a small collection of predefined waypoints and ambient activities.

Examples:

- Walk between two locations.
- Sit on a bench.
- Stand and observe surroundings.
- Walk alongside their dog.
- Water plants.
- Pause at a park entrance.

Routines can change in response to world events, completed encounters, and player exploration.

Do not build a full simulated daily calendar.

Prefer event-driven changes over continuous time-based schedules.

When changing locations, use visible movement where practical. Off-screen repositioning may be used when appropriate, but NPCs must not visibly teleport in front of the player.

Use the existing grid movement and collision system.

Handle blocked paths gracefully. NPCs should pause or retry rather than becoming stuck permanently or pushing the player.

## 7. How Routines and Conversations Interact

When the player approaches an NPC:

1. Determine whether the NPC notices the player.
2. Based on personality and context, optionally show a short speech bubble or greeting.
3. Let the player initiate conversation using the normal interaction key.
4. Pause the relevant NPC's routine during dialogue.
5. Pause their associated dog as appropriate.
6. Load dialogue based on personality, memory, and current world state.
7. Process the interaction.
8. Record meaningful events and update state.
9. Finish the encounter.
10. Resume or modify the NPC routine.

NPCs may initiate attention through speech bubbles, gestures, or brief greetings, but should not repeatedly force full conversations.

Use cooldowns to prevent excessive interruptions.

The player must remain free to ignore or decline nonessential encounters.

## 8. Memory-Aware Dialogue

Extend the existing dialogue system to support conditions based on NPC memory.

Example — Emma:

**First meeting:**

"Oh, is that your puppy? He's adorable! What's his name?"

**After a polite declined greeting:**

"Hey, it's you two again! Don't worry, I'll keep Cooper over here."

**After a positive greeting:**

"There's our little friend! Cooper, look who's here!"

**After a stressful encounter:**

"Hey! Sorry Cooper got so worked up earlier. We're giving other dogs a bit more room now."

The same NPC should behave consistently with previous interactions.

Implement dialogue conditions and event effects as data wherever possible.

Avoid duplicating entire dialogue systems for different NPCs.

Define a deterministic priority order for selecting dialogue variants, with sensible fallback dialogue when no special condition applies.

## 9. Non-Dog-Owner Interactions

Pedestrians should provide variety beyond dog greetings.

### Example: Mrs. Wilson

Mrs. Wilson notices the puppy.

"Oh, aren't you precious! May I pet your puppy?"

Possible actions:

- Allow her to approach slowly.
- Ask her to wait while the puppy decides whether to approach.
- Politely decline.

The puppy responds according to temperament and current emotional state.

A comfortable interaction may improve Bond or Confidence slightly.

If the puppy remains uncomfortable, respecting that boundary is a valid outcome.

Mrs. Wilson remembers whether the puppy enjoyed the interaction.

### Example: Alex

Alex walks along the sidewalk, distracted by his phone.

He approaches too closely and accidentally startles the puppy.

The player can respond calmly or express frustration.

Alex reacts according to his personality and remembers the event.

Not all pedestrian encounters need to modify puppy stats.

Avoid making every NPC interaction into a moral test.

## 10. Puppy Recognition and Reactions

Integrate the NPC system with the existing puppy state system.

When encountering a familiar person or dog, puppy reactions may depend on:

- Initial temperament
- Current Stress
- Confidence
- Previous interaction outcomes
- Familiarity with that individual

For example, the puppy may approach a familiar friendly pedestrian more readily than a stranger.

If the puppy previously had an uncomfortable interaction with another dog, it may hesitate when seeing that dog again.

Use simple animations, positioning, and contextual text to communicate these reactions.

Avoid building advanced machine learning or autonomous pet simulation.

## 11. Suggested Architecture

Adapt the following to the selected game engine and existing project structure.

**NPC Definition / Profile**

Stores static character information, personality, NPC category, and routine definitions.

**NPC Controller**

Handles movement, waypoint navigation, ambient actions, and interaction transitions.

**NPC Memory Manager**

Stores interaction events, individual familiarity, and relationship history.

**World State Manager**

Tracks first-day progression, encounter completion, and relevant world events.

**Dialogue Manager**

Selects dialogue based on current context, personality, and memory.

**Interaction Manager**

Coordinates conversations, observation, puppy reactions, and contextual decisions.

**Save Manager**

Persists NPC memories, routine progress, puppy stats, and encounter flags.

For Godot 4, prefer small components, Resources, signals, and scene-based composition where appropriate.

Do not introduce a heavyweight agent framework.

Keep the systems modular without overengineering.

## 12. First-Day World Progression

Use lightweight event-driven progression.

Example world phases:

- `FIRST_EXIT` — the puppy and player have just left home.
- `EXPLORING` — dog owners and pedestrians carry out their initial routines.
- `LATER_WALK` — some NPC routines change after relevant encounters or exploration milestones.
- `RETURN_HOME` — the player chooses to finish the walk.

These phases are organizational, not rigid timers.

Players should be able to avoid or skip encounters.

Do not force the player to complete every NPC interaction before returning home unless explicitly specified later.

### Emma repeat-interaction example

1. Emma begins near the park bench.
2. Player talks to Emma and completes or declines the encounter.
3. The event and outcome are saved.
4. After the player explores elsewhere, Emma changes to a short walking routine.
5. The player encounters Emma again.
6. Emma remembers the earlier interaction and uses an appropriate greeting.
7. The player may have a short follow-up conversation.
8. The primary encounter cannot be repeatedly replayed for rewards.

This scenario should be used to validate the routine and memory systems together.

## 13. MVP Implementation Order

### Milestone 1 — NPC Routines

- One NPC with a short waypoint route.
- Idle and walking states.
- Collision handling.
- Pause/resume when approached.

### Milestone 2 — Persistent NPC Memory

- Stable NPC identifiers.
- Event recording.
- Save/load integration.
- Conditional repeat dialogue.

### Milestone 3 — Emma Integration

- Emma and Cooper move together.
- First conversation and greeting use the existing encounter system.
- Outcome is recorded.
- Emma resumes or changes routine.
- A second interaction references the first.

### Milestone 4 — Pedestrian Interaction

Implement Mrs. Wilson with the shared interaction and memory systems.

Add Alex afterward if time permits.

### Milestone 5 — Neighborhood Population

Add lightweight background pedestrians and routines.

Populate the world without obstructing the player's exploration.

## 14. Acceptance Criteria

The first version should demonstrate:

- NPCs moving independently through the map.
- NPCs performing idle and ambient activities.
- NPC movement stopping appropriately during interactions.
- Player-initiated conversations.
- Occasional nonblocking NPC-initiated greetings.
- Dialogue changing based on NPC memory.
- NPC personalities causing different responses.
- Memories persisting across scene transitions and saves.
- A repeated Emma encounter acknowledging earlier choices.
- At least one interaction with a pedestrian who has no dog.
- No repeated stat farming from completed encounters.
- No visibly broken leash following, overlapping characters, or NPCs blocking critical paths.

Provide a repeatable testing method for first meetings, repeat meetings, different remembered outcomes, and save/load behavior.

## 15. Scope Boundaries

Do not implement:

- LLM-generated NPC dialogue.
- Complex long-term NPC planning.
- Full day/night simulation.
- Procedural character personalities.
- Advanced social network simulation.
- NPC-to-NPC relationship systems.
- Fully autonomous animal AI.
- Dynamic quest generation.

These may be considered later.

**Primary objective:** A small neighborhood where NPCs move naturally, remember the player, and respond consistently with their individual personalities.

## 16. Instructions for Continuing Development

Review the current project and earlier handoff specifications first.

Preserve working systems and integrate these requirements incrementally.

Document assumptions and unresolved gameplay decisions.

Begin with Emma's routine, persistent memory, and repeat interaction as the vertical slice.

Do not prioritize adding many NPCs before demonstrating that one NPC can move, interact, remember, and behave differently on a second meeting.

Report completed work, tests performed, remaining placeholders, and any gameplay decisions that require clarification.
