# Progress: foundation

_Plan generated 2026-11-05 from design.md · 14 tasks · supervised build · T15–T16 added 2026-11-09 from QA_

Common context for every task:
- Godot 4.7.2, GDScript only (static typing where practical). Binary: `/Applications/Godot.app/Contents/MacOS/Godot` (referred to as `godot` below).
- Test command (from T2 on): `godot --headless --path . -s tests/run_tests.gd`, which exits 0 only if all tests pass.
- Boot smoke (from T12 on): `godot --headless --path . --quit-after 300` exits 0 with no `ERROR` lines.
- Gameplay logic lives in `RefCounted` classes testable without a scene tree. Nodes stay thin.
- No real art, no final gameplay numbers. Anything provisional is marked in data files and `docs/DECISIONS.md`.
- Sync docs on `main` (`docs/GAME_DESIGN.md`, `DEV_STATUS.md`, `OPEN_QUESTIONS.md`, `DECISIONS.md`) replace the planned single decision log. Rules are in the repo `CLAUDE.md`. A task that makes a technical decision adds or updates its `DECISIONS.md` entry in the same commit.
- Spec v2 (`docs/specs/03-npc-memory-routines.md`) amends T1, T2, T4, T7, T8, T10–T14 additively. See **Spec v2 amendments** at the end. Foundation only reserves contracts for it. Out of scope here: the routine state machine, memory logic, memory-aware dialogue conditions, personality traits, save files, and any actual NPCs.

## Task list
- [x] T1 — Project config + stub autoloads + folder skeleton (4f6400d)
- [x] T2 — Headless test runner + config test (959e414)
- [x] T3 — PuppyState + provisional balance data (2fdcf04)
- [x] T4 — Events bus + GameState (profile, flags, encounter records, input locks, serialization) (00fffe1)
- [x] T5 — Content data (breeds, fur colors, temperaments, player presets) + ContentDB loader (904258c)
- [x] T6 — WorldGrid (cell math, tile solidity, occupancy, distance helpers) (3dba4df)
- [x] T7 — GridMover + player controller (431e794)
- [x] T8 — Placeholder tiles + graybox house & neighborhood (ASCII maps) (6d88173)
- [x] T9 — SceneRouter + doors + spawn points + camera follow (fbc1f3a)
- [x] T10 — Placeholder puppy trail-follower (039141a)
- [x] T11 — Interactable + minimal UI facade and dialogue box (a68d187)
- [x] T12 — Main boot scene + debug quick-start + F3 overlay (cfba638)
- [x] T13 — Technical design, visual direction, MVP plan, sync-doc updates, ADRs 0001–0004 (6c660ef)
- [x] T14 — Workflow docs: lanes.md, lane-prompts.md, extend CLAUDE.md + README (d4fbbb9)
- [x] T15 — QA fix: SceneRouter rejects unwalkable spawns before swapping; registry loader never crashes on non-string fields (b9e3d6f)
- [x] T16 — QA round 2 fix: transactional scene swap (restore the old world if player setup fails) (1fb3e38)

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Tasks

