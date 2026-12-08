# Lane notes: world

_Lane: world. Milestone: world-m1 (merged to `main` in PR #4, 2026-11-11). Running notes for the
integrator, the other lanes and the next milestone's chat. Append, don't rewrite
(`docs/workflow/lanes.md` §7)._

Design: [`docs/features/world-m1/design.md`](../features/world-m1/design.md). Plan and status:
[`docs/features/world-m1/progress.md`](../features/world-m1/progress.md).

## Contract changes

Listed per `docs/workflow/lanes.md` §6 step 5. All are test edits that follow from the new
layouts and from setting `dialogue_id` in the world scenes. No `scripts/core/` or dialogue code
or data changed.

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `tests/core/test_interactable.gd` | `test_each_graybox_scene_has_one_placeholder_interactable_on_its_marker` is renamed `test_each_world_scene_has_its_interactables_on_their_markers` and becomes a per-scene table: house 4 (`house.food_bowl`, `house.toy_basket`, `house.bed`, `house.leash`, in that tree order), neighborhood 1 (`neighborhood.sign`). Each on its marker, `dialogue_id == interaction_id`, `get_dialogue_key() == interaction_id`, a speaker, 1–3 lines, `get_cells()` == the map's marker cells (non-empty). The rest of the file is unchanged. | The old test pinned one Interactable per scene and "no dialogue id yet", which world-m1 makes false by design (design item 1, the dialogue lane's request). | integrator (owns the test) |
| `tests/dialogue/test_scene_dialogue.gd` | `_only()` finds the Interactable by `interaction_id` (no "one Interactable in the world" assertion) and asserts `dialogue_id == interaction_id`. The two "without dialogue_id plays the placeholder" tests set `dialogue_id = ""` on their instance first. One header sentence now says the scenes carry the ids. No other change. | Same cause: the house now has 4 Interactables and every world Interactable has its id. | dialogue (owner-approved 2026-11-10) |
| `tests/core/test_scene_router.gd` | New `const NEIGHBORHOOD_MAP_PX: Rect2 = Rect2(0, 0, 768, 448)` (the real 48×28 map), used only by `test_camera_follows_player_and_engine_matches_the_math` (the map-rect-on-swap assert and the two `compute_position` comparisons). `NEIGHBORHOOD_PX` (640×384) stays for the pure camera-math cases, which never load the map. No other change. | The engine test loads the real neighborhood, which T4 grew from 40×24 to 48×28. Same kind of layout pin as the two above. | integrator (owns the test) |

## Interactables

All world `.tscn` Interactables are plain `Node`s, direct children of the world root, placed by
their `object:*` map marker (`scripts/core/interactable.gd`, rule 2). Each sets
`dialogue_id = interaction_id` (lanes.md §5), so with the dialogue lane's director registered the
data dialogue plays; without a handler the short placeholder `lines` play. The props are solid
tiles: face one from a walkable neighbor and press E. Pinned by
`tests/world/test_world_interactables.gd` and `tests/core/test_interactable.gd`.

| Node | `interaction_id` = `dialogue_id` | Marker | Cell | Dialogue data |
|---|---|---|---|---|
| `House/FoodBowl` | `house.food_bowl` | `object:food_bowl` | (10,1) | `data/dialogue/house.json` |
| `House/ToyBasket` | `house.toy_basket` | `object:toy_basket` | (2,8) | `data/dialogue/house.json` |
| `House/Bed` | `house.bed` | `object:bed` | (1,8) | `data/dialogue/house.json` |
| `House/Leash` | `house.leash` | `object:leash` | (7,9), wall-hung beside the door | `data/dialogue/house.json` |
| `Neighborhood/Sign` | `neighborhood.sign` | `object:sign` | (7,7), 3 cells from `spawn:from_house` | `data/dialogue/neighborhood.json` |

The front door stays ungated: no Interactable and no `dialogue_id` on `door:front`. The Day 1
gate (`house.front_door.hint` while `day1.fed_puppy` or `day1.has_leash` is missing) belongs to
opening-flow (A-008).

## Markers

World M1 T5. Every marker in the two shipped maps, read with `get_marker_cell(name)` (first
cell) or `get_marker_cells(name)` (all cells, row-major) on the world scene root or its
`AsciiMap`. Cells are `(x,y)`, with (0,0) the top-left. Every marker except `area:*` is exactly
one cell (tested in `tests/world/test_ascii_map.gd`). Marker kinds: `spawn:`, `door:`,
`object:`, `area:`, and since T5 `waypoint:`. `AsciiMap` accepts any marker name, so the new
prefix needed no parser change. The one test edit for it is in `test_required_markers_present`,
which now also accepts the `waypoint:` kind.

