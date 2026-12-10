# home-actions QA (newest round on top)

## Owner decision after round 4 (2026-12-10, coordinator)

The owner accepted the three Codex round-4 findings as open follow-ups instead of a fifth round, and asked to merge PR #25 on that basis, subject to the coordination reviewer's approval. This overrides the Codex NO_SHIP on the owner's authority; it is not a Codex SHIP. All three need a listener that starts a new game, resets `HomeActions` or changes scene from inside a home action's result effects or text, which no code does today. They are recorded as OQ-D147 in `docs/OPEN_QUESTIONS.md`. The sixth gate (exact-head fresh-clone `export-check.sh`) is run by the coordinator on the head that carries this note.

## Round 4 (2026-12-10, owner-authorized, scoped ONLY to the two Codex round-3 blockers): NOT SHIPPABLE, Codex NO_SHIP again

**Fix F5 (commit f3a5f83), `scripts/menus/home_actions.gd` only plus tests and docs:**
1. A run ended from inside `_commit_effects` while its captured puppy and flags are still the current game's (a scene change reaching the executor's `scene_changed` listener, a `reset()` that kept the game
   objects) rolls back what it applied (the done flag, the facts and the stat deltas, run-scoped on the captured objects) and can be retried; a replaced game is never written to.
2. The result dialogue a run opened is remembered by id (`_result_shown`) and closed by id (`_dismiss_result_by_id`, only while the UI still shows that id) in `_cleanup` for every non-committed outcome, on the dead
   commit path and in `_play_result` when the session or phase changed during the play call (a reset from the text's own `dialogue_started`).
3. Regressions in `tests/opening/test_home_actions_lifecycle.gd`: `test_a_cancel_from_inside_an_effect_leaves_no_partial_commit_and_the_action_can_be_retried` (a `Events.scene_changed` emitted from the old puppy's
   `stat_changed` during the stat effect; flag, fact and stats restored, retry commits) and `test_a_reset_from_the_result_texts_own_start_closes_the_old_text` (new game plus `HomeActions.reset()` from the result's
   `dialogue_started`); both fail on the round 3 code (checked by restoring the old file). `test_a_dead_run_never_closes_a_dialogue_of_the_new_game` is a guard test only (the verifier notes it passes on the
   old code too).

**Evidence on f3a5f83:** all 7 groups name-verified (g1 94, g2 64, g3 62, g4 54, g5 74, g6 51, g7 49 s, 3207 methods in 218 files, each group under 120 s); boot smoke rc 0 and 0 ERROR; `docs/workflow/export-check.sh`
run by me on the pushed head in a fresh scratch dir under the heavy lease: **PASS** (3207 passed = 3207 discovered, exports, pack probes, exported-app boots, play check with the same STEP lines as the source
tree, 503 s).

**Targeted QA on the fix diff `c62950a..f3a5f83`:**
- **Sonnet verifier: SHIP**, no blockers, three follow-ups (not taken): the guard test passes on the old code too; `_rollback` reverts the whole stat delta since the snapshot, not only what the effects added
  (the proof-failure path already did, not a regression); an interruption after the proof passes from a same-game listener of the result text keeps the committed effects, so the action cannot be retried
  (the commit is complete, a product call).
- **Codex: NO_SHIP**, three blockers, all re-entrancy hazards beyond the two scenarios the round was scoped to:
  1. `home_actions.gd:420` (`_rollback`): it restores every captured flag and stat, including changes the run did not make: a `stat_changed` listener that raises `confidence` and then cancels the run has that
     independent gain removed. Suggested fix: record the flags and actual stat deltas each effect applied and undo only those.
  2. `home_actions.gd:458` (`_dismiss_result_by_id`): matching the dialogue id does not establish ownership: while cleanup advances the old result, a `dialogue_ended` listener could open a new game's dialogue
     with the same id and the loop would close it. Suggested fix: guard dismissal with a dialogue instance or generation token.
  3. `home_actions.gd:448` (`_play_result`): a result-start listener that calls `new_game()` and `reset()` and then opens a new dialogue with a different id lets the old director queue the result's second
     line into it; the id check skips dismissal and stale result text stays in the new game. Suggested fix: stop or isolate the old result presentation when the run ends.

**Outcome:** one reviewer says NO_SHIP, so under the owner's instruction for this round there is no round 5: the work stops here (`END_STATE: BLOCKED`). The three Codex findings and the verifier's follow-ups are the
open list for whoever decides the next step. Fix rounds used: 4 (rounds 3 and 4 owner-authorized).

## Round 3 (2026-12-10, owner-authorized beyond the two rounds of the QA rule; scope = R10e points 1 to 5 only): NOT SHIPPABLE, Codex NO_SHIP

**Correction of the earlier rationale (R10e point 3).** Round 1 dismissed Codex's second blocker as "out of scope" and said CLAUDE.md forbids `new_game()` while a dialogue is open. The prohibition is a note in
`docs/lanes/opening.md:179` ("Do not call `GameState.new_game()` while a dialogue or the pause menu is open"), not in CLAUDE.md, and it does not satisfy R9e2 condition 2 ("a `new_game()` callback during
effect application receives no remaining old-game effects and no rollback writes"). That condition was **not waived**; round 1 wrongly treated it as met. No production stat listener resets the game today, but that
is context, not the stronger guarantee that was accepted.

**Fix F4 (commit 08cfef9):**
1. Completion effects bound to the run's game: the done flag, stat deltas and published facts are authored in `data/opening/home_actions.json` (`stats` per variant, `HomeSequences.effects_for`), applied by
   `HomeActions._commit_effects` one at a time through `DialogueRules`, checking the run's session, `GameState.puppy` and `flags` objects and the run id before each effect; the result dialogues in `house.json` and
   `puppy.json` are text only and shown only after every effect landed and was read back. No dialogue-engine or `scripts/core/` edit.
2. Lock ownership captured at pre-arm: `_lock_flags` records the game the `home_action` lock was pushed in; releases pop it only while that game is current; the lock is pushed only when not already held.
3. Regressions (`tests/opening/test_home_actions_lifecycle.gd`): a reset fired from the OLD puppy's `stat_changed` during the actual stat effect with `new_game(null, PuppyState.from_balance())`, new-session flags and a
   `home_action` lock of the reused reason (no old flag, fact, reward, rollback or result UI reaches the new game, its own lock is kept); a dead run never pops a same-named lock of the new game; an interrupted
   same-session result keeps its committed result; the failing-proof test now provokes the failure with a clobbering `stat_changed` handler. Content tests keep their old stat and fact assertions through
   `tests/opening/home_commit.gd` (the same `effects_for`) and a new test pins that every result dialogue is text only; loader tests cover `stats` validation and effect order.
4. Evidence wording (R10e point 5): `home_tick_scale` 4 tests are **accelerated integration tests**; the scaled clock also drives `HomeProps.tick` (glide, nudges) and the facing timing, only the grid steps stay real;
   the README claim that the viewport is 480x270 at any window size is removed (the height follows the window under the project's `expand` behaviour; camera-fix measured 480x301 fullscreen); the still tug sheets do not by
   themselves show two-party pulling and a short normal-pace motion check stays part of visual acceptance. The native display and full normal-outing gaps stay open.

**Evidence on 08cfef9:** all 7 groups name-verified (g1 92, g2 65, g3 61, g4 54, g5 73, g6 51, g7 49 s, 3204 methods in 218 files, each group under 120 s); boot smoke rc 0 and 0 ERROR; `docs/workflow/export-check.sh` run by me on the
pushed head in a fresh scratch dir under the heavy lease: **PASS** (3204 passed = 3204 discovered, exports, pack probes, exported-app boots, play check with the same STEP lines as the source tree, 506 s). The first attempt crashed
inside Godot's own import (signal 11 in a worker thread, no project error, `FAIL import (exit 134)`); the identical command on the same head in a new scratch dir passed.

**Targeted QA on the fix diff `32c8183..08cfef9`:**
- **Sonnet verifier: SHIP**, no blockers, four follow-ups (not taken): lock ownership keyed on the flags object would leak if a future save/load (`from_dict`) replaced flags while the lock is held (no caller today);
  `_dismiss_result()` runs on a dead commit although no result text was played (would only matter if the new game opened a dialogue synchronously inside the effect callback); an early return when a same-session
  cleanup interrupts the effect list leaves the done flag without rollback (no listener does this today); the ask with a pre-held foreign `home_action` lock starts no run and has no test.
- **Codex: NO_SHIP**, two blockers, both about a callback fired from inside the effects or the result text:
  1. `home_actions.gd:390`: a `stat_changed` listener that triggers a scene change during the stat effect runs `_cleanup("cancelled")`; effect application then returns at the next guard without rollback, so the old game keeps
     the done flag and some stat changes while the published facts are missing (and the done flag prevents a retry). Suggested fix: compensate effects already applied when a same-game run is cancelled during commit.
  2. `home_actions.gd:333`: a result dialogue's `dialogue_started` listener that starts a new game and calls `HomeActions.reset()` changes the phase while `_play_result()` opens the text, so `_commit()` returns before its
     stale-session dismissal and the old result text stays open over the new game. Suggested fix: close result UI owned by the stale run on reset and on that re-entrant return path without closing a new game's dialogue.

**Outcome:** one reviewer says NO_SHIP, so under the owner's instruction for this round there is no round 4: the work stops here (`END_STATE: BLOCKED`). The four verifier follow-ups and the two Codex findings are
the open list for whoever decides the next step. Fix rounds used: 3 (the third owner-authorized).

## Round 2 (2026-12-10): coordinator's fresh-clone gate on PR head 4534134 failed at the exported play check

**Failure:** `docs/workflow/export-check.sh` step 8 (`export_play_probe.gd`, built into a scratch exported macOS app) pressed E on the leash hook and expected `house.leash` to need two Enters; with the ask, act, result flow the ask closes after one Enter ("CHECK FAIL the leash dialogue has more than one line (pressed Enter 1 times)"). A broken build-path check caused by this lane's change (a blocker class under CLAUDE.md), missed because I ran the suite and boot smoke but not the full export check on the last head.

**Fix F3 (aa55a53):** the probe follows the new flow with real `InputEventKey` events: E opens the ask `house.leash` (one line), Enter closes it, bounded wait (15 s) for the result `house.leash_clipped`, assert its text and that `day1.has_leash` and `leash.attached` are true while it shows, Enter closes it, then assert both stay true and `home.leash.result` is `clipped`. Clear CHECK lines; the STEP lines carry no timings so the source-tree and exported-build comparison still works. `export_play_build.py` now rewrites every `root.` reference (the probe reads `GameState`). `export-check.sh` step label and `docs/workflow/exports.md` updated.

**Verification:** source-tree probe `PLAY OK`; `docs/workflow/export-check.sh` run by me in a scratch dir on the pushed head aa55a53 under the heavy lease: **PASS** (3198 passed in 7 name-verified groups: 94, 64, 63, 55, 73, 51, 49 s; boot smoke 0 ERROR; macOS and Web exports; PCK probes; exported-app boots; play check "same STEP lines as the source tree"; 507 s total). Codex read only the fix diff `4534134..aa55a53`: VERDICT: SHIP, no blockers. Fix rounds used: 2 of 2 (round 1 F1 and F2, round 2 F3).

## Round 1 (2026-12-10): Sonnet verifier and Codex (gpt-6-sol) in parallel on `git diff main...HEAD` at 06fce4c

Gate before QA: all 7 groups name-verified, boot smoke 0 ERROR (progress.md, T13).

**Codex: NO_SHIP, two blockers**
1. `home_actions.gd:197`: `GameState.new_game()` while a home ask menu is open, then a choice, writes `home.request` into the new game and `_start_run()` reads a null puppy. **Fixed in F1 (0e5c1de)**: `_on_dialogue_ended` drops a dead ask (checks the lock it owns and the puppy), consumes the stale request and never pops a lock of the new game. Test: `test_a_new_game_while_the_ask_menu_is_open_starts_no_run_in_the_new_game`.
2. `home_actions.gd:373`: a `stat_changed` callback that calls `new_game()` during the result effects would let the next effect write into the new game. **Not changed:** it needs a listener that resets the game inside a stat change, which nothing in the project does, and CLAUDE.md forbids `new_game()` while a dialogue is open. The run already ends dead (`_session_alive()` after the effects) and writes nothing of its own afterwards; the remaining effects belong to the dialogue engine (`scripts/dialogue/`, not this lane's). Recorded here as a follow-up for the dialogue lane if a reset-from-listener ever becomes real.

**Verifier (Sonnet): SHIP, no blockers, two follow-ups, both taken in F2**
1. `home_guide.gd`: the checklist could show again in the house after the outing. Fixed: hidden once `day1.walk_started` is true (asserted).
2. `home_actions.gd` commit: the old game's result text stayed open on the dead path. Fixed: `_dismiss_result()` before the dead cleanup.

**After the fixes:** groups 4, 5, 6 and 7 re-run name-verified (g4 55 s, g5 73 s, g6 51 s, g7 49 s; 3198 methods). The fixes touch only lane-owned `scripts/menus/` files and their tests (no `scripts/core/`, no lanes.md §4/§11 seam, no saved data), so per the QA rule they get targeted verification, not a whole-diff re-run.

**Targeted re-verification (Codex, reading only `git diff 06fce4c..HEAD -- scripts tests`):** VERDICT: SHIP (blocker 1 fixed, no new crash, lock leak or wrong behavior). Fix rounds used: 1 of 2.
