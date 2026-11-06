# Progress: foundation

_Plan generated 2026-11-05 from design.md · 14 tasks · supervised build_

Common context for every task:
- Godot 4.7.2, GDScript only (static typing where practical). Binary: `/Applications/Godot.app/Contents/MacOS/Godot` (referred to as `godot` below).
- Test command (from T2 on): `godot --headless --path . -s tests/run_tests.gd`, which exits 0 only if all tests pass.
- Boot smoke (from T12 on): `godot --headless --path . --quit-after 300` exits 0 with no `ERROR` lines.
- Gameplay logic lives in `RefCounted` classes testable without a scene tree. Nodes stay thin.
- No real art, no final gameplay numbers. Anything provisional is marked in data files and the decision log.

## Task list
- [ ] T1 — Project config + stub autoloads + folder skeleton
- [ ] T2 — Headless test runner + config test
- [ ] T3 — PuppyState + provisional balance data
- [ ] T4 — Events bus + GameState (profile, flags, encounter records, input locks, serialization)
- [ ] T5 — Content data (breeds, fur colors, temperaments, player presets) + ContentDB loader
- [ ] T6 — WorldGrid (cell math, tile solidity, occupancy, distance helpers)
- [ ] T7 — GridMover + player controller
- [ ] T8 — Placeholder tiles + graybox house & neighborhood (ASCII maps)
- [ ] T9 — SceneRouter + doors + spawn points + camera follow
- [ ] T10 — Placeholder puppy trail-follower
- [ ] T11 — Interactable + minimal UI facade and dialogue box
- [ ] T12 — Main boot scene + debug quick-start + F3 overlay
- [ ] T13 — Technical design, visual direction, MVP plan, decision log, ADRs 0001–0004
- [ ] T14 — Workflow docs: lanes.md, lane-prompts.md, CLAUDE.md, README

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Tasks

### T1 — Project config + stub autoloads + folder skeleton
- **Goal:** A Godot project that opens and runs headless, with every setting and global the lanes need pre-registered so no lane edits `project.godot`.
- **Depends on:** none
- **Files (expected):** `project.godot`, `scripts/core/events.gd`, `scripts/core/game_state.gd`, `scripts/core/scene_router.gd`, `scripts/core/ui.gd` (stubs), `icon.svg`, `.gitkeep` in the lane folders (`scenes/{main,world,actors/player,actors/dog,ui,debug}`, `scripts/{core,world,puppy,dialogue,encounter,menus}`, `data/{puppy,player,balance,dialogue,encounters}`, `assets/{tiles,props,characters}`, `tests/`, `tools/`).
- **Acceptance:**
  - WHEN `godot --headless --path . --quit` runs, it SHALL exit 0 with no `ERROR` output.
  - `project.godot` SHALL set viewport 480×270, window override 1440×810, stretch mode `viewport` with integer scale, default texture filter Nearest, and 2D pixel snapping.
  - The input map SHALL define `move_up/down/left/right` (WASD + arrows), `interact` (E), `observe` (Q), `actions` (Space), `cancel` (Esc), `confirm` (Enter + keypad Enter), `choice_1`..`choice_4` (1–4), `debug_overlay` (F3).
  - Autoloads `Events`, `GameState`, `SceneRouter`, `UI` SHALL be registered in that order.
- **Tests:** none here. The runner doesn't exist yet. T2 adds a config test that asserts all of the above.
- **Status:** todo

### T2 — Headless test runner + config test
- **Goal:** A dependency-free test runner every lane can use.
- **Depends on:** T1
- **Files (expected):** `tests/run_tests.gd`, `tests/test_case.gd` (base class with `assert_eq/assert_true/assert_false/assert_has`), `tests/core/test_project_config.gd`.
- **Acceptance:**
  - WHEN the test command runs, the runner SHALL discover every `tests/**/test_*.gd`, run each `test_*` method, print pass/fail per test, and exit 0 if all pass or 1 otherwise.
  - WHEN a test assertion fails, the output SHALL name the file, method, and failed expectation.
  - The config test SHALL assert every T1 input action, autoload, and viewport/stretch setting.
- **Tests:** `test_project_config.gd`, plus a deliberately failing sample verified manually once (not committed) to prove exit code 1.
- **Status:** todo

