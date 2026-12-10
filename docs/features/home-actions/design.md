Plan alignment: mvp-plan @ 88919da · serves AC-1 (New Game to the end card without help), AC-2 (each temperament responds visibly differently in the first interaction) and AC-3 (the door gate hints correctly, ungated order kept) · beats 1 (prepare at home: first meeting, feeding, leash, optional play and rest; the front door) and, in T11 only, the social moments of beats 2–3 · pending: none (PD-1, PD-4 settled by specs 10 and 09). Owner authority for this polish lane: spec 11 (2026-12-08) lane 4 "VISIBLE ACTIONS AND HOME PREPARATION", the owner's art constraint of 2026-12-10 (no new artwork), and coordination reply R8 (conditions 1, 2, 6, 8).

# home-actions: home and social actions that visibly happen

Opening-lane lead. Branch `feat/home-actions`, worktree `../puppy-companion-rpg-home-actions`, from `main` d1c754e (contains spec 11 at 9ffe1c5, npc-m5 and camera-fix).
Reserved ids: D-210..D-219, A-135..A-139, OQ-D135..OQ-D139, OQ-G65..OQ-G67.
Model: claude-sonnet-5-5, effort high. Status file: `/Users/ray/dev/puppy-companion-coordination/workers/home-actions.status.md`.

## 1. Goal

The owner played the game and found that the home dialogue describes actions the sprites never perform (tumbling into a lap, chasing a
ball, spinning at the leash, eating). This lane makes the first meeting, feeding, leash attachment, toy play and rest **visibly
happen** as short sequences (about 3 to 7 seconds each, no cutscenes), and makes every narrated claim match what was shown. It also
makes the preparation path readable (meet, breakfast, leash, outside) **without enforcing an order**.

Binding constraints (read these before the design):

- **No new artwork, no art generation** (owner, 2026-12-10). Only the sheets, poses, props and animations on `main`: dogs walk, idle,
  happy, sleep (lie down), sit, uneasy; humans walk and idle; the props `prop_draft_bowl_full`, `prop_draft_hook_empty`,
  `prop_draft_ball`, `prop_draft_bone` already in `assets/props/`; the emote balloons; movement, timing, facing and simple tweens.
  A narrated action that cannot be shown with these is **reworded** (the narration never claims an unshown action). A prop that truly
  needs new pixels stops the lane with `END_STATE: NEEDS_DECISION ART_PROP <one line>`.
- **Preparation is UNORDERED** (R8 condition 6). `HomeProgress.is_ready`, the leash-first and leash-last tests stay exactly as they are.
  The guidance text suggests an order; nothing enforces one.
- **Claims match performed actions.** A blocked or cancelled sequence writes no completion fact, applies no reward and says nothing as
  if it had happened. A repeat writes nothing new.
- **Do not silently make the first-meeting menu cancellable.** It has no `cancel_next` today and keeps none.
- **No new success randomness** and no change to the encounter or petting rules.
- Specs 06 to 10 stand: temperament is assigned randomly (08), the leash clips on at collection (09), the house framing is accepted
  (10). Leash line outdoors stays (09 §1; see Q2 for the one indoor exception).

## 2. What is on screen today (verified in the code, `d1c754e`)

| Narrated line | What the sprites do today |
|---|---|
| `puppy.first_meeting` kneel / call / space and their 12 temperament reactions (tumbles into your lap, racing over and play-bows, zooms one lap and drops a sock) | Nothing. The puppy sits where `FirstSpawn` put it, held. The dialogue ends and the opening releases the hold. |
| `house.food_bowl` fill and 4 eat lines | Nothing. The bowl tile never changes; `prop_draft_bowl_full.png` is unreferenced. |
| `house.leash` take and 4 reaction lines | Nothing. The hook tile never changes (`prop_draft_hook_empty.png` unreferenced); the LeashLine is drawn outdoors only. |
| `house.toy_basket` tug / ball and 8 reaction lines | Nothing. `prop_draft_ball.png` and `prop_draft_bone.png` are unreferenced. |
| `house.bed` nap and 4 lines | Nothing. |
| The first-meeting intro says the puppy "sits across the room" | The puppy is held and standing. |

