# Progress: npc-m1

_Plan generated 2026-11-10 from design.md (including the owner clarifications) · 10 tasks ·
milestone mode (D-029): after the owner approves this plan, each verified task is committed
without per-task approval._

## Task list
- [x] T1 (72ea1ba): Grid path planner (`grid_path.gd`)
- [x] T2 (93693fb): NPC data, loader and route resolution (`npc_db.gd`, `emma.json`)
- [x] T3 (8d74c16): Routine FSM, part 1: route walking, waits, blocked retry / re-plan / skip
- [x] T4 (848e4e9): Routine FSM, part 2: notice, greeting arming, cooldown, interacting, returning
- [x] T5 (4d8c44c): NPC actor + `npc.tscn` (executes the routine, Interactable, bubble)
- [x] T6 (0c68feb): Re-entry re-placement (OQ-D13)
- [x] T7 (6a8ad9b): NpcDirector spawner (enter, re-enter, no duplicates, cleanup, rollback)
- [x] T8 (e84cc17): Main installs the NPC director (contract change D-039)
- [x] T9 (d8473d3): Movie-mode visual check
- [x] T10 (37ecb99): Lane notes and sync docs

### Fix round 1 (QA round 1, see qa.md)
- [x] F1 (41912a7): synchronous re-registration on re-entry when the last cell is free. The
  fallback is deferred. Test: occupied right after a failed `go_to()` returns.
- [x] F2 (c1bceb8): QA round 1 non-blocking items:
  - the director forwards NpcDB errors and warns on an unreachable waypoint pair
  - a real-`DogController` blocker regression test
  - doc wording (the map-wide marker rule, failures before re-plan, the handoff file count)
