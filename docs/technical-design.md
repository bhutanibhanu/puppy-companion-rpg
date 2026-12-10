# Technical design

_Describes `main`: foundation (PR #1) plus dialogue-m1 (PR #2, §3 dialogue rows),
puppy-m1 (PR #3: the dog controller, brain and behavior data rows) and world-m1 (PR #4: the
layouts, markers, Interactables and camera focus rows). Last updated 2026-11-11._

Spec 01 §9 deliverable 1. It describes the code as it is. Decisions are cited by id
(`D-0xx`, `A-00x`) from [`DECISIONS.md`](DECISIONS.md), and spec sections as `01 §6`
(`specs/01-technical-handoff.md` section 6). The ADRs in [`adr/`](adr/) record the four big
calls. Lane ownership is set in `docs/workflow/lanes.md` (foundation T14). The "proposed
owner" column below is input to it, and `lanes.md` is authoritative.

## 1. Engine choice (01 §6 Task A)

Chosen: **Godot 4.7.2 stable, GDScript only, GL Compatibility renderer** (D-001, D-007,
[ADR-0001](adr/0001-engine-godot-gdscript.md)).

| Criterion (01 §6 Task A) | Godot 4 (GDScript) | Phaser 3 + TypeScript | Unity 2D (C#) |
|---|---|---|---|
| 2D pixel-art suitability | Integer stretch, Nearest filter and 2D pixel snap are project settings. | Good: `pixelArt: true`, integer zoom by config. | Good, with extra setup: Pixel Perfect Camera, per-texture import settings. |
| Grid movement + tilemaps | `TileMapLayer` with per-tile custom data (used for `solid`). Grid logic is plain code. | No built-in editor. Maps come from Tiled (JSON). Grid logic is plain code. | Tilemap + Tile Palette. Grid logic is plain code. |
| Scene management | Scenes are text `.tscn` files and nest. Autoloads cover cross-scene state. | Scene objects in code. No visual composition. | Scenes + prefabs. Scene files are YAML and merge badly. |
| Dialogue | Control nodes + themes. No built-in dialogue system (none of the three has one). | DOM or canvas text, hand-built. | uGUI/UI Toolkit, hand-built or a store asset. |
| Animation workflows | AnimationPlayer / AnimatedSprite2D, editable in the editor. | Sprite-sheet animations in code. | Animator state machines (heavy for 4-direction walk cycles). |
| Iteration speed | Fast startup and no compile step. A headless CLI runs scripts and tests. | Fast (browser reload), but no editor for layout. | Slow domain reloads and compile steps. A large editor. |
| Student-project complexity | Low. One small binary, one language. | Medium. Bundler, Tiled, and hand-rolled tools. | High for this scope. |
| Export / distribution | One-click desktop and web exports. **Web requires the Compatibility renderer, and C# projects cannot export to web in Godot 4** (Godot 4.7 docs), so GDScript only. | Web native. Desktop needs a wrapper (Electron/Tauri). | Desktop is good. WebGL builds are large and slow to load. |
| Maintainability | Text scenes diff well. Small API surface. | Plain TS diffs well. No scene files. | Binary-ish assets, meta files, version churn. |

The handoff prefers Godot (01 §6 Task A), and nothing above is a strong reason to move
away from it. Rejected options and trade-offs: [ADR-0001](adr/0001-engine-godot-gdscript.md).

**Project settings that matter** (`project.godot`, enforced by `tests/core/test_project_config.gd`):
viewport 480×270, window override 1440×810, `stretch/mode="viewport"`,
`stretch/aspect="expand"` (the view can grow past 480×270, D-037), `stretch/scale_mode="integer"`, `default_texture_filter=0` (Nearest), 2D transform and
vertex snapping on, `rendering_method` (and `.mobile`) `gl_compatibility`,
`run/main_scene="res://scenes/main/main.tscn"` (D-006, D-007, D-008). Input actions:
`move_up/down/left/right` (WASD + arrows), `interact` (E), `observe` (Q), `actions` (Space),
`cancel` (Esc), `confirm` (Enter, keypad Enter), `choice_1`..`choice_4` (1–4), `debug_overlay` (F3).

## 2. Principles the code follows

- **Exactly four autoloads, in this order:** `Events`, `GameState`, `SceneRouter`, `UI` (D-004).
  A config test fails if a lane adds one. Lanes never edit `project.godot`.
- **Pure grid, no physics** (D-002). Actors are `Node2D`s. A `GridMover` component reserves
  the target cell in the scene's `WorldGrid`, then tweens. Blocked = turn only, never push.
- **Logic in `RefCounted`, nodes thin** (D-014). Pure static decision functions
  (`GridMover.decide_step`, `TrailFollow.trail_target`, `FollowCamera.compute_limits`,
  `DebugOverlay.build_text`, `Main.build_defaults`, `UI.ChoiceState`) are tested without timing.
- **Deterministic, no RNG** in any script (D-014).
- **Data in JSON** (D-003). Loaders never crash. They `push_error` and keep messages in
  `get_errors()` (D-027).
- **No `class_name`.** Scripts reference each other by `preload` path, and a script refers
  to its own type with `const Self := preload(...)` (D-017).
- **Idle until used.** `SceneRouter` and `UI` create nothing at boot. Their nodes appear on
  first use (D-023, D-025), so tests can drive fresh instances.

## 3. Module map (matches the code)

API lists are brief. Each script's header comment is the full contract. "Lane" = proposed
owner (see the note at the top).

### 3.1 Autoloads (`scripts/core/`)

| Script | Responsibility | Public API (brief) | Lane |
|---|---|---|---|
| `events.gd` (`Events`) | Cross-lane signal bus. Signals only. | `interaction_requested(target)`, `dialogue_started(id)`, `dialogue_ended(id)`, `puppy_stat_changed(stat, old, new)`, `player_moved(cell)`, `observe_requested`, `scene_changed(scene_id)`, `input_lock_changed(locked)`, `world_phase_changed(phase)`, `npc_event_recorded(npc_id, tag)`. The last two are declared, never emitted (A-001). `observe_requested` is declared, not yet emitted. | core |
| `game_state.gd` (`GameState`) | Single owner of session state, the input lock, and the save shape. | `player`, `puppy` (setter rewires stat forwarding), `flags`, `encounters`, `npcs`, `world_phase`, `WORLD_PHASES`, `new_game(profile, puppy)`, `set_flag/get_flag`, `record_encounter(id, outcome) -> bool` (refuses a completed id), `is_encounter_completed`, `get_encounter`, `push_input_lock(reason)` / `pop_input_lock(reason)` / `is_input_locked()` / `get_input_lock_reasons()` (a set of reasons, D-018), `to_dict()` / `from_dict()`. | core |
| `scene_router.gd` (`SceneRouter`) | Scene registry, world swaps, fades, spawns, doors, persistent player, camera. | `go_to(scene_id, spawn_id)` (coroutine, returns bool), `load_registry(path)`, `get_errors()`, `has_scene`, `get_scene_ids`, `get_scene_path`, `get_spawn_ids`, `has_spawn`, `get_spawn_facing`, `get_doors`, `resolve_spawn`, `set_world_parent` / `get_world_parent`, `get_world`, `get_current_scene_id`, `is_transitioning`, `get_player` / `set_player`, `add_persistent_actor` / `remove_persistent_actor` / `get_persistent_actors`, `get_camera`, `get_fade_alpha`, `fade_time` (0.25 s), `FADE_LAYER` (100), `LOCK_REASON` (`"scene_transition"`). | core (registry data: world) |
| `ui.gd` (`UI`) | UI facade: dialogue lines, choices, bubbles, toasts, dialogue-lane seam. Reads its keys in `_input` and consumes them. | `await say(speaker, text, id)`, `await say_lines(speaker, lines, id)`, `advance()`, `await choose(options, allow_cancel) -> int`, `bubble(node, text, secs)`, `toast(text, secs)`, `await play_dialogue(dialogue_id, speaker, lines, fallback_id, source)`, `set_dialogue_handler(callable)` / `clear_dialogue_handler()` / `has_dialogue_handler()`, queries (`is_dialogue_open`, `is_choice_open`, `get_current_line`, `get_dialogue_id`, `get_queue_size`, `get_choice_options`, `get_choice_cursor`, `is_toast_visible`, `get_toast_text`, `get_bubble`, `get_dialogue_box`, `is_built`), inner pure classes `DialogueQueue`, `ChoiceState`. Lock reasons `"dialogue"`, `"choice"`. `UI_LAYER` = 10. | core facade (dialogue lane plugs in) |

### 3.2 Core classes and nodes (`scripts/core/`)

| Script | Kind | Responsibility | Public API (brief) | Lane |
|---|---|---|---|---|
| `player_profile.gd` | RefCounted | Cosmetic player profile. | `name`, `preset_id`, `top_color`, `bottom_color` (`#rrggbb`), `to_dict/from_dict`. | core |
| `puppy_state.gd` | RefCounted | Central puppy state (01 §2C): identity, five float stats, health. | `from_balance(path)`, `apply(deltas) -> {stat: change}`, `set_stat`, `get_stat/get_min/get_max`, signal `stat_changed(stat, old, new)`, `Health {HEALTHY, INJURED}`, `STATS`, `to_dict/from_dict`. | core (numbers: design team, A-002) |
| `content_db.gd` | RefCounted | Task E content loader + validation (D-019). Callers hold the instance. | `load_default()`, `load_files(...)`, `get_errors()`, `list_breeds`, `get_breed`, `get_fur(breed_id, fur_id)`, `list_temperaments`, `get_temperament`, `list_presets`, `get_preset`, `get_clothing_palette`. | core |
| `world_grid.gd` | RefCounted | Cells, solidity, occupancy for one world scene (D-020). | `TILE_SIZE` 16, `cell_to_world` (cell center), `world_to_cell`, `neighbors4` (up, down, left, right), `manhattan`, `chebyshev`, `from_cells`, `from_tile_layer`, `in_bounds`, `is_solid`, `is_blocked(cell, ignore_actor)`, `occupy`, `vacate`, `move_occupant`, `swap_occupants`, `get_occupant`, `has_actor`, `get_cell`, `NO_CELL`. | core |
| `grid_mover.gd` | Node component | Moves its parent `Node2D` one cell at a time. Reads no input and no locks (D-012, D-021). | `setup(grid, cell, facing)`, `try_step(dir) -> bool`, `place(cell, facing)`, `release()`, `is_moving()`, `get_grid()`, `can_swap_into`, static `decide_step` / `is_direction`, signals `step_started(from, to)`, `step_finished(cell)`, `facing_changed(dir)`, `step_time` (0.15 s), `cell`, `facing`, `swap_partner`. | core |
| `direction_input.gd` | RefCounted | Held-key resolution: most recently pressed held key wins. | `press`, `release`, `set_held`, `clear`, `current()`. | core |
| `player_controller.gd` | Node2D (player root) | Polls `move_*` every `_process`, honours the lock, chains held steps, handles the `interact` key event. | `setup(grid, cell, facing)`, `get_mover()`, `try_move(held)`, `try_interact() -> Node`, `poll_input()`, static `should_step`, `indicator_center`. Emits `Events.player_moved`, `Events.interaction_requested`. | core |
| `follow_camera.gd` | Camera2D | World camera, a child of the followed node, clamped by Camera2D limits (D-023). | `follow(target)`, `get_target()`, `set_map_rect(rect)`, `refresh()` (call after changing `zoom`), `get_view_size()`, static `compute_limits`, `compute_position`, `compute_snap_offset`, `compute_bias`, `SNAP_BIAS`, `map_rect`. Recomputes its limits on its viewport's `size_changed` (window resize, fullscreen; D-037) without making itself current. Owns its Camera2D `offset`: 1/64 viewport px on an odd-sized view axis while it is clamped, so the clamped origin never rounds a pixel off (the fullscreen south-edge shake, D-180); 0 on a free axis and on even axes (`compute_bias`). | core (zoom use: world/encounter) |
| `window_fit.gd` | RefCounted (static) | Boot-time window size: the largest whole multiple of the base that fits the screen (D-037). | static `best_scale(base, usable, fraction)`, `plan(current, configured, usable, base, units_per_pixel = 1)`, `units_per_pixel(screen)` (whole real pixels on mixed-DPI macOS), `base_size()`, `configured_size()`, `opted_out(user_args)` / `NO_FIT_ARG` (`--no-window-fit`), `fit(window)` (returns the scale, 0 when skipped: the opt-out flag, headless, editor-embedded, movie, non-windowed, a size the run chose, a screen too small for 1×). `FRACTION` 0.9. | core |
| `interactable.gd` | Node | Something to face and press E on. Plays its dialogue through the UI facade (D-025). | Exports `interaction_id`, `dialogue_id`, `speaker`, `lines`, `marker`, `cells`, `follow_owner_cell`. `ui` (injectable), `get_cells()`, `has_cell`, `get_dialogue_key`, `is_busy`, `interact()`, static `world_of(node)`, `find_at(world, cell)`. Group `interactables`. | core |
| `main.gd` | Node (`Main` root) | Debug quick-start boot (D-026). | `router` (injectable), signal `booted(ok)`, `get_router`, `get_world_host`, `get_puppy`, `get_overlay`, `is_booted`, static `build_defaults(db)`, `PLAYER_NAME` "Sam", `PUPPY_NAME` "Biscuit", `TEMPERAMENT_ID` "curious", `START_SCENE` "house", `START_SPAWN` "start", `get_dialogue_director()`, `get_npc_director()`, `get_encounter_director()`. `_ready()` first calls `WindowFit.fit(get_window())` (D-037), then installs the dialogue lane's `DialogueDirector` child via `_install_dialogue()` (D-031) and the npc lane's `NpcDirector` child via `_install_npcs()` (D-039), then the encounter lane's `EncounterDirector` child via `_install_encounters()` (D-052, planned), all before the first `go_to`. | opening lane replaces `_ready()` (keeps the `WindowFit.fit` call first, then `_install_dialogue()`, `_install_npcs()` and `_install_encounters()` in that order before the first `go_to`) |
| `debug_overlay.gd` | CanvasLayer (layer 50) | F3 overlay: scene, player cell/facing, locks, dialogue/choice state, puppy identity/stats/cell (D-026). | `router`, `puppy`, `ui` (injectable), `toggle()`, `refresh()`, `get_text()`, `snapshot()`, static `build_text(snap)`, `facing_name(dir)`. | core |

### 3.3 Lane modules

| Path | Kind | Responsibility | Public API (brief) | Lane |
|---|---|---|---|---|
| `scripts/world/world_map.gd` | Node2D (world root) | Loads its ASCII map, builds the runtime TileSet into `Tiles`, creates the scene's WorldGrid (D-022). | Exports `scene_id`, `map_path`. `get_grid()`, `get_map()`, `get_markers()`, `get_marker_cells(name)`, `get_marker_cell(name)`, `get_map_rect()`, `get_map_pixel_rect()`, `get_tile_layer()`. Works before entering the tree. | world |
| `scripts/world/ascii_map.gd` | RefCounted | Parses + validates `data/maps/*.json` (legend + rows) and fills a TileMapLayer. | `load_file`, `from_data`, `get_errors`, `is_valid`, `get_size`, `get_rect`, `get_rows`, `has_cell`, `get_char`, `get_tile_id`, `is_solid`, `is_walkable`, `get_legend`, `get_cells_by_char`, `get_marker_cells`, `get_marker_cell`, `has_marker`, `get_markers`, `apply_to(layer)`. | world |
| `scripts/world/placeholder_tileset.gd` | RefCounted (static) | The one tile table (`TILES`: id, area, color, solid) and the runtime TileSet builder. | `TILES`, `SOURCE_ID` 0, `tile_ids`, `has_tile`, `atlas_coords`, `tile_id_at`, `is_solid`, `color_of`, `make_atlas_image`, `build()`. | world now. Art replaces it. |
| `scripts/world/door.gd` | Node (group `doors`) | Door cells → `router.go_to(to_scene, to_spawn)`. Created only by SceneRouter from `data/scenes.json` (D-023). | `marker`, `cells`, `to_scene`, `to_spawn`, `trigger` (`step`/`interact`), `router`, `is_interact_trigger`, `has_cell`, `can_fire`, `open`, `TRIGGERS`. | world |
| `scripts/world/camera_framing.gd` | RefCounted (static) | Pure framing math for the encounter camera (world-m1 T7, D-036). | `MAX_ZOOM` (3), `bounds_of(points)`, `center_of(points)` (bounding-box center, `Vector2.round()`), `is_valid_zoom(z)` (int 1..3 only), `fits(points, view, zoom, margin)`, `best_zoom(points, view, max_zoom, margin)`. | world |
| `scripts/world/camera_focus.gd` | Node (added by the encounter lane to its own nodes) | Frames several targets with an optional integer zoom and hands the camera back (world-m1 T8, D-036). Drives the core FollowCamera through `follow` / `zoom` / `refresh()`. | `router` (injectable, null = autoload), `focus(targets, zoom = 1) -> bool` (Node2D targets tracked live and/or Vector2 points; zoom a Variant so 2.0 is refused), `release()` (idempotent; also on `Events.scene_changed` and `_exit_tree`), `is_focused`, `get_zoom`, `get_center`, `get_anchor`, `ANCHOR_NAME`. The anchor is a `top_level` child of the persistent player. | world (used by encounter) |
| `scripts/world/discovery.gd` | Node (Interactable subclass by path; group `discovery` set in the scene) | One discovery on the walk (world-m2, D-070): plays its dialogue, then sets the once-only flag `walk.discovered.<id>`; draws the animal and its shadow under the world's `Actors` (`Idle_South`, 8 frames at 83 ms). Calls nothing on the puppy. | `discovery_id`, `sheet_name`, `state` (injectable), `auto_tick`, `tick(dt)`, `flag_name()`, `is_discovered()`, `has_sprites()`, `get_body_sprite`, `get_shadow_sprite`, `get_frame_index`, `get_errors`, `await interact()`. | world |
| `scripts/world/park_arrival.gd` | Node (in `neighborhood.tscn`) | The park-arrival moment (world-m2, D-071): pending on a step onto `area:park_arrival`, plays once (`walk.arrived_park`, set before the dialogue) when no input lock, open dialogue or active encounter holds, cancels if the player leaves the park. | `marker`, `dialogue_id`, `lines`, `state` / `ui` / `encounter_director` (injectable), `auto_tick`, `tick(dt)`, `is_pending`, `is_playing`, `has_arrived`, `is_safe`, `get_errors`. | world |
| `scripts/world/park_region.gd` | RefCounted (static, pure) | The park's interior as a flood fill from `waypoint:park_entrance` with the gate cells as walls (world-m2). | `interior(grid, start, gate_cells)`, `contains(interior, gate_cells, cell)`. | world |
| `scripts/puppy/trail_follow.gd` | RefCounted | Generic leader/follower trail-follow with leash snap and swap (D-024). Knows nothing of the player. | `bind(leader, follower)`, `unbind`, `is_bound`, `get_leader`, `get_follower`, `get_trail`, `reset`, `leader_anchor`, `is_follower_placed`, `update`, `place_near_leader`, `leash_max`, `excluded_cells`, `bridge_lost_trail` (opt-in walk-back to a lost trail). Static `record_step`, `clean_trail`, `trail_target`, `is_trail_lost`, `bridge_cell`, `bridge_path`, `needs_snap`, `adjacent_order`, `choose_adjacent`, `choose_nearby`, `distance`, `is_adjacent`. | puppy (npc lane reuses it for dogs on leash) |
| `scripts/puppy/dog_controller.gd` | Node2D (dog root, `scenes/actors/dog/dog.tscn`) | The dog actor (puppy-m1, D-033): wires TrailFollow (`bridge_lost_trail` on) to a leader, runs the PuppyBrain each frame and carries out its actions (sniff step, turn, hop, emote). The player's puppy reads `GameState.puppy`; an NPC dog uses `configure()` and never touches GameState. Externally drivable hooks for the encounter/npc lanes. Notice and arrival reactions (A-013). | `follow` (TrailFollow), `brain`, `data`, `dog_name`, `npc_mode`, `auto_tick`, signal `behavior_changed(old, new)`, `attach_to_player(router)`, `detach_from_player`, `follow_player`, `setup_follow(leader, grid, cell, facing)`, `refresh_color(db)` (also name + temperament), `apply_temperament(id, db)`, `configure(name, temperament_id, color, db)`, `tick(dt)`, `get_state`, `get_emote_text`, `describe()`, hooks `hold`, `is_held`, `approach(cell)`, `retreat(cell)`, `release`, `react(kind)`, `get_mover`, `get_body`, static `read_leash_max`, `fur_color`, `door_cells`, `facing_toward`, `target_cells`. **puppy-m2 (additive, D-063 to D-068, planned until the merge):** needs conditions from `PuppyNeeds` (stressed stays close with `...`, tired lies down), walking Energy outdoors, kneel to reassure, discovery investigation, recognition emote, poses, homecoming, the outdoor leash line, all suspended while the encounter is active. New members: signal `pose_changed(pose)`, `POSES`, exports `pose_cue_enabled` / `leash_line_enabled`, injectables `ui`, `state`, `memory`, `encounter_probe`, `leash_state`, `needs`, `get_pose`, `get_rest_toward`, `play_homecoming`, `kneel`, `get_kneel_cooldown`, `refresh_leash_line`, `get_leash_anchor`, `is_leash_line_visible`, static `recognition_subject`, constants `DISCOVERY_GROUP`, `BED_MARKER`, code-built children `PoseCue` and `LeashLine`. Every hold has one owner (`external`, `discovery`, `homecoming`, D-064). | puppy |
| `scripts/puppy/puppy_brain.gd` | RefCounted | Pure deterministic behavior FSM (D-033): base FOLLOW / IDLE / HELD plus a timed REACT overlay. `tick(dt, ctx)` returns actions. HELD beats every autonomous behavior. One handler per base state. | `State`, `configure(flavor, data)`, `tick(dt, ctx)`, `get_state`, `get_base_state`, signal `state_changed`, `sniff_result`, `react`, `hold`, `release`, `set_held_action`, `is_held`, `get_emote_kind`, `end_activity`, `get_activity`, `describe_key`, static `choose_sniff_cell`, `state_name`. puppy-m2 adds `set_conditions(stressed, tired)`, `is_stressed`, `is_tired`, `set_lie_down_after`, `get_lie_down_after`, the `lie_down` action and activity, static `choose_investigate_cell`. | puppy |
| `scripts/puppy/behavior_data.gd` | RefCounted | Loads `data/puppy/behavior.json` per D-027 (bad keys fall back to built-in defaults one by one) and validates temperament flavor values. | `load_default`, `load_file`, `get_errors`, `get_timing`, `get_emote`, `get_describe`, `describe(key, name)`, static `is_idle_action`, `is_emote_kind` (the original three kinds, unchanged), `flavor_idle_action`, `flavor_reaction_emote`. puppy-m2 adds `DOG_EMOTE_KINDS` / `is_dog_emote_kind` (plus `happy` and `sleepy`), `FLAVOR_EMOTE_KINDS` / `is_flavor_emote_kind`, `get_kneel_text(temperament_id, name)`, `get_kneel_cooling(temperament_id, name)`. | puppy |
| `scripts/puppy/puppy_needs.gd` | RefCounted (static, pure) | The puppy's needs rules (puppy-m2): stress and energy levels with hysteresis, walking cost, discovery plan, kneel relief, recognition emote, homecoming choice. All numbers come from `NeedsData`. | `update_levels`, `walk_cost`, `discovery_plan`, `kneel_relief`, `recognition`, `homecoming`. | puppy |
| `scripts/puppy/needs_data.gd` | RefCounted (D-027 loader) | Loads and validates `data/puppy/needs.json` (every number provisional, A-026). A bad key falls back to its default one by one. | `load_default`, `load_file`, `from_data`, `get_errors`, `get_threshold`, `get_energy`, `get_outdoor_scenes`, `get_discovery`, `get_watch_s`, `has_watch_s`, `get_watch_s_all`, `get_kneel`, `get_recognition`, `get_homecoming`, static `is_snake_case`. | puppy |
| `scripts/puppy/dog_path.gd` | RefCounted (static, pure) | Deterministic breadth-first path over `WorldGrid` cells for the homecoming walk. | `shortest_path(grid, from, goals, actor, avoid, max_steps)`. | puppy |
| `scripts/puppy/leash.gd` | RefCounted (static) | The leash helper (D-068, owner decision PD-4 Option A). The only writer of the Bool flag `leash.attached`, and `attach()` is refused unless `day1.has_leash` is true. opening-flow calls `attach()`, day-flow calls `detach()`. | `attach(state)`, `detach(state)`, `is_attached(state)`, `FLAG`, `COLLECTED_FLAG`. | puppy |
| `scripts/puppy/leash_line.gd` | Node2D (code-built child `LeashLine` of the player's puppy) | A thin line from the puppy to the player, visible only while attached and outdoors. A view only: following is unchanged. | `refresh`, `get_end`, `NODE_NAME`. Switch: `DogController.leash_line_enabled`. | puppy |
| `scripts/dialogue/dialogue_box.gd` | Control | Dialogue box view. Presentation only (01 §4). | `show_line(speaker, text)`, `hide_line`, `show_choices(options, cursor)`, `set_cursor`, `hide_choices`, queries (`is_line_visible`, `is_choices_visible`, `get_speaker_text`, `is_speaker_visible`, `get_body_text`, `get_option_texts`, `get_highlighted_index`). | dialogue |
| `scripts/dialogue/dialogue_rules.gd` | RefCounted | Condition/effect registry: validates, evaluates conditions, applies effects (D-030). Pure, deterministic. | `validate_condition`, `evaluate(cond, state)`, `validate_effect`, `apply(effect, state)`, `register_condition` / `register_effect` (npc-m2 extension point), `has_condition`, `has_effect`. | dialogue |
| `scripts/dialogue/dialogue_db.gd` | RefCounted | Loads + validates `data/dialogue/*.json` graphs; a dialogue with any error is skipped whole (D-027, D-030). | static `load_default`, `load_dir`, `load_files`, `from_data`; `has`, `get_dialogue`, `list_ids`, `get_source`, `get_errors`, `get_rules`. | dialogue |
| `scripts/dialogue/dialogue_runner.gd` | RefCounted | UI-free walker of one dialogue graph: variants, branches, choices, effects on injected state (D-030). | `new(db, state)`, `start(id)`, `advance`, `choose(i)`, `cancel`, `current`, `is_finished`, `is_choice`, `get_dialogue_id`, `get_trail`. | dialogue |
| `scripts/dialogue/dialogue_director.gd` | Node (child of Main) | Presents a runner through `UI.say` / `UI.choose` as the `UI.set_dialogue_handler` handler; installed by Main (D-030, D-031). | `ui`, `db`, `state` (injectable), `await handle(dialogue_id, source) -> bool`, `is_running`, `get_db` (lazy), `HANDLER_META`. | dialogue |
| `scripts/npc/grid_path.gd` | RefCounted (static) | Deterministic 4-direction BFS over a WorldGrid's static solidity with avoid cells (npc-m1). | `find_path(grid, from, to, avoid) -> Array[Vector2i]`, `is_walkable`. | npc |
| `scripts/npc/npc_db.gd` | RefCounted (D-027 loader) | Loads and validates `data/npcs/*.json`; resolves a route against a world marker-first (A-015). | `load_default`, `load_dir`, `load_files`, `from_data`, `get_errors`, `has`, `get_def`, `list_ids`, `list_for_scene`, static `resolve_route(def, world)`, `ROUTINE_DEFAULTS`, optional def key `step_time_s` (npc-m2). | npc |
| `scripts/npc/npc_routine.gd` | RefCounted (pure FSM) | Spec 03 §6 routine: IDLE / MOVING_TO_WAYPOINT / AMBIENT_ACTIVITY / NOTICING_PLAYER / INTERACTING / RETURNING_TO_ROUTINE, cooldown flag, greeting arming, blocked retry / re-plan / skip. | `setup(...)`, `tick(dt, ctx) -> actions` (`step` / `face` / `bubble`), `step_result(started)`, `get_state`, `is_on_cooldown`, `is_greeting_armed`, `start_cooldown()` (npc-m2: the 8 s starts at the greeting bubble). | npc |
| `scripts/npc/npc_actor.gd` (`scenes/actors/npc/npc.tscn`) | Node2D | Thin NPC actor: GridMover + Body + FacingIndicator + `follow_owner_cell` Interactable; runs the routine; re-registers on its grid after re-entering the tree (D-038, OQ-D13). | `configure(def, waypoints, avoid, start_index)`, `place_on(grid, cell, facing)`, `watch(player_mover)`, `ui`, `auto_tick` + `tick(dt)`, static `reserved_cells(world)`, `nearest_free_cell(...)`. Encounter additions (D-050, `planned` until the branch merges): `take_control()`, `release_control()`, `is_controlled()`, `control_step(dir)`, `control_face(dir)`, `set_talk_override(c)`, `clear_talk_override()`, `has_talk_override()`, `play_dialogue(...)` (returns when the override finishes or is cleared or replaced), signal `talk_override_ended` (internal). | npc |
| `scripts/npc/npc_director.gd` | Node (child of Main) | Spawns `data/npcs/` NPCs into the current world's `Actors` on its router's `scene_changed`; no duplicates, refuses blocked / door / spawn cells; installed by Main (D-039). | `router`, `ui`, `db` (injectable), `spawn_for(scene_id, world)`, `get_npcs`, `get_npc(id)`, `get_errors`. | npc |
| `scripts/npc/npc_memory.gd` | RefCounted | Per-NPC persistent memory in `GameState.npcs[id]` (npc-m2, D-044): met, interactions, completed event ids, relationship (Stranger to Acquaintance), tags, last outcome, concerns, raise-only puppy familiarity. Deterministic variant priority. Idempotent, all-or-nothing writes. | `record_met`, `record_interaction`, `acknowledge`, `raise_familiarity`, `select_variant`, reads (`get_record`, `has_met`, `has_tag`, `knows_puppy_name`, ...), `get_errors`. | npc |
| `scripts/npc/world_phase.gd` | RefCounted | The writer of `GameState.world_phase` (npc-m2, D-045). | `set_phase(phase) -> bool`, `get_errors`. | npc |
| `scripts/npc/npc_dialogue_rules.gd` | RefCounted (static) | Registers the `npc` condition and `npc_event` effect on a `DialogueRules` (npc-m2). Production wiring is `npc_memory_wiring.gd` (npc-m3). | `register(rules, memory) -> bool`. | npc |
| `scripts/npc/npc_companion.gd` | RefCounted (static) | An NPC's companion dog (npc-m3, S6): spawns the NPC-mode `DogController` named after the def's `companion`, beside the owner as her bound follower, one per world. Replaced the encounter's temporary spawner. | `spawn(world, owner, companion) -> Node`, `find(world, dog_name = "")`. | npc |
| `scripts/npc/companion_keeper.gd` | Node (child of the companion) | After a failed scene swap is rolled back, puts the companion back on the grid beside the owner as her follower. Moved from the encounter's `CooperKeeper`. | `static attach(dog, owner)`, `get_errors`. | npc |
| `scripts/npc/npc_encounter_memory.gd` | RefCounted (static) | S7 (npc-m3): maps a completed encounter's outcome and tags to one `NpcMemory.record_interaction` (tone, concern, familiarity per outcome; a recovered OVERWHELMED also sends `resolves`), idempotent by `event_id`. | `interaction_for(...)`, `sync(memory, state, npc_id, encounter_id)`, `tags_flag(id)`. | npc |
| `scripts/npc/npc_memory_wiring.gd` | Node (child of `NpcDirector`) | The production wiring (npc-m3): registers the `npc` rules, builds the dialogue DB from `data/dialogue/` plus `data/npcs/dialogue/`, records `met`, syncs the encounter, sets Emma's "Hi again!" bubble. Safe standalone. | `attach(director)`, `get_memory()`, `get_db()`. | npc |
| `scripts/npc/npc_petting.gd` | RefCounted | A neighbor's petting scene (npc-m4, D-160): loads `data/npcs/petting/<npc>.json` (D-027), `resolve` (pure: comfort from Stress and Confidence, emote by temperament), `perform` (record once through `NpcMemory`, reward only when the record is new) and `register` (the dialogue effect `npc_petting`). Mrs. Wilson's scene. | `load_default()`, `resolve(npc, choice, puppy)`, `perform(memory, state, npc, choice, presenter)`, static `register(rules, memory, petting, presenter)`. | npc |
| `scripts/npc/npc_conversation_gate.gd` | RefCounted | The NPC conversation gate (npc-m5, D-191): one per `NpcDirector` (`get_conversation_gate()`). `claim(npc_id)` answers GRANT/HOLD/FORFEIT for an ambient greeting from live state (dialogue or choice open, the dialogue/choice/encounter locks, busy or controlled NPCs, external `hold(owner)`/`release(owner)`, a 1.5 s grace window, 3 s spacing), `confirm`/`revoke` around `UI.bubble`, a `spent` set per approach, `conversation_began` to hush showing bystander bubbles. Reset on scene change, return to title and director exit. | `setup`, `claim`, `confirm`, `revoke`, `hold`, `release`, `get_holds`, `is_conversation_active`, `get_phase`, `refresh`, `tick`, `reset` | `scripts/npc/npc_routine.gd` (`Greet`) |
| `scripts/encounter/encounter_db.gd` | RefCounted (D-027 loader) | Loads and validates `data/encounters/emma_cooper/encounter.json` (ids, Cooper, cue and observation table, menus) and `tuning.json` (every number). A bad part is skipped, never crashes. | `load_default`, `load_files`, `from_data`, `get_errors`, `get_encounter_id`, `get_npc_id`, `get_dog`, `get_outcomes`, `get_tags`, `get_tuning(name)`, `has_tuning`, `get_consequence(outcome)`, `get_observations`, `get_cooper_states`, `get_puppy_tiers`, `get_distance_phrases`, `get_menus`. | encounter |
| `scripts/encounter/encounter_rules.gd` | RefCounted (static, pure) | Zones (Manhattan), the puppy's reaction tier, overwhelm pressure, Cooper's state machine, outcome, tags, consequences, and the once-only completion block `complete()` (the one function that writes to the `GameState` it is handed). | `distance`, `zone_of`, `tier_of`, `overwhelm_limit`, `add_pressure`, `puppy_reaction`, `cooper_can` / `cooper_next`, `decide_outcome`, `derive_tags`, `consequences`, `menu`, `complete`, `OUTCOME_*`, `COOPER_*`. | encounter |
| `scripts/encounter/stage.gd` | RefCounted (static, pure) | Staging search: where Emma walks (at most `walk_max` steps) so the dogs start apart, both have room, and the player can back away. | `find(grid, actors, tuning, doors, avoid) -> {emma_cell, path, cooper_start, axis, back_cells, retreat_path}` or `{}`. | encounter |
| `scripts/encounter/encounter_session.gd` | RefCounted (pure state machine) | Spec 02 §4 states plus SETUP and OBSERVING (D-047). Takes events, returns commands, decides pressure, outcome and tags. No node, no GameState, no RNG. | `handle(event) -> Array[Dictionary]`, `get_state`, `state_name`, `get_tier`, `get_cooper_state`, `is_resolved`. | encounter |
| `scripts/encounter/encounter_observe.gd` | RefCounted (static, pure) | Builds the Q lines from the cue table and what the dogs show now. Never calls `DogController.describe()` (D-057). | `observe(db, view) -> Array[String]`. | encounter |
| `scripts/encounter/encounter_talk.gd` | RefCounted (static) | Plays one dialogue of the encounter's own data through `UI.say` / `UI.choose` and returns the visited node ids. | `load_default_db`, `await play(ui, db, dialogue_id, state) -> Array[String]`. | encounter |
| `scripts/encounter/encounter_controller.gd` | Node (child of the director, outside the world) | Binds one session to the live Emma, Cooper, puppy and player. Conversation, staging, observing and greeting, actions, completion, locks, the no-swap guard, camera, one `teardown(reason)`. Owns no rules. | `setup(args) -> bool`, `get_session`, `is_active`, `is_busy`, `get_zone`, `request_menu()`, `observe_lines()`, `is_observing_allowed()`, `teardown(reason)`, signals `completed(id, outcome, tags)`, `teardown_done(reason)`. | encounter |
| `scripts/encounter/encounter_director.gd` | Node (child of Main, D-052) | On its router's scene swap builds the controller for Emma's world (Cooper is Emma's companion, spawned by the NpcDirector, npc-m3), forwards `completed`, rebuilds after a cancel or a failed swap. Owns Q (`observe`) and Space (`actions`) in `_unhandled_input`. | `router`, `ui`, `db`, `talk_db`, `npc_director`, `puppy`, `state` (injectable), `build_for_current_world()`, `get_controller`, `is_active`, `get_db`, `get_errors`, signal `encounter_completed(id, outcome, tags)`. | encounter |
| `scripts/encounter/encounter_test.gd` (`scenes/debug/encounter_test.tscn`) | Node (debug scene root) | Boots the real game, goes to the neighborhood, places the player beside Emma. Keys F6 temperament, F7 stat preset, F8 restart, F9 reload `tuning.json`. Not the main scene. | `boot()`, `cycle_temperament()`, `cycle_stats()`, `restart_encounter()`, `reload_tuning(path)`, `is_ready_to_play()`. | encounter |
| `scripts/menus/new_game.gd` | RefCounted (D-027 loader style) | Builds the player's profile and the puppy for a new game and assigns the temperament exactly once through an injected picker (D-084). Name rules. Contains no random call. | `NewGame.new(db)`, `create_profile`, `create_puppy`, `ensure_temperament`, `get_errors`, static `check_name`. | opening |
| `scripts/menus/opening_flow.gd` (+ `title_screen.gd`, `character_screen.gd`, `puppy_screen.gd`, `creation_screen.gd`, `creation_state.gd`, `preview.gd`, `menu_list.gd`, `menu_style.gd`) | Node (child of Main in MENU mode) and its screens | The real game's beginning: title, character and puppy creation (keyboard only, no temperament shown), then `begin_game`: new game, the house, the puppy placed by `FirstSpawn` and held, the intro, `game_started`. | see lanes.md §10 and each header | opening |
| `scripts/menus/first_spawn.gd`, `first_meeting.gd`, `home_progress.gd`, `home_gates.gd` | static helpers and a Node | The puppy's first cell (never the player's or the one above), the first-meeting target, what is missing before leaving (meet, food, leash), and the front-door gate on `Events.player_moved` (D-085). | see each header | opening |
| `scripts/audio/audio_director.gd` (+ `audio_catalog.gd`, `music_rules.gd`, `sfx_rules.gd`, `audio_levels.gd`, `volume_panel.gd`; data `data/audio/audio.json`, `default_bus_layout.tres`, `assets/audio/`) | Node (child of Main, `_install_audio()`, D-100) | Music and sound effects. Listens to Events, `Main.game_started`, the encounter director's `encounter_completed` and every `MenuList`; plays the loops with a crossfade on the `Music` bus and the sounds on the `SFX` bus (4 cue voices, 2 step voices); guards (armed, not paused, no transition, none after init or reset); loads, applies and saves the two levels. `VolumePanel` is the Settings screen. Catalog loader D-027 style. | `bind_main`, `bind_opening`, `arm`, `reset_session`, `get_level`, `set_level`, `play_menu_sound`, `get_play_log`, `bus_report`; `AudioLevels.db_for(level)`; `Main.get_audio_director()` | audio |
| `scripts/day/day_flow.gd` (+ `end_card.gd`, `outing.gd`, `reflection_sources.gd`, `reflection_rules.gd`, `day_data.gd`, `playtime_clock.gd`; data `data/day/day.json`) | Node (child of Main, `_install_day()`, MENU mode only, D-120) | The end of the walk. Watches `scene_changed`; on re-entering the house after the walk asks "Done with the walk for today?" (Yes or Not yet). Yes runs one sequence: sets world phase `RETURN_HOME`, detaches the leash, starts the homecoming, checks what the puppy really did, narrates it, builds the recorded-fact reflection (pages from `ReflectionRules.build_pages` plus a bounded four-line summary kept for `show_card`; reflection-m2) from authored templates, shows the end card (paged: `EndCard.set_pages`, then Thanks) ("Thanks for playing", "Back to the menu", "Quit") and records the playtime. Saves a stats snapshot at the first exit. Tick-driven (pause-safe). Returning to the title is a fresh session through `SceneRouter.reset_session` and `Main.return_to_title()` (D-127). | `Main.get_day_flow()`, `Main.request_return_to_title()`, signals `walk_started`, `finish_prompted`, `finish_confirmed`, `end_card_requested`, `walk_finished`, `Main.returning_to_title`, `Main.returned_to_title` | day |
| `scripts/menus/pause_menu.gd` | Node (child of the flow) | Esc in play: Resume, Settings, Credits, Quit; really pauses the tree and restores its state (D-088). | `open`, `close`, `is_open`, `can_open`, `set_list_active`, signals `opened`, `closed`, `credits_requested`. | opening |
| `tools/make_placeholder_tiles.gd` | SceneTree script | Writes `assets/tiles/placeholder_tiles.png` from `TILES` (art reference only. The game never loads it). | `godot --headless --path . -s tools/make_placeholder_tiles.gd [-- <out>]` | world / art |

Empty lane folders (`.gitkeep`): `assets/characters/`, `assets/props/`.

### 3.4 Scenes

| Scene | Root (script) | Children | Lane |
|---|---|---|---|
| `scenes/main/main.tscn` | `Main` Node (`main.gd`) | none in the file. `World`, `DebugOverlay`, `DialogueDirector`, `NpcDirector` and `EncounterDirector` are added at runtime. | opening |
| `scenes/world/house.tscn` | `House` Node2D (`world_map.gd`, `scene_id="house"`, map `data/maps/house.json`) | `Tiles` (TileMapLayer), `Actors` (Node2D, `y_sort_enabled`), `FoodBowl`, `ToyBasket`, `Bed`, `Leash` (Interactables on their `object:*` markers, `dialogue_id = interaction_id`, world-m1) | world |
| `scenes/world/neighborhood.tscn` | `Neighborhood` Node2D (`world_map.gd`, map `data/maps/neighborhood.json`) | `Tiles`, `Actors` (y-sorted), `Sign` (Interactable on `object:sign`, `dialogue_id = interaction_id`). No NPC nodes: NPCs spawn at runtime from `waypoint:` markers (D-035) | world |
| `scenes/debug/encounter_test.tscn` | Node (`encounter_test.gd`) | none in the file. It instances `scenes/main/main.tscn` at runtime and adds a key-list CanvasLayer (layer 60). Run it directly, it is not the main scene. | encounter |
| `scenes/actors/player/player.tscn` | `Player` Node2D (`player_controller.gd`) | `GridMover`, `Body` (ColorRect 16×32 at (-8, -24)), `FacingIndicator` (4×4 ColorRect) | core. Art lane swaps the visual. |
| `scenes/actors/dog/dog.tscn` | `Dog` Node2D (`dog_controller.gd`) | `GridMover`, `Body` (ColorRect 16×16 at (-8, -8)), `FacingIndicator`, `Emote` (Label above the body, hidden until an emote) | puppy. Art lane swaps the visual. |
| `scenes/ui/dialogue_box.tscn` | `DialogueBox` Control (`dialogue_box.gd`, full rect, mouse ignore) | `LinePanel` (Margin/VBox/Speaker, Body. `Hint`), `ChoicePanel` (Margin/Options) | dialogue |

### 3.5 Data

| File | Shape | Read by | Lane |
|---|---|---|---|
| `data/balance/puppy.json` | `stats.{bond,confidence,social_comfort,energy,stress}.{start,min,max}`, `follow.leash_max` (3). `_provisional: true`. | `PuppyState.from_balance`, `DogController.read_leash_max` | numbers: design team (A-002). `follow`: puppy |
| `data/puppy/breeds.json` | `breeds[{id, label, furs[{id, label, color}]}]`. 3 breeds × 2 furs. Cosmetic only. | ContentDB | puppy / opening (see lanes.md) |
| `data/puppy/temperaments.json` | `temperaments[{id, label, description, flavor{...}}]`. curious/cautious/playful. Flavor (provisional, presentational): `idle_look_around_interval_s`, `investigate_range_cells`, `preferred_follow_distance_cells`, `excitement_display`, `idle_action` (`sniff`/`stay_close`/`hop`), `reaction_emote` (`curious`/`uneasy`/`excited`). | ContentDB, `PuppyBrain` via `DogController.apply_temperament` | puppy |
| `data/puppy/behavior.json` | `timing{idle_delay_s, react_s, sniff_s, hop_px}`, `emotes{curious, excited, uneasy, happy, sleepy}`, `describe{follow, idle*, react_*, held*, pose_*}` (`{name}` templates), `kneel{text, cooling}` per temperament (puppy-m2). `_provisional: true` (A-012). | `BehaviorData` | puppy |
| `data/puppy/needs.json` | `thresholds`, `energy`, `discovery` (`watch_s` per temperament), `kneel`, `recognition`, `homecoming`. Every number provisional (A-026, `_provisional: true`). Keys starting `_` are comments. | `NeedsData` | puppy |
| `data/player/presets.json` | `presets[{id, label, body_type, skin_color, top_color, bottom_color}]` ×4, `clothing_palette[{id, label, color}]` ×8 | ContentDB | opening |
| `data/maps/house.json`, `neighborhood.json` | `{legend: {char: {tile, marker?}}, rows: [...]}`. House 14×10, neighborhood 48×28. | AsciiMap via world_map | world |
| `data/npcs/dialogue/emma.json` | Emma's own conversation (dialogue id `npc.emma`, npc-m3): first meeting, check-in, recovery, the five outcomes, a generic repeat line and the follow-up menu with tag-chosen replies. Not read by `NpcDB` or `DialogueDB.load_default`; `NpcMemoryWiring` loads it with the `npc` rules. Provisional wording. | `NpcMemoryWiring` | npc |
| `data/encounters/emma_cooper/encounter.json` | Encounter id, npc `emma`, Cooper (name, temperament, color; a `dog` section kept equal to Emma's `companion` in `data/npcs/emma.json`, pinned by a test), outcomes and tags lists, Cooper's states, puppy tiers, distance phrases, observation cue table, action menu labels. Keys starting `_` are comments. | `EncounterDB` | encounter |
| `data/encounters/emma_cooper/tuning.json` | `zones`, `staging`, `leave_radius`, `observe_range`, `tiers`, `pressure`, `timings`, `camera.fit_margin_px`, `consequences` per outcome. `_provisional: true` (A-022). | `EncounterDB` | encounter |
| `data/encounters/emma_cooper/dialogue.json` | Emma's talk in the dialogue lane's graph format: the conversation, staging, no room, give room, ask owner, overwhelmed, contact, walked away, and one closing line per outcome. Dev drafts (A-023). | `EncounterTalk` (via `DialogueDB.load_files`) | encounter |
| `data/scenes.json` | `scenes.{id}.{path, spawns.{id}.{facing}, doors[{marker, to_scene, to_spawn, trigger}]}` | SceneRouter | world |

Map markers in use: `spawn:start`, `spawn:from_outside`, `door:front`, `object:food_bowl`,
`object:toy_basket`, `object:bed`, `object:leash` (house). `spawn:from_house`,
`door:player_house`, `object:sign`, `area:encounter`, and the 8 npc routine waypoints
`waypoint:park_bench`, `waypoint:park_entrance`, `waypoint:porch_plants`,
`waypoint:path_loop_1`..`4`, `waypoint:sidewalk_park` (neighborhood, D-035). Every `object:*`
marker has its Interactable (world-m1). Exact cells: `docs/lanes/world.md`.

### 3.6 Spec 01 §6 Task B modules → where they are

| Task B module | Where |
|---|---|
| Game manager | `GameState` (state) + `main.gd` (boot). No separate manager. |
| Player controller | `player_controller.gd` + `grid_mover.gd` + `direction_input.gd` |
| Puppy controller | `dog_controller.gd` (node) + `puppy_brain.gd` (FSM, 01 §5) + `trail_follow.gd` + `behavior_data.gd` (puppy-m1, D-033). The same controller runs NPC dogs. |
| Puppy state / stat system | `puppy_state.gd`, owned by `GameState.puppy`, numbers from `data/balance/puppy.json` |
| Character customization data | `content_db.gd` + `data/player/presets.json`, `data/puppy/*.json` |
| Scene / level manager | `SceneRouter` + `data/scenes.json` + `world_map.gd` |
| Interaction system | `interactable.gd`, `door.gd`, `Events.interaction_requested` |
| Dialogue manager | `UI` facade now. The dialogue lane registers a handler (`UI.set_dialogue_handler`). |
| NPC controller | not built (npc lane, `scripts/npc/`). See §6. |
| UI manager | `UI` facade + `dialogue_box.gd`, plus `debug_overlay.gd` for debug |
| Save/load manager | hook only: `GameState.to_dict()/from_dict()` (A-004). See §6. |

## 4. Scene organization

```
root (Window)
├─ Events                 autoload, signals only
├─ GameState              autoload, no children
├─ SceneRouter            autoload, empty until first go_to
│  └─ Fade                CanvasLayer, layer 100 (FADE_LAYER) — created on first go_to
│     └─ Overlay          ColorRect, full rect, black, mouse ignore
├─ UI                     autoload, empty until first say/choose/toast
│  └─ UILayer             CanvasLayer, layer 10 (UI_LAYER)
│     ├─ DialogueBox      scenes/ui/dialogue_box.tscn
│     ├─ Toast            PanelContainer, top center
│     └─ ToastTimer
└─ Main                   scenes/main/main.tscn (run/main_scene)
   ├─ World               Node2D, the router's world parent (set_world_parent)
   │  └─ House            current world scene (world_map.gd), swapped by the router
   │     ├─ Tiles         TileMapLayer, origin, unscaled, runtime TileSet
   │     ├─ Actors        Node2D, origin, y_sort_enabled
   │     │  ├─ Player     router-owned, persistent across swaps
   │     │  │  ├─ GridMover, Body, FacingIndicator
   │     │  │  ├─ FollowCamera   Camera2D, router-owned, child of the player
   │     │  │  └─ CameraFocusAnchor  only while an encounter's camera_focus.gd is focused;
   │     │  │                        the camera then sits under it (D-036)
   │     │  └─ Dog        the puppy (dog_controller.gd), persistent actor (add_persistent_actor)
   │     │     └─ GridMover, Body, FacingIndicator, Emote
   │     ├─ FoodBowl, ToyBasket, Bed, Leash   Interactables (authored in house.tscn;
   │     │                the neighborhood has Sign), dialogue_id = interaction_id
   │     └─ Door_<marker> door.gd, created by the router from data/scenes.json
   └─ DebugOverlay        CanvasLayer, layer 50, hidden until F3
```

- **Draw order:** world (canvas layer 0, actors y-sorted, bubbles at `z_index` 100 as
  children of their node), then UI layer 10, then debug overlay 50, then fade 100.
- **Directors:** `Main._ready` adds `DialogueDirector`, `NpcDirector` and (on `feat/encounter-emma-cooper`) `EncounterDirector` as children, in that order, before the first `go_to`. The `EncounterDirector` owns one `EncounterController` child while an encounter exists. The controller sits under the director, outside the world, so it survives a scene swap long enough to tear itself down.
- **World host:** `Main` creates `World` and calls `SceneRouter.set_world_parent()`. If
  nothing sets a parent, the router creates its own `World` child (tests).
- **Persistent player + camera:** the router instantiates `player.tscn` once
  (`get_player()`), moves it between worlds, and never frees it on a swap. The camera
  follows by being the player's child (it matches the tween in the same frame, where a
  `_process` copy lagged one frame, D-023).
- **Persistent actors:** nodes registered with `add_persistent_actor()` (the puppy) are
  moved into the new `Actors` right after the player and placed by themselves on
  `Events.scene_changed` (D-024).
- **Interactables are scene-local nodes in the world `.tscn`. Doors are registry data,**
  because doors link scenes (D-025).

## 5. Data flow

### 5.1 Boot (`Main._ready`, D-026)

1. The engine adds the autoloads in order (`Events`, `GameState`, `SceneRouter`, `UI`), all idle.
2. `ContentDB.load_default()` → `Main.build_defaults(db)`: profile = first preset (id + its
   top/bottom colors), name "Sam". Puppy = `PuppyState.from_balance()`, first breed, its
   first fur, `curious`, name "Biscuit". Missing content is reported, never a crash.
3. `GameState.new_game(profile, puppy)` (resets flags, encounters, `npcs`, `world_phase`,
   and all locks).
4. `World` Node2D added → `router.set_world_parent(World)`.
5. Puppy instanced → `refresh_color(db)` → `attach_to_player(router)` (registers it as a
   persistent actor. No world yet, so it joins on the first swap).
6. `DebugOverlay` added (hidden).
7. `await router.go_to("house", "start")` (first call: overlay snaps black, no fade-out) →
   `booted(ok)`.

### 5.2 Movement: input → controller → GridMover → WorldGrid → Events

1. `PlayerController._process` → `poll_input()` (`Input.is_action_pressed` for the four
   `move_*`) → `DirectionInput.current()`. The most recent held key wins. For keys first
   seen in the same frame, the later one in up, down, left, right order wins.
2. `try_move(held)`: `should_step(held, GameState.is_input_locked(), mover.is_moving())`.
   Under a lock the player neither steps nor turns.
3. `GridMover.try_step(dir)` → `decide_step` → `MOVE` / `FACE_ONLY` / `BUSY` / `INVALID`.
   - `MOVE`: `WorldGrid.move_occupant(actor, target)` reserves the target and frees the old
     cell at once → `step_started(from, to)` → tween `position` over `step_time` →
     `step_finished(cell)`.
   - `FACE_ONLY`: facing turns. If the target holds the idle `swap_partner` (its own
     follower), `WorldGrid.swap_occupants` trades the cells and both tween (D-024).
     Anyone else blocks and is never pushed.
4. `PlayerController._on_step_finished(cell)` → `Events.player_moved(cell)` (a step door
   may fire here and lock input) → re-poll and chain the next step in the same frame.
5. `TrailFollow` (the puppy) listens to the leader's `step_started` / `step_finished` and
   its own `step_finished`, then calls the follower's `try_step` toward the oldest trail
   cell, or `place()`s it next to the leader when the leash (Manhattan > `leash_max`) or the
   trail breaks.

### 5.3 Interaction → UI

1. An `interact` key **event** (no echo) reaches `PlayerController._unhandled_input` →
   `try_interact()`: unlocked, idle, on a grid → `Interactable.find_at(world, cell + facing)`
   (Interactables first, then interact-trigger doors, tree order).
2. `Events.interaction_requested(target)`. The event is marked handled.
3. The target `Interactable` → `interact()` → `UI.play_dialogue(dialogue_id, speaker, lines,
   interaction_id, self)`. With a `dialogue_id` and a registered handler, the handler runs
   (dialogue lane). Otherwise `say_lines()` plays the placeholder lines.
   An interact-trigger `Door` → `open()` instead.
4. The first line opens the dialogue: `push_input_lock("dialogue")`, then
   `Events.dialogue_started(id)`.
5. `UI._input` reads `interact`/`confirm` (and choice keys while a choice is open), consumes
   them, and advances. `_input` runs before any `_unhandled_input`, so the closing press never
   reaches the controller. A press in the frame that opened the dialogue is ignored.
6. The last line is dismissed: `pop_input_lock("dialogue")`, then `Events.dialogue_ended(id)`.
7. `choose()` uses lock `"choice"`. `bubble()` and `toast()` never lock.

### 5.4 Scene transition (`SceneRouter.go_to`, D-023)

1. **Validate first, no side effects:** not already transitioning (else warn, return false),
   router in the tree, scene + spawn registered, scene instantiates as a world (outside the
   tree), and the `spawn:<id>` marker resolves. On failure: `push_error` + `get_errors()`,
   return false, current scene untouched.
2. `_transitioning = true`, then `GameState.push_input_lock("scene_transition")`. This happens
   before the first `await`, so a caller that doesn't await (a `Door`) sees the lock at once.
3. Fade to black over `fade_time` (the first call snaps to black instead).
4. Swap: remove the player from the old `Actors` (its GridMover `release()`s the old grid),
   remove the persistent actors, remove + `queue_free` the old world, add the new world under
   the world parent, create its doors, add the player to the new `Actors` →
   `player.setup(grid, spawn_cell, facing)`, add the persistent actors (unplaced), then
   `camera.follow(player)` + `camera.set_map_rect(...)` (snap, no pan).
5. **`Events.scene_changed(scene_id)`** fires after the player is placed and before the
   fade-in, while the lock is still held and `is_transitioning()` is true. The puppy places
   itself next to the spawn here, skipping door cells.
6. Fade in → `pop_input_lock("scene_transition")` → `_transitioning = false` → return true.

Spawns sit next to doors, and `setup()`/`place()` don't emit `player_moved`, so arriving
never re-triggers a door. A door also refuses while input is locked or its router is
transitioning.

### 5.5 Save hook

`GameState.to_dict()` → `{player, puppy, flags, encounters, npcs, world_phase}`, all deep
copies of plain data. `from_dict()` restores in place (the puppy instance stays wired to
`Events`), defaults missing or wrong-typed keys with a warning, and leaves input locks alone.
Locks are runtime-only. No file I/O yet (A-004, OQ-G6).

## 6. Spec 03 §11 "managers" → where they live

No new autoloads (D-004). State goes into the `GameState` slots the foundation reserved
(D-012), and logic into lane modules.

| Spec 03 §11 | Lives in | Notes |
|---|---|---|
| NPC Definition / Profile | `data/npcs/<npc_id>.json` + a RefCounted loader in `scripts/npc/` (npc lane) | JSON, not `.tres` Resources (D-003). Static info, category, personality traits (03 §3, never shown as numbers), routine waypoints. Waypoints can be map markers (`data/maps/`, world lane) so maps and routes stay in one place. |
| NPC Controller | an NPC actor scene + script in `scripts/npc/` (npc lane) | Root Node2D under the world's `Actors`, with a `GridMover` driven by `try_step` (ignores player locks, never pushes: 03 §6 pause/retry) and an `Interactable` child with `follow_owner_cell = true` (03 §7). A dog on a leash = a second actor bound with `TrailFollow.bind(owner_mover, dog_mover)`. Routine FSM states per 03 §6 as RefCounted logic. |
| NPC Memory Manager | state: `GameState.npcs[npc_id]`. Logic: a RefCounted helper in `scripts/npc/` (npc lane) | The npc lane owns the record shape (met, learned names, interaction count, last outcome, event tags, relationship, puppy familiarity) and adds the writer that emits `Events.npc_event_recorded` (A-001). **Built in npc-m2** (`scripts/npc/npc_memory.gd`, D-044). It persists across scenes because GameState does, and across saves through `to_dict()`. |
| World State Manager | `GameState.world_phase` (+ `flags`, `encounters`) | The npc lane adds the setter that validates against `GameState.WORLD_PHASES` and emits `Events.world_phase_changed` (**built in npc-m2**, `scripts/npc/world_phase.gd`, D-045; A-001). `record_encounter` already refuses a completed encounter (no farming, 03 §4/§14). |
| Dialogue Manager | dialogue lane: `scripts/dialogue/`, `data/dialogue/`, registered with `UI.set_dialogue_handler(func(dialogue_id, source) -> bool)` | Memory-aware variants (03 §8) read `GameState.npcs`. The variant priority order is open (OQ-G9). Callers keep calling `UI.play_dialogue` through Interactable. |
| Interaction Manager | `Interactable` + `Events.interaction_requested` + UI facade. Encounter orchestration in `scripts/encounter/` (encounter lane) | Observe (Q) has an action and an `Events.observe_requested` signal. On `main` nothing emits it. On `feat/encounter-emma-cooper` the `EncounterDirector` handles Q and the Space `actions` menu (02 §3, §6) in `_unhandled_input` and emits it while the Emma encounter is available or live. |
| Save Manager | `GameState.to_dict()/from_dict()` hook. File I/O is a small non-autoload module, added when save/load is in scope (OQ-G6. 03 §13 M2 lists "save/load integration") | Routine progress isn't in `GameState` yet. Adding a key (or keeping it inside each `npcs` record) is an additive core change through the contract-change protocol (lanes.md). |

## 7. Testing

- **Runner:** `tests/run_tests.gd` (a `SceneTree` script, no addon, D-015). It discovers
  `tests/**/test_*.gd` that extend `tests/test_case.gd`, runs every `test_*` method on a fresh
  instance (sorted), prints `PASS`/`FAIL`, and exits 0 only if everything passed and at least
  one test ran. A GDScript runtime error (`SCRIPT ERROR`, captured through a `Logger`) fails
  the running test. `push_error` does not, so error paths are asserted through `get_errors()`
  (D-027). Optional filters: `-- <path-substring> ...`.
- **Assertions:** `assert_eq` (strict: types must match, so `1 != 1.0`), `assert_true`,
  `assert_false`, `assert_has`. Failures name file, method, line, and expectation.
- **Commands:**
  - Suite: `godot --headless --path . -s tests/run_tests.gd`
  - Boot smoke: `godot --headless --path . --quit-after 300` (exit 0, no `ERROR` lines)
  - `godot` = `/Applications/Godot.app/Contents/MacOS/Godot`. Always wrap in a timeout (an
    awaiting test can hang the runner). macOS has no `timeout`, so use
    `perl -e 'alarm 120; exec @ARGV' godot ...` (exit 142 = timed out).
- **Isolation (D-027):** tests `preload(...).new()` fresh `SceneRouter`/`UI` instances and
  inject them (`Main.router`, `Interactable.ui`, `DebugOverlay.router/ui`, `Door.router`), so
  the autoloads stay idle. `test_ui_queue.gd` asserts the UI autoload is unbuilt, and
  `test_scene_router.gd` asserts the router autoload is idle. A test that loads a world with
  Interactables must inject a fresh UI into them. GameState changes are undone
  (`new_game()` + `from_dict(saved)`). Waits have time budgets, so a broken flow fails instead
  of hanging.
- **Coverage:** pure logic (grid, movement decisions, trail math, camera math, choice
  mapping, loaders, serialization), node flows with short timings (steps, swaps, doors, fades,
  dialogue input hygiene), and an automated walkthrough of the manual play check
  (`tests/core/test_main_boot.gd`). The encounter lane's integration tests (`tests/encounter/`) drive the real player, dog and NPC actors on the real neighborhood through a shared fixture, including a forced router rollback. The full suite took about 89 s against the 120 s alarm on `feat/encounter-emma-cooper` (OQ-D16). Rendering and feel aren't automated (manual checklist in
  [`DEV_STATUS.md`](DEV_STATUS.md)).

## 8. Environment constraints (known)

- **Real art needs one scripted headless `--import` per clone or worktree** (D-060,
  `docs/lanes/art.md`). The earlier hang (killed at 90 s, only an empty `.godot/imported/`) was a
  blocked macOS camera-service call, cleared by a restart and update. `.godot/` is gitignored, so a
  fresh clone has no imported resources until that step runs (D-017, D-022). Consequences:
  - **No `class_name`** for cross-referenced scripts. The global class cache lives in
    `.godot/`, and only the editor or an import pass writes it. Use `preload` paths (D-017).
  - **Imported assets need the step first.** A committed PNG can't be `load()`ed from a clone
    that hasn't run it. The graybox TileSet is still built in code (`placeholder_tileset.gd`) and
    actors are ColorRects (D-022); real art arrives with art-pass-1 (see
    [`visual-direction.md`](visual-direction.md)). Commit `.import` and `.uid` files. How CI and
    exports run the step is still open (OQ-D6, OQ-D5, OQ-D3).
- **Text scenes:** `.tscn` files are hand-written and reviewed in diffs. Keep node paths
  stable (`GridMover`, `Actors`, `Tiles`, `Body`), because code looks them up by name.
- **Export templates aren't installed** on this machine (no
  `~/Library/Application Support/Godot/export_templates`). Needed before the exports
  milestone (OQ-D3).
