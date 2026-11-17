# Design: encounter-emma-cooper (Slice A)

Plan alignment: mvp-plan @ bd592c8 · serves AC-5, AC-6, AC-7 (and gives AC-8 and AC-10 their inputs through S1/S9) · beats 3 (Emma & Cooper) · pending: PD-4 (not used: the leash's attached state is never read), PD-1/PD-5/PD-6 (not touched here; PD-5 is npc-m2's)

_Lane: encounter. Branch `feat/encounter-emma-cooper`, worktree `../puppy-companion-rpg-encounter-emma-cooper`._

**Status:** approved by the owner with corrections at checkpoint 1, and approved for implementation with five
adjustments at checkpoint 2 (both 2026-11-16). Both sets are applied in this revision and listed in §12. The shared interfaces are published in
[`docs/lanes/encounter.md`](../../lanes/encounter.md).

_Read before writing: CLAUDE.md, `docs/mvp-plan.md` (all), specs 02, 06, 07, `docs/workflow/lanes.md`,
`docs/GAME_DESIGN.md`, `docs/lanes/{puppy,world,npc,dialogue}.md`, the code behind S3–S5 (`npc_actor.gd`,
`npc_routine.gd`, `npc_director.gd`, `dog_controller.gd`, `trail_follow.gd`, `grid_mover.gd`,
`camera_focus.gd`, the dialogue runner), and npc-m2's published design (`git show
feat/npc-m2:docs/lanes/npc.md`)._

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
- Memory, repeat meetings, Emma's speed and cooldown → npc-m2/m3.
- The reflection → day-flow.
- Kneel to reassure and the recognition emote → puppy-m2.
- Real art, audio.
- Encounter camera **zoom** (mvp-plan §2 lists OQ-D7 as future: §5.9).
- Save/load (07 §1).
- Drawing a leash (PD-4 is pending), so nothing here claims one is visible.

AC-5/6/7 are checked by tests with the real controllers plus a movie-mode capture (§9).

## 2. What I found that the docs leave open

1. **Tags can't ride on `record_encounter`** (core stores only `{outcome, completed}`, S2 forbids changing
   it). Resolved (owner decision 2): the encounter writes the tags as a flag
   `encounter.emma_cooper.tags` and also emits a signal on its own director. §6.4 fixes the order.
2. **E on Emma goes through core `Interactable` → `UI.play_dialogue` → the dialogue lane's handler.** The
   encounter owns none of them. Resolved (owner decision 3): a talk override on `npc_actor.gd` (§5.2).
3. **Emma's routine stops are outside `area:encounter` (D-035) and 14+ cells from it**, and the likeliest
   first meeting, the park gate (`waypoint:sidewalk_park` (12,12)), is a one-tile sidewalk. Resolved (owner
   decision 1): Option A, staging in place (§4.1).
4. **Main must install the encounter node** (owner decision 5; §7 gives the order).
5. **Zoom:** the lane prompt says use the focus helper; mvp-plan §2 lists encounter zoom as future. Kept at
   zoom 1, helper only when the actors don't fit (§5.9).
6. **The graybox draws very little.** A dog is a colored square with a facing indicator, an emote label
   (`?` `!` `...`), steps, and (idle only) a hop. There are no ears, tail, posture, sit, lean, bark or
   leash. Everything the encounter says about the dogs must be limited to that (owner correction, §5.8).
7. **The first-draft design had four movement contradictions**, fixed here: Cooper's setup (§5.3), a
   lasting Step back (§6.2), an enforced no-swap rule (§5.4), and integration tests with the real
   controllers (§9).
8. **npc-m2 is in flight** and changes Emma's pace (`step_time_s` 0.30) and the cooldown start. §11 lists how
   the two lanes fit.

## 3. The player's experience (the encounter, start to finish)

1. **Available.** Emma walks her route with Cooper trailing her. Near her, the npc routine shows the notice
   bubble. Its text becomes spec 02 §8's line, "Aww, is that your puppy? He's adorable!" (a one-string edit to
   `data/npcs/emma.json`, listed in §7). **Q** works already (spec §8 "can also observe before deciding").
2. **Conversation.** E on Emma (while `emma_cooper` isn't completed) starts it. Emma stops and faces the
   player. The text is the spec's: "This is Cooper. He loves meeting other dogs. Do you want them to say
   hi?" The two optional questions can each be asked once (both, one or neither). Then the three decisions:
   **no thanks, let's give them space** (decline politely), **let's just watch from a distance**, **a
   gradual greeting**.
   - *Decline:* Emma replies warmly, and the encounter ends as `DECLINED`. Choosing space is a reasonable,
     respected choice. It has no stat penalty, and Emma's line says so by tone (§6.4).
3. **Setting the distance (staging).** For "watch" and "greet", Emma looks at the actual positions, then
   walks a short way (at most 8 steps, at her own pace) to a spot with room: the dogs end up 5+ cells apart,
   Cooper has room beside her, there is space behind Emma for a step back, and the player has a clear way to
   back off. No teleporting, no procession. The player and puppy stay where they are, input is locked for
   those few seconds, and Cooper trails Emma.
   - **No suitable space** (or the walk is blocked): Emma says so kindly and offers **watch from here** or
     **say goodbye**. Contact is not offered in that case.
4. **Watching.** Free movement, Q works, the puppy reacts to Cooper. **Space** offers {keep watching, go say
   hi after all (only if staged), end}. Ending resolves as `CALM_OBSERVATION`.
5. **Greeting.** Free movement within the bounded area, the puppy trailing the player. Distance is Cooper to
   puppy, in cells.
   - *Approach zone (3–4):* movement pauses. Cooper trots forward as far as Emma's lead allows, the puppy
     reacts by its stats, and a **checkpoint** opens: *Continue slowly / Give them more room / Ask Emma to
     hold Cooper / End*.
   - *Close zone (1–2)* is entered only by walking in, and pauses at once for the second checkpoint.
   - **Space** opens the same menu at any time. Never forced to continue.
6. **Resolution** (once): a short puppy reaction, Emma's closing line for the outcome, the record, tags and
   stats written in one step, then Emma and Cooper go back to their routine and control returns. Emma stays
   talkable. After `COMPLETE`, E gives her normal dialogue (S4) and changes nothing (AC-7).

Outcomes (spec 02 §10 plus `DECLINED`): `POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`,
`OVERWHELMED` (with `recovered`), `DECLINED`.

## 4. The shared interface, settled (S1–S9)

Published in `docs/lanes/encounter.md`. After this design is approved, changing one is a contract change
(lanes.md §6).

| # | Settled as | Notes |
|---|---|---|
| **S1** | Encounter id **`emma_cooper`**. Outcome ids: **`POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`, `OVERWHELMED`, `DECLINED`**. | The first four are spec 02 §10. `DECLINED` is approved by the owner: a valid, polite completion, no stat penalty (E3). |
| **S2** | Completion through `GameState.record_encounter("emma_cooper", outcome)`, unchanged. The encounter writes no `GameState.npcs`. Tags: the flag `encounter.emma_cooper.tags` (Array of Strings, vocabulary order). | Future consumers read the saved flag without having seen the signal (§6.4). |
| **S3** | Additive change to `scripts/npc/npc_actor.gd`: `take_control()`, `release_control()`, `is_controlled()`, `control_step(dir) -> bool`, `control_face(dir)` (§5.2). | The routine is suspended as INTERACTING. Resume goes through RETURNING, and `release_control()` also calls `routine.start_cooldown()` when it exists (npc-m2 adds it). |
| **S4** | The same file gets a talk override (`set_talk_override(c)`, `clear_talk_override()`). E on Emma starts the encounter until it is completed. | Cleared on completion, cancellation, scene change and when the encounter node is freed (§5.7). |
| **S5** | Temporary Cooper: one file, `scripts/encounter/temp_cooper_spawner.gd`, marked TEMPORARY. An NPC-mode `DogController` (`configure("Cooper","playful",color)`, `setup_follow(emma_mover, grid, cell)`) under the world's `Actors`, so it is freed with the world and vacates the grid first (D-020). One Cooper per world. | His exact follow/hold timeline is §5.3. npc-m3 deletes the file (S6). |
| **S6/S7** | npc-m3's. | npc-m2 already published `NpcMemory.record_interaction` (tags `^[a-z][a-z0-9_]*$`). My 13 tags fit it. |
| **S8** | **Option A (owner-approved):** conversation where Emma stands, then a short staging walk where space permits (§4.1). | The conditions below are the owner's. |
| **S9** | Fixed vocabulary of 13 tags (§6.5), delivered as the flag plus `EncounterDirector.encounter_completed(id, outcome, tags)`. | day-flow reads `GameState.encounters` + the flag. |

### 4.1 S8 in detail

`Stage.find` is a pure function. It is fed the **actual** cells of Emma (her step target if she is mid-step,
so the encounter first waits for her to stand still), the player, the puppy and Cooper, so it works
between waypoints, not only at them. Candidates are the cells Emma can **walk to** in at most
`walk_max` (8) steps over free cells, in BFS order (neighbors in `WorldGrid.neighbors4` order, so it is
deterministic). A candidate `E` is accepted when **all** hold:

1. **Distance.** A cell `C` 4-adjacent to `E` is free and has `manhattan(C, puppy) ≥ observe_min` (5, from
   tuning, plus the staging margin 1). `C` becomes Cooper's start cell.
2. **Room for both dogs.** A monotone walkable path exists from `C` to the puppy's cell (static solidity),
   and at least one free cell within Emma's lead (`lead_reach`, 2) of `E` gets closer to the puppy, so
   Cooper has somewhere to go.
3. **Room behind Emma (Step back).** Along the axis from the player to `E`, at least `back_room` (2) free
   cells behind `E`.
4. **A safe retreat for the player.** A path of at least 2 free steps from the player's cell, not through the
   puppy's cell, that ends farther from `E` than the player is now. This is the guarantee behind "back away
   safely" while the swap is off (§5.4).
5. **Away from doors.** Every `door:*` cell is more than `leave_radius` from `E`, so a player walking out of the
   encounter ends it before reaching a door (§10, router rollback).

The first accepted `E` (nearest first) wins. `{}` means no stage. A walk that becomes blocked is retried twice
(0.3 s apart), then `Stage.find` runs once more from where Emma now stands. If that fails too, the "no
suitable space" path in §3 applies, with Emma, Cooper and the puppy released. Her route and `area:encounter`
are untouched (D-035). A test proves every Emma route waypoint on the real map has a stage, and another
covers positions between waypoints and every blocked case.

## 5. Architecture

Logic in `RefCounted` classes, nodes thin, deterministic, no RNG (D-014). Content in data (02 §13). Every new
file gets a header contract (project rule).

### 5.1 Files (all inside the encounter lane's paths unless §7 says so)

| File | Role |
|---|---|
| `data/encounters/emma_cooper/encounter.json` | Ids (npc `emma`, dog Cooper, his color and temperament), the observation and cue table (§5.8), Cooper's state table, the action menus, closing lines per outcome. |
| `data/encounters/emma_cooper/dialogue.json` | Emma's talk in the dialogue lane's graph format. Authored as data for your review (01 §8). |
| `data/encounters/emma_cooper/tuning.json` | Every number: zones, staging, tiers, pressure, timings, stat deltas, `leave_radius`. Provisional (A-002), separate from logic and dialogue (02 §11), and **reloadable in the test scene** so values can be adjusted and replayed without restarting (owner decision 6). |
| `scripts/encounter/encounter_db.gd` | Loader and validator (D-027: validate first, `push_error` naming file and record, `get_errors()`, never crash or half-apply). Cross-checks the dialogue graph through `DialogueDB.load_files` and the tag, outcome, emote and cue ids. |
| `scripts/encounter/encounter_rules.gd` | **Pure.** Zones, the reaction tier, Cooper's state machine, pressure, outcome and tag derivation, the consequence lookup, menu availability. |
| `scripts/encounter/stage.gd` | **Pure.** `find(...)` per §4.1. |
| `scripts/encounter/encounter_session.gd` | **Pure state machine** (spec 02 §4): AVAILABLE → CONVERSATION → SETUP → OBSERVING / GREETING ⇄ CONTEXT_DECISION → RESOLUTION → COMPLETE (§5.7). Takes events, returns commands. |
| `scripts/encounter/encounter_talk.gd` | A presenter that walks a `DialogueRunner` over the encounter's own `DialogueDB` and shows it with `UI.say`/`UI.choose`. Returns the visited node ids, so the decision is read from them and no transient flag touches `GameState`. |
| `scripts/encounter/encounter_controller.gd` | Node: wires one session to the live world (Emma, Cooper, player, puppy, UI, camera helper). Executes commands with the existing hooks. No rules of its own. Owns the single `teardown(reason)` (§5.7). |
| `scripts/encounter/encounter_director.gd` | Child of Main: on its router's scene swap it spawns Cooper (the temporary spawner) and builds the controller for the world's Emma. Owns Q (`observe`) and Space (`actions`) in its `_unhandled_input` (lanes.md §3). Signal `encounter_completed`. |
| `scripts/encounter/temp_cooper_spawner.gd` | S5, marked TEMPORARY. |
| `scenes/debug/encounter_test.tscn` + `scripts/encounter/encounter_test.gd` | The test scene (spec 02 §14 last line): the real neighborhood, Emma and Cooper, the player beside Emma, debug keys to set the puppy's stats and temperament, jump to each branch, and reload `tuning.json`. |
| `tests/encounter/…` | §9. |

### 5.2 S3 + S4: the change to `scripts/npc/npc_actor.gd` (additive, tested in `tests/encounter/`)

```
take_control() -> bool         # false if not placed. Suspends the routine. Idempotent.
release_control()              # the routine resumes through RETURNING (re-plans if she moved). Idempotent.
is_controlled() -> bool
control_step(dir) -> bool      # one grid step, only while controlled and not mid-step. Blocked = turn only (D-020).
control_face(dir)              # turn in place, only while controlled and not mid-step.
set_talk_override(c: Callable) # c: func() -> coroutine. While set, E on this NPC calls it instead of the dialogue.
clear_talk_override()
play_dialogue(id, speaker, lines, fallback_id, source)  # the facade; forwards to the real UI facade when no override is set
```

- **Control** is tick-level: while controlled, `tick(dt)` still feeds the routine `interacting = true`
  (the routine reports INTERACTING, and the greeting is used up) but **discards every action it returns**, so
  the routine never fights the encounter for facing or steps.
- `release_control()` then lets the existing `interacting → false` path do the rest (RETURNING after
  `resume_delay_s`, a fresh leg if she moved off her waypoint), and calls `routine.start_cooldown()` when the
  routine has it, so she doesn't greet again at once. This is order-independent of npc-m2's merge.
  Nothing in `NpcRoutine` changes.
- **Talk override:** the actor becomes the `ui` of its own Interactable **only while an override is set**
  (`Interactable.ui` is already an injectable facade); with none set the wiring is exactly today's, so
  npc-m1's tests stay untouched. The core `Interactable`, `UI` and the handler seam don't change.
- Controlled steps run at her mover's `step_time` (npc-m2 sets 0.30). The controller waits for
  `step_finished`, never for a fixed time.
- npc-m2's one edit to this file is a line in `configure()` (the speed). The second to merge resolves any
  overlap.

### 5.3 Cooper: exactly when he follows, when he is held, how he reaches his start

| Phase | Cooper | Why |
|---|---|---|
| spawn → AVAILABLE | **Bound follower** of Emma (`setup_follow`, TrailFollow). Not held. | He trails her on her route like the puppy trails the player. |
| CONVERSATION | Still a bound follower. Emma is controlled and stands still, so he idles beside her (his idle sniff stays within his leash). Not held. | No scripted dog movement is needed to talk. |
| SETUP (Emma walks to `E`) | **Still a bound follower.** The puppy is held (§5.4), the player is locked. | His trail follows Emma's exact path, so he arrives behind her without any scripted dog steps. |
| Arrival (Emma stands on `E`) | `hold()` him (the unbinding remembers Emma's mover). Then the controller walks him to his **start cell** `C` with repeated `approach(C)` calls, each awaited on his `step_finished`, at most 4 steps and a 3 s budget. | `approach(cell)` picks a direction that strictly reduces distance, so `C` (a cell beside Emma on her player-side, 2 steps from where he trails) is reachable. |
| Start check | Verify `manhattan(puppy, Cooper) ≥ observe_min`. If he didn't arrive or the check fails, the stage is treated as blocked (§4.1 fallback). | Never start a greeting closer than the observation zone. |
| OBSERVING / GREETING / CONTEXT_DECISION | **Held**, with the lead: he may stand only on cells within `lead_reach` (2) of Emma's cell. Every move is `approach(target)` where the **target is computed inside the lead** (the allowed cell nearest the puppy to surge; the heel cell to retreat). | The lead is enforced by the targets the controller picks, because `approach` only takes a cell. |
| RESOLUTION | `release()`. His remembered leader is Emma's mover, so he is a bound follower again and walks back into her trail. Emma's `release_control()` follows. | Normal routine resumes. |

### 5.4 The puppy, and a no-swap rule that stays effective

- Normal following during OBSERVING and GREETING. It trails the player.
- **SETUP: the puppy is held** (so its idle sniff can't wander into Emma's path) and **released** when SETUP
  ends.
- **No player↔puppy swap from SETUP until the end** (OQ-D10: disable it during encounters, as 02 §5 wants).
  `swap_partner` is set again by `TrailFollow.bind` (so by `release()`, `setup_follow()` and the dog's
  scene-change handler), so clearing it once isn't enough. The controller therefore:
  1. clears the player mover's `swap_partner` right after **every** call of its own that can rebind
     (`hold`, `release`, `setup_follow`);
  2. also enforces it every frame, from a `_process` with a very low `process_priority`, so it runs before
     the player's own `_process` that polls movement;
  3. restores it in `teardown` (`swap_partner = puppy mover` if the puppy is bound to the player, else null).
- **Safe retreat with the swap off.** A backward step into the idle puppy is a turn, not a swap. The stage
  guarantees an escape (§4.1 item 4: two free steps that end farther from Emma, around the puppy), and
  **Space → End** always works. The integration test puts the puppy directly behind the player and checks that
  the player gets away from Cooper in a bounded number of moves.
- At scripted beats (the contact greeting) the puppy is `hold()`ed, moved with `approach`, and `release()`d.
- `react(kind)` shows the emote. The controller re-issues it while a state lasts, so it reads as a state and
  not a flash.

### 5.5 Distance and zones (settles OQ-D1)

- **Metric: Manhattan** between the puppy and Cooper. Grid movement is 4-directional, so one cell of distance is
  one step, and it matches the leash. **A-003 resolved.**
- Zones (tuning, spec 02 §5): observation ≥ 5, approach 3–4, close 1–2. A diagonal neighbor is Manhattan 2:
  close.
- A zone change is an event that drives the session, once per entry. Re-entering after a Step back fires it
  again.

### 5.6 No accidental contact

- Contact is a scripted resolution, never a collision: Cooper stays within his lead, and the swap is off
  (§5.4).
- Entering the close zone pauses movement at once (the second checkpoint). The player must choose to go on.
- Emma's and Cooper's cells are occupied, so nobody walks through them (D-020).
- A player who just walks away: beyond `leave_radius` (9) from Emma, the encounter ends politely with tag
  `walked_away`.

### 5.7 State machine, locks and teardown

```
AVAILABLE ──E──► CONVERSATION ──decline──► RESOLUTION(DECLINED) ──► COMPLETE
                     │
                     ├─watch/greet─► SETUP ─► OBSERVING ──end──► RESOLUTION
                     │       └─no stage─► (offer: watch here / say goodbye)
                     │                                  └───► GREETING
