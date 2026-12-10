# Progress: home-actions

_Plan written 2026-12-10 from design.md · 13 tasks · model claude-sonnet-5-5 (effort high) · awaiting the coordination reviewer's plan
answer (R-plan). Nothing is built before that answer. Milestone mode after it: each task is committed once verified._

## Task list
- [ ] T1 — `HomeSequence` runner and `HomeSequences` data loader (pure logic)
- [ ] T2 — Puppy seams: action pose, hop, bob, leash-line preview (additive)
- [ ] T3 — Prop states: bowl full, hook empty, ball and bone sprites (existing PNGs)
- [ ] T4 — `HomeActions` lifecycle: request, lock, hold, result dialogue, facts, cleanup
- [ ] T5 — First meeting: three choices, temperament choreography, ask/result split
- [ ] T6 — Breakfast: walk to the bowl, eat, bowl full then empty
- [ ] T7 — Leash: hook empty, puppy comes, preview clip, both orders
- [ ] T8 — Toy play: ball roll and chase, tug with the bone
- [ ] T9 — Rest: walk to the bed, circle, lie down
- [ ] T10 — Preparation guidance (unordered checklist)
- [ ] T11 — Outdoor social readability: audit, then narrow narration/timing changes
- [ ] T12 — End-to-end through the real keyboard path, captures and evidence
- [ ] T13 — Docs, contract list, published facts, full gates, handoff

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Build rules for every task

- **Guard:** `bash /Users/ray/dev/puppy-companion-coordination/guard-check.sh` before each task and every 30 minutes.
  `STOP ...` = pause per WORKER_PROTOCOL (`END_STATE: PAUSED_BY_GUARD`).
- **Lease:** every Godot process goes through
  `bash /Users/ray/dev/puppy-companion-coordination/heavy-lease.sh home-actions:<what> -- perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot ...`
  (exit 75 `LEASE_BUSY` = wait and call again, never a failure). One leased command per Godot process or capture.
- **Suite:** the five CLAUDE.md groups, one leased process each, each log checked with
  `python3 -I docs/workflow/suite_groups.py verify . <i> <log>` (name-verified; "0 passed" or a count mismatch fails).
  **Before every commit: all five groups, name-verified.** Focused filters (`-- tests/opening/test_home_...`) are for iteration only.
  `docs/workflow/export-check.sh --check-groups-only` after any test file is added (new files under `tests/opening/` and `tests/puppy/`
  are already in groups 1 and 4 by directory). Boot smoke when scenes or boot code change and before `/ship`.
- **Captures:** read `docs/workflow/seeing-the-game.md` first; copy `docs/workflow/capture_probe.gd`, no `--headless` with
  `--write-movie`, a new folder per attempt under `/Users/ray/dev/puppy-companion-home-actions-scratch/` (outside the repo, never
  `rm -rf`), check every capture with `docs/workflow/frame_check.gd`, open and look at the frames used, never judge frames 0 to 20,
  never `preload()` a game scene at the top of a `-s` probe. Two failed attempts: stop and report. Small derived evidence (contact
  sheets, a few enlarged crops, logs) goes in `docs/features/home-actions/evidence/`; raw PNG sequences stay in the scratch folder.
- **Code rules:** no `class_name`; `const X := preload(...)` and `const Self := preload(<own path>)`; logic in `RefCounted`, nodes thin,
  deterministic, no RNG; loaders validate before side effects and `push_error` naming file and record (D-027); never edit
  `project.godot`, `scripts/core/`, `scripts/dialogue/` or `scripts/npc/`; never set a Linear `texture_filter`; no scaling or rotation
  tweens; tests extend `res://tests/test_case.gd`, every `await` has a budget, inject fresh `SceneRouter` and `UI`, restore `GameState`.
