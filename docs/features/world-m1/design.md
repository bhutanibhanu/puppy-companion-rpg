# world-m1: first real home and neighborhood layouts, named markers, camera focus helper

_Lane: world. Slug: world-m1. Branch `feat/world-m1`, worktree
`/Users/ray/dev/puppy-companion-rpg-world-m1`. Scoped 2026-11-10. Specs: 01 §2D, §3; 02 §2, §5;
03 §2. Prompt: `docs/workflow/lane-prompts.md` §1 plus the dialogue lane's requests
(`docs/lanes/dialogue.md`) and the npc-m1 coordination note._

## Goal

Turn the foundation's graybox maps into the first real layouts: a warmer, denser home room with
its four interactive objects wired to the dialogue lane's ids, and a neighborhood with 4 houses,
a park, a documented encounter area and named routine waypoints for the npc lane.
Add a tested camera focus/release helper for encounters. No gameplay logic, no NPCs.

## Owner approval (2026-11-10)

Design approved, including the cross-lane edit to `tests/dialogue/test_scene_dialogue.gd`
listed below. Marker names follow the approved npc-m1 design (item 3).

## Starting point (what `main` already has)

- `data/maps/house.json` (14×10) already has markers `spawn:start`, `spawn:from_outside`,
  `door:front`, `object:food_bowl` (10,1), `object:toy_basket`, `object:bed`, `object:leash`
  (beside the door). Only the food bowl has an Interactable node.
- `data/maps/neighborhood.json` (40×24) has 3 houses, a road with sidewalks, a fenced park with a
  path loop and bench, a porch with plants, `area:encounter`, `object:sign`. No routine markers.
- Doors both ways already work (`data/scenes.json`, D-023). Reachability, map validity and
  grid-vs-map tests exist in `tests/world/test_ascii_map.gd`.

## In scope

1. **Home room (`data/maps/house.json`, `scenes/world/house.tscn`).**
   - Keep 14×10 and the cells other tests pin: `spawn:start` (5,5), food bowl (10,1),
     `door:front` (6,9), `spawn:from_outside` (6,8), and the boot walkthrough's corridor
     (row 5 x5..12 with a wall at x13, column x11–12 rows 2–5, row 8 x6..10). If a layout change
     ever needs to move one, `tests/core/test_main_boot.gd` is updated on this branch and listed
     (contract change).
   - Denser and warmer: a kitchen corner, a couch and table, a houseplant, windows on the top
     wall, a doormat inside the door. New house tile ids (below).
   - Interactables, all on their `object:*` markers, each with `dialogue_id = interaction_id`
     and 1–2 short placeholder lines (used only when no dialogue handler runs):
     `house.food_bowl` (exists: set `dialogue_id`), `house.toy_basket`, `house.bed`,
     `house.leash` (new nodes `ToyBasket`, `Bed`, `Leash`). No care logic: effects and flags
     come from the dialogue lane's data (lanes.md §5).
