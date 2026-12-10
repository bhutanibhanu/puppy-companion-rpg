# Progress: home-actions

_Plan written 2026-12-10, amended the same day after the coordination reviewer's REVISE (R9e, conditions 1 to 7) · 14 tasks (T0 to T13) · model
claude-sonnet-5-5 (effort high) · awaiting the R-plan answer on the amended plan. Nothing is built before that answer. Milestone mode after it: each task is
committed once verified._

## Task list
- [x] T0 (see git log) — Baseline: group timings on this branch, split decision recorded
- [x] T1 (see git log) — `HomeSequence` runner and `HomeSequences` data loader (pure logic)
- [x] T2 (see git log) — Puppy seams: hold lease and generation, action pose, hop, bob, leash-line preview
- [x] T3 (see git log) — Prop states: bowl full, hook empty, ball and bone sprites (existing PNGs), outcome-based restore
- [x] T4 (see git log) — `HomeActions` lifecycle: pre-armed lock, request, commit block, cleanup, QUICK/MENU install, test-mapping start
- [x] T5 (see git log) — Slice 1, breakfast: walk to the bowl, eat, bowl full then empty (+ readability checkpoint)
- [x] T6 (see git log) — Slice 2, leash: hook empty, puppy comes, preview, guarded commit through `OpeningFlow` (+ readability checkpoint)
- [x] T7 (see git log) — First meeting: three choices, temperament choreography, ask/result split
- [x] T8 (see git log) — Toy play: ball roll and chase, tug with the bone
- [x] T9 (see git log) — Rest: walk to the bed, turn, lie down
- [x] T10 (see git log) — Preparation guidance (unordered checklist)
- [x] T11 (see git log) — Outdoor social readability: audit first, then narrow narration/timing changes
- [x] T12 (see git log) — End-to-end through the real keyboard path, captures and evidence
- [x] T13 (see git log) — Docs, contract list, published facts, full gates, handoff

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Build rules for every task

- **Guard:** `bash /Users/ray/dev/puppy-companion-coordination/guard-check.sh` before each task and every 30 minutes. `STOP ...` = pause per WORKER_PROTOCOL
  (`END_STATE: PAUSED_BY_GUARD`). Status file updated at every phase boundary; it keeps the `model: ... · effort: ...` line.
- **Lease:** every Godot process through
  `bash /Users/ray/dev/puppy-companion-coordination/heavy-lease.sh home-actions:<what> -- perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot ...`
  (exit 75 `LEASE_BUSY` = wait and call again, never a failure). One leased command per Godot process or capture.
- **Suite:** the CLAUDE.md groups (five today; six if T0 splits group 4), one leased process each, each log checked with
  `python3 -I docs/workflow/suite_groups.py verify . <i> <log>` (name-verified; "0 passed" or a count mismatch fails). **Before every commit: every group,
  name-verified.** Focused filters are for iteration only. `docs/workflow/export-check.sh --check-groups-only` after any test file is added. Boot smoke when
  scenes or boot code change (T4 changes `main.gd`) and before `/ship`. **Each commit gate records every group's seconds** in the commit body or the status file.
- **Captures:** read `docs/workflow/seeing-the-game.md` first; copy `docs/workflow/capture_probe.gd`; no `--headless` with `--write-movie`; a new folder per
  attempt under `/Users/ray/dev/puppy-companion-home-actions-scratch/` (outside the repo, never `rm -rf`); every capture checked with
  `docs/workflow/frame_check.gd`; the frames used are opened and looked at; frames 0 to 20 never judged; no top-level `preload()` of a game scene in a `-s`
  probe. Two failed attempts: stop and report. Normal pace (the real step and tick timings, no speed-up, real driver). Small derived evidence (contact sheets,
  a few crops, logs) in `docs/features/home-actions/evidence/`; raw sequences stay in the scratch folder. Fixture runs are labelled as fixtures.
- **Code rules:** no `class_name`; `const X := preload(...)` and `const Self := preload(<own path>)`; logic in `RefCounted`, nodes thin, deterministic, no RNG;
  loaders validate before side effects and `push_error` naming file and record (D-027); never edit `project.godot`, `scripts/dialogue/`, `scripts/npc/`,
  `scripts/encounter/` or reflection-owned files (`scripts/day/`); **`scripts/core/` only the single `main.gd` edit of design §4.4, and only after approval**;
  never a Linear `texture_filter`; no scaling or rotation tweens; no `SceneTreeTimer` or unbound tween for any action animation; no private-field access across
  scripts; tests extend `res://tests/test_case.gd`, every `await` has a budget, fresh router and UI injected, `GameState` restored.
