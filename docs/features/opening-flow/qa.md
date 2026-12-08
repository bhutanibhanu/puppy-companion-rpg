# QA: opening-flow (newest round first)

Reviewers (CLAUDE.md "QA reviewers"): the Sonnet verifier (an Agent subagent, review only) and Codex (`codex exec -m gpt-6-sol`, the project's working invocation), run in parallel once on the whole lane diff
`git diff 5efcb7c..HEAD` at `a2baabe`. Test runs are accepted only with `verify_groups.py` (passed count equals the discovered `func test_` count; a "0 passed" is invalid).

## Round 1 (on `a2baabe`): verifier SHIP, Codex NO_SHIP; fixed in `fix(opening-flow): QA round 1`

### Verifier (Sonnet) report, summarized

**Verdict: SHIP, no blockers.** It confirmed spec 08 (one draw, in `new_game.gd` only, no overlay in the normal game), spec 09 (`Leash.attach()` called on the leash dialogue's end, nothing writes the flag or clears `day1.has_leash`, source-scan test), type safety of every flag read, the gate's lock on every path, the pause menu's restore, and lane conformance (no `class_name`, `project.godot` untouched, every `.uid` committed).
Non-blocking issues it raised, and what was done:

| Finding | Action |
|---|---|
| `opening_flow.gd`: `GameState.new_game()` clears all locks, so the `opening` lock never held and its pop warned ("not held") | **Fixed** (the same finding is Codex's blocker, below) |
| `home_gates.gd`: `_exit_tree` did not bump `_serial` | **Fixed** (bumps it, like the scene-change path) |
| `_check_goal`: the goal flag was set before the wait, so a dialogue open past 60 frames lost the line for good; no tree checks after the awaits | **Fixed**: the flag is set only when the line is about to play, tree checks added; a blocked attempt leaves it unset and the next home dialogue's end retries (test) |
| `_check_goal`: a one-frame gap without a lock (Esc could open the pause menu) | **Fixed**: the lock `opening_goal` is held from the moment the goal is due until it has played, popped on every path and at tree exit (test) |
| `new_game.gd`: names made only of `'` or `-` accepted | **Fixed**: a name needs a letter or a number (test). Non-ASCII digits are accepted on purpose (`\p{N}`) |
| lanes.md §10 still said `Preview (swatches, dev placeholder)` | **Fixed** |
| Coverage gaps (the `opening` lock state, Esc in the goal gap, a long open dialogue, name edge cases, back-and-forward picker) | **Added**: five tests |

### Codex report (verbatim)

## Blockers

- [opening_flow.gd:268](/Users/ray/dev/puppy-companion-rpg-opening-flow/scripts/menus/opening_flow.gd:268) pushes the `opening` input lock immediately before `GameState.new_game()`, which [clears every lock](/Users/ray/dev/puppy-companion-rpg-opening-flow/scripts/core/game_state.gd:58). The opening therefore does not hold its claimed lock through the intro, and its later pop warns that the reason is absent. Move the push after the reset and test that it stays held until control is handed over.

## Non-blocking issues

- [menu_style.gd:15](/Users/ray/dev/puppy-companion-rpg-opening-flow/scripts/menus/menu_style.gd:15) overrides the shared Monogram 16 theme with size 10 throughout the menus. Review the intended menu size and legibility.
- The handoff’s “13 scripts” count lists 15, and [DEV_STATUS.md](/Users/ray/dev/puppy-companion-rpg-opening-flow/docs/DEV_STATUS.md) still says T19–T23 are blocked. These are documentation follow-ups; the substantive handoff claims match the diff.

## Suggested tests

- Assert `opening` remains held during the intro and is removed without a warning when it ends.
- Keep another dialogue open beyond `_check_goal()`’s 60-frame wait and verify the goal line is not marked given without playing.
- Exercise the preview’s missing-art fallback; the current fallback test uses an unknown preset that still loads a sprite.

## Verdict

NO_SHIP

## Reasoning

The opening group passed with 150 discovered and 150 passed, but those tests check the final lock state and miss the reset that removes `opening` early. The lock-order defect is a contract violation on every New Game; the other findings can follow after it is fixed.

Codex's blocker was the same lock-order defect the verifier listed as non-blocking: `push_input_lock("opening")` came before `GameState.new_game()`, which clears every lock, so the intro was not held by the opening's own lock and the later pop warned. **Fixed:** the lock is pushed after `new_game()`, popped on the failure path and at tree exit; tests assert it is held through the intro (with the dialogue lock) and gone when control returns.
Codex's non-blocking items: **menu text forced to size 10 over the shared Monogram 16** (fixed: `MenuStyle.art_font_active()`: with art's font theme the menus set no size of their own, and the creation hint wraps onto two lines; checked in a movie-mode capture, every screen fits), the stale "13 scripts" and the DEV_STATUS wording (fixed), and its suggested tests: the opening lock through the intro (added), a dialogue left open past the 60-frame wait (added), the preview's missing-art fallback (added through `Preview.art_available = false`).

### Verification of the fixes (per the QA rule: targeted)

The fix touches only `scripts/menus/` (no `scripts/core/`, no seam, no saved data, no other lane's paths: true of THAT round's fix diff `a2baabe..8f6cb95`), so the targeted rule applied to it: the tests for each fix (155 opening tests, `verify_groups.py` discovered = passed), all nine groups re-verified before ship, and each reviewer who raised a finding reading only the fix diff (below).

### Result of the targeted verification (reading only the fix diff `a2baabe..8f6cb95`)

- **Codex: SHIP, no blockers.** One non-blocking note: no test exercises the `opening` lock's failure path or its tree-exit cleanup.
- **Verifier (Sonnet): SHIP, no blockers.** Every round-1 item confirmed fixed and tested. Non-blocking: the two `pop_input_lock(LOCK_OPENING)` calls were still unconditional (a double pop with a warning if Main is freed during the intro, and a late `game_started`), the goal coroutine can resume after the tree exit (a guarded no-op), `art_font_active()` caches in a static so only the art-present branch is testable, and no test for tree exit during the goal wait.
- **Follow-up taken after both SHIPs** (small, tested, no shared behavior): `_release_opening_lock()` pops only when held on the success, failure and tree-exit paths, and `begin_game` returns without `game_started` when Main was freed during the intro; new test `test_main_freed_during_the_intro_leaves_no_lock_and_no_late_game_started`. Opening group: 156 discovered = 156 passed.
- **Left as follow-ups (non-blocking, recorded):** a test for tree exit during the goal wait; the static font cache cannot be flipped in a test (the no-art branch is covered by reading); the `opening` failure-path lock is covered by the existing failed-swap test asserting an empty lock set.

**Overall: SHIP from both reviewers after one fix round (of at most two).**

## Verification pass after exports (2026-12-08), done by the lane in place of the owner's playtest

Scope: PR #14 (exports-e1) merged into the lane (`4bc4e1f`, conflicts only in the two sync docs, both sides kept, `export_presets.cfg` and the `project.godot` setting untouched), then the NORMAL game played through real keyboard events and captured (`visual-check.md` section 3), and the reported leak investigated.
Findings, all fixed and tested: typing in the name field failed after arrow-key navigation (a key-up ended the LineEdit's editing; the regression test fails on the old code and passes on the fix), the bottom dialogue box covered the player (the player is now the dialogue `source`), `tests/opening/` was missing from the export check's suite groups (it would have failed `tests/core/test_export_presets.gd` on `main`), and the fixture leak (a self-capturing lambda in the test environment, not production code).
Review of these fixes (the QA rule: targeted, the changed diff only): the Sonnet verifier read `4bc4e1f..9e70d74`: **SHIP, no blockers**. Its non-blocking points were taken: a test that W/S navigation to the name row also types, and the fixture's header comment. **Correction (owner, 2026-12-08):** the statement originally written here, "no Codex re-run: no other lane's code changed", was wrong. The fix round also changed `docs/workflow/export-check.sh`, which the integrator owns, and that triggers the whole-lane review rule (CLAUDE.md QA rule: a fix that touches shared behavior or another lane's paths re-runs both reviewers on the whole lane diff). The verifier's targeted read above therefore does NOT close this round: see "Whole-lane re-review" below. (The earlier lane diff also already carries listed edits to other lanes' files: `data/dialogue/house.json`, `tests/dialogue/test_content_house.gd`, `tests/world/test_walk_content.gd`, `tests/core/test_main_boot.gd`, `scripts/core/main.gd`.)
Evidence: the nine groups verified by discovery count (2090 discovered = 2090 passed, 0 failed); `docs/workflow/export-check.sh` from a fresh clone of the lane (`92b46df`): PASS (suite groups, boot smoke, macOS and Web exports, PCK probes, the exported app's headless boots, the scripted play check).
Not fixed here, relayed: the following puppy is hidden behind a player who walks down (puppy and art lanes).

### Whole-lane re-review (2026-12-08), both reviewers, on `git diff origin/main..HEAD`

Triggered by the integrator-owned `docs/workflow/export-check.sh` change (the correction above). `origin/main` (`bd10535`: docs only, CLAUDE.md and README test-group wording, plan rows, lane prompts) was merged into the lane first with no conflict. Both reviewers read the whole current diff, including the exports merge and the post-playthrough fixes. The full suite (2090, nine groups, each count equal to the discovered methods) and the fresh-clone export chain were not repeated (nothing but docs changed since); each reviewer re-ran only the opening group (159 of 159).

- **Codex: SHIP, no blockers.** Non-blocking: `export-check.sh` was in "Relays" but not in the "Contract changes" table, and the handoff omitted it and had stale counts (all fixed); suggested test: free `OpeningFlow` while the goal coroutine waits and assert nothing starts later and `opening_goal` is released.
- **Verifier (Sonnet): SHIP, no blockers.** It confirmed spec 08 and 09, the lock order and every lock-release path, type safety, the lane conventions, that `project.godot` and `export_presets.cfg` have no diff against `origin/main`, that `data/dialogue/opening.json` is covered by the existing `*.json` export include filter, that the one-token `export-check.sh` change is correct and sufficient, that the other-lane edits are minimal and listed, that the lane changes no puppy positioning or rendering (OQ-D31 is unchanged), and that no test is vacuous. Same documentation notes as Codex (fixed).

**Follow-ups recorded, not done (non-blocking, no code changed after the approvals):**
- `HomeGates._step_back`: after the 30-try loop `place()` has no serial or tree check, and the wait loop calls `get_tree()` without an `is_inside_tree()` guard. Shutdown-only edge case, the lock is still released by `_exit_tree`.
- If the `house.leash` dialogue ended without a `dialogue_ended` (an interrupted dialogue), the leash is collected but not attached until the next visit (the repeat visit re-attaches); a belt-and-braces attach at the gate or the goal could recover it.
- Test ideas: tree exit during the step back, a failed swap followed by a second New Game, Esc during the intro and the swap, a goal coroutine outliving the flow, braces typed into the real name field.

**Overall: both reviewers SHIP on the whole current lane diff. Merge-ready.**