### T3 — PuppyState + provisional balance data
- **Goal:** One central, data-driven puppy state model.
- **Depends on:** T2
- **Files (expected):** `scripts/core/puppy_state.gd`, `data/balance/puppy.json`, `tests/core/test_puppy_state.gd`.
- **Acceptance:**
  - PuppyState SHALL hold `name, breed_id, fur_id, temperament_id`, stats `bond, confidence, social_comfort, energy, stress` (floats), and `health` (`HEALTHY`/`INJURED`).
  - WHEN created from `data/balance/puppy.json`, stats SHALL take their start values and min/max bounds from the file (the file is marked provisional).
  - WHEN `apply({"stress": 10, "bond": -5})` is called, the stats SHALL change by those deltas, clamp to bounds, and return a dictionary of actual changes. Unknown keys SHALL be ignored with a warning.
  - WHEN a stat changes, PuppyState SHALL emit `stat_changed(stat, old, new)`.
  - `to_dict()` / `from_dict()` SHALL round-trip all fields.
- **Tests:** deltas, clamping at both bounds, unknown key ignored, signal emitted with old/new, round-trip.
- **Status:** todo

### T4 — Events bus + GameState
- **Goal:** Cross-lane signals and the single session-state owner.
- **Depends on:** T3
- **Files (expected):** `scripts/core/events.gd`, `scripts/core/game_state.gd`, `scripts/core/player_profile.gd`, `tests/core/test_game_state.gd`.
- **Acceptance:**
  - `Events` SHALL declare `interaction_requested(target)`, `dialogue_started(id)`, `dialogue_ended(id)`, `puppy_stat_changed(stat, old, new)`, `player_moved(cell)`, `observe_requested`, `scene_changed(scene_id)`, `input_lock_changed(locked)`.
  - GameState SHALL own `player: PlayerProfile`, `puppy: PuppyState`, `flags: Dictionary`, `encounters: Dictionary` (id → `{outcome, completed}`), and SHALL forward puppy `stat_changed` to `Events.puppy_stat_changed`.
  - WHEN `push_input_lock("dialogue")` is called twice with different reasons and popped once, `is_input_locked()` SHALL stay true. It SHALL become false only after all reasons are popped. `input_lock_changed` SHALL fire only on transitions.
  - `set_flag/get_flag(default)` and `record_encounter(id, outcome)` SHALL work. Recording an already-completed encounter SHALL return false and change nothing (anti-farming hook for spec 02).
  - `to_dict()`/`from_dict()` SHALL round-trip player, puppy, flags, encounters. `new_game(profile, puppy)` SHALL reset state.
- **Tests:** lock stack semantics, flag defaults, encounter double-record refused, round-trip, stat forwarding to Events.
- **Status:** todo

### T5 — Content data + ContentDB loader
- **Goal:** Data-driven Task E content, so adding a breed or preset needs no code change.
- **Depends on:** T2
- **Files (expected):** `data/puppy/breeds.json`, `data/puppy/temperaments.json`, `data/player/presets.json`, `scripts/core/content_db.gd`, `tests/core/test_content_db.gd`.
- **Acceptance:**
  - breeds.json SHALL contain Retriever, Corgi, Beagle, each with exactly 2 fur colors (`id`, `label`, placeholder `color` hex) and no behavior/stat fields (cosmetic only, per spec 01 §2B).
  - temperaments.json SHALL contain curious, cautious, playful with `label`, `description`, and a `flavor` object of provisional behavior-flavor params (no success/failure modifiers).
  - presets.json SHALL contain 4 presets (masc/fem × light/dark skin, placeholder colors) and a clothing palette list.
  - WHEN ContentDB loads, it SHALL validate unique ids and required fields and `push_error` naming the file and id on violation. `get_breed(id)`, `list_breeds()`, `get_temperament(id)`, `list_presets()` SHALL return the data.
- **Tests:** counts (3/2/3/4), unique ids, breeds have no behavior keys, missing-field data fixture produces a validation error.
- **Status:** todo

### T6 — WorldGrid
- **Goal:** One authority for cells, solidity, and occupancy.
- **Depends on:** T2
- **Files (expected):** `scripts/core/world_grid.gd`, `tests/core/test_world_grid.gd`.
- **Acceptance:**
  - Tile size SHALL be 16. `cell_to_world(cell)` SHALL return the cell center, and `world_to_cell` SHALL be its inverse.
  - WorldGrid SHALL accept a solidity source (a TileMapLayer reading custom data `solid: bool`, or a test-injected set of solid cells).
  - `occupy(actor, cell)`, `vacate(actor)`, `move_occupant(actor, to)` SHALL track one occupant per cell. `occupy` on an occupied cell SHALL return false.
  - `is_blocked(cell, ignore_actor=null)` SHALL be true for solid, out-of-bounds, or occupied-by-another cells.
  - `manhattan(a, b)` and `chebyshev(a, b)` helpers SHALL exist. The encounter lane chooses which one zones use (logged as open in the decision log).
- **Tests:** cell math round-trip, solid/out-of-bounds/occupied blocking, ignore_actor, double-occupy refused, distance helpers.
- **Status:** todo