- **No new art.** Only existing sheets, poses and PNGs. New pixels needed = `END_STATE: NEEDS_DECISION ART_PROP <line>`.
- **Paths this lane edits:** `scripts/menus/`, `data/opening/` (new), `data/dialogue/house.json` and `puppy.json`, `tests/opening/`, `docs/lanes/opening.md`,
  `docs/features/home-actions/`; listed: `scripts/puppy/dog_controller.gd`, `scripts/puppy/leash_line.gd`, `tests/puppy/`, `assets/tiles/art_tileset.gd`,
  `tests/art/test_art_tileset.gd`, `tests/art/test_props.gd`, the pinned tests of design §6, sync docs `DECISIONS`, `OPEN_QUESTIONS`, `DEV_STATUS`;
  **for approval:** `scripts/core/main.gd` (+ `tests/core/test_main_boot.gd`), and the conditional integrator group split.
- **Phase boundaries** (before T4, before T12, before QA, before `/ship`): `git fetch origin`, read what changed on `origin/main` (planning docs,
  `dog_controller.gd`, `opening_flow.gd`, `main.gd`, `assets/actors/visual.gd` after PR #24, `art_tileset.gd`, `data/dialogue/`, `scripts/day/home_facts.gd`),
  merge `origin/main`, rerun the checks.
- **Ids:** D-210..D-219, A-135..A-139, OQ-D135..OQ-D139, OQ-G65..OQ-G67 only; rows `planned (home-actions)`.
- **Stop and ask** (END_STATE: NEEDS_DECISION): the `main.gd` edit or the group split not approved; a narrated action that needs new pixels; an encounter-rule or
  staging change; a `scripts/dialogue/` or other unlisted core change; a readability checkpoint (T5/T6) still unreadable after two attempts; tests red after two
  fix attempts; the gitleaks hook; Codex or another tool failing.

## Tasks

### T0 — Baseline: group timings on this branch, split decision recorded
- **Goal:** know the group budget before adding any test (R9e condition 7).
- **Depends on:** none. **Files:** `docs/features/home-actions/evidence/group-baseline.md` only.
- **Acceptance:** all five groups run once through the lease on the merged branch (import done), each `N passed, 0 failed`, name-verified; the seconds per
  group and the headroom under 120 s are recorded; the opening group's measured time and a projection for the new scenarios (about 40 real-time scenarios at
  an assumed 1 to 3 s each) give a **go/no-go for a split**. If the projection exceeds about 90 s, the status file asks the coordinator to approve the minimal
  split of design §6 (exact file lists, files to edit); the split is then done as its own commit before T1's tests are added to the opening directory, or the
  new real-time scenarios go in a new directory-level group.
- **Tests/evidence:** the baseline note; no code change.

### T1 — `HomeSequence` runner and `HomeSequences` data loader
- **Goal:** a deterministic, UI-free sequencer and a validated data file.
- **Depends on:** T0. **Files:** `scripts/menus/home_sequence.gd`, `scripts/menus/home_sequences.gd`, `data/opening/home_actions.json` (one `test` sequence),
  `tests/opening/test_home_sequence.gd`, `tests/opening/test_home_sequences_data.gd`.
- **Acceptance:**
  - Steps `wait`, `walk`, `face`, `pose`, `react`, `hop`, `bob`, `prop`, `ball`, `jiggle`, `bubble`, `mark` run in order against an injected driver; `tick(dt)` returns
    RUNNING, DONE or BLOCKED; a blocked step yields BLOCKED once and the sequence is inert afterwards; `cancel()` ends it with no DONE; identical inputs give identical runs.
  - A `wait` takes exactly the ticks that sum to its time; a large `dt` cannot skip two steps in one tick; a total cap turns a stuck step into BLOCKED.
  - The loader validates the schema (unknown op, missing `result`, missing `default` variant, unknown walk target, non-positive duration, a total above the
    cap, an ask or result id missing from the dialogue DB when one is supplied): errors in `get_errors()`, one `push_error` per record naming file and id,
    nothing half-applied, never a crash. `variant_for(sequence, temperament)` returns the variant or `default`.
- **Tests/evidence:** the two files; a hand mutation check (break order, cap, cancel) noted in the commit body.

