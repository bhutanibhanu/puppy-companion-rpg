# world-m2: discoveries, park arrival and a readable route

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-4 · beats 2 (explore) and 3 (the approach to the park and Emma) · pending: none (PD-2 item 2 caps the discoveries at 3 if the schedule slips; PD-4 is not touched)

_Lane: world. Slug: `world-m2`. Branch `feat/world-m2`, worktree `/Users/ray/dev/puppy-companion-rpg-world-m2`.
Scoped 2026-12-03. Plan row: mvp-plan §7 #8 and §4 "Walk content". Read for this design: CLAUDE.md, the whole plan,
specs 06, 07, 08, 05 and 01 §2D/§3, `docs/workflow/lanes.md`, `docs/GAME_DESIGN.md`, `docs/lanes/world.md`, `art.md`,
`puppy.md`, `dialogue.md`, and puppy-m2's draft `design.md` §4.4 (its request to this lane). `origin/main` was checked
at this boundary: no planning-doc change since c22f169._

Everything marked **[plan]** comes from mvp-plan §3–§4 and is reversible.

## Owner approval (2026-12-03, with amendments, all applied below)

Design approved. Five discoveries, frog and bunny first to cut. Bright `object` tiles are acceptable temporary
placeholders. The short park-arrival dialogue is approved. Dialogue wording stays a draft for review. Amendments:

1. **Discovery handoff.** Keep the agreed `discovery` group and `interaction_id` contract. No new `Events` signal.
   **puppy-m2 owns the whole puppy reaction and the Confidence reward.** World adds no `react(kind)` call and no second
   emote: the existing E-triggered puppy reaction is the single path. World owns `walk.discovered.<id>`, puppy owns
   `puppy.discovered.<interaction_id>`. A repeat visit may show a puppy reaction but never awards Confidence twice
   (puppy-m2's guard). The dialogue never claims the puppy approached or investigated.
2. **Park arrival** checks `EncounterDirector.is_active()` explicitly and, if blocked, **defers until safe while the
   player stays in the park**, with no need to leave and re-enter the gate.
3. **Art.** The running art worktree is not touched. The five markers and the visual requirements are published now. World
   may import the five used animals into `assets/discoveries/` and add their credits, as a bounded shared-path change
   coordinated with art. Tile ids and collision are preserved. Finished discoveries show animals on suitable ground with
   no table underneath.
4. **A real-map check** that the new props keep Emma's route and a usable encounter staging.

## Goal

Give the walk to the park its content. Five small discoveries along the route, each an Interactable with a short
dialogue and a once-only flag. A park-arrival moment. A route that reads as a route: a sign that names the goal,
landmarks along it and an arrival marker at its end. Graybox props now, with the five animals drawn on them.

## Starting point (checked in the repo today)

- `data/maps/neighborhood.json` (48×28): the player's path (5,6)–(5,8) → sidewalk row 9 → crosswalk (x 10–11, rows
  10–11) → sidewalk row 12 → the park's only entrance, a 2-wide gate at (10,13) and (11,13). The park is fenced on all
  sides, so every way in crosses those cells. `waypoint:park_entrance` is (10,14), just inside.
- One Interactable in that scene: `Neighborhood/Sign`. Interactables are plain `Node`s on an `object:*` marker on a solid
  tile (world-m1).
- The dog reacts to any E press near it (turn plus a temperament emote) today. puppy-m2's draft §4.4 replaces that, for
  members of the node group **`discovery`**, with its discovery behaviour and reward, guarded by its own flag.
- `EncounterDirector.is_active()` is true **from the start of the conversation until teardown** (`encounter_director.gd`
  and `encounter_controller.gd` headers). It is not true merely because Emma is available, so it is the right test.
- The art tile set (art-pass-1b) is pinned to the placeholder table's 29 tile ids, so this lane adds no tile id and does
  not touch tile rendering.
- The five animals exist in the art package, with checksums, as 192×256 sheets of 16 px frames: `Idle_South` is row y=64
  (8 frames), idle in four directions, plus walk, happy and sleep.

## In scope

### 1. Five discoveries and a park sign [plan: 4–6]

Each discovery is a `Discovery` node (item 2) in `scenes/world/neighborhood.tscn`, on an `object:discovery_<id>` marker,
on the existing solid tile `object`. Cells sit on grass beside the route and have a walkable neighbour.

