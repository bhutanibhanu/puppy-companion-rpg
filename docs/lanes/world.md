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

### Waypoints (npc lane contract)

The 8 names agreed with npc-m1 (DECISIONS D-035). Each marker is one cell on its own legend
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

**Guarantees (tested in `tests/world/test_waypoints.gd`):** exactly these 8 `waypoint:` names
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
- **Pathing.** All 8 waypoints are in the one connected walkable component, so a BFS between any
  two of them succeeds on the static tiles. Dynamic occupants (the player, the puppy, other NPCs)
  can still block a step. Then pause and retry (spec 03 §6).
- **New waypoints.** Request them in `docs/lanes/npc.md` "Requests to other lanes".
- **Integration check.** npc-m1 was built in parallel against its own fixture map. After both
  lanes merge, the integrator checks npc-m1's `data/npcs/` waypoint names against the table
  above. A mismatch is a data rename, not a code change.

## Requests to other lanes

None outstanding.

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

Canonical text: `docs/lanes/puppy.md` (`git show feat/puppy-m2:docs/lanes/puppy.md`). Nothing is required of you in code.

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
- Decision rows: DECISIONS D-065 (planned, puppy-m2). This branch was cut before world-m2 merged, so it is proven with a fixture `Interactable`
  in the group `discovery`. Check one real discovery after both are on `main`.
