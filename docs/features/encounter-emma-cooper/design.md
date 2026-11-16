# Design: encounter-emma-cooper (Slice A)

Plan alignment: mvp-plan @ bd592c8 · serves AC-5, AC-6, AC-7 (and gives AC-8 and AC-10 their inputs through S1/S9) · beats 3 (Emma & Cooper) · pending: PD-4 (not used: the leash's attached state is never read), PD-1/PD-5/PD-6 (not touched)

_Lane: encounter. Branch `feat/encounter-emma-cooper`, worktree `../puppy-companion-rpg-encounter-emma-cooper`.
Read before writing this: CLAUDE.md, `docs/mvp-plan.md` (all), specs 02, 06, 07, `docs/workflow/lanes.md`,
`docs/GAME_DESIGN.md`, `docs/lanes/{puppy,world,npc,dialogue}.md`, and the code behind S3–S5
(`npc_actor.gd`, `npc_routine.gd`, `npc_director.gd`, `dog_controller.gd`, `camera_focus.gd`, the dialogue
runner). `docs/lanes/encounter.md` named in the lane prompt doesn't exist yet; this lane creates it (T1)._

## 1. Goal and scope

Slice A: the **complete Emma & Cooper encounter** of spec 02 (§14 prototype in full) on the **current
graybox** (spec 07 §4, no art dependency), playable from the quick-start build and testable branch by
branch without replaying the game (02 §14).

**In:**
- Spec 02 §14 items 1–12.
- Stat-dependent puppy reactions (mvp-plan §5).
- Pushing too far → overwhelmed → recovery.
- Stats applied exactly once (AC-7).
- The behavior tags for the reflection (S9).
- The temporary Cooper (S5).
- Taking control of Emma (S3) and E on Emma (S4).

**Out (other lanes, or future):**
- Memory, repeat meetings and Emma's speed → npc-m2/m3.
- The reflection → day-flow.
- Kneel to reassure and the recognition emote → puppy-m2.
- Real art, audio.
- Encounter camera **zoom** (mvp-plan §2 lists OQ-D7 as future: see §5.9).
- Save/load (07 §1).

AC-5/6/7 are checked by tests plus a movie-mode capture (§9).

## 2. What I found that the docs leave open or that needs a call

1. **Tags can't ride on `record_encounter`.** S9 says tags are "delivered with completion", but core
   `GameState.record_encounter(id, outcome)` stores only `{outcome, completed}` and S2 forbids changing
   it. **Proposal (E5):** the encounter writes the tags as an ordinary flag
   `encounter.emma_cooper.tags` (an Array of Strings, in vocabulary order) in the same synchronous step
   that records the outcome (no `await` between), so "completed" always implies "tags present". It also emits a signal on its own director
   (`encounter_completed(id, outcome, tags)`) for npc-m3, so no core `Events` change is needed. Flags
   already round-trip through `to_dict`/`from_dict` (tested in §9).
2. **E on Emma goes through core `Interactable` → `UI.play_dialogue` → the dialogue lane's handler.**
   The encounter owns neither. **Proposal (E4):** the S3 change to `npc_actor.gd` also adds a small *talk
   override* (§5.2), so the encounter takes the talk without touching `Interactable`, `UI` or the handler.
3. **Emma's routine stops are outside `area:encounter` (D-035) and 14+ cells from it.** The meadow
   can't be "where she stands". That decides S8 (§4, needs your approval).
4. **Main must install the encounter node.** Same pattern as `_install_dialogue` (D-031) and
   `_install_npcs` (D-039). A listed change to `scripts/core/main.gd` (§7). opening-flow must keep the
   call.
5. **Zoom.** The lane prompt says to use the camera focus helper; mvp-plan §2 lists encounter camera zoom
   as future. **Resolution:** keep zoom 1 and use the helper only when the four actors don't already fit
   (§5.9). Raising zoom later is one constant.
6. **The first meeting will often be at the park gate** (`waypoint:sidewalk_park` (12,12) is a 1-wide
   sidewalk beside the road, two cells from where the player arrives). So the encounter has to cope with
   "no room where she stands" (§4).

## 3. The player's experience (the encounter, start to finish)

1. **Available.** Emma walks her route with Cooper trailing her. Near her, the npc routine shows the
   notice bubble. I change its text to spec 02 §8's line, "Aww, is that your puppy? He's adorable!" (a
   one-string edit to `data/npcs/emma.json`, listed in §7). The player can already press **Q** to read
   both dogs (spec §8 "can also observe before deciding").