### T2 — Puppy seams: hold lease and generation, action pose, hop, bob, leash-line preview
- **Goal:** the minimum additive puppy-side API of design §4.2 and §4.3, so a run can prove it still owns what it touches.
- **Depends on:** T0. **Files:** `scripts/puppy/dog_controller.gd`, `scripts/puppy/leash_line.gd`, `tests/puppy/test_dog_hold_lease.gd`, `tests/puppy/test_dog_action_seams.gd`.
- **Acceptance:**
  - `get_hold_generation()` bumps on free-to-held, held-to-released, owner transfer, scene-change release, **and on a `hold()` that arrives while already held**
    (`hold()` itself stays a no-op: held action, remembered leader and signals unchanged; `tests/puppy/test_dog_hold_ownership.gd` passes unmodified).
  - `acquire_hold_lease()` on an unheld player's puppy takes the hold as internal owner `action` and returns a token > 0; on a puppy held by anyone else it
    returns 0 unless `borrow_generation` equals the current generation (then a **borrowed** token that owns no hold). NPC dogs and unplaced dogs: 0.
  - `hold_lease_valid(token)` is false after any foreign `hold()`, `release()`, transfer, scene change, `setup_follow`, detach or tree exit; true otherwise.
    `release_hold_lease(token)` releases only an owned, still-valid hold; a borrowed, stale or unknown token releases nothing and returns false; it always
    clears the pose, hop, bob and preview that lease set.
  - `set_action_pose(pose)` (held only, pose in `POSES`), `clear_action_pose()`, `play_hop()`, `play_bob(count, px)`: no stat, flag, cell, trail or follow
    change; Body and indicator return to the exact rest position on completion, on a second call, on every generation bump and on tree exit; no scaling or rotation;
    a pause of the tree freezes them (they run from `_process` or a node-bound Tween).
  - `LeashLine` preview: visible indoors while a valid lease holds it, whatever `leash.attached` is; off on lease end, invalidation, scene change, tree exit;
    the persistent rule (attached and outdoors) and all `tests/puppy/test_leash_line.gd` cases are unchanged and green.
  - Cases: foreign hold before start, during movement, immediately before commit, a second `hold()` while already held, borrowed lease on an opening hold,
    cancellation followed by a fresh lease, a stale token after a retry.
- **Tests/evidence:** the two files; the unchanged puppy tests green.

### T3 — Prop states: bowl full, hook empty, ball and bone sprites (existing PNGs), outcome-based restore
- **Goal:** the bowl and hook can change state at runtime; the ball and bone can be drawn; no new pixels.
- **Depends on:** T0. **Files:** `assets/tiles/art_tileset.gd`, `scripts/menus/home_props.gd`, `tests/art/test_art_tileset.gd`, `tests/art/test_props.gd`, `tests/opening/test_home_props.gd`.
- **Acceptance:**
  - `PROPS_CELLS` gains `food_bowl_full` and `leash_hook_empty` at the end (existing indexes unchanged), pieces with their logical ids and `solid`; `solidity_conflicts()`
    empty; import and credits tests green; no file added or changed under `assets/props/`.
  - `HomeProps` sets bowl full or empty and hook taken or hanging on the house `Tiles` layer; grid solidity at both cells is identical before and after;
    `snapshot()` and `restore(snapshot)` return the tiles to exactly the saved state; `apply_from_flags(state)` shows the hook empty exactly while `day1.has_leash` is Bool true and the
    bowl empty; idempotent; safe on a world without the layer; **by outcome**: an uncommitted run restores its snapshot, a committed leash leaves the hook empty, a
    finished meal leaves the bowl empty, the ball and bone are always freed.
  - Ball and bone `Sprite2D`s (existing textures, nearest, no scale or rotation) under `Actors`, moved one cell at a time only through free cells (never through a solid or occupied cell);
    freed on scene change, reset and tree exit; frozen while the tree is paused.
- **Tests/evidence:** the three files; one capture of full bowl, empty hook, ball and bone at game scale, `frame_check` OK.

### T4 — `HomeActions` lifecycle: pre-armed lock, request, commit block, cleanup, QUICK/MENU install, test-mapping start
- **Goal:** the whole lifecycle of design §3 working with a fake sequence before any real choreography, in both modes.
- **Depends on:** T1, T2, T3, and **approval of the `main.gd` edit** (design §4.4). **Files:** `scripts/menus/home_actions.gd`, `scripts/menus/home_driver.gd` (real driver
  skeleton), `scripts/menus/leash_commit.gd` (the shared guarded commit), `scripts/menus/opening_flow.gd`, `scripts/menus/home_progress.gd`, `scripts/core/main.gd`
  (`_install_home_actions()`, `get_home_actions()`), `tests/core/test_main_boot.gd`, `tests/opening/test_home_actions_lifecycle.gd`,
  `docs/features/home-actions/test-mapping.md`, and the pinned tests that fail because of the id move.
