# Day lane notes (day-flow)

Running notes for the day lane (`scripts/day/`, `data/day/`, `scenes/day/`, `tests/day/`). Append, don't rewrite (lanes.md §7). Design: `docs/features/day-flow/design.md`. Plan and status: `docs/features/day-flow/progress.md`.

Other lanes can read this file from their own worktree with `git show feat/day-flow:docs/lanes/day.md`.

## Ids claimed (owner reservation, 2026-12-08)

| Kind | day-flow | Others (as read from their branches) |
|---|---|---|
| Decisions | **D-120 to D-139** | npc-m3 designs D-110 onward; `main` ends at D-098 |
| Assumptions | **A-060 to A-079** | npc-m3 designs A-050 onward; `main` ends at A-041 |
| Open questions (development) | **OQ-D60 to OQ-D79** | npc-m3 OQ-D50 onward; exports-e1 OQ-D40 onward |
| Open questions (gameplay) | **OQ-G40 onward** | opening OQ-G22 onward; npc-m3 OQ-G25 onward |

My first draft claimed D-110, A-050, OQ-D50 and OQ-G30, which collide with npc-m3's design. They are withdrawn. audio-m1 has no design yet: it should take a range clear of these (for example D-140 onward). Whoever merges second still renumbers (lanes.md §7).

## Published for other lanes

### For npc-m3 and any later lane: the world phase (spec 03 §12), agreed by the owner 2026-12-08

`GameState.world_phase` is written only by day-flow, through `WorldPhase.set_phase()`, and never lowers during a game.

| Phase | Reached when |
|---|---|
| `FIRST_EXIT` | The default. The start of the game and the walk until the first milestone. |
| `EXPLORING` | After the first exit, at the first milestone: any `walk.discovered.*` flag or `walk.arrived_park`. |
| `LATER_WALK` | **`emma_cooper` is completed** (`GameState.is_encounter_completed`), straight from `FIRST_EXIT` if need be. **Not** on park arrival: Emma waits at the park, and a routine that changed before the encounter could pull her away from it. |
| `RETURN_HOME` | The player confirms "Done with the walk for today? Yes". |

npc-m3's design reads no phase today. If any lane later keys a routine on a phase, it can rely on this table. A change to it is a contract change (lanes.md §6), listed here and in the other lane's notes.

### For audio-m1: `Main.return_to_title()` and its signals (design §9, §10)

- `Main.returning_to_title` is emitted once at the start of a return, while the session is still intact (audio may fade out).
- `Main.returned_to_title` is emitted once at the end: the title is up, `GameState` is fresh, and the world, the player's placement, the puppy and the directors' per-world state are gone.
- Neither touches `AudioServer`, the buses, any setting, or any node audio installed under `Main`. **Audio's `Events` connections stay valid across a return, so connect each only once, at install** (a second connect on return would double it). Volume settings are preserved, and a test in `tests/day/` asserts it.
- `return_to_title()` is MENU mode only, returns `false` and changes nothing if a dialogue, a choice or the pause menu is open, a scene transition runs, or no game is running. The title and the pause menu are the opening lane's; audio-m1's Settings work (OQ-D30) is unaffected.
- `main.gd` edits from both lanes are additive in new functions plus one call line in `_ready()`. Whoever merges second keeps both.
- `docs/workflow/export-check.sh`: day adds `tests/day/` and audio adds `tests/audio/` to the same `GROUPS_LIST` line. **Keep every entry that is already there.**

### For the opening lane (files it owns that day-flow edits, listed in the PR)

`OpeningFlow.reset_for_title(new_dog)` and `HomeGates.reset()`, both additive (design §10). No existing name or meaning changes.

## Contract changes

Listed at the end of the build (design §9 and §10 are the plan). Cross-lane test edits are listed here as they happen, so the PR and both reviewers see them.

| File | Exact change | Why | Approved |
|---|---|---|---|
| `tests/opening/test_home_gates.gd` | A new helper `_isolate_from_day_flow()` (sets `day1.walk_finished` true), called once in each of `test_with_everything_done_the_held_key_leaves_and_walking_back_in_and_out_works` (before the walk back in) and `test_the_gate_still_works_after_leaving_and_coming_back_if_something_is_missing_again` (before the re-entry). No assertion and no movement check changes. | These two tests walk out of the house and back in on the real `Main` in MENU mode. With `DayFlow` installed (T12), that re-entry correctly asks "Done with the walk for today?", which holds the `dialogue` and `choice` locks. The flag is a **test precondition that isolates `HomeGates`**: it changes nothing `HomeGates` reads. There is no production bypass, and `tests/opening/opening_env.gd` is unchanged. | owner, 2026-12-08 |

day-flow's own integration tests cover the re-entry with `day1.walk_finished` unset: the prompt appears, "Not yet" and Esc keep the outing, and "Yes" finishes it once (T13).

## Reads, never writes

day-flow reads `GameState.encounters`, the flag `encounter.emma_cooper.tags`, NPC memory through `NpcMemory`, `walk.discovered.*`, `walk.arrived_park`, and its own stats snapshot. It never reads encounter internals. Its writes are `day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, `day1.play_seconds`, `leash.attached` through `Leash.detach()`, and the world phase through `WorldPhase`.