2. **Conversation.** E on Emma (while `emma_cooper` isn't completed) starts it. Emma freezes and faces
   the player. The text is the spec's: "This is Cooper. He loves meeting other dogs. Do you want them to
   say hi?" The two optional questions are repeatable once each, and the player can ask both, one or
   neither (spec 02 §8). Then the three decisions: **decline politely**, **suggest watching from a
   distance**, **agree to a gradual greeting**.
   - *Decline:* Emma's gracious reply, the encounter resolves as `DECLINED`. Not a failure.
3. **Setting the distance.** For both "watch" and "greet", Emma walks a few tiles away so the dogs start
   **5+ cells apart** ("Let's give them some room."). Cooper trails her, and the player and puppy stay.
   Movement then returns.
4. **Watching** (the "suggest observing" branch). Free movement. Q works. The puppy reacts to Cooper at
   observation range. **Space** offers {keep watching, go say hi after all, end}. Ending resolves as
   `CALM_OBSERVATION`.
5. **Greeting.** Free movement within the bounded area, with a leashed puppy trailing the player.
   Movement changes the puppy–Cooper distance (Manhattan; zones in §5.5).
   - *Approach zone (3–4):* movement pauses. Cooper surges forward, as far as Emma's leash allows
     (spec 02 §9 step 2), the puppy reacts by its stats, and a **checkpoint** opens: *Continue slowly /
     Step back / Ask Emma to hold Cooper / End*.
   - *Close zone (1–2)* is entered only by walking in, and it pauses at once for the second
     checkpoint. Contact never happens by collision or following (§5.6).
   - **Space** opens the same menu at any time during the greeting. Never forced to continue.
6. **Resolution** (once): a short puppy reaction, Emma's closing line for the outcome, the stats and tags
   are written once, Emma and Cooper are released to their routine, control returns. Emma stays
   talkable. After `COMPLETE`, E gives her normal dialogue (S4) and **nothing changes any stat** (AC-7).

Outcomes (spec 02 §10 plus `DECLINED`): `POSITIVE_GREETING`, `CALM_OBSERVATION`,
`SUCCESSFUL_INTERVENTION`, `OVERWHELMED` (with `recovered`), `DECLINED`.

## 4. The shared interface, settled (S1–S9)

These are the names the npc/day lanes code against. After this design is approved, changing one is a
contract change (lanes.md §6).

| # | Settled as | Notes |
|---|---|---|
| **S1** | Encounter id **`emma_cooper`**. Outcome ids (the fixed list): **`POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`, `OVERWHELMED`, `DECLINED`**. | The first four are spec 02 §10. `DECLINED` is mine (spec 02 §8 and §10 say a declined greeting "is not a failure" but give it no category): **assumption E3**, reversible. Published in `docs/lanes/encounter.md` (T1). |
| **S2** | Completion via `GameState.record_encounter("emma_cooper", outcome)`, unchanged. The encounter writes no `GameState.npcs`. Tags: flag `encounter.emma_cooper.tags` (E5, §2 item 1). | Stats are applied **only if** `record_encounter` returned true (§6.4). |
| **S3** | A listed, additive change to `scripts/npc/npc_actor.gd`: `take_control()`, `release_control()`, `is_controlled()`, `control_step(dir) -> bool`, `control_face(dir)`. Details in §5.2. | While controlled, the routine is **suspended as INTERACTING**, so it resumes through RETURNING and its cooldown, as after any talk. No other npc function changes. |
| **S4** | The encounter handles E on Emma while `emma_cooper` isn't completed, through the actor's talk override (E4). After completion, the override is cleared and her normal dialogue plays. | If the encounter ends or the world is freed mid-way, the override is cleared (tested). |
| **S5** | Temporary Cooper: one file, `scripts/encounter/temp_cooper_spawner.gd`, marked temporary. An NPC-mode `DogController` (`configure("Cooper","playful",color)` + `setup_follow(emma_mover, grid, cell)`) spawned beside Emma after the NpcDirector spawns her. It lives under the world's `Actors`, so it is freed with the world and vacates the grid first (D-020). | Guard against a second Cooper per world (like the NpcDirector's duplicate guard). npc-m3 deletes this file (S6). |
| **S6/S7** | npc-m3's. | I publish what they need: the outcome list, the tag list, `encounter_completed` and the flag. |
| **S8** | **Needs your approval.** My recommendation: **in place on Emma's route, with a short scripted walk to set the distance** (§4.1). | |
| **S9** | The tag vocabulary (§6.5), fixed list of 13, delivered as the flag above plus the director's signal. | day-flow reads `GameState.encounters` + the flag, never encounter internals. |