| Map | Marker | Cells | Meaning |
|---|---|---|---|
| house | `spawn:start` | (5,5) | Boot spawn, on the rug |
| house | `spawn:from_outside` | (6,8) | Arrival from the neighborhood, on the doormat just inside the door |
| house | `door:front` | (6,9) | Front door (bottom wall). Leads to `neighborhood` / `spawn:from_house`. Ungated (A-008, opening-flow) |
| house | `object:food_bowl` | (10,1) | `House/FoodBowl` Interactable, `food_bowl` tile |
| house | `object:toy_basket` | (2,8) | `House/ToyBasket` Interactable, `toy_basket` tile |
| house | `object:bed` | (1,8) | `House/Bed` Interactable, `pet_bed` tile |
| house | `object:leash` | (7,9) | `House/Leash` Interactable, `leash_hook` tile, wall-hung beside the door |
| neighborhood | `spawn:from_house` | (5,6) | Arrival from the house, just outside the player's door |
| neighborhood | `door:player_house` | (5,5) | The player's front door. Leads to `house` / `spawn:from_outside` |
| neighborhood | `object:sign` | (7,7) | `Neighborhood/Sign` Interactable, `sign` tile |
| neighborhood | `area:encounter` | Rect2i(28,15,18,10), 180 cells | The meadow for encounters (below) |
| neighborhood | `waypoint:park_entrance` | (10,14) | NPC routine waypoint (below) |
| neighborhood | `waypoint:park_bench` | (14,16) | NPC routine waypoint (below) |
| neighborhood | `waypoint:porch_plants` | (14,7) | NPC routine waypoint (below) |
| neighborhood | `waypoint:path_loop_1` | (4,16) | NPC routine waypoint (below) |
| neighborhood | `waypoint:path_loop_2` | (19,16) | NPC routine waypoint (below) |
| neighborhood | `waypoint:path_loop_3` | (19,23) | NPC routine waypoint (below) |
| neighborhood | `waypoint:path_loop_4` | (4,23) | NPC routine waypoint (below) |
| neighborhood | `waypoint:sidewalk_park` | (12,12) | NPC routine waypoint (below) |
| neighborhood | `object:park_sign` | (9,8) | world-m2: `Neighborhood/ParkSign` Interactable, `sign` tile, read from (9,9) |
| neighborhood | `object:discovery_hedgehog` | (3,8) | world-m2: `DiscoveryHedgehog`, tile `object` (solid) |
| neighborhood | `object:discovery_cat` | (11,8) | world-m2: `DiscoveryCat`, tile `object` (solid) |
| neighborhood | `object:discovery_duckling` | (12,18) | world-m2: `DiscoveryDuckling`, tile `object` (solid) |
| neighborhood | `object:discovery_frog` | (7,19) | world-m2: `DiscoveryFrog`, tile `object` (solid) |
| neighborhood | `object:discovery_bunny` | (17,18) | world-m2: `DiscoveryBunny`, tile `object` (solid) |
| neighborhood | `area:park_arrival` | (10,13), (11,13) | world-m2: the two park gate cells, tile `path` (walkable). Read by `ParkArrival` |

### Waypoints (npc lane contract)

The 8 names agreed with npc-m1 (DECISIONS D-035) plus 4 added by npc-m5 (D-190), 12 in all. Each marker is one cell on its own legend
char, and the cell keeps the tile it had before (`path`, `grass` or `sidewalk`). The loop corners
go **clockwise**: 1 north-west, 2 north-east, 3 south-east, 4 south-west. Consecutive corners
(1→2→3→4→1) are joined by straight runs of `path` tiles, so walking corner to corner stays on the
path. `tests/world/test_waypoints.gd` checks this table against the map, so the table can't
drift from the map.

