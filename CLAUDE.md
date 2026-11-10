# CLAUDE.md — Puppy Companion RPG

Project-wide rules for every Claude session, in every worktree. This file lives on `main`,
so every new worktree branched from `main` gets it.

## Project basics

- Godot 4.7.2, GDScript only. Binary: `/Applications/Godot.app/Contents/MacOS/Godot`.
- Specs from the design team: `docs/specs/` (source of truth, never edit).
- Feature work runs through `/pipeline` in a worktree per milestone (`feat/<slug>`).
- **Lanes:** who owns which paths, merge rules, the contract-change protocol and the core API
  summary are in [`docs/workflow/lanes.md`](docs/workflow/lanes.md). Chat openers per lane:
  [`docs/workflow/lane-prompts.md`](docs/workflow/lane-prompts.md). Only edit paths your lane
  owns. Lane notes go in `docs/lanes/<lane>.md`.

## Where to read

- Specs: `docs/specs/01-technical-handoff.md` (game + tech handoff),
  `02-encounter-spec-v1.md` (Emma & Cooper encounter), `03-npc-memory-routines.md` (NPC
  routines and memory, v2), `04-owner-decisions-2026-11-09.md` (dialogue style, Day 1 gating). Confirmed gameplay summary: `docs/GAME_DESIGN.md`.
- Code map, scene tree, data flow: `docs/technical-design.md`. Visual and sprite-sheet
  contract: `docs/visual-direction.md`. Milestones: `docs/mvp-plan.md`. Big decisions:
  `docs/adr/`. Every technical decision: `docs/DECISIONS.md`.
- Each script's header comment is its full contract.

## Commands

Run from the repo (or worktree) root. Wrap every headless run in `perl -e 'alarm 120; exec @ARGV'`:
headless Godot runs have hung in this environment (a test awaiting a signal that never comes,
`--import`), and macOS has no `timeout`. Exit 142 means the alarm killed it.

| What | Command | Expect |
|---|---|---|
| Test suite | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd` | `N passed, 0 failed`, exit 0. `push_error` lines from error-path tests are expected. |
| Filtered tests | the suite command plus `-- <path-substring> ...` | Only matching test files run. |
| Boot smoke | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300` | Exit 0 and zero `ERROR` lines. |
| Play | `/Applications/Godot.app/Contents/MacOS/Godot --path .` (or open the folder in the editor, F5) | Boots into the graybox house. |

Run the suite before every commit, and the boot smoke when scenes or boot code change.
Don't leave Godot processes running.

## Code conventions

- **Exactly four autoloads** (`Events`, `GameState`, `SceneRouter`, `UI`). Never edit
  `project.godot`. A config test fails if an autoload is added (D-004).
- **No `class_name`** on scripts others reference. Use `const X := preload("res://...")`, and
  `const Self := preload(<own path>)` inside a script (D-017). The global class cache needs
  `.godot/`, which a fresh clone doesn't have.
- **Logic in `RefCounted` classes, nodes thin, deterministic** (no RNG in core logic) (D-014).
- **Loaders never crash or half-apply:** validate before side effects, `push_error` naming the
  file and record, keep messages in `get_errors()` (D-027).
- **Input:** the UI facade reads its keys in `_input` and marks them handled. Gameplay key
  events use `_unhandled_input`. Movement is polled each `_process`. `GridMover` never reads
  input or locks (D-021, D-025). Input locks are a set of per-owner reasons (D-018).
- **Grid:** actors vacate the grid before they are freed. Blocked moves only turn, never
  push (D-020).
- **Camera:** call `FollowCamera.refresh()` after changing `zoom` (D-023).
- **Art:** strictly free. Real PNGs must be imported through the editor, because headless
  `--import` hangs here (D-022, OQ-D6). A fur palette-ramp change to `breeds.json` is a
  contract change (OQ-D12).
- **Tests:** `tests/**/test_*.gd` extending `res://tests/test_case.gd`, `test_*` methods,
  strict `assert_eq`. Every `await` has a frame or time budget. Inject fresh
  `SceneRouter`/`UI` instances (`preload(...).new()`) instead of using the autoloads, and inject
  the fresh UI into any world's Interactables. Restore `GameState` after changing it
  (`new_game()` + `from_dict(saved)`). Pattern: `tests/core/test_main_boot.gd` (D-015, D-027).
- `scripts/core/` is shared contract. Change it only through the contract-change protocol in
  `docs/workflow/lanes.md`, never in passing.

## Sync docs (GitHub ↔ design conversation)

The owner syncs a separate game-design conversation through these files on GitHub `main`.
Keep them accurate. Update them **on the same branch as the work** so merges carry them.

| File | Holds | Update when |
|------|-------|-------------|
| `docs/GAME_DESIGN.md` | Confirmed gameplay requirements, summarized with spec § citations | Only when the design team confirms new gameplay (a new spec, or an explicit owner instruction). **Never change a confirmed gameplay decision on your own.** |
| `docs/DECISIONS.md` | Technical decisions, deviations from specs, reversible assumptions | In the same commit or task as the decision. Mark `planned` on a feature branch and flip to `active` when it merges. |
| `docs/OPEN_QUESTIONS.md` | Unresolved gameplay (design team) and development questions | When a question arises. Move it to Resolved, with a pointer, when answered. |
| `docs/DEV_STATUS.md` | Progress, what works, architecture, tests | At every milestone boundary: before `/ship` opens the PR, and whenever a milestone's status changes. |

Rules:
- **New design spec pasted?** Save it verbatim as `docs/specs/NN-<slug>.md` with the
  standard "source of truth, do not edit" header. Then update `GAME_DESIGN.md`, and add its
  open questions and any foundation/lane impacts.
- **Gameplay vs technical:** spec 01 §8 lists what dev may decide alone. Anything else goes to
  `OPEN_QUESTIONS.md` with a reversible assumption in `DECISIONS.md`, not a decision.
- **Before `/ship`:** confirm all four docs reflect the milestone, then commit them with it.
- `docs/decision-log.md` is only a pointer (the specs cite it). Don't write entries there.

## Git and GitHub

- Remote: `origin` = `https://github.com/bhutanibhanu/puppy-companion-rpg` (private). Shared
  by all worktrees.
- Push completed milestones: the feature branch is pushed when `/ship` opens its PR, and the
  owner merges to `main`. Push `main` after any direct commit to it. Never force-push `main`.
- **Secrets:** never commit `.env*`, keys, keystores, export credentials, or
  `.claude/settings.local.json`. The `.githooks/pre-commit` gitleaks scan blocks secrets. If it
  fires, stop and tell the owner. **Never bypass it with `--no-verify`.**
- New clone? Run `git config core.hooksPath .githooks` once. It covers all its worktrees.
