# home-actions QA (newest round on top)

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
