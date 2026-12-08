# Game Design — confirmed gameplay requirements

_Last updated: 2026-12-08 (spec 11 polish pass, §17) · Sources: specs 01, 02, 03, 04 (owner decisions 2026-11-09), 05 (art direction), 06 and 07 (owner decisions, first outing, 2026-11-16), 08 (puppy temperament and stats, 2026-12-03), 09 (leash attachment, 2026-12-07), 10 (house framing accepted, 2026-12-07)_

**Current build:** the puppy's first outing (§15, spec 06). The implementation plan is
[`mvp-plan.md`](mvp-plan.md).

This file summarizes **confirmed** gameplay from the design team. The full specs in
[`docs/specs/`](specs/) are the source of truth. If this file and a spec disagree, the spec
wins. Each section cites its source (`01 §2C` = `specs/01-technical-handoff.md`, section 2C).

**How this file changes:** only when the design team confirms new gameplay, either as a new
spec in `docs/specs/` or as an explicit instruction from the project owner. Development never
changes a confirmed decision here. Deviations go in [`DECISIONS.md`](DECISIONS.md), and
unresolved points go in [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md).

---

## 1. Overview (01 §1)

- **Working title:** Puppy Companion RPG (temporary).
- **Genre:** 2D top-down, grid-based companion RPG: exploration, pet care, dialogue,
  situational decisions. Overworld feel inspired by classic 2D Pokémon (FireRed/LeafGreen).
- **Premise:** The player has just adopted a puppy. They arrive home, bond with and care for
  it, then explore the neighborhood. On walks they meet dog owners and decide whether and
  how their puppy should interact with other dogs.
- **Goal of play:** raise a healthy, confident puppy through thoughtful decisions, not by
  maximizing social encounters. Cozy, charming, accessible, with meaningful consequences.
- **MVP target:** ~~one complete first day, about 15–20 minutes~~ **amended by 06 §1:** the
  puppy's first outing, about ten minutes, ending after the homecoming and reflection.

## 2. Player customization (01 §2A)

- Four base characters: male light skin, male darker skin, female light skin, female darker skin.
- Player naming and basic appearance customization (e.g. clothing colors).
- Consistent pixel-art style. The system must allow more customization later.

## 3. Puppy selection (01 §2B)

- Three breeds (suggested: Retriever, Corgi, Beagle), two fur colors each, custom name.
- Breed and fur color are **cosmetic only**. They never determine behavior, intelligence,
  safety, or personality.
- Data-driven, so more breeds and colors can be added without logic changes.

## 4. Puppy personality and state (01 §2C, §5)

- Hybrid system: **initial temperament + evolving behavior**.
- Temperaments: **Curious** (investigates unfamiliar things), **Cautious** (prefers observing
  and staying near the owner), **Playful** (easily excited by toys and activity). Assigned
  independently of breed/appearance, and never a direct success/failure modifier (01 §2C, 02 §11).
- Long-term stats: **Bond** (with player), **Confidence** (unfamiliar situations), **Social
  Comfort** (around other dogs).
- Temporary states: **Energy**, **Stress**, **Health** (healthy/injured only, for now).
- One centralized puppy state model. Starting values, formulas, and progression rates are
  **not finalized**. Exact stat balancing stays provisional (owner-confirmed, 04 §5).
- Behavior states (lightweight FSM, not complex AI): Following, Idle, Investigating,
  Observing, Playing, Resting, Seeking safety. The foundation needs only Follow + Idle and
  one or two simple context reactions. The rest come incrementally.
- Player decisions must eventually affect future puppy behavior. No complex learning.
- Personality should show through behavior, not only meters (01 §7F).
- **Temperament and stats in play (08):** raw stats and temperament controls are **debug-only**. The
  temperament is assigned **randomly, once per puppy, independent of breed**, and the player discovers it
  through behavior (never a label). The puppy starts from **balanced stats that evolve through play**; exact
  values stay provisional (08 §1–4).

## 5. World (01 §2D)

- **Home interior:** warmer and more detailed than outdoors. One main room initially, with
  furniture, interactive objects, food bowl, toy basket, bed, front door, and small animations.
- **Neighborhood:** Pokémon-style grid/tile movement. Sidewalks, roads, houses, trees, park,
  NPCs. Puppy follows the player. Collision and NPC interaction zones. A hand-designed map,
  not procedural.
