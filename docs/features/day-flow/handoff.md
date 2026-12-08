# Feature Handoff: day-flow

Plan alignment: mvp-plan @ 275bf29 (design written against it; reread at `origin/main` 81e9322: the only plan change since is an added art-completion row, nothing in this lane's beats) · serves AC-9, AC-10, AC-14 · beats 4, 5 · pending: natural playtime measurement (OQ-D60), PD-2 only if the schedule slips

## Goal
The end of the first outing: after the walk, re-entering the house asks "Done with the walk for today?"; Yes runs the verified homecoming, the four-line recorded-fact end card, "Thanks for playing" with "Back to the menu" and "Quit", and "Back to the menu" starts a genuinely fresh session (design.md, mvp-plan beats 4 and 5).

## Files changed
About 103 files (`git diff --stat origin/main...HEAD` has the exact figure; the count moves with each commit). By area:
- Day lane: `scripts/day/` (7 scripts), `data/day/day.json`, `tests/day/` (16 files, 369 tests), `tests/fixtures/day/`, `docs/lanes/day.md`, `docs/features/day-flow/` (design, progress, visual-check, verification, captures).
- Core, additive: `scripts/core/main.gd` (`_install_day`, `get_day_flow`, the return-to-title API and signals), `scripts/core/scene_router.gd` (`reset_session`).
- Opening lane's files, additive: `scripts/menus/opening_flow.gd` (`reset_for_title`, three session guards), `scripts/menus/home_gates.gd` (`reset`).
- Tests outside the lane: `tests/core/test_session_reset.gd`, `tests/core/test_return_to_title.gd`, one assertion in `tests/core/test_main_boot.gd`, **two isolation lines in `tests/opening/test_home_gates.gd`** (owner-approved: `day1.walk_finished` set as a test precondition; no production bypass; `opening_env.gd` untouched).
- Integrator change assigned by the planning chat: the five-group test split (`docs/workflow/export-check.sh`, `docs/workflow/suite_groups.py`, `tests/core/test_export_presets.gd`, `CLAUDE.md`, `README.md`, `docs/workflow/exports.md`).
- Sync docs: `DECISIONS.md` (D-120 to D-128, A-060 to A-065, `planned`), `OPEN_QUESTIONS.md` (OQ-D29 resolved, OQ-D60), `DEV_STATUS.md`, `technical-design.md` section 3, `lanes.md` section 10.

## How to run
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .` (needs the import step once per worktree). Walk through the opening, leave the house, walk, re-enter the house.
- Suite: five bounded groups (CLAUDE.md Commands), each `perl -e 'alarm 120; exec @ARGV' .../Godot --headless --path . -s tests/run_tests.gd -- <group filters>`. `docs/workflow/export-check.sh --check-groups-only` checks the assignment in seconds.
- Boot smoke: `... --headless --path . --quit-after 300`.
- Captures: `docs/workflow/seeing-the-game.md`; results in `docs/features/day-flow/visual-check.md` and `captures/final/`.

## Expected behavior
- Re-entering the house after the first exit asks "Done with the walk for today?" (Yes / Not yet). Not yet and Esc keep the outing; the prompt returns on a later entry. It waits while any lock is held or a scene swap runs.
- Yes: once only. Locks `day_finish`; sets `day1.walk_finished`; world phase `RETURN_HOME`; `Leash.detach()`; `play_homecoming()`; waits (capped) and checks what the puppy really did; narration at the top of the screen; four lines from recorded facts only; the card; playtime recorded.
- Card: beat 1 title and four lines with Continue; beat 2 "Thanks for playing", "Back to the menu" (default), "Quit". Esc does nothing.
- Back to the menu: a fresh session (new `GameState`, a new puppy, directors and opening state reset, home music back, gameplay sounds disarmed and re-armed by the next game, volumes untouched). Refused (false, nothing changed) while a dialogue, choice or the pause menu is open or a transition runs.

## Test plan
Automated: 2703 passed in five groups (1763, 62, 350, 159, 369), each equal to its discovered count; boot smoke 0 `ERROR`; the whole-cycle tests in `tests/day/test_return_cycle.gd` (outing, ending, title, a different new puppy, a second game) and `tests/core/test_return_to_title.gd`; re-entry with `walk_finished` unset (prompt appears, Not yet/Esc preserve, Yes finishes once) in `tests/day/test_outing_reentry.gd` and the prompt tests; content guards in `tests/day/test_day_content.gd`.
Manual / not automated: the export check on the PR head (the split changes `export-check.sh`); a natural, untimed playthrough for AC-14 (OQ-D60); OQ-D31's outdoor walk.

## Known risks
- Shared lifecycle: `Main.return_to_title()`, `SceneRouter.reset_session`, `OpeningFlow.reset_for_title`. If something stale survives a return (a connection, a lock, a hold, an NPC), look at `tests/day/test_return_cycle.gd` first.
- The group split: a new test file not in a group fails `--check-groups-only` and `test_export_presets.gd`, by design.
- Real-time waits in a few integration tests failed once each under heavy machine load earlier (passed on rerun; not in the final run).

## Open questions
- OQ-D60: natural playtime (AC-14) needs timed human players. No scripted duration is claimed.
- Card line 2 and the homecoming narration say much the same thing (asserted on purpose in `test_outing_homecoming.gd`); an owner wording choice.
- QA round 1 changed two things after the first handoff: the phase now also rechecks on the tick after `dialogue_ended` (a discovery writes its flag after its dialogue ends), and the `sit` homecoming text no longer says "happy to be home" (no recorded fact supports an emotion): narration "... sits down beside you, home again.", card "... came home and sat down beside you." See `qa.md`.
- With no puppy in a fixture the narration says "your puppy is home with you." in lower case (edge, tests only).
- OQ-D31 not observed or cleared in captures. The "!" emote on a lying puppy is the puppy lane's.
- The export check was not run by this lane.
