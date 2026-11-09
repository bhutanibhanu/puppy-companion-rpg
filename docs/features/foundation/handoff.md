# Feature Handoff: foundation

## Goal
A shared Godot 4.7.2 base that every parallel lane builds on: project config, core contracts, data models, a playable graybox, headless tests, and docs (design.md §1).

## Files changed
```
 CLAUDE.md                                              |  58 ++-
 README.md                                              |  45 +-
 assets/characters/.gitkeep                             |   0
 assets/props/.gitkeep                                  |   0
 assets/tiles/placeholder_tiles.png                     | Bin 0 -> 389 bytes
 data/balance/.gitkeep                                  |   0
 data/balance/puppy.json                                |  15 +
 data/dialogue/.gitkeep                                 |   0
 data/encounters/.gitkeep                               |   0
 data/maps/house.json                                   |  28 ++
 data/maps/neighborhood.json                            |  45 ++
 data/npcs/.gitkeep                                     |   0
 data/player/presets.json                               |  47 +++
 data/puppy/breeds.json                                 |  29 ++
 data/puppy/temperaments.json                           |  39 ++
 data/scenes.json                                       |  24 ++
 docs/DECISIONS.md                                      |  28 +-
 docs/DEV_STATUS.md                                     | 185 +++++++--
 docs/OPEN_QUESTIONS.md                                 |  11 +-
 docs/adr/0000-record-architecture-decisions.md         |  53 +++
 docs/adr/0001-engine-godot-gdscript.md                 |  59 +++
 docs/adr/0002-pure-grid-movement.md                    |  66 +++
 docs/adr/0003-json-content-data.md                     |  64 +++
 docs/adr/0004-lanes-and-worktrees.md                   |  63 +++
 docs/features/foundation/design.md                     | 130 ++++++
 docs/features/foundation/handoff.md                    | 183 +++++++++
 docs/features/foundation/progress.md                   | 272 +++++++++++++
 docs/features/foundation/qa.md                         | 223 ++++++++++
 docs/features/foundation/state.json                    |   7 +
 docs/lanes/.gitkeep                                    |   0
 docs/mvp-plan.md                                       | 169 ++++++++
 docs/technical-design.md                               | 335 +++++++++++++++
 docs/visual-direction.md                               | 170 ++++++++
 docs/workflow/lane-prompts.md                          | 354 ++++++++++++++++
 docs/workflow/lanes.md                                 | 315 ++++++++++++++
 icon.svg                                               |   1 +
 project.godot                                          |  99 +++++
 scenes/actors/dog/placeholder_puppy.tscn               |  26 ++
 scenes/actors/player/player.tscn                       |  26 ++
 scenes/debug/.gitkeep                                  |   0
 scenes/main/main.tscn                                  |   6 +
 scenes/ui/dialogue_box.tscn                            | 118 ++++++
 scenes/world/house.tscn                                |  21 +
 scenes/world/neighborhood.tscn                         |  21 +
 scripts/core/content_db.gd                             | 248 +++++++++++
 scripts/core/debug_overlay.gd                          | 161 ++++++++
 scripts/core/direction_input.gd                        |  40 ++
 scripts/core/events.gd                                 |  20 +
 scripts/core/follow_camera.gd                          | 123 ++++++
 scripts/core/game_state.gd                             | 177 ++++++++
 scripts/core/grid_mover.gd                             | 229 +++++++++++
 scripts/core/interactable.gd                           | 152 +++++++
 scripts/core/main.gd                                   | 148 +++++++
 scripts/core/player_controller.gd                      | 125 ++++++
 scripts/core/player_profile.gd                         |  49 +++
 scripts/core/puppy_state.gd                            | 186 +++++++++
 scripts/core/scene_router.gd                           | 594 +++++++++++++++++++++++++++
 scripts/core/ui.gd                                     | 523 ++++++++++++++++++++++++
 scripts/core/world_grid.gd                             | 261 ++++++++++++
 scripts/dialogue/dialogue_box.gd                       | 150 +++++++
 scripts/encounter/.gitkeep                             |   0
 scripts/menus/.gitkeep                                 |   0
 scripts/npc/.gitkeep                                   |   0
 scripts/puppy/placeholder_puppy.gd                     | 180 ++++++++
 scripts/puppy/trail_follow.gd                          | 319 +++++++++++++++
 scripts/world/ascii_map.gd                             | 249 ++++++++++++
 scripts/world/door.gd                                  |  93 +++++
 scripts/world/placeholder_tileset.gd                   | 132 ++++++
 scripts/world/world_map.gd                             |  81 ++++
 tests/core/test_content_db.gd                          | 185 +++++++++
 tests/core/test_game_state.gd                          | 321 +++++++++++++++
 tests/core/test_grid_mover.gd                          | 383 +++++++++++++++++
 tests/core/test_interactable.gd                        | 384 ++++++++++++++++++
 tests/core/test_main_boot.gd                           | 362 +++++++++++++++++
 tests/core/test_project_config.gd                      | 106 +++++
 tests/core/test_puppy_state.gd                         | 184 +++++++++
 tests/core/test_scene_router.gd                        | 813 +++++++++++++++++++++++++++++++++++++
 tests/core/test_ui_queue.gd                            | 624 ++++++++++++++++++++++++++++
 tests/core/test_world_grid.gd                          | 261 ++++++++++++
 tests/fixtures/actors/ready_spawn_occupant.gd          |  11 +
 tests/fixtures/actors/setup_refusing_placed_player.gd  |  12 +
 tests/fixtures/actors/setup_refusing_player.gd         |  12 +
 tests/fixtures/content/invalid_breeds.json             |  15 +
 tests/fixtures/content/invalid_presets.json            |  13 +
 tests/fixtures/content/invalid_temperaments.json       |   8 +
 tests/fixtures/maps/invalid_map.json                   |  16 +
 tests/fixtures/maps/solid_spawn_map.json               |  15 +
 tests/fixtures/scenes/interact_door_scenes.json        |  19 +
 tests/fixtures/scenes/invalid_scenes.json              |  33 ++
 tests/fixtures/scenes/non_string_fields_scenes.json    |  31 ++
 tests/fixtures/scenes/ready_occupied_spawn_scenes.json |  17 +
 tests/fixtures/scenes/ready_occupied_spawn_world.tscn  |  17 +
 tests/fixtures/scenes/solid_spawn_scenes.json          |  15 +
 tests/fixtures/scenes/solid_spawn_world.tscn           |  13 +
 tests/puppy/test_trail_follow.gd                       | 713 ++++++++++++++++++++++++++++++++
 tests/run_tests.gd                                     | 131 ++++++
 tests/test_case.gd                                     |  51 +++
 tests/world/test_ascii_map.gd                          | 512 +++++++++++++++++++++++
 tools/make_placeholder_tiles.gd                        |  25 ++
 99 files changed, 12835 insertions(+), 42 deletions(-)
```

