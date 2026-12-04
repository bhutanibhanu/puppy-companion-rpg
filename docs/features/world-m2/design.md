# world-m2: discoveries, park arrival and a readable route

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-4 · beats 2 (explore) and 3 (the approach to the park and Emma) · pending: none (PD-2 item 2 caps the discoveries at 3 if the schedule slips; PD-4 is not touched)

_Lane: world. Slug: `world-m2`. Branch `feat/world-m2`, worktree `/Users/ray/dev/puppy-companion-rpg-world-m2`.
Scoped 2026-12-03. Plan row: mvp-plan §7 #8 and §4 "Walk content". Read for this design: CLAUDE.md, the whole plan,
specs 06, 07, 08, 05 and 01 §2D/§3, `docs/workflow/lanes.md`, `docs/GAME_DESIGN.md`, `docs/lanes/world.md`, `art.md`,
`puppy.md`, `dialogue.md`, and puppy-m2's draft `design.md` §4.4 (its request to this lane)._

Everything below marked **[plan]** comes from mvp-plan §3–§4 and is reversible. You approve it by approving this file.
`/grill` was not run: your opener fixes the scope and the seams, and CLAUDE.md's milestone rules say to go straight to the
design checkpoint.

## Goal

Give the walk to the park its content. Five small discoveries along the route, each an Interactable with a short
dialogue and a visible puppy reaction. A park-arrival moment when the player reaches the gate. A route that reads as a
route: one sign that names the goal, landmarks along it, and an arrival marker at its end. Graybox props only.

## Starting point (checked in the repo today)

- `data/maps/neighborhood.json` (48×28): the player's path (5,6)–(5,8) → sidewalk row 9 → crosswalk (x 10–11, rows
  10–11) → sidewalk row 12 → the park's only entrance, a 2-wide gate at (10,13) and (11,13). The park is fenced on all
  sides, so **every way in crosses those two cells**. `waypoint:park_entrance` is (10,14).
- One Interactable in that scene: `Neighborhood/Sign`. Interactables are plain `Node`s placed by an `object:*` marker on
  a solid tile (world-m1).
- The dog already reacts to any E press near it (turn plus a temperament emote, `dog_controller.gd`
  `_on_interaction_requested`). `react(kind)` takes `curious`, `excited` or `uneasy`, is a visual overlay and changes no
  stat or base state.
- The art tile set (art-pass-1b) is pinned to the placeholder table's 29 tile ids (`test_art_tileset.gd`). So this lane
  adds **no tile id** and does not touch tile rendering.
- puppy-m2's draft (`design.md` §4.4) already asks for exactly one thing from this lane: discovery Interactables in a
  node **group `discovery`**. It reacts to E on a group member and applies the Confidence reward under its own flag.

## In scope

### 1. Five discoveries [plan: 4–6]