- **Acceptance (each a test):**
  - `home_action` is pushed on `dialogue_started` of an ask id (no gap in any listener order) and popped exactly once: at `dialogue_ended` when no request exists, otherwise
    at the end of cleanup; never popped when not held. **Both listener orders** (a probe connected before and after `HomeActions`): after the emission the lock set contains
    `home_action`, the run started exactly once, no player step began, a re-entrant `dialogue_ended` of the result id neither starts nor commits twice.
  - The commit block: re-validation, apply, read-back verification, phase COMMITTED; a failed verification rolls back and is BLOCKED; duplicate `_commit()`, stale run id and
    a callback after a reset are inert; a run from an old session never writes into a new game (`GameState.new_game()` and `title_shown` mid-run).
  - The lease: a run never starts on an unrelated hold; a foreign hold during the run or immediately before the commit cancels it and is not released; an opening-held puppy
    is borrowed with the generation the opening recorded and is **still held by the opening** after the run; the opening's hold is **not** released at an ask's end.
  - Blocked and cancelled runs: `GameState.to_dict()` identical to before except the cleared request; BLOCKED toasts and allows a retry; cancel on scene change, reset, title
    return, second New Game, dog detach or free, HomeActions or Main freed: lock, lease, pose, sprites, preview, tiles all clean, no call on a freed node.
  - Pause: with the tree paused, sequencing, Body nudges, preview and ball do not advance; resume continues without skipping; `PauseMenu.can_open()` is false during a run.
  - QUICK and MENU both execute the real driver for a request (production-path test asserts `fixture_instant` is false); the explicit fixture switch exists for tests.
  - `test-mapping.md` created: every pinned test method that fails or is edited, with its original assertion and kept / adapted / replaced (and the replacing test name).
- **Tests/evidence:** the lifecycle file, the boot test, the full group runs; the mapping file in the commit.

### T5 — Slice 1, breakfast (+ readability checkpoint)
- **Goal:** the first visible action end to end, proving the pipeline before the rest is built.
- **Depends on:** T4. **Files:** `data/dialogue/house.json` (`house.food_bowl` ask and result), `data/opening/home_actions.json`, `tests/opening/test_home_feeding.gd`,
  `tests/dialogue/test_content_house.gd`, `test-mapping.md`.
- **Acceptance:**
  - After "Fill the bowl" and the ack "You reach for the kibble." the bowl is full, the puppy walks (real steps, no placement jump) to a free cell beside the bowl, faces it, bobs three times, the bowl
    is empty; the commit then writes `day1.fed_puppy`, `energy +10`, `bond +2` (numbers unchanged) and `home.fed.result = ate` once. Works with the puppy held (meeting pending) and
    unheld, from every free player cell beside the bowl; a boxed-in puppy BLOCKS, toasts and writes nothing; `already_fed` starts no run. Temperaments differ by timing/route.
  - Result text is "...walks to the bowl and eats until it is empty" (+ the shown difference): no "kibble across the floor", "slow circle", "creeps".
  - **Readability checkpoint:** a normal-pace capture (real driver, production dialogue and keys), `frame_check` OK, contact sheet in `evidence/`, frames opened and judged: puppy
    leaves its cell, reaches the bowl, the bowl changes full then empty. If a beat is not readable at game scale, adjust timings or targets and recapture (two attempts, then report).
- **Tests/evidence:** the two test files, the capture, the mapping rows.
- **Checkpoint outcome (attempt 2 of 2 used):** attempt 1 showed the player's sprite hiding the bowl and the puppy at the bowl (the player stands in the cell in front of
  it), so the bowl change was invisible. Fix inside the lane: two new player walk targets, `step_back` (one real step away from what it faces, skipped when the cell is not
  free) and `origin` (walks back, skipped when taken); the puppy never takes the cell the player stepped back from. Recapture: `evidence/t5-feed-contact.png` (bowl full,
  puppy `?` then `!`, bowl empty, player home). The same walk-plan fix was needed in `HomeDriver` (DogPath returns the start cell first; the walk skipped it and blocked).
  Later slices reuse `step_back`/`origin` for prop-facing actions (leash hook, toy basket, bed) when the player's sprite would hide the show.

### T6 — Slice 2, leash: guarded commit through `OpeningFlow` (+ readability checkpoint)
- **Goal:** "remove the leash from its hook and visibly attach it" with one coherent ordering (design §3.1).
- **Depends on:** T4 (T5 for the checkpoint habit). **Files:** `data/dialogue/house.json` (`house.leash`), `data/opening/home_actions.json`, `scripts/menus/opening_flow.gd`
  (`commit_leash_clip`, `_attach_leash` retired in favour of it), `tests/opening/test_home_leash_commit.gd`, `tests/opening/test_leash_attach.gd`, `test-mapping.md`.