- [x] Integration (865df30): merged `main` after world-m1 (PR #4).
  - Renumbered the decision rows: D-034 → D-037, D-035 → D-038 (D-037 became D-039 when display-fill merged).
  - `emma.json` uses markers only.
  - The real-map tests now assert the marker cells.

### Fix round 2 (QA round 2, see qa.md)
- [x] G1 (fabe257): on a marker-contract map, a waypoint with no `marker` is an error and is dropped
  (owner plan clarification 2). Fixtures and tests move their cell-only waypoints to real markers
  or to marker-less maps. Also fix the `ROUTINE_DEFAULTS` comment wording.
- [x] G2: doc nits:
  - the OQ-D13 Resolved row (synchronous)
  - A-015's head and tail
  - the design §3 / §4 signatures
  - a refreshed handoff stat

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

Every task: the suite is green (`N passed, 0 failed`, exit 0). T5–T9 also run the boot smoke
(exit 0, zero `ERROR` lines). Tests live in `tests/npc/`, and fixtures in `tests/fixtures/npc/`.
The exception is T8's Main test in `tests/core/`, which the contract-change protocol requires.
Every await has a frame or time budget. Tests inject a fresh SceneRouter and UI and restore
GameState.

## Owner clarifications on plan approval (2026-11-10)

1. **T1/T3:** planning ignores actors, but runtime movement respects occupancy. When blocked it
   waits, retries, and re-plans when needed. No pushing, overlapping or visible teleport.
   Unreachable routes are tested.
2. **T2:** world-m1's markers take priority over fallback cells. Marker placement is validated,
   and missing or invalid markers are reported clearly. Fallback cells apply only to the
   existing graybox map. Concretely:
   - A map that has any `waypoint:*` marker is a marker-contract map. A missing marker there is
     an error, with no fallback.
   - A marker with the wrong cell count is an error.
   - A marker on a solid, out-of-bounds, door or spawn cell is an error.
   - Each error drops that waypoint.
   - Only a map with no `waypoint:*` markers at all (today's graybox) uses the `cell` fallbacks.
3. **T4:** the greeting fires once per approach. It re-arms after the player leaves and the
   cooldown expires. E is never blocked, and Emma stays still for the whole conversation.
4. **T6–T8:** DialogueDirector and DogController initialization stay as they are. Tested: a
   failed-transition rollback, repeated neighborhood entry, cleanup and duplicate prevention.
5. **T9:** check by eye the movement, bubbles, collision handling, the dialogue pause and resume,
   and whether the routine feels natural.

## Tasks

### T1: Grid path planner
- **Goal:** a pure, deterministic 4-direction BFS over a WorldGrid's static solidity, with avoid
  cells.
- **Depends on:** none
- **Files (expected):** `scripts/npc/grid_path.gd`, `tests/npc/test_grid_path.gd`
- **Acceptance:**
  - WHEN a path exists, `find_path(grid, from, to, avoid)` SHALL return a shortest path. The
    path excludes `from`, ends at `to`, and consecutive cells are 4-adjacent.
  - WHEN several shortest paths exist, it SHALL always return the same one (`neighbors4` order).
  - It SHALL never route through solid, out-of-bounds or `avoid` cells, except that `to` may be
    in `avoid`.
  - It SHALL ignore actors.
  - WHEN no path exists, or `from == to`, it SHALL return `[]`.
- **Tests:** a straight path, a detour around walls, the tie-break, avoid cells, an avoided
  target, no path, out-of-bounds endpoints, an occupied cell that doesn't block planning.
- **Status:** todo

### T2: NPC data, loader and route resolution
- **Goal:** `data/npcs/*.json` is loaded and validated per D-027, and a def's route resolves
  against a world (marker-first, cell fallback).
- **Depends on:** none
- **Files (expected):**
  - `scripts/npc/npc_db.gd`
  - `data/npcs/emma.json`
  - `tests/npc/test_npc_db.gd`
  - `tests/fixtures/npc/` (bad and good data, a fixture map with `waypoint:*` markers)
  - `docs/DECISIONS.md` (A-015 to A-018 rows, `planned (npc-m1)`)
- **Acceptance:**
  - WHEN a file is valid, the DB SHALL expose its def with loader defaults filled in for any
    missing `routine` keys.
  - The DB SHALL report each of these in `get_errors()`, naming the file and record, and skip
    that NPC without crashing:
    - a missing or mismatched `id`, or a duplicate id
    - a missing key or a wrong type
    - an unknown `activity` / `face` or an unknown key
    - a non-positive timing
    - a route of fewer than 2 waypoints, or a waypoint with neither `marker` nor `cell`
  - WHEN a waypoint's `marker` exists in the world, `resolve_route` SHALL use its first cell.
    Otherwise it SHALL use `cell`.
  - WHEN a resolved cell is out of bounds, solid, or on a `door:*` / `spawn:*` cell,
    `resolve_route` SHALL drop that waypoint with an error. It SHALL return no route when fewer
    than 2 stay valid.
  - `emma.json` SHALL load with zero errors, and every fallback cell SHALL be walkable on
    today's `data/maps/neighborhood.json`.
- **Tests:** each error class above, defaults, marker-first vs fallback (fixture map), dropped
  waypoints, too-few-left, the real `emma.json` against the real neighborhood map.
- **Status:** todo

### T3: Routine FSM, part 1: walking
- **Goal:** a pure `NpcRoutine` that walks the route in order, waits or does an ambient activity
  at each waypoint, and handles blocked steps without pushing.
- **Depends on:** T1, T2
- **Files (expected):** `scripts/npc/npc_routine.gd`, `tests/npc/test_npc_routine.gd`
- **Acceptance:**
  - Movement and waits:
    - WHEN ticked while idle away from the current waypoint, it SHALL emit one `step` action
      toward the next path cell and report `MOVING_TO_WAYPOINT`.
    - WHEN it arrives, it SHALL report `AMBIENT_ACTIVITY` (if the waypoint has an activity) or
      `IDLE` for `wait_s`, then advance to the next waypoint, wrapping at the end.
    - `sit` / `stand` SHALL emit `face` to the waypoint's `face`. `look_around` SHALL turn
      through a fixed facing sequence.
  - Blocked steps:
    - WHEN a step comes back blocked, it SHALL wait `blocked_retry_s` and retry the same step.
    - After `blocked_retries` failures, it SHALL re-plan once with the blocking cell avoided.
    - WHEN that also fails, it SHALL skip to the next waypoint.
    - It SHALL never emit anything but single `step` / `face` actions. No place, no swap.
  - WHILE the mover is mid-step, it SHALL emit no step.
  - The same inputs SHALL always produce the same outputs (no RNG).
- **Tests:** a full loop over a route, the wait and activity timings, the look_around sequence,
  retry → re-plan → skip, no step while moving, determinism (two runs equal).
- **Status:** todo

### T4: Routine FSM, part 2: player-aware states
- **Goal:** NOTICING_PLAYER, INTERACTING, RETURNING_TO_ROUTINE and the cooldown, with the owner's
  greeting rules.
- **Depends on:** T3
- **Files (expected):** `scripts/npc/npc_routine.gd`, `tests/npc/test_npc_routine.gd`
- **Acceptance:**
  - Noticing:
    - WHEN the player comes within `notice_radius` (Manhattan), the NPC isn't on cooldown and
      the greeting is armed, it SHALL finish its current step, then report `NOTICING_PLAYER`,
      emit `face` toward the player, and emit `bubble` once.
    - It SHALL never emit anything that starts a dialogue.
    - WHEN the player leaves the radius, or `notice_max_s` passes, it SHALL go to
      `RETURNING_TO_ROUTINE` and start the cooldown.
  - Greeting arming:
    - WHILE the player stays within the radius, no further `bubble` SHALL be emitted, however
      long they stay.
    - The greeting SHALL re-arm only after the player has left the radius AND the cooldown has
      run out.
  - Interacting:
    - WHEN `interacting` is true in any state, cooldown included, it SHALL report `INTERACTING`,
      emit no steps, and face the player.
    - WHEN `interacting` turns false, it SHALL go to `RETURNING_TO_ROUTINE`, then after
      `resume_delay_s` re-plan to the current waypoint and walk.
  - The cooldown SHALL suppress only noticing and the greeting, never `INTERACTING`.
- **Tests:**
  - Notice → bubble once → leave → re-approach before the cooldown ends (no bubble) → after it
    ends (bubble).
  - Standing nearby past `notice_max_s`: it resumes and gives no second bubble.
  - Interacting mid-route, mid-cooldown and during NOTICING.
  - Resume after interacting.
- **Status:** todo

### T5: NPC actor and scene
- **Goal:** a thin `Node2D` that runs the routine on its GridMover and is talkable through a
  `follow_owner_cell` Interactable.
- **Depends on:** T4
- **Files (expected):**
  - `scripts/npc/npc_actor.gd`
  - `scenes/actors/npc/npc.tscn`
  - `tests/npc/test_npc_actor.gd`
  - `tests/fixtures/npc/` (a fixture world scene on the fixture map)
- **Acceptance:**
  - `configure(def, route_cells)` SHALL set the body color, the Interactable's ids, speaker and
    lines, and `ui`.
  - `watch(player_mover)` SHALL feed the player's live cell to the routine.
  - `auto_tick = false` + `tick(dt)` SHALL drive it deterministically.
  - WHEN it's ticked through its route on the fixture world, the NPC SHALL visit every waypoint,
    and each position change SHALL be one cell (no teleport).
  - WHEN another actor blocks its path, it SHALL wait and re-plan, and the blocker SHALL never
    move.
  - WHEN the player faces it and the Interactable runs (fresh UI), it SHALL stop for the
    whole dialogue and resume afterwards. That SHALL also work mid-route and during the
    cooldown.
  - WHEN the player is within the radius, it SHALL stop, face them and call `ui.bubble` once,
    and the input lock state SHALL stay unchanged.
- **Tests:** the walk-through, a blocker, talk-stop-resume (including during the cooldown),
  proximity pause with one bubble and no lock, Interactable cells following the moving NPC.
- **Status:** todo

### T6: Re-entry re-placement (OQ-D13)
- **Goal:** an NPC that leaves and re-enters the tree re-registers on its world grid, so a failed
  transition never leaves it off the grid.
- **Depends on:** T5
- **Files (expected):**
  - `scripts/npc/npc_actor.gd`
  - `tests/npc/test_npc_reentry.gd`
  - `tests/fixtures/npc/` (a registry and scenes where the target world claims the spawn cell)
  - `docs/OPEN_QUESTIONS.md` (OQ-D13 → Resolved)
  - `docs/DECISIONS.md` row
- **Acceptance:**
  - WHEN its world is detached and reattached, the NPC SHALL be back on the grid at its last
    cell, or at the nearest free cell when that one is taken, with its routine continuing.
  - WHEN `router.go_to` rolls back (the fixture target world claims the spawn), the NPC in the
    old world SHALL be back on that world's grid. The player and the NPC SHALL hold distinct
    cells.
  - WHEN it is freed, it SHALL have vacated the grid.
- **Tests:** detach/reattach, reattach with its cell taken, a real fresh-router rollback,
  vacate on free.
- **Status:** todo

### T7: NpcDirector spawner
- **Goal:** spawn each NPC whose `scene` matches into the current world's `Actors` on its
  router's `scene_changed`, safely.
- **Depends on:** T5, T6
- **Files (expected):**
  - `scripts/npc/npc_director.gd`
  - `tests/npc/test_npc_director.gd`
  - `tests/fixtures/npc/` (a two-scene fixture registry)
- **Acceptance:**
  - Spawning:
    - WHEN its router's `scene_changed` fires for a scene with NPC defs, it SHALL spawn each one
      into the world's `Actors`, on the first free valid route cell, watching the player.
    - It SHALL ignore `scene_changed` while its router isn't transitioning (another router's
      swap).
  - No duplicates: WHEN `scene_changed` fires again for the same world, or the scene is
    re-entered, there SHALL be exactly one live instance per NPC id.
  - Bad placements:
    - It SHALL never spawn on the player's cell, a `door:*` / `spawn:*` cell, or a solid or
      occupied cell.
    - WHEN no valid free cell exists, it SHALL spawn nothing for that NPC and report an error.
  - Cleanup: WHEN the player leaves the scene, its NPCs SHALL be freed with the old world, have
    vacated its grid, and drop out of `get_npcs()`.
- **Tests:**
  - Enter, leave, re-enter: one instance each time, at the route start.
  - Duplicate `scene_changed`.
  - A first route cell that is occupied, or all of them.
  - A foreign router's swap ignored.
  - Cleanup and grid vacate.
  - Rollback through the director (with T6).
- **Status:** todo

### T8: Main installs the NPC director (contract change)
- **Goal:** `main.gd` gains `_install_npcs()` and `get_npc_director()`, called right after
  `_install_dialogue()` (additive, like D-031).
- **Depends on:** T7
- **Files (expected):**
  - `scripts/core/main.gd`
  - `tests/core/test_main_boot.gd` (a new test)
  - `docs/DECISIONS.md` (D-039 `planned (npc-m1)`)
  - `docs/workflow/lanes.md` §10
  - `docs/technical-design.md` §3
  - `docs/lanes/npc.md` (Contract changes)
- **Acceptance:**
  - WHEN Main boots, an `NpcDirector` child SHALL exist before the first `go_to` swap, use
    Main's injected router, and be freed with Main.
  - `_install_npcs()` SHALL be idempotent.
  - The existing boot walkthrough and every other test SHALL stay green.
  - WHEN the boot smoke runs, it SHALL exit 0 with zero `ERROR` lines.
- **Tests:** a new `test_main_installs_the_npc_director_while_it_lives`, in the D-031 test's
  pattern.
- **Status:** todo

### T9: Movie-mode visual check
- **Goal:** see Emma walk, stop on approach, talk and resume in the real game.
- **Depends on:** T8
- **Files (expected):** none committed. The probe script and frames stay in the scratchpad.
  Fixes found here become their own follow-up commit, if any.
- **Acceptance:**
  - WHEN the probe walks the player outside and toward Emma, the frames SHALL show these, with
    no overlap and no teleport:
    - her moving between waypoints
    - her stopping and facing the player with one bubble
    - a placeholder dialogue on E
    - her walking off after the dialogue
- **Tests:** none (a visual check). The results go in the handoff.
- **Status:** todo

### T10: Lane notes and sync docs
- **Goal:** the docs reflect the milestone before `/ship`.
- **Depends on:** T9
- **Files (expected):**
  - `docs/lanes/npc.md`
  - `docs/DEV_STATUS.md`
  - `docs/DECISIONS.md`
  - `docs/OPEN_QUESTIONS.md`
  - `docs/technical-design.md` §3
  - `docs/workflow/lanes.md` §10 (NPC API table)
- **Acceptance:**
  - `DEV_STATUS.md` SHALL show npc-m1 in progress or in a PR, and list what works and the tests.
  - The lane notes SHALL list the marker contract, the contract changes, the integration
    dependency on world-m1's markers (drop the fallbacks in npc-m2), and notes for npc-m2.
  - Every new decision and assumption SHALL have a `planned (npc-m1)` row.
  - `GAME_DESIGN.md` SHALL be unchanged.
- **Tests:** none (docs). The suite still runs green.
- **Status:** todo
