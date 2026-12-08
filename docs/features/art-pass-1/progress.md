# Progress: art-pass-1

_Plan generated 2026-11-16 from design.md (revision 2, approved with answers) · 21 tasks · supervised build, milestone mode after approval_

**Status: plan approved by the owner (commit 4f808c9). Build in progress, milestone mode.**

Plan alignment: mvp-plan @ d2f5aac · serves AC-11, AC-12, AC-13 · beats 1–5 (the art for every beat) · pending: PD-1 (final acceptance of the 2× indoor framing)

## How the work is split

- **PR 1: T1–T4.** The import proof, its tests and the reproducible fresh-clone procedure. It merges first so the other lanes
  learn the requirement. **PR 1 is not merged until the owner has confirmed the import instructions went to the planning
  chat** (T3, T4). **Confirmed 2026-12-03: the instructions are applied in this PR by the planning chat** (corrected: `.uid` tracked, import in every lane, OQ-D6 still open). The owner merges.
- **PR 2: T5–T21.** Art integration, with the Retriever review gate (G3, T13). The owner merges.
  PR 2 starts after PR 1 merges, on a new branch `feat/art-pass-1b` from updated `main` in this same worktree (a squash merge
  would make continuing `feat/art-pass-1` unsafe). `state.json` then records `"pr": 2`. Docs-only tasks (T5) may be drafted earlier.
- **Gates (I stop):** **G1** after T1 and again after T3 (no reliable import step, or a step that needs manual work for every
  clone or worktree, means I bring the result back before anything else starts). **G3** at T13 (owner review of the Retriever
  before Corgi or Beagle). PD-1 final acceptance and the export check stay with the owner and exports-e1.
- **Commits:** one verified commit per task, suite green before each (boot smoke when scenes or boot change). Wrap every
  headless Godot run in `perl -e 'alarm 120; exec @ARGV' ...`. Art's decision is **D-060** (first planned as D-055; renumbered 2026-12-03 on the planning chat's
  carry-forward, because the encounter branch holds up to D-059).
- **Stop and ask** also when: a task is ambiguous or blocked, tests stay red after 2 fix attempts, a change falls outside
  design §6, another lane's files must change beyond what design §6 lists, the gitleaks hook fires, a licence question
  appears, QA is not SHIP after 2 fix rounds. No scripted itch.io downloads; browser downloads only, and delete
  `<repo>/.playwright-mcp/` afterwards. The package and its sourcing files stay outside the repo; only imported files enter `assets/`.

## Task list

PR 1
- [x] T1 — Import diagnosis (G1)
- [x] T2 — Import-proof scene, font import settings and test
- [x] T3 — Fresh-clone procedure, decision, OQ-D6, coordination text (G1)
- [ ] T4 — PR 1: docs, QA, ship

PR 2
- [x] T5 — Interface record, pose table and decision rows (docs only)
- [x] T6 — Intake A: tile sheets, props, credits cross-check test
- [x] T7 — Art tile set with the same ids and solidity
- [x] T8 — Variant resolver and the `world_map.gd` call
- [x] T9 — `Visual` base: facing, animation timing from `step_time`, hop follow
- [x] T10 — Player visual: sheets, clothing layers, scene integration
- [x] T11 — Dog visual: placeholder sheets, pose table, `EmoteIcon`, `dog.tscn`
- [x] T12 — Retriever: redrawn silhouette, sit and uneasy poses
- [x] T13 — Retriever review pack (G3: owner review; approved 2026-12-07)
- [x] T14 — NPC visuals: Emma and Mrs. Wilson
- [x] T15 — Monogram 16 measurement with real dialogue (no change)
- [x] T16 — Monogram 16 trial in the UI, emote balloons in bubbles
- [x] T17 — Credits panel and attribution text
- [x] T18 — Home props and sofa, room review
- [x] T19 — 2× indoor framing trial behind a switch
- [x] T20 — Docs sync and the whole-outing visual pass
- [ ] T21 — PR 2: QA and ship

## Owner-requested additions after the plan (2026-12-07), all inside PR 2

