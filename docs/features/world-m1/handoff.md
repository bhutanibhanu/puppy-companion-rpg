# Feature Handoff: world-m1

## Goal
Turn the graybox maps into the first real layouts. That means a cozy home with four
Interactables wired to the dialogue data, and a 48×28 neighborhood with a park, an encounter
meadow and the 8 `waypoint:` markers agreed with npc-m1. It also adds a tested camera
focus/release helper for encounters. There is no gameplay logic and there are no NPCs.

## Files changed
```
 assets/tiles/placeholder_tiles.png      | Bin 389 -> 624 bytes
 data/maps/house.json                    |  36 +--
 data/maps/neighborhood.json             |  68 +++--
 docs/DECISIONS.md                       |   3 +
 docs/DEV_STATUS.md                      | (milestone row, what works, play checklist)
 docs/features/world-m1/design.md        | 191 ++++++++++++++
 docs/features/world-m1/handoff.md       | (this file)
 docs/features/world-m1/qa.md            | (QA verdicts)
 docs/features/world-m1/progress.md      | 214 +++++++++++++++
 docs/features/world-m1/state.json       |   7 +
 docs/lanes/world.md                     | 163 ++++++++++++
 docs/technical-design.md                |   8 +-
 docs/visual-direction.md                |  16 +-
 scenes/world/house.tscn                 |  25 ++
 scenes/world/neighborhood.tscn          |   1 +
 scripts/world/camera_focus.gd           | 224 ++++++++++++++++
 scripts/world/camera_framing.gd         |  79 ++++++
 scripts/world/placeholder_tileset.gd    |  18 +-
 tests/core/test_interactable.gd         |  44 +++-
 tests/core/test_scene_router.gd         |  10 +-
 tests/dialogue/test_scene_dialogue.gd   |  17 +-
 tests/world/test_ascii_map.gd           | 286 +++++++++++++++++---
 tests/world/test_camera_focus.gd        | 450 ++++++++++++++++++++++++++++++++
 tests/world/test_camera_framing.gd      | 133 ++++++++++
 tests/world/test_waypoints.gd           | 326 +++++++++++++++++++++++
 tests/world/test_world_interactables.gd | 299 +++++++++++++++++++++
 tests/world/test_world_transitions.gd   | 211 +++++++++++++++
```
No `scripts/core/` change, and no `project.godot` change. The APIs of `world_map.gd`,
`ascii_map.gd` and `door.gd` are unchanged.

