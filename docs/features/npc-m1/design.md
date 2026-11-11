# npc-m1: one NPC on a waypoint routine

_Lane: npc. Branch `feat/npc-m1`. Written 2026-11-10 from the lane prompt
(`docs/workflow/lane-prompts.md` §4, routes instruction included), the owner's placement and
coordination instructions (2026-11-10), and specs 03 (§6, §7, §11, §13 M1, §14), 01 (§4, §8)
and 04._

## Goal

One NPC (Emma, without Cooper) walks a short waypoint route in the neighborhood with idle,
walking and ambient states. It handles collisions by pausing and retrying, never pushing. It
pauses when the player approaches, stops while talking, and resumes afterwards. It's spawned
from `data/npcs/` at runtime, so no world scene is edited.

## Owner instructions this design follows (2026-11-10)

1. **Placement:** don't edit `scenes/world/` (world lane). Spawn NPCs from `data/npcs/` into the
   current world's `Actors` at runtime, on `Events.scene_changed` + `SceneRouter.get_world()`
   (lanes.md §5 "Prefer data-driven placement").
2. **Boot install:** whatever installs the spawner at boot is proposed here as an additive
   contract change like D-031 (§7 below), not made in passing.
3. **Parallel world-m1:** world-m1 owns the map and markers, and npc-m1 owns spawning, movement,
   routines and NPC data. Agree a minimal marker contract first, coordinating only through
   `docs/lanes/npc.md`. Assume none of world-m1's unmerged work is visible here. Baseline: the
   spec 03 locations (park bench, park entrance, porch with plants, walking-path loop). Until
   world-m1 merges, use reversible assumptions and fixture-map tests, and flag the integration
   dependency in the PR.

## Owner clarifications (2026-11-10, design approved)

The owner approved the design, the additive Main contract change and A-015 to A-018. These
clarifications override anything below that disagrees.

1. **Proximity is nonblocking.** When approached, Emma may stop, face the player and show a
   short bubble. Only the player starts a conversation, with E. A full dialogue never launches
   automatically. NOTICING never locks input and never calls `UI.play_dialogue`.
2. **A greeting fires once per approach.** It's armed at spawn and disarmed when the bubble
   shows. It re-arms only after both of these happen: the player has left `notice_radius`, and
   the cooldown that started when the notice ended has run out. A player who stays nearby never
   gets the bubble again, however long they wait. The cooldown only gates proximity greetings
   and the NOTICING stop. It never disables player-initiated interaction: E works in every
   state, including COOLDOWN and mid-route. Once a conversation starts, Emma stays still
   (INTERACTING) until it finishes.
3. **Spawning is safe.** These cases get regression tests:
   - No duplicates: one live instance per NPC id per world, including on re-entry and repeated
     `scene_changed`.
   - No blocked, door, spawn or invalid cells.
   - Entering and re-entering the neighborhood.
   - Cleanup: NPCs are freed with the old world and vacate its grid.
   - Grid restoration after a failed transition (OQ-D13).
4. **Markers:** the proposed names are accepted. world-m1 owns the final coordinates, and the
   npc lane adapts its data to the shared marker contract. It never edits world scenes.

## Integration with world-m1 (2026-11-11)

world-m1 merged to `main` first, using exactly the marker names below (its D-035). This branch
merged `main`:
- Its decision rows were renumbered: D-034 → D-037 → D-039 (Main installs the NPC director; display-fill took D-037) and D-035 →
  D-038 (NPC re-entry).
- `data/npcs/emma.json` dropped the graybox `cell` fallbacks, which no real map uses any more
  (A-015).

The JSON example in §1 still shows the fallback cells as they were designed.

## In scope

### 1. NPC data and loader (`data/npcs/*.json`, `scripts/npc/npc_db.gd`)

One file per NPC. M1 ships `data/npcs/emma.json`:

```json
{
  "id": "emma",
  "name": "Emma",
  "scene": "neighborhood",
  "color": "#c0607a",
  "dialogue_id": "npc.emma",
  "lines": ["Oh, hi there! Lovely day for a walk."],
  "notice_bubble": "Oh, hello!",
  "route": [
    {"marker": "waypoint:park_bench", "cell": [8, 14], "wait_s": 4.0, "activity": "sit", "face": "down"},
    {"marker": "waypoint:path_loop_1", "cell": [3, 14]},
    {"marker": "waypoint:path_loop_4", "cell": [3, 20]},
    {"marker": "waypoint:park_entrance", "cell": [9, 13], "wait_s": 1.5, "activity": "look_around"},
    {"marker": "waypoint:sidewalk_park", "cell": [12, 11], "wait_s": 3.0, "activity": "stand", "face": "down"}
  ],
  "routine": {"notice_radius": 2, "notice_max_s": 6.0, "cooldown_s": 8.0, "resume_delay_s": 0.5,
              "blocked_retry_s": 0.5, "blocked_retries": 2, "blocked_replans": 2}
}
```