2. **Neighborhood (`data/maps/neighborhood.json`, `scenes/world/neighborhood.tscn`).**
   - Grow to about 48×28. Keep `door:player_house` (5,5) and `spawn:from_house` (5,6) and the
     cells around the spawn the boot walkthrough uses ((5,7), (6,7), (6,6)).
   - North: 4 houses (only the player's has a door). The neighbor's house has the porch with
     plants. Sidewalk, a two-lane road with a crosswalk, sidewalk.
   - South-west: a fenced park with a two-cell entrance gap off the south sidewalk, a
     rectangular walking-path loop, a bench, a small pond, trees, and a quiet grass corner.
   - South-east: `area:encounter`, a clean rectangle of open grass, at least 16×10 cells, so the
     two dogs can stand 5+ tiles apart with room around them (02 §5 observation zone).
   - `neighborhood.sign` (exists): set `dialogue_id`. It stays near the spawn.
3. **Named routine waypoints (spec 03 §2), as agreed with the approved npc-m1 design**
   (owner-relayed coordination update, 2026-11-10). Marker prefix `waypoint:<id>`, one cell each,
   exactly these 8 names:
   | Marker | Where | Spec 03 §2 use |
   |---|---|---|
   | `waypoint:park_bench` | beside the bench: the walkable cell directly south of it (in front) | Emma, Maya (bench) |
   | `waypoint:park_entrance` | just inside the park entrance; the entrance gap is at least 2 tiles wide | Emma, Daniel (park entrance) |
   | `waypoint:porch_plants` | in front of the porch plants: the walkable cell directly south of a plants tile on the neighbor's porch | Mrs. Wilson (watering plants) |
   | `waypoint:path_loop_1` .. `waypoint:path_loop_4` | the four corners of the rectangular walking-path loop, clockwise: 1 = north-west, 2 = north-east, 3 = south-east, 4 = south-west | Emma (park walk), Daniel (loop), Maya (walking path) |
   | `waypoint:sidewalk_park` | on the south sidewalk, near (outside) the park entrance | Emma (sidewalk leg) |
   **Guarantees (tested):** each waypoint is exactly one walkable cell; reachable by
   four-direction movement from every spawn; outside `area:encounter`; not a door or spawn cell.
   Stricter extras the world adds on its own: not 4-adjacent to a door or spawn cell, and not a
   chokepoint (blocking it leaves every other walkable cell reachable from `spawn:from_house`).
   Consecutive loop corners (1→2→3→4→1) are joined by a straight run of `path` tiles, so walking
   corner to corner stays on the path.
   **World M1 owns the coordinates and the map; NPC M1 owns spawning and routines.** Route
   order, timing, idle actions and facing live in `data/npcs/`. Read a waypoint with
   `world.get_marker_cell("waypoint:<id>")` (the existing WorldMap API, no change). More
   waypoints (Maya's quiet grass, Daniel's patrol, Alex's walk) come on request in later npc
   milestones.
4. **Tiles (`scripts/world/placeholder_tileset.gd`, regenerated `assets/tiles/placeholder_tiles.png`).**
   - Per-prop tile ids instead of the single shared `object` tile, so the art lane can draw a
     bowl, a basket, a bed, a leash hook and a sign separately: `food_bowl`, `toy_basket`,
     `pet_bed`, `leash_hook`, `sign` (all solid, a bright "press E here" family of colors).
     `object` stays in the table (fixtures and other maps may use it).
   - New house tiles: `counter`, `table`, `couch`, `houseplant`, `window` (solid), `doormat`
     (walkable). New outside tiles: `water` (solid), `crosswalk` (walkable).
   - Rerun `tools/make_placeholder_tiles.gd` (the staleness test enforces it).
5. **Camera focus helper (`scripts/world/camera_framing.gd` + `scripts/world/camera_focus.gd`).**
   - `camera_framing.gd` (RefCounted, pure statics): the pixel-rounded center of a set of
     points, integer zoom validation (1..`MAX_ZOOM`, 3), whether points fit the view at a zoom
     with a margin, and the largest fitting integer zoom up to a cap.
   - `camera_focus.gd` (thin Node, added by the encounter lane to its own nodes): injectable
     `router` (default the SceneRouter autoload) for `get_camera()` / `get_player()`.
     `focus(targets: Array, zoom: int = 1) -> bool` frames Node2D targets (tracked live each
     frame; freed ones are dropped) and/or fixed `Vector2` global points. It parks a `top_level`
     anchor `Node2D` under the player (so it survives scene swaps and is never freed with a world),
     calls `camera.follow(anchor)`, sets `zoom`, then `refresh()`. Refocusing while focused
     reframes without losing the saved state. `release()` restores the saved zoom, `follow()`s
     the player again, calls `refresh()` and frees the anchor. It is idempotent and runs
     automatically on `Events.scene_changed` and when the helper leaves the tree.
     `is_focused()`, `get_center()`, `get_zoom()`. Non-integer or out-of-range zoom, or no
     targets: warning, `false`, nothing changed. The camera's map limits still clamp the view
     near map edges.
   - Integer zoom only (OQ-D7 stays open for the design team / art lane).
6. **Tests (`tests/world/`).** Updated layout tests for both maps (new tiles, 4 houses, the
   encounter rectangle, the house's pinned cells). New: waypoint guarantees (item 3), Interactables
   per scene with `dialogue_id = interaction_id` on their markers, a real door round trip
   house → neighborhood → house through a fresh SceneRouter, a registry check that each door's
   target spawn sits next to its reciprocal door, and camera framing (pure) and focus (node,
   fresh router + real world: focus, reframe, track, freed target, zoom + limits refresh,
   release, scene-change auto-release, bad input).
7. **Docs.** New `docs/lanes/world.md` (markers with exact cells, the encounter rectangle, the npc
   and encounter integration contract, contract changes, requests). DECISIONS rows (`planned
   (world-m1)`), `technical-design.md` §3 rows for the two new scripts, `lanes.md` §10 world rows,
   DEV_STATUS before `/ship`.

## Cross-lane edits (listed contract changes, need the owner's OK with this design)

- **`tests/core/test_interactable.gd`** (integrator-owned test, the lane prompt asks for it):
  `test_each_graybox_scene_has_one_placeholder_interactable_on_its_marker` becomes a per-scene
  table (house: 4, neighborhood: 1), each on its marker with `dialogue_id == interaction_id`.
  The bowl stays at (10,1), so the rest of the file is unchanged.
- **`tests/dialogue/test_scene_dialogue.gd`** (dialogue-lane test, **not** in the lane prompt):
  its `_only()` helper asserts "one Interactable in the world" and "no dialogue_id in the scene
  (as on main)", which this milestone makes false by design. Smallest edit: `_only()` finds the
  Interactable by `interaction_id` and asserts `dialogue_id == interaction_id`. The two "without
  dialogue_id plays the placeholder" tests clear `dialogue_id` on their instance first. No
  dialogue data or code changes. The alternative (leave the scenes without ids) contradicts the
  dialogue lane's own request.
- **`tests/core/test_scene_router.gd`** (integrator-owned, added during T4 and not in the approved
  list): its engine camera test pinned the real neighborhood at 640×384 px. It now uses a new
  `NEIGHBORHOOD_MAP_PX` (768×448) constant. The same kind of layout pin as `test_interactable`.
  Listed in `docs/lanes/world.md` and flagged in the PR for the owner's explicit OK.
- **`tests/core/test_main_boot.gd`**: no change expected (pinned cells kept). If the dialogue id
  on the bowl changes the walkthrough (it injects a fresh UI with no handler, so the placeholder
  lines should still play), the fix is listed here.
- No `scripts/core/` change. No API change to `world_map.gd`, `ascii_map.gd` or `door.gd`. The
  `waypoint:` prefix needs no parser change (AsciiMap accepts any marker name).

## Coordination with npc-m1 (running in parallel)

- `docs/lanes/npc.md` doesn't exist on `main`. The marker names come from the approved npc-m1
  design, relayed by the owner (item 3). Nothing from npc-m1's worktree is assumed visible here.
  npc-m1 codes against the names with its own fixture map; world-m1 tests its real maps against
  them. Neither lane edits the other's files.
- Integration requirements for npc (in `docs/lanes/world.md` and the PR handoff): spawn NPC
  actors (Emma) at runtime under the world's `Actors` node from npc data, never as nodes in world
  `.tscn` files; validate waypoint names against the world's markers in the npc loader (D-027);
  keep NPCs off spawn cells (OQ-D13); ask for new waypoints in `docs/lanes/npc.md`.
- After both merge, the integrator checks npc-m1's data against these 8 names and the final
  cells. A mismatch is a data rename, not code.

## Out of scope

NPC nodes, routines or spawning (npc lane). Encounter logic, zones and spawn cells (encounter
lane; it may request markers). Front-door Day 1 gating (opening-flow). Dialogue content (dialogue
lane). Real art, fonts, animations (art lane). Non-integer zoom (OQ-D7). Save/load.

## Constraints

Four autoloads, no `project.godot` edits, no `class_name` (D-004, D-017). Logic in RefCounted
and nodes thin, deterministic (D-014). Tests inject a fresh SceneRouter/UI, restore GameState, and
put a budget on every await (D-015, D-027). Tiles come from the one runtime table (D-022).
Placeholder art only.

## Acceptance (done when)

- Both maps validate; every spawn reaches every walkable cell; the grid matches the map cell by
  cell (collisions correct).
- House: 4 Interactables on their markers, `dialogue_id = interaction_id`. Each talks through the
  DialogueDirector with the real dialogue data (proved in tests through a fresh UI).
- Neighborhood: 4 houses, road with sidewalks, park with gate, loop, bench, the sign wired, and
  `area:encounter` a walkable rectangle of at least 16×10 that is documented.
- All 8 `waypoint:` markers exist and meet the item 3 guarantees. Their exact cells are in
  `docs/lanes/world.md` and the PR handoff.
- Doors both ways through a real router round trip.
- Camera helper unit- and scene-tested, integer zoom only, `refresh()` after every zoom change,
  `follow()` the player on release.
- Suite green and boot smoke clean (exit 0, no `ERROR` lines).

## Assumptions (reversible, to DECISIONS.md)

- The `waypoint:` names and guarantees above are the npc placement contract (technical, 01 §8;
  agreed with npc-m1).
- Per-prop tile ids amend D-022's single `object` tile for props.
- The camera anchor lives under the player and the helper auto-releases on scene change.
- Layout specifics (which house is Mrs. Wilson's, where the bench is) are placeholder placement,
  not character decisions. NPC personalities and routines stay with the design team and npc lane.

## Risks

- **npc-m1's fixture cells differ from the real map:** npc-m1 picks routes by name, so only the
  names must match. The integrator checks them after both merge. Flagged in the PR.
- **Boot walkthrough coupling:** the house edits must keep the pinned corridor. The tests catch
  any drift.
- **Camera reparenting:** `follow()` reparents the camera. Keeping the anchor under the
  persistent player avoids freeing the camera with a world. Tests cover a scene change while
  focused.
- **Larger neighborhood vs boot time:** 48×28 is about 1.3k cells, trivial.