### 4.1 S8: where the greeting happens (decision for you)

**Option A, recommended: in place, with Emma walking a few tiles to set the stage.**
- The conversation happens wherever Emma is when the player reaches her.
- At "watch" or "greet", Emma picks the nearest **stage**: a straight, free line of at least 6 cells
  starting at her, going away from the player (a pure function `Stage.find`, BFS ≤ 8 steps, static
  solidity plus current occupants). She walks it (scripted, ≤ 8 steps) so Cooper ends at least 5 cells
  from the puppy. A short, natural walk, never a teleport.
- No stage within reach (a pinched sidewalk, say): Emma says "Not much room here. Let's just watch
  from here?" and the branch becomes watching only. A test proves every Emma route waypoint on the real
  map has a stage within reach, so this is a safety net that shouldn't trigger.
- Her route and `area:encounter` stay untouched (D-035).

**Option B: Emma steps into `area:encounter`.** The meadow is x 28–45, y 15–24. From the park gate she's about
20–30 steps away, so this is a long scripted procession with Emma and Cooper (and the player somehow
following) or a teleport. I don't recommend it. Using the meadow would also move the player away from the
route they were exploring.

## 5. Architecture

Logic in `RefCounted` classes, nodes thin, deterministic, no RNG (D-014). Content in data (02 §13).
Every new file gets its own header contract (project rule).

### 5.1 Files (all inside the encounter lane's paths unless §7 says so)

| File | Role |
|---|---|
| `data/encounters/emma_cooper/encounter.json` | Ids (npc `emma`, dog Cooper and his color/temperament), stage parameters, zone limits, Cooper's states with their emote and observation text, puppy-pose observation lines per tier, the action menus, closing lines per outcome. |
| `data/encounters/emma_cooper/dialogue.json` | Emma's talk in the dialogue lane's graph format (the intro, the two questions, the three decisions, the replies). Authored as data for your review (01 §8). |
| `data/encounters/emma_cooper/tuning.json` | Every number: thresholds, pressure limits, zone distances, per-outcome stat deltas, timings. Separate from logic and dialogue (02 §11). Marked provisional (A-002). |
| `scripts/encounter/encounter_db.gd` | Loader and validator (D-027: validate first, `push_error` naming file and record, `get_errors()`, never crash or half-apply). Also cross-checks the dialogue graph through `DialogueDB.load_files` and the tag, outcome, emote and temperament ids. |
| `scripts/encounter/encounter_rules.gd` | **Pure.** Distance zones, the puppy's reaction tier from its stats, Cooper's state machine, pressure, outcome and tag derivation, the consequence table lookup. |
| `scripts/encounter/stage.gd` | **Pure.** `find(grid, emma_cell, player_cell, ...)` → stage line, Cooper and puppy start cells, or `{}`. |
| `scripts/encounter/encounter_session.gd` | **Pure state machine** (spec 02 §4): AVAILABLE → CONVERSATION → (SETUP) → OBSERVING / GREETING ⇄ CONTEXT_DECISION → RESOLUTION → COMPLETE. Takes events (talk result, zone changes, a chosen action, a timer tick), returns commands for the controller. |
| `scripts/encounter/encounter_talk.gd` | A small presenter that walks a `DialogueRunner` over the encounter's own `DialogueDB` and shows it with `UI.say`/`UI.choose`. Returns the visited node ids (the decision is read from them, so no transient flags are written to `GameState`). |
| `scripts/encounter/encounter_controller.gd` | Node: wires one session to the live world (Emma actor, Cooper dog, player, puppy, UI, camera helper). Executes commands with the existing hooks; no game rules of its own. |
| `scripts/encounter/encounter_director.gd` | Node child of Main (like `NpcDirector`): on its router's scene swap it asks the temporary spawner for Cooper and builds the controller for the world's Emma. Owns the Q (`observe`) and Space (`actions`) input in its `_unhandled_input` (lanes.md §3). Signal `encounter_completed`. |
| `scripts/encounter/temp_cooper_spawner.gd` | S5, marked TEMPORARY. |
| `scenes/debug/encounter_test.tscn` + `scripts/encounter/encounter_test.gd` | The test scene (spec 02 §14 last line): the real neighborhood with Emma and Cooper, the player beside Emma, and debug keys to set the puppy's stats and temperament and to jump to each state. |
| `tests/encounter/…` | §9. |