- **No new art:** only existing sheets, poses and PNGs under `assets/`. Needing new pixels = `END_STATE: NEEDS_DECISION ART_PROP <line>`.
- **Paths this lane edits:** `scripts/menus/`, `data/opening/` (new), `data/dialogue/house.json` and `puppy.json`, `tests/opening/`,
  `docs/lanes/opening.md`, `docs/features/home-actions/`; listed: `scripts/puppy/dog_controller.gd`, `scripts/puppy/leash_line.gd`,
  `tests/puppy/`, `assets/tiles/art_tileset.gd`, `tests/art/test_art_tileset.gd`, `tests/art/test_props.gd`, the pinned tests named in
  design §6; sync docs `DECISIONS`, `OPEN_QUESTIONS`, `DEV_STATUS`. Nothing under `assets/actors/`, `assets/characters/`, `assets/dogs/`.
- **Phase boundaries** (before T4, before T12, before QA, before `/ship`): `git fetch origin`, read what changed on `origin/main`
  (planning docs, `dog_controller.gd`, `opening_flow.gd`, `visual.gd`, `art_tileset.gd`, `data/dialogue/`, `reflection-m2`'s `home_facts.gd`),
  merge `origin/main` when other polish lanes have landed, rerun the checks.
- **Ids:** D-210..D-219, A-135..A-139, OQ-D135..OQ-D139, OQ-G65..OQ-G67 only; rows `planned (home-actions)`.
- **Stop and ask** (END_STATE: NEEDS_DECISION): a narrated action that needs new pixels; an encounter-rule change; a `scripts/core/` or
  `scripts/dialogue/` change; a second red run after two fix attempts; the gitleaks hook; Codex or another tool failing.

## Tasks

### T1 — `HomeSequence` runner and `HomeSequences` data loader
- **Goal:** a deterministic, UI-free sequencer and a validated data file, so every later task is data plus a driver.
- **Depends on:** none. **Files:** `scripts/menus/home_sequence.gd`, `scripts/menus/home_sequences.gd`, `data/opening/home_actions.json`
  (one trivial `test` sequence for now), `tests/opening/test_home_sequence.gd`, `tests/opening/test_home_sequences_data.gd`.
- **Acceptance:**
  - Steps `wait`, `walk`, `face`, `pose`, `react`, `hop`, `bob`, `prop`, `ball`, `jiggle`, `mark` run in order against an injected
    driver; `tick(dt)` returns RUNNING, DONE or BLOCKED; a step the driver reports blocked yields BLOCKED once and the sequence is
    inert afterwards (further ticks change nothing); `cancel()` ends it with no DONE; the run is identical for identical inputs.
  - A `wait` of N seconds takes exactly the ticks that sum to N (a large `dt` cannot skip two steps in one tick); a total safety cap
    turns a stuck step into BLOCKED.
  - `HomeSequences.load` validates the schema (unknown op, missing `result`, missing `default` variant, a `walk` target that is not in
    the known target set, non-positive durations, a total above the cap): errors in `get_errors()`, one `push_error` per record naming
    file and id, nothing half-applied, never a crash. `variant_for(sequence, temperament)` returns the temperament variant or `default`.
- **Tests/evidence:** the two test files; mutation check by hand (break the order, the cap, the cancel) and note the red tests in the commit body.

### T2 — Puppy seams: action pose, hop, bob, leash-line preview (additive)
- **Goal:** the minimum puppy-side hooks the sequences need, without a new owner state machine.
- **Depends on:** none (parallel to T1). **Files:** `scripts/puppy/dog_controller.gd`, `scripts/puppy/leash_line.gd`,
  `tests/puppy/test_dog_action_seams.gd`.
- **Acceptance:**
  - `set_action_pose(pose)` returns true only for a **held** player's puppy and a pose in `POSES`; `get_pose()` and `pose_changed`
    follow; no stat, flag, cell, trail or follow change. `clear_action_pose()` is idempotent. `release()`, a scene change, a hold
    transfer, `setup_follow`, `detach_from_player` and leaving the tree clear the pose. Homecoming's own pose is unaffected.
  - `play_hop()` and `play_bob(count, px)` return false (nothing moves) for an unheld or NPC puppy; while running they move only
    `Body` (and its indicator) by whole pixels and restore the exact rest position on completion, `hold`/`release`, tree exit and a
    second call; no scaling, no rotation.
  - `LeashLine.set_preview(true)` makes `is_leash_line_visible()` true indoors **only while the leash is attached** and the preview is
    on; `false` restores the existing rule (outdoors only); all existing `tests/puppy/test_leash_line.gd` cases still pass unchanged.
- **Tests/evidence:** new file above plus the unchanged puppy groups green.

### T3 — Prop states: bowl full, hook empty, ball and bone sprites (existing PNGs)
- **Goal:** the bowl and hook can change state at runtime and the ball and bone can be drawn, with no new pixels.
- **Depends on:** none. **Files:** `assets/tiles/art_tileset.gd` (two `PROPS_CELLS` entries and two pieces), `scripts/menus/home_props.gd`,
  `tests/art/test_art_tileset.gd`, `tests/art/test_props.gd`, `tests/opening/test_home_props.gd`.
- **Acceptance:**
  - `PROPS_CELLS` gains `food_bowl_full` (from `prop_draft_bowl_full.png`) and `leash_hook_empty` (from `prop_draft_hook_empty.png`) at the end, so
    existing cell indexes are unchanged; both pieces keep their logical id and `solid`; `solidity_conflicts()` stays empty; the import
    check and credits tests are green (no file added).
  - `HomeProps` sets the bowl to full or empty and the hook to taken or hanging on the house `Tiles` layer; the grid's solidity at both
    cells is unchanged before and after; `apply_from_flags(state)` shows the hook empty exactly while `day1.has_leash` is Bool true and the
    bowl empty; it is idempotent and safe on a world without the layer.
  - `HomeProps.spawn_ball(world)` / `spawn_bone(world)` create `Sprite2D` nodes with the existing textures, nearest filter, under `Actors`,
    positioned by cell; `clear()` frees them; nothing remains after a scene change or tree exit.
- **Tests/evidence:** the three test files; a single-frame capture of full bowl, empty hook, ball and bone at game scale (evidence folder, checked with `frame_check.gd`).

### T4 — `HomeActions` lifecycle: request, lock, hold, result dialogue, facts, cleanup
- **Goal:** the whole lifecycle table of design §3 working with a fake sequence, before any real choreography.
- **Depends on:** T1, T2, T3 (T3 only for cleanup of props). **Files:** `scripts/menus/home_actions.gd`, `scripts/menus/opening_flow.gd`
  (install the node, retarget meeting end and the leash attach to result ids), `scripts/menus/home_progress.gd` (`is_home_dialogue` includes
  result ids), `tests/opening/test_home_actions_lifecycle.gd`, and the pinned tests that fail because of the id change.
- **Acceptance (each a test):**
  - A request value written by an ask dialogue starts exactly one sequence on that dialogue's `dialogue_ended`; the request is cleared
    when read and on the next ask `dialogue_started`; a request for an unknown sequence or one whose done flag is already true is refused with nothing written.
  - `home_action` is pushed synchronously at `dialogue_ended` (no unlocked frame, asserted with a per-frame lock probe) and popped exactly
    once at the end of the result dialogue, on BLOCKED, on cancel and on exit; never popped when not held.
  - The hold: taken only when the puppy is unheld, released only if taken; an `OpeningFlow` hold is left to the opening; a foreign `hold()` cancels the sequence and is not released.
  - DONE plays the result dialogue (through the injected UI) whose first node writes the flags, stats and `home.*` facts; BLOCKED and
    cancel write nothing (`GameState.to_dict()` identical to before except the cleared request) and BLOCKED toasts a neutral line and allows a retry.
  - Cancel on: scene change, `GameState.new_game()` clearing the lock mid-sequence, `OpeningFlow.reset_for_title`, `title_shown`, the dog freed, Main freed. After
    each: no lock, no hold, no prop state, no sprite, no pending coroutine effect (a stale coroutine does nothing).
  - Repeat: the ask dialogue's done variant starts no sequence; a second E during a sequence is ignored (locked).
  - Pause: with `SceneTree.paused` set the sequence does not advance and resumes without skipping; `PauseMenu.can_open()` is false during a sequence.
  - `HomeProgress` unordered tests, `test_home_gates`, and the leash-first/leash-last tests pass (rewritten only where an id moved).
- **Tests/evidence:** the lifecycle file; full five-group run; the list of pinned tests changed, in the commit body.

### T5 — First meeting: three choices, temperament choreography, ask/result split
- **Goal:** AC-2 visible: kneel (reworded, Q1), call and space show approach, hesitation, contact or retreat by temperament.
- **Depends on:** T4. **Files:** `data/dialogue/puppy.json`, `data/opening/home_actions.json`, `scripts/menus/home_actions.gd` (targets),
  `scripts/menus/opening_flow.gd` (the puppy sits while waiting), `tests/opening/test_home_first_meeting.gd`, `tests/dialogue/test_content_puppy.gd`,
  `tests/opening/test_first_meeting.gd`.
- **Acceptance:**
  - The held puppy sits (`get_pose() == "sit"`) from the start of the game until the meeting begins; the first-meeting menu still has no `cancel_next`
    (test) and Esc does nothing there.
  - For each of 3 choices x (curious, cautious, playful, default): the sequence data matches design §5.1; a driver-recorded run shows
    the beats **approach** (distance to the player decreases), **hesitation** (a stop with the uneasy pose or `...`) for cautious, **retreat**
    (a step that increases the distance) for cautious kneel, **contact** (adjacent, facing the player, happy pose, heart balloon) at the end,
    and a different beat list for each temperament within a choice; every run finishes under the cap from every player-adjacent start cell the data test samples.
  - The result dialogue writes `day1.met_puppy`, the existing stat deltas (numbers unchanged), `home.first_meeting.choice` and `.result`; the
    `result` id in the data equals the node's value (test); no result text contains a word from the dropped list (lap, lick, sock, play-bow, skid, tumble).
  - Interrupted or blocked: no flag, no fact, the puppy is released only by the opening as before, the meeting can be retried; leaving the house early still gives the puppy back.
  - The meeting then ends exactly as before (`_end_meeting`, target freed, kneel reachable afterwards).
- **Tests/evidence:** new test file, the two edited pinned tests; capture: one contact sheet per choice for each temperament (evidence folder), frames inspected.

### T6 — Breakfast: walk to the bowl, eat, bowl full then empty
- **Goal:** the owner's first example, visible.
- **Depends on:** T4 (T3 for the tile). **Files:** `data/dialogue/house.json` (`house.food_bowl` ask/result), `data/opening/home_actions.json`,
  `tests/opening/test_home_feeding.gd`, `tests/dialogue/test_content_house.gd`.
- **Acceptance:**
  - After "Fill the bowl" the bowl tile is full during the sequence, the puppy ends adjacent to the bowl facing it, three bobs happen, the bowl is
    empty again at the end, `day1.fed_puppy`, `energy +10`, `bond +2` (unchanged numbers) and `home.fed.result = ate` are written once, at the result node.
  - Works with the puppy held (meeting pending) and unheld; works for every free player cell adjacent to the bowl; a blocked path (puppy boxed in) toasts and writes nothing.
  - Repeat E shows `already_fed` with no sequence; the three temperaments differ in timing/route (cautious waits, playful hops, curious sniffs); wording drops listed in design §5.2 are absent.
- **Tests/evidence:** the two test files; contact sheet of the sequence.

### T7 — Leash: hook empty, puppy comes, preview clip, both orders
- **Goal:** "remove the leash from its hook and visibly attach it".
- **Depends on:** T2, T3, T4. **Files:** `data/dialogue/house.json` (`house.leash`), `data/opening/home_actions.json`,
  `tests/opening/test_home_leash.gd`, `tests/opening/test_leash_attach.gd`, `tests/dialogue/test_content_house.gd`.
- **Acceptance:**
  - The hook shows empty from the sequence on (and again after re-entering the house while `day1.has_leash`); the puppy ends within one cell of the
    player; the leash-line preview is visible indoors for the clip beat only and hidden after; `day1.has_leash` and `home.leash.result = clipped` are
    written at the result node and `Leash.attach()` runs when the result line ends, inside the lock; a repeat writes nothing.
  - **Unordered:** leash first with the meeting and food pending (the puppy held by the opening is walked to the player and stays held), leash after
    food, leash last: the goal line still plays exactly once, after the last item, and after the attachment (existing test ported); the front-door gate hints are unchanged (AC-3).
  - `leash.attached` is still written only by `Leash.attach()` (the existing scan test passes).
- **Tests/evidence:** the files above; contact sheet of the clip.

### T8 — Toy play: ball roll and chase, tug with the bone
- **Goal:** "roll a visible ball and have the puppy chase it".
- **Depends on:** T3, T4. **Files:** `data/dialogue/house.json` (`house.toy_basket`), `data/opening/home_actions.json`,
  `tests/opening/test_home_toy.gd`, `tests/dialogue/test_content_house.gd`.
- **Acceptance:**
  - Ball: the sprite moves cell by cell along a free line chosen from the player's cell (east, then north, west, south; a line with fewer than 3 free
    cells is skipped; none free = BLOCKED, retryable), the puppy's distance to the ball decreases until it reaches it, the ball moves back toward the
    player, the sprite is freed at the end. Tug: the bone sprite is adjacent between the two, both nudge one pixel for the jiggle beats, the sprite is freed.
  - `day1.played_with_puppy`, the stat numbers (tug `bond +3, energy -8`; ball `bond +2, energy -6, stress -2`), `home.toy.choice` and `home.toy.result = played`
    are written once at the result node. Esc in the toy menu leaves with nothing; the `played` variant starts no sequence.
  - The basket line and the result lines name the bone, not a rope or a duck; none of the dropped phrases of design §5.4 remain.