- **Waypoints resolve marker-first, decided per map** (owner clarification on plan approval,
  item 2; it supersedes the original per-waypoint wording).
  - A map with any `waypoint:*` marker is a marker-contract map. There, a waypoint's `marker` is
    required: if it's missing, has a cell count other than 1, or sits on an invalid cell, that's
    an error and the waypoint is dropped, with no fallback.
  - Only a map with no `waypoint:*` markers at all (today's graybox) uses the explicit `cell`
    fallbacks.
  - That keeps npc-m1 playable now and lets world-m1's markers take over with no code change
    after it merges (assumption A-015).
  - An entry needs at least one of `marker` and `cell`.
- **Validation (D-027):** first the loader checks the shape: id unique and matching the file
  name, required keys, types, a known `activity` (`idle`, `stand`, `sit`, `look_around`) and
  `face`, positive timings, a route of at least two waypoints, and unknown keys reported. Then
  the spawner checks each NPC against the world it's being placed in: every resolved cell is in
  bounds and not solid, and none is on a `door:*` or `spawn:*` cell. An invalid waypoint is
  skipped with an error. An NPC with fewer than two valid waypoints isn't spawned. Nothing is
  half-applied, and every problem is reported through `push_error` and `get_errors()`.
- Timings and the notice radius are provisional tuning numbers in data, with loader defaults
  (A-016). Dialogue and personalities stay placeholders (01 §8): `lines` and `notice_bubble`
  are placeholder text, and `dialogue_id` is reserved for the dialogue lane.

### 2. Path planning (`scripts/npc/grid_path.gd`, pure static)

- `find_path(grid, from, to, avoid) -> Array[Vector2i]`: a BFS over `WorldGrid.neighbors4`
  order, so the result is deterministic. It respects `in_bounds` and `is_solid` and ignores
  actors, which are handled at step time.
- `avoid` holds the world's `door:*` and `spawn:*` cells (unless the cell is the target), so an
  NPC never stands on a door or the player's arrival cell (spec 03 §14, lanes M5 rule early).
  It returns `[]` when there's no path.

### 3. Routine FSM (`scripts/npc/npc_routine.gd`, RefCounted, pure)

States from spec 03 §6, with what M1 does in each:

| State | M1 behavior |
|---|---|
| `IDLE` | Waits `wait_s` at a waypoint with no activity, then advances. |
| `MOVING_TO_WAYPOINT` | Asks for one step at a time along the planned path. |
| `AMBIENT_ACTIVITY` | Waits `wait_s` at a waypoint with an activity. `sit` / `stand` face `face`. `look_around` turns through a fixed facing sequence. Placeholder visuals only. |
| `NOTICING_PLAYER` | The player is within `notice_radius` (Manhattan) and the NPC isn't on cooldown. It stops once the current step ends, faces the player, and shows `notice_bubble` once (through `UI.bubble`, which is non-blocking). It ends when the player leaves the radius or after `notice_max_s`, so the NPC never stands forever, then goes to RETURNING. |
| `INTERACTING` | The NPC's Interactable is busy (dialogue running): no steps, and it faces the player. Entered from any state. |
| `RETURNING_TO_ROUTINE` | After `resume_delay_s`, it re-plans from the current cell to the current waypoint, then MOVING. It starts the cooldown. |
| `COOLDOWN` | Not a separate standstill. While the cooldown runs, the NPC walks its routine but noticing is suppressed, so after a talk it walks off even if the player is still adjacent. `get_state()` reports the routine state, and `is_on_cooldown()` reports the cooldown. |

Determinism: no RNG anywhere. `tick(dt, ctx)` takes explicit inputs (`cell`, `moving`,
`player_cell`, `interacting`, and the last step's result) and returns actions (`step` dir,
`face` dir, `bubble` text). Every transition is unit-tested without nodes or timing.

**Collisions (03 §6, D-012, D-020):** if a step comes back blocked (the mover only turned), the
NPC waits `blocked_retry_s` and tries the same step again. Once `blocked_retries` attempts in a
row have failed (with the default 2: the first attempt plus one retry), it re-plans, avoiding every blocking cell seen on this leg (plus the static door/spawn avoid set).
The leg's blockers accumulate, so a re-plan never routes back through an earlier blocker and
can't go back and forth. It re-plans at most `blocked_replans` times per leg. A successful step
resets the failure count but not the leg's re-plan count, so the work per leg stays bounded. If
the leg's avoid set leaves no path, or the budget is used up and the retries fail again, it
skips to the next waypoint. A new leg resets everything, including the leg's blockers. (Tuned
after the T9 visual check, A-016: one re-plan with 4 retries left Emma standing about 4 s
before a skip.) It never pushes, swaps or teleports: it moves only with `try_step`. The one
exception is the spawn placement (`place_on`, via `GridMover.setup`), which happens while the
screen is black.