## How to run
- Suite: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd` gives 453 passed, 0 failed.
- Boot smoke: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300` exits 0 with no `ERROR` lines.
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .` boots into the house. Press E on the
  bowl (top right), the toy basket and bed (bottom left) or the leash (beside the door). Step out
  of the door, walk south across the crosswalk into the park, and east to the meadow.

## Expected behavior
- **House (14×10).**
  - Layout: a kitchen L by the bowl, a couch and coffee table on the rug, a dining table,
    houseplants, windows on the top wall, a doormat inside the door, and a pet corner (bed and
    basket).
  - Pinned cells are unchanged: `spawn:start` (5,5), bowl (10,1), `door:front` (6,9),
    `spawn:from_outside` (6,8).
- **Interactables.**
  - `house.food_bowl`, `house.toy_basket`, `house.bed`, `house.leash` and `neighborhood.sign`
    each set `dialogue_id = interaction_id`.
  - In the game they play the dialogue lane's data through the DialogueDirector. Without a
    handler they fall back to short placeholder lines.
  - No Day 1 door gate (opening-flow owns it, A-008).
- **Neighborhood (48×28).**
  - North: 4 houses with yards. The neighbor's house has a porch with plants.
  - Middle: sidewalk, a 2-row road with crosswalks at x 10–11 and 30–31, sidewalk.
  - South-west: a fenced park with a 2-wide gate at (10,13)–(11,13), a rectangular path loop, a
    bench, a pond and trees.
  - South-east: `area:encounter` = Rect2i(28,15,18,10), all walkable grass.
- **Waypoints (D-035, the 8 names from npc-m1).**
  - `park_bench` (14,16), `park_entrance` (10,14), `porch_plants` (14,7).
  - `path_loop_1` to `path_loop_4`, clockwise from the north-west: (4,16), (19,16), (19,23),
    (4,23).
  - `sidewalk_park` (12,12).
  - Each is walkable, reachable from every spawn and outside the encounter area. None is on or
    next to a door or spawn, and none is a chokepoint.
- **Tiles (D-034).** Each prop gets its own tile id (`food_bowl`, `toy_basket`, `pet_bed`,
  `leash_hook`, `sign`), plus house decor tiles and `water` / `crosswalk`. The reference PNG is
  regenerated.
- **Camera (D-036).**
  - `camera_focus.gd` `focus(targets, zoom)` frames live Node2D targets and fixed points at an
    integer zoom (1..3). It uses a `top_level` anchor under the player and calls `refresh()`
    after every zoom change.
  - `release()` restores the follow target and zoom. It also runs automatically on a scene
    change and when the helper exits the tree.
  - The camera outside a focus is unchanged.

## Test plan
- **Automated, in `tests/world/`.**
  - Maps: validity, full 4-direction reachability from every spawn, grid matches the map cell by
    cell, house layout with pinned cells and the boot walkthrough corridor, neighborhood layout
    (4 house blobs, road, crosswalk, gate ≥2, loop, encounter rectangle ≥16×10).
  - Interactables: the set, markers and ids, `find_at`, and a director run per prop on the real
    data through a fresh UI.
  - Waypoints: every guarantee, placement rule, and a drift test against the
    `docs/lanes/world.md` table.
  - Door reciprocity, and a real router round trip house → neighborhood → house.
  - Camera framing math, and camera focus with a fresh router in the real neighborhood: focus,
    zoom and limits, tracking, freed targets, refocus, release, auto-release on scene change and
    on exit, bad input, idle router.
- **Updated shared tests** (listed contract changes in `docs/lanes/world.md`):
  - `tests/core/test_interactable.gd`: a per-scene Interactable table.
  - `tests/core/test_scene_router.gd`: the real 48×28 map size for the engine camera test.
  - `tests/dialogue/test_scene_dialogue.gd`: `_only()` finds by id, and the placeholder tests
    clear the id. Owner-approved.
- **Visual check (done, movie mode).**
  - The house capture reads as a warm, cozy room, and every prop is distinct.
  - The neighborhood overview shows the houses, road and crosswalks, the identifiable park, and
    the meadow.
- **Manual, for the owner.** The play checklist in `DEV_STATUS.md`, step 5 onward, now with the
  data dialogues.

## Known risks
- **npc-m1 integration.** npc-m1 was built in parallel against its own fixture map. After both
  merge, check its `data/npcs/` waypoint names against `docs/lanes/world.md` (exact names, single
  cells). A mismatch is a data rename. Neither branch edits the other's files.
- **DECISIONS ids.** D-034, D-035 and D-036 could collide with npc-m1's rows. Whichever branch
  merges second renumbers (lanes.md §7).
- **Dialogue in play.** In the real game the bowl and leash now set `day1.fed_puppy` and
  `day1.has_leash`, and the props apply the dialogue lane's provisional stat effects. This is the
  intended wiring, but it is new behavior in play.
- **Boot walkthrough coupling.** `test_main_boot.gd` still pins house cells (kept), and it
  injects a fresh UI with no handler, so it still sees the placeholder lines.
- **Camera.** `follow()` reparents the camera. The anchor under the player avoids freeing the
  camera with a world. Near the map's east edge, framing at zoom 2 is shifted by the camera's
  map limits (documented).
- **Encounter meadow.** It is plain open grass on purpose. Whether it feels too empty is an
  art and owner call.

## Open questions
- None new for the design team. OQ-D7 (non-integer zoom) stays open, and the helper accepts
  integer zoom only.
- Integration item: reconcile the npc-m1 waypoint usage after both merge (flagged in
  `docs/lanes/world.md` and the PR).