### 5.2 S3 + S4: the listed change to `scripts/npc/npc_actor.gd` (additive, tested in `tests/encounter/`)

```
take_control() -> bool         # false if not placed. Suspends the routine (see below). Idempotent.
release_control()              # the routine resumes through RETURNING (re-plans if she moved). Idempotent.
is_controlled() -> bool
control_step(dir) -> bool      # one grid step, only while controlled and not mid-step. Blocked = turn only (D-020).
control_face(dir)              # turn in place, only while controlled and not mid-step.
set_talk_override(c: Callable) # c: func() -> coroutine. While set, E on this NPC calls it instead of the dialogue.
clear_talk_override()
play_dialogue(id, speaker, lines, fallback_id, source)  # the facade; see below
```

- **Control** is tick-level: while controlled, `tick(dt)` still feeds the routine
  (`interacting = true`, so it reports INTERACTING, the greeting is used up and the cooldown starts on
  release) but **discards every action it returns**, so the routine never fights the encounter for
  facing or steps.
- `release_control()` leaves the existing `interacting → false` path to do the rest: RETURNING after
  `resume_delay_s`, then a fresh leg if she moved off her waypoint. Nothing in `NpcRoutine` changes.
- **Talk override** works by making the actor the `ui` of its own Interactable **only while an override
  is set** (`Interactable.ui` is already an injectable facade). `play_dialogue` calls the override if set,
  otherwise forwards to the real UI facade. With no override the wiring is exactly as today, so npc-m1's
  tests stay as they are. The core `Interactable` and the `UI` handler seam are untouched.
- npc-m2's other edits to this file (per-NPC speed, recording "met") may conflict a little: the second
  to merge resolves it (lanes.md S3).

### 5.3 Cooper (S5), as an NPC dog

- `configure("Cooper", "playful", color, db)` (npc mode never touches `GameState`) and
  `setup_follow(emma_mover, grid, cell)`, so he trails Emma on her route like the puppy trails the player.
- Temperament **playful** is a presentation choice (hop, excited emote). It never decides outcomes
  (spec 01 §2C).
- Encounter control uses the hooks that exist: `hold()` / `approach(cell)` / `retreat(cell)` / `release()`
  / `react(kind)` / `describe()`. He is held for the whole encounter, and released to follow Emma again
  at the end.
- The surge is *his leash*: `leash_reach` (tuning, 2) cells from Emma's cell. He can't step farther.

### 5.4 The puppy

- Normal following during the greeting. It trails the player, so it is a "leashed puppy that follows".
- **No player↔puppy swap during the greeting** (OQ-D10: yes, disable it there, as 02 §5 wants). The
  controller clears the player mover's `swap_partner` while the encounter is in OBSERVING or GREETING and
  restores it at the end (`swap_partner` is a public `GridMover` field). The player is never trapped in
  an open stage, and Space → End is always available. Verified with a probe test (a step back into the
  idle puppy must not move it).
- At scripted beats (Step back, recovery) the controller `hold()`s the puppy, does the moves with
  `retreat(cooper_cell)`, then `release()`s it.
- `react(kind)` shows the emote; the controller re-issues it while a state lasts, so it reads as a posture
  and not a flash.

### 5.5 Distance and zones (settles OQ-D1)

- **Metric: Manhattan** between the puppy and Cooper. Grid movement is 4-directional, so one cell of
  distance equals one step, and it matches the leash (`TrailFollow.leash_max`). **A-003 resolved.**
