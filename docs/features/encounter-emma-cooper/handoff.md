# Feature Handoff: encounter-emma-cooper

Plan alignment: mvp-plan @ d2f5aac · serves AC-5, AC-6, AC-7 · beats 3 · pending: PD-4 (not used)

## Goal
Slice A of the first outing: the complete Emma & Cooper encounter of spec 02 (§14 prototype in full) on the current
graybox, with stat-dependent reactions, overwhelm and recovery, stats applied once, behavior tags for the reflection,
a temporary Cooper, and taking control of Emma. Design: `design.md` (read §14 "As built" for the deviations).
Lane notes and the published interface: `docs/lanes/encounter.md`.

## Files changed
54 files, about 16.8k lines, mostly new code and tests under the lane's own paths (`scripts/encounter/`,
`data/encounters/`, `scenes/debug/encounter_test.tscn`, `tests/encounter/`). Run
`git diff --stat origin/main..HEAD` for the list. **Changes outside the lane's paths (all listed, additive):**
- `scripts/npc/npc_actor.gd` (+129): control of Emma (S3) and the talk override (S4).
- `scripts/core/main.gd` (+40): `_install_encounters()`, `get_encounter_director()` and the install order (D-052).
- `data/npcs/emma.json` (1 string): the notice bubble text from spec 02 §8.
- `tests/core/test_main_boot.gd` (one new test), `tests/npc/test_npc_db.gd` (one expected string, the bubble text).
- Docs: DECISIONS D-047..D-059 and A-022..A-025 (`planned`), OPEN_QUESTIONS, DEV_STATUS, technical-design, lanes.md §10/§11.
No change to `project.godot`, `scripts/puppy/`, `scripts/world/`, `docs/specs/`, `docs/mvp-plan.md` or `docs/GAME_DESIGN.md`.

## How to run
- Suite: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`
  (983 passed, 0 failed; about 90 s). Boot smoke: `... --headless --path . --quit-after 300` (exit 0, zero ERROR lines).
- Play: run the game, walk to the park (south), press E facing Emma. Or run the test scene
  `scenes/debug/encounter_test.tscn` (F6 temperament, F7 stat presets, F8 restart, F9 reload tuning).
- Owner's manual checklist: `visual-check.md`.

## Expected behavior
- Emma's bubble reads "Aww, is that your puppy? He's adorable!". Q shows two short lines and the distance in words.
- E on Emma (until completed) starts the conversation: two optional questions, then decline / watch / gradual greeting.
- Watch or greet: Emma walks a few steps (her own pace) to a spot with room, Cooper trails her, the dogs end 5+ cells apart.
  No room: she offers watch-from-here or goodbye.
- Greeting: zones by Manhattan distance between the dogs. Approach zone pauses for a checkpoint (Continue slowly / Give them more
  room / Ask Emma to hold Cooper / End). "Give them more room" moves Emma and Cooper away from the puppy, with Cooper inside the
  two-cell lead at every step. Pushing too far overwhelms the puppy, Emma steps in, and a recovery menu follows.
- Outcomes: POSITIVE_GREETING, CALM_OBSERVATION, SUCCESSFUL_INTERVENTION, OVERWHELMED, DECLINED (no penalty). Recorded once through
  `GameState.record_encounter`; the tags go to the flag `encounter.emma_cooper.tags`; the stats change once; `completed` is
  emitted only after all three are in place. A second completion changes nothing.
- A failed scene swap mid-encounter cancels it without recording, Cooper is put back on the grid beside Emma, and the encounter
  is available again.

## Test plan
- Automated: pure rules, session, stage search, loader; real-controller integration tests (real PlayerController, DogControllers
  and NpcActor on the real neighborhood world, fresh router/UI) for staging, blocked staging, give room, overwhelm/recovery,
  contact, no-swap guard, safe retreat, completion once-only, every teardown reason, a forced router rollback, the branch matrix,
  the director, the camera, the test scene. Mutation checks were done on the rollback repair.
- Manual / visual: movie-mode capture of the calm, greeting and overwhelmed branches (see `visual-check.md`). Not yet playtested
  by the owner.

## Known risks
- Feel is all provisional (numbers in `data/encounters/emma_cooper/tuning.json`). `staging.retreat_steps` is validated but unused.
- `Stage.find` can pick a geometry where dog contact is physically impossible (a fence between the dogs).
- Freeing a controller mid-conversation while Emma persists leaves her Interactable busy (unreachable in the game today; a test
  documents it).
- Full suite wall time (about 90 s) is close to the 120 s alarm in CLAUDE.md.
- `npc_actor.gd` and `data/npcs/emma.json` are also edited by npc-m2 (PR #7, not merged): whoever merges second keeps both sides.
  Decision ids were renumbered past npc-m2's (D-044..D-046, A-019..A-021) and main's D-043.

## Open questions
- OQ-G17..G20 (tier thresholds and numbers, contact at tier 1, `leave_radius`, whether Step Back should move the player),
  OQ-D14..D16 (a stage rule, the 5-option menu, suite time). Each has a reversible assumption in DECISIONS.
