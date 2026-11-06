# Puppy Companion RPG — Encounter Gameplay Specification v1

> Source of truth from the design team (received 2026-11-05). Extends
> `01-technical-handoff.md`. Do not edit; record deviations in `docs/decision-log.md`.

## Status

**Confirmed gameplay direction:** Pokémon-style grid-based exploration combined with interactive dog greetings involving movement, dialogue, observation, and contextual decisions.

Implement the reusable encounter mechanics and one complete introductory encounter. Do not build the other encounters yet.

## 1. Core Design Principle

Dog-owner encounters are interactive social situations, not multiple-choice quizzes.

The player must be able to:

- Approach or avoid an NPC.
- Talk to the owner.
- Ask optional questions.
- Observe both dogs.
- Decide whether to attempt a greeting.
- Control distance through grid movement.
- Respond to changes in dog behavior.
- End an interaction at any time.
- Experience consequences that affect puppy state.

Do not require every encounter to end with the dogs physically interacting. Peaceful observation and appropriate disengagement are legitimate outcomes.

## 2. Encounter Location and Camera

Encounters take place directly in the existing 2D neighborhood overworld, using the same tile-based movement system as normal exploration.

When an encounter begins:

- Keep the player, puppy, owner, and other dog visible.
- Optionally zoom the camera slightly to improve readability.
- Pause movement during active dialogue panels.
- Return to normal movement once dialogue ends.
- Keep the encounter within a small bounded area around the NPC.
- Avoid separate combat-style or minigame scenes.

Temporary sprites and animations are fine.

## 3. Controls

- WASD / Arrow keys: Grid movement.
- E: Interact with NPCs or objects.
- Q: Observe the current situation.
- Space: Open contextual actions during an active greeting.
- Number keys or arrow keys + Enter: Choose dialogue options.
- Esc: Close a menu or access pause.

Controls remain consistent across encounters.

## 4. Encounter State Machine

Explicit state machine:

- **AVAILABLE** — NPC present in the overworld. Introductory speech bubble can appear when the player comes nearby. Player may approach or leave.
- **CONVERSATION** — Player interacts with the NPC. Movement pauses. Dialogue provides information and choices. Player may ask optional questions, inspect the dogs, accept a greeting, or decline.
- **GREETING** — Player agreed to attempt a greeting. Movement resumes within the encounter area. Puppy follows the player while maintaining leash constraints. NPC and their dog use scripted, state-dependent behavior. Distance and event conditions trigger new observations.
- **CONTEXT_DECISION** — A meaningful behavioral change occurs or the player opens the action menu. Movement pauses. Available actions depend on current encounter state (e.g. continue slowly, step back, ask the other owner to hold their dog, end the greeting).
- **RESOLUTION** — Greeting or conversation ends. Apply consequences once. Short reaction animation and dialogue. Record the encounter result.
- **COMPLETE** — Normal exploration resumes. NPC may remain available for a brief follow-up conversation, but the main encounter cannot be repeatedly farmed for stat gains.

## 5. Distance-Based Greeting Mechanics

Three zones based primarily on the distance between the two dogs:

- **Observation zone** — ~5+ tiles apart. Dogs can look toward one another. Player can observe without initiating close contact.
- **Approach zone** — ~3–4 tiles. Dogs may display interest, excitement, uncertainty, or avoidance. Relevant behavior animations and observation descriptions become available.
- **Close zone** — ~1–2 tiles. A greeting may occur if both dogs are comfortable. Warning signs or discomfort trigger scripted events.

Distances are initial tuning suggestions; calibrate against sprite sizes, leash representation, and map layout.

Player movement changes distance, but the player does not directly control either dog's emotional state.

Prevent accidental close interactions caused by collision or following behavior.

## 6. Contextual Actions

Context menu during greetings, reusable actions:

- **Continue** — resume the current approach when appropriate.
- **Step Back** — increase separation while the puppy follows.
- **Ask Owner** — context-dependent request, e.g. asking the other owner to pause.
- **End Interaction** — politely conclude and return to exploration.

Don't display inappropriate actions in every situation. At important scripted checkpoints, pause movement and present relevant options automatically. Avoid interrupting every step. Never force the player to continue an uncomfortable greeting.

## 7. Observation System

Q gives concise contextual observations about visible behavior: puppy posture/movement, other dog's posture/movement, leash tension, barking/vocalization, avoidance or retreat attempts, whether dogs appear relaxed, excited, or overwhelmed.

No hidden numerical aggression ratings or definitive safety labels. No single cue guarantees an outcome. Observations must be consistent with animations. Observation does not consume Energy or arbitrarily increase Stress.

## 8. First NPC: Emma and Cooper