- **Acceptance:**
  - Order: ack, hook empty, puppy beside the player, **temporary preview** (not persistent, not attached state), `commit_leash_clip()` (sets collected, `Leash.attach()`, verifies both,
    publishes `home.leash.result = clipped`), preview off, text-only result. `leash.attached` is written only by `Leash.attach()` (the existing scan test passes) and only inside the block.
  - Tests: interrupted **before the clip** (hook restored, nothing written), **at the commit boundary** (all or nothing; a forced attach failure restores the collected flag and is BLOCKED),
    **during the result text** (attached stays, fact stays, a second E shows `already_have`, nothing replays), **leash first while the opening holds the puppy** (borrowed lease, puppy walks to the
    player, still held by the opening afterwards), leash after food, leash last (the goal line plays once, after the attachment, as today), gate hints unchanged (AC-3).
  - After a committed leash, re-entering the house shows the hook empty (derived from `day1.has_leash`); after a failed run it shows the hook hanging.
  - **Readability checkpoint** as T5 (hook empty, puppy beside the player, preview line visible during the clip beat, absent before and after, line outdoors as before).
- **Tests/evidence:** the files above, captures, mapping rows.
- **Checkpoint outcome (attempt 2 of 2 used):** attempt 1 showed the hook emptying and the preview line, but the line was faint after a short beat and the clip moment had no
  reaction; the default and curious variants now add one `excited` reaction right after the preview. `evidence/t6-leash-contact.png`: red ring on the hook, then the empty hook, `?`
  then `!`, the line from the collar to the player's hand, gone with the result text. Side changes: the house derives the hook from `day1.has_leash` on every entry (`HomeActions`
  on `scene_changed`); `tick_scale` (a test knob like `fixture_instant`, default 1.0) lets the real-driver tests run the production sequences 4 times faster: the scaled clock drives the waits, `HomeProps.tick` and the facing timing, the grid steps stay real. Those are accelerated integration tests, not normal-pace outings.
  Group times at this gate: g1 94, g2 64, g3 62, g4 92, g5 98 (g4 at the edge of the ~95 s ask line: the next slices keep their real-driver runs few).

### T7 — First meeting: three choices, temperament choreography, ask/result split
- **Depends on:** T4, T5. **Files:** `data/dialogue/puppy.json`, `data/opening/home_actions.json`, `scripts/menus/opening_flow.gd` (the waiting puppy sits; meeting end on the result dialogue),
  `tests/opening/test_home_first_meeting.gd`, `tests/dialogue/test_content_puppy.gd`, `tests/opening/test_first_meeting.gd`, `test-mapping.md`.
- **Acceptance:**
  - The held puppy sits (`get_pose() == "sit"`) until the meeting starts; the menu still has no `cancel_next` and Esc does nothing there; labels "Stay still", "Call {puppy} over",
    "Give {puppy} some space"; ack lines per design §5.1; `call` shows a speech bubble over the player with the puppy's name.
  - For each of 3 choices x (curious, cautious, playful, default) a recorded run shows approach (distance falls), hesitation (cautious: a stop with the uneasy sheet or `...`), retreat (a real step that
    increases distance, cautious `kneel`), contact (adjacent, facing the player, happy sheet, heart; proximity only), a different beat list per temperament within a choice, under the cap from every sampled start cell,
    only real steps.
  - The result node writes `day1.met_puppy`, the existing stat numbers, `home.first_meeting.choice` and `.result`; the data `result` id equals the node value (test); no result text contains a dropped word (lap, lick,
    palm, bound, race, play-bow, sock, curl up).
  - Blocked or interrupted: nothing written, the opening still owns and later releases its hold, the meeting can be retried; leaving the house early still gives the puppy back; the hold is released at the **result** end only.
  - After the meeting: target freed, the kneel reachable (`test_dog_kneel`), unchanged.
- **Tests/evidence:** the files, mapping rows, contact sheets for all choices and temperaments (normal pace), frames judged.
- **Checkpoint outcome (attempt 1 of 2 used):** three representatives judged at normal pace from the menu boot, not all 12 (the sequences differ by beats, not by
  mechanism; the data test pins every choice x temperament): `evidence/t7-kneel-cautious-contact.png` (player makes room, `...`, step back, approach again, heart),
  `t7-call-playful-contact.png` ("Biscuit!" bubble, puppy hops over, sits by the feet, heart), `t7-space-curious-contact.png` (puppy explores the far side, returns, heart).
  All three read as approach, hesitation or wandering, then contact.
  Group times at this gate: g1 94, g2 64, g3 63, g4 97, g5 100 (alarm 120). g4 is over the ~95 s ask line (reproduced on a rerun); the new home tests cost about 25 s of it, the rest is earlier opening tests. Side change: `tests/day/test_return_cycle.gd::_assert_puppy_fresh` expects the waiting sit while the opening holds the puppy.

