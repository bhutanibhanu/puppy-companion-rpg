# Lanes: ownership, merge rules, contracts

_Written by foundation T14, 2026-11-06. Authoritative for path ownership (it overrides the
"proposed owner" column in [`technical-design.md`](../technical-design.md) §3). The
copy-paste chat prompts are in [`lane-prompts.md`](lane-prompts.md)._

A **lane** is an ownership area worked on by one Claude chat at a time. Each **milestone** in
a lane is one `/pipeline` feature on `feat/<slug>` in its own worktree
(`../puppy-companion-rpg-<slug>`), with one verified commit per task (D-005, D-029,
[ADR-0004](../adr/0004-lanes-and-worktrees.md)). Lanes code against the shared contracts the
foundation built (`scripts/core/` plus the cross-lane seams listed below).

## 1. How to run lanes

- **Plan first.** [`docs/mvp-plan.md`](../mvp-plan.md) is the authoritative plan (spec 06 §4).
  Every lane follows its §11: the required reading, the plan alignment line in `design.md`, and
  the phase-boundary check of `origin/main`.
- **Short-lived worktrees, long-lived lanes.** One worktree per milestone, merged as soon as
  it is approved. Don't keep a long-lived lane branch: it drifts and `.tscn` merges get
  painful. Aim to merge every 2–4 days.
- **A fresh chat per milestone, start to finish.** Start it in the main checkout, paste the
  shared preamble plus the lane prompt from `lane-prompts.md`, and run `/pipeline <slug>`. It
  creates the worktree and moves the chat into it (`CLAUDE.md` "Pipeline in this project").
  That keeps context small.