- Modular map/scene architecture so environments can be added later.

## 6. MVP systems (01 §2E)

Player movement and collision · puppy following · puppy idle/behavior states · interactable
objects · scene transitions · NPC dialogue · branching conversations · puppy stat management ·
simple feeding and play · persistent state across the first day's playthrough.

**Later, not now:** multi-day progression, complex hunger/hygiene, potty training,
procedural neighborhoods, more elaborate pet-care simulation. (01 §2E listed NPC
relationship progression as "later". Spec 03 §5 now asks for a simple per-NPC relationship
state, with formulas still provisional.)

## 7. Opening sequence (01 §3)

1. Main menu: New Game, Continue (when supported), Settings, Quit.
2. Character creation: appearance + name.
3. Puppy selection: breed, fur color, name.
4. Arrival at home: short intro, then movement control quickly.
5. First puppy interaction: kneel and offer a hand / call the puppy over / give it space.
   Temperament gives slightly different reactions.
6. Home exploration: food bowl, toy basket, bed, other objects. **Feeding is required.** Play,
   rest and every other home activity are optional (04 §4).
7. Prepare for walk: leash near the front door, then transition outdoors.
   **Day 1 soft story gating (04 §3):** feeding the puppy and collecting the leash are both
   required before leaving home. If either is missing, the front door gives a natural hint
   instead of opening.
8. Neighborhood exploration: walk, puppy follows, NPCs approachable. Three dog-owner
   encounters will form the main decision gameplay. **December build (06 §1):** Emma & Cooper
   is the one main encounter, with a brief neighbor interaction, environmental discoveries and
   puppy reactions along a readable route with a simple purpose (such as visiting the park).
9. Return home: the day ends with the puppy reacting to the day's experiences. **06 §1, §2.6:**
   the player chooses when to finish (with a confirmation). The puppy's home behavior reflects
   its current needs first, with the walk's history informing the wording. A quiet day is a
   valid outcome. A concise reflection follows (§15), and this build ends there.

Specific encounters and endings are designed separately.

## 8. Controls (02 §3)

WASD / arrows: grid movement · **E** interact · **Q** observe · **Space** contextual actions
during a greeting · number keys or arrows + Enter: choose options · **Esc** close menu / pause.
Consistent across encounters.

## 9. Interaction and dialogue (01 §4)

- An extensible interaction framework, not hardcoded encounters. It must eventually support:
  approaching NPCs, NPC-initiated interactions, dialogue boxes, multiple options, optional
  questions before committing, observing dogs and clues, conditions on puppy state,
  consequences on puppy stats, NPC memory and encounter flags, return to exploration.