Every one of these dialogues applies its flag and stat effects **on the node the player has just chosen**, before anything is shown.

Seams available today (all read in the code): `DogController.hold/release/approach/retreat/react/get_pose/describe`,
`get_mover()` (public `GridMover.try_step/place`), `DogPath.shortest_path`, `Interactable`, `Events.dialogue_started/ended`,
`UI.play_dialogue/toast/bubble`, `GameState.push_input_lock/pop_input_lock/get_input_lock_reasons`, `Leash.attach/is_attached`,
`OpeningFlow` (owns the first-meeting hold, the goal line, `reset_for_title`, `title_shown`), `HomeProgress`, `HomeGates`,
the world's `Tiles` layer built from `ArtTileset` (props source, cells in `PROPS_CELLS`).

## 3. Design: ask, act, result

Each home interaction becomes three beats, in this order:

1. **Ask (data, existing dialogue id).** The existing intro and menu, with their Esc behaviour unchanged. A chosen option does **not**
   apply rewards any more. It records a transient **request** (`set_flag home.request`, value `"<sequence id>"`) and shows one short
   line for the player's own action ("You pour a scoop of kibble.", "You hold out a hand and stay very still."), then the dialogue ends.
2. **Act (code, `HomeActions`).** On `Events.dialogue_ended(<ask id>)` the node reads and clears the request, pushes its input lock
   `home_action`, takes the puppy's hold if nobody holds it, and plays the sequence (tick-driven, see §4). The puppy, the player's
   facing and steps, the props and the emotes do what the narration will claim.
3. **Result (data, new dialogue ids).** Only when the sequence **completes**, `HomeActions` plays the result dialogue named by the
   sequence (for example `house.food_bowl.ate`). Its first node applies the existing flag and stat effects **and the published home
   facts**, then the temperament-specific line. The line is written in the past tense about what was just shown. Then the node
   releases what it holds and pops its lock.

Consequences of this ordering, each a binding-condition answer:

- **When facts and rewards are committed:** exactly when the result dialogue's first node is entered, which happens only after the
  sequence completed, inside the same locked window. A blocked or cancelled sequence never plays the result dialogue, so it writes no
  `day1.*` flag, no stat change and no `home.*` fact.
- **Repeats:** the ask dialogue's existing variants (`already_fed`, `played`, `rested`, `again`, `already_have`) are untouched and
  create no request. `HomeActions` also refuses a request whose done flag is already true.
- **Reflection:** `scripts/day/home_facts.gd` (reflection-m2) reads the published names below. Existing `day1.*` flags keep their
  meaning and their single set-on-completion timing is now stricter than before, never looser.

Why not keep one dialogue and a "wait for the action" node: the runner applies a node's effects on entry, before the director shows
the line, so the dialogue lane would need a new deferral mechanism in `scripts/dialogue/` (a core-adjacent contract). Splitting the
graph keeps `scripts/dialogue/` untouched and the content test change is data-only.

### Published home facts (final names; reflection-m2 reads them)

Written **only** by the first node of the result dialogue (data), therefore only on completion. All values are Strings.

| Fact | Values | Written when |
|---|---|---|
| `home.first_meeting.choice` | `kneel`, `call`, `space` | the first meeting sequence completed (ids kept; the on-screen label is reworded, Q1) |
| `home.first_meeting.result` | `came_over`, `came_over_slowly`, `hesitated_then_came`, `bounded_over`, `explored_then_came` | same node; the id of the choreography that was actually shown (one id per distinct choreography, §5.1) |
| `home.fed.result` | `ate` | the feeding completed (the puppy walked to the bowl and ate) |
| `home.toy.choice` | `tug`, `ball` | the play completed |
| `home.toy.result` | `played` | same node |
| `home.rest.result` | `rested` | the nap completed |
| `home.leash.result` | `clipped` | the leash was taken from its hook and clipped on (same node that sets `day1.has_leash`; `Leash.attach()` follows when the result line ends, inside the lock) |

A test per fact proves: completed sequence writes it; a blocked, cancelled, scene-changed, returned-to-title or repeated sequence does
not. The `result` ids are pinned to the choreography by a data test (the sequence's declared `result` equals the value the result
node writes), so the fact cannot drift from what was shown.

