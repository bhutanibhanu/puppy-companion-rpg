# Progress: world-m1

_Plan generated 2026-11-10 from design.md · 8 tasks · milestone mode (CLAUDE.md "Pipeline in
this project"): each task is committed once verified, with the suite green (plus the boot smoke
when scenes or boot code change)._

## Task list
- [x] T1 — Tile table: per-prop and decor tiles, regenerated reference PNG (91e61e7)
- [x] T2 — Home room layout (ac7e2a4)
- [x] T3 — Home and sign Interactables with dialogue ids (cross-lane test edits) (4ef2519)
- [x] T4 — Neighborhood layout (6f6ce60)
- [x] T5 — Waypoint markers, guarantees and world lane notes (601cdd4)
- [x] T6 — Door round trip and registry reciprocity tests (96adeb2)
- [x] T7 — Camera framing math (ee2c822)
- [x] T8 — Camera focus helper (282c7ba)

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

Sync docs: every task adds its own DECISIONS rows (`planned (world-m1)`) and
`technical-design.md` §3 rows. DEV_STATUS and the final pass on `docs/lanes/world.md` happen in
Verify, before `/ship`.

## Owner notes on plan approval (2026-11-10)

Approved as written (T1–T8, this order). Clarifications that apply to every task:
1. Home: cozy, visually distinct from the neighborhood, easy to navigate. All pinned cells kept,
   every interactable reachable.
2. Wire the existing dialogue ids exactly as agreed and leave DialogueDirector behavior
   untouched. **No Day 1 door gate** (opening-flow owns it).
3. Neighborhood 48×28: a believable small neighborhood, not an oversized empty grid. A clearly
   identifiable park, sidewalks, houses, natural encounter spaces.
4. All eight agreed `waypoint:` markers with their exact names: reachable, walkable, outside
   `area:encounter`, not on a door or spawn cell. NPC M1 consumes them.
5. Pixel scaling and camera framing follow `docs/visual-direction.md`: integer zoom, and existing
   camera behavior outside encounters stays as it is.
6. Shared-test edits follow the contract-change protocol (lanes.md §6). Regenerate the PNG from
   the table.
7. Automated tests for connectivity, interactables, marker validation, door round trips and
   camera framing. **Visually inspect** the house and neighborhood (movie-mode capture).

Escalate only breaking contracts or significant gameplay deviations. Never merge to `main`.

## Tasks

### T1 — Tile table: per-prop and decor tiles, regenerated reference PNG
- **Goal:** Add the tile ids design item 4 lists to the one runtime table and regenerate the art
  reference PNG.
- **Depends on:** none
- **Files (expected):** `scripts/world/placeholder_tileset.gd`, `assets/tiles/placeholder_tiles.png`
  (via `tools/make_placeholder_tiles.gd`), `tests/world/test_ascii_map.gd` (tile tests),
  `docs/visual-direction.md` (tile list pointer only), `docs/DECISIONS.md` (D-row: per-prop
  tile ids amend D-022), `docs/technical-design.md` §3 row.