- **At most three lane chats at once.** The owner reviews each lane's design, plan and PR.
- **Milestone mode (D-029):** the owner approves the design and the plan. Then verified tasks
  are committed without per-task approval, both QA reviewers run, and `/ship` pushes the
  branch and opens the PR. The owner reviews and merges it on GitHub (D-009, `CLAUDE.md` "Git
  and GitHub"). Stop conditions are listed in `CLAUDE.md`.

## 2. Milestones and order

The lane queue, each lane's dependencies ("Needs") and the checkpoints are in
[`mvp-plan.md` §7](../mvp-plan.md), the only dependency list (status in
[`DEV_STATUS.md`](../DEV_STATUS.md)). The 15-milestone table that used to be here was replaced on
2026-11-16 by the first-outing plan (spec 06). `camera-fix` (deferred, spec 07 §2) and `exports-e1` are
integrator-owned milestones (D-040): they change `scripts/core/` or `export_presets.cfg` through
§6 and build no features.

## 3. Ownership table

Only the owning lane edits a path. Paths marked *(new)* don't exist yet; the owner creates them.

| Lane | Owns | Notes |
|---|---|---|
| **integrator** (spine) | `project.godot` (no lane ever edits it), `scripts/core/` (shared contracts, see §4), `tests/run_tests.gd`, `tests/test_case.gd`, `tests/core/`, `tests/fixtures/content/`, `tests/fixtures/scenes/`, `scenes/actors/player/`, `icon.svg`, `.gitignore`, `.githooks/`, `CLAUDE.md`, `README.md`, `docs/workflow/`, `docs/mvp-plan.md`, `docs/decision-log.md` (pointer only), `export_presets.cfg` *(new, exports milestone)* | Never builds features. Folds lane notes into the sync docs at merge (§7). |
| **world** | `scenes/world/`, `scripts/world/` (`world_map.gd`, `ascii_map.gd`, `door.gd`, `placeholder_tileset.gd`), `data/maps/`, `data/scenes.json`, `tools/make_placeholder_tiles.gd`, `assets/tiles/placeholder_tiles.png` (generated), `tests/world/`, `tests/fixtures/maps/` | Owns the Interactable **nodes** in world `.tscn` files, including their `dialogue_id`s (§5). `placeholder_tileset.gd` is world's until the art lane replaces it. Camera helpers (focus/zoom for encounters) go in `scripts/world/` and drive the core `FollowCamera`. |
| **puppy** | `scripts/puppy/` (`trail_follow.gd`, `dog_controller.gd`, `puppy_brain.gd`, `behavior_data.gd`), `scenes/actors/dog/`, `data/puppy/` (`breeds.json` (D-028), `temperaments.json`, `behavior.json`), `data/balance/puppy.json` (`follow` section; the `stats` numbers change only on design-team input, A-002), `tests/puppy/` | `TrailFollow`'s public API is a cross-lane seam: the npc lane uses it for dogs on a leash. The dog controller must be reusable for NPC dogs (Cooper). |
| **dialogue** | `scripts/dialogue/`, `scenes/ui/`, `data/dialogue/`, `tests/dialogue/` *(new)* | Plugs in through `UI.set_dialogue_handler` (`ui.gd` itself is core). Keeps the `dialogue_box.gd` method set the facade calls. |
| **npc** | `scripts/npc/`, `data/npcs/`, `scenes/actors/npc/` *(new)*, `tests/npc/` *(new)* | NPC routines, memory, interaction (spec 03). Owns the shape of each `GameState.npcs` record and the writers of `GameState.npcs` / `GameState.world_phase` that emit `Events.npc_event_recorded` / `Events.world_phase_changed` (A-001). |
| **encounter** | `scripts/encounter/`, `data/encounters/`, `scenes/debug/encounter_test.tscn` *(new)*, `tests/encounter/` *(new)* | Emits `Events.observe_requested` and handles `observe` (Q) / `actions` (Space) in its own nodes' `_unhandled_input`. Picks the zone distance metric (OQ-D1). |
| **opening** | `scripts/menus/`, `scenes/menus/` *(new)*, `scenes/main/`, the `_ready()` boot body of `scripts/core/main.gd` (it replaces the debug quick-start), `data/player/`, `tests/opening/` *(new)* | `main.gd` is the one core file a lane owns part of. Changing Main's injectable `router`, `booted` signal or getters is a contract change, and `tests/core/test_main_boot.gd` must be updated on the same branch. **Owns the Credits entries** in the main menu and the pause menu (spec 05 §4.7): keyboard-reachable, opening the art lane's credits panel. The art lane builds no menus. |
| **art** | `assets/` (real art + each `.png.import`), except the generated `placeholder_tiles.png` and `assets/audio/`, including the **import-proof scene** (proposed `assets/proof/import_proof.tscn`, spec 05 §8.1) and the **credits panel** scene and text (spec 05 §4.7); `tests/art/` *(new)*; `CREDITS.md` *(new)*; the replacement for `scripts/world/placeholder_tileset.gd`; the visual child nodes (`Body`, `FacingIndicator`) of actor scenes | Drop-in replacement only: no scene-structure or node-name changes. Updates `docs/visual-direction.md` for what it decides. Strictly free art. Follows [spec 05](../specs/05-art-direction.md). Supplies the credits panel and attribution text only: the menu entries that open it belong to **opening**, so coordinate in `docs/lanes/art.md`. |
| **day** *(new, first-outing plan)* | `scripts/day/`, `data/day/` (homecoming and reflection templates), `scenes/day/`, `tests/day/` | `day-flow`: the end-of-walk prompt, homecoming, reflection, end card, world phases (writes them through the npc lane's setter). Owns the `day1.walk_finished` flag. Reads `GameState` and NPC memory only through their APIs (§11 S9). |
| **audio** *(new, first-outing plan)* | `assets/audio/` (+ `CREDITS.md` rows), `scripts/audio/`, `data/audio/`, `tests/audio/`, `default_bus_layout.tres` *(new)* | `audio-m1`. Its player node is installed under Main by a listed `main.gd` change (no fifth autoload, D-004). The volume sliders go in the opening lane's Settings and pause menu (`scenes/menus/`) as a listed change. |
| **all lanes** | `tests/<lane>/`, `tests/fixtures/<lane>/` *(new)*, `docs/lanes/<lane>.md`, `docs/features/<slug>/` (the pipeline's files), their own rows in the sync docs (§7) and in `technical-design.md` §3, new ADRs in `docs/adr/` | `docs/specs/` is never edited. `docs/GAME_DESIGN.md` is design-team-owned. |

Shared data shapes are contracts even though a lane owns the file: the keys of
`data/puppy/*.json` and `data/player/presets.json` are validated by `ContentDB` (core,
D-019), `data/maps/*.json` by `AsciiMap`, and `data/scenes.json` by `SceneRouter`. Changing a
shape (for example a per-fur palette ramp for the art lane, OQ-D12) goes through §6.

## 4. What counts as a contract

Changing any of these goes through the contract-change protocol (§6):

- **Everything in `scripts/core/`**: the four autoloads (`events.gd`, `game_state.gd`,
  `scene_router.gd`, `ui.gd`) and `puppy_state.gd`, `player_profile.gd`, `content_db.gd`,
  `world_grid.gd`, `grid_mover.gd`, `direction_input.gd`, `player_controller.gd`,
  `follow_camera.gd`, `interactable.gd`, `debug_overlay.gd`, `main.gd` (except the opening
  lane's `_ready()` body). A lane never changes these in passing.
- **`project.godot`**: never edited by a lane. The input map, settings and the four autoloads
  are fixed, and `tests/core/test_project_config.gd` fails if an autoload is added (D-004).
- **The test harness**: `tests/run_tests.gd`, `tests/test_case.gd`.
- **Cross-lane seams in lane folders**:
  - `scripts/world/world_map.gd` (the API `SceneRouter`, `Interactable` and the puppy use,
    and the `Tiles` / `Actors` node names), `scripts/world/ascii_map.gd` and
    `scripts/world/door.gd` (both preloaded by `scene_router.gd`).
  - `scripts/puppy/trail_follow.gd` public API (npc lane), and `dog_controller.gd`'s
    `attach_to_player` / `refresh_color` (called by `main.gd`) plus its hooks (`hold`,
    `approach`, `retreat`, `release`, `react`, `describe`, `configure`) used by the npc and
    encounter lanes (puppy-m1).
  - `scripts/dialogue/dialogue_box.gd` method set (`show_line`, `hide_line`, `show_choices`,
    `set_cursor`, `hide_choices` and its queries), called by `ui.gd`.
  - Node names code looks up: `GridMover`, `Actors`, `Tiles`, `Body`.
- **Data shapes** validated by core loaders (§3, last paragraph).

## 5. Merge hygiene (Godot)

- **`project.godot` is never edited by a lane.** Every input action and autoload is already
  registered (`move_*`, `interact`, `observe`, `actions`, `cancel`, `confirm`,
  `choice_1`..`choice_4`, `debug_overlay`).
- **Each `.tscn` has exactly one owning lane.** Compose by instancing, never by having two
  lanes edit one scene. Text scenes are hand-written and reviewed in diffs. Keep node paths
  stable.
- **Prefer data-driven placement.** NPC and encounter spawn cells, routes and areas come from
  map markers (`spawn:*`, `door:*`, `object:*`, `area:<id>`, `waypoint:<id>`) or lane JSON, not
  from nodes hand-placed in another lane's scene. NPCs are spawned at runtime under the world's
  `Actors` node, never authored in world `.tscn` files. The world lane adds markers on request;
  ask through `docs/lanes/<lane>.md`. The waypoint contract is in §10 ("Map markers").
- **Interactable ids across lanes.** World `.tscn` Interactables (`house.food_bowl`,
  `neighborhood.sign`, ...) belong to the world lane, which sets their `dialogue_id`.
  Suggested convention: `dialogue_id` = `interaction_id`. Setting it early is harmless:
  without a handler, or when the handler returns anything but `true`, `UI.play_dialogue` plays
  the placeholder `lines`. The dialogue lane keys `data/dialogue/` by those ids and never edits
  world scenes.
- **Commit `.uid` and `.import` files** (never ignore `*.uid`). `.godot/` is gitignored. Real PNGs
  and fonts need one scripted headless import per clone or worktree, in every lane (D-060,
  `docs/lanes/art.md`). CI and export coverage of that step is still open (OQ-D6).
- **Ownership check before merge:** `git diff --stat main...feat/<slug>` must touch only the
  lane's paths plus listed contract changes and its own sync-doc rows.
- **Main stays runnable after every merge:** suite and boot smoke green (§9).

## 6. Contract-change protocol

1. **Avoid it if you can.** Wrap or extend in your own folder first (a helper in
   `scripts/<lane>/` that calls the core API).
2. **Make the smallest additive change**: a new method, signal, optional parameter or JSON
   key. Never rename, remove or change the meaning of an existing name in passing. A breaking
   change needs the owner's OK before you write it.
3. **Same branch, with tests.** Add or extend the tests for the changed contract
   (`tests/core/` for core changes). The full suite must stay green.
4. **Update the docs in the same branch**: the API summary in this file (§10), the module row
   in `technical-design.md` §3, and a `DECISIONS.md` row (status `planned (<slug>)`) if it is a
   decision.
5. **Flag it.** List it under a **Contract changes** heading in `docs/lanes/<lane>.md` and in
   the PR description: file, the exact API added or changed, why, and which lanes are affected.
6. **Integrator review before the owner merges**: checks every active lane branch against the
   change, and resolves conflicts in favour of the contract (asking the owner on any real
   conflict).

Never part of a contract change: editing `project.godot`, adding an autoload, or adding
`class_name` to a script others reference (D-004, D-017).

## 7. Sync docs and lane notes

The rules are in `CLAUDE.md` ("Sync docs"). Per lane:

- **`docs/DECISIONS.md`**: add rows on your branch in the same task as the decision, status
  `planned (<slug>)`. The integrator flips them to `active` after the merge. Take the next
  free id. If two parallel branches pick the same id, the branch that merges second renumbers
  its rows (and the comments that cite them) when it resolves the conflict.
- **`docs/OPEN_QUESTIONS.md`**: add questions when they come up. Gameplay questions are the
  design team's (spec 01 §8); work around them with a reversible assumption in `DECISIONS.md`.
- **`docs/DEV_STATUS.md`**: update before `/ship` opens the PR (your milestone's row, what
  works, tests).
- **`docs/GAME_DESIGN.md`**: design-team-owned. Never change confirmed gameplay.
- **`docs/lanes/<lane>.md`**: your lane's running notes: assumptions, contract changes, requests
  to other lanes (markers, ids), and anything the next milestone's chat needs. Append, don't
  rewrite. The integrator folds anything not already in `DECISIONS.md` / `OPEN_QUESTIONS.md`
  into them at merge.

## 8. Conventions

| Topic | Rule | Source |
|---|---|---|
| Scripts | No `class_name` on scripts that others reference. `const X := preload("res://...")`, and `const Self := preload(<own path>)` for a script's own type. | D-017 |
| Logic | Gameplay logic in `RefCounted` classes (or pure static functions), nodes thin. Deterministic: no RNG in core logic. | D-014 |
| Loaders | Never crash, never half-apply. Validate before any side effect, `push_error` naming file + record, keep messages in `get_errors()`, skip only the invalid part. Lane loaders (`data/npcs/`, `data/encounters/`, `data/dialogue/`) follow the same pattern. | D-027 |
| Autoloads | Exactly four (`Events`, `GameState`, `SceneRouter`, `UI`). Manager-like state goes into `GameState` slots, logic into lane modules. | D-004 |
| Input | UI reads its keys in `_input` and marks them handled. Gameplay key events use `_unhandled_input` (the player's `interact`, F3, later Q/Space). Movement is polled every `_process`. Player input respects `GameState.is_input_locked()`; `GridMover` never checks it. | D-021, D-025 |
| Input locks | A set of per-owner reasons (D-018). Use your own reason string. Pop exactly what you pushed. | D-018 |
| Grid | Actors `vacate()` (or `GridMover.release()`, which runs on leaving the tree) before being freed. Blocked steps only turn; nobody pushes anybody. | D-020, D-012 |
| Camera | After changing `FollowCamera.zoom`, call `refresh()`. Only integer zoom keeps pixels uniform (OQ-D7). Resizes refresh the limits automatically. The camera owns its `offset` (an odd-size snap bias while clamped, D-180): never set it. | D-023, D-180 |
| View size | The view can be larger than 480×270 (aspect `expand`, D-037). Read it from `get_viewport_rect()` or `FollowCamera.get_view_size()`, never from the project setting. Headless tests see 480×270 (the runner pins `keep`). | D-037 |
| Art | Strictly free (CC0 preferred, CC-BY credited). Real PNGs and fonts need one scripted import per clone or worktree, in every lane (D-060). A fur palette-ramp change is a contract change. | OQ-D6, OQ-D12, D-060 |
| Tests | Files are `tests/**/test_*.gd` extending `res://tests/test_case.gd`, with `test_*` methods (`assert_eq` is strict on types, plus `assert_true`, `assert_false`, `assert_has`). Error paths are asserted through `get_errors()` (the runner doesn't fail on `push_error`, but does on a `SCRIPT ERROR`). | D-015, D-027 |
| Test isolation | Every `await` has a frame or time budget (see `_wait_until` in `tests/core/test_main_boot.gd`). Use fresh `preload("res://scripts/core/scene_router.gd").new()` / `ui.gd` instances and inject them (`Main.router`, `Interactable.ui`, `DebugOverlay.router`/`ui`, `Door.router`, `DogController.attach_to_player(router)`). Any test that loads a world with Interactables injects a fresh UI into them (`node.set("ui", ui)`), or `test_ui_queue.gd`'s autoload-idle test fails. A test that changes `GameState` restores it: `var saved := GameState.to_dict()` … `GameState.new_game()` + `GameState.from_dict(saved)`. | D-027, T12 |

## 9. Commands

`godot` = `/Applications/Godot.app/Contents/MacOS/Godot`. Wrap every headless run in
`perl -e 'alarm 120; exec @ARGV' ...`: headless runs have hung in this environment (a test
awaiting a signal that never comes, `--quit` without a main scene, `--import`), and macOS
has no `timeout`. Exit 142 = killed by the alarm.

| What | Command | Expect |
|---|---|---|
| Test suite | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd` | `N passed, 0 failed`, exit 0. Expected `push_error` lines from error-path tests are normal. |
| Some tests | the same, plus `-- <path-substring> ...` (e.g. `-- test_world_grid`) | Only files whose path contains a filter. |
| Boot smoke | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300` | Exit 0, zero `ERROR` lines. |
| Play | `/Applications/Godot.app/Contents/MacOS/Godot --path .` (or open the folder in the editor and press F5) | The house, debug quick-start. |
| Export | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release macOS builds/macos/PuppyCompanionRPG-dev.zip` (and `Web builds/web/index.html`). Needs the 4.7.2 export templates and a prior import. | Exit 0, the file exists. A development build: unsigned, not notarized (`docs/workflow/exports.md`). |
| Check a build | `docs/workflow/export-check.sh <repo> <new scratch dir> [branch]` (a fresh clone: import, the suite in bounded groups, boot smoke, exports, the packed-file probe, an exported-app boot and play check) | `PASS`, about 3 minutes. Any file type the game reads at runtime must be in `include_filter` in `export_presets.cfg` (`tests/core/test_export_presets.gd` checks it). |

## 10. Core API summary

Brief reference. Each script's header comment is the full contract. Names below are as in the
code (2026-11-06).

### Events (`scripts/core/events.gd`, autoload; signals only)

| Signal | Emitted by |
|---|---|
| `interaction_requested(target: Node)` | `player_controller` (E while facing a target) |
| `dialogue_started(id: String)` | `UI` (first line opens, after `push_input_lock("dialogue")`) |
| `dialogue_ended(id: String)` | `UI` (after the lock is popped) |
| `puppy_stat_changed(stat: String, old_value: float, new_value: float)` | `GameState` (forwards the current puppy's `stat_changed`) |
| `player_moved(cell: Vector2i)` | `player_controller` on each finished step (not on `place()`/`setup()`) |
| `observe_requested` | nobody yet (encounter lane) |
| `scene_changed(scene_id: String)` | `SceneRouter`, after placing the player, before the fade-in |
| `input_lock_changed(locked: bool)` | `GameState`, only on locked/unlocked transitions |
| `world_phase_changed(phase: String)` | `WorldPhase.set_phase` (`scripts/npc/world_phase.gd`, npc-m2, D-045) |
| `npc_event_recorded(npc_id: String, tag: String)` | `NpcMemory` writers (`scripts/npc/npc_memory.gd`, npc-m2, D-044): once per newly added tag, after the record is stored |

### GameState (`scripts/core/game_state.gd`, autoload)

| Member | Notes |
|---|---|
| `player: PlayerProfile` | |
| `puppy: PuppyState` | Setter rewires stat forwarding. `null` installs `PuppyState.from_balance()`. |
| `flags`, `set_flag(id, value = true)`, `get_flag(id, default = null)` | |
| `encounters` (id → `{outcome, completed}`), `record_encounter(id, outcome) -> bool`, `is_encounter_completed(id)`, `get_encounter(id) -> Dictionary` | `record_encounter` on a completed id returns false and changes nothing (no farming). `get_encounter` returns a copy or `{}`. |
| `npcs: Dictionary` | npc_id → memory record. Shape owned by the npc lane. No logic in core. |
| `world_phase: String`, `WORLD_PHASES` (`FIRST_EXIT`, `EXPLORING`, `LATER_WALK`, `RETURN_HOME`), `DEFAULT_WORLD_PHASE` | Written only through `WorldPhase.set_phase` (npc-m2, D-045). |
| `push_input_lock(reason)`, `pop_input_lock(reason)`, `is_input_locked() -> bool`, `get_input_lock_reasons() -> PackedStringArray` | A **set** of reasons (D-018): pushing a held reason does nothing, popping an unheld one warns. Reasons in use: `"dialogue"` (`UI.LOCK_DIALOGUE`), `"choice"` (`UI.LOCK_CHOICE`), `"scene_transition"` (`SceneRouter.LOCK_REASON`). Runtime only, never serialized. |
| `new_game(profile = null, new_puppy = null)` | Resets player, puppy, flags, encounters, `npcs = {}`, `world_phase = "FIRST_EXIT"`, and clears every lock. |
| `to_dict()`, `from_dict(data)` | `{player, puppy, flags, encounters, npcs, world_phase}`, deep copies. `from_dict` restores in place and leaves locks alone. The save hook (A-004). |

### PuppyState, PlayerProfile, ContentDB (`scripts/core/`, RefCounted)

| Class | API |
|---|---|
| `puppy_state.gd` | `name`, `breed_id`, `fur_id`, `temperament_id`, `health` (`Health.HEALTHY` / `INJURED`), float stats `bond`, `confidence`, `social_comfort`, `energy`, `stress` (`STATS`). `static from_balance(path = BALANCE_PATH)`. `apply(deltas) -> Dictionary` (clamped actual changes, unknown keys warned and ignored). `set_stat`, `get_stat`, `get_min`, `get_max`. Signal `stat_changed(stat, old_value, new_value)`. `to_dict` / `from_dict` (no signal). |
| `player_profile.gd` | `name`, `preset_id`, `top_color`, `bottom_color` (`#rrggbb`, default `DEFAULT_COLOR`), `to_dict` / `from_dict`. |
| `content_db.gd` | Not an autoload: hold the instance. `static load_default()`, `static load_files(breeds, temperaments, presets)`, `get_errors()`, `list_breeds`, `get_breed(id)`, `get_fur(breed_id, fur_id)`, `list_temperaments`, `get_temperament(id)`, `list_presets`, `get_preset(id)`, `get_clothing_palette()`. Breed keys `id/label/furs`, fur keys `id/label/color` only (D-019). |

### WorldGrid (`scripts/core/world_grid.gd`, RefCounted, one per world scene)

`TILE_SIZE` 16, `NO_CELL`, `DIRECTIONS_4`. Static: `from_cells(bounds, solid_cells)`,
`from_tile_layer(layer, bounds)`, `cell_to_world(cell)` (cell center), `world_to_cell(pos)`,
`neighbors4(cell)` (up, down, left, right), `manhattan(a, b)`, `chebyshev(a, b)`. Instance:
`get_bounds`, `set_solid_cells`, `in_bounds`, `is_solid`, `is_blocked(cell, ignore_actor = null)`,
`occupy(actor, cell) -> bool`, `vacate(actor) -> bool`, `move_occupant(actor, to) -> bool`
(frees the old cell at once, never displaces), `swap_occupants(a, b) -> bool` (one operation),
`get_occupant(cell)`, `has_actor(actor)`, `get_cell(actor)`.

### GridMover (`scripts/core/grid_mover.gd`, Node component under an actor `Node2D`)

| Member | Notes |
|---|---|
| `setup(grid, start_cell, start_facing = Vector2i.DOWN) -> bool` | Injects the grid and places the actor. Needed again after re-entering the tree. |
| `try_step(dir) -> bool` | The whole movement API. True if a step started. Blocked = turn only (false). Busy = false. **Never reads input or input locks**, so NPC movers keep walking during dialogue. |
| `place(target, new_facing = Vector2i.ZERO) -> bool` | Non-animated reposition (spawn, leash snap). Not a step. |
| `release()`, `is_moving()`, `get_grid()`, `can_swap_into(target)` | `release()` runs on leaving the tree (vacates). |
| `swap_partner` | One mover (a trail follower) the mover may trade cells with while it is idle (D-024). |
| `cell`, `facing`, `step_time` (0.15 s) | |
| signals `step_started(from, to)`, `step_finished(cell)`, `facing_changed(dir)` | Drive animation from these (no velocity). |
| static `decide_step`, `is_direction` | Pure. |

`direction_input.gd` (RefCounted): `press`, `release`, `set_held`, `clear`, `current()` (most
recently pressed held key). `player_controller.gd` (player root): polls `move_*` in `_process`,
handles `interact` in `_unhandled_input`, honours the lock, `setup`, `get_mover`,
`try_move(held)`, `try_interact() -> Node`, `poll_input()`.

### TrailFollow (`scripts/puppy/trail_follow.gd`, RefCounted, puppy lane, shared seam)

Generic leader/follower. Knows nothing of the player, input or GameState. `bind(leader,
follower) -> bool` (also sets the follower as the leader's `swap_partner`), `unbind()`,
`reset()`, `place_near_leader() -> bool` (skips `excluded_cells`), `leash_max` (Manhattan,
default `DEFAULT_LEASH_MAX` 3; the puppy reads `follow.leash_max`), `excluded_cells` (e.g. door
cells), `is_bound`, `get_leader`, `get_follower`, `get_trail`, `leader_anchor`,
`is_follower_placed`, `update`, `bridge_lost_trail` (opt-in, default false: a follower within
the leash whose trail is lost walks back along `bridge_path` instead of snapping, when a path
within the leash exists; puppy-m1),
plus pure statics (`trail_target`, `needs_snap`, `choose_adjacent`, `choose_nearby`,
`bridge_cell(grid, follower_cell, head, leader_cell, follower)`, `bridge_path(grid,
follower_cell, head, leader_cell, follower, max_steps, anchor, leash)`, ...). Keep a reference: signal
connections don't keep it alive. Use for an NPC dog on a leash: `bind(owner_mover, dog_mover)`.

### Interactable (`scripts/core/interactable.gd`, Node, group `interactables`)

| Member | Notes |
|---|---|
| exports `interaction_id`, `dialogue_id`, `speaker`, `lines`, `marker`, `cells`, `follow_owner_cell` | |
| `get_cells()` | `follow_owner_cell` (the parent actor's live `GridMover.cell`, the step target mid-step) wins over `marker` (world map marker cells), which wins over `cells`. A moving NPC is found at its new cell. |
| `interact()` | Coroutine: `UI.play_dialogue(dialogue_id, speaker, lines, interaction_id, self)`. Ignored while `is_busy()`. |
| `ui` | Injectable facade (default: the `UI` autoload). |
| `has_cell`, `get_dialogue_key()` (`dialogue_id`, else `interaction_id`), `is_busy` | |
| static `world_of(node)`, `find_at(world, cell)` | `find_at`: the first Interactable on the cell in that world (tree order), else the first interact-trigger door, else null. |

### UI facade (`scripts/core/ui.gd`, autoload; lazy, idle until first use)

| Member | Notes |
|---|---|
| `await say(speaker, text, id = "")`, `await say_lines(speaker, lines, id = "")`, `advance()` | Lines queue into one dialogue. Lock `"dialogue"`, `dialogue_started` / `dialogue_ended`. |
| `await choose(options, allow_cancel = false) -> int` | 1–4 or arrows + Enter/E. Esc → -1 only if `allow_cancel`. Lock `"choice"`. |
| `bubble(node, text, secs = 2.0)` | Child of `node`, so it tracks it every frame. Non-blocking (no lock, no input). Freed with the node. A second bubble replaces the first. |
| `toast(text, secs = 2.0)` | Top center, non-blocking. |
| `await play_dialogue(dialogue_id, speaker, lines, fallback_id = "", source = null)` | The seam Interactable calls. |
| `set_dialogue_handler(callable)`, `clear_dialogue_handler()`, `has_dialogue_handler()` | Handler `func(dialogue_id: String, source: Node) -> bool` (may be a coroutine). `true` = handled; anything else plays the placeholder lines. One handler (the dialogue lane's). |
| queries `is_dialogue_open`, `is_choice_open`, `get_current_line`, `get_dialogue_id`, `get_queue_size`, `get_choice_options`, `get_choice_cursor`, `is_toast_visible`, `get_toast_text`, `get_bubble(node)`, `get_dialogue_box`, `is_built` | |
| `LOCK_DIALOGUE`, `LOCK_CHOICE`, `UI_LAYER` (10), `BUBBLE_BOTTOM` (-27), inner pure classes `DialogueQueue`, `ChoiceState` | |

### SceneRouter (`scripts/core/scene_router.gd`, autoload; idle until first use)

| Member | Notes |
|---|---|
| Registry `data/scenes.json` | `scenes.{id}.{path, spawns.{id}.{facing}, doors[{marker, to_scene, to_spawn, trigger}]}`. Spawn cells come from `spawn:<id>` map markers. `load_registry(path = DEFAULT_REGISTRY_PATH)`, `get_errors`, `get_scene_ids`, `has_scene`, `get_scene_path`, `get_spawn_ids`, `has_spawn`, `get_spawn_facing`, `get_doors`, `resolve_spawn`. |
| `await go_to(scene_id, spawn_id) -> bool` | Validate first, including that the spawn cell is inside the new map and not solid (failure: error, false, nothing changed) → `push_input_lock("scene_transition")` → fade out (`fade_time` 0.25 s; the first call snaps black) → **transactional swap**: the old world is detached but kept, the new world + doors are added, `player.setup(grid, spawn, facing)`. On success the persistent actors move over unplaced, the camera snaps and the old world is freed → **`Events.scene_changed`** (before the fade-in, lock still held, `is_transitioning()` true) → fade in → pop the lock. If `setup` fails (e.g. a node of the new world claimed the spawn cell in its `_ready`): the new world is freed, the old world comes back with the player and persistent actors on their previous cells, doors and camera restored, no `scene_changed`, the overlay clears, the lock is popped, returns false. **Rollback and NPCs (OQ-D13, resolved by D-038):** rollback re-places only the player and the persistent actors; an NPC (`scripts/npc/npc_actor.gd`) re-registers itself on its world grid when the old world re-enters the tree (at its last cell before `go_to` returns; deferred to the nearest free cell only if that cell was taken). Any other `GridMover` under a world still comes back off the grid, so keep spawn cells free of anything that occupies the grid. Re-entry while transitioning: warning, false. |
| `set_world_parent(node)`, `get_world_parent`, `get_world`, `get_current_scene_id`, `is_transitioning` | Main sets the world parent. |
| `get_player()` / `set_player(player)`, `get_camera()` | One persistent player (created on first `get_player()`), with the `FollowCamera` as its child. |
| `add_persistent_actor(node)`, `remove_persistent_actor(node)`, `get_persistent_actors()` | Travel with the player across swaps. Each places itself on `scene_changed`. The router never frees them. |
| `get_fade_alpha`, `FADE_LAYER` (100), `LOCK_REASON` | |

### Camera, doors, worlds, boot

| Script | API |
|---|---|
| `scripts/core/follow_camera.gd` (Camera2D, child of the player) | `follow(target)` (reparents), `get_target`, `set_map_rect(rect)`, **`refresh()` after any `zoom` change**, `get_view_size`, static `compute_limits`, `compute_position`, `compute_snap_offset`, `compute_bias`, `map_rect`. No smoothing. Limits follow viewport resizes on their own (D-037). Its `offset` is its own (1/64 px on a clamped odd view axis, D-180). |
| `scripts/core/window_fit.gd` (RefCounted, static) | `best_scale(base, usable, fraction)`, `plan(current, configured, usable, base, units_per_pixel = 1)`, `units_per_pixel(screen)`, `base_size()`, `configured_size()`, `opted_out(user_args)`, `fit(window)`. Skip it with the user arg `-- --no-window-fit`. `Main._ready` calls `fit` first; opening-flow keeps that call (D-037). |
| `scripts/world/door.gd` (Node, group `doors`) | Created only by SceneRouter from `data/scenes.json`. `marker`, `cells`, `to_scene`, `to_spawn`, `trigger` (`TRIGGERS`: `step` / `interact`), `router` (injected), `is_interact_trigger`, `has_cell`, `can_fire`, `open() -> bool`. Never fires while input is locked or its router is transitioning. |
| `scripts/world/world_map.gd` (world scene root) | Exports `scene_id`, `map_path`. `get_grid`, `get_map`, `get_markers`, `get_marker_cells(name)`, `get_marker_cell(name)`, `get_map_rect`, `get_map_pixel_rect`, `get_tile_layer`. Children `Tiles` (TileMapLayer) and `Actors` (y-sorted). Marker names `spawn:`, `door:`, `object:`, `area:<id>`, `waypoint:<id>` (world-m1, D-035). |
| `scripts/core/main.gd` (`Main`, `scenes/main/main.tscn`) | **Start modes (opening-flow, D-083):** `start_mode` (`AUTO` / `MENU` / `QUICK`, `Main.StartMode`), `ui` (injectable, handed to the directors), `user_args`, signals `booted(ok)` (**boot wiring done: in MENU mode the title is up and no world, player or puppy exists yet**) and `game_started(ok)` (**the first go_to finished and the player can act: wait for this, not `booted`**; QUICK fires both), `get_opening()` (the `OpeningFlow`, MENU only), static `resolve_mode(requested, is_current_scene, args)` and `wants_overlay(mode, args)`. QUICK is the debug quick-start (D-026) below: `router` (injectable), signal `booted(ok)`, `get_router`, `get_world_host`, `get_puppy`, `get_overlay`, `get_dialogue_director`, `get_npc_director`, `get_encounter_director`, `is_booted`, static `build_defaults(db)`. `_ready()` first calls `WindowFit.fit(get_window())` (display-fill, D-037), then installs the dialogue lane's DialogueDirector (D-031) via `_install_dialogue()` and the npc lane's NpcDirector (D-039, bound to Main's router) via `_install_npcs()`, both before the first `go_to`. [encounter-emma-cooper, D-052] It then adds the encounter lane's EncounterDirector (bound to Main's router; it takes its NPC director and puppy from Main) via the idempotent `_install_encounters()`, and `get_encounter_director()` returns it (null before `_ready`). The order is exactly `WindowFit.fit` -> `_install_dialogue()` -> `_install_npcs()` -> `_install_encounters()` -> first `go_to`. The opening lane replaces `_ready()` and keeps that order. |
| `scripts/core/debug_overlay.gd` (CanvasLayer 50) | F3 toggles (`_unhandled_input`). `router`, `puppy`, `ui` (injectable), `toggle`, `refresh`, `get_text`, `snapshot`, static `build_text`, `facing_name`. |
| `scripts/menus/` (opening lane, opening-flow; D-083 to D-089) | `OpeningFlow` (Node child of Main in MENU mode: `show_title`, `begin_game(profile, puppy)`, `get_title`, `get_screen`, `get_character_screen`, `get_gates`, `get_pause_menu`, `is_holding_puppy`, injectable `router` / `ui` / `quit` / `picker` / `dog` / `db`, signals `new_game_requested`, `credits_requested`, `character_chosen`, `creation_finished`, `game_started`). `NewGame` (profile, puppy, the one temperament draw), `CreationState` (selection), `TitleScreen`, `CharacterScreen`, `PuppyScreen` (over `CreationScreen`), `Preview` (the actual sprites through art's `PlayerVisual` and fur sheets, a swatch only as the no-import fallback), `MenuList` / `MenuStyle`, `FirstSpawn`, `FirstMeeting`, `HomeProgress`, `HomeGates`, `PauseMenu`. Contract: `scripts/menus/new_game.gd` is the only place a temperament is assigned. |
| `scripts/puppy/dog_controller.gd` (`scenes/actors/dog/dog.tscn`, puppy-m1, D-033) | Placeholder API kept: `follow` (TrailFollow, `bridge_lost_trail` on), `attach_to_player(router)`, `detach_from_player`, `follow_player`, `setup_follow(leader, grid, cell, facing)`, `refresh_color(db)` (also re-reads name + temperament from `GameState.puppy`), `get_mover`. Behavior: `brain` (`puppy_brain.gd`: FOLLOW / IDLE / HELD + REACT overlay), `get_state`, signal `behavior_changed`, `describe()` (observation text for Q). Hooks (mechanism only): `hold()` (stops following, clears the leader's swap partner), `approach(cell)` / `retreat(cell)` (one step, held only), `release()`, `react(kind)` (`curious` / `excited` / `uneasy`). NPC dog: `configure(name, temperament_id, color, db)` + `setup_follow(owner_mover, grid, cell)`, never touches GameState. Tests drive time with `auto_tick = false` + `tick(dt)`. |
| `scripts/puppy/dog_controller.gd` additions (puppy-m2, D-063 to D-068; additive, listed contract change, `planned` until the merge) | Signal `pose_changed(pose)`. Constants `POSES` (`stand`, `sit`, `lie_down`), `POSE_STAND`, `POSE_LIE_DOWN`, `DISCOVERY_GROUP`, `BED_MARKER`. Exports `pose_cue_enabled`, `leash_line_enabled` (art's switches). Injectables, all default null or empty: `ui`, `state` (`PuppyState`), `memory` (`NpcMemory`), `encounter_probe` (`Callable`), `leash_state`, plus `needs` (`NeedsData`). Methods: `get_pose() -> String`, `get_rest_toward() -> Vector2i`, `play_homecoming() -> String` (day-flow calls it), `kneel() -> bool`, `get_kneel_cooldown() -> float`, `refresh_leash_line()`, `get_leash_anchor() -> Node2D`, `is_leash_line_visible() -> bool`, static `recognition_subject(name)`. Code-built children `PoseCue` and `LeashLine`. While `EncounterDirector.is_active()` is true (found through `Main.get_encounter_director()`) the new behavior is suspended. A foreign `hold()` takes over a hold this lane's own discovery or homecoming sequence owns. `PuppyBrain` adds `set_conditions(stressed, tired)` and the `lie_down` action. `BehaviorData` adds `DOG_EMOTE_KINDS` / `is_dog_emote_kind()` (`happy`, `sleepy`) and the kneel lines; **`EMOTE_KINDS` / `is_emote_kind()` are unchanged**. |
| `scripts/puppy/dog_controller.gd` additions (home-actions, D-230; additive, listed contract change, `planned` until the merge) | `get_hold_generation() -> int` (bumped on every hold transition and on a `hold()` that arrives while already held), `acquire_hold_lease(borrow_generation := -1) -> int` (token > 0 or 0; an unheld puppy is taken as owner `action`, a held one is borrowable only at the recorded generation), `hold_lease_valid(token)`, `release_hold_lease(token)` (releases the hold only if the lease owns it), `set_action_pose(pose)`, `clear_action_pose()`, `play_hop()`, `play_bob(count, px)` (held only, whole pixels, all cleared on release, generation bump, scene change and tree exit). `hold()` behaves as before. Notes: `docs/lanes/puppy.md`. |
| `scripts/puppy/leash.gd`, `leash_line.gd` (puppy-m2, D-068, owner decision PD-4 Option A) | `Leash.attach(state = GameState) -> bool` (opening-flow calls it after the leash is collected; refused unless `day1.has_leash` is true), `Leash.detach(state) -> bool` (day-flow calls it when the walk is confirmed finished; never touches `day1.has_leash`), `Leash.is_attached(state) -> bool` (strict Bool, encounter and visuals read it). **`leash.attached` is a Bool flag written only by `leash.gd`** (a source scan test enforces it). `LeashLine` is a code-built outdoor line child of the puppy, with no effect on following. |
| `scripts/puppy/puppy_needs.gd`, `needs_data.gd`, `dog_path.gd`, `data/puppy/needs.json` (puppy-m2, puppy-owned) | `PuppyNeeds` pure static rules (`update_levels`, `walk_cost`, `discovery_plan`, `kneel_relief`, `recognition`, `homecoming`). `NeedsData` D-027 loader for the provisional numbers (A-026). `DogPath.shortest_path(grid, from, goals, actor, avoid, max_steps)`. |
| Discovery contract (puppy-m2 with world-m2, D-065) | A discovery is an `Interactable` in the group **`discovery`**, and its `interaction_id` is the id, used verbatim. The only trigger is the player's E (`Events.interaction_requested`). No public react API and no new `Events` signal. **world owns `walk.discovered.<id>` and the dialogue. The puppy lane alone writes the Bool flag `puppy.discovered.<interaction_id>` and applies Confidence +2, once, at the end of a completed investigation.** A repeat reacts again but never rewards again. |

| `scripts/world/camera_framing.gd` (RefCounted, static, world-m1) | `MAX_ZOOM` (3), `bounds_of(points)`, `center_of(points)` (bounding-box center, pixel-rounded), `is_valid_zoom(z)` (int 1..3 only, OQ-D7), `fits(points, view, zoom, margin)`, `best_zoom(points, view, max_zoom, margin)`. |
| `scripts/world/camera_focus.gd` (Node, world-m1, D-036; the encounter lane adds it to its own nodes) | `router` (injectable, null = autoload), `focus(targets, zoom = 1) -> bool` (Node2D targets tracked live, `Vector2` points fixed; `zoom` a Variant so a float is refused), `release()` (idempotent; automatic on `Events.scene_changed` and `_exit_tree`), `is_focused`, `get_zoom`, `get_center`, `get_anchor`, `ANCHOR_NAME`. A `top_level` anchor under the persistent player holds the camera while focused; it calls `refresh()` after every zoom change and `follow()`s the player again on release. Known non-blocking follow-ups (detached targets, non-finite points, two helpers at once, rollback while focused): `docs/lanes/world.md`. |

Canvas layers: world 0, UI 10, debug overlay 50, fade 100.

### Map markers (world lane; `data/maps/*.json`, read with `get_marker_cell(s)`)

| Kind | Meaning | Contract |
|---|---|---|
| `spawn:<id>` | Arrival cell for `data/scenes.json` spawns | Walkable, beside (never on) its door. |
| `door:<id>` | Door cells for the registry's doors | Walkable. |
| `object:<id>` | A solid prop cell; its Interactable sits on the marker | Has a walkable neighbor. |
| `area:<id>` | A multi-cell region. `area:encounter` = Rect2i(28,15,18,10) in the neighborhood | All walkable. |
| `waypoint:<id>` | **NPC routine stop (D-035, agreed with npc-m1).** One cell each. The world lane owns where; the npc lane owns which order, timing, idle actions and facing (`data/npcs/`). | Walkable; reachable from every spawn; outside `area:encounter`; not on or 4-adjacent to a door or spawn cell; never a chokepoint. Tested in `tests/world/test_waypoints.gd`. |

Neighborhood waypoints (exact names, D-035): `waypoint:park_bench` (14,16),
`waypoint:park_entrance` (10,14), `waypoint:porch_plants` (14,7), `waypoint:path_loop_1`
(4,16), `_2` (19,16), `_3` (19,23), `_4` (4,23) (clockwise from the north-west, joined by
straight runs of `path`), `waypoint:sidewalk_park` (12,12). The npc loader validates its
waypoint names against the world's markers (D-027) and keeps NPCs off spawn and door cells
(OQ-D13). New waypoints: request them in `docs/lanes/npc.md`. The source of truth for cells is
the map; `docs/lanes/world.md` mirrors it, and a test checks that mirror.

### Dialogue (`scripts/dialogue/`, dialogue lane)

| Script | API |
|---|---|
| `dialogue_rules.gd` (RefCounted) | `validate_condition(cond)` / `validate_effect(effect)` -> problems, `evaluate(cond, state) -> bool`, `apply(effect, state) -> {changes}`, `register_condition(key, evaluator, validator)` / `register_effect(key, applier, validator)` (npc-m2 extension point), `has_condition`, `has_effect`. |
| `dialogue_db.gd` (RefCounted, D-027 loader) | static `load_default(rules)`, `load_dir(path, rules)`, `load_files(paths, rules)`, `from_data(data, source, rules)`; `has(id)`, `get_dialogue(id)`, `list_ids()`, `get_source(id)`, `get_errors()`, `get_rules()`. |
| `dialogue_runner.gd` (RefCounted, UI-free) | `new(db, state = null)`, `start(id)`, `advance()`, `choose(i)`, `cancel()`, `current()`, `is_finished()`, `is_choice()`, `get_dialogue_id()`, `get_trail()`. |
| `dialogue_director.gd` (Node, child of Main) | Injectable `ui` / `db` / `state` (default: UI, lazy `DialogueDB.load_default()`, GameState). Registers `handle` with `UI.set_dialogue_handler` on enter, clears it on exit if still its own. `await handle(dialogue_id, source) -> bool`, `is_running()`, `get_db()`, `HANDLER_META`. |

### NPC (`scripts/npc/`, npc lane, npc-m1)

| Script | API |
|---|---|
| `grid_path.gd` (RefCounted, static) | `find_path(grid, from, to, avoid = []) -> Array[Vector2i]` (4-direction BFS over static solidity, `neighbors4` tie-break, ignores actors, `[]` when none), `is_walkable(grid, cell, avoid, target)`. |
| `npc_db.gd` (RefCounted, D-027 loader) | `load_default()` (`data/npcs/*.json`), `load_dir`, `load_files`, `from_data`, `get_errors`, `has`, `get_def(id)`, `list_ids`, `list_for_scene(scene_id)`, `get_source`, `ROUTINE_DEFAULTS`, `ACTIVITIES`, `FACINGS`. Optional def key `step_time_s` (seconds per tile, `DEFAULT_STEP_TIME_S` 0.15, `MAX_STEP_TIME_S` 2.0; npc-m2). static `resolve_route(def, world) -> {waypoints, errors, ok}`: on a map with any `waypoint:*` marker (the world-m1 marker contract, `docs/lanes/npc.md`) markers are required and validated; on a map without them the `cell` fallbacks are used (A-015). Never on solid, out-of-bounds, `door:*` or `spawn:*` cells. npc-m3: optional def keys `companion` `{name, temperament, color}` (all validated; normalized only when present) and `repeat_notice_bubble` (String, default `""`). |
| `npc_routine.gd` (RefCounted, pure FSM) | States `IDLE`, `MOVING_TO_WAYPOINT`, `AMBIENT_ACTIVITY`, `NOTICING_PLAYER`, `INTERACTING`, `RETURNING_TO_ROUTINE` (spec 03 §6; COOLDOWN is a flag). `setup(waypoints, routine, grid, avoid, start_index, notice_bubble)`, `tick(dt, ctx{cell, moving, facing, player_cell, interacting}) -> [{step}|{face}|{bubble}]`, `step_result(started)`, `get_state`, `is_on_cooldown`, `is_greeting_armed`, `get_waypoint_index`, `start_cooldown()` (npc-m2, D-046: a fresh cooldown, greeting disarmed). The 8 s cooldown starts at the greeting bubble, and a closed conversation starts a fresh one. Never starts a dialogue; blocked = wait, retry, re-plan (`blocked_replans`), skip. |
| `npc_actor.gd` (`scenes/actors/npc/npc.tscn`: `GridMover`, `Body`, `FacingIndicator`, `Interactable`) | `configure(def, waypoints, avoid, start_index)`, `place_on(grid, cell, facing) -> bool`, `watch(player_mover)`, `ui` (injectable), `auto_tick` + `tick(dt)`, `get_npc_id`, `get_state`, `get_routine`, `get_mover`, `get_interactable`, static `reserved_cells(world)`, static `nearest_free_cell(...)`. Interactable `interaction_id` = `npc.<id>`, `dialogue_id` from data, `follow_owner_cell`. Re-registers on its world grid when it re-enters the tree (D-038). **Encounter additions (S3/S4, D-050, additive, encounter-emma-cooper):** `take_control() -> bool` (false when not configured or not placed), `release_control()` (calls `routine.start_cooldown()` when it exists), `is_controlled()`, `control_step(dir) -> bool` and `control_face(dir)` (only while controlled; a blocked step only turns), `set_talk_override(c: Callable)`, `clear_talk_override()`, `has_talk_override()`, `play_dialogue(dialogue_id, speaker, lines, fallback_id, source)` (the facade the actor installs as its Interactable's `ui` only while an override is set, forwards to the real UI otherwise), and the signal `talk_override_ended` (emitted when the override is cleared or replaced). `play_dialogue` with an override returns when the override's coroutine finishes **or** the override is cleared or replaced, whichever comes first, so the Interactable's busy flag can never outlive a torn-down owner (owner playtest 1: an override owner freed mid-talk made E on her dead). The signal is internal wiring: other lanes do not connect to it. While controlled the routine runs with `interacting = true` and its actions are discarded. Leaving the tree clears the override but not the control. npc-m3: `get_companion() -> Node` (her companion dog, or null when none or freed) and `set_companion(dog)` (called by `NpcCompanion.spawn`). |
| `npc_director.gd` (Node, child of Main, D-039) | Injectable `router` / `ui` / `db`. On its router's `Events.scene_changed` (only while that router transitions) it spawns each matching NPC into the world's `Actors` on its first free valid waypoint, watching the player. `spawn_for(scene_id, world)`, `get_npcs`, `get_npc(id)`, `get_errors`. No duplicates per id per world. npc-m3: `spawn_for` also spawns a def's `companion` (`NpcCompanion.spawn`, one error and no dog on failure), and `_ready` adds the `NpcMemoryWiring` child. |
| `npc_memory.gd` (RefCounted, npc-m2, D-044) | `NpcMemory.new(state = GameState, events = Events)`. Record in `GameState.npcs[id]`: `met`, `interactions`, `completed`, `relationship` (`stranger` / `acquaintance`; `familiar` / `friendly` reserved), `tags`, `last_outcome`, `concerns`, `familiarity` (raise-only: `unfamiliar` < `met` < `comfortable`). Reads: `get_record` (normalized copy), `has_met`, `get_relationship`, `has_tag`, `knows_puppy_name`, `knows_player_name`, `get_last_outcome`, `get_concerns`, `get_familiarity(id, subject)`, `get_errors`. Writes: `record_met`, `record_interaction(id, {event_id, outcome, tone, tags?, concern?, familiarity?, resolves?})` (S7; `resolves` (npc-m3, D-111) closes the named concerns, own or already open, atomically with the same interaction; all-or-nothing, idempotent by `event_id`; omitted or `""` concern = none), `acknowledge(id, concern_id)`, `raise_familiarity(id, subject, level)`. `select_variant(id)` -> `{variant: concern_open / concern_resolved / outcome / met / first_meeting, ...}`. Emits `npc_event_recorded` once per new tag, after the write. A concern needs tone `stressful` and is never a boundary tag; a record may hold distress and `requested_more_space` together. Learned names are the tags `learned_puppy_name` / `learned_player_name`. |
| `world_phase.gd` (RefCounted, npc-m2, D-045) | `WorldPhase.new(state, events).set_phase(phase) -> bool` (valid `GameState.WORLD_PHASES` String that differs from the current one; emits `world_phase_changed` once; same phase = silent false; invalid = error, false), `get_errors`. |
| `npc_dialogue_rules.gd` (RefCounted, static, npc-m2, D-044) | `register(rules: DialogueRules, memory: NpcMemory) -> bool` (atomic): condition `npc` (`{npc, variant[, outcome, tone]}`, `{npc, tag}`, `{npc, relationship}`) and effect `npc_event` (`{npc, acknowledge}`, `{npc, met: true}`, `{npc, interaction: {...}}`). Production wiring is npc-m3's. |
| `npc_companion.gd` (RefCounted, static, npc-m3, D-110) | `spawn(world, owner, companion) -> Node` (the NPC-mode `DogController` named after the companion, beside the owner as her bound follower, one per world, never on a door or spawn cell; null after a `push_error`), `find(world, dog_name = "") -> Node`. Header = contract. |
| `companion_keeper.gd` (Node, child of the companion, npc-m3, D-110) | `static attach(dog, owner)`. After a failed scene swap is rolled back and the world re-enters the tree, puts the companion back on the grid beside the owner as her follower (the repair that was the encounter's `CooperKeeper`). |
| `npc_encounter_memory.gd` (RefCounted, static, npc-m3, D-111) | `interaction_for(encounter_id, outcome, tags, npc_id) -> Dictionary` (the `record_interaction` body, `{}` for an unknown outcome), `sync(memory, state, npc_id, encounter_id) -> bool` (idempotent), `tags_flag(encounter_id)`. |
| `npc_memory_wiring.gd` (Node, child of `NpcDirector`, npc-m3, D-112) | Created by `NpcDirector._ready` (`attach`). Injectable `memory` / `state` / `dialogue_director` / `encounter_director` / `npc_db`. Registers the `npc` rules, builds one `DialogueDB` from `data/dialogue/*.json` plus `data/npcs/dialogue/*.json` and assigns it to the dialogue director while its `db` is null, records `met` on `Events.dialogue_ended("npc.<id>")` for known NPCs, syncs the encounter, and sets Emma's short `repeat_notice_bubble` one frame after a scene change. Safe standalone; disconnects on teardown. |
| `npc_petting.gd` (RefCounted, npc-m4, D-160) | Mrs. Wilson's petting scene rules from `data/npcs/petting/<npc>.json`: `load_default()`, `resolve(npc_id, choice, puppy)` (pure, deterministic), `perform(memory, state, npc_id, choice, presenter)` (records once through `NpcMemory`, rewards once only when the record is new), static `register(rules, memory, petting, presenter)` (the dialogue effect `npc_petting`). `NpcMemoryWiring` (D-161) registers it and gives a completed NPC her repeat bubble. Header = contract. |
| `npc_conversation_gate.gd` (RefCounted, npc-m5, D-191) | The NPC conversation gate, published for L4 / home-actions: `NpcDirector.get_conversation_gate()`; `hold(owner)` / `release(owner)` suppress every NPC greeting bubble while an outdoor choreography runs (and remove showing ones); `is_conversation_active()`, `get_phase()`, `get_holds()` read-only. Reset on scene change and return to title. Details and guarantees: `docs/lanes/npc.md` "npc-m5". |

### Encounter (`scripts/encounter/`, encounter lane, encounter-emma-cooper, merged in PR #9)

Full contract: each script's header, and `docs/lanes/encounter.md` (published interface, as built, known limits).

| Script | API |
|---|---|
| `encounter_director.gd` (Node, child of Main, D-052) | Installed by `Main._install_encounters()`. Injectable `router` / `ui` / `db` / `talk_db` / `state` (null = the autoload or the default data) and `npc_director` / `puppy` (null = Main's). Signal **`encounter_completed(encounter_id, outcome, tags: PackedStringArray)`**, declared on the director: it forwards the controller's `completed`, once, after the record, the tags flag and the stat changes are in place (no new `Events` signal). `is_active()` (a controller exists and is live), `get_controller()`, `build_for_current_world()`, `get_db()`, `get_router()`, `get_errors()`. On its router's `scene_changed` (only while that router transitions) it builds the encounter for the neighborhood unless `emma_cooper` is completed. It rebuilds after a cancelled conversation and after a failed swap that the router rolled back. It owns **Q** (`observe`) and **Space** (`actions`) in `_unhandled_input` and never reads them in `_input`. puppy-m2: ignore Q for your own puppy while `is_active()`. |
| `encounter_controller.gd` (Node, child of the director, outside the world) | `setup(args) -> bool`: required `world`, `emma` (NpcActor), `cooper` and `puppy` (DogControllers), `player` (the router's player); optional `router`, `ui`, `db`, `talk_db`, `state`. `is_active()`, `is_busy()`, `get_session()`, `get_zone()`, `observe_lines() -> Array[String]` (Q), `request_menu() -> bool` (Space, fire-and-forget: it opens the menu in the background, only while observing or greeting and not busy), `teardown(reason)` (idempotent). Signals `completed(encounter_id, outcome, tags)` and `teardown_done(reason)`. Teardown reasons: `completed`, `cancelled`, `scene_changed`, `world_detached`, `world_freed`, `controller_freed`. Holds the input lock reason `encounter` and the no-swap guard (player/puppy swap off) from staging to the end. |
| Tags flag `encounter.emma_cooper.tags` | `GameState` flag, an Array of Strings from the 13-tag vocabulary (S9) in vocabulary order. Always present on a completed record. Read it with `GameState.get_flag("encounter.emma_cooper.tags", [])`. |
| `temp_cooper_spawner.gd`, `cooper_keeper.gd` | **Deleted by npc-m3 (S6, D-110).** Their jobs live in the NPC lane: `scripts/npc/npc_companion.gd` and `scripts/npc/companion_keeper.gd` (NPC table above). |

### Audio (`scripts/audio/`, audio lane, audio-m1, merged in PR #17)

Full contract: each script's header, and `docs/lanes/audio.md`. There is no fifth autoload (D-004, D-100): the music and sounds are one node under `Main`. It only listens; it never reads input and never holds an input lock. Signatures below were checked against the merged code.

| Script | API |
|---|---|
| `audio_director.gd` (Node, child of Main, PROCESS_MODE_ALWAYS) | Installed by `Main._install_audio()`, which runs after `_install_encounters()` and before `_install_opening()` (keep that order). `Main.get_audio_director()` returns it (null until `_install_audio()` has run). Injectable `catalog`, `rng`, `events`, `state`, `clock`, `encounter_probe`, `settings_path`. `bind_main(main)` (arms on `game_started(ok)`, hooks the encounter director's `encounter_completed`), `bind_encounters(director)`, `bind_opening(flow)` (`title_shown` calls `reset_session()`); all idempotent. `get_level(channel: String) -> int` and `set_level(channel: String, level: int) -> int`, channel `"music"` or `"sfx"`, level 0 to 10 (clamped), both return -1 for an unknown channel; `set_level` returns the new level, applies it to the bus and saves it to `settings_path`. `reset_session()` (public, idempotent: disarms gameplay sounds, clears the timers and remembered scene, stops the steps, returns music to the home loop), `arm()`, `is_armed()`, `play_menu_sound(id) -> bool` (`menu_move`, `menu_confirm`, `menu_back`; never guarded), `bus_report(channel) -> String`. Test reads: `get_current_music`, `get_playing_music`, `get_play_log`, `clear_play_log`, `get_music_start_count`, `is_crossfading`, `finish_fade`, `get_scene_id`. |
| `Main` (listed change, D-100, D-104) | `get_audio_director()`, `audio_settings_path: String` (tests only; `""` = `user://settings.cfg`, a settings file and not a save game). |
| `OpeningFlow` (listed change, D-104) | signal `title_shown` (every time the title is shown; day-flow's return to the title emits it through `show_title()`), `audio` (the director, set by Main), `open_settings(source: String) -> bool` (`"title"` or `"pause"`; false when already open, the Credits panel is open, or `audio` is null), `get_settings_panel() -> Node`. |
| `MenuList`, `TitleScreen`, `PauseMenu` (listed change, D-104) | `MenuList.moved(id)` (a real cursor change only), `TitleScreen.settings_chosen`, `PauseMenu.settings_requested`. A Settings entry sits between Continue and Credits on the title, and between Resume and Credits in the pause menu. |
| `audio_catalog.gd`, `audio_levels.gd`, `music_rules.gd`, `sfx_rules.gd`, `volume_panel.gd` | Data and rules behind the director: `AudioCatalog.load_default()` (reads `data/audio/audio.json`), `AudioLevels` (`get_level`, `set_level`, `step`, `load_from`, `save_to`, `get_errors`, static `db_for(level)`, `bus_for(channel)`), static `MusicRules.track_for_scene`, `SfxRules.may_play(kind, ctx)` and `stat_cue`, and `VolumePanel` (`open`, `close`, `is_open`, signal `closed`). Other lanes do not call these. Sound rules (D-102): no failure or distress sound anywhere, and loading, resets and every encounter outcome are neutral. |

### Day (`scripts/day/`, day lane, day-flow, `planned` until the merge)

Full contract: each script's header, and `docs/lanes/day.md`. There is no extra autoload: `DayFlow` is a node under `Main`, installed in MENU mode only. day-flow reads encounter, NPC-memory and puppy data and never writes them (D-124). Its writes are `day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, `day1.play_seconds`, `leash.attached` through `Leash.detach()`, and the world phase through `WorldPhase.set_phase()`.

| Script | API |
|---|---|
| `day_flow.gd` (`DayFlow`, Node, child of Main) | Installed by `Main._install_day()` (MENU mode only), reached with `Main.get_day_flow()`. Tick-driven from its own `_process`, so it is pause-safe (D-121). Signals `walk_started`, `finish_prompted`, `finish_confirmed`, `end_card_requested(title, lines)`, `walk_finished`. Injectables `router`, `ui`, `state`, `world_phase`, `puppy_getter`, `dog`, `data`, `events`, `player_getter`, `memory`, `npc_db`, `encounter_director`, `show_card`, `playtime_log_path`, `finish_sequence_enabled`. `on_game_started(ok)`, `refresh_phase() -> bool`, `is_prompt_active()`, `is_finish_pending()`, `clear_finish_pending()`, `is_finish_running()`, `get_clock()`, `get_session_seconds()`, `get_session_serial()`, `reset()` (idempotent, a fresh session). Locks it owns: `day_finish`. |
| `end_card.gd` (`EndCard`, Node) | `show(title, lines, options) -> bool` (once per instance), `close()` (idempotent), `is_open()`, `get_beat()`, signals `beat_changed(beat)` and `closed`. Two beats: the title and four lines with "Continue", then "Thanks for playing" with "Back to the menu" and "Quit". Esc does nothing. Lock `day_end`, popped exactly once. |
| `outing.gd`, `reflection_sources.gd`, `reflection_rules.gd`, `day_data.gd`, `playtime_clock.gd` | Pure helpers: `Outing.should_prompt(scene_id, state)`, `take_snapshot(puppy)`, `deltas(snapshot, puppy)`, `milestone_phase(state)`, `advances(current, target)`; `ReflectionSources.collect(...)`; `ReflectionRules.build(sources, data)`, `expand(text, sources, data)`; `DayData.load_default()` (reads `data/day/day.json`, D-027 loader); `PlaytimeClock` (`tick`, `seconds`, `format`, `append_to`). Other lanes do not call these. |
| `Main` (listed change, D-120, D-127) | `get_day_flow()`, `request_return_to_title() -> bool`, `return_to_title() -> bool` (MENU mode only; false and no change while a dialogue, choice or the pause menu is open, a transition runs or no game is running), `can_return_to_title()`, `is_returning_to_title()`, signals `returning_to_title` (the session is still intact) and `returned_to_title` (the title is up, `GameState` fresh), lock `returning`. |
| `SceneRouter` (listed change, D-127) | `reset_session(while_black: Callable = Callable()) -> bool`: fade to black, free the loaded world, reset the persistent player and the camera, run `while_black`, fade back. |
| `OpeningFlow`, `HomeGates` (listed change, D-127) | `OpeningFlow.reset_for_title(new_dog)` (emits `title_shown`), `HomeGates.reset()`. |
| World phase (spec 03 §12, agreed 2026-12-08) | `GameState.world_phase` is written only by day-flow, through `WorldPhase.set_phase()`, and never lowers: `FIRST_EXIT`, then `EXPLORING` (first discovery or park arrival), then `LATER_WALK` (Emma's encounter completed), then `RETURN_HOME` (the player confirms "Done with the walk for today? Yes"). Table in `docs/lanes/day.md`. |

## 11. First-outing shared interface (S1–S9)

[plan] From the first-outing plan ([`mvp-plan.md`](../mvp-plan.md) §8, spec 06 §2.1). The
encounter and npc-m2 `design.md` files confirm the exact names at their owner checkpoints. After
that, changing a point is a contract change (§6), listed in both lanes' notes.

| # | Point | Owner | Rule |
|---|---|---|---|
| S1 | Encounter id `emma_cooper` and its fixed list of outcome ids | encounter | **Settled:** id `emma_cooper`. Outcomes `POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`, `OVERWHELMED`, `DECLINED` (polite, no stat penalty). See `docs/lanes/encounter.md`. npc-m2 uses them only as strings in fixture tests. |
| S2 | Completion record | encounter writes, npc and day read | Existing core `GameState.record_encounter` / `is_encounter_completed` / `get_encounter`, unchanged. The encounter never writes `GameState.npcs`. npc code never writes `GameState.encounters`. |
| S3 | Taking control of Emma: pause her route, let the encounter face and step her, resume | encounter adds it, as a listed change to `scripts/npc/npc_actor.gd` | **Settled:** `take_control()`, `release_control()`, `is_controlled()`, `control_step(dir) -> bool`, `control_face(dir)` on `npc_actor.gd`. Additive, with tests. See `docs/lanes/encounter.md`. npc-m2 doesn't change those functions. Other npc-m2 edits to the actor (per-NPC speed, recording "met") may conflict a little at merge, and whoever merges second resolves it, keeping both. |
| S4 | Who handles E on Emma | encounter (Slice A) | **Settled:** a talk override on the actor (`set_talk_override(c)`, `clear_talk_override()`, same file as S3). While `emma_cooper` isn't completed, E starts the encounter. After that, her normal (memory-aware) dialogue plays. Cleared on completion, cancellation, scene change and when the encounter is freed. See `docs/lanes/encounter.md`. |
| S5 | Cooper, temporary | encounter | **Superseded by S6 (npc-m3, D-110).** It was `scripts/encounter/temp_cooper_spawner.gd`, marked TEMPORARY, with `cooper_keeper.gd`; both are deleted. Cooper is now Emma's permanent companion (below). The encounter takes him from her actor (`get_companion()`) and never spawns or frees him. |
| S6 | Cooper, permanent | npc-m3 | **Built (npc-m3, D-110).** `data/npcs/emma.json` has a `companion` `{name, temperament, color}` (validated by `NpcDB`). `NpcDirector` spawns him through `NpcCompanion.spawn` as Emma's bound follower (one per world, never on a door or spawn cell) and her actor exposes him: `NpcActor.get_companion()` (null once he is freed). A `CompanionKeeper` child puts him back on the grid after a rolled-back scene swap. The encounter's `dog` data section stays and is pinned equal to the companion by a test. Cooper's routine is following Emma. |
| S7 | Outcome → Emma's memory | npc-m3 | **Built (npc-m3, D-111, D-112).** `NpcEncounterMemory.sync(memory, state, npc_id, encounter_id)` records ONE `record_interaction` per encounter from the stored outcome and the tags flag (idempotent by `event_id` = the encounter id), from the encounter director's `encounter_completed` signal and again on each scene entry. Mapping (tone, concern, familiarity per outcome; the two boundary tags) in `scripts/npc/npc_encounter_memory.gd` and `docs/features/npc-m3/design.md` §4. OVERWHELMED with `recovered` uses npc-m2's new optional interaction key `resolves` (D-111), not a second record. The encounter writes none of it and never reads the memory. |
| S8 | Where the greeting happens | encounter design, owner approval | **Settled (Option A):** the conversation happens where Emma stands, then a staging walk of at most 8 steps to the nearest cell with room. If there is no room, the player watches from where they are or says goodbye. `area:encounter` is not used, and her route and waypoints are untouched (D-035). See `docs/lanes/encounter.md`. |
| S9 | Behavior tags for the reflection | encounter defines; npc-m3 stores; day-flow reads | **Settled:** 13 tags (`asked_questions`, `observed_first`, `declined_politely`, `watched_from_distance`, `approached_gradually`, `noticed_discomfort`, `stepped_back`, `asked_owner`, `ended_early`, `pushed_past_discomfort`, `recovered`, `greeted`, `walked_away`), delivered as the flag `encounter.emma_cooper.tags` and the signal `EncounterDirector.encounter_completed(id, outcome, tags)`. `stepped_back` means the player gave them more room, not that the player stepped back. See `docs/lanes/encounter.md`. day-flow builds the reflection from `GameState.encounters`, NPC memory (through the npc API), `walk.discovered.*` flags and its own stats snapshot, never from encounter internals. |

The leash's attached state (PD-4, **settled, Option A**, [spec 09](../specs/09-owner-decisions-2026-12-07.md), D-068) is a puppy-lane helper:
opening-flow calls `Leash.attach()` after the leash is collected, day-flow calls `Leash.detach()` when the outing is confirmed finished and
then the puppy's `play_homecoming()`, and the encounter and visuals read `Leash.is_attached()`. `leash.attached` has one writer
(`scripts/puppy/leash.gd`); `day1.has_leash` keeps meaning "collected" and is never cleared on Day 1.