### T1 — Project config + stub autoloads + folder skeleton
- **Goal:** A Godot project that opens and runs headless, with every setting and global the lanes need pre-registered so no lane edits `project.godot`.
- **Depends on:** none
- **Files (expected):** `project.godot`, `scripts/core/events.gd`, `scripts/core/game_state.gd`, `scripts/core/scene_router.gd`, `scripts/core/ui.gd` (stubs), `icon.svg`, `scenes/main/main.tscn` (empty: one `Node` named `Main`), `.gitkeep` in the lane folders (`scenes/{main,world,actors/player,actors/dog,ui,debug}`, `scripts/{core,world,puppy,dialogue,encounter,menus,npc}`, `data/{puppy,player,balance,dialogue,encounters,npcs}`, `assets/{tiles,props,characters}`, `tests/`, `tools/`).
- **Acceptance:**
  - WHEN `godot --headless --path . --quit` runs, it SHALL exit 0 with no `ERROR` output.
  - `project.godot` SHALL set `run/main_scene="res://scenes/main/main.tscn"`, pointing at an empty placeholder scene that T12 fills in, so T12 needs no `project.godot` edit (DECISIONS D-008).
  - `project.godot` SHALL set viewport 480×270, window override 1440×810, stretch mode `viewport` with integer scale, default texture filter Nearest, and 2D pixel snapping.
  - The input map SHALL define `move_up/down/left/right` (WASD + arrows), `interact` (E), `observe` (Q), `actions` (Space), `cancel` (Esc), `confirm` (Enter + keypad Enter), `choice_1`..`choice_4` (1–4), `debug_overlay` (F3).
  - Autoloads `Events`, `GameState`, `SceneRouter`, `UI` SHALL be registered in that order.
  - Those four SHALL be the only autoloads. Spec 03 §11's NPC Memory / World State / Interaction / Save "managers" SHALL NOT become autoloads. Their state lives in GameState (T4), and lanes never edit `project.godot`. *(spec v2)*
- **Tests:** none here. The runner doesn't exist yet. T2 adds a config test that asserts all of the above.
- **Status:** done (4f6400d). Earlier block resolved 2026-11-05: with no main scene, `--quit` errored and hung, so T1 now adds the empty main scene (D-008). Renderer is `gl_compatibility` for web export (D-007). Criteria 2–4 were implemented and verified, still uncommitted.

### T2 — Headless test runner + config test
- **Goal:** A dependency-free test runner every lane can use.
- **Depends on:** T1
- **Files (expected):** `tests/run_tests.gd`, `tests/test_case.gd` (base class with `assert_eq/assert_true/assert_false/assert_has`), `tests/core/test_project_config.gd`.
- **Acceptance:**
  - WHEN the test command runs, the runner SHALL discover every `tests/**/test_*.gd`, run each `test_*` method, print pass/fail per test, and exit 0 if all pass or 1 otherwise.
  - WHEN a test assertion fails, the output SHALL name the file, method, and failed expectation.
  - The config test SHALL assert every T1 input action, autoload, and viewport/stretch setting.
  - The config test SHALL assert that no autoloads exist beyond the four, so a lane adding one fails the suite. *(spec v2)*
- **Tests:** `test_project_config.gd`, plus a deliberately failing sample verified manually once (not committed) to prove exit code 1.
- **Status:** done (959e414). Runner starts tests on the first frame, so autoloads are ready. Wrap runs in a timeout: a test awaiting forever hangs the runner.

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
- **Status:** done (2fdcf04). `from_dict` is an instance method and doesn't emit `stat_changed`. Reference by preload path (D-017).

### T4 — Events bus + GameState
- **Goal:** Cross-lane signals and the single session-state owner.
- **Depends on:** T3
- **Files (expected):** `scripts/core/events.gd`, `scripts/core/game_state.gd`, `scripts/core/player_profile.gd`, `tests/core/test_game_state.gd`.
- **Acceptance:**
  - `Events` SHALL declare `interaction_requested(target)`, `dialogue_started(id)`, `dialogue_ended(id)`, `puppy_stat_changed(stat, old, new)`, `player_moved(cell)`, `observe_requested`, `scene_changed(scene_id)`, `input_lock_changed(locked)`, and *(spec v2)* `world_phase_changed(phase)`, `npc_event_recorded(npc_id, tag)`.
  - GameState SHALL own `player: PlayerProfile`, `puppy: PuppyState`, `flags: Dictionary`, `encounters: Dictionary` (id → `{outcome, completed}`), and SHALL forward puppy `stat_changed` to `Events.puppy_stat_changed`.
  - *(spec v2)* GameState SHALL also own two empty slots: `npcs: Dictionary` (npc_id → memory record; the record shape belongs to the npc lane: met, learned names, interaction_count, last_outcome, event tags, relationship, puppy familiarity) and `world_phase: String` (`FIRST_EXIT` / `EXPLORING` / `LATER_WALK` / `RETURN_HOME`, default `FIRST_EXIT`). Foundation adds no memory logic and no setters, and emits neither new signal. The npc lane owns both.
  - WHEN `push_input_lock("dialogue")` is called twice with different reasons and popped once, `is_input_locked()` SHALL stay true. It SHALL become false only after all reasons are popped. `input_lock_changed` SHALL fire only on transitions.
  - `set_flag/get_flag(default)` and `record_encounter(id, outcome)` SHALL work. Recording an already-completed encounter SHALL return false and change nothing (anti-farming hook for spec 02).
  - `to_dict()`/`from_dict()` SHALL round-trip player, puppy, flags, encounters, npcs, world_phase. `new_game(profile, puppy)` SHALL reset state, including `npcs = {}` and `world_phase = "FIRST_EXIT"`.
