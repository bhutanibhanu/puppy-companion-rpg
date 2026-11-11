# Feature Handoff: npc-m1

## Goal
One NPC (Emma, without Cooper) walks a short waypoint route in the neighborhood with idle,
walking and ambient states. She handles collisions by pausing and retrying, never pushing. She
pauses with a nonblocking greeting when the player approaches, stops while talking, and resumes.
She's spawned at runtime from `data/npcs/` without editing any world scene (spec 03 §13 M1).

## Files changed
_`git diff --stat main..HEAD` after fix round 2 (this file's own line is from just before its last edit)._
```
 data/npcs/emma.json                                 |  19 +
 docs/DECISIONS.md                                   |   6 +
 docs/DEV_STATUS.md                                  |  34 +-
 docs/OPEN_QUESTIONS.md                              |   2 +-
 docs/features/npc-m1/design.md                      | 282 +++++++++
 docs/features/npc-m1/handoff.md                     | 140 +++++
 docs/features/npc-m1/progress.md                    | 308 ++++++++++
 docs/features/npc-m1/qa.md                          | 196 +++++++
 docs/features/npc-m1/state.json                     |   7 +
 docs/lanes/npc.md                                   | 150 +++++
 docs/technical-design.md                            |   9 +-
 docs/workflow/lanes.md                              |  14 +-
 scenes/actors/npc/npc.tscn                          |  31 +
 scripts/core/main.gd                                |  32 +-
 scripts/npc/grid_path.gd                            |  70 +++
 scripts/npc/npc_actor.gd                            | 458 +++++++++++++++
 scripts/npc/npc_db.gd                               | 478 +++++++++++++++
 scripts/npc/npc_director.gd                         | 275 +++++++++
 scripts/npc/npc_routine.gd                          | 658 +++++++++++++++++++++
 tests/core/test_main_boot.gd                        |  84 +++
 tests/npc/test_grid_path.gd                         | 167 ++++++
 tests/npc/test_npc_actor.gd                         | 626 ++++++++++++++++++++
 tests/npc/test_npc_db.gd                            | 721 +++++++++++++++++++++++
 tests/npc/test_npc_director.gd                      | 633 ++++++++++++++++++++
 tests/npc/test_npc_dog_blocker.gd                   | 197 +++++++
 tests/npc/test_npc_reentry.gd                       | 461 +++++++++++++++
 tests/npc/test_npc_routine.gd                       | 927 ++++++++++++++++++++++++++++++
 tests/fixtures/npc/... (21 fixture files)
 48 files changed, 7211 insertions(+), 13 deletions(-)
```

**Ownership:** every path is npc-lane-owned (`scripts/npc/`, `data/npcs/`,
`scenes/actors/npc/`, `tests/npc/`, `tests/fixtures/npc/`, `docs/lanes/npc.md`,
`docs/features/npc-m1/`), apart from these:
- The approved contract change D-039 (`scripts/core/main.gd`, plus one new test and one-line UI
  injection in `tests/core/test_main_boot.gd`).
- The lane's sync-doc rows (DECISIONS, OPEN_QUESTIONS, DEV_STATUS, technical-design §3,
  lanes.md §10).

No edits to `project.godot`, `scenes/world/`, `data/maps/`, `data/dialogue/` or
`docs/GAME_DESIGN.md`.

