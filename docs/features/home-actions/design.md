Plan alignment: mvp-plan @ 88919da · serves AC-1 (New Game to the end card without help), AC-2 (each temperament responds visibly differently in the first interaction) and AC-3 (the door gate hints correctly, ungated order kept) · beats 1 (prepare at home: first meeting, feeding, leash, optional play and rest; the front door) and, in T11 only, the social moments of beats 2–3 · pending: none (PD-1, PD-4 settled by specs 10 and 09). Owner authority for this polish lane: spec 11 (2026-12-08) lane 4 "VISIBLE ACTIONS AND HOME PREPARATION", the owner's art constraint of 2026-12-10 (no new artwork, art lane stopped), and coordination replies R8 (conditions 1, 2, 6, 8) and R9e (conditions 1 to 7, binding, folded in below).

# home-actions: home and social actions that visibly happen

Opening-lane lead. Branch `feat/home-actions`, worktree `../puppy-companion-rpg-home-actions`. Amended 2026-12-10 after R9e; main merged to `400ed28` (reflection-m2 PR #23 is in; art PR #24 is about to merge and is re-checked at the phase boundary).
Reserved ids: D-210..D-219, A-135..A-139, OQ-D135..OQ-D139, OQ-G65..OQ-G67.
Model: claude-sonnet-5-5, effort high. Status file: `/Users/ray/dev/puppy-companion-coordination/workers/home-actions.status.md`.

## 1. Goal and binding constraints

The owner found that the home dialogue narrates actions the sprites never perform. This lane makes the first meeting, feeding, leash
attachment, toy play and rest **visibly happen** as short sequences (about 3 to 7 seconds, capped at 8 s each, no cutscenes), and every
narrated claim matches what is shown. It also makes the preparation path readable without enforcing an order.

- **Existing art only** (owner, 2026-12-10; art lane stopped; no new pixels, frames, generators, sourcing or art-lane pose-request API).
  Available: dog sheets walk, idle, happy, sleep (lie down), sit, uneasy; human walk and idle; the props `prop_draft_bowl_full`,
  `prop_draft_hook_empty`, `prop_draft_ball`, `prop_draft_bone` (all on `main`); the emote balloons; steps, timing, facing, whole-pixel
  Body nudges. A narration that cannot be shown is **reworded to the actual movement or pose**. A truly missing prop is
  `END_STATE: NEEDS_DECISION ART_PROP <line>`, never drawn.
- **Preparation is UNORDERED** (R8 condition 6). `HomeProgress.is_ready` and the leash-first and leash-last tests are unchanged. Guidance
  suggests an order; nothing enforces one. The first-meeting menu stays non-cancellable (no `cancel_next`).
- **Claims match performed actions.** Pre-commit blocked or cancelled runs write no completion fact and apply no reward. After a genuinely
  completed commit, an interruption preserves that once-only result. A repeat writes nothing new. A reset into a new session never writes
  old-game facts.
- **No new success randomness**, no change to encounter or petting rules (T11 is an audit first).
- Specs 06 to 10 stand. `Leash` stays the sole writer of `leash.attached` and `OpeningFlow` its caller (spec 09 §2 to 3). The persistent leash line
  stays outdoors only; only a clip-beat preview indoors (R9e Q2).

## 2. What is on screen today (verified in the code)

| Narrated line | What the sprites do today |
|---|---|
| `puppy.first_meeting` three choices and their 12 temperament reactions | Nothing. The puppy is held and standing where `FirstSpawn` put it. |
| `house.food_bowl` fill and 4 eat lines | Nothing. `prop_draft_bowl_full.png` is unreferenced. |
| `house.leash` take and 4 reaction lines | Nothing. `prop_draft_hook_empty.png` is unreferenced; the LeashLine is drawn outdoors only. |
| `house.toy_basket` tug / ball and 8 lines | Nothing. `prop_draft_ball.png` and `prop_draft_bone.png` are unreferenced. |
| `house.bed` nap and 4 lines | Nothing. |
| First-meeting intro "sits across the room" | The puppy is held and standing. |

Every one of these dialogues applies its flag and stat effects on the node the player has just chosen, before anything is shown.

Seams available today (read in the code): `DogController.hold/release/approach/retreat/react/get_pose`, `get_mover()` (`GridMover.try_step/place`),
`DogPath.shortest_path`, `Interactable`, `Events.dialogue_started/ended`, `UI.play_dialogue/toast/bubble/is_dialogue_open`,
`GameState.push_input_lock/pop_input_lock/get_input_lock_reasons`, `Leash.attach/is_attached`, `OpeningFlow`, `HomeProgress`, `HomeGates`, the world's
`Tiles` layer built from `ArtTileset`, `scripts/day/home_facts.gd` (reflection-m2, merged: today it reads only the five `day1.*` flags and consumes
my names later; I never edit it).

## 3. Design: ask, act, result

1. **Ask (data, existing dialogue id).** The existing intro and menu, Esc behaviour unchanged. A chosen option applies no reward. It records a
   transient request (`set_flag home.request`, value `"<sequence id>"`) and shows one short **acknowledgement line** about what the player is
   about to do, then the dialogue ends.
2. **Act (code, `HomeActions`).** A tick-driven sequence (§4) on real collision-respecting steps.
3. **Commit and result.** One synchronous, non-yielding **commit block** (§3.1). Only after it succeeds is the completed-result text presented.

### 3.1 The completion boundary (one rule for every sequence)

`HomeActions._commit()` runs in a single synchronous block with no yield. In order: (a) re-validate: same session and run id, phase is ACTING
(not COMMITTING or later), the `home_action` lock is still ours, the hold lease is valid (§4.2), the done flag is not already true, no other
dialogue is open, the result dialogue exists in the DB; (b) apply the effects; (c) verify them (the done flag and the published facts read back as
Bool true / the expected String); (d) set phase COMMITTED. Any failure in (a) to (c) rolls back what (b) changed in this block and ends the run as
BLOCKED. Only after (d) does the result text start. Therefore:

- **Before (d):** a blocked, cancelled, scene-changed, reset or lease-lost run wrote nothing (the cleared request aside) and rewarded nothing.
- **After (d):** the result is real and once-only. Interruption during the result text (scene change, reset, dialogue closed) does not undo it and
  cannot replay it, because the ask dialogue's done variants and the done-flag guard start no second run. Cleanup still runs (hold, lock, sprites).
- **Duplicate and stale entry:** a phase machine (IDLE, ACTING, COMMITTING, COMMITTED, CLEANUP) rejects a second `_commit()` and any callback whose
  run id differs from the current one (a re-entrant `dialogue_ended` of the result id, a coroutine resumed after a reset, a stale tick).
- **Reset into a new session:** a session counter bumps on `title_shown`; `GameState.new_game()` clears all locks, so a run that no longer owns its lock
  is dead and its commit refuses. A run from an old session cannot write into the new game.

**Data-effect sequences (meeting, feeding, toys, rest).** Step (b) is: start the result dialogue un-awaited (`UI.play_dialogue`); the dialogue runner
applies the first node's effects synchronously on `start()` (the existing flags and stat numbers, plus the published `home.*` facts); step (c) reads
them back before HomeActions awaits the dialogue's end. The result dialogue's text is written about what was just shown.

**Leash (R9e condition 1), one coherent ordering.** The ask line is "You reach for the leash." Then the action: the hook tile shows empty, the puppy
walks beside the player, and an **action-owned temporary preview** of the leash line shows (§4.3: it does not assert the attached state, it is not
persistent, it is invalid once the lease ends). Then the commit block is **`OpeningFlow.commit_leash_clip()`** (the opening stays the caller, the lease/
guards above apply): set `day1.has_leash` Bool true (only if not already), call `Leash.attach()`, verify `Leash.is_attached()` and `day1.has_leash`, then
write `home.leash.result = "clipped"`. If the verification fails the block restores the collected flag it just set and the run is BLOCKED (never
collected-but-unattached). Then the preview ends and the result text (the temperament reaction, no effects) is presented. `leash.attached` is written
only by `Leash.attach()`, and only inside the commit block. Interruption before the clip: hook restored, nothing written. At the commit boundary: all or
nothing. During the result text: attachment and the fact stay; a second E shows `already_have` and starts nothing.

### 3.2 Published home facts (final names, written only by the commit block)

| Fact | Values | Meaning (published to reflection) |
|---|---|---|
| `home.first_meeting.choice` | `kneel`, `call`, `space` | **`kneel` is a legacy id.** Display meaning now: the player turned toward the puppy and waited quietly. `call`: the player called the puppy's name (speech bubble). `space`: the player turned aside and gave the puppy room. |
| `home.first_meeting.result` | `came_over`, `came_over_slowly`, `hesitated_then_came`, `came_over_with_hop`, `explored_then_came` | the movement the puppy actually showed (one id per distinct choreography, §5.1) |
| `home.fed.result` | `ate` | the puppy walked to the bowl and ate until it was empty |
| `home.toy.choice` / `home.toy.result` | `tug` or `ball` / `played` | the toy used and that the play happened |
| `home.rest.result` | `rested` | the puppy walked to the bed, turned, lay down and slept |
| `home.leash.result` | `clipped` | the leash was taken from its hook and attached (`leash.attached` true) |

Written only inside the commit block, so only on completion. A data test pairs every sequence variant with its result node (same `result` id,
choice and temperament) so a fact cannot drift from the choreography. `scripts/day/home_facts.gd` stays reflection-owned; the coordinator relays these
names for reflection T10.

### 3.3 Hold and lock ownership

| Resource | Owner | Taken | Released or cleared |
|---|---|---|---|
| Input lock `home_action` | `HomeActions`, **pre-armed**: pushed on `dialogue_started` of an ask id, so the dialogue lock and ours overlap and no listener order can open a gap | at the ask's start | popped once: at `dialogue_ended` of the ask if no request was recorded (Esc, repeat variants, cancel), otherwise at the end of cleanup after the result text; always only if it is still held |
| Input locks `dialogue`, `choice` | `UI` | ask menu, result dialogue | unchanged |
| `opening_goal` | `OpeningFlow` | after the last required result dialogue | unchanged |
| The puppy's hold | see §4.2: the opening's own hold (first meeting, unchanged) or a hold **lease** | start of the run | the run releases only what its lease owns; a borrowed opening hold is never released by an action |
| Action pose, Body hop and bob, leash preview | `HomeActions` through the lease | during the run | cleared by lease release, lease invalidation, scene change, tree exit, release |
| Bowl and hook tiles, ball and bone sprites | `HomeActions` (`HomeProps`) | during the run | **by outcome**: failed or uncommitted run restores its snapshot (hook hanging, bowl empty); a committed leash leaves the hook empty and every later house entry derives it from `day1.has_leash`; a finished meal leaves the bowl empty; ephemeral sprites (ball, bone) are always freed |

Lifecycle table (each row a test):

| Event | Behaviour |
|---|---|
| Esc in an ask menu with `cancel_next` (food, toys, bed) | unchanged: leaves, no request, lock popped at `dialogue_ended` |
| Esc in the first-meeting menu | unchanged: not cancellable |
| Any key during a sequence | ignored; the pause menu cannot open while any lock is held (`PauseMenu.can_open`), as during any dialogue today. Sequences are bounded by a safety cap |
| `SceneTree.paused` by any other route | **sequencing, Body nudges, preview and ball motion all freeze** and resume without skipping: everything is tick-driven from `_process` or is a Tween created on a node (pause-bound), never a `SceneTreeTimer` or an unbound tween. Tested with pausing mid-run |
| Scene change | cancel: restore the snapshot, release the lease, clear pose and sprites, pop the lock; no result, no facts |
| `GameState.new_game()` (clears all locks) or `title_shown` (second New Game) | the run is dead (lock gone) and cleaned up on the next tick or at once by `reset()` (no pop of a lock not held); the session bump makes every stale callback inert; props are re-derived from the new flags |
| `HomeActions`, the dog or Main freed, dog detached | lease invalid, no call on a freed node (validity checks), sprites freed in `_exit_tree` |
| Blocked (no path, refused step, lost lease, cap) | clean up as a cancel, toast a neutral line ("Not right now."), the player can retry; nothing written |
| Foreign `hold()`, release or takeover mid-run | the lease is invalid; the run cancels; the hold is left to its new owner |
| Second E during a run | locked |

## 4. Mechanism

### 4.1 Pieces

- **`HomeSequence`** (`scripts/menus/home_sequence.gd`, `RefCounted`, deterministic, no RNG): runs steps `wait`, `walk`, `face`, `pose`, `react`, `hop`,
  `bob`, `prop`, `ball`, `jiggle`, `bubble`, `mark` against an injected driver. `tick(dt)` returns RUNNING, DONE or BLOCKED; `cancel()` ends it with no DONE.
- **`HomeSequences`** (`scripts/menus/home_sequences.gd`) loads and validates `data/opening/home_actions.json` before any side effect (D-027): ops, targets,
  `result` ids, ask and result dialogue ids, temperament variants (data, no RNG, a `default`), durations against the cap.
- **`HomeActions`** (`scripts/menus/home_actions.gd`, a `Node`): the lifecycle of §3, the commit block, the real driver (`HomeDriver`, below). **Production
  uses the real driver**; a fixture shortcut `fixture_instant` exists only as an explicitly named test switch (default false; a production-path test
  asserts it false and that the real driver ran).
- **`HomeDriver`** moves the actors with real collision-respecting steps only: walking is `GridMover.try_step` along a `DogPath.shortest_path` computed against
  live occupancy (re-planned once on a refused step, then BLOCKED); **no `GridMover.place` to a different cell, ever**. Turning in place uses the controller's
  own-cell facing helper (a same-cell facing change). The player turns and steps through its public `GridMover` (which ignores input locks by contract).
- **`HomeProps`** (`scripts/menus/home_props.gd`): bowl and hook tile states on the house `Tiles` layer, ball and bone `Sprite2D` nodes from the existing PNGs
  (nearest filter, no scaling or rotation), moved cell by cell through free cells by tick.

### 4.2 Hold lease seam (R9e condition 2; additive to `dog_controller.gd`, no new behaviour system)

Why: today `hold()` is a no-op when already held, and a boolean `is_held()` cannot tell whose hold it is. Additive API:

- `get_hold_generation() -> int`: a counter bumped on every hold transition (free to held, held to released, owner transfer, scene-change release) **and on
  every `hold()` call that arrives while the puppy is already held** (the foreign touch is detectable; the call's behaviour is unchanged, still a no-op).
- `acquire_hold_lease(borrow_generation: int = -1) -> int`: returns a token greater than 0 or 0. Unheld puppy: takes the hold as a new internal owner
  `action` (same machinery as `discovery` and `homecoming`: scene change releases it, a foreign `hold()` transfers it and invalidates the lease) and returns a
  token. Held puppy: succeeds **only** when `borrow_generation` equals the current generation, meaning the caller was told by the holder (the opening, which
  records `get_hold_generation()` right after its own `hold()`) that this exact hold is borrowable; it returns a **borrowed** token that owns no hold. Any other
  held state (an encounter's hold, a foreign hold, a touched generation) returns 0: the run does not start (BLOCKED, retry).
- `hold_lease_valid(token) -> bool`: the token is current, the generation is the one captured, the puppy is held and in the tree.
- `release_hold_lease(token) -> bool`: ends the lease; clears the action pose, hop and bob; releases the hold **only if the lease owns it** (not borrowed) and is
  still valid. An invalid or borrowed token never releases anything.
- `set_action_pose(pose) -> bool`, `clear_action_pose()`, `play_hop() -> bool`, `play_bob(count, px) -> bool`: held only; whole pixels, restored exactly; all
  cleared by a generation bump, release, scene change, tree exit and a second call. No private field is read or written from outside the controller.
- The opening records `_hold_gen` after its `hold()` and uses `set_action_pose("sit")` for the waiting puppy; it keeps releasing its own hold at the end of the
  **completed** meeting, now retargeted to the **result** dialogue's end (not the ask's end), so the opening hold is never released on an ask end.

Tests: foreign hold before start (refused), during movement (lease invalid, run cancels, hold kept by the foreign owner), immediately before the commit (the
re-validation refuses), a second `hold()` while already held (generation bump invalidates), an opening-held leash-first run (borrowed lease; the puppy stays
held by the opening afterwards), cancellation followed by retry (fresh lease, clean state), release with a stale token (no effect).

### 4.3 Other additive puppy and art seams

- `LeashLine.set_preview(token, bool)` (via the controller): while a valid action lease sets it, the line is visible **indoors regardless of the attached
  flag** and never asserts attachment; it clears on lease end, invalidation, scene change and tree exit. The persistent rule (attached and outdoors) is
  unchanged and `tests/puppy/test_leash_line.gd` passes unmodified.
- `assets/tiles/art_tileset.gd`: two cells appended to `PROPS_CELLS` (`food_bowl_full`, `leash_hook_empty`) from the **existing** PNGs, same logical ids and solidity.

### 4.4 QUICK, debug and test paths (R9e condition 3)

The ask dialogues are shared by every mode, so an executor must exist in every mode. **Proposed Main edit, for explicit approval (not silently authorized):**
in `scripts/core/main.gd`, inside the opening lane's `_ready()` boot body, one new line `_install_home_actions()` placed after `_install_encounters()` and before the
mode branch (so QUICK and MENU both get it), the method itself (about 12 lines: creates a `HomeActions` child with `router`, `ui`, `dog = _puppy`, the dialogue
director's DB, and in MENU `opening = _opening` and the leash committer), a `get_home_actions()` getter, and `tests/core/test_main_boot.gd` updated to pin the
child. It adds no autoload, signal or injectable and changes no existing name. Justification: `HomeGates` lives under the MENU-only `OpeningFlow` because only
MENU has a gate, but the dialogues are shared; installing the executor under Main is the smallest edit that leaves no mode with an unfinished ask. In QUICK
(debug quick-start, no OpeningFlow) `HomeActions` runs the same real sequences and uses a small static helper `LeashCommit` for the same commit block; MENU
injects `OpeningFlow.commit_leash_clip` so the opening stays the caller of `Leash.attach()`. If this edit is not approved the fallback is `HomeActions` under
`OpeningFlow` plus an explicit, documented QUICK degradation: the ask dialogues would then need a QUICK-only data variant, which I consider worse; I will stop
with `NEEDS_DECISION` rather than choose it.

Tests that boot Main in QUICK and drive a house dialogue await the real sequence (budgeted) or set `fixture_instant` explicitly; each such test says so in its name.

### 4.5 Signal listener order (R9e condition 6)

`UI` pops its `dialogue` lock before it emits `dialogue_ended`. The design removes the dependence on listener order: `HomeActions` pre-arms `home_action` at
`dialogue_started` (so the lock never lapses), and at `dialogue_ended` it only decides between continue (request present: start the run in the same call
stack, exactly once, guarded by the run id) and clean up (no request). Tests connect a probe listener **before** and **after** `HomeActions` and assert in
both orders: the lock set contains `home_action` after the emission, the run started exactly once, no player step began during the emission, and a
re-entrant `dialogue_ended` of the result id does not start or commit twice.

## 5. Sequences (existing art only; wording is what the sprites show)

Targets, not guarantees: 3 to 7 s each, safety cap 8 s. Temperament variants differ in **route and timing** (a straight walk, a stop, a step back, a hop, a
turn on the spot, a wide walk around the room), which is what the sprites can show.

### 5.1 First meeting

The waiting puppy **sits** (`set_action_pose("sit")`, held) so "sits across the room" is true. Labels and acknowledgement lines (menu has no cancel):

| Option (id) | Menu label | Ack line | Player | Puppy by temperament | Result ids |
|---|---|---|---|---|---|
| `kneel` (legacy id) | "Stay still" | "You turn toward {puppy} and wait quietly." | turns toward the puppy, stays | curious: walks in, stops once with `?`, closes to adjacent; cautious: two steps, **one real step back** (`...`, uneasy sheet), then closes slowly; playful: one hop, walks over | `came_over`, `hesitated_then_came`, `came_over_with_hop` |
| `call` | "Call {puppy} over" | "You call {puppy}'s name." (a speech bubble over the player: "{puppy}!") | turns toward the puppy, bubble, stays | curious: `?`, walks over; cautious: a beat of hesitation then short steps and sits at your feet; playful: hop, walks over, sits at your feet | `came_over`, `came_over_slowly`, `came_over_with_hop` |
| `space` | "Give {puppy} some space" | "You turn aside and give {puppy} room." | turns to face away from the puppy, stays | curious: walks to the room's far side and back toward you; cautious: watches (sits), then edges over slowly; playful: a wide walk around the room, ends beside you | `explored_then_came`, `came_over_slowly`, `explored_then_came` |

Beats: **approach** = steps that reduce the distance; **hesitation** = a stop with the uneasy sheet or `...`; **retreat** = a real step away; **contact** =
adjacent, facing the player, the happy sheet and a heart balloon (it is **proximity and a friendly response, not touch**). Result texts say "walks over",
"stops", "steps back", "comes close and looks up at you", "hops once", never "lap", "lick", "nose in your palm", "bounds", "races", "play-bow", "sock",
"curls up against your leg".

### 5.2 Breakfast

Ack: "You reach for the kibble." The bowl tile becomes **full**; the puppy walks (real steps) to a free cell beside the bowl, faces it and **bobs three times**
(the happy sheet on the last); the bowl becomes **empty**. Cautious waits two beats, playful hops once on arrival, curious stops once with `?`. Result text:
"{puppy} walks to the bowl and eats until it is empty." (variants add the shown difference only.) Fact `ate`.

### 5.3 Leash

Ordering in §3.1. Temperament reactions after the clip are movement only: curious turns once toward the leash side, cautious steps one cell closer, playful
hops once, default nothing. Result text: "{puppy} stays close beside you with the leash on." Works with the puppy held by the opening (leash first) and unheld.

### 5.4 Toy play

- **Ball:** ack "You take out the ball." The ball sprite appears at the player's side and **rolls** along a free line of at least three cells (east, north, west,
  south order; none free = BLOCKED, retryable); the puppy walks after it, reaches it, the ball rolls back two cells toward the player and the puppy walks back.
  Playful hops at the reach; cautious starts a beat late; curious stops once with `?` where the ball stops. Text: "{puppy} runs after the ball ... " is **not** used
  unless pace differs from walking, so: "{puppy} goes after the ball and brings it back toward you." Only if the driver's pace actually differs does a variant say "hurries".
- **Tug:** ack "You take out the bone toy." The bone sprite sits between you and the puppy; both nudge one pixel a few times; the puppy hops at the end.
  Text: "You and {puppy} pull on the bone toy for a while." The rope, the duck and the growl are gone.

Facts: `home.toy.choice = tug|ball`, `home.toy.result = played`.

### 5.5 Rest

Ack: "You point {puppy} to its bed." (the puppy then walks there.) The puppy walks to the free cell beside the bed, **turns through four facings** (text: "turns around
on the spot", not "circles three times"), sits, lies down (sleep sheet) with a `zzz` balloon, then stands. Text: "{puppy} turns around, lies down and falls asleep."
Cautious and playful differ by an extra beat or hop before lying down. Fact `rested`.

### 5.6 Preparation guidance (T10)

A small low-contrast three-line checklist in the house only (say hello, breakfast, leash), driven by `HomeProgress` flags in any order, one line "Ready: the
front door" when `is_ready`, hidden outdoors, during dialogue and sequences, on the title. Says nothing is required first. The interact cue and the door-gate
hints are untouched (AC-3). No input, no flag write.

### 5.7 Outdoor social readability (T11: audit first)

Audit table first (narrated outcome versus what the sprites do, per Emma/Cooper and Mrs. Wilson branch) in `docs/lanes/opening.md`, **listing the exact narration
and timing data files** before any edit. Edit only strings or timings already in data; rules, outcomes, rewards, memory, cooldowns and staging stay
byte-identical (tested). A required behaviour change is `NEEDS_DECISION`.

## 6. Tests and test migration

New: `tests/opening/test_home_sequence.gd`, `test_home_sequences_data.gd`, `test_home_actions_lifecycle.gd` (the §3.3 table, both listener orders, pause freezing
body and props, new-session no-write, duplicate/stale commit), `test_home_leash_commit.gd` (before the clip, at the commit boundary, during result text, leash first
with the opening holding the puppy), `test_home_feeding.gd`, `test_home_first_meeting.gd`, `test_home_toy.gd`, `test_home_rest.gd`, `test_home_props.gd`,
`test_home_guidance.gd`, `test_home_prep_flow.gd` (real UI keyboard path), `tests/puppy/test_dog_hold_lease.gd`, `tests/puppy/test_dog_action_seams.gd`, additions to
`tests/art/test_art_tileset.gd`, `tests/art/test_props.gd`, `tests/core/test_main_boot.gd`.

**Migration of pinned tests (R9e condition 6).** Every affected test is edited so that its **original semantic assertion is preserved** (what it proved:
once-only flag, stat numbers, temperament reaction differs, leash attached after collection, goal line after the last item, gate hints, hold given back, ...).
`docs/features/home-actions/test-mapping.md` lists every affected test method with the original assertion, and one of: **kept** (unchanged), **adapted**
(same assertion, now through the ask then await the real sequence or the explicit fixture), **replaced** (assertion re-proved by a named new test). Nothing is
deleted without that line. The list is created at T4 from a full-suite failure scan and extended whenever a task touches a pinned test. Known set:
`tests/dialogue/test_content_house.gd`, `test_content_puppy.gd`, `test_scene_dialogue.gd`, `test_dialogue_rules.gd` (only if it references the ids),
`tests/opening/test_opening_flow.gd`, `test_first_meeting.gd`, `test_leash_attach.gd`, `test_leash_reachability.gd`, `test_home_progress.gd`,
`test_home_gates.gd`, `test_opening_dialogue.gd`, `test_pause_menu.gd`, `test_cue_integration.gd`, `tests/puppy/test_dog_with_dialogue.gd`, `test_puppy_m2_boot.gd`,
`test_leash.gd`, `test_dog_kneel.gd`, `test_dog_discovery.gd`, `test_dog_encounter_suspension.gd`, `tests/day/day_env.gd` and `test_opening_reset.gd`,
`test_day_flow_finish.gd`, `tests/core/test_return_to_title.gd`, `test_interactable.gd`, `test_interact_cue.gd`, `tests/world/test_world_interactables.gd`,
`tests/fixtures/opening/house_other_entries.json`.

**Group budget (R9e condition 7).** Group 4 (`tests/opening/`) was about 67 s on an idle machine; real-time sequence scenarios can break the 120 s cap. T0
measures all five groups on this branch before any new test, records them, and T1 onward re-measure at each commit gate. If group 4's measured time plus the
projected new scenarios exceeds about 90 s, the lane makes a **coordinated minimal group split**: group 4 becomes two groups of full `.gd` paths (no bare
prefixes) with exact file coverage, edited together in `docs/workflow/export-check.sh` (`GROUPS_LIST`), the CLAUDE.md commands table, README's commands, and the
pinned `tests/core/test_export_presets.gd` expectations and `docs/workflow/suite_groups.py` if they pin the count; `--check-groups-only` must pass; every group
shows `N passed, 0 failed` with N > 0; no zero-test pass, no timeout pass. These are integrator-owned files; the split is listed in the PR and needs the
coordinator's approval at that point (it is asked for in the T0 note, not assumed).

Gates every commit: the (five or six) groups name-verified, boot smoke when scenes or boot code change, `--check-groups-only` after a new test file, all
Godot runs through the heavy lease.

## 7. Contract changes (all additive; listed in `docs/lanes/opening.md`, the PR body and, where an API summary line changes, `lanes.md` §10)

1. `scripts/puppy/dog_controller.gd`: `get_hold_generation`, `acquire_hold_lease`, `hold_lease_valid`, `release_hold_lease`, `set_action_pose`, `clear_action_pose`,
   `play_hop`, `play_bob`, the internal owner `action`, and the generation bump on a `hold()` that arrives while already held (behaviour of `hold()` unchanged).
2. `scripts/puppy/leash_line.gd` and the controller: the lease-owned `set_preview`.
3. `assets/tiles/art_tileset.gd`: two prop cells and pieces from existing PNGs (`art-quality` does not touch it; re-checked after PR #24).
4. `data/dialogue/house.json`, `puppy.json`: ask/result split, reworded narration; new result dialogue ids; transient flag `home.request`; the published `home.*` facts.
5. New data folder `data/opening/`.
6. `scripts/menus/`: `OpeningFlow` (records the hold generation, retargets meeting-end and the leash commit to `commit_leash_clip`, `is_home_dialogue` includes result ids).
7. **For explicit approval:** `scripts/core/main.gd` (`_install_home_actions()` in the opening-owned boot body, `get_home_actions()`), `tests/core/test_main_boot.gd`.
8. **Conditional, for explicit approval at the time:** the integrator group split of §6 (`export-check.sh`, CLAUDE.md, README, pinned group tests).

## 8. Risks

- A run that cannot finish: the cap, BLOCKED cleanup and one-pop-per-lock are tested on every exit path, including `new_game()` clearing locks mid-run.
- The puppy cannot reach its cell: targets come from free cells, the player's cell and doors are avoided; a data test samples every player-adjacent cell per prop;
  BLOCKED is retryable and never a claim.
- Readability: the early slices (T5 feeding, T6 leash) are captured at normal pace and inspected before any other choreography is built.
- Art overlap: only pose names are read (`sit`, `lie_down`, `happy`, `uneasy`); `assets/actors/`, `assets/characters/` and `assets/dogs/` are not edited; PR #24's
  two-step walk cadence is re-checked at the phase boundary.
- Group time growth: measured at T0 and at each gate; split planned (§6).

## 9. Resolutions of R9e

- Q1: accepted with R9e condition 4: label "Stay still", ack "You turn toward {puppy} and wait quietly.", `kneel` kept as a documented legacy id.
- Q2: preview only, action-owned, not persistent, not asserting attachment (§3.1, §4.3).
- Q3, Q4: accepted subject to the revised lifecycle; the migration mapping is a deliverable (§6).
- Q5, Q6, Q7: accepted as in R9e (existing ball and bone; T11 audit first; pause unavailable under a lock, with freezing of animation).
- New for approval: the `main.gd` install edit (§4.4) and the conditional group split (§6).

## 10. Out of scope

New art of any kind; an art-lane pose or prop request; the outdoor `kneel()` toast wording (puppy lane, listed as OQ-D136); reflection content and
`home_facts.gd` (reflection-owned); camera; NPC routes; audio; save/load; new stats, rewards or currency; declaring the overall polish pass finished.

## 11. R9e2 binding clarifications (approval of 3f84d1d, 2026-12-10)

1. **Main lifetime wiring (approved, listed in the PR, lanes contract notes and integrator notes).** `_install_home_actions()` creates the one executor in
   `_ready` for both modes (after `_install_encounters()`); `get_home_actions()`. Main calls `_install_opening()` **after** that, and `_reset_for_return()` replaces
   `_puppy`: so (a) after `_install_opening()` Main binds the MENU opening and committer (`home_actions.bind_opening(_opening)`), (b) `_reset_for_return()` rebinds
   the new puppy before new interactions are possible (`home_actions.rebind_puppy(new_puppy)`, which also resets state). No other core edit; day/audio/opening
   order, signals and the four autoloads untouched. Tests: QUICK, MENU, title-to-game, return-to-title to a second New Game with the new puppy instance, one executor
   and one set of listeners (no duplicates, no stale state).
2. **Commit (supersedes the order in 3.1 where they differ).** `_commit()` sets phase COMMITTING **first**, before any effect or UI call, so synchronous re-entry
   cannot start a second commit. Preconditions: the actual dialogue director is not running **and** the UI shows no dialogue and is not choosing. The effectful first
   result node is accepted only with synchronous effect entry **proved by read-back** (the done flag, the facts and the stat deltas read back from the captured
   state/puppy); launching a coroutine is not success. A failed commit never lets the result text survive (the un-awaited dialogue is dismissed). Compensation is
   **run-scoped**: only the flags this run set and the actual stat deltas it applied, on the captured state and puppy objects, never a global `GameState` snapshot.
   Session, run id and lease are revalidated around every re-entrant boundary; a `new_game()` callback during effect application receives no remaining old-game
   effects and no rollback writes. Lock presence is not ownership: each run captures a **session id, the state object and the puppy identity**.
3. **Leash (approved).** One implementation: the opening-owned `LeashCommit` helper; MENU calls `OpeningFlow.commit_leash_clip`, QUICK uses the same helper. The
   old result-end `_attach_leash` is retired so it cannot replay. If a newly attached leash must be compensated, use `Leash.detach()` with the captured old state,
   never a direct flag write and never on a pre-existing or new-session leash.
4. **Lease (narrow, additive).** Distinct lease token plus hold generation; overlapping acquisitions are refused; invalidated on every takeover and exit path.
   `OpeningFlow` checks its **recorded generation** when it finally releases its own hold (not `_own_hold and is_held`). A stale lease release is inert for ALL newer
   resources (pose, hop, bob, preview, hold). A borrowed opening lease never changes or releases the underlying hold; after a feeding or leash action the waiting
   `sit` pose is restored only if the opening still owns the same generation and the meeting is still pending; a foreign takeover is neither restored over nor released.
5. Truthful labels and meanings, fixed sprite sizes, real steps, outcome-based props, pause-bound motion, the pre-armed ask lock, unordered preparation and the
   non-cancellable first meeting are unchanged. T5 and T6 readability are **real gates** (judge normal-pace motion and placement at game scale; an emote alone never
   counts as a motion). T11 stays an audit with exact data paths and no encounter/NPC rule or staging change.
6. The group split is **not** blanket-approved: T0 measures and, if needed, submits the exact minimal split to the coordinator. 120 s cap, exact file/method
   identity, all groups before each required commit, synchronized commands, `fixture_instant` explicit and default false; production MENU and QUICK tests must also
   prove the real driver ran. Test-mapping table preserves semantic assertions.
7. The coordinator relays the fact meanings to reflection (kneel = legacy "stay still", `came_over_with_hop`). Art stays stopped: no pose requests, no art generation.

## 12. Round 3 (owner-authorized, R10e): result effects bound to the run's game, lock ownership captured at pre-arm

- **Result effects (supersedes the "result dialogue's first node applies the effects" wording of §3.1 and §11.2).** The completion effects (done flag, stat deltas, published facts) are authored in
  `data/opening/home_actions.json` (`stats` per variant, plus the existing `done_flag` and `facts`; `HomeSequences.effects_for` builds the ordered list) and applied by `HomeActions._commit_effects` one at a time
  through `DialogueRules`, checking the run's session, `GameState.puppy` and `flags` objects and the run id **before each effect**. The result dialogues in `house.json` and `puppy.json` are text only and are
  shown only after every effect landed and was read back. Rollback stays run-scoped (captured objects only); a dead game gets no rollback, no remaining effect and no text. An interrupted same-session result
  keeps what was committed. No dialogue-engine, `scripts/core/` or other unlisted seam is touched.
- **Lock ownership.** `_on_dialogue_started` pushes `home_action` only when it is not already held and records the flags object of that game; `_release_lock` and the liveness checks pop or trust the lock only
  while that game is current. Regressions in `tests/opening/test_home_actions_lifecycle.gd` use the reused `home_action` reason.
- **Round 4 (owner-authorized, scoped to two Codex findings).** A run ended from inside an effect with its game still current (a scene change, a `reset()` that kept the game objects) rolls back the effects it
  already applied (run-scoped, captured objects) and can be retried; a replaced game is never written to. The result text a run opened is remembered by id and closed by id (on reset, cancel, the dead commit
  path and when a listener of the text's own start resets the run), never a dialogue of another game.
