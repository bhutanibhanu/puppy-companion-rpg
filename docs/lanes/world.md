# Lane notes: world

_Lane: world. Milestone: world-m1 (branch `feat/world-m1`, in progress). Running notes for the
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
