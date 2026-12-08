# QA: day-flow (newest round on top)

## Integration round (overnight coordinator, 2026-12-08): coordination review R6 and the merge (PR #20, `f34a7e6`)

- **Integration merges on feat/day-flow (coordinator):** `9429b22` merged main `1ac49a1` (the test-suite split, landed on main as
  `b3c603f` per R4 option C, and art-completion #18); `3a25d25` merged npc-m4 `3a956af`; `3d4a692` merged main `1bf4b06` (#19). Doc and tooling
  conflicts only: main's `suite_groups.py` (stricter verify: method names, FAIL lines, last-line summary, empty group, selftest), main's
  `export-check.sh` plus this lane's `tests/day/` group, this lane's 5-group wording, unions of the sync-doc rows. Canonical fresh-clone check
  on the combined tree `93dd59b1`: PASS, 396 s, 2761 tests.
- **R6 revise (coordination reviewer):** the card's "changed" line claimed "{puppy} has met Mrs. Wilson, and she is a familiar face now" on the
  player's `met` alone (also Esc and a polite decline, where npc-m4 records no puppy familiarity). **Fix `c4f56be`:** the rule needs
  `familiarity {"mrs_wilson": "met"}` plus the exists guard (data only); `tests/day/test_day_content.gd` corrected; new
  `tests/day/test_reflection_mrs_wilson.gd` builds Esc, decline, avoided touch and comfortable petting through the real NpcMemory and
  NpcPetting and reads them through ReflectionSources and ReflectionRules. Mutation check: the old rule fails 3 tests.
- **Targeted reviews of the fix diff:** Sonnet verifier **SHIP** (non-blocking: the content fact guard checks only emma/cooper familiarity;
  "familiar face" also fires for an avoided touch, which is accurate; the dead did-rules belong to OQ-D101). Codex **SHIP**, no issues.
- **Canonical fresh-clone check on `c4f56be`:** PASS, 395 s, 5 groups 1821/62/350/159/373 = 2765, method-name verified, exports, probes,
  exported boots and PLAY OK. R6b approved the merge; merged tree `136f8ee5` equals the checked tree.
- **Follow-up (not implemented):** OQ-D101, the did-rules for Mrs. Wilson use Emma's tags and a `stressful` tone and never fire; her card line
  is the true but generic one. A data-only mapping of her outcome ids, wording reviewed by the owner.

## Round 1 (2026-12-08), whole-lane diff, both reviewers in parallel

Diff reviewed: `git diff origin/main...HEAD` at the pre-QA handoff commit: the day lane, the shared lifecycle changes (`main.gd`, `scene_router.gd`, `opening_flow.gd`, `home_gates.gd`),
the cross-lane test edits (`tests/opening/test_home_gates.gd`, `tests/core/`), and the five-group test split (`export-check.sh`, `suite_groups.py`, `CLAUDE.md`, `README.md`, `exports.md`).

### Sonnet verifier: SHIP, no blockers
Checked on a code read: every lock popped once (`day_finish`, `day_end`, `returning`, `scene_transition`); coroutines resuming after a reset do nothing (`DayFlow._serial`, `OpeningFlow._session`
with three guards, `HomeGates._serial`); no doubled `Events` connections; audio's `title_shown` hook intact; `Leash.detach` runs once; `WorldPhase.set_phase` is the only phase writer; four
autoloads, `project.godot`, specs, `GAME_DESIGN.md`, `mvp-plan.md` and `opening_env.gd` untouched; the two `test_home_gates.gd` edits are the helper and two calls, no assertion changed; the group
check cannot pass vacuously, and CLAUDE.md equals `GROUPS_LIST`.
Non-blocking, with what was done:
- Lane table row for `test_main_boot.gd` mis-described the assertion and omitted two new core test files: **fixed** (`docs/lanes/day.md`).
- Handoff counts stale: **fixed** (it now points at `git diff --stat`).
- `ReflectionSources._puppy` read `puppy.get("name")` with no puppy: **fixed** with a guard and a test.
- OQ-D29 "not moved to Resolved": it is in Resolved (annotated approved and built, pending the merge). No change.
- `request_return_to_title()` could return true and then fail if the router were not in the tree (unreachable in practice); a New Game chosen inside the 0.25 s fade-in after a return would be refused by `go_to`
  (not reachable through the creation screens); the old puppy is `free()`d rather than `queue_free()`d (safe today, it runs from a tween resume); an untested `reset_session` refusal path; Esc or "Not yet"
  during the settle wait; real-time waits in two integration tests. **Left as follow-ups**, none changes player-facing behavior today.
- Owner review items (not defects): the "changed" line maps stat deltas to words (design §5 approves it, no numbers or temperament words appear); "next" lines suggest a question to players who skipped one,
  check against AC-10's equal warmth.

### Codex (gpt-6-sol): NO_SHIP, two blockers
1. **A first discovery may leave the world phase at `FIRST_EXIT`.** Confirmed: `Discovery.interact` writes `walk.discovered.*` after its dialogue ended, and the only check ran inside `dialogue_ended`;
   the existing tests set the flag before the signal, so they missed the real order. **Fixed:** `DayFlow` sets `_phase_recheck` on `dialogue_ended` and rechecks once on the next tick (pause-safe, no timer),
   `reset()` clears it. Two new tests in `tests/day/test_day_flow_core.gd` use the real order (signal, then flag, then tick) and cover the reset.
2. **"happy to be home" is an emotion with no recorded fact behind it.** Confirmed: the text was my authored wording, not in the design or specs. **Fixed:** the `sit` narration is "{puppy} sits down beside you,
   home again." and the card line "{puppy} came home and sat down beside you." (`data/day/day.json`, the built-in fallback in `day_data.gd`, and the two tests that assert the strings).
Non-blocking: handoff file count (fixed, see above); `suite_groups.py` compares PASS counts and duplicates per file but not PASS method names against the discovered names (follow-up).

### Fix round 1
Targeted: the day group 369 passed (was 366, +2 phase tests, +1 null-puppy test), then all five groups again: 1763, 62, 350, 159, 369 = 2703, boot smoke 0 `ERROR`. Codex re-reads only the fix diff
(below, appended when it answers). Both fixes are inside the day lane (`scripts/day/`, `data/day/`, `tests/day/`), none touches `scripts/core/`, a lanes.md seam, saved data or another lane's paths, so
the verifier is not re-run on the whole diff.

### Codex, fix diff only: SHIP, no blockers
The next-tick recheck closes blocker 1 in the real order; the existing phase guard prevents lowering or a second change; the unsupported emotion is gone from the shipped data and the built-in fallback, with
the literal assertions updated. Non-blocking, left as follow-ups: the reset test (`test_reset_drops_a_pending_phase_recheck`) would also pass on the old code (it has no pending recheck to clear), and the
null-puppy test (`test_no_puppy_at_all_gives_an_empty_name_and_no_deltas`) goes through `collect`'s own puppy handling and an incomplete snapshot, so it does not isolate the new guard.

### Result after round 1
Sonnet verifier SHIP (whole lane diff), Codex SHIP (fix diff, after NO_SHIP on two blockers that are fixed). One fix round used of two. Phase set to `approved`.