**Emma:** Friendly and talkative, somewhat overconfident about Cooper's friendliness. Cooperative when the player communicates concerns.

**Cooper:** Enthusiastic, generally sociable dog who sometimes approaches other dogs too quickly.

### Introductory interaction

Emma notices the player and puppy:
> Emma: "Aww, is that your puppy? He's adorable!"

If the player interacts:
> Emma: "This is Cooper. He loves meeting other dogs. Do you want them to say hi?"

### Optional dialogue

Ask about Cooper's experience with puppies:
> Emma: "He plays with my sister's dog all the time. Though he can be a bit much for smaller dogs."

Ask about Cooper's excitement:
> Emma: "He's just really excited! Sometimes I have to remind him to slow down."

The player can also observe Cooper and their puppy before deciding.

### Initial decisions

- Decline politely — ends the interaction respectfully.
- Suggest observing from a distance — can result in a calm, positive experience without direct contact.
- Agree to a gradual greeting — begins the interactive greeting.

## 9. Greeting Script

1. **Initial approach** — Dogs begin several tiles apart. Player can move closer or backward. Puppy movement/idle animations vary slightly by temperament.
2. **Cooper becomes excited** — On reaching the approach zone, Cooper moves forward with increased excitement. Puppy reacts based on current Stress, Confidence, and temperament. A contextual observation can reveal the puppy is hesitating.
3. **Decision point** — Continue approaching / Step back / Ask Emma to hold Cooper / End the greeting. Creating distance → Emma cooperates, puppy can settle. Continuing too quickly → puppy becomes increasingly uncomfortable.
4. **Possible recovery** — A player who rushed can still intervene: stepping back, asking Emma to pause, or ending reduces further Stress. If the dogs become comfortable, a short controlled greeting can occur. If the puppy stays uncomfortable, encourage a respectful conclusion without forcing contact.
5. **Resolution** — Brief puppy reaction, contextual closing dialogue, return to overworld.

## 10. Outcome Categories

- **POSITIVE_GREETING** — dogs comfortably complete a brief introduction. Potential: +Confidence, +Social Comfort.
- **CALM_OBSERVATION** — puppy observes another dog without close contact and stays comfortable. Potential: small +Confidence or −Stress.
- **SUCCESSFUL_INTERVENTION** — puppy becomes uncomfortable; player recognizes it and intervenes. Potential: +Bond, Stress recovery.
- **OVERWHELMED** — player continues despite escalating discomfort. Potential: +Stress, −Confidence or −Social Comfort.

No serious injuries in the introductory encounter; Emma intervenes before it escalates unsafely. Declined greetings are not failures.

## 11. Puppy State Integration

Read the centralized puppy state: temperament, Bond, Confidence, Social Comfort, Energy, Stress, Health. Use to vary reactions and consequences. E.g. a cautious puppy may hesitate earlier; a playful puppy may approach enthusiastically and need help settling.

Temperament is not a direct success/failure modifier. Thresholds and stat changes are provisional — keep balancing parameters separate from dialogue and state-machine logic. Prefer deterministic, testable outcomes over randomness.

## 12. Required UI

NPC intro speech bubbles; dialogue panels with speaker names; optional questions; contextual action menu; short observation messages; brief behavioral prompts; puppy reaction animations or placeholders; minimal encounter-ending feedback. No intrusive score screens. Puppy behavior communicates consequences more prominently than numbers.

## 13. Recommended Data Structure

Data-driven encounter definitions supporting: encounter ID; NPC and dog IDs; dialogue nodes; optional questions and response conditions; initial positions; distance-triggered events; observation descriptions; contextual actions; puppy state conditions; consequence definitions; outcome flags; completion state.

Separate encounter content from reusable interaction logic. Don't hardcode Emma and Cooper in the controller.

## 14. Required Prototype

Playable Emma & Cooper encounter with:

1. NPC and dog placed on the neighborhood map.
2. Proximity-based introductory speech.
3. Optional conversation.
4. Observation using Q.
5. Choice to decline, observe, or attempt greeting.
6. Grid movement during greeting.
7. Distance-based event trigger.
8. At least one contextual decision checkpoint.
9. Ability to retreat or end the greeting.
10. Distinct outcome branches.
11. Puppy state updates.
12. Return to ordinary exploration.

All major branches testable without replaying the whole game — debug shortcuts or a test scene.

## 15. Boundaries

No LLM dialogue. No combat, aggression meters, timed reaction challenges, or complicated physics. No complex medical systems. Don't assume success requires direct play. Preserve room for later NPCs with different personalities, communication styles, and dog behaviors.

**Priority: a complete, enjoyable, reusable encounter loop over elaborate visuals or complex AI.**