### T7 — GridMover + player controller
- **Goal:** Pokémon-style four-direction cell movement.
- **Depends on:** T4, T6
- **Files (expected):** `scripts/core/grid_mover.gd` (component node + pure step-decision logic), `scenes/actors/player/player.tscn`, `scripts/core/player_controller.gd`, `tests/core/test_grid_mover.gd`.
- **Acceptance:**
  - WHEN a direction is pressed and the target cell is free, the mover SHALL reserve the target cell in WorldGrid, tween to it over `step_time` (default 0.15 s), then emit `step_finished(cell)`. The player SHALL emit `Events.player_moved(cell)`.
  - WHEN the target is blocked, the mover SHALL only change facing (no movement, no occupancy change).
  - WHEN a direction is held, steps SHALL chain continuously. Diagonal input SHALL resolve to one axis (most recently pressed wins).
  - WHEN `GameState.is_input_locked()` is true, the player SHALL not start new steps. An in-progress step finishes.
  - The placeholder visual SHALL be a 16×32 colored rectangle with a facing indicator, feet anchored on the cell.
- **Tests:** step decision (free → move, blocked → face only, locked → nothing), axis resolution, occupancy reserved before tween.
- **Status:** todo

### T8 — Placeholder tiles + graybox maps
- **Goal:** Two walkable graybox environments, no art required.
- **Depends on:** T6
- **Files (expected):** `tools/make_placeholder_tiles.gd` (headless script writing `assets/tiles/placeholder_tiles.png`), `assets/tiles/placeholder_tileset.tres` (with `solid` custom data), `scripts/world/ascii_map.gd`, `scenes/world/house.tscn`, `scenes/world/neighborhood.tscn`, `tests/world/test_ascii_map.gd`.
- **Acceptance:**
  - The tile generator SHALL produce a 16px-tile PNG with distinct colors for floor, wall, rug, furniture (house) and grass, sidewalk, road, house wall, tree, fence (outside). The tileset SHALL mark wall/furniture/house/tree/fence `solid=true`.
  - `ascii_map.gd` SHALL fill a TileMapLayer from a legend + string grid, and expose marker cells (e.g. `D` door, `P` spawn, `O` object) by char.
  - House: one room of about 14×10 tiles with walls, a door, and marker cells for food bowl, toy basket, bed, leash. Neighborhood: about 40×24 with road, sidewalks, 3 houses (player's has a door), trees, small park area, and an open area marked for encounters.
  - WHEN each scene runs, WorldGrid solidity SHALL match the map (walls block, floor/sidewalk don't).
- **Tests:** ascii_map legend → tile/solid mapping, marker extraction, map rectangularity check for both maps.
- **Status:** todo

### T9 — SceneRouter + doors + spawn points + camera
- **Goal:** Modular scene transitions that later areas plug into.
- **Depends on:** T7, T8
- **Files (expected):** `scripts/core/scene_router.gd`, `data/scenes.json` (scene_id → path), `scripts/world/door.gd`, `scripts/core/follow_camera.gd`, `tests/core/test_scene_router.gd`.
- **Acceptance:**
  - `SceneRouter.go_to(scene_id, spawn_id)` SHALL fade out (~0.25 s), swap the world scene, place the player on the named spawn cell facing the stored direction, fade in, and emit `Events.scene_changed`. Input SHALL be locked during the transition.
  - WHEN the player steps onto a door cell (or faces it and presses E, configurable per door), the router SHALL go to the door's target scene and spawn.
  - Unknown scene_id or spawn_id SHALL `push_error` and leave the current scene in place.
  - The camera SHALL follow the player, clamp to the map rect, and center maps smaller than the viewport.
- **Tests:** registry lookup, unknown-id error path, spawn resolution from map markers.
- **Status:** todo

### T10 — Placeholder puppy trail-follower
- **Goal:** A puppy that follows reliably now. The puppy lane replaces the brain later.
- **Depends on:** T7, T9
- **Files (expected):** `scripts/puppy/trail_follow.gd` (RefCounted logic), `scripts/puppy/placeholder_puppy.gd`, `scenes/actors/dog/placeholder_puppy.tscn`, `tests/puppy/test_trail_follow.gd`.
- **Acceptance:**
  - WHEN the player completes a step, the puppy SHALL step into the cell the player just left (trail). It SHALL never enter the player's current cell and SHALL respect WorldGrid occupancy.
  - WHEN the puppy is more than `leash_max` cells away (from `data/balance/puppy.json`, provisional), it SHALL snap to the nearest free cell adjacent to the player.
  - WHEN a scene change completes, the puppy SHALL appear on a free cell adjacent to the player's spawn.
  - Visual: 16×16 rectangle colored by the selected fur color from ContentDB.
- **Tests:** trail target selection, never-into-player rule, leash snap, spawn-adjacent placement with blocked neighbors.
- **Status:** todo

### T11 — Interactable + minimal UI facade and dialogue box
- **Goal:** E-interaction and a dialogue box behind a stable UI API the dialogue lane upgrades.
- **Depends on:** T4, T7
- **Files (expected):** `scripts/core/interactable.gd`, `scripts/core/ui.gd` (facade), `scenes/ui/dialogue_box.tscn` + `scripts/dialogue/dialogue_box.gd`, `tests/core/test_ui_queue.gd`.
- **Acceptance:**
  - Interactable SHALL register its cell(s) with an `interaction_id`, optional `dialogue_id`, and placeholder `lines`.
  - WHEN the player presses `interact` while facing an Interactable's cell and input is unlocked, `Events.interaction_requested(target)` SHALL fire and the target's lines SHALL display.
  - `UI.say(speaker, text)` SHALL show a bottom panel with a speaker name. `interact`/`confirm` SHALL advance. Closing after the last line SHALL emit `dialogue_ended`. Input SHALL be locked from open to close.
  - `await UI.choose(options)` SHALL list options selectable via 1–4 or arrows + Enter and return the chosen index. `cancel` SHALL return -1 when the caller allows it.
  - `UI.bubble(node, text, secs)` and `UI.toast(text, secs)` SHALL show placeholder text and auto-hide.
  - One Interactable SHALL exist in each graybox scene (house: food bowl placeholder lines; outside: a sign).
- **Tests:** facade line-queue/advance logic, choice index mapping, lock pushed and popped around a dialogue.
- **Status:** todo

### T12 — Main boot scene + debug quick-start + F3 overlay
- **Goal:** Run the project and you're playing in the house.
- **Depends on:** T5, T9, T10, T11
- **Files (expected):** `scenes/main/main.tscn`, `scripts/core/main.gd`, `scripts/core/debug_overlay.gd`, `project.godot` (main scene only).
- **Acceptance:**
  - WHEN the project runs, main SHALL call `GameState.new_game` with a default profile (preset 0, name "Alex") and default puppy (first breed/fur, temperament curious, name "Biscuit"), then `SceneRouter.go_to("house", "start")`.
  - WHEN F3 is pressed, an overlay SHALL toggle showing scene id, player cell, facing, input-lock reasons, and puppy stats.
  - The boot smoke command SHALL exit 0 with no `ERROR` lines, and the full test suite SHALL pass.
  - Manual: walk, collide, puppy follows, E on bowl shows dialogue, door → neighborhood → door → house.
- **Tests:** boot smoke + full suite (manual play check listed in handoff).
- **Status:** todo

### T13 — Design docs + ADRs
- **Goal:** Handoff deliverables 1–3 and 6, plus recorded decisions.
- **Depends on:** T12
- **Files (expected):** `docs/technical-design.md`, `docs/visual-direction.md`, `docs/mvp-plan.md`, `docs/decision-log.md`, `docs/adr/0001-engine-godot-gdscript.md`, `0002-pure-grid-movement.md`, `0003-json-content-data.md`, `0004-lanes-and-worktrees.md`.
- **Acceptance:**
  - Technical design SHALL cover the engine comparison (Godot vs Phaser+TS vs Unity 2D), the module map matching the actual code, scene organization, and data flow.
  - Visual direction SHALL specify 480×270 base and integer scaling, 16px tiles, 16×32 humans, 16×16 dogs, the sprite-sheet contract (rows down/left/right/up, frame counts), import/filter conventions, camera behavior, dialogue UI style, home-vs-outdoor detail density, and the placeholder strategy.
  - The decision log SHALL have four sections: Confirmed requirements (cite spec §), Technical decisions, Assumptions (reversible), Open gameplay questions.
  - The MVP plan SHALL list lane milestones in order with dependencies.
- **Tests:** none (docs). Reviewed in the diff.
- **Status:** todo

### T14 — Workflow docs
- **Goal:** Everything a lane chat needs to start on day one.
- **Depends on:** T13
- **Files (expected):** `docs/workflow/lanes.md`, `docs/workflow/lane-prompts.md`, `CLAUDE.md`, `README.md`, `docs/lanes/.gitkeep`.
- **Acceptance:**
  - lanes.md SHALL contain the ownership table, merge-hygiene rules, contract-change protocol, and the core API summary (Events signals, GameState, PuppyState, WorldGrid, GridMover, Interactable, UI facade, SceneRouter) matching the code.
  - lane-prompts.md SHALL contain the shared preamble and prompts for world, puppy, dialogue, encounter, opening, art, and integrator, matching the approved plan.
  - CLAUDE.md SHALL give the Godot binary path, test and smoke commands, conventions, and pointers to specs and lanes.md. README SHALL give run instructions.
- **Tests:** none (docs).
- **Status:** todo