### T7b — Suite group split (integrator contract change, coordinator-approved 2026-12-10)
- Groups 4 and 5 became four: (4) the 18 pre-existing `tests/opening/` files as an explicit list, (5) the 10 `tests/opening/test_home_*` files, (6) 10 `tests/day/` files, (7) 19 `tests/day/` files
  (balanced on measured per-file time). Groups 1 to 3 are unchanged. Updated together: `GROUPS_LIST` in `docs/workflow/export-check.sh`, the CLAUDE.md Commands row ("7 groups"), README.md. `suite_groups.py` needed nothing.
- **A new `tests/opening/test_home_*.gd` goes into group 5, a new day test into group 6 or 7** (the check names the unassigned file).
- Name-verified gate: g1 94, g2 64, g3 63, g4 55, g5 44, g6 51, g7 49 s (alarm 120); 3171 methods in 213 files, exact per group. Group 1 stays over the ~80 s target because the coordinator kept groups 1 to 3 as they are.

### T8 — Toy play: ball roll and chase, tug with the bone
- **Depends on:** T3, T4, T5. **Files:** `data/dialogue/house.json` (`house.toy_basket`), `data/opening/home_actions.json`, `tests/opening/test_home_toy.gd`, `tests/dialogue/test_content_house.gd`, `test-mapping.md`.
- **Acceptance:**
  - Ball: the sprite moves cell by cell along a free line of at least three cells (east, north, west, south; none free = BLOCKED, retryable), the puppy's distance to the ball falls until it reaches it, the
    ball moves two cells back, the puppy follows, the sprite is freed. Tug: the bone sprite is adjacent between the two, one-pixel nudges, freed at the end. Frozen when the tree is paused.
  - `day1.played_with_puppy`, the stat numbers (tug `bond +3, energy -8`; ball `bond +2, energy -6, stress -2`), `home.toy.choice` and `home.toy.result = played` written once at the commit; Esc in the toy menu leaves
    with nothing; `played` starts no run. Lines name the bone, no rope, duck, growl or "pounces"; "runs after" only if the driver's pace differs from walking.
- **Tests/evidence:** the files, contact sheets of both toys, a check that nothing survives a scene change.
- **Outcome:** the sequences `toy_tug` and `toy_ball` (ask `house.toy_basket`, results `house.toy_tug_played` and `house.toy_ball_played`; the basket now names only the bone toy and the ball). New seams:
  sprite action `tug` (the bone nudges one pixel side to side while the puppy bobs one pixel; `HomeProps.nudge_sprite`, tick-driven), face target `bone`, the bone and ball spawn on the player's visible
  side first (never north of the tall player sprite, never under the puppy), the puppy's tug cell is the far side of the bone when free. The player sprite has no nudge API, so only the bone and the puppy
  move: the text says "You and {puppy} pull on the bone toy" (design 5.4). Readability: tug attempt 1 hid the bone behind the player (fixed as above), attempt 2 and the ball (attempt 1) judged:
  `evidence/t8-tug-contact.png`, `t8-ball-contact.png`. Gate (7 groups): g1 94, g2 64, g3 63, g4 54, g5 50, g6 52, g7 49 s, 3178 methods exact.

### T9 — Rest: walk to the bed, turn, lie down
- **Depends on:** T2, T4, T5. **Files:** `data/dialogue/house.json` (`house.bed`), `data/opening/home_actions.json`, `tests/opening/test_home_rest.gd`, `test-mapping.md`.
- **Acceptance:** the puppy ends on a free cell beside the bed (never on the bed tile), turns through four facings, sits, lies down (`get_pose() == "lie_down"`), shows `zzz`, stands; `day1.puppy_rested`,
  `energy +15, stress -5` and `home.rest.result = rested` written once at the commit; text "turns around, lies down and falls asleep" (no "circles three times", "snores", "kicks the blanket"); pose cleared
  and lease released on every end path (the T4 cancel matrix re-run for this sequence); a repeat shows `rested` with no run.
- **Tests/evidence:** the file, contact sheet.
- **Outcome:** sequence `rest` (ask `house.bed`, result `house.bed_rested`). The only free cell beside the bed is the one the player must stand on to use it, so the sequence begins with a new walk target
  `make_room` (the player steps back, or aside when the puppy stands behind it; never blocks) and the puppy takes that cell. Order: make room, walk, face the bed, turn through the four facings, sit, lie down
  with the `z` sleepy mark, stand, the player returns when the cell is free. Evidence `t9-rest-contact.png`, `t9-rest-bed-contact.png` (attempt 1). A repeat shows `rested` (no run); the once-only second E is
  not possible while the puppy stands on the bed side, so the test reads the ask dialogue directly.