| Marker | Cell | Tile | Placement | Spec 03 §2 use |
|---|---|---|---|---|
| `waypoint:park_bench` | (14,16) | path (`B`) | Directly south of (in front of) the bench at (14,15), on the loop's north run | Emma, Maya (bench) |
| `waypoint:park_entrance` | (10,14) | path (`E`) | Directly inside (south of) gate cell (10,13). The gate is 2 wide: (10,13),(11,13) | Emma, Daniel (park entrance) |
| `waypoint:porch_plants` | (14,7) | grass (`P`) | Directly south of the plants at (14,6), the west end of the neighbor's porch (house x 14–20) | Mrs. Wilson (watering plants) |
| `waypoint:path_loop_1` | (4,16) | path (`1`) | Loop corner, north-west | Emma (park walk), Daniel (loop), Maya (walking path) |
| `waypoint:path_loop_2` | (19,16) | path (`2`) | Loop corner, north-east | Emma (park walk), Daniel (loop), Maya (walking path) |
| `waypoint:path_loop_3` | (19,23) | path (`3`) | Loop corner, south-east | Emma (park walk), Daniel (loop), Maya (walking path) |
| `waypoint:path_loop_4` | (4,23) | path (`4`) | Loop corner, south-west | Emma (park walk), Daniel (loop), Maya (walking path) |
| `waypoint:sidewalk_park` | (12,12) | sidewalk (`K`) | South sidewalk, outside the park, 2 cells from gate cell (11,13) | Emma (sidewalk leg) |
| `waypoint:front_yard` | (10,7) | grass (`Y`) | Front yard, diagonal to the cat (11,8) and the park sign (9,8), with (10,8) between them left free; added by npc-m5 | Mrs. Wilson (front yard) |
| `waypoint:north_sidewalk` | (22,9) | sidewalk (`N`) | North sidewalk (row 9), east of the crosswalk, between the houses' yards and the road; added by npc-m5 | Mrs. Wilson (sidewalk walk) |
| `waypoint:flower_beds` | (27,8) | grass (`L`) | Front yard below the flower beds at (27,7) and (28,7) (the `pp` plants); added by npc-m5 | Mrs. Wilson (flower beds) |
| `waypoint:sidewalk_east` | (25,12) | sidewalk (`e`) | South sidewalk (row 12), east of the gate and the west crosswalk, with the east crosswalk at x 30-31 still ahead; added by npc-m5 | Emma (east sidewalk leg) |

**Guarantees (tested in `tests/world/test_waypoints.gd`):** exactly these 12 `waypoint:` names
exist, and each marks one cell. Each cell is:
- walkable;
- reachable with four-direction moves from every spawn;
- outside `area:encounter`;
- not on a door or spawn cell, and not 4-adjacent to one;
- not a chokepoint: with the waypoint blocked, every other walkable cell is still reachable from
  `spawn:from_house`.

The placement rules in the table are tested too. The house has no waypoints.

### Encounter area

`area:encounter` is the rectangle **Rect2i(28,15,18,10)**: x 28–45, rows 15–24, 18×10 = 180
cells. Every cell is walkable grass (legend `,`). It sits south-east of the road, outside the park
(the park fence and a grass strip separate them), framed by hedges of trees. It is at least 16×10
(tested), which leaves room for dogs 5+ tiles apart (02 §5).

**For the encounter lane:** take dog spawn and standing cells from `area:encounter`'s cells, not
from hard-coded coordinates. Need a named cell (a start spot for Emma, Cooper or the player, or a
retreat point)? Ask for a marker in `docs/lanes/<lane>.md` "Requests to other lanes", and the world
lane adds it.

## Camera focus for the encounter lane

`scripts/world/camera_focus.gd` (D-036; full contract in its header). Add one as a child of your
encounter node. Inject `router` in tests (null means the SceneRouter autoload).

- `focus([cooper, puppy, emma], 2)` frames the targets. Node2D targets are tracked every frame
  and freed ones are dropped. `Vector2` global points stay fixed. Zoom is an int 1..3 only (OQ-D7).
  It returns `false` and changes nothing on a bad zoom, no valid target, or no world loaded.
- Call `focus` again to reframe. `release()` puts the camera back on the player at the old zoom.
  It runs by itself on a scene change and when the helper leaves the tree, and a second call does
  nothing. You never call `FollowCamera.refresh()` yourself: the helper does after every zoom change.
- Use `CameraFraming.best_zoom(points, camera.get_view_size(), 2, margin)` to pick the largest
  zoom that still fits everyone. At 480×270, zoom 2 shows 15×8.4 tiles.
- The map limits still clamp the view near map edges. At zoom 2 the view center stays within
  x 120–648 and y 68–380 px (the 768×448 map). That covers the middle of `area:encounter`
  (about (592,320) px), but framing near its east edge (x 41–45) gets shifted.