- Zones (tuning, spec 02 §5): observation ≥ 5, approach 3–4, close 1–2. A diagonal neighbor is Manhattan 2:
  close.
- Zone changes are the **events** that drive the session (distance-based event trigger, §14 item 7). A
  zone event fires once per entry. Re-entering after a step back fires it again.

### 5.6 No accidental contact

- Contact (the short nose-to-nose greeting) is a scripted resolution, never a collision: Cooper can't
  leave his leash reach and the puppy can't swap (§5.4).
- Entering the close zone pauses movement at once (the second checkpoint). The player must choose to go on.
- Emma's own cell and Cooper's are occupied, so nobody walks through them (D-020).
- A player who just walks away: beyond `leave_radius` (tuning) from Emma the encounter ends politely
  with tag `walked_away`.

### 5.7 State machine

`EncounterSession` states (spec 02 §4 plus two small ones, E1):

```
AVAILABLE ──E──► CONVERSATION ──decline──► RESOLUTION(DECLINED) ──► COMPLETE
                     │
                     ├─watch/greet─► SETUP (Emma walks the stage) ─► OBSERVING ──end──► RESOLUTION
                     │                                         └───► GREETING
GREETING ◄──► CONTEXT_DECISION (checkpoints, Space menu)
GREETING ──contact / end / overwhelmed+recovered──► RESOLUTION ──► COMPLETE
```

- `SETUP` and `OBSERVING` are additions to spec 02 §4's list: SETUP is the scripted walk (movement
  locked under the reason `"encounter"`), OBSERVING is the calm watching branch with free movement. Both sit
  inside CONVERSATION and GREETING in the spec's own wording ("Suggest observing from a distance",
  "Initial approach").
- Input locks: `GameState.push_input_lock("encounter")` only during SETUP and scripted reactions, popped
  with exactly what was pushed (D-018). Dialogue and choice have their own locks.
- RESOLUTION is entered once; a second call is ignored. COMPLETE clears the talk override.
- Leaving the scene mid-encounter (a door): the encounter **aborts without recording** and Emma and Cooper
  are released. The scene router's transition lock makes this near-unreachable; tested anyway.

### 5.8 Observation (Q), and Space

- **Q** (`observe`): the director emits `Events.observe_requested` (declared, unused so far) and shows,
  through a non-blocking `UI.toast`, **two short lines**: the puppy's `describe()` plus the encounter's
  pose line for its current tier and zone, and Cooper's line for his current state plus a leash-tension
  line. No numbers, no safety words, no single cue is decisive (02 §7). It costs no Energy and adds no
  Stress, and it **writes nothing but the `observed_first` fact**. Works while AVAILABLE (Emma and Cooper
  within `observe_range`), in CONVERSATION and in the greeting.
- **Consistency with what's drawn (AC-6):** every observation line is keyed by the same state that picks
  the emote and the dog's move, in one table, so they can't disagree. A test walks every
  (state, zone, tier) row and checks the emote kind exists and the line is non-empty and numberless.
- **Space** (`actions`): the contextual menu in OBSERVING and GREETING. Only appropriate actions show
  (spec 02 §6). The menu is built from the session state, not hardcoded (§6.2).

### 5.9 Camera

All four actors fit in the 30×17-tile view at zoom 1 once Emma's stage is ≤ 8 cells long. The director
asks `CameraFraming.fits(points, view, 1, margin)` and **only if the four don't fit** uses `CameraFocus.focus(points, 1)`
(no zoom change, so no OQ-D7 pixel problem). It releases on resolution, on a scene change and when the
controller leaves. The helper lives under the director (outside the world, as world.md's rollback note
asks). I also check in movie mode that reframing doesn't add shake (REMINDERS R3 stays deferred). If you
want the 2× zoom later, it is `best_zoom(..., 2, ...)` in one place.

## 6. Mechanics (numbers are provisional, in `tuning.json`)

### 6.1 How the puppy's state changes what happens (mvp-plan §5)

Temperament decides **style** (which emote and posture line); stats decide **how readily** (spec 02 §11).

**Reaction tier** at approach range, from stats read once when the zone is entered (deterministic):
`tier = (stress ≥ 50) + (confidence ≤ 40) + (social_comfort ≤ 40)`, capped. Tier 0 = relaxed interest, 1 =
hesitant (wary), 2+ = uneasy, leaning away.