### T10 — Preparation guidance (unordered checklist)
- **Depends on:** T4. **Files:** `scripts/menus/home_guide.gd`, `scripts/menus/opening_flow.gd` (install), `tests/opening/test_home_guidance.gd`.
- **Acceptance:** three items from `HomeProgress` flags only, ticked in any order; "Ready: the front door" when `is_ready`; hidden outdoors, during dialogue and runs, on the title and after `reset_for_title`;
  never changes `HomeProgress`, a gate or a flag; the door-hint tests and the interact cue unchanged and green; a small low-contrast label in the project font, no animation; captures at 1x and 2x indoor
  framing for none, partial and ready, frames judged.
- **Tests/evidence:** the file and captures.
- **Outcome:** `HomeGuide` (a node under `OpeningFlow`, MENU mode only). Lines: "Before the walk (any order):", then "[ ]"/"[x]" for say hello, breakfast, the leash from the
  `HomeProgress` flags, and "Ready: the front door" when nothing is missing. Shown only in the house, after the opening intro, with no dialogue or choice open, no input lock
  (home action runs, pause, Credits, Settings, opening, goal and fades all hold one) and no pause; off on a return to the title. A faint plum backing keeps it readable (attempt 1 of the
  capture had none and the text vanished into the floor). Captures: `evidence/t10-guide-0|1|2.png` at the game's 480x270 viewport (the window scales it by an integer factor, so a second
  window size adds nothing to the framing). Gate (7 groups): g1 94, g2 65, g3 62, g4 55, g5 57, g6 52, g7 49 s, 3190 methods exact; boot smoke 0 ERROR.

### T11 — Outdoor social readability: audit first
- **Depends on:** T4. **Files:** `docs/lanes/opening.md` (audit table and the exact data paths), then only the strings or timings the audit names.
- **Acceptance:** the audit table (narrated outcome versus what the sprites do now, per branch of Emma/Cooper and Mrs. Wilson) and the **exact narration and timing data paths** are written and committed
  **before any edit**. Any change is a string or a timing already in data; a test proves outcomes, effects, tags, rewards, memory, cooldowns, staging and success paths are byte-identical before and after; existing
  encounter and npc tests unchanged and green. A needed rule, staging or behaviour change: `END_STATE: NEEDS_DECISION` with the question in the status file. If already readable: close with a note and no code.
- **Tests/evidence:** the audit; encounter/npc groups green.
- **Outcome:** audit committed first (`docs/lanes/opening.md`, 2c52064): Emma/Cooper observation lines are pinned to the drawn cues by `encounter_observe.gd`, so they were already readable; Emma's
  and Mrs. Wilson's spoken lines are speech. Mismatch found only in Mrs. Wilson's petting narration (eight temperament lines), which claimed sniffing, leaning, wiggling and stepping back although
  the scene only calls `react(emote)`. Reworded those eight strings (`data/npcs/dialogue/mrs_wilson.json`); no rule, staging or timing change, no `NEEDS_DECISION`. Seven other outdoor data files are
  pinned byte-identical by hash. Pinned old strings in `test_mrs_wilson_dialogue.gd` follow the new wording (mapping row).

### T12 — End-to-end through the real keyboard path, captures and evidence
- **Depends on:** T5 to T10 (T11 if it changed code). **Files:** `tests/opening/test_home_prep_flow.gd`, `docs/features/home-actions/evidence/`.
- **Acceptance:**
  - **Production path** (labelled as such): real `Main` in MENU mode, real keys through the UI, normal step timings, the real driver, meet then food then leash; leash then food then meet; food, play, rest, leash,
    meet. Each ends at the door with the goal line once, `GameState.get_input_lock_reasons()` empty, no hold left on the puppy after the meeting, the facts present once.
  - **Fixture tests** (labelled): the branch matrix (blocked, cancelled, repeated, interrupted at each boundary) with explicit fixtures.
  - Captures at normal pace of every sequence and choice, a second New Game, contact sheets, `frame_check` OK, the frames inspected and listed with the beat each shows (approach, hesitation, retreat, contact,
    bowl full then empty, hook empty, preview, ball in flight, lying down). Anything not clearly shown is reported, not claimed.
- **Tests/evidence:** the file and `evidence/README.md` with paths and checks.
- **Outcome:** `test_home_prep_flow.gd` (production path, three orders, real keys, real driver, real steps; the sequence clock runs 4x and the cap is scaled with it so it stays 8 real seconds).
  Fixes found on the way: `opening_env.walk_to` goes around a held puppy (a held puppy does not swap places); the door cell is not turned toward at the end (a ready door opens). Second New Game
  captured. `evidence/README.md` lists every sheet, the beat it shows and what is NOT clearly shown.