| id | Animal (art package) | Cell | Where | Cut order (PD-2) |
|---|---|---|---|---|
| `hedgehog` | hedgehog-brown | (3,8) | front yard, 2 west of the path | keep |
| `cat` | cat-orange | (11,8) | north end of the crosswalk | keep |
| `duckling` | duckling-yellow | (12,18) | pond's east edge, inside the park | keep |
| `frog` | frog-green | (7,19) | pond's west edge | cut first |
| `bunny` | bunny-white | (17,18) | beside the flower bed near the east path | cut first |

Marker names are fixed. Cells are pinned by tests. The cat started at (12,8) and moved to (11,8) after the real-map
probe (item 6) found that (12,8) shifted one encounter stage cell. A sixth solid, the **park sign**, is
`neighborhood.park_sign` on tile `sign`, marker `object:park_sign`, cell (9,8), read from (9,9) at the corner where the
sidewalk meets the crosswalk.

### 2. The `Discovery` node [plan]

`scripts/world/discovery.gd`: `extends "res://scripts/core/interactable.gd"` (no `class_name`, nothing in
`scripts/core/` changes). Still an Interactable, so `find_at`, `get_cells` and the dog's notice work unchanged.

- Export `discovery_id` (`hedgehog`). In the `.tscn`: `interaction_id = dialogue_id = "neighborhood.discovery.<id>"`,
  `marker`, and **`groups = ["discovery"]`** (puppy-m2's request, as written). Injectable `state` (null = the
  `GameState` autoload).
- `interact()` override: ignore while busy; note whether `walk.discovered.<discovery_id>` is unset;
  `await super.interact()` (the dialogue plays through the usual seam, data or placeholder lines); then, only if it was
  the first time and the flag is still unset, set the flag. **That is all the behaviour.** No puppy lookup, no `react`, no
  stat, no signal.
- The flag is written once, after the dialogue ends. A repeat visit plays a short "already seen" line (a dialogue
  `variants` entry on the same flag) and sets nothing.
- **The puppy side is puppy-m2's, in full:** notice, discovery behaviour, `react`, the Confidence reward and its
  `puppy.discovered.<interaction_id>` guard. The `interaction_id` string above is the contract it keys on.
- **The sprite.** Each node adds a `Sprite2D` pair (shadow, body) as a child of the world's `Actors` node (y-sorted, so a
  player standing south of it draws in front), placed at the cell's centre, showing the animal's `Idle_South` frames from
  its imported sheet on a simple frame timer (item 7). The sprite never touches the grid, the cell stays the solid
  `object` tile, and it is freed with the world.

### 3. A readable route [plan]

The route is the one the map already has. This lane makes it legible without a tile change:

- the park sign (item 1), which names the goal and the way and echoes opening-flow's "let's visit the park" (AC-4);
- the discoveries as landmarks, two before the road and three inside the park;
- the arrival marker (item 4) at the gate;
- tests that pin it: a walkable path from `spawn:from_house` to the gate of bounded length, each outside discovery within
  a small detour of it, each inside one within a short walk of the gate.

### 4. Park arrival [plan]

- **Map:** the two gate cells get a new legend char with marker **`area:park_arrival`** (tile stays `path`). Nothing about
  walkability changes.
- **Park region, from data:** the interior is a flood fill from `waypoint:park_entrance` that treats the two gate cells
  as walls. The fence makes it the whole park and nothing outside (a test pins that it holds the bench and the loop
  corners and excludes `spawn:from_house`, the sidewalks and `area:encounter`).
- `scripts/world/park_arrival.gd` (a `Node` in the scene, injectable `state`, `ui` and `encounter_director`, a manual
  `tick(dt)` for tests):
  1. On `Events.player_moved(cell)` with the cell in the marker and `walk.arrived_park` unset, it becomes **pending**.
  2. While pending it checks every 0.25 s, and also on each later `player_moved`. If the player is no longer in the park
     (gate or interior), it cancels, and re-entry starts it again.
  3. It plays when **all** of these are false: `GameState.is_input_locked()` (covers dialogue, choice, scene change and the
     encounter's own lock), `UI.is_dialogue_open()`, and `EncounterDirector.is_active()` (found through the injected
     node, else the running main scene's `get_encounter_director()`; none found means not active).
  4. It plays by setting `walk.arrived_park` first (so it can only happen once), then `UI.play_dialogue
     ("neighborhood.park_arrival")`: two short panels of neutral narration, placeholder lines as fallback. No `react`, no
     puppy claim, no stat.
- So a player who walks in while Emma's encounter is running gets the moment once the encounter ends, provided they are
  still in the park. A player who walks in normally gets it at the gate.

### 5. Dialogue content (cross-lane, listed)

New file **`data/dialogue/walk.json`** in the dialogue lane's folder (the loader reads every `.json` there, so no code
change): `neighborhood.discovery.<id>` ×5, `neighborhood.park_sign`, `neighborhood.park_arrival`.