### Hold and lock ownership (who owns what, and how it ends)

| Resource | Owner | Taken | Released |
|---|---|---|---|
| Input lock `home_action` | `HomeActions` | at `dialogue_ended(<ask id>)`, synchronously, so there is no unlocked gap | once, when the result dialogue ends, or on blocked, cancel, reset or exit; never popped if not held (checked with `get_input_lock_reasons`) |
| Input lock `dialogue` / `choice` | `UI` | by the ask menu and the result dialogue | unchanged |
| Input lock `opening_goal` | `OpeningFlow` | unchanged: `_check_goal` after the last required result dialogue | unchanged |
| The puppy's hold | the first meeting: `OpeningFlow` (`_own_hold`, unchanged). Everything else: `HomeActions` (`_own_hold`), only when the puppy was not held | at sequence start | `HomeActions` releases only a hold it took; the opening keeps releasing its own at the end of the meeting. A foreign `hold()` (encounter, NPC) cancels the sequence and the sequence never releases it |
| The bowl and hook tiles, the ball and bone sprites, the leash preview, an action pose, the Body tweens | `HomeActions` | during the sequence | restored on every end path; a scene re-entry re-applies the tiles from the flags |

Lifecycle table (each row is a test):

| Event | Behaviour |
|---|---|
| Esc in an ask menu that has `cancel_next` (food, toys, bed) | unchanged: leaves, no request, nothing happens |
| Esc in the first-meeting menu | unchanged: not cancellable |
| Esc or any key during a sequence | ignored. The pause menu cannot open while any lock is held (`PauseMenu.can_open`), exactly as during any dialogue today. Sequences are bounded (safety cap) so the lock can never stick |
| `SceneTree.paused` for any other reason | the sequence is tick-driven from `_process`, so it freezes and resumes without skipping a beat |
| Scene change | cancel: restore props, release the own hold, pop the lock, no result, no facts |
| `GameState.new_game()` clears all locks (return to title) | a sequence is live only while it owns its lock, so the next tick sees the lock gone and cancels without popping; `OpeningFlow.title_shown` also calls `HomeActions.reset()` |
| `HomeActions` or the dog freed, `Main` freed | cancel with no calls on freed nodes (validity checks on every tick) |
| Blocked (no path, refused step, safety cap) | clean up exactly as a cancel, then `UI.toast` a neutral line and let the player retry; no flag, no stat, no fact |
| Second E during a sequence | locked |
| Foreign hold taken on the puppy mid-sequence | cancel, hold left to its owner |

## 4. Mechanism

- **`HomeSequence`** (`scripts/menus/home_sequence.gd`, `RefCounted`, deterministic, no RNG, no nodes): runs a list of steps. Steps:
  `wait`, `walk` (a path computed once with `DogPath.shortest_path`, one `try_step` at a time), `face`, `pose`, `react`, `hop`,
  `bob`, `prop`, `ball`, `jiggle`, `mark`. A driver object does the effects; the sequence only sequences, so tests use a fake driver.
  `tick(dt)` returns RUNNING, DONE or BLOCKED. Cancel is a call, not a state it can reach by itself.
- **`HomeSequences`** (`scripts/menus/home_sequences.gd`) loads and validates `data/opening/home_actions.json` (sequence id,
  temperament variant, steps, `result` id, `ask` and `result` dialogue ids). It validates before any side effect, `push_error`s naming
  file and record, and keeps messages in `get_errors()` (D-027). Temperament variants are chosen from the puppy's temperament (data,
  no RNG); a missing variant falls back to `default`.
- **`HomeActions`** (`scripts/menus/home_actions.gd`, a `Node`, a child of `OpeningFlow`, MENU mode only, like `HomeGates`). Owns the
  lifecycle table above. No new autoload, no `class_name`, no edit to `project.godot`, no edit to `scripts/core/`.
- **Puppy seams** (additive, `dog_controller.gd`, listed contract changes, §7): `set_action_pose(pose) -> bool` and
  `clear_action_pose()` (held only; cleared by `release()`, a scene change and a hold transfer; no stat, grid or follow change),
  `play_hop() -> bool` (the existing hop tween for a held puppy), `play_bob(count, px) -> bool` (a short downward nudge of `Body`, for
  eating and tugging, restored on every end path). `LeashLine` gets `set_preview(bool)` (Q2).