- **Acceptance:**
  - WHEN the table is read, it SHALL contain `food_bowl`, `toy_basket`, `pet_bed`,
    `leash_hook`, `sign`, `counter`, `table`, `couch`, `houseplant`, `window`, `water` as solid
    tiles and `doormat`, `crosswalk` as walkable, and SHALL still contain every existing id,
    `object` included.
  - All tile colors SHALL stay distinct. The committed PNG SHALL match the table (the
    staleness test passes).
  - Existing maps SHALL load unchanged (they don't use the new ids yet).
- **Tests:** extend the tile-table test with the new ids and their solidity, and keep the color
  distinctness and PNG staleness tests green.
- **Status:** done (91e61e7)

### T2 — Home room layout
- **Goal:** Redraw `data/maps/house.json` as a warmer, denser one-room home with the new tiles,
  keeping the pinned cells.
- **Depends on:** T1
- **Files (expected):** `data/maps/house.json`, `tests/world/test_ascii_map.gd` (house layout
  test).
- **Acceptance:**
  - The map SHALL stay 14×10 with `spawn:start` (5,5), `object:food_bowl` (10,1), `door:front`
    (6,9), `spawn:from_outside` (6,8). The boot walkthrough corridor (row 5 x5..12 walkable,
    (13,5) solid; (11,2..5) and (12,4..5) walkable; row 8 x6..10 walkable) SHALL be walkable as
    before.
  - The four props SHALL use their own tile ids (`food_bowl`, `toy_basket`, `pet_bed`,
    `leash_hook`) on their existing `object:*` markers, each with a walkable neighbor reachable
    from both spawns. The leash SHALL stay within 2 cells of the door.
  - The house SHALL use `counter`, `table`, `couch`, `houseplant`, `window` and `doormat`.
    The edges SHALL be only wall, window, door or a wall-hung prop.
  - Every spawn SHALL reach every walkable cell. The scene grid SHALL match the map cell by cell.
- **Tests:** house layout test updated (new tiles, edges, pinned cells, corridor), plus the
  existing reachability and grid-match tests. Suite plus boot smoke (scene data changed).
- **Status:** done (ac7e2a4)

### T3 — Home and sign Interactables with dialogue ids (cross-lane test edits)
- **Goal:** Add the `ToyBasket`, `Bed` and `Leash` Interactables and set `dialogue_id =
  interaction_id` on all five world Interactables, updating the two tests that pin the old state.
- **Depends on:** T2
- **Files (expected):** `scenes/world/house.tscn`, `scenes/world/neighborhood.tscn`,
  `tests/core/test_interactable.gd` (listed contract change), `tests/dialogue/test_scene_dialogue.gd`
  (owner-approved cross-lane edit), new `tests/world/test_world_interactables.gd`.
- **Acceptance:**
  - The house SHALL have exactly 4 Interactables (`house.food_bowl`, `house.toy_basket`,
    `house.bed`, `house.leash`) and the neighborhood exactly 1 (`neighborhood.sign`). Each SHALL
    sit on its `object:*` marker with `dialogue_id == interaction_id`, a speaker, and 1–2
    placeholder lines.
  - WHEN the player's facing cell is a prop's cell, `Interactable.find_at` SHALL return that
    prop.
  - WHEN a DialogueDirector with the real dialogue data is registered on a fresh UI and each
    Interactable is interacted with, the first shown line SHALL come from `data/dialogue/` (not the
    placeholder), and the dialogue SHALL end with no input lock left. GameState is restored.
  - `test_scene_dialogue.gd`: `_only()` SHALL find by `interaction_id` and assert `dialogue_id
    == interaction_id`. The two placeholder tests SHALL clear `dialogue_id` on their instance
    first. All its tests SHALL pass.
  - `test_main_boot.gd` SHALL pass unchanged (if it doesn't, the fix is listed as a contract
    change in this task).
- **Tests:** the new world interactables test (set, markers, ids, director run per prop); the two
  edited files. Suite plus boot smoke.
- **Status:** done (4ef2519)

### T4 — Neighborhood layout
- **Goal:** Redraw `data/maps/neighborhood.json` at about 48×28: 4 houses, road with crosswalk and
  sidewalks, fenced park (2-wide gate, rectangular path loop, bench, pond, trees), and a
  rectangular `area:encounter`.
- **Depends on:** T1
- **Files (expected):** `data/maps/neighborhood.json`, `tests/world/test_ascii_map.gd`
  (neighborhood layout and spot-check tests), `docs/technical-design.md` §3 (map size).
- **Acceptance:**
  - `door:player_house` SHALL stay (5,5) and `spawn:from_house` (5,6). (5,7), (6,7) and (6,6)
    SHALL be walkable. `object:sign` SHALL use the `sign` tile, within 3 cells of the spawn.
  - The map SHALL have exactly 4 house-wall blobs with one door, set in the player's house.
  - There SHALL be a full-width road (2 rows) with sidewalk rows on both sides and at least
    one `crosswalk` cell, plus a park bounded by fence with one entrance gap of at least 2 cells
    off the south sidewalk, a `bench`, `water` and a rectangular loop of `path`.
  - `area:encounter` SHALL be a full rectangle of walkable cells, at least 16×10.
  - Every spawn SHALL reach every walkable cell. The grid SHALL match the map.
- **Tests:** neighborhood layout test rewritten for the above (house blob count 4, road rows,
  gate width, encounter rectangle). Spot checks updated to the new cells. Suite plus boot smoke.
- **Status:** done (6f6ce60). Also needed the listed tests/core/test_scene_router.gd map-size edit (see docs/lanes/world.md).

### T5 — Waypoint markers, guarantees and world lane notes
- **Goal:** Add the 8 agreed `waypoint:` markers to the neighborhood, test their guarantees, and
  write `docs/lanes/world.md` with the exact cells and the npc integration contract.
- **Depends on:** T4
- **Files (expected):** `data/maps/neighborhood.json`, new `tests/world/test_waypoints.gd`, new
  `docs/lanes/world.md`, `docs/DECISIONS.md` (D-row: the waypoint contract).
- **Acceptance:**
  - Each of `waypoint:park_bench`, `waypoint:park_entrance`, `waypoint:porch_plants`,
    `waypoint:path_loop_1` .. `_4`, `waypoint:sidewalk_park` SHALL mark exactly one walkable
    cell, reachable from every spawn, outside `area:encounter`, not a door or spawn cell, not
    4-adjacent to a door or spawn cell, and not a chokepoint.
  - Placement SHALL hold: bench = the cell directly south of a `bench` tile; park_entrance = the
    park cell directly inside the gate; porch_plants = directly south of a `plants` tile on a house
    that isn't the player's; path_loop_1..4 = the NW, NE, SE, SW corners of the path loop, with a
    straight run of `path` tiles between consecutive corners (1→2→3→4→1); sidewalk_park = a
    `sidewalk` cell within 3 cells of the gate.
  - `docs/lanes/world.md` SHALL list every marker (all prefixes) with its cells, the encounter
    rectangle, the npc integration requirements (runtime spawn under `Actors`, never nodes in world
    scenes, loader validates names, stay off spawn cells, requests via `docs/lanes/npc.md`), and the
    contract changes from T3.
- **Tests:** `test_waypoints.gd` asserts each guarantee and placement rule, plus a test that the
  cells in `docs/lanes/world.md`'s waypoint table match the map, so the doc can't drift. Suite
  plus boot smoke.
- **Status:** done (601cdd4)

### T6 — Door round trip and registry reciprocity tests
- **Goal:** Prove the doors work both ways on the real maps and registry.
- **Depends on:** T2, T4
- **Files (expected):** new `tests/world/test_world_transitions.gd` (tests only; data fixes in
  `data/scenes.json` only if a test exposes a problem).
- **Acceptance:**
  - For every door in `data/scenes.json`, its target spawn SHALL be 4-adjacent to a door in the
    target scene that leads back to the source scene, and the arrival facing SHALL point away from
    that door.
  - WHEN a fresh SceneRouter starts in the house and the player steps onto `door:front`, the
    router SHALL switch to `neighborhood` with the player on `spawn:from_house`. WHEN the player
    then steps onto `door:player_house`, it SHALL switch back to `house` with the player on
    `spawn:from_outside`. No input lock is left, every await has a budget, and all nodes are freed.
- **Tests:** the two above.
- **Status:** done (96adeb2)

### T7 — Camera framing math
- **Goal:** A pure RefCounted with the framing math the focus helper uses.
- **Depends on:** none
- **Files (expected):** new `scripts/world/camera_framing.gd`, new
  `tests/world/test_camera_framing.gd`, `docs/technical-design.md` §3 row.
- **Acceptance:**
  - `center_of(points)` SHALL return the pixel-rounded center of the points' bounding box (one
    point → that point; empty → `Vector2.ZERO`).
  - `is_valid_zoom(z)` SHALL be true only for ints 1..`MAX_ZOOM` (3).
  - `fits(points, view_size, zoom, margin)` SHALL be true when the bounding box plus `margin` on
    each side fits in `view_size / zoom`.
  - `best_zoom(points, view_size, max_zoom, margin)` SHALL return the largest integer zoom
    ≤ max_zoom that fits, else 1.
