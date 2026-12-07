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
| Open questions | art: OQ-D22 to OQ-D28 (OQ-D22 is the hidden puppy; PR #12 keeps OQ-D27 and OQ-D28). exports-e1: **OQ-D40 onward**. `main`/puppy: OQ-G21 | **OQ-D29 to OQ-D39**, **OQ-G22 onward** |

Whoever merges second renumbers (lanes.md §7). The design's older note that exports starts at D-074 is stale and was corrected.

## `Main` start-mode detection (T1 evidence)

A temporary one-line print of `get_tree().current_scene` at the top of `Main._ready()` (reverted, never committed), 2026-12-07, Godot 4.7.2:

| Run | Command | `current_scene == self` at `_ready` |
|---|---|---|
| Real main scene | `godot --headless --path . --quit-after 60` | **true** (`current_scene` is `Main`, parent is the root window) |
| Test runner | `godot --headless --path . -s tests/run_tests.gd -- test_main_boot test_puppy_m2_boot` (10 `Main` boots) | **false** (`current_scene` is null; `Main`'s parent is the root window too, so a parent check would not tell them apart) |

**Decision: `AUTO` keeps.** Boot fixtures that instantiate `main.tscn` under the runner resolve to `QUICK` without any edit to their files.

## For art: leash collection, what was and was not reproduced (T2, 2026-12-07)

Test: `tests/opening/test_leash_reachability.gd` (5 tests, all pass). Real `Main` in the quick-start boot, a fresh `SceneRouter` and UI, the real
`PlayerController` and real following puppy, the real `DialogueDirector` with the real `data/dialogue/house.json`, real movement
(`Input.action_press`) and real key events (`Viewport.push_input`). Graybox art (art #12 is not on `main`).

**Reproduced (this path works):** from `spawn:start` (5,5): hold down to (5,8), hold right to (7,8), arrive facing **right**, press down once
(the hook tile is solid, so the player only turns to face down), press E: dialogue `house.leash` opens, E advances it, it closes, `day1.has_leash` is
`true`, no lock left. Also works when the puppy is standing on (7,8): walking into it swaps places and the same steps follow.

**Reproduced (a player's likely failures, not bugs):**
- **E while still facing right** (the facing you arrive with): nothing happens. No cue, no message, no sound.
- **Pressing down from (6,8)** (the cell beside the hook, above the door): steps onto the door (6,9) and **leaves the house**, with no gate today
  (the gate is this lane's task, T15). The collected flag stays unset.
- **(7,8) is the only cell that faces the hook.** The hook's other neighbors are the door cell (6,9) (standing there fires the door) and walls.
  The player has to arrive at (7,8) and then press *down into a wall tile* to turn. Nothing says that.
- **What the screen shows** (movie-mode capture, `--write-movie`, frame 50 of a normal boot, 480×270): the hook is one orange tile in the bottom wall
  row, right of the teal door tile. It looks like part of the wall. The puppy is **not visible at all** at the start (it is on the cell above the
  player, behind the 16×32 player picture: OQ-D22 / R5, fixed by this lane's T10 and T12).

**Not reproduced, so no conclusion is drawn:** the owner's real keyboard and window (I used the physical key events the project maps: E = 69),
art #12's new house frames and the 2× indoor trial, and whatever route the owner actually took. **Please send me the owner's exact steps** (start,
keys, where they stood) if the leash still fails after the cue lands; I will rerun them as a test. Until then this note says only that the path
above collects the leash and which plausible paths do not.

## Coordination update (owner, 2026-12-07, during the build)

Art PR #12 keeps **OQ-D27 and OQ-D28**. opening-flow's development-question ids start at **OQ-D29** (up to OQ-D39), below exports-e1's OQ-D40
reservation. No `OPEN_QUESTIONS.md` row had been written yet, so only the notes in this file, `design.md` §13 and `progress.md` T1 were renumbered.
Decisions D-083 to D-089 and assumptions A-032 to A-039 are unchanged. The art worktree was not touched.