GREETING ◄──► CONTEXT_DECISION (checkpoints, Space menu)
GREETING ──contact / end / overwhelmed+recovered──► RESOLUTION ──► COMPLETE
```

- `SETUP` and `OBSERVING` are additions to spec 02 §4's list: SETUP is the scripted walk, OBSERVING the calm
  watching branch with free movement. Both sit inside CONVERSATION ("Suggest observing from a distance") and
  GREETING ("Initial approach") in the spec's own wording.
- **Locks.** `GameState.push_input_lock("encounter")` only during SETUP and scripted beats, popped with
  exactly what was pushed (D-018). Dialogue and choice have their own locks.
- **One `teardown(reason)`** (`completed`, `cancelled`, `scene_changed`, `world_freed`, `controller_freed`).
  Idempotent. It: pops the `"encounter"` lock if held; clears Emma's talk override and releases her control
  (guarded for a freed actor); releases Cooper and the puppy if held; restores the swap partner; releases the
  camera helper; disconnects signals. RESOLUTION is entered once, a second call is ignored.
- **Cancellation records nothing.** A scene change mid-encounter, the world freed, or the controller freed
  tears down without `record_encounter`, without stats, and without the signal.

### 5.8 Observation (Q), and what the graybox truly shows

**Graybox truth (owner correction).** What the graybox draws or does, which observation lines are tied to:

- an emote above a dog (`?` curious, `!` excited, `...` uneasy: the game's own convention from
  `behavior.json`),
- a dog taking a step toward or away from something, standing still (held), turning, following,
- the distance between the dogs, in words (far apart / a few steps apart / right next to each other),
- Emma speaking, walking, stopping, and a step back.

**Observation lines** (what Q prints) are tied to those cues. They don't claim a posture, a pose, a sound or a
leash that the graybox doesn't draw. The existing `DogController.describe()` text includes "ears back" and "tail
wagging", so the encounter's Q **does not use it**. It builds its own lines from the cue table below.

**There is no word filter** (owner decision, checkpoint 2). Neither the loader nor the dialogue tests reject text for
containing a word such as "tired", "ears" or "tail": ordinary dialogue stays natural, and future art can make more
cues true. The discipline is the cue table, focused tests of it, and the visual review.

- **Cue table** (`encounter.json`): each row is one visible state, with a `cue` that names what is drawn (the
  emote kind and/or the move) and the one line that describes exactly that. Q reads the dogs' *current* shown
  emote (`get_emote_text()`), their held action (approach / retreat / still) and the zone, finds the row, and
  prints two short lines (one for the puppy, one for Cooper) plus the distance phrase.
- **Q costs nothing**: no Energy, no Stress, no stat change, no record. Its only effect is the fact
  `observed_first` if used before the decision. Works while AVAILABLE (Emma and Cooper within `observe_range`),
  in CONVERSATION and in the greeting. It emits `Events.observe_requested` (declared, unused so far).
- **AC-6 check.** A focused test walks every observation row: the cue's emote exists in `behavior.json`, the line
  is non-empty and has no digits (spec 02 §7: no numbers or ratings). The **integration** test drives the real dogs
  to each state and checks that the displayed emote and the performed move equal the row's cue, so an observation
  can't name an emote or a move the dog doesn't show. The movie-mode review (T22) confirms by eye that each Q line
  matches the frame.
- **Space** (`actions`): the contextual menu in OBSERVING and GREETING, built from the session state (§6.2).

### 5.9 Camera

All four actors fit in the 30×17-tile view at zoom 1 once the stage is staged. The director asks
`CameraFraming.fits(points, view, 1, margin)`, and **only if the four don't fit** uses `CameraFocus.focus(points,
1)` (no zoom change, so no OQ-D7 pixel problem). It releases on resolution, on a scene change, and in `teardown`.
The helper lives under the director, outside the world, as world.md's rollback note asks. The movie-mode check
confirms reframing adds no shake (REMINDERS R3 stays deferred). If you want 2× later, it is `best_zoom(..., 2,
...)` in one place.

## 6. Mechanics (numbers are provisional, in `tuning.json`)

### 6.1 How the puppy's state changes what happens (mvp-plan §5)

Temperament decides **style**; stats decide **how readily** (spec 02 §11).

**Reaction tier**, read once on entering the approach zone: `tier = (stress ≥ 50) + (confidence ≤ 40) +
(social_comfort ≤ 40) + (energy ≤ 30)`, capped at 2.

| Tier | What the player sees (all drawn in the graybox) |
|---|---|
| 0 | An interest emote: `!` for a playful puppy, `?` for the others (temperament = style only). The puppy stays where it is. |
| 1 | `...`. The puppy stays where it is. |
| 2 | `...` and the puppy **backs up one step** (held `retreat`). |

| Stat | Effect the player can see or do differently |
|---|---|
| Social Comfort, Confidence, Stress, Energy | Each low or high value moves the tier up one, so the emote and the back-up appear earlier. Q names exactly that emote and move. |
| Tier ≥ 2 | Lowers the overwhelm limit by 1, so pushing hurts sooner. The player sees it as the puppy already backing up when they Continue. |
| Bond | high → the puppy "settles" (its `...` clears) one beat sooner after a Give them more room, shown as the emote ending earlier. |

Temperament picks only the tier 0 emote and the idle style outside the encounter. It never changes thresholds
or outcomes (a grid test).

### 6.2 Cooper and the checkpoints

Cooper's states, each with the emote and move he shows: `CALM` (held beside Emma, no emote) → `EXCITED` (`!`
and a step or two toward the puppy inside his lead, when the puppy enters the approach zone) → `PULLING` (still
`!`, at the edge of his lead while the player keeps approaching) → `SETTLED` (no emote, standing still, after Ask
Emma or Give them more room) → `GREETING` (contact, brief).

Checkpoint actions, shown only when they apply:

| Action | When | Effect |
|---|---|---|
| **Continue slowly** | at a checkpoint | resume movement. If the puppy is at tier ≥ 1 and Cooper is `EXCITED`/`PULLING`, **pressure +1**. |
| **Give them more room** (the spec's *Step Back*) | GREETING, approach/close zone, and Emma has free room behind her | **Emma leads Cooper back, and says what she is doing**: "Let's give them a little more room. Come on, Cooper, this way." She takes `step_back_cells` (2, or fewer if room runs out) steps straight away from the puppy (`control_step`), and Cooper retreats to the same heel position beside her. **The steps are interleaved**: before each of Emma's steps, the controller checks that Cooper would stay within `lead_reach` (2) of her new cell, and if not Cooper steps first. So Cooper is within the two-cell lead at every moment of the movement, never left behind and then caught up. Both **stay there** afterward: Emma remains controlled and Cooper held, so the increase is **lasting** while the player waits or walks away. Deliberately walking toward them again closes the gap naturally. Pressure −1 (min 0). Tag `stepped_back`, which means *the player gave them space* (see §6.5). |
| **Ask Emma to hold Cooper** | Cooper `EXCITED`/`PULLING` | Emma: "Easy, Cooper. Slow down." Cooper → `SETTLED`, standing still. Pressure −1. Tag `asked_owner`. |
| **End** | always in GREETING/OBSERVING | polite closing, resolution. Tag `ended_early` if there was no contact. |

*Why Emma moves, not the puppy:* a puppy-only retreat is undone by normal following as soon as the player takes
a step. Emma and Cooper are anchored (controlled and held), so their retreat can't be undone. The player's own
retreat is just walking (the stage guarantees room, §4.1 item 4). Spec 02 §6 says "Step Back — increase
separation while the puppy follows"; the puppy keeps following normally, and the separation increases. This
wording is **assumption E10** (approved by the owner as a reasonable first implementation, checkpoint 2),
reversible. If Emma has no room left behind her, the action isn't shown.

**Overwhelm:** `pressure ≥ overwhelm_limit` (3, or 2 at tier 2, never below 1) ⇒ Emma steps in at once (Give
them more room, applied automatically), the puppy shows `...` and backs up, and a **recovery** menu opens
(Give them more room again if possible / Ask Emma to pause / End). Any of them records `recovered` and ends the
escalation. The outcome is still `OVERWHELMED`, softened by the recovery (§6.4). No serious injury, ever (02 §10).

**Contact (positive path):** at the close-zone checkpoint, if the puppy's tier is 0 (or tier 1 with pressure 0 and
Cooper `SETTLED`), Continue triggers the brief scripted greeting: Cooper steps within his lead toward the puppy and
the puppy (held) takes the remaining step so they stand next to each other, `?`/`!` shows, Emma speaks, then
`POSITIVE_GREETING`. At tier 2, Continue adds pressure, and no contact happens until Cooper is `SETTLED` (never
forced).

### 6.3 Outcome selection (deterministic, in `encounter_rules.gd`)

| Situation at resolution | Outcome |
|---|---|
| Declined in conversation | `DECLINED` |
| Watched from a distance and ended (no greeting) | `CALM_OBSERVATION` |
| Greeting ended or Give-them-more-room with no unease shown and no contact | `CALM_OBSERVATION` |
| Contact happened, pressure never reached the limit | `POSITIVE_GREETING` |
| Puppy showed unease, and the player gave room, asked Emma or ended **before** the limit | `SUCCESSFUL_INTERVENTION` |
| Pressure reached the limit | `OVERWHELMED` (+ `recovered` if the recovery menu was answered) |
| Player walked beyond `leave_radius` | decided by the same table from the state they left in, plus `walked_away` |

### 6.4 Completion, consequences, tags: consistent and once only (AC-7, owner decision 2)

All stat changes happen **at resolution only**. Nothing is applied during the greeting, and the transient
"unease" and "pressure" live in the session, so an interrupted encounter can't half-apply.

One synchronous block, no `await` inside it:

1. `ok := GameState.record_encounter("emma_cooper", outcome)`. If `ok` is false (already completed) the block
   **stops here**: no flag, no stats, no signal, nothing changes.
2. Write the flag `encounter.emma_cooper.tags`.
3. `puppy.apply(deltas)` for the outcome (and `recovered` softening).
4. Only then emit `EncounterDirector.encounter_completed(id, outcome, tags)`.

So anyone holding the signal sees a fully consistent state, and anyone who didn't (a later scene, a loaded
state, day-flow) reads the **saved flag** and the encounter record directly. A completed record always has its
tags flag. A test runs the block twice and compares the whole `GameState.to_dict()` before and after the second
call. Repeat conversations after completion change no stats.

- Deltas (tuning, provisional, shaped by spec 02 §10): `POSITIVE_GREETING` confidence +4, social_comfort +5,
  bond +1, energy −4 · `CALM_OBSERVATION` confidence +2, social_comfort +1, stress −2 ·
  `SUCCESSFUL_INTERVENTION` bond +4, stress −3, confidence +1 · `OVERWHELMED` stress +8, confidence −3,
  social_comfort −3 (with `recovered`: stress +3, confidence −1, social_comfort −1, bond +1) · **`DECLINED` none
  (no penalty)**.

### 6.5 Behavior tags (S9), a fixed vocabulary of 13

`asked_questions`, `observed_first`, `declined_politely`, `watched_from_distance`, `approached_gradually`,
`noticed_discomfort`, `stepped_back`, `asked_owner`, `ended_early`, `pushed_past_discomfort`, `recovered`,
`greeted`, `walked_away`.

Derived in `encounter_rules.gd`, never typed by hand. For example: `approached_gradually` = a greeting was
accepted and no Continue was chosen while the puppy showed unease; `noticed_discomfort` = Give room, Ask Emma or
End chosen after unease was shown and before the limit; `pushed_past_discomfort` = the limit was reached;
`observed_first` = Q was used before the decision.

**`stepped_back` means giving space.** Because "Give them more room" moves Emma and Cooper and not the player,
the tag records *the player gave them more room*. The reflection must say that ("you gave them more room"), and
must never claim the player physically stepped backward. The tag keeps its S9 name.

**Respect for choosing space.** Tags are neutral facts, not scores. `declined_politely`,
`watched_from_distance`, `ended_early`, `stepped_back` and `asked_owner` are reasonable decisions, and the
published notes tell day-flow and npc-m3 to treat them that way (a boundary is never a concern, 03 §5; npc-m2
enforces it). The decline dialogue is warm on both sides. For example: Emma: "Of course! He'll be here
if you change your mind."

## 7. Listed changes outside my paths (lanes.md §6, each listed in `docs/lanes/encounter.md` and the PR)

| File | Change | Affects |
|---|---|---|
| `scripts/npc/npc_actor.gd` | S3 + the talk override, §5.2. Additive, tested in `tests/encounter/`. | npc-m2 (one line in `configure()` for speed; the second to merge resolves it). |
| `scripts/core/main.gd` | `_install_encounters()` (idempotent) adds an `EncounterDirector` child, and `get_encounter_director()` (null before `_ready`). **Order in `_ready()`:** `WindowFit.fit` → `_install_dialogue()` → `_install_npcs()` → **`_install_encounters()`** → the first `go_to`. | **opening-flow must keep this order** when it replaces `_ready()` (listed in its lane notes and in `docs/workflow/lane-prompts.md` as a request to the integrator). |
| `tests/core/test_main_boot.gd` | One new test (`…installs_the_encounter_director_while_it_lives`). Existing checks unchanged. The walkthrough injects the fresh UI into the director as it does for the NPC director. | Integrator-owned test, like npc-m1's edit. |
| `data/npcs/emma.json` | `notice_bubble` → spec 02 §8's first line. One string. | npc-m2 also edits this file (`step_time_s`), trivial to merge. |
| `docs/workflow/lanes.md` §10/§11 | API summary rows for the director, the actor additions and the final S1–S9 names (§6 step 4). | integrator-owned file, listed. |

**Why that install order.** The director connects `Events.scene_changed` in `_enter_tree`; signals run in
connection order, so being installed after `_install_npcs()` means Emma already exists when it runs. It also
finds her through `NpcDirector.get_npc("emma")`, and if she isn't there yet it retries once on the next frame
(a test covers both orders), so the contract doesn't depend on a hidden ordering.

No `project.godot` edit, no new autoload, no `class_name` (D-004, D-017). No `Events`/`GameState` change.

## 8. Docs and decisions to record (planned on this branch, flipped to active at merge)

Decisions (ids taken at commit time; a later merger renumbers, lanes.md §7):
E1 SETUP/OBSERVING states · E2 Manhattan zones, OQ-D1 and A-003 resolved · E3 `DECLINED` outcome · E4 talk override ·
E5 tags as a flag + director signal, completion order · E6 Main installs the encounter director, order · E7 no swap
from SETUP to the end, enforced each frame, OQ-D10 resolved · E8 camera: zoom 1, helper only when the actors don't
fit · E9 S8 staging (Option A, §4.1) · **E10** Give them more room = Emma leads Cooper back (lasting) · **E11** Q lines tied
to the visible cues (§5.8), no word filter · **E12** the tier cues (emote and one
backed-up step).
Assumptions: provisional numbers (like A-002), Emma's and Cooper's wording and the observation lines (spec 01 §8:
dialogue content is the design team's, so they go to you for review in the PR).
`OPEN_QUESTIONS.md`: gameplay questions raised (§12), OQ-D1/OQ-D10 moved to Resolved. `DEV_STATUS.md` and
`docs/lanes/encounter.md` before `/ship`. `GAME_DESIGN.md` untouched.

## 9. Tests (matched to the change, mvp-plan §9)

| Layer | What |
|---|---|
| Loader | Valid files load. Each broken piece (bad id, missing dialogue node, unknown tag/outcome/emote/cue, duplicate, non-numeric tuning) reports one error in `get_errors()` and skips only that part. |
| Rules (pure) | Zones at every distance 0–9. Tier from stat grids. Cooper's transitions. Pressure and the overwhelm limit. **Every branch's outcome and tag set** (decline, watch, greet-calm, greet-contact, give-room intervention, ask-owner, end early, overwhelmed, overwhelmed+recovered, walked away). Menu availability per state. Temperament changes the emote only, never the outcome (grid). |
| Once only | The completion block run twice leaves the whole `GameState.to_dict()` identical after the second run; no second signal. A completion where `record_encounter` returns false applies nothing. A completed record always has its tags flag; a fresh `GameState` built from `from_dict(to_dict())` reads the tags without any signal. **AC-7.** |
| Stage (pure) | Every Emma route waypoint on the real neighborhood map has a stage. Positions between waypoints (mid-leg, mid-step target). The five accept rules each rejected in isolation (distance, room, back room, player retreat, doors). Blocked or pinched cells give `{}`. Deterministic. |
| NPC control (S3/S4) | Control suspends the route and discards routine actions. Release resumes (RETURNING, cooldown, with and without `start_cooldown`). Steps and faces only while controlled. The override runs the encounter, clears on completion, and falls back to normal talk. npc-m1's tests stay green untouched. |
| **Integration, real `PlayerController` + real `DogController`s + the real Emma actor, fresh router/UI** (pattern `test_main_boot`) | One test class per row: |
| ↳ Staging | Emma walks the stage at her step time, Cooper trails, the puppy is held and then released, the player is locked and then unlocked. Cooper ends on `C`, 5+ from the puppy. |
| ↳ Blocked staging | An actor on the path: retry, re-plan once, then the "no suitable space" menu. Emma, Cooper and the puppy are released, the lock is popped, nothing is recorded. A fully pinched spot never starts the walk. |
| ↳ Give them more room | Cooper's distance to Emma is sampled **every frame** during the movement and never exceeds `lead_reach` (steps are interleaved). After it, the puppy–Cooper distance is greater by the cells moved, and still is after 3 s of ticking while the player walks and the puppy follows. Unavailable (hidden) when Emma has no room. |
| ↳ No swap | With the puppy released and rebound, after a scene-change handler run, and after a hold/release, the player's `swap_partner` is null at every frame where a player step could run. A step back into the idle puppy does not move it. |
| ↳ Safe retreat | With the puppy directly behind the player, the player gets 2+ cells farther from Cooper in a bounded number of moves. Space → End works at every state. |
| ↳ Restored controls | After each teardown reason (completed, cancelled, scene change, world freed, controller freed): no `"encounter"` lock, the player moves normally, the swap works again, Emma's talk override is cleared (E gives her normal dialogue), Emma resumes her route, Cooper is a bound follower of Emma, the camera is back on the player at zoom 1. |
| ↳ Scene change | A router swap mid-encounter tears down without recording, without stats, without the signal. A **failed swap (rollback)** is forced in the test and must end in **safe cancellation or safe restoration**: nothing recorded, no stat, no signal, Emma back on the grid on her routine, **Cooper back on the grid as her follower**, the puppy placed and released, no `"encounter"` lock, the player able to move and talk. Recording that Cooper stayed off the grid is a failure, not a result. |
| ↳ Branches | Each branch plays from E on Emma to its outcome with scripted input and the real UI facade. One Cooper per world, freed with it, vacating the grid. |
| Observation (AC-6) | The cue table as in §5.8. The displayed emote and the performed move equal each row's cue in the real dogs. Q changes no stat and records nothing. |
| Main | Boot smoke clean. The director is installed and freed with Main. Both install orders find Emma. |
| Manual / movie mode | A capture (`--write-movie`, scripted input) of the calm branch, the staging walk, Give them more room and the overwhelmed branch. I read the frames for emotes, Emma's walk, Cooper's start, and no new camera shake, and report. |
| Test scene | `encounter_test.tscn` reaches each branch directly (debug keys set stats/temperament, jump to a state, reload `tuning.json`). |

**First playtest (for you, after Slice A):** besides the 06 §3 questions, judge **clarity** (do the cues explain what's
happening?), **pace** (the staging, the checkpoints, how long it takes) and whether the **choices feel meaningful**
(does each option change what the puppy shows next?). Every number you might adjust is in `tuning.json`.

## 10. Risks

- **The talk override and `configure` edits touch the actor npc-m2 also edits.** Both are small and isolated.
- **Stage geometry** on a graybox with a pond, trees and fences. §4.1 uses the actual positions and has a
  fallback, and the real-map tests cover the route, mid-leg positions and the blocked cases.
- **Router rollback:** a failed `go_to` re-places only the player, persistent actors and NPC actors. Cooper is a
  `DogController` (S5), so he would come back off the grid. The stage rule keeps every door farther than
  `leave_radius` from the encounter, which makes it unlikely, but **the encounter doesn't rely on that** (owner
  decision, checkpoint 2). Two repairs, both inside encounter-owned paths: (1) the controller cancels the
  encounter the moment Emma leaves the tree (`tree_exiting`, teardown reason `world_detached`), so nothing is
  recorded and every control is restored; (2) a small helper the Cooper spawner attaches to the dog re-registers
  him on the grid beside Emma when he re-enters the tree (the way `NpcActor` does for Emma, D-038), as her bound
  follower. If that turns out to need a change in a shared contract (the router, `DogController`), the build stops
  and asks. npc-m3 (S6) inherits the helper's job when Cooper becomes an NPC-record companion.
- **Feel** (timings, thresholds, wording) is provisional and in `tuning.json`.
- **A held dog and the player's `swap_partner`** (§5.4) depend on a per-frame guard. The integration tests drive
  every rebind path I know. A new rebind path in another lane would need the guard to cover it.

## 11. Coordination with npc-m2 and npc-m3

npc-m2's design (approved 2026-11-16, `git show feat/npc-m2:docs/lanes/npc.md`) and this one are compatible:

- **Pace.** My staging walk and Step back use Emma's mover `step_time`, and the controller waits on
  `step_finished`, so her 0.30 s per tile needs nothing from me. The staging walk of up to 8 steps takes about
  2.4 s at that pace (a number I use for the lock budget in tuning).
- **Cooldown.** `release_control()` calls `routine.start_cooldown()` when it exists (npc-m2 adds it), so after the
  encounter Emma doesn't greet again at once; before npc-m2 merges, the same effect comes from the existing
  `interacting → false` path.
- **Two shared files:** `npc_actor.gd` (npc-m2 adds one line in `configure()`, I add the S3 methods and the override)
  and `data/npcs/emma.json` (npc-m2 adds `step_time_s`, I change the `notice_bubble` string). Whoever merges second
  resolves both, **keeping both changes**: their speed setting and my greeting text. I make each of my edits as small
  and separate as possible (one new block of methods, one string), I check `git diff main...feat/npc-m2` for both
  files before the final merge, and the full suite and boot smoke run again after integrating.
- **Memory.** I never import `NpcMemory` or write `GameState.npcs` (S2). npc-m3 maps my outcome and tags into
  `record_interaction` (its tags are my snake_case ids, `event_id` = `emma_cooper`) and deletes S5's file.
- **Dialogue.** The ordinary memory-aware dialogue wiring and Emma's repeat meeting are npc-m3's. My dialogue
  covers only the encounter itself.

## 12. Owner decisions (checkpoint 1, 2026-11-16) and what changed

| # | Decision | Applied in |
|---|---|---|
| 1 | S8 Option A, check actual positions including between waypoints, room for both dogs and a safe retreat, watch/end if no space, no teleport or procession | §3 step 3, §4.1, §5.4, §9 |
| 2 | Tags: flag + director signal. Readable without the signal. Emit only after record, tags and consequences agree. Repeats change nothing | §6.4, §9 |
| 3 | Talk override approved. Restore after completion, cancellation and scene changes. Document for npc-m2 | §5.2, §5.7, §11 |
| 4 | `DECLINED` approved: polite, no penalty. Respect choosing space | §3, §6.4, §6.5 |
| 5 | `_install_encounters()` approved. Document order and opening-flow requirement | §7 |
| 6 | Provisional tuning in a separate file, easy to adjust. Playtest: clarity, pace, meaningful choices | §5.1, §9 |
| fix | Cooper's setup contradiction | §5.3 |
| fix | Step back must be visible and lasting | §6.2 |
| fix | No-swap effective through hold/release/rebind, and a safe retreat | §5.4 |
| fix | Integration checks with real controllers | §9 |
| fix | Q and dialogue match the graybox | §5.8, §6.1 |
| 7 (cp 2) | "Give them more room" approved. Emma explains what is happening. Interleave Emma's and Cooper's steps so Cooper stays in the two-cell lead throughout. Test the separation persists while the player waits or walks away | §6.2, §9 |
| 8 (cp 2) | Drop the production banned-word validator. Observation text stays tied to emotes, movement and distance, with focused tests and visual review. Ordinary dialogue is not filtered | §5.8, §9 |
| 9 (cp 2) | T20's rollback must prove safe restoration or safe cancellation (no rewards, controls and actors usable), repaired inside encounter-owned paths, escalate if a shared contract must change | §10, §9 |
| 10 (cp 2) | Coordinate `npc_actor.gd` AND `data/npcs/emma.json` with npc-m2: keep their speed setting and my greeting text | §11 |
| 11 (cp 2) | `stepped_back` means giving space. The reflection must not claim the player physically stepped back | §6.5, `docs/lanes/encounter.md` |
| 12 (cp 2) | The low-Energy tier contribution and thresholds are approved as provisional playtest tuning. Zoom stays 1. The camera-shake investigation stays deferred unless it recurs | §6.1, §5.9 |
| fix | `docs/lanes/encounter.md` created, interfaces published | `docs/lanes/encounter.md` |

**Gameplay questions I'll log as open, each with a reversible assumption** (spec 01 §8 reserves them for the
design team): the tier thresholds and consequence numbers, whether contact at tier 1 needs Cooper `SETTLED`, the
`leave_radius`, and whether the spec's *Step Back* should instead move the player (E10).

## 13. Tasks

See [`progress.md`](progress.md).

## 14. As built (deviations from this design)

Written after T21, from the code and its tests. Sections 1 to 13 above are left as approved. Where they differ
from this list, the code and this list are right. Lane notes: [`docs/lanes/encounter.md`](../../lanes/encounter.md).

- **The Q builder is its own file.** `scripts/encounter/encounter_observe.gd` (a static, pure `observe(db, view)`)
  builds the lines. §5.1 had it inside the controller. The controller only collects the view (zone, each dog's
  tier or state, emote and move) and calls it.
- **Two `completed` signals.** The controller declares `completed(encounter_id, outcome, tags)` and emits it inside
  the synchronous completion block. The director declares `encounter_completed(encounter_id, outcome, tags)` and
  forwards it. Other lanes connect to the director. §5.1 listed only the director's signal.
- **Cooper's moves.** Every scripted Cooper step goes through one function (`_cooper_step`) that enforces the
  lead (`lead_reach`) and uses a BFS route over free cells (`_route_cells`), one `approach(cell)` per step.
  `approach()` alone only lowers the distance and cannot go around Emma. `Stage.find` accepts any free cell next
  to Emma as Cooper's start, so it can be on her far side from the player, and the route is what gets him there.
- **The surge never enters the close zone.** At a checkpoint Cooper's surge (at most `cooper_surge_steps`, 2) goes
  to the cell inside his lead that is nearest to the puppy but never closer than the zone allows. Only the
  scripted contact brings the dogs together.
- **Staging order.** The controller pushes the input lock and holds the puppy before Emma's staging line plays, so
  the puppy cannot wander while the line is read. The design did not fix this order.
- **The tier-2 step back happens at checkpoints.** While the player only watches (OBSERVING), a tier 2 puppy shows
  the `...` emote and takes no step. At a greeting checkpoint it also takes one step back. `staging.retreat_steps`
  in `tuning.json` is validated by the loader but not read by the controller (one step is hard-coded).
- **Camera.** The fit check is throttled to once per 0.25 s and runs only while observing, greeting or deciding.
  The margin is the tuning key `camera.fit_margin_px` (32). The `CameraFocus` helper is a child of the controller
  (not the director), and a later check that fits again releases it.
- **Rollback.** A failed router swap cancels the controller (Emma's `tree_exiting`). A `CooperKeeper` node under
  Cooper puts him back on the grid beside Emma as her bound follower, and the director waits for the swap to end
  and builds a fresh controller, so the encounter can start again. This is decision D-055. §10 only said the
  repair would stay inside the lane's paths.
- **Test scene.** `scenes/debug/encounter_test.tscn` instances the real `main.tscn`, goes to the neighborhood
  and places the player beside Emma. Keys: F6 temperament, F7 stat preset, F8 restart, F9 reload `tuning.json`. It
  has no key that jumps to a state (§9 planned one): a branch is reached by playing it, and F7 sets the tier. The key list is a
  `CanvasLayer` on layer 60. A restart (F8) while a dialogue is open leaves that dialogue open.
- **Test fixture.** `tests/encounter/encounter_fixture.gd` builds a real Main with a fresh router and UI, and frees
  Main's own `EncounterDirector` unless the test passes `keep_main_director`, so the test's director is the only
  one. The real boot path is covered once, in `test_cleanup.gd`, with `keep_main_director`.
- **Interactable busy limit.** Emma's `Interactable` stays busy while the talk override runs. If the controller is
  freed in the middle of the conversation while Emma and her world persist, that coroutine is abandoned and her
  Interactable never becomes free again (E on her does nothing). No real path reaches it today, because Main frees
  the director, Emma and the world together. `test_known_limit_freeing_the_controller_mid_conversation_...` in
  `tests/encounter/test_cleanup.gd` records the current behavior on purpose, and a repair must flip that test.
- **Menu and wording.** The opening menu has five options (two questions that drop out once asked, then three
  decisions). The UI binds number keys 1-4, so the fifth needs the arrow keys. The recovery menu's label for
  asking Emma is the data label "Ask Emma to hold Cooper". Closing lines are in `dialogue.json`
  (`emma_cooper.closing.<outcome>`), not in `encounter.json`.
- **Numbers.** The tests ran 980 passed, 0 failed (about 89 s against the 120 s alarm). Every number is still
  provisional (A-019).