- **Tests:** table-driven cases for each function, including rounding, empty input and edge
  equality.
- **Status:** done (ee2c822). The technical-design.md §3 row lands with T8.

### T8 — Camera focus helper
- **Goal:** The thin `camera_focus.gd` node: focus, reframe, track, release, auto-release, driving
  the core FollowCamera.
- **Depends on:** T7, T4
- **Files (expected):** new `scripts/world/camera_focus.gd`, new `tests/world/test_camera_focus.gd`,
  `docs/DECISIONS.md` (D-row: camera anchor under the player, integer zoom, auto-release),
  `docs/technical-design.md` §3 row, `docs/lanes/world.md` (encounter lane usage).
- **Acceptance:**
  - WHEN `focus([a, b], 2)` is called with a fresh router whose player sits in the real
    neighborhood, the camera SHALL be a child of a `top_level` anchor under the player, the
    anchor SHALL be at `CameraFraming.center_of` the targets, `camera.zoom` SHALL be (2, 2),
    and the camera limits SHALL equal `FollowCamera.compute_limits` for the map and the zoomed
    view (refresh was called).
  - WHEN a Node2D target moves, the anchor SHALL follow on the next frame. WHEN a target is
    freed, it SHALL be dropped without error. WHEN all are gone, the last center SHALL be kept.
  - WHEN `focus` is called again while focused, it SHALL reframe and still restore the original
    zoom and target on release.
  - WHEN `release()` is called (or `Events.scene_changed` fires, or the helper leaves the
    tree), the camera SHALL be a child of the player again with the original zoom, limits
    refreshed, the anchor freed. A second `release()` SHALL be a no-op.
  - WHEN zoom isn't a valid integer zoom or targets is empty, `focus` SHALL return false with a
    warning and change nothing.
- **Tests:** the scenarios above with a fresh SceneRouter and the real neighborhood, frame
  budgets on every await, all nodes freed, GameState untouched or restored.
- **Status:** done (282c7ba). zoom is a Variant, not int, so 2.5 is refused instead of truncated (D-036).