Each is a `Discovery` node (item 2) in `scenes/world/neighborhood.tscn`, on an `object:discovery_<id>` marker, on the
existing solid tile `object` (the project's bright "press E here" colour, so it reads in graybox). Cells are chosen on
grass beside the route and each has a walkable neighbour (checked by tests).

| id | Animal | Cell | Where | Reaction | Cut order (PD-2) |
|---|---|---|---|---|---|
| `hedgehog` | Hedgehog | (3,8) | front yard, 2 west of the path | `uneasy` (it curls up) | keep |
| `cat` | Orange cat | (12,8) | by the crosswalk, 3 from the neighbour's porch plants | `curious` | keep |
| `duckling` | Yellow duckling | (12,18) | pond's east edge, inside the park | `excited` | keep |
| `frog` | Frog | (7,19) | pond's west edge | `curious` | cut first |
| `bunny` | White bunny | (17,18) | beside the flower bed near the east path | `excited` | cut first |

Ids and cells are provisional until the tests pin them. Every discovery stays outside `area:encounter`, off every
`waypoint:`, spawn and door cell, and never blocks a waypoint (the existing `test_waypoints.gd` chokepoint test runs
against the new map). Removing the two "cut first" rows is a scene and data edit only.

### 2. The `Discovery` node [plan]

`scripts/world/discovery.gd`: `extends "res://scripts/core/interactable.gd"` (no `class_name`, nothing in
`scripts/core/` changes). It is still an Interactable, so `find_at`, `get_cells` and the dog's notice work unchanged.

- Exports: `discovery_id` (`hedgehog`), `reaction` (a `react` kind, or `""` for none). In the `.tscn`:
  `interaction_id = dialogue_id = "neighborhood.discovery.<id>"`, `marker`, and **`groups = ["discovery"]`** (puppy-m2's
  request, adopted as written).
- Injectable `state` (null = the `GameState` autoload) and `router` (null = the `SceneRouter` autoload), like the other
  lane nodes.
- `interact()` (override): ignore while busy; remember whether this is the first time
  (`walk.discovered.<discovery_id>` unset); `await super.interact()` (the dialogue plays through the usual seam, data or
  placeholder lines); then, **only if it was the first time and the flag is still unset**, set the flag and call
  `react(reaction)` on the player's puppy.
- Finding the puppy: a node in `router.get_persistent_actors()` that has `react` and is not in `npc_mode`. None found is
  not an error.
- **Once only.** The flag is written once, after the dialogue ends, and the reaction fires once. A repeat visit plays a
  short "already seen" line (a dialogue `variants` entry on the same flag), sets nothing and shows no emote. This world
  lane applies **no stat**: the Confidence reward is puppy-m2's, so a discovery cannot be farmed from here.

### 3. A readable route [plan]

The route is the one the map already has. This lane makes it legible, without a tile change:

- **A park sign** (`neighborhood.park_sign`, tile `sign`, marker `object:park_sign`, cell (9,8), read from (9,9)) at the
  corner where the sidewalk meets the crosswalk. It names the goal and the way ("the park: cross here, through the
  gate"). It is the player-facing echo of opening-flow's "let's visit the park" line (AC-4).
- The discoveries are landmarks spread along it (item 1): two before the road, three inside.
- The gate is the arrival marker (item 4).
- **Tests pin the route**: a walkable path exists from `spawn:from_house` to the gate, its length is bounded, each outside
  discovery sits within a small detour of it, and each inside one within a short walk of the gate.

Spec 05 §8.2 (a reviewer can read the exit, approach and walkable surface) is art's to judge once real tiles land.

### 4. Park arrival [plan]

- Map: the two gate cells get a new legend char with marker **`area:park_arrival`** (tile stays `path`; the marker
  contract allows multi-cell `area:`). Nothing about walkability changes.
- `scripts/world/park_arrival.gd` (a `Node` in the scene, injectable `state`, `ui`, `router`). On
  `Events.player_moved(cell)` with the cell in the marker, the flag `walk.arrived_park` unset and **no input lock held**,
  it sets the flag first, plays `neighborhood.park_arrival` through `UI.play_dialogue` (two short panels, a temperament
  line, placeholder lines as fallback), then `react("curious")` on the puppy. Once per game.
- The lock check keeps it out of the encounter: Emma's staging walk holds the lock `encounter`, so it never opens a
  dialogue mid-encounter. If the player first crosses the gate under a lock the moment is skipped and fires the next
  time they cross it.

### 5. Dialogue content (cross-lane, listed)

New file **`data/dialogue/walk.json`** in the dialogue lane's folder (the loader reads every `.json` there, so no code
changes): `neighborhood.discovery.<id>` ×5, `neighborhood.park_sign`, `neighborhood.park_arrival`.

- Each discovery: what the player sees, then one line per temperament (curious, cautious, playful, and a default) about
  what the puppy does, so AC-2 shows in the text even before puppy-m2's behaviour lands. A `variants` entry on
  `walk.discovered.<id>` gives the short repeat line. Style follows `house.json`: `{puppy}` and `{player}` tokens,
  `_provisional` notes, no numbers or ratings (02 §7).
- Wording is a **dev draft for your review** (spec 01 §8 reserves dialogue for the design team). It is listed in the PR
  and recorded as an assumption.
- My tests for it live in `tests/world/`, so no file of the dialogue lane is edited.

### 6. Seams, and what each costs

| Seam | Choice | Why / alternative |
|---|---|---|
| **Puppy reaction** | World calls the puppy lane's public `react(kind)` after the dialogue, on first discovery only. | The hook exists on `main` and works with no other lane merged. The dog's own notice at E (turn plus emote) is unchanged and stays puppy-lane code. |
| **puppy-m2 interface** | **Group `discovery`**, as puppy-m2 requests. No new `Events` signal. | A signal would be an additive core change (lanes.md §6) that puppy-m2 does not need: it already hears `Events.interaction_requested` and can read the group. Alternative: `Events.discovery_found(id)` if puppy-m2 later prefers it (small, additive, listed). |
| **Overlap with puppy-m2's sequence** | Their sequence runs at the E press, during the dialogue. My emote shows when the panel closes. No overlap in time. `reaction = ""` in the scene switches mine off, if play shows it is one emote too many once their behaviour merges. | Cheapest to decide in play. |
| **Flags** | World writes `walk.discovered.<id>` and `walk.arrived_park` (new namespace `walk.*`). puppy-m2 keeps its own `puppy.discovered.*` guard. | day-flow's reflection reads `walk.discovered.*` (lanes.md §11 S9). Separate flags mean neither lane can break the other's once-only rule. |
| **Dialogue data** | `data/dialogue/walk.json`, new file, loaded by the existing loader. | The dialogue lane owns the folder: this is the listed cross-lane change you asked for. |
| **Assets** | None imported. A request goes in `docs/lanes/art.md`: import the nine Frakassets animals (we use five) and draw them on `object:discovery_*` cells over a grass base. | Art owns `assets/` and `CREDITS.md`. Until then the `object` tile is the graybox prop. The art tile set maps `object` to a round table, so the request also asks art to hide it under the sprite. |

## Contract changes (to be listed in `docs/lanes/world.md` and the PR)

- **Test edit:** `tests/core/test_interactable.gd`, the per-scene Interactable table: the neighborhood grows from 1 to 7
  rows. Same kind of edit world-m1 made (integrator-owned test, listed).
- **No `scripts/core/`, `project.godot`, autoload or tile-id change.** No change to `world_map.gd`, `ascii_map.gd`,
  `door.gd`, or any npc, encounter, puppy, dialogue or art path. Any other test that pins the neighborhood's
  Interactable list is found during the build and listed with it.
- Merge conflicts to expect: `docs/lanes/art.md` (I append a requests section, art edits it a lot) and the shared sync
  docs. Whoever merges second resolves them, keeping both.

## Out of scope

Tile rendering or tile ids. Stat changes (puppy-m2). Mrs. Wilson (npc-m4). Emma, Cooper and the encounter. The goal line
and the door gate (opening-flow). World phases (day-flow). Real animal art (art). Audio. Any new route or map area.

## Decisions and assumptions to record (ids claimed high to avoid parallel collisions; the second merger renumbers)

- **D-070** discoveries are `Discovery` Interactables (a subclass by path), once-only flags after the dialogue, a
  post-dialogue `react` through the public hook, and the group `discovery` as the puppy-m2 seam.
- **D-071** the park-arrival marker is `area:park_arrival` on the gate cells, triggered by `Events.player_moved`, skipped
  under any input lock.
- **A-030** five discoveries at the cells above, graybox on the `object` tile. **A-031** the discovery and arrival wording
  is a dev draft for owner review. **A-032** reaction kinds per discovery are placeholders for the puppy lane's tuning.
- **OQ-G30** (development): keep the world-side payoff emote once puppy-m2's discovery behaviour merges, or drop it?

## Tests (scaled to the change, mvp-plan §9)

| Area | Tests |
|---|---|
| `Discovery` | first visit sets the flag after the dialogue and reacts once; a repeat sets and shows nothing; busy ignored; no puppy is fine; an NPC dog is never picked; empty `reaction` skips; the node stays in the `discovery` group; works on placeholder lines without a handler |
| `ParkArrival` | fires once on a gate cell; ignores other cells and any held lock; flag set before the dialogue; fallback lines; reaction once |
| Map and route | five (4–6) discoveries, each on its marker, solid `object`, with a walkable neighbour, outside `area:encounter`, off waypoints, spawns and doors, spaced apart; route length and detour bounds; no waypoint becomes a chokepoint or unreachable; the gate cells are exactly `area:park_arrival` |
| Content | every discovery has a dialogue; first, repeat and four temperament lines exist; placeholder text matches no stale id; no digits or rating words; the loader reports no errors for `walk.json` |
| Integration | each prop plays its data dialogue through a real `DialogueDirector` on a fresh UI and leaves no lock (extends `test_world_interactables.gd`); suite; boot smoke; a short movie-mode capture of a discovery and the arrival |

## Open decisions for you (recommendation first)

1. **Five discoveries, two cut first** (recommended), or fewer now. The plan range is 4–6.
2. **Graybox look:** the bright `object` tile for every discovery (recommended, readable and no new tile), or the pink
   `plants` tile, which hides them among the existing flower beds.
3. **Arrival moment:** a two-panel dialogue plus a puppy emote (recommended), or a non-blocking toast.
4. **My wording** for 7 new dialogues stands as a draft for your review in the PR.
5. **Relay to puppy-m2:** this design adopts its group `discovery` request unchanged. Its own design is not approved yet,
   so please tell me if it changes the seam before I build.

## Risks

- A solid `object` cell in the art tile set is a round table until art draws the animal over it (the request is
  recorded). Playtest feel in graybox is unaffected.
- Two discoveries near Emma's loop could crowd her staging walk. The existing waypoint tests and a movie-mode capture
  of the encounter area check it.
- puppy-m2's seam may change before it merges. The group is the whole interface, so the cost is one line in the scene.