- The anchor is a `top_level` child of the player named `CameraFocusAnchor`. Don't free it
  yourself: `release()` does.

## Integration requirements for the npc lane

- **Names.** The 8 `waypoint:` names above were agreed with npc-m1 (owner-relayed 2026-11-10).
  Use them exactly as written.
- **Ownership.** World M1 owns the coordinates and the map. NPC M1 owns spawning and routines.
- **Reading cells.** Read a cell with `world.get_marker_cell("waypoint:<id>")`. This is the
  existing WorldMap API, with no change. `get_markers()` lists every name.
- **Spawning.** Spawn NPC actors at runtime, under the world's `Actors` node, from npc data. Never
  add them as nodes in world `.tscn` files: those scenes are the world lane's (lanes.md §5).
- **Validating names.** The npc loader validates its waypoint names against the world's markers
  (D-027). It reports each missing name through `get_errors()` (naming the file and the record)
  and never crashes or half-applies.
- **Keeping clear.** Keep NPCs off spawn cells and door cells (OQ-D13). No waypoint is on one or
  next to one.
- **Routine data.** Route order, timing, idle actions and facing live in `data/npcs/`. A waypoint
  is only a cell to stand on.
- **Pathing.** All 12 waypoints are in the one connected walkable component, so a BFS between any
  two of them succeeds on the static tiles. Dynamic occupants (the player, the puppy, other NPCs)
  can still block a step. Then pause and retry (spec 03 §6).
- **New waypoints.** Request them in `docs/lanes/npc.md` "Requests to other lanes".
- **Integration check.** npc-m1 was built in parallel against its own fixture map. After both
  lanes merge, the integrator checks npc-m1's `data/npcs/` waypoint names against the table
  above. A mismatch is a data rename, not a code change.

## Requests to other lanes

None outstanding from world-m1. world-m2's request to art (R1) is in "world-m2 as built" below.

## Status after merge (2026-11-11)

- world-m1 merged in PR #4 (`b6ea4d3`, squash merge). D-034, D-035 and D-036 are `active`.
  Suite 453 passed, 0 failed, and the boot smoke is clean on the merged `main`.
- **Owner, 2026-11-11:** the house and neighborhood layouts are approved as the initial playable
  version. Their visual feel is reviewed during playtesting and refined in the art pass
  (art-pass-1). The approval covers the extra `tests/core/test_scene_router.gd` edit.
- The waypoint contract is also summarized in `docs/workflow/lanes.md` §10 ("Map markers").

## Follow-ups (QA round 1, non-blocking, both reviewers SHIP)

**Carry these into the encounter integration** (encounter-emma-cooper is the first user of
`camera_focus.gd`), or into the next world milestone if it comes first. Nothing in play reaches
them today.
- **`camera_focus.gd` hardening:**
  - Treat a valid Node2D target that has left the tree like a freed one, so it is never read
    through `global_position` while detached.
  - Reject non-finite `Vector2` points (NaN, INF).
  - Document "one helper at a time", or skip saving state when the camera already sits on a
    `CameraFocusAnchor`. As it is, two overlapping helpers that release out of order leave the
    camera at the inner zoom.
- **Rollback while focused:** if a helper sits inside the old world, a failed `go_to` rollback
  (no `scene_changed`) still releases the focus, because detaching the world runs its
  `_exit_tree`. The camera returns to the player at zoom 1. The encounter lane should keep the
  helper outside the world, or refocus after a failed swap.
- **Anchor tracking reads targets in `_process`,** which runs before GridMover's step tween, so
  it can lag one frame (the effect D-023 describes for a copying camera). Framing a bounding-box
  center halves the motion, so expect at most 1–2 px. Check it in movie mode when the encounter
  uses it.
- **Untested paths:** the player or camera freed mid-focus (the `_process` release branch),
  release when the saved follow target was freed (the player fallback), and a paused tree.
- **Integrator:**
  - The `docs/workflow/lanes.md` marker-prefix list and §10 summary don't mention `waypoint:`
    or the camera helper yet. That file is integrator-owned.
  - After npc-m1 merges, check its `data/npcs/` waypoint names against the table above.

## Requests from puppy-m2 (2026-12-03, published before implementation): the discovery contract