- **Props** (additive, `assets/tiles/art_tileset.gd`, listed): two cells appended to `PROPS_CELLS` built from the **existing**
  `prop_draft_bowl_full.png` and `prop_draft_hook_empty.png`, the pieces `food_bowl_full` and `leash_hook_empty` (same logical ids,
  same solidity), and a `HomeProps` helper in `scripts/menus/` that sets the cell on the house `Tiles` layer. The ball and the bone are
  `Sprite2D` nodes using the existing PNGs, nearest filter, under the house `Actors` node, freed on every end path. The state is
  re-applied from the flags whenever the house scene is built (the hook shows empty while `day1.has_leash` is true).
- **Movement** uses the actors' public `GridMover` (`try_step`, `place`), which ignores input locks by contract (D-021, D-025), so the
  player and puppy walk during `home_action` without unlocking input.

## 5. Sequences (existing art only)

Durations are targets (tests assert upper bounds with the sequence's own safety cap). "Temperament" variants differ in **timing and
route**, which is what the sprites can show: a straight walk, a stop and a sniff, a retreat step then a return, a hop, a wide circle.

### 5.1 First meeting (`puppy.first_meeting`, AC-2)

The puppy now **sits** (action pose `sit`, held) while it waits, so the intro line "sits across the room" is true.

| Choice (label) | Player | Puppy | Result ids |
|---|---|---|---|
| `kneel` ("Hold out a hand", Q1) | turns toward the puppy and stays still | stands up and approaches by temperament: curious walks in, stops once to sniff (`?`), then closes to adjacent; cautious walks two steps, **retreats one step** (`...`, uneasy sheet), then closes; playful hops once and bounds over | `came_over` (curious, default), `hesitated_then_came` (cautious), `bounded_over` (playful) |
| `call` | turns toward the puppy, stays | curious: tilts (`?`), trots over; cautious: **hesitates** one beat then comes in short steps and sits at your feet; playful: runs, hops, sits at your feet | `came_over`, `came_over_slowly`, `bounded_over` |
| `space` | turns to face the room and stays | wanders: curious walks to a corner and back toward you; cautious watches then edges over slowly, settling beside; playful makes a wide lap and ends at your feet | `explored_then_came`, `came_over_slowly`, `bounded_over` |

Approach, hesitation, contact and retreat are distinguishable by position and pose: **approach** = steps toward the player;
**hesitation** = a stop with the uneasy sheet or the `...` balloon; **retreat** = a real step away; **contact** = adjacent, facing
the player, happy sheet and a heart balloon. Wording that cannot be shown is dropped: no "tumbles into your lap", "licks", "sock",
"play-bows", "skids". The kneel line becomes "You hold out a hand and stay very still."

### 5.2 Breakfast (`house.food_bowl`)

The player turns to the bowl; the bowl tile becomes **full**; the puppy walks to a free cell beside the bowl, faces it and **eats**
(three small bobs of `Body`, the happy sheet on the last), then the bowl becomes **empty** again. Temperament: cautious waits two beats
before approaching, playful hops once on arrival, curious pauses to sniff at the edge. Result `ate`. Wording dropped: "nudges the
bowl in a slow circle", "scattering kibble across the floor".

### 5.3 Leash (`house.leash`)

The hook tile becomes **empty**; the puppy walks to a free cell beside the player (if it is already within two cells it only turns);
the LeashLine preview shows for the clip beat (Q2); the puppy's reaction is a visible one by temperament (curious sniff and turn,
cautious steps closer, playful hop). Works with the puppy held (leash first, meeting still pending) and unheld (leash last).
Result `clipped`. Wording dropped: "spins in a happy circle" (kept only if the playful circle is shown: turns through four facings),
"jingle".

### 5.4 Toy play (`house.toy_basket`)

- **Ball:** the ball sprite appears at the player's side, **rolls** three to four cells along a free line, the puppy walks after it,
  reaches it, and the ball rolls back two cells (the puppy "noses it back") ending near the player; the puppy returns adjacent.
  Playful: a hop and a second short dash; cautious: starts a beat late, brings it partway back; curious: stops to sniff where it
  came to rest.