- Each discovery is **animal-focused**: what the player sees and hears, in two short panels, plus a one-line repeat
  variant on `walk.discovered.<id>`. It says nothing about what the puppy did, felt or went to do, because that depends
  on puppy-m2's stats and temperament. `{player}` and `{puppy}` tokens are allowed where they name, not describe.
- Wording is a **dev draft for your review** (spec 01 §8). It is listed in the PR and recorded as an assumption. No
  numbers, ratings or safety labels (02 §7).
- My tests for it live in `tests/world/`, so no file of the dialogue lane is edited.

### 6. Real-map check of Emma's route and encounter staging

Tests in `tests/world/` run on the real `neighborhood.tscn` and the real `data/npcs/emma.json`, against a baseline grid
built from the same map **with the prop cells made walkable again**:

- every leg of Emma's route (`GridPath.find_path`, reserved cells avoided, the loop closed) exists and has the same length
  with the props;
- for every stop on her route, and every walkable cell beside it where the player could stand to press E, `Stage.find`
  (with the real `tuning.json`) still returns a stage wherever the baseline did, and its walk stays within `walk_max`.

I ran this as a throwaway probe against the five cells and the park sign: **0 route legs changed, 18 staging cases, 0
lost, 0 moved** (with the cat at (11,8)). Both call only the npc lane's and encounter lane's public pure functions. No
file of theirs changes. Any later change of a cell re-runs the check.

### 7. Art coordination (published now, bounded shared path)

Published in `docs/lanes/art.md` ("Requests from world-m2") and `docs/lanes/world.md`, in this branch, at the time of
this design update. Nothing in the running art worktree is touched.

- **Markers (names fixed, cells pinned by tests):** `object:discovery_hedgehog` (3,8), `object:discovery_cat` (11,8),
  `object:discovery_duckling` (12,18), `object:discovery_frog` (7,19), `object:discovery_bunny` (17,18), and
  `object:park_sign` (9,8). All stay the logical tile `object` (the sign stays `sign`): **ids and collision unchanged**.
- **Visual requirement for art's tile resolver (R1):** a cell carrying an `object:discovery_*` marker must draw the ground
  of its surroundings (grass at all five cells today, from the neighbours as if it were `grass`) and **not** the generic
  `object` piece, which art-pass-1b draws as a round table. Logical id and solidity stay `object` and solid. This is art's
  code (`assets/tiles/`), so world asks and does not edit it.
- **Animals (world imports, art credits):** the five `*_outline_lit.png` and `*_shadow.png` sheets and their `.json`, copied
  byte for byte from `~/dev/puppy-companion-art-work/package/source/frakassets/critters/` into `assets/discoveries/`, each
  checked against the package's `checksums.sha256`. Imported with the one scripted `--import`, `.import` files committed.
  `CREDITS.md` gets one row per file (CC BY 4.0, "Frakassets", source, licence link, "unmodified"). The in-game credits
  panel already carries the Frakassets credit. The credits cross-check test (art-pass-1b T6) then finds every file listed.
- **Finished look:** the animal on suitable ground with its shadow, no table. In this PR's graybox the bright yellow `object`
  block shows under the sprite, which you accepted as temporary. The finished look needs R1. If art-pass-1b merges first
  and R1 is missing, I stop and ask (a cross-lane seam, CLAUDE.md). If world-m2 merges first, the PR and DEV_STATUS list R1
  as the one open item.
- Conflicts to expect: `docs/lanes/art.md` and `CREDITS.md` (both lanes append). Whoever merges second keeps both.

## Seams, and what each costs

