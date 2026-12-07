# Progress: world-m2

_Plan generated 2026-12-03 from design.md (owner-approved with amendments) · 13 tasks · supervised build, milestone mode (CLAUDE.md: commit each verified task, no per-task approval)_

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-4 · beats 2 and 3 · pending: none

## Task list
- [x] T1 (c57fe07) — Map: the six prop markers and the park-arrival area
- [x] T2 (90ee043) — Park region helper (pure)
- [x] T3 (44213d4) — Real-map check: Emma's route, encounter staging, the route to the park
- [x] T4 (d84c218) — Dialogue content: `data/dialogue/walk.json`
- [x] T5 (ea36646) — `Discovery` node: once-only flag, no puppy call
- [x] T6 (82a1ea0) — Import the five animal sheets and credit them
- [x] T7 (567d3c8) — `Discovery` sprite: the animal and its shadow on the cell
- [x] T8 (0a097e9) — `ParkArrival` node: pending, deferred, once
- [x] T9 (36f74aa) — Wire the neighborhood scene and fix the test pins
- [x] T10 (7695b39) — Integration tests through the real dialogue director
- [x] T11 (cf41619) — Boot smoke and movie-mode capture
- [x] T12 (6bc8344) — Docs sync
- [x] T13 — Pre-QA hygiene

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

**Order and parallelism.** T1, T4, T5 and T6 depend on nothing. T2 needs T1. T3 needs T1. T7 needs T5 and T6. T8 needs T2.
T9 needs T1, T4, T5, T7 and T8. T10 and T11 need T9. T12 needs everything built. T13 is last.

**Ground rules for every task.** Edit only the world lane's paths plus the listed shared edits in design §Contract changes
(`data/dialogue/walk.json`, `tests/core/test_interactable.gd`, `assets/discoveries/`, `CREDITS.md`). Never touch
`scripts/core/`, `scripts/npc/`, `scripts/encounter/`, `scripts/puppy/`, `assets/tiles/`, `world_map.gd`, `project.godot`. No
`class_name`, no new tile id. A new script gets its `.uid` committed (the `--import` step writes it; a plain test run does
not). Run the suite before every commit (and the boot smoke when a scene changes). Every `await` in a test has a budget.
Tests inject fresh `UI`, `SceneRouter` and `game_state.gd` instances and restore `GameState`.

## Tasks

### T1 — Map: the six prop markers and the park-arrival area
- **Goal:** the neighborhood map carries the five discovery cells, the park sign cell and the two gate cells as markers, with no tile id added.
- **Depends on:** none
- **Files (expected):** `data/maps/neighborhood.json` (legend chars, rows, `_note`), `tests/world/test_walk_map.gd` (+ `.uid`)
- **Acceptance:**
  - WHEN the map loads through `AsciiMap`, there SHALL be no errors and the size SHALL stay 48×28.
  - `object:discovery_hedgehog` = (3,8), `_cat` = (11,8), `_duckling` = (12,18), `_frog` = (7,19), `_bunny` = (17,18), `object:park_sign` = (9,8), each exactly one cell.
  - The five discovery cells SHALL have tile `object` and the park sign cell tile `sign`, all solid. Every legend tile id SHALL still be one of the placeholder table's 29 ids.
  - `area:park_arrival` SHALL be exactly (10,13) and (11,13), tile `path`, walkable.
  - Every prop cell SHALL have at least one walkable 4-neighbour reachable from `spawn:from_house`, lie outside `area:encounter`, be off every `waypoint:`, spawn and door cell and not 4-adjacent to a door or spawn, and be at least 2 (Manhattan) from every other prop cell and the existing sign (7,7).
  - Every `waypoint:` cell SHALL stay reachable and not a chokepoint (the existing `test_waypoints.gd` passes **unchanged**).
  - The map `_note` SHALL name the new markers.
- **Tests:** `test_walk_map.gd` asserts each bullet above on the real map. Run the whole suite: any other test that pins the neighborhood is read, and a needed edit is made and listed in `docs/lanes/world.md` (T12).
- **Status:** done (2026-12-06). Legend chars `h a u f b` (the five discoveries, tile `object`), `<` (park sign, tile `sign`), `g` (gate, tile `path`, `area:park_arrival`). 8 row cells changed. 9 tests in `tests/world/test_walk_map.gd`. Suite 1301 passed, 0 failed. No other test needed an edit.

