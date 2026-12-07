# Opening lane notes (opening-flow)

Running notes for the opening lane (`scripts/menus/`, `scenes/menus/`, `scenes/main/`, the `_ready()` body of `scripts/core/main.gd`,
`data/player/`, `tests/opening/`). Append, don't rewrite (lanes.md §7). Design: `docs/features/opening-flow/design.md`. Plan and status:
`docs/features/opening-flow/progress.md`.

## Ids claimed (reconciled 2026-12-07, T1)

Read from `main`, `feat/art-pass-1b` (PR #12), `feat/exports-e1` (its design and progress).

| Kind | Others | Opening-flow claims |
|---|---|---|
| Decisions | `main` ends at D-072. art-pass-1b: D-061, D-062, D-069, D-073. exports-e1: **D-090 onward** (E-10) | **D-083 to D-089** |
| Assumptions | art: up to A-031. exports-e1: **A-040 onward** | **A-032 to A-039** |
| Open questions | art: OQ-D22 to OQ-D26 (OQ-D22 is the hidden puppy). exports-e1: **OQ-D40 onward**. `main`/puppy: OQ-G21 | **OQ-D27 to OQ-D39**, **OQ-G22 onward** |

Whoever merges second renumbers (lanes.md §7). The design's older note that exports starts at D-074 is stale and was corrected.

## `Main` start-mode detection (T1 evidence)

A temporary one-line print of `get_tree().current_scene` at the top of `Main._ready()` (reverted, never committed), 2026-12-07, Godot 4.7.2:

| Run | Command | `current_scene == self` at `_ready` |
|---|---|---|
| Real main scene | `godot --headless --path . --quit-after 60` | **true** (`current_scene` is `Main`, parent is the root window) |
| Test runner | `godot --headless --path . -s tests/run_tests.gd -- test_main_boot test_puppy_m2_boot` (10 `Main` boots) | **false** (`current_scene` is null; `Main`'s parent is the root window too, so a parent check would not tell them apart) |

**Decision: `AUTO` keeps.** Boot fixtures that instantiate `main.tscn` under the runner resolve to `QUICK` without any edit to their files.