- **Tug:** the bone sprite sits between the player and the puppy (the puppy stands adjacent facing the player); both jiggle by one
  pixel for a few beats; the puppy hops at the end. The rope becomes "the bone toy" in the basket line and the lines.

Result `played` with choice `ball` or `tug`. The basket line "a rope, a squeaky duck and a slightly chewed ball" is reworded to what is
shown. Wording dropped: "tiny, very serious growl", "inspect the knot in the rope", "loses it, pounces again".

### 5.5 Rest (`house.bed`)

The puppy walks to the free cell beside the bed, turns through four facings (the "circles three times", shown as a visible turn), sits,
then lies down (the sleep sheet) and a `zzz` balloon appears; the player watches (stays facing). After a short hold the puppy stands
and the sequence completes; the result line is the temperament line. Result `rested`. Wording dropped: "kicks the blanket", "snores"
(replaced by what the balloon shows), "waits until you sit nearby".

### 5.6 Preparation guidance (T10)

A small, low-contrast three-line checklist in the house only (say hello, breakfast, leash), driven by `HomeProgress` flags, hidden
once all are done (replaced by one line, "Ready: the front door"), hidden during dialogue and sequences, using `MenuStyle` fonts.
It reads in the suggested order and states nothing is required first. The contextual E cue is untouched. The existing door-gate hints
stay (AC-3) and keep their unordered logic; their texts are checked against the new wording only.

### 5.7 Outdoor social readability (T11, after an audit)

The Emma and Cooper encounter and the Mrs. Wilson petting already move the puppy through the encounter lane's hooks
(`approach`, `retreat`, `react`, held states). T11 **audits first** (what is visible versus narrated, list in `docs/lanes/opening.md`),
then changes only narration or timing to match what is shown, using existing hooks, without touching the rules, outcomes, success
chances, rewards or staging. Anything that needs an encounter-rule change stops the lane with `NEEDS_DECISION`. If the audit finds the
outdoor scenes already readable, T11 closes with a note and no code.

## 6. Tests (new, plus the pinned ones that change)

New (all fresh `SceneRouter` and `UI`, budgeted awaits, `GameState` restored): `tests/opening/test_home_sequence.gd` (runner, fake driver),
`test_home_sequences_data.gd` (schema, every temperament variant, result-id consistency with the dialogue effects, durations under
the cap), `test_home_actions_lifecycle.gd` (request, lock, hold, blocked, cancel, scene change, reset, repeat, pause), per-sequence
test files for first meeting, feeding, leash, toy and rest (positions, poses, prop states, facts, once-only rewards, the unordered
combinations: leash first with the meeting pending, food first, and so on), `test_home_props.gd`, `test_home_guidance.gd`,
`tests/puppy/test_dog_action_seams.gd`, an `art_tileset` addition in `tests/art/test_art_tileset.gd` and `tests/art/test_props.gd`.
A leash-first, leash-last and food-first walk through the **real UI keyboard path** with the real sequences.

Pinned tests that must change (found by search; each changes only because effects moved from the ask node to the result dialogue and
the result id joined `HomeProgress.is_home_dialogue`): `tests/dialogue/test_content_house.gd`, `test_content_puppy.gd`,
`tests/opening/test_opening_flow.gd`, `test_first_meeting.gd`, `test_leash_attach.gd`, `test_home_progress.gd`, `test_home_gates.gd`,
`test_opening_dialogue.gd`, `test_leash_reachability.gd`, `tests/puppy/test_dog_with_dialogue.gd`, `test_puppy_m2_boot.gd`,
`test_leash.gd`, `tests/day/day_env.gd` and the day tests that drive the house dialogues, `tests/core/test_return_to_title.gd`,
`tests/world/test_world_interactables.gd`. The count and exact list are confirmed when T4 runs the suite (a failing pinned test is
edited, never skipped; none is deleted without a replacement that asserts the same behaviour).

Gates: all five CLAUDE.md groups name-verified before every commit, boot smoke when scenes or boot code change,
`export-check.sh --check-groups-only` after any new test file, every Godot run through the heavy lease.

## 7. Contract changes (to list in `docs/lanes/opening.md`, the PR body and lanes.md §10 if it changes)