- **Tests:** lock stack semantics, flag defaults, encounter double-record refused, round-trip, stat forwarding to Events, *(spec v2)* round-trip of `npcs` (with a sample nested record) and `world_phase`, and `new_game` resetting both.
- **Status:** done (00fffe1). Locks are a set of per-caller reasons (D-018). `new_game()` clears all locks. `get_input_lock_reasons()` is for the F3 overlay.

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
- **Status:** done (904258c). Not an autoload: callers hold `ContentDB.load_default()`. Use `get_fur(breed_id, fur_id)` for colors (T10). Errors are in `get_errors()` (D-019).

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
- **Status:** done (3dba4df). One RefCounted grid per world scene, injected into movers (D-020). `move_occupant` frees the old cell immediately. Actors must `vacate()` before being freed (e.g. `_exit_tree`): GDScript rejects freed objects as typed args.

### T7 — GridMover + player controller
- **Goal:** Pokémon-style four-direction cell movement.
- **Depends on:** T4, T6
- **Files (expected):** `scripts/core/grid_mover.gd` (component node + pure step-decision logic), `scenes/actors/player/player.tscn`, `scripts/core/player_controller.gd`, `tests/core/test_grid_mover.gd`.
- **Acceptance:**
  - *(spec v2)* GridMover SHALL be code-drivable via `try_step(dir: Vector2i) -> bool`. It returns true if a step started, and false if the target is blocked (face only) or a step is already in progress. GridMover SHALL NOT read input or check `GameState.is_input_locked()`. Keyboard reading, axis resolution, and the lock check belong in `player_controller`, so NPC movers are never frozen by player input locks.
  - WHEN a direction is pressed and the target cell is free, the mover SHALL reserve the target cell in WorldGrid, tween to it over `step_time` (default 0.15 s), then emit `step_finished(cell)`. The player SHALL emit `Events.player_moved(cell)`.
  - WHEN the target is blocked, the mover SHALL only change facing (no movement, no occupancy change). It SHALL never push or displace the occupant. This is the NPC "pause/retry, never push the player" behavior in spec 03 §6.
  - WHEN a direction is held, steps SHALL chain continuously. Diagonal input SHALL resolve to one axis (most recently pressed wins).
  - WHEN `GameState.is_input_locked()` is true, `player_controller` SHALL not start new steps. An in-progress step finishes.
  - The placeholder visual SHALL be a 16×32 colored rectangle with a facing indicator, feet anchored on the cell.
