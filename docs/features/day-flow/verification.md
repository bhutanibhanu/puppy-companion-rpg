# Verification: day-flow (T20, 2026-12-08)

Run on `feat/day-flow` after QA round 1's fixes (the numbers below are from that final run; the first run, before the fixes, was 2700 = 1763 + 62 + 350 + 159 + 366), merged with `origin/main` `81e9322` (merge base equals `origin/main`; audio-m1 and npc-m3 are both in).
Worktree `/Users/ray/dev/puppy-companion-rpg-day-flow`, the import step done once there, idle machine (no other `run_tests` or export process active when each group
started; the check was `pgrep -f "[G]odot.*(run_tests|export-release|write-movie)"`).

## The suite in five bounded groups

Each group is its own process under `perl -e 'alarm 120; exec @ARGV'` (CLAUDE.md Commands). `docs/workflow/export-check.sh --check-groups-only` first:
`suite groups OK: 5 groups, 169 test files, 2703 func test_ methods, each file in exactly one group`.

| Group | Filters | Passed | Failed | Exit | Seconds | Discovered `func test_` |
|---|---|---|---|---|---|---|
| 1 | `tests/puppy/ tests/npc/ tests/art/ tests/audio/ tests/dialogue/ tests/world/ tests/integration/ tests/core/` | 1763 | 0 | 0 | 68 | 1763 |
| 2 | `tests/encounter/test_branches.gd test_controller_actions.gd test_controller_greeting.gd` | 62 | 0 | 0 | 64 | 62 |
| 3 | the other 20 `tests/encounter/` files (the list in CLAUDE.md) | 350 | 0 | 0 | 58 | 350 |
| 4 | `tests/opening/` | 159 | 0 | 0 | 67 | 159 |
| 5 | `tests/day/` | 369 | 0 | 0 | 71 | 369 |
| **Total** | | **2703** | **0** | | | **2703** |

Every group passed count equals its discovered count, so no file was skipped silently. Exit 142 (the alarm) did not occur. The slowest group is 71 s, 49 s under the alarm.
Earlier in the lane, before the split, the single `tests/encounter/` directory took about 2 minutes on this machine and the coordinator measured 117 to 120 s under contention.

Boot smoke (`--headless --path . --quit-after 300`): exit 0, 2 s, **0 `ERROR` lines**.

Not run by this lane: the export check (`export-check.sh <repo> <scratch dir>`: a fresh clone, import, exports, packed-file probe, exported-app play). The group split changes that script,
so the integrator or reviewer should run it once on the PR head. `--check-groups-only` (the part that needs no Godot) passed.

## Seen once, not reproduced

- `tests/audio/test_audio_guards.gd::test_a_reset_session_stops_a_gameplay_cue...` failed once earlier in the lane under heavy machine load and passed on rerun and in this run.
- `tests/day/` complete-outing tests failed once under load earlier, passed alone and in this run.
Both involve real-time waits. Neither failed in the final run above.

## The capture

`visual-check.md`, "Final capture": real keys from the title through New Game, the opening, the walk, the prompt, Yes, the narration, the end card, "Back to the menu" and the
returned title, then New Game again. `frame_check: OK 9 frames` (exit 0), every frame read by eye. No defect found.

## Natural playtime

**Instrument built, measurement pending (OQ-D60, AC-14).** The probe's `play=0m08s wall=0m02s` is a scripted run with held keys and parked actors and is not a natural duration.
Nothing in this lane or its docs claims the 10-minute target.

## Whole-lane diff and ownership

`git diff --stat origin/main...HEAD` touches only:
- the day lane: `scripts/day/`, `data/day/`, `tests/day/`, `tests/fixtures/day/`, `docs/lanes/day.md`, `docs/features/day-flow/`;
- the listed contract changes (each row in `docs/lanes/day.md` "Contract changes"): `scripts/core/main.gd`, `scripts/core/scene_router.gd`, `scripts/menus/opening_flow.gd`,
  `scripts/menus/home_gates.gd`, `tests/core/test_main_boot.gd`, `tests/core/test_session_reset.gd`, `tests/core/test_return_to_title.gd`, the two isolation lines in
  `tests/opening/test_home_gates.gd`, and the group split (`docs/workflow/export-check.sh`, `docs/workflow/suite_groups.py`, `tests/core/test_export_presets.gd`, `CLAUDE.md`,
  `README.md`, `docs/workflow/exports.md`);
- the lane's sync-doc rows: `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/DEV_STATUS.md`, `docs/technical-design.md`, `docs/workflow/lanes.md` section 10.

Untouched: `project.godot` (four autoloads), `docs/specs/`, `docs/GAME_DESIGN.md`, `docs/mvp-plan.md`, `tests/opening/opening_env.gd`.