| Stat | Effect the player sees |
|---|---|
| Social Comfort | low → uneasy at approach range (`...`, leaning away line) instead of relaxed interest |
| Confidence | low → hesitates at approach range (the observation says so; Q is the clue) |
| Stress | high → lowers the overwhelm threshold by 1 (overwhelmed sooner) |
| Energy | low (≤ 30) → lowers the overwhelm threshold by 1 and adds a "tired" line to Q |
| Bond | high → after a Step Back the puppy settles faster (a shorter settle timer) |

Temperament picks the emote kind of the reaction from the existing `reaction_emote` flavor (curious `?`,
excited `!`, uneasy `...`) and the hop; tier 2 always uses `uneasy` whatever the temperament, so a playful
puppy that's uncomfortable still reads as uncomfortable.

### 6.2 Cooper and the checkpoints

Cooper's states: `CALM` (leashed beside Emma) → `EXCITED` (on the puppy entering the approach zone: hop and
`!`, pulls to full reach) → `PULLING` (still approaching while the player continues) → `SETTLED` (Emma
holds him: after Ask Owner, or a Step Back, or a timer) → `GREETING` (contact, brief).

Checkpoint actions (shown by state only):

| Action | When | Effect |
|---|---|---|
| **Continue slowly** | at a checkpoint | resume movement. If the puppy is at tier ≥ 1 and Cooper is `EXCITED`/`PULLING`, **pressure +1**. |
| **Step back** | GREETING, approach/close zone | the puppy retreats 2 cells (hold → `retreat` ×2 → release), Emma draws Cooper back 1. Pressure −1 (min 0). Tag `stepped_back`. |
| **Ask Emma to hold Cooper** | GREETING, Cooper `EXCITED`/`PULLING` | Emma: "Cooper, sit! … slow down." Cooper → `SETTLED`. Pressure −1. Tag `asked_owner`. |
| **End** | always in GREETING/OBSERVING | polite closing, resolution. Tag `ended_early` if no contact. |

**Overwhelm:** `pressure ≥ overwhelm_limit` (default 3; minus 1 for high Stress, minus 1 for low Energy, never below 1) ⇒
Emma steps in at once and draws Cooper back, the puppy shows `...` and retreats, and a **recovery** menu opens
(Step back / Ask Emma to pause / End). Any of the three records `recovered` and ends the escalation. The outcome is
still `OVERWHELMED`, but the recovery softens the consequences (§6.4). No serious injury, ever (02 §10).

**Contact (positive path):** at the close-zone checkpoint, if the puppy's tier is 0 (or the tier was 1 and
pressure is 0 and Cooper is `SETTLED`), choosing Continue triggers the brief scripted greeting: both dogs
approach to adjacent cells, `curious`/`excited` reactions, Emma's line, `POSITIVE_GREETING`. At tier ≥ 2, Continue
is available but adds pressure and no contact happens until Cooper has settled (we never force it).

### 6.3 Outcome selection (deterministic table, in `encounter_rules.gd`)

| Situation at resolution | Outcome |
|---|---|
| Declined in conversation | `DECLINED` |
| Watched from a distance and ended (no greeting) | `CALM_OBSERVATION` |
| Greeting ended or stepped back with no unease shown and no contact | `CALM_OBSERVATION` |
| Contact happened, `pressure` never rose past the threshold | `POSITIVE_GREETING` |
| Puppy showed unease, the player stepped back, asked Emma or ended **before** the limit | `SUCCESSFUL_INTERVENTION` |
| `pressure` reached the limit | `OVERWHELMED` (+ `recovered` if the recovery menu was answered) |
| Player walked beyond `leave_radius` | decided by the same table from the state they left in, plus `walked_away` |

### 6.4 Consequences, applied once (AC-7)

- All stat changes happen **at resolution only**. Nothing is applied during the greeting, so an interrupted
  encounter can't half-apply (the transient "unease" and "pressure" live in the session, not in `GameState`).
- Order, in one synchronous block: `ok := GameState.record_encounter("emma_cooper", outcome)`; **only if
  `ok`**, write the tags flag and apply `puppy.apply(deltas)`. `record_encounter` is the first-time guard
  (core returns false for a completed id), so a second resolution applies nothing (tested).