All additive. None in `scripts/core/`, none in `project.godot`, no autoload.

1. `scripts/puppy/dog_controller.gd`: `set_action_pose`, `clear_action_pose`, `play_hop`, `play_bob` (puppy lane, listed by the coordinator).
2. `scripts/puppy/leash_line.gd` + `dog_controller.gd`: `set_preview(bool)` (Q2).
3. `assets/tiles/art_tileset.gd`: two prop cells and pieces from existing PNGs (art lane path, listed by the coordinator; `art-quality` does not edit this file, checked with `git diff main...origin/feat/art-quality`, so no overlap).
4. `data/dialogue/house.json`, `data/dialogue/puppy.json`: ask/result split, reworded narration (dialogue data, listed).
5. New data folder `data/opening/` (`home_actions.json`), opening-owned.
6. New dialogue ids (the result dialogues), the transient flag `home.request`, and the published `home.*` facts.
7. `HomeProgress.is_home_dialogue` and `OpeningFlow` (meeting end and attach move to the result dialogue ids).

## 8. Risks and how they are covered

- **A sequence that cannot finish leaves the player stuck.** Every sequence has a safety cap; BLOCKED cleans up and toasts; the lock is
  popped once on every path (lifecycle tests, including `new_game()` clearing locks mid-sequence).
- **The puppy cannot reach its cell** (player or furniture in the way). Targets are computed from free cells with `DogPath`; the
  player's cell and door cells are avoided; blocked is a retryable outcome, never a claim. Data test over every player-adjacent cell
  of each prop.
- **Pixel crispness.** No scaling tweens and no rotation; the motion is whole-cell steps, 1 to 3 px Body nudges, facing changes and
  sheet poses. Nearest filter on the ball and bone sprites.
- **Art lane overlap.** `art-quality` edits `assets/actors/visual.gd` and the sheets; this lane only reads pose names (`sit`, `lie_down`,
  `happy`, `uneasy`) and does not edit `assets/actors/`. A change in the sheet format after L3 merges is re-checked at the phase
  boundary.
- **Dialogue split hides a wrong claim.** A data test pairs each sequence variant with its result node and fails if the `result` id,
  choice or temperament differ.
- **Time added to the first minute.** Sequences are capped at 8 s each (about 30 s for a full preparation); each is skippable only by
  finishing, by design (modest, not cutscenes).

## 9. Decisions requested from the coordination reviewer (with the default I will build unless told otherwise)

- **Q1 Kneel.** There is no crouch art. Default: keep the option id `kneel` and the fact value, reword the label to "Hold out a hand"
  and the narration to match (the player turns and stays still). Rejected: a squash tween (non-integer scaling breaks crisp pixels,
  and "kneel" would still be claimed on an upright sprite).
- **Q2 Leash visibility.** Spec 09 says the line is outdoors. Default: a **preview** of the line during the clip beat indoors only
  (`set_preview`), hidden again afterwards; the persistent rule stays outdoors. Alternative: show it indoors after attachment
  (changes the puppy lane's pinned behaviour).
- **Q3 Listed paths.** Confirm the edits outside the opening lane in §7 (puppy additive seams, `art_tileset.gd` prop cells from existing PNGs,
  `data/dialogue/*`).
- **Q4 Dialogue contract.** Confirm the ask/result split and the new result dialogue ids (§3). Effects, once-only variants and stat
  numbers are unchanged; only their timing moves to completion.
- **Q5 Scope of T11.** Confirm the outdoor social work is an audit with narrow narration/timing changes, and that an encounter-rule
  change is out of scope for this lane.
- **Q6 Props.** The existing draft ball and bone count as "existing props" (no `ART_PROP` stop). The rope in the narration becomes the bone.
- **Q7 Pause.** Sequences hold an input lock, so the pause menu is unavailable during them, as during every dialogue today.
  Confirm that is acceptable for "preserve pause behaviour".

## 10. Out of scope

New art, sheets, frames, poses or props; the outdoor `kneel()` toast wording (puppy lane, outdoors; listed in OQ-D136 as a follow-up);
reflection content (L5 reads the facts); camera; NPC routes; audio changes; save/load; new stats, rewards or currency.
