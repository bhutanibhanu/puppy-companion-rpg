# home-actions QA (newest round on top)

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