- **G3** recorded: the Retriever approved for the MVP; the rear-facing sleep pose redrawn as lying down (`c191905`).
- **Merge of `main`** twice, keeping both sides' assets, credits, decisions and lane notes: world-m2 (PR #10, `79202b9`) and puppy-m2 (PR #11, `07aeba7`). My `D-063` was renumbered to `D-069` (puppy-m2 also claimed D-063).
- **R1** (world-m2's request): ground under the discovery cells, collision and markers unchanged (`d6aab0c`).
- **puppy-m2 wired into the art:** distinct sit and lie_down from `get_pose()`, `PoseCue` retired when real pose art replaces it, `<3` and `z` balloons, the bed-rest nudge via `get_rest_toward()`, the outdoor leash left on (this commit).
- The final capture pass (T20) includes the five discovery animals, the puppy's poses and emotes indoors and outdoors, the bed rest, the outdoor leash, NPC art, the final UI and the framing trial.

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Tasks

### T1 — Import diagnosis (G1)
- **Goal:** find a headless or documented import step that works on this machine, or establish why none does.
- **Depends on:** none. **Blocked on the owner's OK for the next diagnostic** (design §4.1); the unsandboxed `--import` already ran and still hangs (exit 142 at 120 s, same last log line), so it is not repeated.
- **Files (expected):** none in the repo. Scratch clones only (`<scratchpad>/fresh-clone2`), logs in the scratchpad.
- **Acceptance:**
  - WHEN the owner approves diagnostic (a), the system SHALL run `--import` once in the scratch clone under the 120 s alarm, sample the stalled process stack, kill it, and report the stack summary, the CPU time and the elapsed time.
  - WHEN diagnostic (b) is done by the owner, the system SHALL record what happened (did the GUI editor pass the help cache, did `.godot/imported` fill).
  - WHEN a step imports the three proof files from a fresh clone, the system SHALL record the exact command, its wall time and its exit code.
  - IF no diagnostic yields a reliable step, the system SHALL stop and report the next concrete diagnostic, and SHALL NOT repeat an experiment already run, add a fallback loader, or start other art work.
  - After every run, no Godot process started by this task remains (`pgrep` checked; another lane's process is never killed).
- **Tests:** none, this is investigation. Its output feeds T3.
- **Status:** done (2026-11-17). Result:
  - **Cause (diagnostic (a), stack sample):** the main thread of the headless `--import` sat at 0% CPU, blocked in macOS camera-device discovery (`AVCaptureDeviceDiscoverySession` → CoreMediaIO → `CMIOExtensionProviderHostContext pluginStates:`, a synchronous XPC call that never got a reply). The "Regenerating editor help cache" line was just the last output before that call. Godot's import code was not looping.
  - **Diagnostic (b):** the GUI editor (`--editor`) on a scratch clone stalled on the same call (same frame, 0.1% CPU after 45 s, `.godot/imported` empty). So a manual editor open was never a workaround.
  - **Fix:** the owner restarted and updated the Mac (Darwin 25.3 → 27.2; camera daemons freshly started). Two separate fresh clones, no `.godot`, then imported headless: exit 0 in 3 s (unsandboxed) and 2 s (inside the tool sandbox); `.godot/imported` filled and a `.import` file was written for each probe file.
  - **Not isolated:** the restart and the OS update happened together, so which one cleared the stuck camera service is unknown. If the hang returns, a camera-daemon restart is the first thing to try. Recorded for T3 / D-060.

### T2 — Import-proof scene, font import settings and test
- **Goal:** the tile sheet, a human sheet and Monogram load through actual scene resources, asserted by a test.
- **Depends on:** T1 (a working import step exists).
- **Files (expected):** `assets/proof/import_proof.tscn`, `assets/proof/` (the three imported files with their `.import`: `roguelikeSheet_transparent.png` 968×526, `player_male_light_walk.png` 64×128, `monogram-extended.ttf`), `CREDITS.md` (created: the three files with author, source, licence, version, changes), `tests/art/test_import_proof.gd`.
- **Acceptance:**
  - WHEN `import_proof.tscn` is instantiated by the test, the system SHALL expose a `Sprite2D` region, an `AtlasTexture` and a `Label` (size 16, Monogram) that reference the imported resources by `res://` path, not `Image.load_from_file`.
  - The tile sheet SHALL be 968×526 and the human sheet 64×128; both non-empty `Texture2D`, nearest filter, mipmaps off, lossless import setting.
  - The font SHALL contain `?`, `!`, the ellipsis and the em dash, with antialiasing none, hinting none and subpixel positioning disabled, read from the loaded `FontFile`.
  - WHEN the import step has not run (no imported file for a proof resource), the test SHALL fail with a single message naming the missing file and the procedure document, with no script error and no hang.
  - Each `.import` file is committed; `.godot/` is not.
- **Tests:** `test_import_proof`: scene instantiates; texture sizes; filter, mipmap, compression; font glyphs and render settings; the missing-import message (a unit check of the pre-check function against a path with no imported file).
- **Status:** done (443a012). 8 art tests pass; full suite 601 passed. Font import set to no antialiasing, no hinting, subpixel positioning disabled in the committed `.import`.

### T3 — Fresh-clone procedure, decision, OQ-D6, coordination text (G1)
- **Goal:** prove the whole chain from a fresh clone and write it down so other lanes can follow it.
- **Depends on:** T2.
- **Files (expected):** `docs/DECISIONS.md` (D-060, status `planned (art-pass-1)`), `docs/OPEN_QUESTIONS.md` (OQ-D6 resolved or narrowed), `docs/lanes/art.md` (created: the procedure and the ready-to-send integrator request), `docs/visual-direction.md` (§4 import paragraph).
- **Acceptance:**
  - WHEN run in a new directory cloned from this branch with no `.godot/`, the system SHALL execute the documented import step, then the suite (new test included: `N passed, 0 failed`, exit 0) and the boot smoke (exit 0, zero `ERROR` lines), and record each command, exit code and wall time.
  - The decision SHALL state the cause as far as known, the step, its measured time, whether it can be scripted, who must run it per clone and per worktree, and the CI and export implications (E2).
  - `docs/lanes/art.md` SHALL hold the exact lines for the integrator to add to `CLAUDE.md` and `README.md` and the `lanes.md` note, written so they can be pasted, and the request SHALL be repeated in the PR 1 description.
  - IF the step needs manual intervention for every clone or worktree, the system SHALL stop at G1 and report that result, with the time cost per worktree, before T5 or anything that adds a texture reference to an actor scene.
  - OQ-D6 SHALL be marked resolved only if the step is reliable; otherwise it is updated with exactly what is known.
- **Tests:** the fresh-clone run itself (suite and boot smoke, recorded). No new test file beyond T2's.
- **Status:** done. Fresh clone: import 2 s, suite 601 passed in 17 s, boot smoke 2 s with 0 ERROR lines; without the import: 600 passed, 1 failed (the single art message). The step is scripted and needs no manual work, so G1 does not trigger. Written up in D-060, OQ-D6 (narrowed, CI and exports still open), `docs/lanes/art.md`.

### T4 — PR 1: docs, QA, ship
- **Goal:** PR 1 opened with QA done and the coordination request handed to the owner.
- **Depends on:** T3.
- **Files (expected):** `docs/DEV_STATUS.md` (a PR 1 line), `docs/features/art-pass-1/{handoff.md,qa.md,state.json}`.
- **Acceptance:**
  - WHEN both reviewers (the Sonnet verifier and Codex, in parallel, once) report SHIP with no blockers, the system SHALL run `/ship`, which pushes the branch and opens the PR; the PR description repeats the plan alignment line, the procedure, the measured times and the integrator request.
  - IF there are blockers inside scope, the system SHALL add fix tasks and verify them as the QA rule says (at most 2 fix rounds), else stop and ask.
  - The diff SHALL touch only art-owned paths (`assets/proof/`, `tests/art/`, `CREDITS.md`), `docs/lanes/art.md`, `docs/features/art-pass-1/` and the listed sync-doc rows.
  - The system SHALL tell the owner that the PR must not be merged until the owner confirms the import instructions reached the planning chat.
- **Tests:** the full suite and boot smoke; `git diff --stat main...feat/art-pass-1` ownership check.
- **Status:** todo

### T5 — Interface record, pose table and decision rows (docs only)
- **Goal:** record the exact interfaces and affected lanes before any shared file is edited.
- **Depends on:** T4 merged (or drafted earlier, committed after the merge).
- **Files (expected):** `docs/lanes/art.md`, `docs/DECISIONS.md` (planned rows from the next free id).
- **Acceptance:**
  - WHEN written, `docs/lanes/art.md` SHALL list each shared change with file, exact API or node added, why, and affected lanes: the `Visual`, `EmoteIcon` additions to `dog.tscn`, `player.tscn`, `npc.tscn`; the `world_map.gd` resolver call; `ui.gd` font and bubble constants; `dialogue_box.tscn` font overrides; per-scene `zoom` and frame in `data/scenes.json` and `scene_router.gd`; any appearance hook.
  - It SHALL record what I read on `origin/main`, `feat/encounter-emma-cooper` and `feat/npc-m2` for `npc.tscn`, `npc_actor.gd`, `dog.tscn` and `dog_controller.gd`, and the conclusion that no script in those lanes is edited.
  - It SHALL hold the pose table (state or reaction → sheet) and the sheet-lookup file design (`assets/dogs/sheets.json`, keyed by fur id, with a Cooper entry), and the Credits panel surface for opening-flow.
  - IF an appearance hook in `dog_controller.gd` or `npc_actor.gd` turns out to be necessary, the entry SHALL name it and SHALL NOT be edited until the owner OKs it.
- **Tests:** none — documentation. A reviewer reads it before T6.
- **Status:** done (2026-12-03). `docs/lanes/art.md` "PR 2 interface record" holds the eight shared-change rows, what was read on the three refs (neither the encounter branch nor npc-m2 is merged; `npc.tscn`, `dog.tscn` and `dog_controller.gd` are byte-identical on all three, `npc_actor.gd` differs only by the encounter control and talk-override API and npc-m2's `step_time`), the conclusion that no script and no appearance hook is needed, the pose table, the `sheets.json` design with a Cooper entry and the Credits panel surface. D-061 (tile resolver) and D-062 (`Visual`) added as `planned (art-pass-1b)`.

### T6 — Intake A: tile sheets, props, credits cross-check test
- **Goal:** bring in the tile and prop art with credits, and make "every file is credited" a test.
- **Depends on:** T5.
- **Files (expected):** `assets/tiles/` (the three Kenney sheets with the proposal's grades baked where chosen, each with `.import`), `assets/props/` (draft bowl empty/full, bed, basket, leash hook with and without leash, ball, bone, doormat), `CREDITS.md`, `tests/art/test_assets_credits.gd`.
- **Acceptance:**
  - WHEN the test scans `assets/` (excluding `assets/audio/` and the generated `placeholder_tiles.png`), every file SHALL appear in `CREDITS.md` and every file named there SHALL exist.
  - Each `CREDITS.md` row SHALL give asset, author, source, licence, version, files, changes and where credited; baked grades SHALL be stated as modifications of CC0 art.
  - Sheet files SHALL have the expected pixel sizes, transparency preserved, nearest filter, mipmaps off. Packed tile sheets with atlas spacing (for example the 968×526 Kenney sheet: 16 px tiles, 1 px gap, pitch 17) are validated against their actual dimensions and pitch; overall dimensions need not be multiples of 16.
  - Only files used in this PR are imported. The nine discovery animals are not imported here (see Open points below).
- **Tests:** `test_assets_credits` (both directions), `test_sheet_formats` (sizes, alpha, import flags).
- **Status:** done (2026-12-03). Eight graded Kenney sheets in `assets/tiles/` (the proposal needs all three packs: Roguelike home, outdoor and three roof grades; Indoor; Modern City sidewalk grade and lightened-road grade) and the nine draft props in `assets/props/`, each with `.import`; grades baked by a script kept in the scratchpad (same HSV and tint formula as the package's `compose2.gd`). `CREDITS.md` has a row per group with the grade values stated as modifications of CC0 art, plus a table for project-owned code and scenes under `assets/` so "every file" holds literally. Notes: the Indoor sheet is 457 px wide, so Godot sees 26 columns (all used tiles are in columns 0-25), and the unmodified Kenney Indoor sheet has one stray opaque pixel in a gap row (x=347, y=169, an unused tile), listed in the test. Suite 611 passed, 0 failed (18 art tests).

### T7 — Art tile set with the same ids and solidity
- **Goal:** a textured `TileSet` keyed by the same 29 logical tile ids, with the same `solid` data.
- **Depends on:** T6.
- **Files (expected):** `assets/tiles/art_tileset.gd` (art-owned replacement builder), `tests/art/test_art_tileset.gd`. `scripts/world/placeholder_tileset.gd` stays (world's tests and the id table still use it).
- **Acceptance:**
  - WHEN the art builder runs, the system SHALL return a `TileSet` with 16×16 tiles (1 px atlas separation checked against the sheet), one tile per logical id, and a bool custom data layer `solid` that equals the placeholder table's `solid` for every id.
  - The logical id list SHALL equal `PlaceholderTileset.tile_ids()`; adding or removing an id in one SHALL fail the test.
  - Every tile's atlas rectangle SHALL lie inside its sheet, with no transparent-only tile for an id that is drawn.
- **Tests:** ids equal; solid equal; atlas bounds; tile size.
- **Status:** done (2026-12-03). `assets/tiles/art_tileset.gd`: a piece table (`{id, sheet, coords}`; the piece named like a logical id is its base piece), one atlas source per baked sheet with separation 1 plus a runtime props source that centres each draft prop on a 16x16 cell (the 3-cell doormat is cut into three slices). `build()` returns null with one `push_error` naming the files and the procedure when art is not imported. `placeholder_tileset.gd` is unchanged. 9 tests in `test_art_tileset.gd` (ids equal, solid equal per id and per piece, no shared atlas tile with different solidity, 16 px tiles and the `solid` layer, separation and atlas grid against the real sheets, rectangles inside the sheet and not empty, props placement). Suite 620 passed, 0 failed.

### T8 — Variant resolver and the `world_map.gd` call
- **Goal:** choose each cell's art variant by neighbours without changing anything logical.
- **Depends on:** T7.
- **Files (expected):** `assets/tiles/tile_variants.gd` (art-owned resolver), `scripts/world/world_map.gd` (one minimal call, listed in `docs/lanes/art.md` and the PR), `tests/art/test_tile_variants.gd`.
- **Acceptance:**
  - WHEN both maps (house, neighborhood) are built with the art tile set and the resolver, `WorldGrid.from_tile_layer` SHALL produce exactly the same solid-cell set, bounds, markers, spawn and door cells and interaction cells as with the placeholder set.
  - Every variant of a logical id SHALL carry the same solidity as that id.
  - For each cell, the drawn piece SHALL agree with the grid: no solid cell is drawn as open floor and no walkable cell as a wall, checked by a test over both maps; pieces that overhang a walkable cell (roofs, tall furniture) SHALL draw on a layer above actors or y-sorted and never be solid.
  - The resolver SHALL be deterministic: the same map gives the same variants.
  - `tests/world/*` and `tests/core/test_scene_router.gd` SHALL pass unchanged. A movie-mode capture of both maps SHALL be reviewed (home exit, park approach, walkable versus solid readable without a debug overlay).
- **Tests:** `test_tile_variants` (solid-set equality both maps, variant solidity, overhang rule, determinism); existing world tests; boot smoke and capture.
- **Status:** done (2026-12-03). `assets/tiles/tile_variants.gd` picks each cell's piece from its neighbours (rug and pond edges, roofs per house, fence posts, counters, tables, doormat, curbs) and a ground piece under pieces with transparent pixels. One call plus one `const` in `scripts/world/world_map.gd`. **Deviation from design §5.1, recorded in `docs/lanes/art.md` and D-061:** the art is drawn on two child layers of `Tiles` (`Art`, `Ground`) and `Tiles` keeps the placeholder TileSet and coordinates (made transparent), because `tests/world/test_ascii_map.gd::test_scenes_world_grid_matches_the_map` reads `Tiles`' atlas coordinates against the placeholder table; swapping the tile set would have needed an edit to that test. `tests/world/*` and `tests/core/test_scene_router.gd` pass unchanged. 9 tests in `test_tile_variants.gd`; suite 629 passed, 0 failed; boot smoke exit 0, 0 ERROR lines. Captures reviewed (scratchpad `cap1`, `cap2`, `cap3`). Visible choices: no door on the three houses that have none in the map (a door look on a solid wall would invite walking into it); `fence_v_a` only for vertical fence runs (the proposal's alternation with 1419 left gaps).

### T9 — `Visual` base: facing, animation timing from `step_time`, hop follow
- **Goal:** an art-owned `Visual` component that animates from existing mover and Body state, tested on its own.
- **Depends on:** T6 (frame-format helpers), T5.
- **Files (expected):** `assets/actors/visual.gd`, `tests/art/test_visual.gd`, a test fixture scene under `tests/fixtures/art/`.
- **Acceptance:**
  - WHEN the sibling `GridMover` emits `facing_changed(dir)`, the displayed frame row SHALL be 0, 1, 2, 3 for down, left, right, up.
  - WHEN `step_started` fires, the walk frame SHALL advance on a cadence of `step_time / 2` per frame read from that mover at that moment, and WHEN `step_finished` fires with no further step the sprite SHALL show the idle pose. WHEN `step_time` is 0.30 instead of 0.15 the frame cadence SHALL double in duration.
  - WHEN the hidden `Body` moves by a hop offset, the sprite's offset SHALL follow it each frame and return to rest when `Body` does; grid occupancy SHALL be unchanged (the grid is not touched).
  - `Visual` SHALL never write `Body`, `FacingIndicator`, or any gameplay state.
  - Frames SHALL be placed on whole pixels.
- **Tests:** `test_visual`: row per facing; cadence at two `step_time` values; idle after finish; hop offset follow; no writes to Body (its color and size unchanged after a run); integer positions. Driven by manual `advance(dt)`, no real-time waits.
- **Status:** done (2026-12-03). `assets/actors/visual.gd` (`Node2D` `Visual`, layers added with `add_layer(id, sheets, tint)`, pose sheets with an idle fallback, `bind(mover, body)` in `_ready` to the actor's `GridMover` and `Body`). Reads only `facing_changed`, `step_started`, `step_finished`, `step_time` (at each `step_started`) and `Body.position`; walk frame every `step_time / 2`; idle at finish; a step that starts again within 0.05 s keeps the walk cycle; a walk with no finish 0.25 s after `step_time` returns to idle (a mover re-placed mid-step emits none). 17 tests in `tests/art/test_visual.gd` against `tests/fixtures/art/visual_fixture.tscn` with synthetic sheets (no import needed). Suite 1338 passed, 0 failed; boot smoke exit 0, 0 ERROR lines. Side fix: `ArtTileset.build()` builds once per process (see `docs/lanes/art.md` T9 notes), because the per-world rebuild cost 10 ms and made the npc lane's wall-clock step test fail.

### T10 — Player visual: sheets, clothing layers, scene integration
- **Goal:** the four presets walk and idle with their own sheets, and clothing colors tint only the clothing layers.
- **Depends on:** T9, T6 (human sheets and the four players' layer sheets imported here).
- **Files (expected):** `assets/characters/` (the 4 player walk and idle sheets, clothing layer sheets), `assets/actors/player_visual.gd` (or a mode of `visual.gd`), `scenes/actors/player/player.tscn` (adds `Visual`, hides `Body` and `FacingIndicator`), `CREDITS.md`, `tests/art/test_player_visual.gd`.
- **Acceptance:**
  - WHEN the player's profile preset is `male_light`, `male_dark`, `female_light` or `female_dark`, the system SHALL show that preset's sheet; the preset→sheet mapping SHALL be an art-owned data file, with `data/player/presets.json` unchanged.
  - WHEN `top_color` or `bottom_color` changes, the `top` or `bottom` layer's tint SHALL equal it, and body, skin, hair and shoes layers SHALL keep their untinted modulate (checked per layer). No shader.
  - `player.tscn` SHALL keep `Body` (hidden), `FacingIndicator` (hidden), `GridMover` and its script unchanged, and `test_grid_mover`, `test_main_boot` and every other existing test SHALL pass unchanged.
  - WHEN the player is 16×32 on a cell, the feet SHALL sit on the cell's bottom edge (frame bottom at +8 relative to the origin), checked by the `Visual`'s rect.
- **Tests:** `test_player_visual` (preset→sheet, per-layer tint, feet anchor, hidden Body untouched); suite; boot smoke; a movie-mode capture of the four presets side by side at 3×.
- **Status:** done (2026-12-03). Five layer sheets per preset (`body`, `bottom`, `shoes`, `top`, `hair`; walk 64×128 and idle 32×128) in `assets/characters/`, 40 PNGs with `.import`. The package ships only the baked sheets and the raw cyanowl frames, so the layers were produced by re-running the package's own fit (rows dropped, crop) on each layer separately, with a scratch script outside the repo; composited with the preset's default colours they equal the package's delivered sheets pixel for pixel (0 differing pixels on all 8 sheets), and `test_player_visual` re-checks the male_light walk sheet against `assets/proof/player_male_light_walk.png`. `assets/characters/players.json` (preset → sheet prefix, layer order, which layers take `top_color` / `bottom_color`), `assets/actors/player_visual.gd` (reads `GameState.player` each frame, rebuilds on a preset change, never tints body, shoes or hair), `player.tscn` adds `Visual` after `FacingIndicator` and hides `Body` and `FacingIndicator`. `data/player/presets.json` unchanged. 12 tests in `tests/art/test_player_visual.gd`. Capture of the four presets: with the first visible update after T11.

### T11 — Dog visual: placeholder sheets, pose table, `EmoteIcon`, `dog.tscn`
- **Goal:** the puppy and Cooper show the delivered (labelled placeholder) sheets with the pose table, hop and emote icons, with every public behavior unchanged.
- **Depends on:** T9, T5.
- **Files (expected):** `assets/dogs/` (placeholder sheets for the used furs and Cooper with `.import`), `assets/dogs/sheets.json` (fur id → sheets, Cooper entry), `assets/emotes/` (Kenney balloons, `emotes.json`), `assets/actors/dog_visual.gd`, `assets/actors/emote_icon.gd`, `scenes/actors/dog/dog.tscn` (adds `Visual` and `EmoteIcon`, hides `Body` and `FacingIndicator`, makes the `Emote` label visually transparent but still visible), `CREDITS.md` (Frakassets CC BY 4.0 with the true changes line), `tests/art/test_dog_visual.gd`.
- **Acceptance:**
  - WHEN the dog's brain is FOLLOW and stepping, the walk sheet SHALL show; WHEN idle, the idle sheet; WHEN `react("excited")`, the happy frames; WHEN `react("uneasy")`, the uneasy pose (placeholder frames until T12 labels them); WHEN HELD or resting states map per the pose table in `docs/lanes/art.md`.
  - WHEN `react(kind)` shows the emote, `get_emote_text()` SHALL return exactly the strings it returns today for every kind and `""` when no emote runs; the `Emote` label's text and `visible` flag SHALL be unchanged; the `EmoteIcon` SHALL show the balloon mapped from that text, and an unmapped text SHALL fall back to the label text.
  - WHEN a hop runs, `Visual` and `EmoteIcon` SHALL rise with `Body`, grid occupancy SHALL be unchanged, and after the hop they SHALL be at rest.
  - The sheet for a fur id SHALL be the one in `sheets.json`, and an unknown id SHALL pick a labelled neutral placeholder and warn once, never crash. `data/puppy/breeds.json` SHALL be unchanged.
  - Every existing dog, brain, hook, reaction and boot test SHALL pass unchanged, with no edit to `dog_controller.gd` unless T5 recorded an owner-approved hook.
  - The credits row SHALL state that the delivered placeholders keep the source outline and which fur recolors were applied.
- **Tests:** `test_dog_visual` (pose per state and reaction, hop, sheet by fur id, unknown id); an explicit emote regression (`get_emote_text()` over all kinds before and after, label visibility); existing puppy and core tests; boot smoke; movie-mode capture of Cooper and the puppy, indoors and outdoors.
- **Status:** done (2026-12-03). `assets/dogs/` (28 placeholder sheets: the six furs of `breeds.json` and Cooper, walk 6 / idle 8 / happy 6 / sleep 12 frames, each with `.import`), `assets/dogs/sheets.json` (furs, `npc_dogs.cooper`, labelled `fallback` = the cream sheet), `assets/emotes/` (six Kenney balloons, `emotes.json`: `?`, `!`, `...`, heart, zzz, music), `assets/actors/dog_visual.gd` and `emote_icon.gd`, `dog.tscn` (`Visual` after `FacingIndicator`, `EmoteIcon` after `Emote`, `Body` and `FacingIndicator` hidden). **The `Emote` label is made transparent with `self_modulate` alpha 0, not a font colour override:** the encounter lane gives that label a dark `StyleBoxFlat` backing while an encounter runs (`_style_emotes`), and a font colour would have left a dark box behind the balloon. The label's text, `visible` flag and `get_emote_text()` are untouched, and no script of the puppy or encounter lanes was edited. 14 tests in `tests/art/test_dog_visual.gd` (sheets per fur id, Cooper, unknown id and fallback, pose table per state and reaction, hop with grid untouched, emote regression over all kinds, unmapped text, encounter backing). Puppy, encounter and boot tests unchanged and green; suite 1364 passed, 0 failed; boot smoke exit 0, 0 ERROR lines. Capture: first visible update below.

### T12 — Retriever: redrawn silhouette, sit and uneasy poses
- **Goal:** one Retriever that reads as a Retriever, with the required poses, honestly credited.
- **Depends on:** T11.
- **Files (expected):** `assets/dogs/retriever_golden_*.png`, `assets/dogs/retriever_cream_*.png` (replacing the placeholder files for those furs, with `.import`), `assets/dogs/sheets.json`, `CREDITS.md`; the edit scripts stay outside the repo (the package work directory).
- **Acceptance:**
  - WHEN viewed at 1× and 3×, the Retriever SHALL show floppy ears, a sweeping tail and a softer body in all four facings, distinguishable from the Shiba placeholder in a same-colour silhouette.
  - Frame size SHALL stay 16×16, rows down, left, right, up, anchors stable across frames; walk and idle frame counts as delivered; sit and uneasy poses SHALL exist in four directions; excited uses the happy frames and lie down the sleep frames.
  - The Retriever SHALL stay visible on honey wood, rug, grass, paving and the road at actual size; contrast numbers are supporting evidence only and are stated as such.
  - `CREDITS.md`, the modification record and the Credits text SHALL say exactly what was redrawn (ears, tail, body) and that outlines were redrawn; the "frames and outlines unchanged" wording SHALL be removed for the Retriever.
  - No Corgi or Beagle art is started.
- **Tests:** `test_retriever_sheets` (frame sizes, row count, alpha, pose sheets present, all four facings non-empty and different from each other where the row is not a declared mirror).
- **Status:** done, awaiting the owner's review at T13 (G3). Retriever golden and cream redrawn (walk, idle, happy, sleep, sit, uneasy), `tests/art/test_retriever_sheets.gd` (7 tests), credits and lane note updated; Corgi, Beagle, Cooper and the fallback stay labelled placeholders.

### T13 — Retriever review pack (G3: owner review)
- **Goal:** give the owner what D1 asks for and stop.
- **Depends on:** T12, T8 (the street and home art), T10 (the player beside it).
- **Files (expected):** captures in the scratchpad (not committed), `docs/lanes/art.md` (a review note).
- **Acceptance:**
  - The system SHALL produce movie-mode captures at 1× and 3×: the Retriever beside Cooper in the home and on the street; the three-breed same-colour silhouette comparison (Retriever, and the two Shiba placeholders labelled as placeholders); all six required poses; walk in four facings; on each surface.
  - The system SHALL present them, say plainly what is unfinished, and STOP. WHEN the owner approves or requests changes, the system SHALL record the decision in `docs/lanes/art.md`; Corgi and Beagle stay a follow-up.
- **Tests:** none — review gate; the captures are evidence, not a pass.
- **Status:** review pack produced 2026-12-06 and handed to the owner (`docs/lanes/art.md`, T13 review note). **G3 passed 2026-12-07**: the owner approved the Retriever for the MVP and asked for one change, the rear-facing sleep pose to read as lying down (done, tested). Corgi and Beagle stay the follow-up.

### T14 — NPC visuals: Emma and Mrs. Wilson
- **Goal:** Emma and Mrs. Wilson show their sheets, animation timed to each NPC's own step time.
- **Depends on:** T9, T6; **the encounter and npc-m2 changes are read and preserved** (merged, or their current heads read and the result recorded in `docs/lanes/art.md`).
- **Files (expected):** `assets/characters/` (Emma, Mrs. Wilson sheets), `assets/actors/` mapping data (npc id → sheet), `scenes/actors/npc/npc.tscn` (adds `Visual`, hides `Body` and `FacingIndicator`), `CREDITS.md`, `tests/art/test_npc_visual.gd`.
- **Acceptance:**
  - WHEN an NPC with id `emma` or `mrs_wilson` is configured, the system SHALL show that character's sheet; an unknown id SHALL show a labelled neutral placeholder and warn once.
  - WHEN Emma's mover has a `step_time` of 0.30 (npc-m2's per-NPC speed, or set in the test), her walk cadence SHALL be half the player's; no constant 0.15 s is used.
  - `scripts/npc/npc_actor.gd` and its tests SHALL be untouched by this task; the encounter lane's talk override and control hooks and npc-m2's changes SHALL be preserved; `test_npc_actor`'s Body size and offset assertions SHALL pass unchanged.
  - The diff of `npc.tscn` SHALL be additive only (new nodes, hidden flags), rebased on top of the other lanes' versions.
- **Tests:** `test_npc_visual` (sheet by id, cadence at two speeds, unknown id); existing npc and encounter tests on the merged result; boot smoke; a capture of Emma beside the player and Mrs. Wilson (D3: presets, Emma and Mrs. Wilson side by side at actual size).
- **Status:** done 2026-12-07. `NpcVisual` + `npcs.json`, baked Emma and Mrs. Wilson sheets, labelled grey fallback, additive `npc.tscn`; 14 tests; full suite 1386 passed, boot smoke 0 ERROR; capture in `~/dev/puppy-companion-art-work/review-t14-npcs/`. Mrs. Wilson has no NPC data file yet (npc-m3), so she is mapped but not spawned.

### T15 — Monogram 16 measurement with real dialogue (no change)
- **Goal:** measure before recommending anything about the panel.
- **Depends on:** T2 (the font imports), T5.
- **Files (expected):** a measurement note in `docs/lanes/art.md`; a measurement script outside the repo or a test-free probe. No change to `ui.gd`, `dialogue_box.tscn` or the panel.
- **Acceptance:**
  - WHEN run against the real data in `data/dialogue/` (the longest lines first) and the real choice sets, the system SHALL record Monogram 16's line height, characters per line in the panel's text width, the number of lines each of the longest 20 lines needs, whether speaker plus three body lines fit 72 px, and whether four choices fit.
  - The note SHALL state the measurements without a recommendation about changing the 464×72 panel; any recommendation SHALL come in a separate line, after the numbers, and SHALL NOT be implemented without the owner.
- **Tests:** none — measurement. The numbers go to the owner.
- **Status:** done 2026-12-07. Numbers in `docs/lanes/art.md` (T15): 13 px line height, 6 px per character, 73 characters per 440 px line, speaker + 3 lines = 53 of 64 px (fits), longest 20 lines all wrap to 2 lines, none of 108 strings needs more than 3, four choices 58 px (five: 71 px), bubbles are unwrapped (228 and 246 px for Emma). No UI file touched.

### T16 — Monogram 16 trial in the UI, emote balloons in bubbles
- **Goal:** the dialogue, choices, bubbles and toasts use Monogram 16 for the integration trial.
- **Depends on:** T15.
- **Files (expected):** `scripts/core/ui.gd` (`FONT_SIZE`, bubble and toast metrics, `BUBBLE_BOTTOM` per actor kind), `scenes/ui/dialogue_box.tscn` (font overrides), an art-owned theme or font resource, `docs/workflow/lanes.md` §10 request, `tests/art/test_ui_font.gd`, edits to `tests/core/test_ui_queue.gd` only if a metric it asserts changes (listed in the PR).
- **Acceptance:**
  - WHEN a dialogue line, a choice set, a speech bubble and a toast are shown, each SHALL use Monogram at an integer size 16 with antialiasing, hinting and subpixel positioning off.
  - WHEN the dog's bubble is shown, it SHALL sit just above the 16×16 dog's head, not one tile high; WHEN a human's bubble is shown it SHALL stay above the head.
  - WHEN a three-line dialogue, four choices and an emote run in the game, the system SHALL capture them at 3× and fullscreen and the text SHALL be fully legible and inside its panel; any overflow SHALL be reported with the T15 numbers, not hidden.
  - The dialogue box method set the facade calls SHALL be unchanged; the UI SHALL still anchor to the viewport edges (D-037); the panel size SHALL not change in this task.
  - `UI.FONT_SIZE` and other changed constants SHALL be listed in `docs/lanes/art.md`, the PR and lanes.md §10.
- **Tests:** `test_ui_font` (font, size, render flags on dialogue, choice, bubble, toast; dog bubble offset); existing dialogue and UI tests; boot smoke; captures.
- **Status:** done 2026-12-07. Monogram 16 in the dialogue box, choices, bubbles and toast (`assets/ui/ui_font.gd`, `ui.gd` `FONT_SIZE` 16); dog bubble 3 px above the dog's picture (-11), person's stays -27; bubbles wrap at 176 px. `tests/art/test_ui_font.gd` (11 tests); no existing test edited; suite 1397 passed, boot smoke 0 ERROR; captures in `~/dev/puppy-companion-art-work/review-t16-ui/`. One file outside the plan's list: `dialogue_box.gd` `FONT_SIZE` (one constant), flagged. Emote balloon review written (options A/B/C, owner decides).

### T17 — Credits panel and attribution text
- **Goal:** an accessible panel with the true attribution, ready for opening-flow to open.
- **Depends on:** T16 (font), T12 (the true Retriever changes line).
- **Files (expected):** `assets/credits/credits_panel.tscn`, `assets/credits/credits_panel.gd`, `assets/credits/credits.txt` (or the text in the scene), `tests/art/test_credits_panel.gd`; no menu files.
- **Acceptance:**
  - WHEN `open()` is called, the panel SHALL show the Frakassets attribution (title, author, source, licence link `https://creativecommons.org/licenses/by/4.0/`, and a changes line that matches the shipped assets), the CC0 credits (Kenney, cyanowl, Monogram), in the dialogue panel style, Monogram 16.
  - WHEN `cancel` (Esc) is pressed, the panel SHALL close, emit `closed`, and release the input lock reason `"credits"` it took on `open()`; no other lock is popped.
  - WHEN a non-CC0 or modified asset group exists in `assets/`, the text SHALL name it; a test SHALL fail if `credits.txt` and `CREDITS.md` disagree on the CC BY group or the changes line.
  - The panel SHALL read keyboard only. This task SHALL build no main or pause menu and SHALL record the panel surface (`open`, `close`, `closed`, lock reason) in `docs/lanes/art.md` for opening-flow.
- **Tests:** `test_credits_panel` (content, Esc closes, `closed` emitted once, lock pushed and popped exactly once, text matches `CREDITS.md`); boot smoke; a capture at 3×.
- **Status:** done 2026-12-07. `assets/credits/{credits_panel.tscn,credits_panel.gd,credits.txt}`; `tests/art/test_credits_panel.gd` (15 tests, including the CREDITS.md consistency check); suite 1412 passed, boot smoke 0 ERROR; real Down and Esc verified in the running game; capture in `~/dev/puppy-companion-art-work/review-t17-credits/`. The test found nine-cell rows in CREDITS.md (T12) and they are fixed. Panel surface recorded in `docs/lanes/art.md`. No menu built.

### T18 — Home props and sofa, room review
- **Goal:** the care props and sofa read in the home, reviewed as one room.
- **Depends on:** T8, T6.
- **Files (expected):** `assets/props/` (finished versions of the draft props and the sofa, 16×32, left wall), `assets/tiles/` mapping for the per-prop ids (`food_bowl`, `toy_basket`, `pet_bed`, `leash_hook`, `sign`, `couch`), `CREDITS.md`, `tests/art/test_props.gd`.
- **Acceptance:**
  - WHEN the house is built, each prop SHALL draw on its existing logical id and cell with the same solidity, marker and interaction position; the sofa SHALL be 16×32 and its blocked cells SHALL equal the `couch` cells.
  - WHEN the bowl or the leash hook has a state change that the existing flags and dialogue already drive, the system SHALL show it only if a hook exists; otherwise the draft shows one state and the gap is recorded as a request in `docs/lanes/art.md` (no flag logic here).
  - The system SHALL capture the whole room at 3× for the owner and say which props are still draft.
- **Tests:** `test_props` (ids, sizes, solidity equal, sofa cells); world tests; capture.
- **Status:** done 2026-12-07. New 16×32 draft sofa (left wall) as two props-atlas cells, `tests/art/test_props.gd` (5 tests), CREDITS row; the care props keep their draft art. No state hook exists for the bowl or leash: one state shown, request recorded in `docs/lanes/art.md`. Draft props and the two weak table pieces named there. Capture: `~/dev/puppy-companion-art-work/review-t18-room/`.

### T19 — 2× indoor framing trial behind a switch
- **Goal:** the trial is available and reversible, and the owner can check it in game.
- **Depends on:** T8, T16 (dialogue placement uses the final font metrics), T18.
- **Files (expected):** `scripts/core/scene_router.gd` (apply per-scene `zoom` and `frame`), `data/scenes.json` (additive `zoom`, `frame` keys, house on, default 1), `scripts/core/ui.gd` and `scenes/ui/dialogue_box.tscn` (top anchoring), `assets/frames/` (backdrop, wall frame from the recipe), `docs/workflow/lanes.md` §10 request, `tests/art/test_indoor_framing.gd`, edits to `tests/core/test_scene_router.gd` only for the new optional keys.
- **Acceptance:**
  - WHEN the router enters a scene with `zoom: 2`, the camera SHALL be at zoom 2 with `refresh()` called and the camera rect SHALL include the 2-tile frame; WHEN it enters a scene with no `zoom`, zoom SHALL be 1; setting `house.zoom` to 1 SHALL restore 1× framing with the backdrop kept.
  - WHEN `CameraFocus.focus` then `release` runs in a scene with a per-scene zoom, the zoom SHALL return to that scene's zoom, not to 1.
  - WHEN the interaction target is in the lower half of the view, the dialogue SHALL anchor to the top; otherwise it SHALL stay at the bottom; both behind the same switch.
  - The `zoom` value SHALL be an integer 1 to 3 only; anything else SHALL be rejected with a `get_errors()` message and no change (D-027 loader rules).
  - Doors, spawns, markers, collision and grid coordinates SHALL be unchanged (suite).
  - The system SHALL deliver movie-mode captures of movement, scrolling, doors, and the leash, front door, bed, basket and bowl interactions in window and fullscreen (16:9 and 16:10) and SHALL report any jitter seen without investigating it; final acceptance is the owner's in-game check (PD-1 stays pending).
- **Tests:** `test_indoor_framing` (zoom applied and restored across a door, frame in the rect, focus release, validation, dialogue anchor rule as a pure function); scene router tests; boot smoke; captures.
- **Status:** built and verified 2026-12-07 (suite 1536 passed, boot smoke 0 ERROR; `tests/art/test_indoor_framing.gd`, 14 tests). Contract changes, the other lanes' tests edited for the framed house, and the walk numbers are in `docs/lanes/art.md` (T19). **The in-game capture set (movement, scrolling, doors, leash, front door, bed, basket, bowl) was taken in the final pass (T20) at the 16:9 base view only; real 16:10 coverage is UNVERIFIED (no 16:10 frame exists, the window kept its 16:9 shape).** PD-1 final acceptance stays the owner's.

### T20 — Docs sync and the whole-outing visual pass
- **Goal:** the sync docs and notes are true, and the final fresh-clone check is done.
- **Depends on:** T19.
- **Files (expected):** `docs/visual-direction.md` (art sections), `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md` (OQ-D6, D8, D11, D12), `docs/DEV_STATUS.md`, `docs/lanes/art.md`, `docs/features/art-pass-1/handoff.md`.
- **Acceptance:**
  - WHEN a fresh clone runs the documented import step, the suite and the boot smoke, both SHALL pass (counts and times recorded).
  - Each decision row SHALL be `planned (art-pass-1)`; OQ-D8, D11, D12 SHALL be resolved or updated with pointers; the five tests that assume a `ColorRect` Body SHALL be listed as untouched.
  - `docs/lanes/art.md` SHALL list every contract change and request with file, API and affected lanes, plus the Credits surface for opening-flow and the requests to the dialogue and puppy lanes.
  - A movie-mode pass of the home, the street and the encounter meadow with the real actors SHALL be captured. The export check SHALL be written as **pending exports-e1**, not passed.
  - `git diff --stat main...feat/art-pass-1b` SHALL touch only art-owned paths plus the listed contract changes and sync-doc rows.
- **Tests:** full suite, boot smoke, fresh-clone run, ownership diff.
- **Status:** done 2026-12-07. Fresh clone of the branch: import 2.0 s, suite 1898 passed and 0 failed (2 min 15 s wall), boot smoke 2.4 s and 0 ERROR, no untracked file after the import. Ownership diff: every non-art path is a listed contract change or a listed other-lane test edit (`docs/lanes/art.md`, "PR 2 summary"). Docs synced (DECISIONS D-061/D-062/D-069/D-073, OPEN_QUESTIONS, visual-direction, DEV_STATUS, handoff). Final in-game captures (home, outdoors, NPCs, UI, the five discovery animals, the puppy's poses and emotes, bed rest, the leash, the framing trial) are in `~/dev/puppy-companion-art-work/review-final-pr2/`. The export check is written as **pending exports-e1**, not passed.

### T21 — PR 2: QA and ship
- **Goal:** one initial review by both reviewers, targeted verification after fixes, then the PR.
- **Depends on:** T20 and the owner's Retriever review (T13) recorded.
- **Files (expected):** `docs/features/art-pass-1/{qa.md,state.json}`.
- **Acceptance:**
  - WHEN both reviewers report SHIP with no blockers, the system SHALL set `approved`, run `/ship`, open the PR with the plan alignment line, the contract-change list, the five Body tests listed as unchanged, the import procedure and the measured times, and the open items (PD-1 final acceptance, export check pending exports-e1, Corgi and Beagle follow-up), then stop.
  - IF a fix touches shared behavior (`scripts/core/`, a lanes.md §4 seam, another lane's paths), the whole lane diff SHALL be re-reviewed by both; otherwise only the fix diff by the reviewer who raised it. At most 2 fix rounds, then stop and ask.
- **Tests:** suite, boot smoke, fresh-clone check; QA per mvp-plan §9 ("art or import": fresh-clone import, boot smoke; the export run is the stated gap).
- **Status:** todo

## Open points the plan does not decide

- **Discovery animals (decided, owner 2026-11-17):** left out of PR 2. The nine Frakassets critters (manifest item N16, CC BY 4.0, credit "Frakassets", unmodified 16 px sheets with idle, walk, happy and sleep in four directions) sit in the package at `package/s*/frakassets/critters/`. Their paths and attribution requirements are recorded in `docs/lanes/art.md` (T3) for world-m2, which owns the discoveries.
- **Player kneel pose (decided):** stays conditional on opening-flow. I add a task only on opening-flow's request; text-only is the fallback.
- **Corgi and Beagle, long female hair, optional dog animations:** outside both PRs.