### 4. NPC actor (`scenes/actors/npc/npc.tscn`, `scripts/npc/npc_actor.gd`)

A thin `Node2D` with these children:
- `GridMover`.
- `Body`: a 16×32 placeholder `ColorRect` in the NPC's `color`, the same footprint as the
  player.
- `FacingIndicator`.
- `Interactable` with `follow_owner_cell = true`, so a moving NPC is found at its cell (03 §7).
  It also sets `interaction_id = "npc.<id>"`, `dialogue_id`, `speaker = name` and the
  placeholder `lines`.

Behavior:
- `configure(def, waypoints, avoid, start_index)` applies the NPC's data and resolved route, and
  `place_on(grid, cell, facing)` puts it on the grid (as built; the header of `npc_actor.gd` is the
  contract).
- `watch(player_mover)` gives the routine the player's live cell.
- `ui` is injectable and is passed to the Interactable and used for bubbles.
- `auto_tick` + `tick(dt)` let tests drive time, like `DogController`.
- `get_state()`, `get_routine()`, `get_mover()` and `get_npc_id()` expose state for tests.
- It carries out the routine's actions on its GridMover.

**OQ-D13 (resolved in the npc lane, no core change):** an NPC that re-enters the tree after
leaving it re-registers on its world's grid at its last cell, synchronously, so it's back before
a failed `go_to()` returns. If that cell is taken, it defers to the nearest free cell, after the
router has re-placed the player (fix round 1, QA round 1). A scene-swap
rollback therefore no longer leaves it off the grid. This is tested with a fixture world that's
detached and reattached, and with a real router rollback.

### 5. Spawner (`scripts/npc/npc_director.gd`, Node)

- Injectable `router` (default the `SceneRouter` autoload), `ui` (default `UI`) and `db` (lazy
  `NpcDB.load_default()`).