### T13 — Docs, contract list, published facts, full gates, handoff
- **Depends on:** all. **Files:** `docs/lanes/opening.md` (notes, **Contract changes**, the published facts and their meaning, sequences, lifecycle table, QUICK path), `docs/DECISIONS.md` (D-210..
  `planned (home-actions)`), `docs/OPEN_QUESTIONS.md` (OQ-D135.. incl. the outdoor `kneel()` toast follow-up), `docs/DEV_STATUS.md`, `docs/lanes/puppy.md` (lease and seams), `docs/workflow/lanes.md` §10
  only if an API summary line changes, `test-mapping.md` final, `state.json`, `handoff.md`.
- **Acceptance:** every group name-verified (with times), boot smoke 0 `ERROR`, `--check-groups-only` OK; `git diff --stat main...HEAD` touches only the listed paths; the published fact names and meanings are
  in the PR body for reflection T10 (reflection-owned files are not edited); the test mapping shows no deleted assertion without a replacement.

**T13 outcome:** `docs/lanes/opening.md` (lane notes, lifecycle table, published facts, contract changes incl. the integrator group split), `docs/DECISIONS.md` D-229 to D-236 and
A-145 to A-147 (`planned (home-actions)`), `docs/OPEN_QUESTIONS.md` OQ-D145 (outdoor `kneel()` toast) and OQ-D146 (hesitation feel check; the facts for OQ-D144 are now published),
`docs/DEV_STATUS.md`, `docs/lanes/puppy.md`, `docs/workflow/lanes.md` §10 (one new DogController row), `test-mapping.md` (a row for `test_return_cycle.gd`), `state.json`, `handoff.md`.
The ids were D-210..OQ-D135 in the plan; the next free ids at T13 were D-229 and OQ-D145 (origin/main had no new commits at the phase boundary).

## QA and fix slots (filled during Verify + QA)
- [x] F1 (0e5c1de) — Codex round 1 blocker 1: a `new_game()` while an ask menu is open no longer starts a run in the new game (null puppy guard, stale request consumed, lock not popped); test added.
- [x] F2 (see git log) — verifier follow-ups 1 and 2 (taken although non-blocking, both tiny): `HomeGuide` hides once `day1.walk_started` is true (the pre-walk checklist never returns after the outing; asserted in `test_home_guidance.gd`); the old game's result text is dismissed before a dead cleanup.
- [x] F3 (aa55a53) — the exported play check follows the ask, act, result leash flow (coordinator's fresh-clone gate on 4534134).
- [x] F4 (round 3, owner-authorized; the third round, beyond the two the QA rule allows; see `qa.md`) — R10e points 1 to 3: the completion effects are applied by `HomeActions` one at a time with the run's game checked
  before each (the result dialogues are text only; `stats` moved into `data/opening/home_actions.json`), the `home_action` lock records the game it was pushed in and is popped only while that game is current;
  regressions use a reset from the old puppy's `stat_changed` with a valid replacement puppy and the reused `home_action` reason; the rationale and evidence wording are corrected in `qa.md` and `evidence/README.md`.
- [x] F5 (round 4, owner-authorized, scoped to the two Codex round-3 blockers only; fix rounds used: 4): (1) a run ended from inside an effect while its game is still the current one (a scene change reaching
  `HomeActions`' listener, a `reset()` that kept the game objects) rolls back what it already applied on the captured objects, so no partial commit stays and the action can be retried; (2) the result text a run opened is
  recorded by id and closed by id when the run is reset, cancelled or ended from inside the text's own start, never a dialogue of another game. Three regressions in `test_home_actions_lifecycle.gd` (two of them fail on the round 3 code).
- Superseded by F4: Codex round-1 blocker 2 (a `stat_changed` listener calling `new_game()` during the result effects) was first dismissed as out of scope, which R10e rejected; F4 fixes it. See `qa.md`.
- Original slot text: fix tasks from the one initial whole-lane review (Sonnet verifier and Codex in parallel); at most two fix rounds; whole-shared-diff coverage when a fix touches `dog_controller.gd`,
  `art_tileset.gd`, `main.gd`, the dialogue data or the published facts; then the exact integrated candidate (all groups, boot, exports) before the coordinator's pre-merge request.

**T13 gate (final, name-verified, Godot seconds):** g1 94, g2 65, g3 63, g4 54, g5 72, g6 52, g7 49 (3197 methods in 218 files, exact per group); boot smoke rc 0, 0 ERROR; `--check-groups-only` OK.