- **Handcrafted, branching, personality-driven dialogue for the MVP. No LLM dialogue**
  (owner-confirmed, 04 §1; it settles 01 §4's open question for the MVP). Data-driven, with no
  LLM or external AI API.
- **Style (04 §2):** natural dialogue with optional questions, contextual observations, and
  support for future NPC memory (spec 03 §8 memory-aware variants plug into the same system).
- Presentation is separate from dialogue logic (future encounter views, portraits).

## 10. Dog-owner encounters (spec 02)

- **Core principle (02 §1):** interactive social situations, not quizzes. The player can
  approach or avoid, talk, ask optional questions, observe both dogs, decide whether to
  greet, control distance by moving, respond to behavior changes, end at any time, and see
  consequences on puppy state. Peaceful observation and disengagement are legitimate outcomes.
- **Location (02 §2):** in the normal overworld, same grid movement. All four characters
  stay visible. Optional slight camera zoom. Movement pauses during dialogue panels. Bounded
  area around the NPC. No separate combat or minigame scenes.
- **State machine (02 §4):** AVAILABLE → CONVERSATION → GREETING → CONTEXT_DECISION →
  RESOLUTION → COMPLETE. Consequences apply once. **The main encounter cannot be farmed for
  stat gains.**
- **Distance zones (02 §5), measured dog-to-dog, initial tuning only:** Observation ~5+
  tiles, Approach ~3–4, Close ~1–2. The player changes distance but never directly controls
  either dog's emotions. Prevent accidental close contact from collision or following.
- **Contextual actions (02 §6):** Continue, Step Back, Ask Owner, End Interaction. Shown only
  when appropriate. Automatic pauses at key checkpoints, not every step. Never force an
  uncomfortable greeting.
- **Observation (02 §7):** Q gives short observations (posture, movement, leash tension,
  vocalization, avoidance, relaxed/excited/overwhelmed). No hidden aggression numbers or
  safety labels. No single cue guarantees an outcome. Must match animations. Costs no Energy
  and adds no Stress.
- **First encounter, Emma & Cooper (02 §8–9):** Emma is friendly, talkative, somewhat
  overconfident about Cooper, and cooperative when concerns are raised. Cooper is
  enthusiastic and sometimes approaches too fast. Authored intro lines, two optional
  questions, then three choices: decline politely / observe from a distance / gradual
  greeting. Greeting script: initial approach → Cooper gets excited in the approach zone →
  decision point → possible recovery → resolution.
- **Outcomes (02 §10):** POSITIVE_GREETING, CALM_OBSERVATION, SUCCESSFUL_INTERVENTION,
  OVERWHELMED. Stat effects listed in the spec are "potential" (provisional). No serious
  injuries in the introductory encounter. **Declined greetings are not failures.**
- **Puppy state (02 §11):** reactions vary with temperament and stats. Thresholds and stat
  changes are provisional and kept separate from logic. Prefer deterministic, testable outcomes.
- **UI (02 §12):** intro speech bubbles, dialogue panels with speaker names, optional
  questions, contextual action menu, short observations, behavior prompts, puppy reaction
  placeholders, minimal ending feedback. No intrusive score screens.
- **Data (02 §13):** data-driven encounter definitions. Emma and Cooper are not hardcoded
  in the controller.
- **Testability (02 §14):** all major branches testable without replaying the whole game.

## 11. Neighborhood NPCs: routines, memory, personality (spec 03)

- **Objective (03 §1):** a small, believable neighborhood. NPCs move between set locations,
  do ambient activities, notice the player and puppy, remember interactions, behave
  consistently, resume routines after conversations, and occasionally initiate friendly
  contact. No complex agent AI, full daily schedules, or LLM dialogue.
- **Cast (03 §2):**
  - Dog owners: **Emma & Cooper** (friendly, patient; Emma overconfident about Cooper),
    **Daniel & Bruno** (confident, somewhat assertive, can be defensive, not malicious),
    **Maya & Luna** (reserved, observant, respects boundaries). These are guidance. Their full
    encounters are still being developed.
  - Pedestrians: **Mrs. Wilson** (no dog, may ask to pet the puppy, remembers its name and
    reactions) and **Alex** (distracted by his phone, may startle the puppy).
  - Background residents: about 4–6, lightweight, short routes, occasional bubbles. Any
    interactable resident gets a stable NPC ID and persistent memory.
- **Personality (03 §3):** internal traits Warmth, Patience, Assertiveness, Attentiveness.
  They affect **how** NPCs respond, never whether they're trustworthy or dangerous. Never shown
  to players as numbers. Authored profiles and conditional rules, not probabilistic systems.
- **Memory (03 §4):** every interactable NPC has persistent individual memory of meaningful
  events (met, learned names, interaction count, last outcome, event tags, relationship,
  puppy reaction history, completed flags), not transcripts. Tags are extensible. NPCs
  remember **how** interactions ended. No unlimited stat gains from repeated conversations.
- **Relationship vs familiarity (03 §5):** per-NPC relationship (Stranger / Acquaintance /
  Familiar / Friendly) is separate from the puppy's familiarity with a person or dog.
  Polite boundary-setting never automatically damages relationships. Formulas are provisional.
- **Routines (03 §6):** lightweight state machine (IDLE, MOVING_TO_WAYPOINT,
  AMBIENT_ACTIVITY, NOTICING_PLAYER, INTERACTING, RETURNING_TO_ROUTINE, COOLDOWN), a few
  waypoints and ambient activities each, event-driven changes, no day calendar. No visible
  teleporting in front of the player. Uses the existing grid movement and collision. Blocked
  NPCs pause or retry, never get stuck or push the player.
- **Conversation flow (03 §7):** notice → optional bubble → player starts the conversation
  with E → NPC routine and dog pause → memory-aware dialogue → record events → resume or
  change routine. NPC-initiated attention is non-blocking, with cooldowns. Nonessential
  encounters can always be ignored or declined.
- **Memory-aware dialogue (03 §8):** conditions and effects as data, one shared dialogue
  system, a deterministic variant priority order with fallback lines.
- **Pedestrians (03 §9):** variety beyond dog greetings. Not every interaction changes stats or
  is a moral test. Respecting the puppy's discomfort is a valid outcome.
- **Puppy recognition (03 §10):** reactions may depend on temperament, Stress, Confidence,
  past outcomes, and familiarity with that individual. Simple animation/positioning/text,
  no ML.
- **World phases (03 §12):** FIRST_EXIT, EXPLORING, LATER_WALK, RETURN_HOME. Organizational,
  not timers. The player can skip encounters and isn't forced to finish them all before
  going home. Emma's repeat interaction is the validation scenario.
- **Build order (03 §13, §16):** (1) one NPC routine, (2) persistent memory + conditional
  repeat dialogue, (3) Emma + Cooper integration, (4) Mrs. Wilson (Alex if time),
  (5) background residents. Vertical slice first: one NPC that moves, interacts, remembers,
  and acts differently on a second meeting.

## 12. Design principles (01 §7)

MVP first · modular core systems · no feature creep (no combat, inventory, crafting,
multiplayer) · lightweight pet care · dog interactions are the central mechanic: evaluate
situations, don't pick quiz answers, never punish declining unsafe interactions ·
personality shown through behavior · keep decisions documented.

## 13. Out of scope (01 §7C, 02 §15, 03 §15)

LLM-generated dialogue · combat, aggression meters, timed reaction challenges, complex
physics · complex medical systems · assuming success requires direct play · complex long-term
NPC planning · day/night simulation · procedural personalities · social-network simulation ·
NPC-to-NPC relationships · fully autonomous animal AI · dynamic quest generation.

## 14. Reserved for the design team (01 §8)

Development makes only reversible, documented assumptions on: NPC personalities and dialogue,
stat progression formulas (balancing stays provisional, 04 §5), injury mechanics, win/loss
conditions, endings, full encounter mechanics, long-term progression, and care mechanics beyond
the MVP. See [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md). AI-generated conversations are settled
for the MVP: none (04 §1).

## 15. The first outing (spec 06, owner-confirmed 2026-11-11, recorded 2026-11-16)

- **Build:** the puppy's first outing as a complete, enjoyable, presentable experience of about
  ten minutes. It ends after returning home and reflecting, and should leave the player
  understanding the experience and wanting another walk (06 §1).
- **Arc:** prepare at home (intro, creation, first interaction showing the puppy's personality,
  feeding, collecting the leash) → explore with a simple purpose, discoveries, a brief neighbor
  interaction and puppy reactions → the Emma & Cooper encounter (conversation, optional
  questions, observation, movement, gradual approach, responding to excitement, stepping back,
  ending) → choose when to return home → reflect (06 §1).
- **Reflection:** concise, specific feedback connecting what the player did, how the puppy
  responded, what changed or became familiar, and something to try on a future outing.
  Peaceful observation and choosing to leave support a satisfying outcome. Pushing too far has
  consequences, with an opportunity to recover (06 §1).
- **Motivation:** helping the puppy become a companion who can comfortably share more
  experiences. Socialization supports it through familiarity, confidence and doing things
  together, and temperament gives each playthrough a personality. Unlocking places and
  activities is a **future** direction. No unlock system is in scope (06 §3).
- **Stats:** used where they support this outing. Their effects are explained through behavior,
  observations and reflection. Tuning stays provisional, and temperament stays an independent
  source of behavior (06 §1, §3).
- **Rewards:** immediate visible responses; persistent progress (small stat changes,
  familiarity with particular people and dogs); recognition later (behavior, remembered
  dialogue, the homecoming). A completed encounter awards its consequences once (06 §3).
- **Quality priorities:** a cohesive, attractive home and neighborhood; readable, expressive
  puppy art and consistent humans; comfortable movement, a stable camera, legible UI;
  handcrafted dialogue with personality; a few convincing reactions and a satisfying
  homecoming; a modest free audio package with volume control (06 §1).
- **Preserved:** the approved customization, breed silhouettes, free-asset requirements and
  sprite contracts (06 §1). Sprite-size changes and any placeholder-art release need the owner's
  approval (06 §2.8).
- **Leash (09, settled PD-4 Option A):** collecting the leash attaches it to the puppy at once. It shows as a short line outdoors, never
  changes following, and is detached when the outing is confirmed finished (the homecoming plays then). `day1.has_leash` keeps meaning
  "collected" (09 §1–3, resolves OQ-G14).
- **Saving (07 §1):** player-facing save/load and Continue are deferred for this build, as an
  explicit scope reduction against 03 §14. Memory persists across scene changes.
- **Still pending owner decisions** (not confirmed gameplay): see `mvp-plan.md` §0.

## 16. Art direction (spec 05, owner-approved 2026-11-16)

- **Style (05 §1):** hybrid and cozy. Pokémon FireRed/LeafGreen for clear routes, entrances,
  facing and landmarks, and Stardew Valley for warm materials and expressive animals. The home is
  richer than the neighborhood, with one palette family. Navigation reads first, then actors
  (strong silhouettes), then place.
- **Contracts kept (05 §2):** 16×16 tiles, 16×32 humans, 16×16 dogs, rows down/left/right/up,
  480×270 base with integer scaling. Any sprite-size change, and any release with placeholder
  art, needs the owner's approval.
- **Kit (05 §3):** free assets only (CC0, or CC BY with full attribution): Kenney tiles, emotes and
  prompts, cyanowl humans, Frakassets dog motion (CC BY 4.0, credited), the Monogram font, and
  draft original care props.
- **Dogs (05 §4.1, §6):** three breeds distinguishable in a same-color silhouette comparison
  (Retriever, Corgi, Beagle). One Retriever first, then an owner review. Labelled Shiba
  placeholders are acceptable in development builds, final silhouettes are required for release.
  Breed appearance and temperament stay independent. **Required poses for the first outing:** walk,
  idle, sit, lie down, excited, uneasy (05 §5). Sniff and other extra animations are optional or
  later. The puppy must stay visible on every surface, judged at actual size.
- **People (05 §4.2, §4.3):** Cooper stays 16×16 for the first slice. Shoulder-length hair, with
  characters distinct through hair shapes, clothing and recolorable colors.
- **House framing (05 §4.4, 10):** a 2× integer indoor zoom with a designed backdrop is **accepted** (owner playtest
  2026-12-07, PD-1 settled). Real 16:10 and fullscreen verification is still pending (10 §2).
- **UI (05 §4.5, §7):** Monogram at size 16 for the integration trial, a 464×72 dialogue panel that
  anchors to the top when the target is in the lower half of the view.
- **Credits (05 §4.7):** an accessible Credits menu with attribution, source, licence link and
  modification notes. The art lane supplies the panel, and opening-flow owns the menu entries.

## 17. First-outing polish pass (spec 11, owner, 2026-12-08)

- **Goal (11):** a presentable, enjoyable first outing (create, prepare at home, explore, meet the neighbors, return home, meaningful
  feedback). Finish this experience before any new content: no more days, NPCs or features.
- **Camera (11 §1):** the southern shake recurred and was recorded, so camera-fix reopens (the 07 §2 condition). Crisp integer scaling stays.
- **NPCs (11 §2):** Emma and Mrs. Wilson roam naturally on distinct routes and stopping places (not stationary). Unrelated greetings
  are suppressed during another conversation or encounter, with no competing greetings or stale burst afterwards.
- **Art (11 §3):** better human and puppy artwork and animation (silhouettes, expressions, directions, movement) within the existing
  designs and sizes. A representative sample is reviewed before the cast. Sprite-size or major style changes stay owner decisions.
- **Visible actions (11 §4):** short readable sequences for first meeting, feeding, leash, toy play, rest and puppy social moments;
  narration matches what is shown. Guidance suggests meet, breakfast, leash, then outside (a suggestion, not a new enforced order).
- **Reflection (11 §5):** the ending explains what the player's puppy experienced, what the player chose, how the puppy responded, what
  changed and what to try next, from recorded events only. Respectful boundaries stay valid. Raw stats and temperament stay hidden.
  No new currency, progression or reward economy.