- Deltas (tuning, provisional, shaped by spec 02 §10): `POSITIVE_GREETING` confidence +4, social_comfort +5,
  bond +1, energy −4 · `CALM_OBSERVATION` confidence +2, social_comfort +1, stress −2 · `SUCCESSFUL_INTERVENTION`
  bond +4, stress −3, confidence +1 · `OVERWHELMED` stress +8, confidence −3, social_comfort −3 (with
  `recovered`: stress +3, confidence −1, social_comfort −1, bond +1) · `DECLINED` none.
- Repeat conversations after completion change **no** stats (E on Emma → her normal dialogue).
  Reassuring-type effects in other lanes are not mine.

### 6.5 Behavior tags (S9), a fixed vocabulary of 13

`asked_questions`, `observed_first`, `declined_politely`, `watched_from_distance`, `approached_gradually`,
`noticed_discomfort`, `stepped_back`, `asked_owner`, `ended_early`, `pushed_past_discomfort`, `recovered`,
`greeted`, `walked_away`.

Derived in `encounter_rules.gd`, never typed by hand. Examples: `approached_gradually` = greeting accepted
and no Continue was chosen while the puppy showed unease; `noticed_discomfort` = Step back, Ask Owner or End
chosen after unease was shown and before the limit; `pushed_past_discomfort` = the limit was reached;
`observed_first` = Q was used before the decision. The reflection (day-flow) can say "You gave Biscuit time
to watch, noticed when it got uneasy, and stepped back" from `observed_first + noticed_discomfort +
stepped_back`.

## 7. Listed changes outside my paths (lanes.md §6, each listed in `docs/lanes/encounter.md` and the PR)

| File | Change | Why / who is affected |
|---|---|---|
| `scripts/npc/npc_actor.gd` | S3 + the talk override, §5.2. Additive, tested in `tests/encounter/`. | npc-m2 (second to merge resolves any overlap). |
| `scripts/core/main.gd` | `_install_encounters()` (idempotent) adds an `EncounterDirector` child, called right after `_install_npcs()` and before the first `go_to`. `get_encounter_director()`. | Same pattern as D-031/D-039. **opening-flow must keep the call** (I add it to the lane notes and `lane-prompts.md` requirements as a note to the integrator). |
| `tests/core/test_main_boot.gd` | One new test (`…installs_the_encounter_director_while_it_lives`). Existing checks unchanged. The walkthrough injects the fresh UI into the director as it does for the NPC director. | Integrator-owned test, like npc-m1's edit. |
| `data/npcs/emma.json` | `notice_bubble` → spec 02 §8's first line. One string. | npc lane; npc-m2 also edits this file (speed), trivial to merge. |
| `docs/workflow/lanes.md` §10/§11 | API summary rows for the director, the actor additions and the final S1–S9 names (§6 step 4 requires it in the same branch). | integrator-owned file, listed. |

No `project.godot` edit, no new autoload, no `class_name` (D-004, D-017). No `Events`/`GameState` change.

## 8. Docs and decisions to record (planned on this branch, flipped to active at merge)

Decisions (ids taken at commit time; a later merger renumbers, lanes.md §7). E1 the SETUP/OBSERVING states ·
E2 Manhattan zones, OQ-D1 and A-003 resolved · E3 `DECLINED` outcome · E4 talk override on the actor · E5 tags as a
flag + director signal · E6 Main installs the encounter director · E7 no swap during greeting, OQ-D10 resolved ·
E8 camera: zoom 1, helper only when the actors don't fit · E9 S8 per §4.1. Assumptions: provisional numbers
(like A-002), Emma's and Cooper's wording and the observation lines (spec 01 §8: dialogue content is the design
team's, so they go to you for review in the PR). `OPEN_QUESTIONS.md`: gameplay questions raised (§11), and
OQ-D1/OQ-D10 moved to Resolved. `DEV_STATUS.md` and `docs/lanes/encounter.md` before `/ship`. `GAME_DESIGN.md`
untouched.

## 9. Tests (matched to the change, mvp-plan §9)

| Layer | What |
|---|---|
| Loader | Valid file loads. Each broken piece (bad id, missing node, unknown tag/outcome/emote, duplicate, non-numeric tuning) reports one error in `get_errors()` and skips only that part. |
| Rules (pure) | Zones at every distance 0–9, both metrics' edge cases. Tier from stat grids. Cooper's transitions. Pressure and the overwhelm limit with Stress/Energy modifiers. **Every branch's outcome and tag set** (decline, watch, greet-calm, greet-contact, step-back intervention, ask-owner, end early, overwhelmed, overwhelmed+recovered, walked away). Consequence table lookup. Temperament changes the emote only, never the outcome (a grid check). |
| Once only | A second resolution returns false and changes neither stats nor flag. A resolution without `record_encounter` winning applies nothing. **AC-7.** |
| Stage | Every Emma route waypoint on the real neighborhood map has a stage within reach. The dogs start ≥ 5 apart. A blocked or pinched cell gives `{}`. Deterministic. |
| NPC control (S3/S4) | Control suspends the route and discards routine actions. Release resumes (RETURNING, cooldown). Steps and faces only while controlled. Override calls the encounter, clears on completion, falls back to normal talk (the existing npc-m1 tests stay green untouched). |
| Integration (real world, fresh router/UI, pattern `test_main_boot`) | Cooper spawns once, is freed with the world and vacates the grid. E on Emma starts the encounter. Each branch plays through to its outcome with scripted input. Swap is off in the greeting and restored after. A scene change mid-encounter aborts without recording. The lock set is exactly what was pushed. |
| Observation | Every (state, zone, tier) has an emote kind and a non-empty, numberless line. Q costs nothing (stats unchanged). |
| Main | Boot smoke clean, and the director is installed and freed with Main. |
| Manual / movie mode | A short capture with `--write-movie` and scripted input of the calm and the pushed branches, looking at emotes, Emma's walk, the camera (no new shake). I read the frames and report. |
| Test scene | `encounter_test.tscn` reaches each branch directly (debug keys set stats/temperament) so you can playtest any branch in seconds. |

## 10. Risks

- **The talk override** is the most invasive piece (it touches the actor that npc-m2 is also editing). It
  is small and isolated, and the second merger's conflict is mechanical.
- **Stage geometry** on a graybox with a pond, trees and fences. The waypoint test covers her route, but a
  player who meets her mid-leg (between waypoints) is covered by the same BFS (it starts from her actual
  cell), and the "no room" fallback exists.
- **Feel** (timings, thresholds, wording) is all provisional. The playtest questions (06 §3) decide.
- **Emma's speed (owner feedback)** is npc-m2's. My scripted walks use whatever step time her mover has.
- **Cooper's trail** on her route is the puppy-m1 mechanism (`bridge_lost_trail`). Not tested by me in
  isolation beyond the spawn test.

## 11. What I need from you at this checkpoint

1. **S8**: Option A (recommended), or B?
2. **E5**: tags as the flag `encounter.emma_cooper.tags` plus the director's `encounter_completed` signal (no core change), or you want a
   core `Events` signal instead (a contract change)?
3. **E4**: OK to add the talk override to `npc_actor.gd` (the alternative is a proxy facade outside the actor, hackier)?
4. **E3**: OK to add `DECLINED` as a fifth outcome (so a declined greeting is recorded as such, not shoehorned into a spec outcome)?
5. **Main change** (`_install_encounters`) acceptable?
6. Gameplay questions I'll log as open with a reversible assumption (spec 01 §8 reserves them for the design team):
   the exact tier thresholds and consequence numbers, whether a contact greeting needs tier 0 or allows tier 1
   with Cooper settled, and the `leave_radius`.

## 12. Task outline (for `/plan`, after you approve this)

T1 lane notes + decisions + loader/validator and data skeleton · T2 pure rules (zones, tiers, Cooper, pressure,
outcomes, tags, consequences) · T3 stage finder · T4 session state machine · T5 `npc_actor.gd` control + talk
override · T6 temporary Cooper spawner · T7 talk presenter + dialogue data · T8 controller (movement, hooks,
reactions, swap rule, input locks) · T9 director + Q/Space + Main install + camera fit · T10 resolution, once-only
guard, tags flag, signal · T11 branch integration tests · T12 test scene + movie-mode check · T13 docs (lanes.md
rows, DEV_STATUS, OPEN_QUESTIONS, encounter.md final).
