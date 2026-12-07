# puppy-m2 verification record (T19)

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-9 · beats 1, 2, 4 · pending: none for this lane (PD-4 = Option A, owner decision 2026-12-03).

Checked 2026-12-07 on the merged tree: `feat/puppy-m2` plus `origin/main` at `080cbeb` (includes world-m2, PR #10). This is the build
record. It is not the QA record: Verify + QA (Sonnet verifier and Codex) has not run yet, so nothing here claims QA passed.

## Summary

- 19 tasks done, one commit each (T19 is this record and DEV_STATUS). Suite **1750 passed, 0 failed**, boot smoke exit 0 with zero `ERROR` lines.
- The full suite no longer fits one 120 s alarm on the merged tree, so it was run as three bounded directory groups (owner-authorized for this lane).
  See "Suite" and OQ-D16.
- Ownership boundary holds: nothing outside the lane's paths and `docs/` changed, `data/balance/puppy.json` is unchanged, no stat or temperament UI was added.
- The discovery contract is proven against world-m2's real discovery nodes, not only a fixture.

## Suite

Each group ran under its own `perl -e 'alarm 120; exec @ARGV'` after the import step. Every group exited 0 and printed zero `SCRIPT ERROR` lines.

| Group | Passed | Failed | Wall time |
|---|---|---|---|
| `tests/puppy` | 487 | 0 | 15 s |
| `tests/encounter` + `tests/npc` | 814 | 0 | 99 s |
| `tests/core` + `tests/art` + `tests/dialogue` + `tests/world` + `tests/integration` | 449 | 0 | 10 s |
| **Total** | **1750** | **0** | **123 s (sum)** |

- A timeout (exit 142) would not count as a pass. None occurred.
- The group counts add up to the single-run count. That was checked on the unmerged branch earlier (1542 = 1542 at T12). It was not re-checked as one
  process on the merged tree, because that process no longer fits the alarm.
- Baseline before the lane (branch cut at `c22f169`): 1293 passed, 0 failed, 110 s for one full run against the 120 s alarm.
- Why three groups: the single process was about 115 s on this branch before the merge, and the merged tree adds world-m2's tests (main is at 1393). About 99 s of the
  total is the pre-existing encounter and npc tests. The lane's own `tests/puppy` takes about 14 s. The alarm limit is OQ-D16 and is still open.
- The import step was re-run after the merge because world-m2 brought new art. Without it 11 tests failed on missing imports. With it, 0 failed (D-060).

## Boot smoke

`--headless --path . --quit-after 300` after the merge: exit 0, zero `ERROR` lines. No Godot process of this task is left running.

## Ownership check

`git diff --stat origin/main...HEAD` (merge base `080cbeb`) touches only these:

- `scripts/puppy/`, `data/puppy/`, `tests/puppy/`, `tests/fixtures/puppy/`
- `docs/` (the lane's own docs, `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/lanes/puppy.md`, `docs/lanes/art.md`, `docs/lanes/world.md`)
- the approved additive rows in `docs/workflow/lanes.md` section 10, and `docs/technical-design.md` (the puppy row)

The diff is empty for `data/balance/`, `scripts/core/`, `scripts/puppy/trail_follow.gd`, `project.godot`, `scenes/`, `scripts/encounter/`, `scripts/npc/`,
`scripts/world/`, `scripts/dialogue/`, `tests/encounter/`, `tests/npc/`, `tests/world/` and `tests/core/`.

- `data/balance/puppy.json` is unchanged, so the balanced starting stats are preserved (spec 08 section 4).
- No stat or temperament UI was added (spec 08). The files outside `scripts/puppy/` that mention temperament, stress or confidence (`debug_overlay.gd`,
  `main.gd`, the encounter and npc scripts and others) are not in the branch diff.
- `mvp-plan.md`, every spec, `GAME_DESIGN.md` and `CLAUDE.md` are untouched.

## What was added

- 16 new test files in `tests/puppy/`: `test_needs_data`, `test_puppy_needs`, `test_brain_conditions`, `test_dog_encounter_probe`, `test_dog_poses`, `test_dog_needs`,
  `test_dog_hold_ownership`, `test_dog_kneel`, `test_dog_discovery`, `test_dog_recognition`, `test_dog_homecoming`, `test_dog_path`, `test_leash`, `test_leash_line`,
  `test_dog_encounter_suspension` and `test_puppy_m2_boot`. 350 test methods. Per-file counts are in `docs/lanes/puppy.md` "Tests" (the boot file has 3 now, not 2).
- Edits to `test_behavior_data.gd` and `test_puppy_brain.gd`, and `tests/fixtures/puppy/` (3 new and 2 edited JSON fixtures).
- 348 tests over main's 1393.
- `test_the_real_discovery_nodes_honour_the_puppy_contract` (in `test_puppy_m2_boot.gd`) runs the puppy against world-m2's real `Discovery` nodes in the real
  neighborhood. They use the group `discovery` and the ids `neighborhood.discovery.<id>`, so the flag is `puppy.discovered.neighborhood.discovery.<id>`, as the contract says.
  This closes world-m2's open item "the puppy-m2 seam is not tested end to end".
- Integration test stability: the homecoming walk's safety cap counts tick time while the mover tween runs in real time, and the test's `dt` of 0.1 let the cap race the tween
  now and then (a flaky tick-rate bug in the test). `dt` is now 0.02, to match frame pace. 22 of 22 runs were clean, 10 of them under parallel load.
- The movie-mode check (T17) is in `visual-check.md`: six scenarios, no code bug.

## Process notes

1. **T3 broke an encounter test.** Making `happy` a valid emote kind also made it valid for the encounter lane's emote validation, and one encounter test used `happy` as its
   "unknown kind". Fixed inside this lane: `EMOTE_KINDS` and `is_emote_kind()` stay the original three, and `DOG_EMOTE_KINDS` and `is_dog_emote_kind()` carry the dog's five. No encounter file was touched.
2. **T7 broke 12 encounter tests.** The new walking Energy drain charged the puppy inside the encounter fixture, which builds controllers outside `Main`. Fixed inside this lane with the
   root-children probe fallback for finding the encounter director, and by charging at the step start. No encounter file was touched. All existing encounter tests pass unchanged.
3. **T11 gained a sniff-in-place variant.** Review found that a puppy already standing next to a discovery could never be rewarded, because there was no step to take.
4. **world-m2 is on `main`** (PR #10). Its discoveries match the published contract (group `discovery`, `neighborhood.discovery.<id>` ids), so world-m2 needs no change.

## Open items

- The final bed anchor with art (OQ-D18, A-028).
- The `happy` and `sleepy` glyph check against Monogram (OQ-D19).
- Discovery polish (OQ-D20): 3 px playful hop, the dog may end facing away, the cautious `?` appears at the spot rather than "as it goes".
- Emotes read weakly indoors (OQ-D21).
- Hesitation at a person or dog that upset the puppy is not built (OQ-G21).
- For the planning chat: the stale PD-4 text in `mvp-plan.md` section 0 and `docs/workflow/lanes.md` section 11 (this lane did not edit either).
- The suite is at the alarm (OQ-D16).

## What each next lane must call

- **opening-flow:** `Leash.attach()` after the leash is collected. It returns false and writes nothing unless `day1.has_leash` is true. Nobody else writes `leash.attached`.
- **day-flow:** `Leash.detach()` when the walk is confirmed finished, and `DogController.play_homecoming()` at the homecoming (it returns the pose id, or `""` when it cannot run).
- **world-m2:** nothing. Its discoveries already match the contract.
- **art:** the pose, emote, `PoseCue` and `LeashLine` interface in `docs/lanes/art.md`.

## Not verified here

- Verify + QA is done (`qa.md`): Sonnet verifier SHIP, Codex NO_SHIP in round 1 (two lifecycle findings, both also raised by the verifier as non-blocking), fixed in one round, Codex re-check SHIP. `/ship` and the owner's review are still to come.
- The wall times and group counts above were measured by the coordinator on the merged tree. This record does not re-run them.
- `docs/lanes/puppy.md` "Status" still says 1640 passed and a 115 s run. It was written before the merge, so the numbers here supersede it.

## Integration result: real world-m2 discovery to the puppy reaction (main at 080cbeb merged)
Tested in `tests/puppy/test_puppy_m2_boot.gd` against the REAL discovery nodes of the real neighborhood (`neighborhood.discovery.cat`), with the real E path (`player.try_interact()` to `Events.interaction_requested`). Only the UI facade is a one-frame stand-in, so world's dialogue cannot hang; the nodes, groups, flag writes and the E path are real. 12 of 12 clean runs (about 4 s per run for the file).
- **First discovery:** the puppy reacts through the single E path, steps out (or sniffs in place when already adjacent), sniffs, returns and is released. `puppy.discovered.neighborhood.discovery.cat` is set once and Confidence rises by exactly the gain (+2). World's own `walk.discovered.cat` is written by world after its dialogue, before the puppy has finished, and is a different key. Each lane only ever wrote its own flag (the only keys added to `GameState.flags` are those two).
- **Repeat:** a second E plays world's dialogue and the puppy investigates again, with no second reward (flags and Confidence unchanged).
- **Interrupted, three ways, each with no reward and no stuck hold:** (1) a foreign `hold()` mid step-out and again mid sniff: the hold is kept with owner `external`, nothing releases it over 10 s of ticks, no puppy flag, no Confidence change; after `release()` a fresh E completes and rewards once. (2) a scene change mid investigation (through the real router into the house): nothing is left held, the sequence is clean, the puppy is bound and following in the new world; back outside a fresh E rewards once. (3) the player placed beyond the leash during step-out and during sniff: released, clean, no reward; a later E rewards once. World's flag is unaffected by every interruption.
- **No extra world-side reaction and no new `Events` signal** were needed or used.