Canonical text: `docs/lanes/puppy.md` (puppy-m2 is merged, PR #11, 2026-12-07). Nothing is required of you in code.

- Put each discovery `Interactable` in the group **`discovery`** (`groups=["discovery"]` in its `.tscn`).
- Its **`interaction_id`** is the discovery id, used verbatim by the puppy lane: non-empty, unique, never renamed after shipping.
- Trigger: **the player's E only.** The dog hears `Events.interaction_requested`. There is no direct-call API and no new `Events` signal, and world-m2 makes no extra react call after its dialogue (agreed 2026-12-03).
- Ownership: **world owns the visit flags (`walk.discovered.<id>`) and the dialogue. The puppy lane owns the investigation and the once-only Confidence reward.** Repeat reactions are allowed, repeat rewards are not.
- The puppy lane alone writes **`puppy.discovered.<interaction_id>`** (after a completed investigation) and alone applies the
  Confidence reward (+2, once). Your `walk.discovered.<id>` is a different flag: I never read or write it. Don't apply Confidence
  for a discovery yourself.

### puppy-m2 as built (2026-12-07): the discovery contract in the code

The contract above is unchanged and built as published. Details that matter to you:

- The reaction is the **private** `DogController._react_to_discovery`. There is no public method to call and no new `Events` signal. The only
  trigger is the dog hearing `Events.interaction_requested(target)` for a node in the group **`discovery`** (`DogController.DISCOVERY_GROUP`).
- A discovery with an empty `interaction_id` or no cell is ignored with a warning, and gets no generic notice either.
- The puppy goes to investigate when Confidence is at least 40 and it is not stressed (the same for every temperament), otherwise it only
  watches. A watch-only reaction writes nothing. If the puppy is already next to the discovery it sniffs in place.
- The flag `puppy.discovered.<interaction_id>` and Confidence +2 are written together, once, at the end of a completed sniff. A blocked or
  cancelled attempt writes nothing and can be retried by pressing E again. A repeat reaction never repeats the reward.
- Your `walk.discovered.<id>` is separate. The puppy lane never reads or writes it.
- Decision rows: DECISIONS D-065 (`active`, merged in PR #11). It was first proven with a fixture `Interactable` in the group `discovery`, because the puppy-m2
  branch was cut before world-m2 merged. After the merge, puppy-m2's `test_the_real_discovery_nodes_honour_the_puppy_contract` drives the real five nodes.
## world-m2 as built (scoped 2026-12-03, built 2026-12-06, merged to `main` in PR #10, `180ca4a`, 2026-12-07)

Design: [`docs/features/world-m2/design.md`](../features/world-m2/design.md) (owner-approved with amendments). Plan and
status: [`docs/features/world-m2/progress.md`](../features/world-m2/progress.md). The text below describes what is on
`main`. It was first published as "planned, provisional" on 2026-12-03 (the puppy-m2 seam text is unchanged from then).
It is final as of the merge. D-070 to D-072 are `active` in `docs/DECISIONS.md`, and A-030 and A-031 stand there as recorded assumptions.

### What was built

| Path | What |
|---|---|
| `scripts/world/discovery.gd` (+ `.uid`) | `Discovery`: extends the core Interactable by path. `discovery_id`, `sheet_name`, injectable `state`, `auto_tick`/`tick(dt)`, `flag_name()`, `is_discovered()`, `get_errors()`, and an `interact()` that plays the dialogue and then sets `walk.discovered.<id>` once. Draws a shadow `Sprite2D` and a body `Sprite2D` under the world's `Actors` at the cell centre (`Idle_South`, row y=64, 8 frames at 83 ms). **No puppy call** (a source-scan test). |
| `scripts/world/park_arrival.gd` (+ `.uid`) | `ParkArrival`: pending on a step onto `area:park_arrival`, re-checked every 0.25 s and on each `player_moved`, cancelled when the player leaves the park. Plays only when `GameState.is_input_locked()`, `UI.is_dialogue_open()` and `EncounterDirector.is_active()` are all false (director injected, else the main scene's `get_encounter_director()`, else none). Sets `walk.arrived_park` **before** the dialogue. |
| `scripts/world/park_region.gd` (+ `.uid`) | `ParkRegion.interior(grid, start, gate_cells)` (pure flood fill from `waypoint:park_entrance` with the gate cells as walls) and `contains(...)`. |
| `data/maps/neighborhood.json` | New legend chars `h a u f b` (the five discoveries, tile `object`), `<` (park sign, tile `sign`), `g` (gate cell, tile `path`, marker `area:park_arrival`). 8 row cells changed. **No tile id added** (all legend tiles are still among the 29). `_note` names the markers. |
| `scenes/world/neighborhood.tscn` | After `Sign`, in tree order: `ParkSign` (core `Interactable`), `DiscoveryHedgehog`, `DiscoveryCat`, `DiscoveryDuckling`, `DiscoveryFrog`, `DiscoveryBunny` (each `discovery.gd`, in the group `discovery`), then `ParkArrival`. The scene's placeholder lines are distinct stand-ins ("<ANIMAL> (placeholder text)."). The neighborhood now holds **7 Interactables** (the design said 8 by mistake). |
| `data/dialogue/walk.json` | 7 dialogues: `neighborhood.discovery.<id>` x5 (two-panel animal-only first visit, one-line repeat on `walk.discovered.<id>`), `neighborhood.park_sign`, `neighborhood.park_arrival` (two neutral panels). **Wording approved by the owner for this MVP, 2026-12-07 (A-031).** |
| `assets/discoveries/` | 15 files (5 animals x `_16px_scroller_outline_lit.png`, `_shadow.png`, `.json`), byte-identical to the art package, plus the 10 `.import` files for the PNGs. 15 rows in `CREDITS.md`. |
| `tests/world/` | `test_walk_map` (9), `test_park_region` (12), `test_walk_route` (4), `test_walk_content` (12), `test_discovery` (12), `test_discovery_assets` (6), `test_discovery_sprite` (17), `test_park_arrival` (17), `test_walk_scene` (4), `test_walk_flow` (8), plus the fixture `tests/fixtures/maps/discovery_world.json`. |

Suite: **1393 passed, 0 failed.** Boot smoke: exit 0, 0 `ERROR` lines.

### Markers and tile ids (as built)

Added to the "Markers" table above. All cells are pinned by `tests/world/test_walk_map.gd`.

| Marker | Cell | Logical tile | Legend char | Notes |
|---|---|---|---|---|
| `object:discovery_hedgehog` | (3,8) | `object` (solid) | `h` | front yard, 2 west of the path |
| `object:discovery_cat` | (11,8) | `object` (solid) | `a` | north end of the crosswalk (moved from (12,8), see A-030) |
| `object:discovery_duckling` | (12,18) | `object` (solid) | `u` | pond's east edge, inside the park |
| `object:discovery_frog` | (7,19) | `object` (solid) | `f` | pond's west edge |
| `object:discovery_bunny` | (17,18) | `object` (solid) | `b` | beside the flower bed near the east path |
| `object:park_sign` | (9,8) | `sign` (solid) | `<` | read from (9,9) |
| `area:park_arrival` | (10,13), (11,13) | `path` (walkable) | `g` | the park's only entrance |

Each prop cell has a walkable neighbour reachable from `spawn:from_house`, lies outside `area:encounter`, is off every
waypoint, spawn and door cell (and not 4-adjacent to a door or spawn), and is at least 2 (Manhattan) from every other
prop cell and from the old sign (7,7). The existing waypoint tests pass unchanged.

### Ids and flags

**For puppy-m2 (the agreed discovery seam, from its design §4.4 request, adopted unchanged and built as agreed):**
- Every discovery is an Interactable in the node group **`discovery`**, with `interaction_id = dialogue_id =
  "neighborhood.discovery.<id>"`, `<id>` in `hedgehog`, `cat`, `duckling`, `frog`, `bunny`. Key your flag on that string
  (`puppy.discovered.<interaction_id>`).
- **No `Events` signal and no core change.** The dog's existing E notice (`Events.interaction_requested`) is the trigger.
- **World does nothing to the puppy:** no `react`, no stat, no lookup. Your reaction and the Confidence reward are the
  only puppy response, and a repeat visit may show a reaction but never awards Confidence again (your guard).
- World writes `walk.discovered.<id>` (true) once, **after the discovery dialogue ends**, so a dialogue variant can tell
  first from repeat visits. Don't use it as your guard. `Sign` (`neighborhood.sign`) and `ParkSign`
  (`neighborhood.park_sign`) are not in the group.
- **This seam is tested end to end** since puppy-m2 merged (PR #11, 2026-12-07): `tests/puppy/test_puppy_m2_boot.gd` drives E on the real
  discovery nodes through the real dog (first visit, repeat, three interruptions). The world side is also tested alone (the group, the id, no puppy call, the flag timing).

**For day-flow and others:** flags `walk.discovered.<id>` (the five ids above) and `walk.arrived_park` (set when the park
arrival moment starts, once, before its dialogue). Read them with `GameState.get_flag`. They are the reflection's source for
"what you found" (lanes.md §11 S9). `walk.arrived_park` is set even if the arrival dialogue is interrupted.

### Contract changes (world-m2)

Same format as the table at the top. Nothing in `scripts/core/`, `scripts/npc/`, `scripts/encounter/`, `scripts/puppy/`,
the dialogue code, art code (`assets/tiles/`), `project.godot`, `world_map.gd` or any tile id changed.

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `tests/core/test_interactable.gd` | The per-scene table: neighborhood 1 row -> 7 rows (`neighborhood.sign`, `neighborhood.park_sign`, then the five `neighborhood.discovery.<id>`, in tree order). The `_interactables` helper now also counts subclasses of Interactable (script == Interactable or base script == Interactable), so `Discovery` nodes are found. The placeholder-speaker assertion is skipped for ids starting `neighborhood.discovery.` (narration has no speaker). Every other check is unchanged. | The scene gains six Interactables, five of them a subclass. | integrator (owns the test) |
| `tests/world/test_world_interactables.gd` (world-owned) | Neighborhood rows +6. New subclass-aware `_is_interactable` helper. Speaker assertion skipped for discoveries. `_first_data_speaker` reads the data node's speaker instead of a hard-coded `""` (the park sign speaks as "Sign"). A fresh `state` and `ui` are set on every world child that has them. | Same cause, plus the new nodes must not touch the real autoloads. | world |
| `data/dialogue/walk.json` (new file) | Seven dialogues, `_provisional`, wording a draft for the design team. The loader reads every `.json` in the folder, so no code changed and no existing dialogue id changed. | Listed cross-lane change (design item 5). | dialogue (folder), design team (wording) |
| `assets/discoveries/*` (new folder, art's tree) | The 15 files and 10 `.import` files described above. | Bounded import the owner allowed (design item 7). | art |
| `CREDITS.md` | A new section with 15 rows, one per file (CC BY 4.0, Frakassets, "unmodified"). | Required by the licence and by art's credits cross-check test. | art |

### Real-map check (Emma's route and encounter staging)

Tests in `tests/world/test_walk_route.gd` run on the real `neighborhood.tscn` and the real `data/npcs/emma.json` against a
baseline grid built from the same map with the prop cells made walkable again. Result on the real map: **Emma's 5 route legs
are identical in length with and without the props; 18 staging cases (every stop and every cell beside it where the player
could stand) have a stage wherever the baseline had one, 0 lost, 0 moved** (`Stage.find` with the real `tuning.json`; at
least 10 cases asserted so the test cannot pass empty). Spawn to gate is 12 steps. Any later change of a prop cell must
re-run these tests.

### Seen in play (T11, movie-mode capture)

Boot smoke exit 0 with 0 `ERROR` lines. A 1088-frame capture (movie mode records the 480x270 base viewport, so no true 2x
view) showed:
- all five animals with shadows on their cells, readable at actual size but small (the cat is the least distinct, its face
  does not resolve at 1x); the bright yellow graybox `object` block shows under each, as the owner accepted;
- layering is right: the player and puppy draw in front of a prop when standing south of it, and no prop is drawn over the player;
- the park sign and the old sign are plain pale-yellow blocks (graybox);
- every panel (sign, hedgehog first visit and repeat, arrival) opened and closed, with input unlocked after each;
- the arrival fired on stepping onto (10,13) and not again on re-entry;
- Emma and Cooper walked the sidewalk, the gate and to the bench unblocked, and no table or round piece showed under any
  animal (art's R1 is not on this branch);
- **Observation, not a defect:** Emma's own notice bubble (npc lane, non-blocking) was on screen over the arrival panel,
  because the probe teleported the player beside her. The arrival is deliberately not deferred for it (the owner's rule
  names encounters, input locks and dialogues). Recorded as OQ-D17.

### Open items

1. **R1 (art, not on this branch):** the tile resolver should draw ground, not the generic `object` piece (a round table in
   art-pass-1b), on `object:discovery_*` cells, keeping the id `object` and its solidity. Until then the graybox yellow block
   shows under each animal (owner accepted it as temporary). art-pass-1b was unmerged at the last check. If art-pass-1b merges
   first and R1 is missing, this lane stops and asks (cross-lane seam).
2. **The puppy-m2 seam is tested end to end** (done by puppy-m2, PR #11, 2026-12-07): E on a discovery gives the dog's discovery reaction,
   the dialogue still plays and the flag is set once. Nothing left for this lane.
3. **Wording approved** by the owner for this MVP, 2026-12-07 (A-031); no further wording round.
4. **OQ-D17:** Emma's notice bubble over the arrival panel (npc lane, non-blocking).
5. The sprites are small at 1x. The finished look waits for R1 and the art pass.

### Requests to other lanes

- **art:** R1, as above, in `docs/lanes/art.md` "Requests from world-m2" (the import and credits parts are done).
- **puppy-m2:** key your discovery behaviour and reward on the group `discovery` and the id, as in the seam above. Nothing
  else is needed from world.
- **npc:** none required. OQ-D17 asks whether Emma's bubble should defer to an open dialogue.

## Follow-ups from QA round 1 (world-m2, 2026-12-06, both reviewers SHIP, none blocking)

Carry these into the next world milestone or the integration. Nothing in play reaches them today. Full text: `docs/features/world-m2/qa.md`.
- **Tests to add:** `ParkArrival` detach and re-add (a router rollback: pending cancelled, the signal disconnected, reconnected on re-entry, the cached region reused); the scene's own `ParkArrival` against the real autoloads; an encounter becoming active mid-pending while an unrelated dialogue is open; leaving and re-entering the park while a blocker holds; an empty park interior (entrance marker missing); freeing or swapping the neighborhood while a discovery or arrival dialogue is awaiting completion (no error, no leaked lock, no stray flag).
- **Hardening, optional:** `Discovery._exit_tree` frees its sprites with `free()` when queued for deletion. Prefer `queue_free()` if a Discovery is ever freed alone inside a live world. `ParkArrival.is_safe()` reads the `GameState` autoload lock whatever `state` is injected (documented, guarded in the tests).
- **Test strictness:** `tests/world/test_world_interactables.gd` `_first_data_speaker()` reads the expected speaker from the data it plays. Pin `""` for the old props and `"Sign"` for the park sign to keep it strict (`test_walk_flow` already pins `"Sign"`).
- **When art-pass-1 PR 2 lands:** verify the in-game Credits panel carries the Frakassets attribution and a true changes statement for the five discovery sheets (unmodified), and that art's request R1 (ground under `object:discovery_*`) is done.

## Status after merge (2026-12-07)

- world-m2 merged in PR #10 (merge commit `180ca4a`, a merge commit like PRs #1 to #9; parents `c22f169` and `b41ab2a`). D-070 to
  D-072 are `active`. The merged tree is identical to the PR head `b41ab2a`, which ran **1393 passed, 0 failed** and a boot
  smoke with exit 0 and 0 `ERROR` lines. No code changed in the post-merge docs commit, so the suite was not repeated.
- The dialogue wording in `data/dialogue/walk.json` is **approved by the owner for this MVP** (2026-12-07). Final wording is the
  design team's later.
- **Still open, tracked:**
  - **R1** (art): the tile resolver should draw ground under `object:discovery_*` cells and keep id `object` and solidity.
    Until then the yellow graybox block shows under each animal. Check it again when art-pass-1 PR 2 lands.
  - **puppy-m2 end to end:** done. The seam (group `discovery`, `interaction_id = neighborhood.discovery.<id>`, E as the trigger, no
    `Events` signal) is covered by puppy-m2's integration test against the real nodes (PR #11, 2026-12-07).
  - **OQ-D17:** Emma's notice bubble can show over the arrival panel. Owner and npc lane decide whether it needs handling.
- **QA follow-ups** (non-blocking, both reviewers SHIP) are in "Follow-ups from QA round 1" above and in
  `docs/features/world-m2/qa.md`.
- **Next merger:** puppy-m2 merged first (PR #11, 2026-12-07). art-pass-1 PR 2 touches shared files (`CREDITS.md`, `docs/lanes/art.md`, `DECISIONS.md`,
  `DEV_STATUS.md`, `tests/world/test_world_interactables.gd`'s neighborhood rows). Whoever merges second keeps both sides and
  renumbers any colliding ids.