### T2 — Park region helper (pure)
- **Goal:** a pure function that returns the park's interior cells from data, so "the player is still in the park" needs no hard-coded geometry.
- **Depends on:** T1
- **Files (expected):** `scripts/world/park_region.gd` (+ `.uid`), `tests/world/test_park_region.gd` (+ `.uid`)
- **Acceptance:**
  - `ParkRegion.interior(grid, start, gate_cells)` SHALL return the walkable cells reachable from `start` by 4-direction steps when `gate_cells` are treated as walls, sorted row-major, with no node, autoload or RNG.
  - WHEN `start` is solid, out of bounds or in `gate_cells`, it SHALL return an empty array and not crash.
  - On the real neighborhood map with `start` = `waypoint:park_entrance` and the two `area:park_arrival` cells as gates, the result SHALL contain `waypoint:park_bench` and all four `path_loop_*` cells and SHALL NOT contain `spawn:from_house`, `waypoint:sidewalk_park`, any `area:encounter` cell or either gate cell.
  - `ParkRegion.contains(interior, gate_cells, cell)` SHALL be true for the interior and the gate cells and false elsewhere.
- **Tests:** a small hand-built grid (a walled room with a 1-wide and a 2-wide gate, a closed room, a start on a wall) and the real-map case above.
- **Status:** done (2026-12-06). `ParkRegion.interior` (flood fill in `neighbors4` order, gates as walls, start included, sorted row-major) and `contains`. 12 tests in `tests/world/test_park_region.gd`. Suite 1313 passed, 0 failed.