- **Tests/evidence:** the files above; contact sheets of both toys; a check that no sprite or tile state survives a scene change.

### T9 — Rest: walk to the bed, circle, lie down
- **Goal:** rest is visible and honest.
- **Depends on:** T2, T4. **Files:** `data/dialogue/house.json` (`house.bed`), `data/opening/home_actions.json`, `tests/opening/test_home_rest.gd`.
- **Acceptance:**
  - The puppy ends on a free cell beside the bed (never on the bed tile), turns through four facings, sits, lies down (`get_pose() == "lie_down"`),
    shows `zzz`, then stands; the bed tile is never entered.
  - `day1.puppy_rested`, `energy +15, stress -5` and `home.rest.result = rested` are written once at the result node; a repeat shows `rested` with no sequence.
  - The pose is cleared and the hold released on every end path (cancel tests from T4 re-run for this sequence).
- **Tests/evidence:** the test file; contact sheet.

### T10 — Preparation guidance (unordered checklist)
- **Goal:** the path (meet, breakfast, leash, outside) is readable without enforcing an order.
- **Depends on:** T4. **Files:** `scripts/menus/home_guide.gd`, `scripts/menus/opening_flow.gd` (install), `tests/opening/test_home_guidance.gd`.
- **Acceptance:**
  - The guide lists the three items from `HomeProgress` flags only, ticks each when its flag is Bool true in any order, shows "Ready: the front door" when
    `is_ready`, and is hidden outdoors, during a dialogue and during a sequence, on the title and after `reset_for_title`.
  - It never changes `HomeProgress`, the gate or any flag; the door hint tests are unchanged and green; the interact cue is untouched.
  - Unobtrusive: a small label in a corner at reduced alpha with the project font, no animation; checked in a capture at 1x and 2x indoor framing (frame_check OK, frames inspected).