## How to run
- Tests: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`
  gives 593 passed, 0 failed on the branch integrated with `main` after world-m1 and display-fill. The NPC tests alone: add `-- tests/npc`.
- Boot smoke: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300`
  exits 0 with zero `ERROR` lines.
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .`
  1. Walk out of the house's front door.
  2. Cross the road at the west crosswalk to the park gate.
  3. Emma (the pink 16×32 block) starts on `waypoint:park_bench` (14,16), in front of the bench.

## Expected behavior
- **Spawning:** on entering the neighborhood, exactly one Emma spawns at her first free route
  waypoint, during the fade. She's never placed on the player's cell, a door or spawn cell, or a
  solid or occupied cell. Leaving frees her with the world, and re-entering spawns her once more
  at her route start (A-017).
- **Route:** on world-m1's markers (D-035): bench (14,16, sit 4 s) → loop NW (4,16) → loop SW
  (4,23) → park entrance (10,14, look around) → sidewalk by the gate (12,12, stand) → repeat. Every move is one grid step, with no teleporting.
- **Blocked:** after a blocked step she waits 0.5 s and tries once more. After 2 failed attempts
  in a row (`blocked_retries`, counted as failures before a re-plan), she re-plans avoiding every blocker seen
  on that leg, up to 2 re-plans. After that, or with no path, she skips to the next waypoint. She
  never pushes or swaps.
- **Approach:** within 2 cells (Manhattan) she stops after her current step, faces the player and
  shows "Oh, hello!" in a bubble. That happens once per approach.
  - The greeting comes back only after the player has left the radius and her 8 s cooldown has
    run out.
  - Input is never locked, and no dialogue starts by itself.
  - She resumes after the player leaves, or after 6 s.
- **Talk (E):**
  - Works in any state, cooldown included. Facing her current cell (the step target mid-step)
    opens her placeholder line.
  - She stays still for the whole dialogue. Afterwards she waits 0.5 s, walks on, and doesn't
    re-greet the adjacent player.
- **Failed transitions:** NPCs in a world that comes back after a failed transition re-register
  on its grid (D-038, OQ-D13 resolved).

## Test plan
- **Automated:** 125 new tests in `tests/npc/` (after fix round 2) plus 1 in `tests/core/test_main_boot.gd` (412 → 535 before integration; 576 with world-m1's 41 on the merged branch, 579 after fix round 2, 593 with display-fill's tests after merging `main` again).
  - Path planner: shortest, tie-break, avoid cells, unreachable.
  - Loader: every error class, defaults, the marker-priority rules from owner clarification 2,
    and the real `emma.json` against the real neighborhood.
  - Routine FSM: walking, waits, activities, retry / re-plan / skip with exact ticks, no
    back-and-forth, notice and greeting arming, cooldown, interacting in every state, resume,
    determinism.
  - Actor on a fixture world: one cell per step, blocker untouched, talk stop and resume
    mid-route and during cooldown, one bubble with no lock.
  - Re-entry: detach and reattach, cell taken, a real fresh-router rollback, vacate on free.
  - Director: enter / leave / re-enter three times, duplicates, occupied cells, a foreign router,
    rollback, and the real house → neighborhood → house → neighborhood run.
  - Main installs the director before the first swap and Emma appears outside, with the
    DialogueDirector and puppy unchanged.
- **Manual / visual (T9, done):** a movie-mode capture of the real game with a scripted probe
  (scratchpad, not committed).
  - It showed the route, the bubble, the dialogue with Emma held still, and the resume with no
    overlap.
  - It found a 4 s stall (the player's idle puppy on her re-planned path). That's fixed in
    `d8473d3` and confirmed by a second capture.
- **Still worth a human check:** whether her timings feel right in play (A-016 is provisional).

## Known risks
- **world-m1 markers (integrated):** world-m1 merged first with the agreed names. This branch
  merged `main` and dropped Emma's graybox `cell` fallbacks, so she uses markers only (A-015).
  A renamed or removed marker on a later map change drops that waypoint with a clear error, and
  fewer than 2 valid waypoints means she doesn't spawn. `tests/npc/test_npc_db.gd` pins her five
  marker cells and `tests/world/test_waypoints.gd` (world lane) pins the map side.
- **Decision ids renumbered at integration:** world-m1 took D-034 to D-036, so this branch's rows
  are D-039 (Main installs the NPC director; D-037 after world-m1, then D-039 after display-fill took D-037) and D-038 (NPC re-entry, OQ-D13).
- **Event ordering:** the NPC director and the puppy both place things on `scene_changed`, in
  connection order (the director first, connected at boot). Each avoids occupied cells, so they
  can't overlap. A different order only changes who picks a cell first.
- **Reaching a walking NPC:** a walking NPC is only reachable by facing her current or target
  cell. While she's on cooldown she won't stop for the player, so the player may have to step in
  front of her. That's by design (owner clarification 2), but worth a feel check.
- **Placeholder art:** the 16×32 player body can hide the puppy on the tile above (already known
  and accepted).
- **Where to look first:** `scripts/npc/npc_routine.gd` (the FSM, header contract), then
  `npc_director.gd` (spawning).

## Open questions
- **Resolved here:** OQ-D13, by D-038 in the npc lane. The `scene_router.gd` header comment
  still calls it an open limit; that's left for the integrator, since it's core.
- **Assumptions to revisit:**
  - A-015: done at integration (markers only).
  - A-016: tuning.
  - A-017: route progress across scenes, in npc-m2.
  - A-018: Emma's placeholder lines.
- **npc-m2 items (lane notes):** memory, `npc_event_recorded`, the world-phase setter, OQ-D2.
  Emma's real dialogue stays design-team content (01 §8).