### T3 — Real-map check: Emma's route, encounter staging, the route to the park
- **Goal:** prove on the real map that the new props change neither Emma's route nor the encounter staging, and that the route to the park is short and readable.
- **Depends on:** T1
- **Files (expected):** `tests/world/test_walk_route.gd` (+ `.uid`). Reads, never edits, `scripts/npc/grid_path.gd`, `scripts/encounter/stage.gd`, `data/npcs/emma.json` and `data/encounters/emma_cooper/tuning.json`.
- **Acceptance:**
  - The test SHALL build a baseline `WorldGrid` from the real neighborhood with the six prop cells made walkable again, and compare it with the real grid.
  - For each leg of Emma's route in `data/npcs/emma.json` (closing the loop, reserved cells avoided), `GridPath.find_path` SHALL return a non-empty path of the same length on both grids.
  - For every stop on her route and every walkable cell beside it where the player could stand to press E (the player's puppy and Cooper placed on free neighbours as the throwaway probe did), WHEN the baseline `Stage.find` returns a stage, the real grid's SHALL also return one whose walk is at most the tuning's `walk_max`. The test SHALL assert it checked at least 10 such cases, so it cannot pass empty.
  - A shortest path SHALL exist from `spawn:from_house` to a gate cell and be at most 16 steps. Each outside discovery SHALL cost a detour of at most 4 steps over that route (spawn → its reach cell → gate), and each inside discovery SHALL lie within 14 steps of the gate.
  - A failure message SHALL name the leg, stop and player cell that broke.
- **Tests:** the test file itself. The bounds are set to the measured values plus a margin of 2 and the margin is recorded in the test header.
- **Status:** done (2026-12-06). 4 tests in `tests/world/test_walk_route.gd`. Measured on the real map: Emma's 5 route legs identical in length with and without the props; 18 staging cases, 0 lost, 0 moved (at least 10 asserted); spawn to gate 12 steps (bound 14); detours hedgehog 2, cat 0; inside distances duckling 5, frog 8, bunny 10 (each bound measured + 2, recorded in the test header). Suite 1317 passed, 0 failed.

### T4 — Dialogue content: `data/dialogue/walk.json`
- **Goal:** the seven new dialogues, as a dev draft for the owner's review.
- **Depends on:** none
- **Files (expected):** `data/dialogue/walk.json` (new file in the dialogue lane's folder, a listed cross-lane change), `tests/world/test_walk_content.gd` (+ `.uid`)
- **Acceptance:**
  - The file SHALL define `neighborhood.discovery.hedgehog`, `.cat`, `.duckling`, `.frog`, `.bunny`, `neighborhood.park_sign` and `neighborhood.park_arrival`, with `_provisional` and a note that the wording is a draft for the design team.
  - Each discovery SHALL have a `variants` entry `{"if": {"flag": "walk.discovered.<id>"}, "start": <repeat node>}` and a first-visit start of two short panels about the animal.
  - No discovery text SHALL describe what the puppy did, felt or went to do (no puppy verb, no temperament or condition node). `{puppy}` and `{player}` MAY appear only to name them.
  - No dialogue SHALL contain a digit, a rating or a safety word (02 §7). The arrival SHALL be two panels of neutral narration, true whether or not the player has met Emma.
  - WHEN `DialogueDB.load_default` reads the folder, `get_errors()` SHALL be empty for `walk.json` and every id SHALL be present. No existing dialogue id changes.
- **Tests:** `test_walk_content.gd` loads the real folder, checks each bullet, runs the first-visit and repeat variants through a `DialogueRunner` on a fresh `game_state.gd` (flag unset, then set), and a keyword scan for puppy-action verbs on the five discovery nodes.
- **Status:** done (2026-12-06). `data/dialogue/walk.json`: five animal-only discoveries (two-panel first visit, one-line repeat on `walk.discovered.<id>`), the park sign, the two-panel neutral arrival. 12 tests in `tests/world/test_walk_content.gd`. Wording is a dev draft for owner review (A-031). Suite 1329 passed, 0 failed.

### T5 — `Discovery` node: once-only flag, no puppy call
- **Goal:** the discovery Interactable that plays its dialogue and records the first discovery, and does nothing to the puppy.
- **Depends on:** none
- **Files (expected):** `scripts/world/discovery.gd` (+ `.uid`), `tests/world/test_discovery.gd` (+ `.uid`)
- **Acceptance:**
  - The script SHALL `extends "res://scripts/core/interactable.gd"` (no `class_name`). It exports `discovery_id` and a `state` injection (null = the `GameState` autoload), and exposes `flag_name()` = `"walk.discovered." + discovery_id` and `is_discovered()`.
  - WHEN `interact()` runs on the first visit, the flag SHALL be unset while the dialogue plays and SHALL be `true` only after `play_dialogue` returns.
  - WHEN `interact()` runs again, it SHALL play the dialogue and set nothing (the flag value and the flags dictionary otherwise unchanged).
  - WHILE the node is busy, a second `interact()` SHALL be ignored.
  - WHEN no dialogue handler is registered, the placeholder `lines` SHALL play and the flag SHALL still be set once.
  - A `discovery_id` that is empty SHALL set no flag and report an error once (no crash).
  - The node SHALL call nothing on any puppy: no `react`, no stat, no signal, no router or persistent-actor lookup (a test with a puppy double that fails on any call, and a source scan for `react` and `get_persistent_actors`).
  - It SHALL stay an Interactable: `get_cells()`, `has_cell` and `find_at` behave as for the base class.
- **Tests:** a fake UI object with a coroutine `play_dialogue` that records the flag value at the moment it runs, a fresh `game_state.gd`, and a puppy double. `GameState` autoload untouched and restored.
- **Status:** done (2026-12-06). `scripts/world/discovery.gd` extends the Interactable by path: `discovery_id`, injectable `state`, `flag_name()`, `is_discovered()`, a tiny `get_errors()` (added so the empty-id case is testable), and the `interact()` override that sets `walk.discovered.<id>` only after the dialogue returns. No puppy call (source scan). 12 tests in `tests/world/test_discovery.gd`. Suite 1341 passed, 0 failed. The header cites D-070, which T12 writes.

### T6 — Import the five animal sheets and credit them
- **Goal:** the five used animals are in the repo, byte-identical to the verified package, imported and credited.
- **Depends on:** none
- **Files (expected):** `assets/discoveries/<animal>_16px_scroller_outline_lit.png`, `_shadow.png`, `.json` for hedgehog-brown, cat-orange, duckling-yellow, frog-green and bunny-white (15 files, each PNG with its `.import`), `CREDITS.md` (15 rows), `tests/world/test_discovery_assets.gd` (+ `.uid`)
- **Acceptance:**
  - Each of the 15 files SHALL equal the package file of the same name in `~/dev/puppy-companion-art-work/package/source/frakassets/critters/` (sha256 compared against the package's `checksums.sha256` before copying, and pinned in the test).
  - WHEN `--import` runs, it SHALL exit 0 and each PNG SHALL load as a `Texture2D` of 192×256.
  - Each file under `assets/discoveries/` SHALL have a `CREDITS.md` row: author "Frakassets", source `https://frakassets.itch.io/free-pets-pack`, CC BY 4.0 with the licence link, version "Free Pets Pack", "unmodified", the file path, "credited in game: the Credits panel's Frakassets entry".
  - The copied `.json` SHALL show `Idle_South` as 8 frames of 16×16 starting at y=64.
  - No other animal and no other file SHALL be copied. The `.import` files are committed and a fresh import leaves the tree clean.
- **Tests:** `test_discovery_assets.gd` (sha256 pins, texture sizes, JSON idle-row facts, one `CREDITS.md` row per file). Fresh `--import` from a clean state.
- **Status:** done (2026-12-06). 15 files (5 animals × outline_lit PNG, shadow PNG, JSON) copied byte for byte into `assets/discoveries/`, all 15 sha256 matched the package's `checksums.sha256` before and after copying and again at review. Godot wrote `.import` for the 10 PNGs only (none for the JSONs); a repeat import leaves the tree unchanged. `CREDITS.md`: new section with 15 rows. 6 tests in `tests/world/test_discovery_assets.gd` (hashes pinned, 192×256 textures, `Idle_South` 8 frames from y=64, credits row per file, no stray files). Suite 1347 passed, 0 failed.

### T7 — `Discovery` sprite: the animal and its shadow on the cell
- **Goal:** a discovery shows its animal, with a shadow, standing on its cell, drawn by the world and never touching the grid.
- **Depends on:** T5, T6
- **Files (expected):** `scripts/world/discovery.gd`, `tests/world/test_discovery_sprite.gd` (+ `.uid`), `tests/fixtures/maps/discovery_world.json` (a tiny map with one `object:discovery_test` marker)
- **Acceptance:**
  - The node SHALL export `sheet_name` (for example `hedgehog-brown`) and, WHEN it enters a world whose marker has a cell, add a `Sprite2D` shadow and a `Sprite2D` body as children of the world's `Actors` node, at the cell's centre (`WorldGrid.cell_to_world`), on whole pixels, with the shadow drawn first and `Actors`' y-sort left on.
  - The body SHALL show `Idle_South`: frames at x = 0, 16, … 112 on the sheet row y = 64, advancing every 83 ms from a manual `tick(dt)` (an `auto_tick` export, default true, mirrors the dog) and wrapping.
  - WHEN the node or its world is freed, both sprites SHALL be freed. WHEN the world is detached and re-added (a router rollback), they SHALL survive with it.
  - The sprites SHALL NOT occupy, release or alter the grid, and the cell SHALL stay solid (`grid.is_solid`).
  - WHEN the sheet cannot be loaded, the node SHALL log one error naming the file and the discovery, show no sprite and still interact normally (never crash, never half-apply).
  - No sprite SHALL set a `texture_filter` (the project default stays nearest).
- **Tests:** a fixture world built in code from the fixture map and `world_map.gd`; frame stepping with manual ticks; free and re-add; grid occupancy and solidity before and after; a missing-sheet case.
- **Status:** done (2026-12-06). `discovery.gd` adds `sheet_name`, `auto_tick`, `tick(dt)` and a shadow plus body `Sprite2D` pair under the world's `Actors` (cell centre, whole pixels, `Idle_South` row y=64, 8 frames at 83 ms). Child-before-parent `_ready` order handled by one deferred build with a duplicate guard. Sprites survive a detach and re-add, are freed with the node or world, never touch the grid, and a missing sheet gives one error and no half-built pair. 17 tests in `tests/world/test_discovery_sprite.gd` plus a fixture map. Suite 1364 passed, 0 failed.

### T8 — `ParkArrival` node: pending, deferred, once
- **Goal:** the arrival moment plays once, at a safe time, while the player is in the park.
- **Depends on:** T2
- **Files (expected):** `scripts/world/park_arrival.gd` (+ `.uid`), `tests/world/test_park_arrival.gd` (+ `.uid`)
- **Acceptance:**
  - The node SHALL export `marker` (default `area:park_arrival`), `dialogue_id` (default `neighborhood.park_arrival`) and placeholder `lines`, with injectable `state`, `ui` and `encounter_director`, an `auto_tick` export and a manual `tick(dt)`.
  - WHEN `Events.player_moved(cell)` reports a marker cell and `walk.arrived_park` is unset, the node SHALL become pending.
  - WHILE pending, the node SHALL re-check every 0.25 s and on each `player_moved`. IF the player's cell is outside the park (gate or `ParkRegion` interior), it SHALL cancel without setting the flag.
  - The node SHALL play only when all of these are false: `GameState.is_input_locked()` (the autoload, as the dialogue and the encounter lock use it), `ui.is_dialogue_open()`, and the encounter director's `is_active()`. The director SHALL come from the injection, else the running main scene's `get_encounter_director()`, else none (not active).
  - WHEN it plays, it SHALL set `walk.arrived_park` **before** calling `play_dialogue`, so the moment can happen at most once, even if the dialogue is interrupted. It SHALL call nothing on any puppy and change no stat.
  - WHEN blocked at the gate and the block clears while the player is still in the park, it SHALL play without a re-entry.
  - WHEN the flag is already set, the node SHALL never become pending.
  - WHEN no handler is registered, the placeholder lines SHALL play.
- **Tests:** a fake UI, a fake director with a settable `is_active()`, a fresh `game_state.gd` for flags and the autoload's lock reasons pushed and popped; cases: plays at the gate; blocked by each of the three conditions then plays after the clear with the player in the park; cancelled when the player leaves; once only; no pending after the flag; fallback lines; a puppy double that fails on any call.
- **Status:** done (2026-12-06). `scripts/world/park_arrival.gd`: pending on a gate step, re-checked every 0.25 s and on each `player_moved`, cancelled when the player leaves the park (`ParkRegion`), plays only when the autoload input lock, an open dialogue and an active encounter director are all clear (director injected, else the running main scene's `get_encounter_director()`, else none), sets `walk.arrived_park` before the dialogue, never touches a puppy. Processing is off unless pending. 17 tests in `tests/world/test_park_arrival.gd`. Suite 1381 passed, 0 failed. Note for T9: the test rig removes the scene's own ParkArrival before adding its own, so the scene's node would otherwise hear the same emits and write to the real `GameState`.

### T9 — Wire the neighborhood scene and fix the test pins
- **Goal:** the real scene carries the park sign, the five discoveries and the arrival node, and every test that pinned the old list is updated.
- **Depends on:** T1, T4, T5, T7, T8
- **Files (expected):** `scenes/world/neighborhood.tscn`, `tests/core/test_interactable.gd` (the per-scene table, an integrator-owned test, a listed contract change), any other test the suite shows pinning the neighborhood's Interactables, `tests/world/test_world_interactables.gd`
- **Acceptance:**
  - The scene SHALL hold, in this tree order after `Sign`: `ParkSign` (a core `Interactable`, `interaction_id = dialogue_id = "neighborhood.park_sign"`, marker `object:park_sign`), `DiscoveryHedgehog`, `DiscoveryCat`, `DiscoveryDuckling`, `DiscoveryFrog`, `DiscoveryBunny` (each `discovery.gd`, `interaction_id = dialogue_id = "neighborhood.discovery.<id>"`, marker `object:discovery_<id>`, `discovery_id`, `sheet_name`, `groups = ["discovery"]`), then `ParkArrival`.
  - Only the five discovery nodes SHALL be in the group `discovery`. `Sign` and `ParkSign` SHALL NOT.
  - The per-scene table in `tests/core/test_interactable.gd` SHALL list the neighborhood's 7 Interactables in that order (the sign, the park sign, five discoveries; `ParkArrival` is a plain Node), each on its marker with `dialogue_id == interaction_id`.
  - The full suite SHALL pass. Each additional test edit SHALL be minimal, keep every existing check and be listed (file and exact change) for `docs/lanes/world.md`.
  - No node SHALL be added to the house scene or to any other lane's scene.
- **Tests:** `test_world_interactables.gd` extends its neighborhood list to 7 rows (cells, markers, ids). Suite.
- **Status:** done (2026-12-06). `neighborhood.tscn` now holds, after `Sign`: `ParkSign`, five `Discovery` nodes (group `discovery`, `interaction_id = dialogue_id = neighborhood.discovery.<id>`, `discovery_id`, `sheet_name`, marker) and `ParkArrival`. Scene placeholder lines are distinct stand-ins ("<ANIMAL> (placeholder text)."), so the existing strict "no placeholder line shown" check stays unrelaxed. Test edits (listed): `tests/core/test_interactable.gd` and `tests/world/test_world_interactables.gd` (neighborhood rows, subclass-aware Interactable helper, no speaker required on discovery narration, the data speaker read from the dialogue instead of a hard-coded empty string, the fresh state and UI set on the new nodes). New `tests/world/test_walk_scene.gd` (4 tests). The count is 7 Interactables, not 8 (the design said 8 by mistake; docs corrected). No other existing test needed an edit. Suite 1385 passed, 0 failed. Boot smoke exit 0, 0 ERROR lines.

### T10 — Integration tests through the real dialogue director
- **Goal:** every new prop plays its real data dialogue, the flags behave, and the arrival defers correctly, in the real scene.
- **Depends on:** T9
- **Files (expected):** `tests/world/test_world_interactables.gd`, `tests/world/test_walk_flow.gd` (+ `.uid`)
- **Acceptance:**
  - With a `DialogueDirector` on a fresh UI and the real `data/dialogue/`, a player facing each of the 7 props from a walkable neighbour SHALL see that prop's data dialogue (not the placeholder lines), and no input lock SHALL remain.
  - WHEN a discovery is visited twice, the first run SHALL show the first-visit panels and set `walk.discovered.<id>`, and the second SHALL show the repeat line and set nothing more.
  - WHEN the player steps onto a gate cell in the real scene with no lock and no active encounter, `neighborhood.park_arrival` SHALL play once and `walk.arrived_park` SHALL be set. A second crossing SHALL play nothing.
  - WHEN an encounter director double reports active at the gate, nothing SHALL play. WHEN it then reports inactive while the player stands inside the park, the arrival SHALL play without a re-entry. WHEN the player leaves the park first, nothing SHALL play and the flag SHALL stay unset.
  - Two discovery ids visited SHALL not touch each other's flags.
  - `GameState` is restored after each test, all nodes are freed, and no test drives the real `UI` or `SceneRouter` autoload.
- **Tests:** the file above, with every `await` on a frame or time budget.
- **Status:** done (2026-12-06). 8 tests in `tests/world/test_walk_flow.gd` on the real scene's own nodes with a real `DialogueDirector` on a fresh UI: first visit (flag only after the dialogue ends), repeat line with the flags unchanged, two discoveries independent, the park sign (no flag), arrival at the gate, deferred by an active encounter and played without a new gate step, cancelled by leaving the park, blocked by an open discovery dialogue. Mutation check at review: making the encounter check always false fails 6 tests across `test_walk_flow` and `test_park_arrival`. Suite 1393 passed, 0 failed.

### T11 — Boot smoke and movie-mode capture
- **Goal:** the game boots clean with the new scene, and the sprites, sign and arrival are seen in play.
- **Depends on:** T9
- **Files (expected):** none in the repo (a probe script and frames in the scratchpad). Notes go into `docs/lanes/world.md` in T12.
- **Acceptance:**
  - The boot smoke SHALL exit 0 with zero `ERROR` lines.
  - A movie-mode capture (`--write-movie`, `--fixed-fps 30 --max-fps 30`, an `extends SceneTree` probe with scripted input) SHALL show, at the default 3× scale: the five animals with shadows on their cells, the bright `object` block beneath each (graybox), the park sign, the dialogue panel for one discovery, and the arrival moment at the gate.
  - A second capture SHALL show the Emma and Cooper encounter area and the park route with the props in place, and nothing blocks her notice, her route or the staging walk.
  - Whether art's resolver request R1 has landed on `main` SHALL be recorded: if the table shows under an animal, the lane notes say so and the open item stays listed.
  - No Godot process SHALL be left running.
- **Tests:** not applicable (visual and boot checks). The frames are viewed and described in the lane notes.
- **Status:** done (2026-12-06). Boot smoke exit 0, 0 ERROR lines. Movie-mode capture (1088 frames, exit 0, no ERROR/WARNING/SCRIPT lines in the log; frames kept in the scratchpad, not the repo; movie mode records the 480×270 base viewport, so there is no true 2× capture). Seen in frames: all five animals with shadows on their bright yellow graybox blocks, readable at actual size but small (the cat is the least distinct; its face is not resolvable at 1×); the park sign and the old sign as plain pale-yellow blocks; the player and puppy draw in front of a prop when standing south of it (cat, hedgehog fully covered), no prop ever over the player; every panel (sign, hedgehog first, second and repeat, arrival) opened and closed and input unlocked after each; the arrival fired on stepping onto (10,13) and not again on re-entry; Emma and Cooper walked the sidewalk, the gate and to the bench unblocked; no table or round piece under any animal (art's resolver request R1 is not on this branch, so the graybox block shows, as accepted). Observation, not a defect: Emma's own notice bubble (npc lane, non-blocking) was on screen over the arrival panel because the probe teleported the player beside her; the arrival is deliberately not deferred for it (the owner's rule names encounters, input locks and dialogues).

### T12 — Docs sync
- **Goal:** the four sync docs and the lane notes match what was built.
- **Depends on:** T1–T11
- **Files (expected):** `docs/DECISIONS.md` (D-070 to D-072, A-030, A-031 as `planned (world-m2)`), `docs/OPEN_QUESTIONS.md` (only if a question arose), `docs/DEV_STATUS.md` (the world-m2 row, tests, what works), `docs/lanes/world.md` (as built, contract changes with exact edits, the test pins changed, the puppy-m2 seam, the R1 status and the T11 capture notes), `docs/lanes/art.md` (as built), `docs/technical-design.md` §3 world row
- **Acceptance:**
  - Every decision in design §"Decisions and assumptions" SHALL have a row with its reason and a `planned (world-m2)` status.
  - `docs/lanes/world.md` SHALL replace "planned" with "as built" in the world-m2 section, list every contract change (the test edits with file and exact change, `assets/discoveries/` and `CREDITS.md`) and say the wording is a draft for review.
  - `DEV_STATUS.md` SHALL record the lane, the suite count and the open item R1.
  - No gameplay requirement SHALL be edited (`GAME_DESIGN.md` and `docs/specs/` untouched), and `docs/mvp-plan.md` untouched.
- **Tests:** none: docs only.
- **Status:** done (2026-12-06). `DECISIONS.md` D-070 to D-072, A-030, A-031 (`planned (world-m2)`); `OPEN_QUESTIONS.md` OQ-D17 (Emma's notice bubble over the arrival panel); `DEV_STATUS.md` (world-m2 row, what works, tests, open items); `docs/lanes/world.md` rewritten as built (markers, flags and ids for puppy-m2 and day-flow, contract changes, real-map check, capture notes, open items); `docs/lanes/art.md` (import DONE, R1 OPEN); `docs/technical-design.md` §3 (three script rows). No spec, plan, GAME_DESIGN or workflow file touched.

### T13 — Pre-QA hygiene
- **Goal:** the branch is current, owned correctly and green, ready for Verify and QA.
- **Depends on:** T12
- **Files (expected):** none, or merge fixes
- **Acceptance:**
  - `git fetch origin` and the planning-doc diff against c22f169 SHALL be checked, the alignment line updated if it changed, and `origin/main` merged into the branch (untracked `.uid` files cleaned first, as `art.md` warns).
  - `git diff --stat main...feat/world-m2` SHALL touch only world paths, `data/dialogue/walk.json`, `tests/core/test_interactable.gd` (and any other listed pin), `assets/discoveries/`, `CREDITS.md`, `docs/lanes/art.md`, and the sync and feature docs.
  - The suite SHALL pass with 0 failures and the boot smoke SHALL exit 0 with zero `ERROR` lines.
  - IF puppy-m2 has merged by then, an integration test SHALL show E on a discovery gives the dog's discovery reaction and the dialogue still plays and the flag is still set once. OTHERWISE `DEV_STATUS.md` SHALL say the seam is untested end to end.
  - IF art-pass-1b has merged with art's tile resolver and R1 is missing, the lane SHALL stop and ask. OTHERWISE R1 stays an open item in the PR.
- **Tests:** the suite and the boot smoke.
- **Status:** done (2026-12-06). `git fetch origin`: no new commits on `origin/main` since c22f169 and no planning-doc change, so nothing to merge and the alignment line stands. `git diff --stat main...feat/world-m2` touches only world paths, `data/dialogue/walk.json`, `tests/core/test_interactable.gd`, `assets/discoveries/*`, `CREDITS.md`, `docs/lanes/art.md` and the sync and feature docs; nothing in `scripts/core/`, npc, encounter, puppy, dialogue or art code. Suite 1393 passed, 0 failed (exit 0); boot smoke exit 0, 0 ERROR lines. puppy-m2 has not merged, so the seam stays untested end to end (recorded in DEV_STATUS); art-pass-1b has not merged, so R1 stays an open item.

## Open questions

None blocking. Watch items: (1) puppy-m2's design is not owner-approved yet, so its seam could change (one line in the scene or the id string); (2) R1 belongs to art and may land before or after this PR (T11 and T13 record it).