- **Tests/evidence:** the test file; one capture per state (none done, partial, ready).

### T11 — Outdoor social readability: audit, then narrow narration/timing changes
- **Goal:** the Emma and Cooper and Mrs. Wilson moments read as approach, hesitation, contact and retreat where the code already does them.
- **Depends on:** T4. **Files:** `docs/lanes/opening.md` (the audit table), and only if the audit justifies it: narration strings and timings in the data
  the encounter and petting scenes already read. No `scripts/encounter/` or `scripts/npc/` logic edit.
- **Acceptance:**
  - An audit table (narrated outcome versus what the sprites do now, per branch) is written first. Where narration and sprites already agree, no change.
  - Any change is narration or a timing already in data, with a test that the encounter outcomes, stat effects, tags, rewards, cooldowns and success paths
    are byte-identical before and after (existing encounter and npc tests unchanged and green).
  - If readability needs an encounter-rule or staging change: stop with `END_STATE: NEEDS_DECISION` and the question in the status file.
- **Tests/evidence:** the audit table; existing encounter/npc groups green; captures of the changed moments if any.

### T12 — End-to-end through the real keyboard path, captures and evidence
- **Goal:** prove the whole preparation path as a player would see it, and collect the evidence.
- **Depends on:** T5 to T10 (T11 if it changed code). **Files:** `tests/opening/test_home_prep_flow.gd`, evidence under `docs/features/home-actions/evidence/`.
- **Acceptance:**
  - A test drives the real UI and key path for: meet then food then leash; leash then food then meet; food, play, rest, leash, meet; each ends at the door with
    the goal line once and no stuck lock (`GameState.get_input_lock_reasons()` empty) and no hold left on the puppy after the meeting.
  - Fixtures versus normal play are labelled in the test names and the report.
  - Captures (movie mode, not headless, after reading the guide): a normal-pace run of the five sequences and the guidance, contact sheets per sequence,
    `frame_check` OK on each folder, the inspected frames listed with the beat they show (approach, hesitation, contact, retreat, bowl full/empty, hook
    empty, ball in flight, lying down). Anything not shown is reported, not claimed.