## How to run
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .` (or open the project in the editor). It boots into the house as "Sam" with puppy "Biscuit".
- Controls: WASD/arrows move, E interacts and advances dialogue, Enter confirms, 1–4 choose, Esc cancels, F3 toggles the debug overlay. Q (observe) and Space (actions) are mapped but unused.
- Test suite: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`. Expected: `199 passed, 0 failed`, exit 0.
- Boot smoke: `perl -e 'alarm 60; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300`. Expected: exit 0, zero `ERROR` lines.
- The perl alarm is there because headless Godot runs have hung in this environment.

## Expected behavior
- Boot: content-driven defaults (preset 0 "Sam", first breed/fur, curious "Biscuit"). The game fades in on the house with the player on `spawn:start` facing down and the puppy beside it.
- Grid movement: four directions, 0.15 s steps, held keys chain, the most recently pressed key wins. Walls, furniture and objects block, and pressing into them only turns the player.
- Puppy trail-follows the cells the player left. It snaps back past `leash_max` (provisional 3, Manhattan distance) and swaps places when the player walks into it. Placement on arrival and leash snaps never put it on a door. Its trail can still cross a door cell, which is harmless because the player can swap past it.
- E while facing the food bowl (house) or the sign (neighborhood) opens the dialogue panel. E/Enter advances it, and it closes without reopening. Input is locked while it's open.
- Stepping onto the house door fades to the neighborhood (`spawn:from_house`). The neighborhood door leads back (`spawn:from_outside`). The puppy comes along.
- Camera: the house is centered (smaller than the viewport); the neighborhood scrolls and clamps at its edges.
- F3 overlay: scene id, player cell and facing, lock reasons, dialogue state, puppy identity, stats and cell.
- Spec 03 contracts are reserved but unused: `GameState.npcs` and `world_phase`, `Events.world_phase_changed` and `npc_event_recorded`, `GridMover.try_step`, generic TrailFollow, moving-owner Interactable, tracking `UI.bubble`.