| Seam | Choice | Why |
|---|---|---|
| Puppy reaction and Confidence | **All puppy-m2's**, triggered by E on a member of the group `discovery`. World calls nothing on the puppy. | Your decision: one reaction path, no second emote, no double reward. |
| Interface to puppy-m2 | The group `discovery` and the id `neighborhood.discovery.<id>`. No `Events` signal, no core change. | puppy-m2's own request, adopted. |
| Flags | World: `walk.discovered.<id>` and `walk.arrived_park`. Puppy: `puppy.discovered.<interaction_id>`. | day-flow's reflection reads `walk.discovered.*` (lanes.md §11 S9). Separate flags mean neither lane can break the other's once-only rule. |
| Dialogue data | `data/dialogue/walk.json`, a new file in the dialogue lane's folder, loaded by the existing loader. | The listed cross-lane change you asked for. |
| Encounter | World reads `EncounterDirector.is_active()` and calls the pure `Stage.find` and `GridPath` in tests. It edits nothing in `scripts/npc/` or `scripts/encounter/`. | Required by the "never edit the Emma and encounter code paths" rule. |
| Assets | `assets/discoveries/` plus `CREDITS.md` rows. R1 is a request to art. | Art owns `assets/`: this is the bounded change you allowed. |

## Contract changes (to be listed in `docs/lanes/world.md` and the PR)

- **Test edit:** `tests/core/test_interactable.gd`, the per-scene Interactable table: the neighborhood grows from 1 to 8
  rows (sign, park sign, five discoveries, in tree order). The same kind of edit world-m1 made (integrator-owned, listed).
- **Shared-path addition:** `assets/discoveries/*` (new folder, art's tree) and rows in `CREDITS.md`.
- **No `scripts/core/`, `project.godot`, autoload, tile-id, `world_map.gd`, npc, encounter, puppy or art-code change.**
  Any other test that pins the neighborhood's Interactable list is found in the build and listed with it.

## Out of scope

Tile rendering or tile ids. Any puppy behaviour or stat (puppy-m2). Mrs. Wilson (npc-m4). Emma, Cooper and the encounter.
The goal line and the door gate (opening-flow). World phases (day-flow). Resolving art's tile ground (R1). Audio. Any new
route or map area. The other four animals.

## Decisions and assumptions to record (ids claimed high to avoid parallel collisions; the second merger renumbers)

- **D-070** discoveries are `Discovery` Interactables (a subclass by path) in the group `discovery`, with a once-only flag
  written after the dialogue and no puppy call. The puppy lane owns the reaction and the reward.
- **D-071** the park-arrival marker is `area:park_arrival` on the gate cells. The moment is deferred while any input lock,
  an open dialogue or an active encounter holds, while the player stays in the park (a region flood-filled from the
  entrance).
- **D-072** the five animal sheets are imported unmodified into `assets/discoveries/` and drawn by `Discovery` sprites in
  the world's `Actors`. The `object` tile under them is graybox until art's resolver draws the ground (R1).
- **A-030** five discoveries at the cells above. **A-031** the discovery, sign and arrival wording is a dev draft for
  owner review.

## Tests (scaled to the change, mvp-plan §9)

| Area | Tests |
|---|---|
| `Discovery` | first visit sets the flag after the dialogue and not before; a repeat sets nothing; busy ignored; works on placeholder lines without a handler; in the group `discovery` with the contract id; **calls nothing on any puppy**; sprite on the cell's centre under `Actors`, freed with the world, no grid effect |
| `ParkArrival` | plays once; pending while a lock, an open dialogue or an active encounter holds, then plays once it clears with the player still in the park; cancels when the player leaves the park; flag set before the dialogue; fallback lines; no `react`, no stat |
| Map and route | five discoveries on their markers, solid `object`, a walkable neighbour, outside `area:encounter`, off waypoints, spawns and doors, spaced apart; the sign; route length and detour bounds; gate cells exactly `area:park_arrival`; park region as above |
| **Real map** | Emma's legs unchanged and staging kept (item 6) |
| Content | every discovery has a dialogue with first and repeat nodes; no mention of the puppy acting; no digits or rating words; the loader reports no errors for `walk.json` |
| Assets | five sheets present with a frame-grid size of 192×256, checksums equal the package's, `CREDITS.md` has a row per file, the import loads each as a texture, the idle row constants match the copied `.json` |
| Integration | each prop plays its data dialogue through a real `DialogueDirector` on a fresh UI and leaves no lock (extends `test_world_interactables.gd`); suite; boot smoke; a short movie-mode capture of a discovery, the arrival and the encounter area |

## Risks

- Until art's R1 lands, the finished "no table" look is not met. It is recorded as an open item, and the lane stops and
  asks if the dependency blocks the merge order.
- puppy-m2's seam may change before it merges. The group and the id are the whole interface, so the cost is one line in
  the scene or a string.
- The arrival check polls four times a second only while pending, so it costs nothing the rest of the time.
- A 16 px sprite at the cell's centre, shadow layer beneath, is assumed to read at 3×. The movie-mode capture checks it.