- **Tests/evidence:** the test file; the evidence index in `evidence/README.md` with the paths and the checks.

### T13 — Docs, contract list, published facts, full gates, handoff
- **Goal:** the lane is documented and mergeable.
- **Depends on:** all. **Files:** `docs/lanes/opening.md` (notes, **Contract changes**, published facts and result ids, the sequences, lifecycle table),
  `docs/DECISIONS.md` (D-210.. `planned (home-actions)`), `docs/OPEN_QUESTIONS.md` (OQ-D135.. incl. the outdoor `kneel()` toast follow-up and QUICK-mode note), `docs/DEV_STATUS.md`,
  `docs/lanes/puppy.md` (the new seams), `docs/workflow/lanes.md` §10 only if an API summary line changes, `state.json`, `handoff.md` (pipeline).
- **Acceptance:** all five groups name-verified, boot smoke 0 `ERROR`, `export-check.sh --check-groups-only` OK; `git diff --stat main...HEAD` touches only the
  paths listed above; the published fact names match `scripts/day/home_facts.gd` on `origin/feat/reflection-m2` or `main` (re-read at the boundary; a
  mismatch is reported to the coordinator, not fixed in that lane's file).

## QA and fix slots (filled during Verify + QA)
- [ ] F1.. — fix tasks from the one initial whole-lane review (Sonnet verifier and Codex in parallel); at most two fix rounds; after fixes, targeted verification only
  unless the fix touches shared behaviour (`dog_controller.gd`, `art_tileset.gd`, the dialogue data, the published facts).