- On `Events.scene_changed(scene_id)`, it acts only if its own router is transitioning (the
  puppy's rule, so a fresh test router doesn't trigger the autoload's director). It reads
  `router.get_world()` and, for each NPC def whose `scene` == `scene_id`, does the following:
  1. Resolve its route against that world.
  2. Instance `npc.tscn`, `configure`, and add it to the world's `Actors`.
  3. `setup` it on the first valid waypoint cell that's free. If none is free, it doesn't spawn
     and reports an error. The player is already placed, so the NPC never takes the player's
     spawn cell.
  4. `watch(player mover)`.
- NPCs live under the world, so they're freed with it on the next swap. The director keeps only
  weak bookkeeping (`get_npcs()` drops freed ones).
- Re-entering a scene spawns the NPC again at its route start. That's off-screen repositioning
  during the fade, which spec 03 §6 allows. Routine progress isn't remembered across scenes in
  M1 (A-017; memory is npc-m2).

### 6. Visual check

A movie-mode capture (CLAUDE.md "Seeing the game") with a probe script: walk outside, watch
Emma walk part of her route, approach her, talk, and see her resume. The frames are checked by
eye, and the result is noted in the handoff.

### 7. Contract change (additive, like D-031): Main installs the NPC director

- **`scripts/core/main.gd`:** a new `_install_npcs()` adds an `NpcDirector` child named
  `NpcDirector`, using Main's `router` (via `get_router()`). It's idempotent, and `_ready()`
  calls it right after `_install_dialogue()`, before the first `go_to`. Also new:
  `get_npc_director()` (null before it ran). Nothing else in Main changes.
- **Why:** no fifth autoload (D-004). Nothing else owned by the npc lane runs at boot, and tying
  the director's lifetime to Main keeps it out of tests that don't build Main.
- **Tests:** a new `tests/core/test_main_boot.gd` test, in the pattern of
  `test_main_installs_the_dialogue_director_while_it_lives`, checks that it's installed before
  the first swap, uses Main's injected router, and is freed with Main. The existing boot
  walkthrough must stay green: Emma's route is in the park, away from the
  `spawn:from_house` walk.
- **Docs:** lanes.md §10 (Main row and a new "NPC" table), the `technical-design.md` §3 row, a
  DECISIONS row `D-039 planned (npc-m1)`, and a "Contract changes" section in `docs/lanes/npc.md`
  and the PR. **opening-flow must keep calling `_install_npcs()`** when it replaces the
  quick-start `_ready()`.

## Marker contract with world-m1 (minimal, proposed by npc-m1)

This is recorded in `docs/lanes/npc.md`, and the owner relays it to the world-m1 chat. world-m1
owns the names and cells. If it picks different names, npc-m1 only edits `data/npcs/emma.json`.

| Marker | Cells | Meaning | Used by |
|---|---|---|---|
| `waypoint:park_bench` | 1 | A walkable cell next to the bench (not the bench tile), where an NPC sits or stands. | Emma (M1, M3), Maya (later) |
| `waypoint:park_entrance` | 1 | A walkable cell just inside the park entrance. The entrance stays at least 2 cells wide, so a pausing NPC never closes it. | Emma, Daniel (later) |
| `waypoint:porch_plants` | 1 | A walkable cell in front of the porch plants (watering spot). | Mrs. Wilson (M4) |
| `waypoint:path_loop_1` … `_4` | 1 each | The walking-path loop's corners in clockwise order, on path tiles. | Emma, Maya, residents |
| `waypoint:sidewalk_park` | 1 | A sidewalk cell near the park entrance. | Emma |

Rules for every `waypoint:*` marker: exactly one cell, not solid, not on or blocking a `door:*`
or `spawn:*` cell, outside `area:encounter`, and all of them reachable from each other by
4-direction walking. npc-m1 tests use fixture maps under `tests/fixtures/npc/` that carry these
markers. They never use world-m1's maps.

## Out of scope (later milestones or other lanes)

- Memory, event recording, the world-phase setter, save/load and repeat dialogue (npc-m2).
- Cooper, leash binding and the encounter (npc-m3, encounter lane).
- Personality traits (03 §3; npc-m2/m3).
- Other NPCs (M4–M5).
- Editing world scenes or maps, or `data/dialogue/`.
- Real NPC dialogue (01 §8 reserved). Real art.
- Debug-overlay NPC lines (core). Remembering routine progress across scene changes.
- Everything in 03 §15.

## Assumptions (reversible, DECISIONS rows on this branch)

- **A-015:** route waypoints resolve marker-first with explicit graybox-cell fallbacks (dropped
  from `emma.json` at the world-m1 integration, see above). As designed: drop the
  fallbacks once world-m1's markers are on `main` (npc-m2).
- **A-016:** the notice radius is 2 (Manhattan) with a 6 s notice cap, an 8 s cooldown, a 0.5 s
  resume delay, a 0.5 s × 2 blocked retry and up to 2 re-plans per leg. All are provisional
  numbers in data. The blocked numbers were tuned after the T9 visual check (previously
  0.5 s × 4 with one re-plan).
- **A-017:** entering a scene restarts each NPC's route from its first free waypoint (off-screen
  during the fade). No routine progress is kept across scene changes in M1.
- **A-018:** the M1 NPC is Emma, alone. Cooper joins in npc-m3. Her lines and bubble are
  placeholders.

## Done when

- The FSM is unit-tested: every state and transition, notice, cooldown, interacting, and
  blocked retry, re-plan and skip.
- Path planning is unit-tested: shortest path, deterministic tie-break, avoid cells, no path.
- Loader errors are tested (D-027).
- Actor and spawner integration tests run on fixture maps and check these things:
  - Emma walks her whole route, and every move is a single-cell step: no position jump bigger
    than one cell except the spawn `place`.
  - A blocking actor makes her wait and re-plan, never push.
  - She stops while the Interactable is busy and resumes after.
  - She pauses when the player comes within the radius.
  - She re-places herself after a detach and reattach, and after a router rollback (OQ-D13).
- The Main install test passes.
- The movie-mode check shows her walking, stopping and resuming.
- Suite and boot smoke are green.
- The marker contract and integration dependencies are in `docs/lanes/npc.md` and the PR.