## Test plan
- Automated (199 headless tests in `tests/**`):
  - Project config (input map, exactly four autoloads, display settings).
  - PuppyState, GameState (locks, flags, encounters including double-record refusal, round-trip with npcs/world_phase), ContentDB validation.
  - WorldGrid (including a runtime-built TileMapLayer).
  - GridMover (code-driven steps while locked, never pushing, swaps).
  - ASCII maps (connectivity, markers, grid matching the map in both scenes).
  - SceneRouter (registry validation including non-string fields, transitions, a spawn on a solid cell refused before any change, failed player setup rolling back to the previous world (including a real `_ready` occupant on a spawn), door round trip, camera math).
  - Trail-follow (trail, leash, spawn placement, corridor swap, persistence across scenes).
  - UI facade (queue, choices, input hygiene, bubbles, toast).
  - Interactable.
  - An automated boot walkthrough (`tests/core/test_main_boot.gd`) covering boot, collision, following, bowl dialogue, door round trip and F3.
- Each subagent also checked fresh-checkout runs (no `.godot/`). The coordinator re-ran the suite and smoke after every task.
- Manual (needs a window, not yet done by the owner): the 9-item checklist in `docs/DEV_STATUS.md` → "Manual play checklist":
  - Window size and house centering.
  - Walking feel.
  - The puppy's one-cell gap, and how the swap looks.
  - Readability of the 10 px dialogue and 8 px overlay.
  - Fade look.
  - Neighborhood scroll and clamp.
  - Puppy placement on door arrival.
  - The sign dialogue.

## Known risks
- **QA round 1 (f6528ae) → T15 (b9e3d6f):** Codex's blocker (unchecked spawn cell in `SceneRouter.go_to`) and the verifier's loader crash on a non-string `facing` are fixed. Spawn walkability is still checked only at `go_to` time, not when the registry is validated.
- **QA round 2 (882ac79) → T16 (1fb3e38):** Codex's blocker (a failed player setup stranded the player after the old world was freed) is fixed. The swap is now transactional and rolls back fully.
- **QA round 3 (2b5836f): both SHIP.** Rollback re-places only the player and the persistent actors, so a future NPC in the old world would come back off the grid (OQ-D13, npc lane).
- **Asset import:** headless `--import` hangs here, and committed PNGs don't load without `.godot/` (D-022). The graybox avoids PNGs with a runtime TileSet. Real art and exports need an editor import (OQ-D6, OQ-D3). Nothing here was tested with imported textures.
- **`class_name` is avoided** (D-017). A lane that adds `class_name` to a referenced script will break fresh clones and CI.
- **Input model** (D-021, D-025): the UI consumes its keys in `_input` and gameplay uses `_unhandled_input`. A lane that reads `interact` in `_input` would bring back the dialogue-reopen loop. Look at `tests/core/test_ui_queue.gd` first if dialogue input misbehaves.
- **Locks are a set of per-caller reasons** (D-018). Two callers sharing a reason release each other's lock. `new_game()` clears all locks.
- **SceneRouter freed mid-transition** leaves the `scene_transition` lock held. That can't happen in normal play (noted in the T9 report).
- **Tests pin the graybox layout:** `test_interactable.gd` and `test_main_boot.gd` assume one Interactable per scene and fixed coordinates. world-m1 and opening must update them (lanes.md).
- **Test isolation:** tests that load a world with Interactables must inject a fresh UI and router, or `test_ui_queue`'s idle check fails (D-027).
- **Placeholder colors:** the golden puppy is close to the house floor color (DEV_STATUS).
- Where to look first: `scripts/core/scene_router.gd` (transitions), `scripts/puppy/trail_follow.gd` + `scripts/core/grid_mover.gd` (following/swap), `scripts/core/ui.gd` (dialogue input).

## Open questions
- Gameplay (design team), in `docs/OPEN_QUESTIONS.md`:
  - OQ-G1–G11, plus the new OQ-G12: should feeding and the leash gate the front door? The door is currently ungated (A-006).
- Dev:
  - OQ-D1: distance metric for encounters.
  - OQ-D2: tooling to reset NPC memory.
  - OQ-D3: exports.
  - OQ-D5: CI.
  - OQ-D6: art import.
  - OQ-D7: encounter zoom vs integer scaling.
  - OQ-D8: font readability.
  - OQ-D9: walking gap and feel.
  - OQ-D10: swapping places during greetings.
  - OQ-D11: frame counts.
  - OQ-D12: fur palette shape.
- Plan deviations the owner should confirm:
  - npc lane split: spec 03 M1–M2 before `encounter-emma-cooper`, M3–M5 after (D-016).
  - Lanes ship via PR, and the owner merges on GitHub (lane-prompts.md "Changes from the approved plan").
  - Breeds data is owned by the puppy lane (D-028).
- DECISIONS rows marked `planned (foundation)` flip to `active` when this merges to `main`.