- **Tests:** step decision (free → move, blocked → face only, locked → player doesn't step), axis resolution, occupancy reserved before tween, *(spec v2)* a code-driven `try_step` succeeds while GameState input is locked, and `try_step` into a blocked cell returns false and only changes facing.
- **Status:** done (431e794). API: `setup(grid, cell, facing)`, `try_step`, `place` (no player_moved), `step_finished`. Input is polled each frame. A locked player doesn't turn. Manual check pending: feel of held-key walking (T12) (D-021).

### T8 — Placeholder tiles + graybox maps
- **Goal:** Two walkable graybox environments, no art required.
- **Depends on:** T6
- **Files (expected):** `tools/make_placeholder_tiles.gd` (headless script writing `assets/tiles/placeholder_tiles.png`), `assets/tiles/placeholder_tileset.tres` (with `solid` custom data), `scripts/world/ascii_map.gd`, `scenes/world/house.tscn`, `scenes/world/neighborhood.tscn`, `tests/world/test_ascii_map.gd`.
- **Acceptance:**
  - The tile generator SHALL produce a 16px-tile PNG with distinct colors for floor, wall, rug, furniture (house) and grass, sidewalk, road, house wall, tree, fence (outside). The tileset SHALL mark wall/furniture/house/tree/fence `solid=true`.
  - `ascii_map.gd` SHALL fill a TileMapLayer from a legend + string grid, and expose marker cells (e.g. `D` door, `P` spawn, `O` object) by char.
  - House: one room of about 14×10 tiles with walls, a door, and marker cells for food bowl, toy basket, bed, leash. Neighborhood: about 40×24 with road, sidewalks, 3 houses (player's has a door), trees, small park area, and an open area marked for encounters.
  - *(spec v2, optional, low priority)* The neighborhood layout SHOULD leave room for a park bench, a park entrance, a porch with plants, and a walking-path loop. No waypoint markers yet.
  - WHEN each scene runs, WorldGrid solidity SHALL match the map (walls block, floor/sidewalk don't).
- **Tests:** ascii_map legend → tile/solid mapping, marker extraction, map rectangularity check for both maps.
- **Status:** done (6d88173). Runtime-built TileSet, no .tres (D-022). Maps in `data/maps/*.json` with named markers (`spawn:*`, `door:*`, `object:*`, `area:encounter`). Scenes expose `get_grid()`, `get_marker_cell(s)()`, `get_map_rect()`, `get_map_pixel_rect()`, and an `Actors` node.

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
- **Status:** done (fbc1f3a). Registry in `data/scenes.json` (spawn facing, doors). Router owns the persistent player and a camera that is a child of the player (Camera2D limits). Fade is a CanvasLayer. `scene_changed` fires after placement, before fade-in, while locked (D-023).

### T10 — Placeholder puppy trail-follower
- **Goal:** A puppy that follows reliably now. The puppy lane replaces the brain later. *(spec v2)* Trail-follow is generic leader/follower logic. Player → puppy is one instance, and the same logic will drive NPC dogs on leash (Emma → Cooper).
- **Depends on:** T7, T9
- **Files (expected):** `scripts/puppy/trail_follow.gd` (RefCounted logic), `scripts/puppy/placeholder_puppy.gd`, `scenes/actors/dog/placeholder_puppy.tscn`, `tests/puppy/test_trail_follow.gd`.
- **Acceptance:**
  - `trail_follow.gd` SHALL follow any leader GridMover's `step_finished`. It SHALL NOT reference the player, PlayerController, or GameState. *(spec v2)*
  - WHEN the leader completes a step, the follower SHALL step into the cell the leader just left (trail). It SHALL never enter the leader's current cell and SHALL respect WorldGrid occupancy.
  - WHEN the follower is more than `leash_max` cells from the leader, it SHALL snap to the nearest free cell adjacent to the leader. `leash_max` is per instance, and the puppy's comes from `data/balance/puppy.json` (provisional).
  - WHEN a scene change completes, the follower SHALL appear on a free cell adjacent to the leader's spawn.
  - `placeholder_puppy` SHALL wire trail-follow with the player as the leader.
  - Visual: 16×16 rectangle colored by the selected fur color from ContentDB.
- **Tests (leader/follower terms):** trail target selection, never-into-leader rule, leash snap, spawn-adjacent placement with blocked neighbors, *(spec v2)* and a non-player leader (a bare GridMover driven by `try_step`) followed correctly.
- **Status:** done (039141a). Generic trail_follow. Manhattan leash, provisional `follow.leash_max` = 3 (must be at least 2). Placement order: behind, then sides, then front, skipping doors. The leader swaps with its own follower. `SceneRouter.add_persistent_actor` (D-024).

### T11 — Interactable + minimal UI facade and dialogue box
- **Goal:** E-interaction and a dialogue box behind a stable UI API the dialogue lane upgrades.
- **Depends on:** T4, T7
- **Files (expected):** `scripts/core/interactable.gd`, `scripts/core/ui.gd` (facade), `scenes/ui/dialogue_box.tscn` + `scripts/dialogue/dialogue_box.gd`, `tests/core/test_ui_queue.gd`.
- **Acceptance:**
  - Interactable SHALL register its cell(s) with an `interaction_id`, optional `dialogue_id`, and placeholder `lines`.
  - *(spec v2)* Interactable SHALL support a moving owner. With an option such as `follow_owner_cell = true`, its cell is the parent actor's current grid cell (from its GridMover / WorldGrid occupancy), not a fixed registered cell. Facing an NPC after it has moved targets the NPC at its new cell.
  - WHEN the player presses `interact` while facing an Interactable's cell and input is unlocked, `Events.interaction_requested(target)` SHALL fire and the target's lines SHALL display.
  - `UI.say(speaker, text)` SHALL show a bottom panel with a speaker name. `interact`/`confirm` SHALL advance. Closing after the last line SHALL emit `dialogue_ended`. Input SHALL be locked from open to close.
  - `await UI.choose(options)` SHALL list options selectable via 1–4 or arrows + Enter and return the chosen index. `cancel` SHALL return -1 when the caller allows it.
  - `UI.bubble(node, text, secs)` and `UI.toast(text, secs)` SHALL show placeholder text and auto-hide.
  - *(spec v2)* `UI.bubble` SHALL track `node` as it moves, so it stays anchored above the node each frame, and SHALL be non-blocking: no input lock pushed. It SHALL hide early if the node is freed. NPC-initiated greetings use bubbles.
  - One Interactable SHALL exist in each graybox scene (house: food bowl placeholder lines; outside: a sign).
- **Tests:** facade line-queue/advance logic, choice index mapping, lock pushed and popped around a dialogue, *(spec v2)* moving-owner Interactable resolving its new cell after the owner steps, and bubble pushing no input lock.
- **Status:** done (a68d187). UI facade is lazy (builds on first use). E is a key event in `_unhandled_input`. UI consumes its keys in `_input`. Dialogue-lane seam: `UI.set_dialogue_handler`. Bubbles are children of their node (D-025).

### T12 — Main boot scene + debug quick-start + F3 overlay
- **Goal:** Run the project and you're playing in the house.
- **Depends on:** T5, T9, T10, T11
- **Files (expected):** `scenes/main/main.tscn` (fills in T1's empty scene), `scripts/core/main.gd`, `scripts/core/debug_overlay.gd`. No `project.godot` edit, because T1 already set the main scene (D-008).
- **Acceptance:**
  - WHEN the project runs, main SHALL call `GameState.new_game` with a default profile (preset 0, name "Sam" — not "Alex", which spec v2 uses for a pedestrian NPC) and default puppy (first breed/fur, temperament curious, name "Biscuit"), then `SceneRouter.go_to("house", "start")`.
  - WHEN F3 is pressed, an overlay SHALL toggle showing scene id, player cell, facing, input-lock reasons, and puppy stats.
  - The boot smoke command SHALL exit 0 with no `ERROR` lines, and the full test suite SHALL pass.
  - Manual: walk, collide, puppy follows, E on bowl shows dialogue, door → neighborhood → door → house.
- **Tests:** boot smoke + full suite (manual play check listed in handoff).
- **Status:** done (cfba638). Boots main → house (Sam/Biscuit from ContentDB). F3 overlay on layer 50. Automated walkthrough in tests/core/test_main_boot.gd. 194 tests. The 8-item manual play checklist goes to the handoff (D-026).

### T13 — Design docs + ADRs
- **Goal:** Handoff deliverables 1–3 and 6, plus recorded decisions.
- **Depends on:** T12
- **Files (expected):** `docs/technical-design.md`, `docs/visual-direction.md`, `docs/mvp-plan.md`, updates to `docs/DECISIONS.md` / `OPEN_QUESTIONS.md` / `DEV_STATUS.md` (and `GAME_DESIGN.md` only if a citation is wrong; never its gameplay), `docs/adr/0001-engine-godot-gdscript.md`, `0002-pure-grid-movement.md`, `0003-json-content-data.md`, `0004-lanes-and-worktrees.md`.
- **Acceptance:**
  - Technical design SHALL cover the engine comparison (Godot vs Phaser+TS vs Unity 2D), the module map matching the actual code, scene organization, and data flow.
  - *(spec v2)* Technical design SHALL map each spec 03 §11 "manager" to where it will live (GameState slots plus npc/dialogue lane modules, with no new autoloads).
  - Visual direction SHALL specify 480×270 base and integer scaling, 16px tiles, 16×32 humans, 16×16 dogs, the sprite-sheet contract (rows down/left/right/up, frame counts), import/filter conventions, camera behavior, dialogue UI style, home-vs-outdoor detail density, and the placeholder strategy.
  - *(sync docs, replaces the planned decision log)* `docs/DECISIONS.md` SHALL cover every technical decision the build made, including every **Spec v2 amendments** entry (already seeded as D-001–D-016 and A-001–A-005; T13 checks them against the code, adds any new ones, and corrects anything that changed). `docs/OPEN_QUESTIONS.md` SHALL include the spec 03 questions (relationship formula, puppy familiarity, dialogue-variant priority, NPC-memory reset/inspect for testing; already seeded as OQ-G7–G9, OQ-D2) and any the build raised. `docs/DEV_STATUS.md` SHALL describe the foundation as built: functionality, architecture matching the code, test commands and counts, and how to run. `docs/decision-log.md` stays a pointer.
  - The MVP plan SHALL list lane milestones in order with dependencies, consistent with the DEV_STATUS milestone table.
  - *(spec v2)* The MVP plan SHALL add spec 03 §13 milestones in order: (1) NPC routines with one NPC, (2) persistent NPC memory + conditional repeat dialogue, (3) Emma + Cooper integration (repeat encounter acknowledges the first), (4) Mrs. Wilson pedestrian (Alex if time), (5) background residents.
- **Tests:** none (docs). Reviewed in the diff.
- **Status:** done (6c660ef). technical-design, visual-direction, mvp-plan, ADR 0000–0004. DECISIONS drift fixed, D-027 added. npc lane split: spec 03 M1–M2 before encounter-emma-cooper, M3–M5 after (D-016).

### T14 — Workflow docs
- **Goal:** Everything a lane chat needs to start on day one.
- **Depends on:** T13
- **Files (expected):** `docs/workflow/lanes.md`, `docs/workflow/lane-prompts.md`, `CLAUDE.md` (extend the existing file from `main`), `README.md` (extend), `docs/lanes/.gitkeep`.
- **Acceptance:**
  - lanes.md SHALL contain the ownership table, merge-hygiene rules, contract-change protocol, and the core API summary (Events signals, GameState, PuppyState, WorldGrid, GridMover, Interactable, UI facade, SceneRouter) matching the code.
  - *(spec v2)* The ownership table SHALL add an `npc` lane owning `scripts/npc/` and `data/npcs/` (NPC routines, memory, interaction). It depends on `dialogue-m1` and precedes `encounter-emma-cooper`. The contract summary SHALL include `GameState.npcs`, `GameState.world_phase`, `Events.world_phase_changed`, `Events.npc_event_recorded`, `GridMover.try_step`, leader/follower trail-follow, moving-owner Interactable, and tracking `UI.bubble`.
  - lane-prompts.md SHALL contain the shared preamble and prompts for world, puppy, dialogue, npc *(spec v2)*, encounter, opening, art, and integrator, matching the approved plan. The npc prompt SHALL cite spec 03 and its out-of-scope list (§15).
  - CLAUDE.md SHALL give the Godot binary path, test and smoke commands, conventions, and pointers to specs and lanes.md. It SHALL keep the existing **Sync docs** and **Git and GitHub** sections unchanged in meaning. README SHALL give run instructions, keeping its existing docs index and clone-setup sections.
  - lane-prompts.md's shared preamble SHALL tell every lane to follow CLAUDE.md's sync-doc rules (update DECISIONS/OPEN_QUESTIONS on its branch, DEV_STATUS before `/ship`) and say that `GAME_DESIGN.md` is design-team-owned. Lane notes in `docs/lanes/<lane>.md` feed into DECISIONS.md at merge.
- **Tests:** none (docs).
- **Status:** done (d4fbbb9). lanes.md, lane-prompts.md (deviations from the plan are listed at its end), CLAUDE.md and README extended, D-028.

### T15 — QA fix: safe spawns and a crash-free registry loader
- **Goal:** Fix the Codex QA blocker (`qa.md`, f6528ae) and the related loader crash before lanes build on `SceneRouter`.
- **Depends on:** T9, T12
- **Files (expected):** `scripts/core/scene_router.gd`, `tests/core/test_scene_router.gd`, test fixtures under `tests/fixtures/` as needed.
- **Acceptance:**
  - `go_to` SHALL check, before fading or touching the current world, that the resolved spawn cell is in bounds and not solid in the new world's grid. If not, it SHALL log an error naming scene, spawn and cell, free the new world, and return false. The current world, player position, persistent actors and input locks SHALL be unchanged.
  - If player `setup` still fails inside `_swap`, `go_to` SHALL NOT report success. It SHALL return false, release its `scene_transition` lock, end the fade (alpha 0) and leave `is_transitioning()` false.
  - `load_registry` SHALL NOT throw on a non-string `facing`, spawn id or door field (number, bool, null, array). It SHALL record an error naming the file and record, and the registry SHALL still be fully validated (no half-load).
  - The `go_to` header comment SHALL list the new failure case.
  - Existing tests keep passing. The boot smoke stays clean.
- **Tests:** a solid-spawn transition test (returns false, old world and player cell intact, no lock held). A non-string-`facing` registry test (no script error, error recorded, other scenes still loaded and validated).
- **Status:** done (b9e3d6f). Spawn cell checked (bounds + solid) before any change; failed player setup returns false with lock and fade released; non-string registry fields reported, never thrown. 3 tests (197 total). Not covered by T15: walkability in resolve_spawn/_validate_scene, double error for a bad field (type error then validation error).

### T16 — QA round 2 fix: transactional scene swap
- **Goal:** Fix the Codex round 2 blocker (`qa.md`, 882ac79). A player `setup` failure after the swap must not strand the player.
- **Depends on:** T15
- **Implementer:** Codex (`codex exec -m gpt-6-sol -s workspace-write`), at the owner's request. The coordinator verifies and commits.
- **Files (expected):** `scripts/core/scene_router.gd`, `tests/core/test_scene_router.gd`, new fixtures under `tests/fixtures/`.
- **Acceptance:**
  - The old world SHALL stay alive until the player is placed in the new one. If the player's `setup` fails, `go_to` SHALL remove and free the new world, put the old world back where it was, and restore the player to its previous cell and facing on the old grid (occupying it). It SHALL put the persistent actors back into the old world's `Actors` on their previous cells, restore the current scene id, the doors and the camera follow/limits, and return false. It SHALL NOT emit `scene_changed`. The lock is popped, the fade is cleared and `is_transitioning()` is false.
  - The first-ever `go_to` (no old world) that fails setup SHALL leave no world, free the new one, and return false without throwing.
  - On success, behaviour is unchanged: the old world is freed, `scene_changed` fires before the fade-in, and all existing tests pass.
  - The header and `go_to` comments SHALL describe the rollback.
- **Tests:** a real-content case, a world whose own node (an Interactable or another grid occupant) claims a spawn cell on `_ready`. Expect: false, old world current and in the tree, player on its old cell and occupying the old grid, a follow-up `try_step` works, puppy/persistent actor back on its cell, no `scene_changed`, not locked or transitioning. The first-call failure case. The existing `RefusingPlayer` test updated to the rollback expectations.
- **Status:** done (1fb3e38). Implemented by Codex, verified by the coordinator. Swap is transactional: old world kept until the player is placed, full rollback on failure (world, player, persistent actors, doors, camera, scene id). Tests: a real _ready occupant on the spawn, a first-call failure, the T15 refusing-player test updated. 199 total.

## Spec v2 amendments (2026-11-05)

Source: `docs/specs/03-npc-memory-routines.md` (design update v2, approved). All changes are additive, and no task was built when they were made. Each entry is now recorded in `docs/DECISIONS.md` on `main` (D-004, D-012, D-013, D-016). T13 checks them against the code.

| # | Task | Change | Why |
|---|------|--------|-----|
| A1 | T1, T2 | No new autoloads for spec 03 §11 managers. The four stay the only autoloads, and the T2 config test enforces it. Add `data/npcs/` and `scripts/npc/`. | Lanes never edit `project.godot`. Manager state lives in GameState. |
| A2 | T4 | `GameState.npcs: Dictionary` and `GameState.world_phase: String` (default `FIRST_EXIT`). Both round-trip and reset in `new_game`. New signals `Events.world_phase_changed(phase)` and `Events.npc_event_recorded(npc_id, tag)`. Slots and signals only, no logic. | Spec 03 §4, §12. Freezes the contract now. The npc lane owns the record shape. `record_encounter` double-record refusal already covers §4/§14 "no stat farming". |
| A3 | T7 | `GridMover.try_step(dir) -> bool`. Input reading and the lock check move to `player_controller`. Blocked = face only, never push. | Spec 03 §6. NPCs move by code and must not freeze on player input locks. |
| A4 | T10 | Trail-follow generalized to leader/follower. | Spec 03 §2/§14: NPC dogs on leash (Emma → Cooper) reuse it. |
| A5 | T11 | Interactable can derive its cell from a moving owner. `UI.bubble` tracks its node and is non-blocking. | Spec 03 §7: moving NPCs, NPC-initiated non-blocking greetings. |
| A6 | T12 | Default player name "Sam" instead of "Alex". | Spec 03 §2 adds a pedestrian NPC named Alex. |
| A7 | T8 | (Optional) leave room for bench, park entrance, porch with plants, path loop. | Spec 03 §2 routine locations. |
| A8 | T13 | Spec 03 milestones in the MVP plan. Four new open questions in the decision log. Spec 03 managers mapped in the technical design. | Spec 03 §5, §8, §13, §14. |
| A9 | T14 | New `npc` lane (after `dialogue-m1`, before `encounter-emma-cooper`) with its prompt. Contract summary includes the A2–A5 APIs. | Spec 03 needs an owner for routines, memory, and interaction. |

## Sync-docs amendments (2026-11-05)

| # | Task | Change | Why |
|---|------|--------|-----|
| B1 | T1, T12 | T1 adds an empty `scenes/main/main.tscn` + `run/main_scene`. T12 fills the scene and doesn't edit `project.godot`. | Headless `--quit` hangs without a main scene (D-008). |
| B2 | T13 | Write into the four sync docs instead of a new `decision-log.md` (now a pointer). | Owner's GitHub sync with the design conversation (D-009, D-010). |
| B3 | T14 | Extend the `CLAUDE.md` and `README.md` already on `main` rather than creating them. Lane preamble carries the sync-doc rules. | They now exist on `main` with project-wide rules. |

Assumption to log: GameState never emits `world_phase_changed` or `npc_event_recorded` in foundation. The npc lane adds the setters that emit them.
