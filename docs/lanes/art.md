# Art lane notes

Running notes for the art lane (`assets/`, `tests/art/`, `CREDITS.md`, the visual child nodes of actor
scenes). Append, don't rewrite (lanes.md §7). Decisions live in `docs/DECISIONS.md`; this file points at them.

## Importing real art: one scripted step per clone or worktree (D-060)

Real PNGs and fonts need Godot's import step before any scene that references them can load. A clone or
worktree has the source files and the committed `.import` files, but not `.godot/imported/` (gitignored).

**The step** (run once after creating a clone or worktree, and again after pulling new art):

```
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

**Measured 2026-11-17, Godot 4.7.2, macOS Darwin 27.2** (`feat/art-pass-1` at `443a012`, a fresh clone with no `.godot/`):

| Step | Exit | Wall time |
|---|---|---|
| `--import` | 0 | 3 s outside the tool sandbox (first fresh clone); 2 s inside it (two more fresh clones); 2 s in the worktree |
| Test suite | 0, `601 passed, 0 failed` | 17 s |
| Boot smoke (`--quit-after 300`) | 0, zero `ERROR` lines | 2 s |

- **Manual work:** none. It is one command, fully scriptable, and needs no editor window. Whoever creates the clone or worktree runs it
  (a lane's Claude session, the owner, or CI). It is idempotent and safe to repeat.
- **Skipped?** Tests that need art fail with **one** message naming the files and this document
  (`tests/art/import_check.gd`). The rest of the suite is unaffected. Verified: a fresh clone with no import gives
  `600 passed, 1 failed`, no script errors, and the boot smoke still passes because no scene references art yet.
  (Once PR 2 puts art in actor scenes, the boot smoke from a clone without the import is expected to log errors for the
  un-imported textures. That is first exercised in PR 2.)
- **Files the import creates:** `.godot/` (ignored), a `.uid` file next to every script, `icon.svg.import`, `assets/tiles/placeholder_tiles.png.import`.
  As of 2026-12-03 all of them except `.godot/` are **tracked** (two baseline commits in this PR, see "Open points"), so an imported worktree stays clean.

### If `--import` ever hangs again (exit 142)

On this machine `--import` and the GUI editor both hung from 2026-11-05 to 2026-11-16 (D-022, OQ-D6). Stack sample of the stalled
process (diagnostic, 2026-11-16): 0% CPU, the main thread blocked in `AVCaptureDeviceDiscoverySession` → CoreMediaIO →
`CMIOExtensionProviderHostContext pluginStates:`, a synchronous XPC call to the macOS camera service that never returned. It is a
machine-level fault in the camera subsystem, observed on `--import` and on the GUI editor (`--editor`); other editor-mode launches are inferred, not tried. It is not Godot's import code. The last log line
(`Class 'AnchorPresetPicker' is not exposed, skipping.`) is only where the output stopped. It cleared after the owner restarted and
updated macOS (Darwin 25.3 → 27.2); which of the two fixed it is not known.

Check and first fix:
1. Run the import under the alarm and `sample <pid> 3` after 20 s. If the stack shows `pluginStates`, it is this fault.
2. Restart the camera services (`sudo killall cameracaptured VDCAssistant`; launchd is expected to restart them), or reboot, then retry. Unverified as
   a fix, because the machine was restarted instead.
3. The test suite and the boot smoke are not editor launches and ran normally throughout.

## For the integrator and planning chat: paste-ready lines (request, PR 1)

PR 1 must not merge until the owner confirms these reached the planning chat. The integrator owns `CLAUDE.md`, `README.md`,
`docs/workflow/lanes.md` and `docs/mvp-plan.md`.

**Status 2026-12-03: they reached the planning chat and are applied in this PR (commit "onboarding updates"), with three corrections to the text below:**
(1) `.uid` files are committed and never ignored; (2) the import step is required in **every** lane, including lanes that do not edit art, before
texture-dependent tests or the boot smoke (there is no "skip it" case); (3) OQ-D6 stays open for CI and exports. The blocks below are the original
request. Where they differ from `CLAUDE.md`, `README.md`, `lanes.md` and `technical-design.md` in this PR, those files are current.

**`CLAUDE.md`, Commands table**, add a row after "Boot smoke":

```
| Import art | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import` | Exit 0 in a few seconds. Run once per new clone or worktree, and after pulling new art. Needed before the suite and the boot smoke once any scene references a real PNG or font (D-060, `docs/lanes/art.md`). |
```

**`CLAUDE.md`, Code conventions, "Art" bullet**, replace with:

```
- **Art:** strictly free. Real PNGs and fonts need one scripted import per clone or worktree (see Commands, D-060), because
  `.godot/imported/` is gitignored. Commit each `.import` file. Never set a node's `texture_filter` to Linear. A fur palette-ramp change to
  `breeds.json` is a contract change (OQ-D12).
```

**`CLAUDE.md`, "Pipeline in this project", worktree bullet**, add after the `EnterWorktree` step:

```
- After the worktree exists, run the import step once there (Commands table). Skip it only for a lane that never touches art.
```

**`README.md`**, replace "No import step is needed: the graybox tiles are built in code." with:

```
After cloning (and after pulling new art), import the art once:
`perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import`
(a few seconds, no editor needed). Until real art lands, the graybox tiles are built in code and the game also runs without it.
```

**`docs/technical-design.md` §8**, replace the "Headless `--import` hangs here" bullet with: "Real art needs one scripted headless `--import` per clone or worktree (D-060, `docs/lanes/art.md`). The earlier hang was a blocked macOS camera-service call." (the integrator owns this file).

**`docs/workflow/lanes.md`**, replace lines 107–108 ("Commit `.uid` and `.import` files ... hangs here") with:

```
- **Commit `.import` files.** `.godot/` is gitignored. Real PNGs and fonts need one scripted headless import per
  clone or worktree (D-060, `docs/lanes/art.md`). `.uid` files: see the open point in `docs/lanes/art.md` (the repo tracks none yet).
```

and the "Art" row of the conventions table in §8 (line 165) with:

```
| Art | Strictly free (CC0 preferred, CC-BY credited). Real PNGs and fonts need one scripted import per clone or worktree (D-060). A fur palette-ramp change is a contract change. | OQ-D6, OQ-D12, D-060 |
```

**Message for the other lanes** (encounter, npc-m2, world-m2, and the lanes after them): "From art-pass-1 on, `main` contains real art. After
cloning or creating a worktree, run the import command in the Commands table once (2–3 s, no editor), **in every lane, including lanes that do not edit art**.
Without it, tests that load textures fail (today only the art tests, with one message that names the missing files) and, once scenes reference art,
the boot smoke does too. Delete untracked `.uid` files before merging `main` (see Open points)."

## Open points for the integrator

- **`.uid` files (decided 2026-12-03, planning chat):** track them, never ignore `*.uid`. This PR carries one separate integrator commit with the 84 missing
  baseline `.uid` files for every script on `main`. The two already tracked (`tests/art/*.gd.uid`) were left untouched, so their IDs are preserved.
  A lane that adds a script commits its `.uid` with it (the import or the editor generates it; a plain headless test run does not).
  **Hazard for every other worktree:** a worktree that already generated its own untracked `.uid` for a script on `main` (npc-m2 and encounter-emma-cooper do)
  makes Git refuse the merge of `main`. Run `git clean -n -- '*.uid'` to list them, then `git clean -f -- '*.uid'`, before merging `main`.
  New scripts from npc-m2 and the encounter have no `.uid` yet; each lane commits its own after the merge.
- **`.import` files for `icon.svg` and `placeholder_tiles.png`:** committed in a second small commit so an imported worktree is not dirty. The game still does
  not load `placeholder_tiles.png` (D-022).

## For world-m2: the nine discovery animals (not imported by art-pass-1)

Owner decision 2026-11-17: art-pass-1 does not import or place these. world-m2 owns the discoveries.

- **Package path (read-only, outside the repo):** `~/dev/puppy-companion-art-work/package/source/frakassets/critters/`
  (manifest item N16, status "ready"). One `<animal>-<colour>_16px_scroller*.png` set per animal, plus a `.json` frame description each:
  cat (orange), fox, bunny (white), hamster, hedgehog, piglet, duckling (yellow), frog, turtle. Unmodified 16 px sheets, scroller angle,
  idle, walk, happy and sleep in four directions.
- **Licence and attribution:** CC BY 4.0, **credit required**: title "Free Pets Pack", author "Frakassets",
  source https://frakassets.itch.io/free-pets-pack, licence link https://creativecommons.org/licenses/by/4.0/, and a changes statement
  (these nine are unmodified; the puppy sheets are recoloured). The in-game credits panel (art-pass-1 PR 2, T17) already carries the
  Frakassets credit for the puppy sprites, so importing these adds files to `CREDITS.md` and the "unmodified" line, not a new credit.
- **When world-m2 imports them:** copy only the files used into `assets/` (art owns the folder, so request it through this file), list each in `CREDITS.md`,
  and run the import step. The credits cross-check test (PR 2, T6) fails if a file is missing from `CREDITS.md`.

## Contract changes

None in PR 1. PR 2 lists each shared-file change here (the `Visual` sibling in actor scenes, the tile resolver call in `world_map.gd`, the 2× framing keys).

# PR 2 interface record (art-pass-1 T5, written before any shared file is edited)

Written 2026-12-03 on `feat/art-pass-1b` (branched from `main` at `94d69e7`). It supersedes the "Contract changes: None in PR 1"
paragraph above for PR 2. Each entry gives the file, the exact node or API added, why, and the lanes it touches. Anything not listed here is
not touched. Decision rows: D-061 (tile resolver), D-062 (`Visual` approach), both `planned (art-pass-1b)`.

## What I read (2026-12-03) and the conclusion

The refs were refreshed with a fetch of `origin` and read with `show <ref>:<path>`. **Neither `feat/encounter-emma-cooper` (PR #9) nor
`feat/npc-m2` (PR #7) is merged into `origin/main` yet** (an ancestor check says no for both; `origin/main` is `94d69e7`).

| File | `origin/main` | `feat/encounter-emma-cooper` | `feat/npc-m2` |
|---|---|---|---|
| `scenes/actors/npc/npc.tscn` | 31 lines | identical to main (same md5) | identical to main |
| `scenes/actors/dog/dog.tscn` | 37 lines | identical to main | identical to main |
| `scripts/puppy/dog_controller.gd` | 708 lines | identical to main | identical to main |
| `scenes/actors/player/player.tscn` | 26 lines | not compared (no lane edits it) | not compared |
| `scripts/npc/npc_actor.gd` | 458 lines | **600 lines**: `take_control()`, `release_control()`, `control_step()`, `control_face()`, `set_talk_override()`, `clear_talk_override()`, `play_dialogue()` and the `talk_override_ended` signal; `get_body()` unchanged | **462 lines**: `configure()` sets `get_mover().step_time` from `def.step_time_s` (Emma 0.30 s per tile, default 0.15); `get_body()` unchanged |

What matters for art, verified in those files:
- `npc_actor.gd` on all three refs still returns `get_node("Body") as ColorRect` from `get_body()` and sets `Body.color` from the def. It never
  reads or writes anything else on `Body`.
- `dog_controller.gd` is the same on all refs. It hops by writing `Body.position` (and the `FacingIndicator`), shows emotes through the
  `Emote` `Label` and `get_emote_text()`, and exposes `dog_name`, `npc_mode`, `brain`, `get_state()` and the signal `behavior_changed`.
- The scene files are byte-identical across the three refs, so the additive scene edits below apply in any merge order. The only moving
  part is `npc_actor.gd`, and `Visual` only reads the sibling `GridMover` (its signals and `step_time`) and the hidden `Body`'s `position`.

**Conclusion: no script in the puppy, npc, encounter or core lanes is edited for the actor visuals, and no appearance hook is needed.**
- Player: `Visual` reads `GameState.player` (its preset id, `top_color`, `bottom_color`).
- Puppy: `Visual` reads `GameState.puppy.fur_id` when the dog is not in `npc_mode`.
- NPC dog (Cooper): `Visual` reads `dog_name` and `npc_mode` on the controller (public `var`s) and looks the sheet up under the lower-cased name.
- NPC: `Visual` reads the actor's `get_npc_id()` (public, already on all three refs).
- Emma's per-NPC pace (npc-m2) needs nothing from art: `Visual` reads `GridMover.step_time` at each `step_started`.

If one of these reads turns out to be impossible (for example a `dog_name` that is empty for Cooper), I stop and record an appearance hook here
(a named additive call in `dog_controller.gd` or `npc_actor.gd`) and **do not edit it until the owner OKs it**.
The NPC visual task (T14) rereads the three refs before touching `npc.tscn` and rebases on whatever has merged by then.

## The shared changes

| # | Change | File (owner) | Exact interface | Why | Affected lanes |
|---|---|---|---|---|---|
| 1 | `Visual` sibling | `scenes/actors/player/player.tscn` (integrator/core), `scenes/actors/npc/npc.tscn` (npc), `scenes/actors/dog/dog.tscn` (puppy) | New child `Visual` (`Node2D`, art-owned script under `res://assets/actors/`) of each actor root, added after `FacingIndicator`. `Body` and `FacingIndicator` keep their names, types, offsets and colors and get `visible = false`. `Visual` only reads `GridMover` signals (`facing_changed`, `step_started`, `step_finished`), `GridMover.step_time` and `Body.position`; it never writes `Body`, `FacingIndicator`, the grid or gameplay state. | A sprite is needed, and `Body` is a cross-lane `ColorRect` that five tests and two controllers use (design §2.2, Q2 = a). | puppy, npc, encounter (the actor scenes). No script edits. The five `ColorRect` Body tests stay unchanged. |
| 2 | `EmoteIcon` sibling | `scenes/actors/dog/dog.tscn` only | New child `EmoteIcon` (art-owned script) after `Emote`. The `Emote` `Label` stays `visible`-driven exactly as today and gets only a transparent font colour override. `get_emote_text()`, the label text and its `visible` flag are unchanged. `EmoteIcon` mirrors the label: label visible and its text in `assets/emotes/emotes.json` shows the 16x16 Kenney balloon, an unmapped text shows the label text. | 16x16 balloons instead of 8 px glyphs, with no change to the emote logic. | puppy (dog scene), encounter (Cooper's emotes use the same label). Player and NPC scenes get `Visual` only: they have no emote label. |
| 3 | Tile resolver call | `scripts/world/world_map.gd` (world seam, lanes.md §4) | **One call** in `_ensure_built()`, after `_map.apply_to(layer)` and before `WorldGrid.from_tile_layer`: `TileVariants.apply(layer, _map)`, plus its `const TileVariants := preload("res://assets/tiles/tile_variants.gd")`. `apply()` builds `ArtTileset.build()` (same custom data layer `solid`, same ids) and draws the art on two **child layers of `Tiles`**, `Art` (the main piece of each cell) and `Ground` (the picture under pieces with transparent pixels, `show_behind_parent`), then sets `Tiles.self_modulate` alpha to 0. **`Tiles` itself keeps the placeholder TileSet and the placeholder atlas coordinates** that `AsciiMap.apply_to` wrote, so `WorldGrid`, `get_tile_layer()`, `_map`, markers and every getter are untouched. It returns false and leaves the placeholder tiles showing when the art is not imported. | Variant tiles (rug and pond edges, roofs, fence posts) need more than one visual per logical id (design §5.1, Q4). **Deviation from design §5.1, which swapped the layer's tile set:** `tests/world/test_ascii_map.gd::test_scenes_world_grid_matches_the_map` reads `Tiles`' atlas coordinates against the placeholder table, so swapping them would have meant editing another lane's test, which T8 forbids. The art `TileSet` still carries `solid` for every piece and a test checks the `Art` layer's solid cells equal `Tiles`'. | world (seam, additive; the world root gets no new node); every lane that loads a world scene (the art must be imported, D-060). |
| 4 | Font and bubble constants | `scripts/core/ui.gd` (core) | `FONT_SIZE` 10 to 16 (Monogram 16, D5), `BUBBLE_BOTTOM` per actor kind (dog head near -8, human head near -24), bubble and toast padding derived from the new size. Constants and `_make_panel` only; the facade methods are unchanged. | D5 font trial. | integrator (core, contract change, lanes.md §10 request), dialogue (the same constants size its panel). T16. |
| 5 | Dialogue font overrides | `scenes/ui/dialogue_box.tscn` (dialogue) | The two `theme_override_font_sizes/font_size = 10` lines (65 and 71) become a 16 px Monogram override (`theme_override_fonts/font` plus size). The method set the UI facade calls is unchanged and this task does not change the panel size. | D5 font trial. | dialogue (presentation change, request). T16. |
| 6 | Per-scene `zoom` and `frame` | `data/scenes.json` (world, shape), `scripts/core/scene_router.gd` (core) | Two optional keys per scene: `zoom` (integer 1 to 3, default 1) and `frame` ({margin: [left, top, right, bottom] in pixels, backdrop, room_origin}; as built in T19 the margins are pixels: the recipe's 2-tile frame is [16, 32, 16, 16], and the key is absent by default). `SceneRouter` applies them on arrival (`camera.zoom`, `refresh()`, `set_map_rect` grown by the frame). A bad value is rejected into `get_errors()` and changes nothing (D-027). Trial switch: `house.zoom = 2`. | 2x indoor framing trial (D4, PD-1). | world (file shape), core (router), encounter (`CameraFocus` must restore the scene's zoom, tested). T19. |
| 7 | Top-anchored dialogue | `scripts/core/ui.gd`, `scenes/ui/dialogue_box.tscn` | Behind the same switch: anchor the dialogue to the top when the interaction target is in the lower half of the view (a pure function, tested). | D4 trial. | core, dialogue. T19. |
| 8 | Appearance hook | none | None needed (see the conclusion above). | | |

## Pose table (dog `Visual`, T11 and T12)

All inputs are public state read through the sibling `GridMover` signals and the controller (`get_state()`, `brain.describe_key()`,
`brain.get_emote_kind()`). `Visual` adds no behavior; it maps what is already visible. Frame counts are as delivered (walk 6, idle 8,
happy 6, sleep 12, per direction). The delivered Retriever and Cooper sheets are recoloured Shibas until T12.

| What the dog is doing | How `Visual` knows | Sheet |
|---|---|---|
| Walking (FOLLOW, a sniff step, a held approach or retreat step) | `GridMover.step_started` until `step_finished` | `walk` |
| FOLLOW, standing still | `get_state() == FOLLOW`, no step | `idle` |
| IDLE with nothing in progress ("sits nearby") | `describe_key() == "idle"` | `sit` (drawn in T12; `idle` until then) |
| IDLE, stay close ("standing posture") | `describe_key() == "idle_stay_close"` | `idle` |
| IDLE, sniff in place or hop | `idle_sniff_in_place`, `idle_hop` (the hop itself is `Body.position`) | `idle` |
| REACT `curious` | `get_emote_kind() == "curious"` | `idle` (the "?" balloon carries it) |
| REACT `excited` | `get_emote_kind() == "excited"` | `happy` frames (the "excited" pose) |
| REACT `uneasy` | `get_emote_kind() == "uneasy"` | `uneasy` (drawn in T12; `idle` until then) |
| HELD, not stepping | `get_state() == HELD` | `sit` (`idle` until T12) |
| Lying down (low Energy, homecoming) | not driven by the dog controller today; puppy-m2 or day-flow sets it later | `sleep` frames (a `set_pose("lie")` entry point exists for them; no new behavior logic here) |

Facing rows are down, left, right, up in every sheet. The optional "sniff, nose down" pose (spec 05 §5) is not drawn.

## Sheet lookup (`assets/dogs/sheets.json`, T11)

Art-owned, so `data/puppy/breeds.json` keeps its shape (no OQ-D12 change). Shape:

```
{
  "furs": {
    "retriever_golden": {"walk": "res://assets/dogs/dog_PLACEHOLDER_retriever_golden_walk.png", "idle": "...", "happy": "...", "sleep": "..."},
    "retriever_cream": {...}, "corgi_red": {...}, ... (only the furs whose files are imported)
  },
  "npc_dogs": {"cooper": {"walk": "res://assets/dogs/dog_PLACEHOLDER_npc_cooper_walk.png", "idle": "...", "happy": "...", "sleep": "..."}},
  "fallback": {"walk": "...", "idle": "...", "happy": "...", "sleep": "..."}
}
```

The puppy's key is `GameState.puppy.fur_id`. An NPC dog's key is `dog_name.to_lower()` ("cooper") when `npc_mode` is true. An unknown key picks the labelled
neutral `fallback` and warns once. `sit` and `uneasy` keys are added when T12 draws them; until then `Visual` falls back to `idle` for a missing pose.
T12 replaces the Retriever files and updates the changes line in `CREDITS.md`.

## Credits panel surface for opening-flow (T17)

Art supplies the panel and its text; opening-flow adds the menu entries and builds no panel. Scene `res://assets/credits/credits_panel.tscn`
(root script `credits_panel.gd`), text in `assets/credits/credits.txt`:
- `open()` shows the panel and takes the input lock reason `"credits"` (`GameState.push_input_lock("credits")`).
- `close()` hides it, releases exactly that reason (`GameState.pop_input_lock("credits")`) and emits `closed`. Esc (`cancel`) calls `close()`; the panel reads it in `_input` and marks it handled.
- Signal `closed()`. Keyboard only. The panel is a `Control` that the caller adds to its own UI layer and then opens with `open()`.
- The text names every non-CC0 or modified asset group in `assets/` (today: Frakassets "Free Pets Pack", CC BY 4.0, recoloured; later also the redrawn Retriever)
  and the CC0 credits. A test fails when `credits.txt` and `CREDITS.md` disagree.

## T9 notes (2026-12-03)

- `assets/actors/visual.gd` is the shared base of every actor `Visual` (player, dogs, later NPCs). API: `add_layer(id, sheets, tint)`, `set_layer_tint`,
  `set_pose` / `clear_pose` (extra poses, a step still shows walk), `get_pose()`, `get_row()`, `get_col()`, `get_rect()`, `advance(dt)`. It binds in `_ready` to
  the actor root's `GridMover` and `Body` and reads nothing else. Walk frame every `step_time / 2`, read at each `step_started`; a step that starts within 0.05 s of
  the last finish keeps the cycle; a walk with no `step_finished` 0.25 s after `step_time` returns to idle (a re-placed or released mover emits none).
- **`ArtTileset.build()` now builds once per process** and every world's `Art` and `Ground` layers share the one `TileSet` (nothing writes to it). Measured: about 10 ms
  per scene build before, 0.4 ms after. The ten milliseconds pushed `tests/npc/test_npc_actor.gd::test_one_real_step_takes_the_defs_step_time` (npc lane, wall clock: the
  tween's first delta includes the scene build) over its margin, 5 failures in 5 runs with the resolver on and 0 in 3 with it off. That test is unchanged.

## T10 and T11 notes (2026-12-03)

- **Player (T10):** `assets/characters/players.json` maps each preset id of `data/player/presets.json` (unchanged) to five layer sheets
  (`body`, `bottom`, `shoes`, `top`, `hair`; walk 64x128, idle 32x128). `PlayerVisual` reads `GameState.player` every frame, rebuilds on a preset change and
  tints only `bottom` (`bottom_color`) and `top` (`top_color`) through the layer sprite's `modulate`. The package delivers only baked human sheets, so the layers were
  made by re-running the package's own fit on each layer; composited with the default colours they equal the package sheets pixel for pixel.
- **Dogs (T11):** `DogVisual` (one 16x16 layer, sheets by `GameState.puppy.fur_id`, or by the lower-cased `dog_name` when `npc_mode`) follows the pose table above through
  `brain.describe_key()`. `EmoteIcon` mirrors the `Emote` label (balloon from `assets/emotes/emotes.json`, else the label text). No edit to `dog_controller.gd`, `npc_actor.gd` or
  any encounter or puppy test; the T5 conclusion (no appearance hook) held: `dog_name` is "Cooper" for the encounter's dog.
- **Deviation from design section 5.3, label transparency:** the `Emote` label is `self_modulate` alpha 0 (still `visible`-driven, text unchanged), not a font colour override.
  The encounter lane puts a dark `StyleBoxFlat` on that label during an encounter (`encounter_controller.gd::_style_emotes`); only a node-level alpha hides that backing as well.
  The balloon is white with its own outline, so the encounter's readability backing is not needed behind it.
- **Pose table status:** `sit` and `uneasy` have no sheets yet (T12); the idle sheet shows for them. Lying down is `DogVisual.lying = true` (the sleep frames); nothing in this lane sets it.
- **Fallback:** a fur id or NPC dog without sheets shows the cream placeholder sheet (labelled in `sheets.json`) and warns once. `Visual.is_loadable` / `load_texture` give every
  actor visual one message instead of an engine error when art is not imported.

## Request to the puppy lane (2026-12-03, from the first captured frames of the running game)

- **Spawn placement hides the puppy.** On a new game the puppy is placed on the cell directly north of the player, who faces down at arrival
  (`place_near_leader`). The 16x32 player sprite now covers a 16x16 dog on that cell completely, so only its balloon shows above the player's head
  (capture `01_boot_full_3x.png` in the review set). With the old colored rectangles nobody noticed. The art lane does not edit puppy code. Request: place the puppy
  beside the player at arrival (west or east, whichever is free), or on a cell the player's sprite does not cover. Owner or puppy lane decides; tests that pin the
  spawn cell would need the same change.
- **Emote balloons are as large as the dog (16x16 art on a 16x16 dog).** Readable, but heavy when the puppy stands directly below the player. T16 reviews balloon size and
  placement in bubbles; no puppy-lane change is requested.

## T12 notes (2026-12-06): the Retriever redraw (awaiting the owner's review, gate G3)

- **What was drawn:** the golden and cream Retriever, by script on the 16×16 frame grid, from the Frakassets Shiba frames: floppy ears, a feathered sweeping tail, a softer longer
  body, and redrawn outlines. Poses: walk 6, idle 8, happy 6, sleep 12 frames (all redrawn, so the Retriever never flips back to a Shiba) and two new sheets, **sit** (6) and **uneasy** (4),
  in four directions. The right-facing row of every sheet is the horizontal mirror of the left-facing row (declared and tested). Files: `assets/dogs/retriever_{golden,cream}_{walk,idle,happy,sleep,sit,uneasy}.png`.
  The edit scripts stay outside the repo (scratchpad).
- **Placeholders that remain:** Corgi (red, tricolor), Beagle (tricolor, lemon), Cooper, and the neutral fallback (the cream Shiba sheet, now stored as
  `assets/dogs/dog_PLACEHOLDER_fallback_*.png` because the old Retriever placeholder files were replaced). Frames and outlines unchanged for those. Corgi and Beagle wait for the owner's review of the Retriever.
- **Wiring:** only `assets/dogs/sheets.json` changed (the two furs gain `sit` and `uneasy`; the fallback points at its own files). `DogVisual` already picked `sit` and `uneasy` through the pose table and falls back to idle for a fur without them.
  No edit to `dog_controller.gd`, `breeds.json` or any other lane's file. `tests/art/test_dog_visual.gd` was updated for the new sheets (the Retriever now has its own sit and uneasy sheet instead of idle frames).
- **Honest status:** scripted pixel editing judged by eye. See the review pack for what reads well and what is weak. Not approved until the owner says so.

## T13 review note (2026-12-06): Retriever review pack, gate G3 (approved 2026-12-07)

Review pack (not in the repo; captures are evidence, not a test): `~/dev/puppy-companion-art-work/review-g3-retriever/` (17 PNGs).
Built from the running game with the real Main scene (probe and composer scripts stay in the scratchpad).

- `poses_retriever_golden.png`, `poses_retriever_cream.png`: the six poses (idle, walk, happy, sit, uneasy, sleep), four facings, 5x.
- `walk_retriever_golden.png`, `walk_retriever_cream.png`: walk, 6 frames x 4 facings.
- `silhouettes_three_breeds.png`: same-colour silhouettes and colours, Retriever against the Corgi and Beagle **placeholders** (labelled).
- `surfaces_retriever.png`: golden and cream, four facings, in the running game on honey wood, rug, grass, paving and road, 3x.
- `game_home_pair_*_6x.png`, `game_street_pair_*_6x.png`, `game_home_happy_golden_6x.png`, `game_*_full_*_3x.png`: the Retriever beside Cooper (a placeholder Shiba) at home and on the street.

**What reads well:** the Retriever's silhouette is clearly not the Shiba's in all four facings (drooping ears, longer softer body, feathered tail); the sit pose reads best; it stays visible on all five surfaces.
**What is weak or unfinished:** from behind (the up row) every pose is a rounded golden shape with little detail; at 16×16 the face is a few pixels, so the breed reads mostly from the ears and tail
in the side views; cream fur on pale paving relies on its outline for contrast; the emote balloon is as large as the dog (T16 reviews it); Corgi, Beagle and Cooper are still the Shiba
placeholders by design; scripted pixel editing judged by eye, not hand-drawn.
**G3 decision (owner, 2026-12-07):** the Retriever's overall design is **approved for the MVP**. One change was requested before final QA: the
rear-facing sleep pose must clearly read as lying down. Done: the up row of `retriever_{golden,cream}_sleep.png` is redrawn as a low, wide loaf
(head resting above the rump, ears flat, hind paws and tail along the ground; it first stood up like a bell). The other five poses were not touched, and
no broader redraw was made. `test_retriever_sheets` now asserts every sleep frame in all four facings is wider than tall and no taller than 11 px.
Corgi and Beagle stay the planned follow-up and are **not** part of PR 2.

## T14 notes (2026-12-07): NPC visuals (Emma, Mrs. Wilson)

- **What:** `assets/actors/npc_visual.gd` (`NpcVisual`, extends the shared `Visual`) and `assets/characters/npcs.json` (NPC id to baked sheet prefix, plus a labelled fallback).
  Sheets are the art package's baked `npc_emma_*` and `npc_mrs_wilson_*` (walk 64×128, idle 32×128, 16×32 frames, cyanowl, CC0, copied unchanged) and a grey
  `npc_PLACEHOLDER_neutral_*` pair (the male_light player sheet in greyscale) that an NPC id with no sheets shows, with one `push_warning` per id. An empty id (not configured yet) shows it silently.
- **Shared scene change (`scenes/actors/npc/npc.tscn`, additive only):** `Body` and `FacingIndicator` got `visible = false` (names, offsets, sizes and colours unchanged), a new `Visual` node
  (script `res://assets/actors/npc_visual.gd`) sits after `FacingIndicator`, `load_steps` 4 to 5. `GridMover` and `Interactable` are untouched. Re-read against `origin/main` (npc-m2 and the encounter are in main
  since `307ee56`); `npc.tscn` had no other change in either lane, so there was nothing to rebase.
- **No edit** to `scripts/npc/npc_actor.gd` or any NPC test. `NpcVisual` reads `get_npc_id()` (public, already there), the sibling `GridMover` signals and `step_time`, and the hidden `Body`'s `position`.
  `NpcActor.configure()` still writes `Body.color` from the def (the Body is just hidden); `test_npc_actor`'s Body size and offset assertions pass unchanged.
- **Cadence:** read from the NPC's own mover at each step start, half of `step_time` per frame. Emma (npc-m2's 0.30 s per tile) advances a frame every 0.15 s, the player every 0.075 s. `NpcActor.configure()` runs after `_ready`, so `NpcVisual` checks the id every frame and swaps sheets when it changes.
- **Mrs. Wilson** has sheets and a mapping, but no `data/npcs/mrs_wilson.json` exists yet: she is not in the game until the NPC lane (npc-m3) adds her. When it does, `id` must be `mrs_wilson` and no art change is needed.
- **Evidence:** `~/dev/puppy-companion-art-work/review-t14-npcs/` holds `npcs_beside_player_6x.png` (the player, Mrs. Wilson and Emma side by side at actual size; the player's preset and
  the two NPCs read as three different people) and `npcs_full_3x.png` (the running neighbourhood: the real Emma by the park bench, the puppy and the player). Mrs. Wilson and the beside-the-player Emma in the close-up are real `npc.tscn` instances placed for the capture; the real Emma in the full frame is spawned by the game.
- **Tests:** `tests/art/test_npc_visual.gd` (14 tests: mapping, sheet contract, own sheet by id, characters differ, unknown id and unconfigured placeholder, configure after ready, cadence at 0.30, 0.15 and 0.40 s, facing rows, scene shape, Body colour still written, the Visual never writes).

## T15 measurement (2026-12-07): Monogram 16 against the real dialogue

Measured, not changed: `ui.gd`, `dialogue_box.tscn` and the 464×72 panel are untouched. Method: a headless probe outside the repo (scratchpad `measure_font.gd`) loads
`assets/proof/monogram-extended.ttf`, sets integer size 16, and uses real `Label` nodes and `TextParagraph` (the wrap the dialogue box's Body label uses: smart word wrap, 440 px wide,
`max_lines_visible = 3`) over every text string in `data/dialogue/*.json`, `data/encounters/emma_cooper/dialogue.json` and `data/npcs/emma.json` (108 strings; `{puppy}` expanded as the 7-character
"Biscuit"; the real name is chosen in play). Pixel rendering (antialiasing and hinting off, `.import` says `antialiasing=0`, `hinting=0`) is judged by eye in T16's captures, not here.

| What | Monogram 16 |
|---|---|
| Line height | **13 px** (ascent 11, descent 2); a one-line `Label` is 13 px tall |
| Advance | **6 px per character**, monospace (M and i both 6) |
| Panel text width | 464 − 8 − 16 = **440 px**, so **73 characters per line** (219 in three lines) |
| Panel content height | 72 − 4 − 4 = **64 px** |
| Speaker + 3 body lines | 13 + 1 + 3×13 = **53 px: fits, 11 px spare** (speaker + 3 lines also fit the 64 px) |
| Longest 20 lines | 76 to 93 characters each, **every one wraps to 2 lines** (puppy, house and encounter text) |
| All 108 strings | 83 fit on 1 line, 25 need 2 lines, **none needs more than 3** (so nothing is cut by `max_lines_visible`) |
| Four choices | 4×13 + 6 = **58 px tall**; the choice panel's bottom edge sits 82 px above the screen bottom, so its top is at y = 130 of 270 |
| Most choices in one real node | **5** (the fifth shows without a number key): 5×13 + 6 = 71 px, top at y = 117 |
| Widest real choice | `> 1. No thanks, let's give them space`, **222 px** (the choice panel is right-anchored, 8 px from the edge) |
| Speech bubbles | one unwrapped line (the UI sets no width limit), 5 + 5 px margins: Emma's two lines are **228 px** and **246 px** wide on a 480 px screen, 16 px tall including margins |
| Longest dialogue string as a bubble | 570 px, wider than the screen. It is not shown as a bubble today; a bubble with text this long would need a wrap width (T16 notes it) |

Recommendation line (not implemented, the owner decides): by these numbers the 464×72 panel holds speaker plus three lines at size 16 with room to spare, so no panel change is indicated; the
open questions are visual (does 16 px read as the right weight next to 16×32 sprites at 1×) and the bubbles' missing width limit, both for T16's captures.

## T16 notes (2026-12-07): Monogram 16 trial in the UI, bubbles, emote balloon review

**What changed (all behind the one font constant; revert by setting `UI.FONT_SIZE` / `DialogueBox.FONT_SIZE` back to 10 and removing the font calls):**

| Where | Change |
|---|---|
| `assets/ui/ui_font.gd` (new, art) | Loads Monogram (`assets/proof/monogram-extended.ttf`) at the integer size 16 as a `Theme`; the render flags are the font's committed import settings (antialiasing 0, hinting 0, subpixel positioning 0, oversampling 0, set in T2); null with one `push_error` before the import step |
| `scripts/core/ui.gd` (core, contract) | `FONT_SIZE` 10 to **16**; new consts `BUBBLE_GAP = 3.0` and `BUBBLE_MAX_WIDTH = 176.0`; new static `bubble_bottom_of(node)`; `BUBBLE_BOTTOM` stays **-27** and is the default; `_ensure_built` sets the Monogram theme on the dialogue box; `_make_panel` puts the font on the bubble and toast label and wraps a bubble wider than `BUBBLE_MAX_WIDTH`; `bubble()` measures and places the bubble after adding it to the tree. `ui.gd` now preloads `assets/ui/ui_font.gd` |
| `scenes/ui/dialogue_box.tscn` (dialogue) | Speaker and Body `font_size` 10 to 16; nothing else (the 464×72 panel, margins, 3-line limit are unchanged) |
| `scripts/dialogue/dialogue_box.gd` (dialogue) | `FONT_SIZE` 10 to 16, **one constant for the choice labels** (not in the plan's file list; there is no other way to size those labels, because a node's explicit override beats the theme). Flagged here and in the PR; no method changed |
| `assets/actors/emote_icon.gd` (art) | The fallback text (an unmapped emote) uses Monogram 16 in a 24×13 box |

- **Bubble position:** `UI.bubble_bottom_of(node)` is 3 px above the top of the node's `Visual` picture (`Visual.anchor`): **-27 for a 16×32 person (as before)**, **-11 for the 16×16 dog** (it was -27, a whole tile above the head), -27 for a node with no `Visual`.
- **Bubble width:** a bubble is at most 176 px wide and wraps longer text (Emma's greeting is 246 px on one line in Monogram 16, T15); the bottom edge stays put however many lines it has. The toast wraps at 440 px (`TOAST_MAX_WIDTH`, added in QA round 1: the encounter's observe toast is one line of up to about 820 px in Monogram 16).
- **Why a font override on the label, not only a theme:** a bubble is measured before it enters the tree, and a theme is inherited only inside it, so the first version sized the bubble with the engine's default font (41×23 for "Woof", 34×16 correct). Overrides plus a manual theme-changed notification fix it; `test_ui_font` pins the sizes.
- **No existing test was edited.** `test_ui_queue`'s bubble position assertion (no `Visual` on its node) passes unchanged.
- **Measured fit, with captures** (`~/dev/puppy-companion-art-work/review-t16-ui/`, real game, 3× is the whole 480×270 frame): a three-line dialogue (two real lines joined) and speaker fit the 72 px panel with room; four choices (the widest real choice) fit and sit above the panel; the person's wrapped bubble and the dog's bubble read cleanly, and the short "Saved" toast reads cleanly (the long observe toast was not captured; its wrapping is pinned by `test_ui_font`). Everything captured is legible and inside its panel.
- **Reported, not hidden:** (1) the dialogue and choice panels still cover the lower third of the room (the PD-1 trial in T19 addresses it); (2) the choice panel covers the middle of the room view at four options; (3) a dog's bubble and its emote balloon occupy the same space above the head (the bubble is drawn on top). Nothing raises a dog bubble today, so it is dormant, but a future producer must pick one; (4) the dog's bubble sits lower than a person's, so beside a person it can touch their hair.

**Emote balloon review (owner request, T16).** The six Kenney balloons are 16×16 each and fill the whole frame (a 13 px body plus a 3 px tail). The Retriever's opaque pixels are 12×13 in its 16×16 frame, a person's head about 14×11 and a person 16×32. So a balloon is **1.3× the dog's width and 1.2× its height, and half a person's height**: it dominates the dog it belongs to (see `~/dev/puppy-companion-art-work/review-t14-npcs/npcs_beside_player_6x.png`, the "?" above the puppy).
Options (the balloon stays as built in this PR until the owner decides): **A.** keep 16×16 (legible, loud); **B.** a 12×12 set, redrawn by hand for the six glyphs (new art, small; about 70% of today's size, still readable); **C.** keep the art and show the balloon above and to the side of the head, which removes the stacking but not the size. Recommendation: B as a follow-up task, because a nearest-neighbour shrink of the 16×16 art turns the glyphs to mush.

**Request for lanes.md §10 (integrator, paste-ready):** UI facade table: `FONT_SIZE` is 16 (was 10); `BUBBLE_BOTTOM` (-27) is the default bubble bottom for a node with no `Visual`; add `BUBBLE_GAP` (3), `BUBBLE_MAX_WIDTH` (176), `bubble_bottom_of(node)`, and "a node's bubble sits 3 px above the top of its `Visual` picture". Affected lanes: dialogue (`dialogue_box.tscn`, `dialogue_box.gd` `FONT_SIZE`), encounter and npc (they call `UI.bubble` / `say`), puppy (a dog's bubble height).

## T17 notes (2026-12-07): Credits panel and attribution text

**Credits panel surface, for opening-flow (and anyone who adds a menu).** No menu was built here.

| Item | Contract |
|---|---|
| Scene | `res://assets/credits/credits_panel.tscn` (root `CanvasLayer`, layer 20: above the dialogue UI at 10, below the debug overlay at 50 and the fade at 100). `add_child` an instance anywhere; it starts hidden |
| `open()` | Shows the panel at the top of the text and pushes the input lock reason **`"credits"`** (`CreditsPanel.LOCK_REASON`). Opening an open panel does nothing |
| `close()` | Hides it, pops `"credits"` and emits `closed`. Closing a closed panel does nothing |
| `signal closed` | Emitted once per close, after the lock is released, so a listener may reopen |
| Keys while open | `cancel` (Esc) closes; `move_up` / `move_down` scroll three lines; read in `_input` and marked handled |
| Locks | Takes and releases only `"credits"`; also releases it if the panel is freed while open |
| Queries | `is_open()`, `get_text()` |
| Look | The dialogue panel's style (same colours and 1 px border), Monogram 16 through `assets/ui/ui_font.gd`, no buttons, no focus, mouse ignored (keyboard only) |

- **Text:** `assets/credits/credits.txt`: the Frakassets attribution (title "Free Pets Pack", author, source, licence link `https://creativecommons.org/licenses/by/4.0/`, and a **Changes:** line that says the Retriever's ears, tail, body and outlines are redrawn, fur recoloured, sit and uneasy poses added, and that the Corgi, Beagle and Cooper are still the same recoloured Shiba frames with frames and outlines unchanged), then the CC0 credits (Kenney, cyanowl, Monogram) and the project's original props.
- **Kept honest by a test:** `tests/art/test_credits_panel.gd` parses `CREDITS.md` and fails if `credits.txt` disagrees with it on the CC BY group (author, title, source, licence link of every CC BY row, exactly one CC BY group in the text), on the changes line (redrawn with ears, tail, body, outlines for the Retriever, unchanged placeholders for the rest, the placeholder dogs named; if `CREDITS.md` stopped saying "redrawn" the panel would fail until the text changed), on a graded CC0 group, or on a CC0 author left out.
- **A documentation bug found by that test and fixed:** the two Retriever rows and the neutral-fallback row of `CREDITS.md` (T12) had nine cells under an eight-column header, so their Files, Changes and Credited-in-game columns were shifted. They are eight cells now, with the "Frakassets frames, modified (CC BY 4.0 requires saying so)" statement moved into the Changes cell.
- **Export note (for exports-e1, pending, not claimed passed):** the text is read from `assets/credits/credits.txt` with `FileAccess`, like the repo's `data/*.json`, so an export preset must include `*.txt` under `assets/credits/` as it must include the JSON data files.
- **Evidence:** `~/dev/puppy-companion-art-work/review-t17-credits/` (the panel at the top and scrolled, 3× the whole 480×270 frame, over the running game). Real Down and Esc through the input system scrolled it and closed it: `closed` emitted once, no lock left.
- **Known, small:** a scroll step is three lines, so a half line can show at the bottom edge of the text area between steps.
## Requests from puppy-m2 (2026-12-03, published before implementation)

Canonical text: `docs/lanes/puppy.md`, section "puppy-m2 ... published interface" (puppy-m2 is merged, PR #11, 2026-12-07).
You can code against this now. All additive. No `.tscn` edit, `Body` untouched, node names kept.

- **Poses:** `DogController.get_pose() -> String` (`"stand"`, `"sit"`, `"lie_down"`, constant `DogController.POSES`) and the signal
  `pose_changed(pose)`. Required pose mapping: stand (walk/idle by movement), sit, lie down. Excited and uneasy stay the existing
  reactions (`behavior_changed`, `brain.get_emote_kind()`).
- **Emotes:** two new kinds, **`happy`** and **`sleepy`**, next to `curious`, `excited`, `uneasy`. They live in
  **`BehaviorData.DOG_EMOTE_KINDS`** (`is_dog_emote_kind()`). `BehaviorData.EMOTE_KINDS` stays the original three, because the encounter
  lane validates its cue emotes through it. Read the kind from `brain.get_emote_kind()` as before. Graybox texts `<3` and `z`
  (check the Monogram glyphs). Please map both in `EmoteIcon`.
- **`PoseCue`** (code-built `ColorRect`, graybox only): set **`pose_cue_enabled = false`** on the dog to retire it. Don't set its
  `visible`. **`leash_line_enabled`** does the same for the outdoor `LeashLine`.
- **Open coordination item, the bed anchor:** in the homecoming the puppy rests on the free cell **beside** the bed. `get_rest_toward()
  -> Vector2i` is the direction to the bed, `Vector2i.ZERO` otherwise. Tell me in this file the offset, facing and draw order you want
  so the finished art shows it resting at the bed. I won't change the grid cell it uses.

### puppy-m2 as built (2026-12-07): what the movie-mode visual check found for art

Full text: `docs/features/puppy-m2/visual-check.md`. No code bug. The interface above is as built (`get_pose()`, `pose_changed`, `POSES`,
`get_rest_toward()`, `pose_cue_enabled`, `leash_line_enabled`, the five dog emote kinds). What concerns art:

- **`sit` and `lie_down` look the same in the graybox.** One dark `PoseCue` bar covers the lower half of the body for both, so only
  `describe()` tells them apart. Real sprites replace it. The idle `lie_down` of a tired puppy reads as "something changed" more than "lying down".
- **Emotes have no dark backing indoors.** The dark rounded backing outdoors comes from `scripts/encounter/encounter_controller.gd`
  `_style_emotes` (applied to both dogs while an encounter runs outdoors). In the house the emote is the bare white glyph from `dog.tscn`, so
  the homecoming `z`, `?` and `<3` are faint on the beige floor (legible at 7x zoom, easy to miss at 1x). **`EmoteIcon` should cover this in
  every scene.** Not fixed in the puppy lane (OQ-D21). The `<3` glyph also needs the Monogram check (OQ-D19).
- **Bed anchor, still open (A-028, OQ-D18).** In the capture the low-Energy puppy walked to the cell directly above the bed tile, lay there with `z`
  and faced the bed (`get_rest_toward()` returned (0, 1)). It reads as "lying right beside the bed", which is the owner's temporary answer.
  Tell me the offset, facing and draw order you want, here, and I will wire it. The grid cell stays as it is.
- **Discovery facing and hop (OQ-D20).** During an investigation the dog faces the ground on its step out and faces up (away from the
  player) after the step back, not the discovery. The playful hop is 3 px for about 4 frames, a small flick at 1x. Check both at the
  owner's 3x window with real discovery sprites, then tell me if the facing should follow the target.
- **The 16 by 32 player box hides the puppy** when it is directly behind or above the player, and the leash line with it. The line itself is 1 px
  dark and starts at the puppy's centre, where the facing dot is. Restyle or replace it as you like (`leash_line_enabled = false`).
- Ownership: this lane keeps every node name, makes no `.tscn` edit and never changes `Body`'s position or size.
## Requests from world-m2 (2026-12-03, published from `feat/world-m2`; the owner approved the design)

Source: `docs/features/world-m2/design.md` §7. world-m2 owns the discoveries (see "For world-m2" above) and asks art for one
tile-resolver behaviour, plus a bounded shared-path addition that world-m2 makes itself.

**Status (2026-12-07, merged to `main` in PR #10, `180ca4a`):** the markers, the import, the checks and the
credits rows are **DONE**. **R1 is still OPEN** (art's code, not on `main`). Details: `docs/lanes/world.md`, "world-m2 as built".

**Markers (names are fixed; cells are pinned by tests in `tests/world/`).** Each is one cell on the neighborhood map. The
logical tile stays `object` (the park sign stays `sign`), so **tile ids and collision do not change**.

| Marker | Cell | Ground around it | Animal |
|---|---|---|---|
| `object:discovery_hedgehog` | (3,8) | grass, front yard | hedgehog-brown |
| `object:discovery_cat` | (11,8) | grass, north end of the crosswalk | cat-orange |
| `object:discovery_duckling` | (12,18) | grass, pond's east edge | duckling-yellow |
| `object:discovery_frog` | (7,19) | grass, pond's west edge | frog-green |
| `object:discovery_bunny` | (17,18) | grass, beside the flower bed | bunny-white |
| `object:park_sign` | (9,8) | grass, tile `sign` | none |

**R1 (OPEN): a request to the tile resolver (art-owned code, `assets/tiles/`; world-m2 does not edit it).** A cell that carries an
`object:discovery_*` marker should draw the ground of its surroundings (grass at all five cells today: resolve it from the
neighbours as if the cell were `grass`) and **not** the generic `object` piece, which art-pass-1b draws as a round table.
Keep the logical id `object` and its solidity (the cell must stay blocked). The finished discoveries show the animal
standing on suitable ground with no table under it. `TileVariants.apply(layer, _map)` already has the map, so the markers
are readable there. Until R1 lands, world-m2's graybox shows the bright `object` block under the sprite, which the owner
accepted as temporary.

**What world-m2 itself adds (a bounded change in art's tree, as the owner allowed). DONE, on `main`:** the 15 files are
in `assets/discoveries/`, byte-identical to the package (all 15 sha256 matched `checksums.sha256` before and after copying and
are pinned in `tests/world/test_discovery_assets.gd`); the import ran once with exit 0, wrote 10 `.import` files (PNGs only, none
for the `.json`), and each PNG loads as a 192×256 `Texture2D`; `CREDITS.md` has 15 new rows; the markers exist on the map.
- `assets/discoveries/`: for each of the five animals, `<animal>_16px_scroller_outline_lit.png`,
  `<animal>_16px_scroller_shadow.png` and `<animal>_16px_scroller.json`, copied byte for byte from
  `~/dev/puppy-companion-art-work/package/source/frakassets/critters/` and checked against the package's
  `checksums.sha256`. 192×256, 16 px frames, `Idle_South` at y=64 (8 frames, about 83 ms). No other animal is imported.
- `CREDITS.md`: one row per file (CC BY 4.0, "Frakassets", https://frakassets.itch.io/free-pets-pack, unmodified). The
  credits panel already carries the Frakassets credit, so the rows extend it and add no new credit.
- The sprites are drawn by world-m2's `scripts/world/discovery.gd` as children of the world's `Actors`. Nothing in
  `assets/tiles/`, `assets/actors/` or `scripts/world/world_map.gd` changes.

**Merge notes:** both lanes append to this file and to `CREDITS.md`, so whoever merges second keeps both. After the
import, run the import step once (D-060). The credits cross-check test (PR 2, T6) passes once the rows are in (the rows are in;
that test lives on art-pass-1b and was not run against this branch).

## R1 done (2026-12-07): ground under the discovery cells

world-m2's request R1 (above) is implemented in the tile resolver, after merging `main` (world-m2 is in, `080cbeb`).

- **What:** a cell with an `object:discovery_*` marker now draws the ground of its surroundings (grass at all five cells) and no `object` table. `TileVariants.resolve_cell` gives such a cell the main piece `object_hidden` and the ground `_context_ground(...)` (grass when any neighbour is outdoors, as before).
- **`object_hidden`** (`assets/tiles/art_tileset.gd`): a new props-atlas cell that is fully transparent, serving the logical id `object`, so it carries `object`'s solidity. `ArtTileset.INVISIBLE_PIECES` lists it and `ArtTileset.is_invisible()` names it; the two tests that demanded every piece draw a pixel exempt exactly that piece (and assert it is clear).
- **Untouched:** the logical id (`object`), collision (the cell stays blocked), the markers and their cells, every other `object` cell (it keeps the round table), `object:park_sign` (a `sign`), and `world_map.gd`. The logical `Tiles` layer is exactly as before; only the art layers differ.
- **Tests:** `tests/art/test_discovery_ground.gd` (5 tests: the fixture's discovery cell hidden over grass, an ordinary object cell unchanged, all five neighbourhood cells, collision, markers and logical ids on the real scene, the piece transparent in the atlas) with the fixture `tests/fixtures/art/object_world.json`. The existing "art solid cells equal logical solid cells" tests still pass unchanged.
- **Evidence:** `~/dev/puppy-companion-art-work/review-r1-discoveries/r1_five_animals.png`: hedgehog, cat, duckling, frog and bunny on grass in the running neighbourhood, no blocks or tables. Note for captures: a 16×32 person standing directly below a 16×16 animal hides it with the head; stand beside it.

## T18 notes (2026-12-07): the sofa and the home props, room review

- **The sofa (new, draft quality):** `assets/props/prop_draft_sofa_left.png`, **16×32**, backrest down the left edge (it stands against the left wall), two cushions, an armrest at each end, in the draft props' palette (teal like the bowl, the props' outline colour). It is drawn by two cells of the props atlas: `couch` (top half) and `couch_bottom` (bottom half), replacing the stand-in chair tiles, in `art_tileset.gd` (`PROPS_CELLS` gained `vslice:N` and `empty` modes). The map's two `couch` cells (1,4) and (1,5) stay `couch` and blocked; the resolver already chose `couch` for the upper cell and `couch_bottom` for the lower, so `tile_variants.gd` did not change for it.
- **The care props** (bowl, bed, toy basket, leash hook) and the doormat keep their draft art, ids, cells, markers (`object:food_bowl` (10,1), `object:toy_basket` (2,8), `object:bed` (1,8), `object:leash` (7,9)) and solidity; `tests/art/test_props.gd` (5 tests) pins ids, file sizes, the sofa's 16×32 size and left-wall orientation, that its blocked cells equal the map's `couch` cells and no others, that its two atlas cells are the two halves of the file pixel for pixel, and the markers and drawn pieces on the real house scene.
- **Still draft** (named in CREDITS.md as drafts, project art, not final): **the sofa, the food bowl, the pet bed, the toy basket, the leash hook, the doormat**, and the unused ball, bone, full-bowl and empty-hook files. None has had a final-art pass; they read at 1× and 3× but are scripted, small and plain. **Weak in the room capture:** both tables (the one on the rug and the dining table) draw as plain tan blocks from the Kenney Indoor sheet; they look unfinished next to the sofa and need a table piece with a visible top (not drawn in this PR, listed as a follow-up).
- **State changes (the bowl, the leash):** no hook exists. Nothing in the world code swaps a tile at runtime (`AsciiMap.apply_to` is the only writer of cells), and the flags that mark the change (`day1.fed_puppy` for the bowl; the leash being taken) have no art-side reader. So the room shows one state: the **empty bowl** and the **leash on its hook**. The art for the other states is already in the repo (`prop_draft_bowl_full.png`, `prop_draft_hook_empty.png`). **Request (world / dialogue lane, no flag logic written here):** when `day1.fed_puppy` is true show the full bowl, and when the leash is taken show the empty hook; the simplest seam is a world call that changes the logical tile of the marker cell, with art adding a `food_bowl_full` / `leash_hook_empty` piece in the same atlas. Affected lanes: world (the call), puppy-m2 / dialogue (the flags).
- **Evidence:** `~/dev/puppy-companion-art-work/review-t18-room/t18_room_3x.png` (the whole home at 3×, real game).

## T19 notes (2026-12-07): the 2× indoor framing trial (PD-1), behind a switch

**PD-1 was accepted by the owner on 2026-12-07 after an in-game playtest; real 16:10 and fullscreen coverage stays unverified (the owner did not try 16:10).** The trial is **on** for the house. To turn it off, set `house.zoom` to `1` in `data/scenes.json`: the camera goes back to 1× and the backdrop and wall frame stay (spec 05 §8.8).

**Contract changes (core and world-shaped files, all additive; request for `docs/workflow/lanes.md` §10, paste-ready):**

| File | Change |
|---|---|
| `data/scenes.json` (world shape) | Two optional keys per scene. `zoom`: an integer 1 to 3, default 1, the camera zoom while that scene is current. `frame`: `{"margin": [left, top, right, bottom], "backdrop": "<image path>", "room_origin": [x, y]}`, margins are integers 0 to 64. The house has `zoom: 2` and `frame: {margin [16, 32, 16, 16], backdrop assets/frames/house_frame.png, room_origin [144, 96]}` (the package recipe's 2-tile frame) |
| `scripts/core/scene_router.gd` (core) | New `get_scene_zoom(scene_id) -> int` and `get_scene_frame(scene_id) -> Dictionary`; `_swap` applies the scene's zoom, grows the camera rect by the margins, calls `refresh()` through `set_map_rect`, and hangs the backdrop as a `FrameBackdrop` sprite (z -100, its `room_origin` on the world origin) under the world; after `Events.scene_changed` it puts the scene's zoom back if a released `CameraFocus` restored the previous scene's. A bad `zoom` or `frame` is rejected with a `get_errors()` message and ignored (zoom 1, no frame). The rollback path restores the old scene's zoom and rect too. No door, spawn, marker, cell or collision code changed |
| `scripts/core/ui.gd` (core) | `top_anchor_enabled` (set from the registry on every `scene_changed`: true when the scene's zoom is above 1), static `dialogue_anchors_top(enabled, target_y, view_height)` (true only when on and the target is below the middle of the view), and `play_dialogue` places the dialogue box at the top for a target in the lower half and puts it back at the bottom when the dialogue ends. Default off, so every other dialogue is exactly as before |
| `scripts/dialogue/dialogue_box.gd` (dialogue) | Additive `set_top_anchored(on)` and `is_top_anchored()`; the 72 px panel, margins and text are unchanged; going back restores every anchor and offset exactly |
| `assets/frames/house_frame.png` (art) | The 512×352 backdrop and wall frame drawn from the recipe (five backdrop bands, a wood frame filling the camera rect, window tops above the six window cells), original art |

- **Tests that other lanes own, edited only because the house is now framed** (each change swaps a hard-coded "the house is at zoom 1 with rect 0,0,224,160" for the house's real zoom 2 and rect -16,-32,256,208, or for the scene's own zoom read from the router; no assertion about behaviour was weakened): `tests/core/test_scene_router.gd` (two tests), `tests/world/test_camera_focus.gd` (`_assert_restored` takes the scene's zoom; four call sites and one assertion), `tests/encounter/test_encounter_camera.gd` and `tests/encounter/encounter_flow.gd` (the camera-on-player helper compares with the scene's own zoom). Listed in the PR.
- **New tests:** `tests/art/test_indoor_framing.gd` (14): the real registry values, bad values rejected with a message and nothing changed (ten bad cases), zoom 2 and the framed rect and limits on entering the house, the view never leaving the rect at five cells, the backdrop's position and coverage (it covers the 2× view and the 1× view), no zoom outdoors and a door restoring it, `house.zoom` 1 keeping the frame and backdrop, `CameraFocus` focus-then-release returning to a per-scene zoom of 2 (fixture) and a focus released by the swap into the house, doors, spawns, markers and collision unchanged against a fresh house, the anchor rule as a pure function (middle is not lower half), the box going to the top and back exactly, `play_dialogue` anchoring top only with the switch on and a lower-half target, and the switch following `scene_changed`. Fixtures: `tests/fixtures/scenes/{zoom1_house,zoom2_neighborhood,invalid_framing}_scenes.json`.
- **Numbers from the running game** (a walk of the framed house, per frame, not investigated): the camera centre clamps to the framed rect (x 104 to 120, the frame adds only 16 px each side; y 40 to 88) and follows the player exactly on y; the player moves 3.56 to 3.70 screen px per frame at 2×; the camera centre showed one fractional value (y 41.78) at the start of a vertical follow. No jitter was seen in the numbers; no more than that is claimed.
- **Reported, not fixed:** (1) the toast sits at the top centre, so with a top-anchored dialogue the two overlap if a toast shows at that moment; (2) a top-anchored dialogue only applies to dialogues opened through `play_dialogue` (interactions); encounter lines said straight through `UI.say` stay at the bottom; (3) the frame art is a first draft by script.

## puppy-m2 wired into the art (2026-12-07, after merging PR #11)

Reply to "Requests from puppy-m2" above. Nothing in the puppy lane changes: no `.tscn` edit, `Body` untouched, no new call into `dog_controller.gd`. Everything below reads the published interface from `DogVisual` (`assets/actors/dog_visual.gd`).

- **Distinct `sit` and `lie_down`:** `DogVisual` takes its pose from `DogController.get_pose()`: `stand` shows walk (while a step runs) or idle, `sit` shows the Retriever's **sit** sheet, `lie_down` shows the **sleep** sheet (and a reaction over `lie_down` keeps the lying frames, as the controller reports it). The three sheets are different drawings, so the "something changed" ambiguity of the graybox bar is gone. The old stand-in rule (a plain idle or held dog sits) is removed: published `stand` is idle.
- **`PoseCue` retired when real pose art replaces it:** `DogVisual` sets `pose_cue_enabled = false` on the player's puppy exactly while its fur has real sit and sleep sheets (today the two Retriever furs), and gives it back (`true`) only if art itself turned it off, when a fur that still shows placeholder art (Corgi, Beagle, the fallback) replaces the Retriever, so a placeholder's sit and lie down stay marked until their art is drawn. Art never overrides a switch another owner set. An NPC dog (Cooper) is never touched. Art never sets the cue's `visible`.
- **Emotes, indoors and outdoors:** `EmoteIcon` now maps the graybox glyphs of the two new kinds, `<3` (**happy**) to the heart balloon and `z` (**sleepy**) to the sleep balloon (`assets/emotes/emotes.json`). Every emote is the 16×16 balloon with its own dark outline and white body, drawn by `EmoteIcon` in every scene, so the faint bare glyph on the beige floor (the finding in "as built") is covered without the encounter's backing; the encounter's `_style_emotes` backing stays invisible because the `Emote` label is transparent (OQ-D21 is answered by this). The Monogram check of `<3` and `z` (OQ-D19) is moot: the balloon shows the picture, and an unmapped text falls back to Monogram 16.
- **Bed anchor (A-028, OQ-D18), the answer you asked for:** *offset* **4 px toward the bed** (`DogVisual.REST_NUDGE_PX`), applied to the dog's picture only and only while the pose is `lie_down` and `get_rest_toward()` is not `Vector2i.ZERO`; *facing* **the bed side**, which is what the controller already does (`get_rest_toward()` is also the way the mover faces, so the sheet row is the bed side: down, left, right or up); *draw order* **the default**: actors draw above the tile layer and below nothing else, so the lying puppy overlaps the bed's edge. The grid cell it rests on, `Body` and the controller are unchanged. Nothing is needed from the puppy lane.
- **The outdoor leash stays visible:** `leash_line_enabled` is never touched. The line is a child of the dog drawn before the dog's picture, so the picture covers the line's first pixels at the puppy's centre and the line shows from there to the player, as in the graybox. Checked in the captures.
- **Tests:** `tests/art/test_dog_visual.gd` (18, four new): sit, lie_down and stand are three different sheets from the published pose; the cue is off for the Retriever and on for a placeholder fur and never touched for Cooper, the leash switch stays on; the bed nudge toward each direction, none without a bed, none for a sit; every emote kind including happy and sleepy shows its balloon. Existing assertions about idle and held dogs now expect idle (the published `stand`).


## PR 2 summary (2026-12-07): every contract change and request, one place

**Shared files this PR changes (all additive except where noted), with the lanes they touch.** Everything else is art-owned (`assets/`, `tests/art/`, `tests/fixtures/art/`) or a sync doc.

| File | Change | Lanes |
|---|---|---|
| `scenes/actors/player/player.tscn`, `npc/npc.tscn`, `dog/dog.tscn` | A `Visual` child (and `EmoteIcon` on the dog); `Body` and `FacingIndicator` get `visible = false`, same names, types, offsets and colours; the dog's `Emote` label is drawn transparent. No script edits | puppy, npc, encounter, integrator |
| `scripts/world/world_map.gd` | +2 lines: one const and one call to `TileVariants.apply` | world |
| `scripts/core/scene_router.gd` | `get_scene_zoom`, `get_scene_frame`, per-scene zoom, framed camera rect, backdrop sprite, re-applied zoom after `scene_changed` (T19) | core, world, encounter |
| `scripts/core/ui.gd` | `FONT_SIZE` 16, Monogram on bubbles, toast and the dialogue box, `BUBBLE_GAP`, `BUBBLE_MAX_WIDTH`, `bubble_bottom_of`, `top_anchor_enabled`, `dialogue_anchors_top`, dialogue placement in `play_dialogue` (T16, T19) | core, dialogue, encounter, npc, puppy |
| `scripts/dialogue/dialogue_box.gd`, `scenes/ui/dialogue_box.tscn` | `FONT_SIZE` 16; label sizes 16; additive `set_top_anchored` and `is_top_anchored` (T16, T19) | dialogue |
| `data/scenes.json` | Optional `zoom` and `frame` per scene; the house has both (T19) | world |
| Tests of other lanes, edited for the framed house or the retired cue (no behaviour assertion weakened) | `tests/core/test_scene_router.gd`, `tests/world/test_camera_focus.gd`, `tests/encounter/test_encounter_camera.gd`, `tests/encounter/encounter_flow.gd`, `tests/puppy/test_puppy_m2_boot.gd` (the graybox cue is off for real art); new fixtures under `tests/fixtures/scenes/` | core, world, encounter, puppy |

**Untouched on purpose:** `scripts/npc/npc_actor.gd`, `scripts/puppy/dog_controller.gd`, `project.godot`, every `scripts/core/` file other than `ui.gd` and `scene_router.gd`, and the five tests that assert a `ColorRect` `Body` (`tests/core/test_grid_mover.gd`, `tests/core/test_main_boot.gd`, `tests/puppy/test_dog_controller.gd`, `tests/npc/test_npc_actor.gd` x2), which are unchanged and pass. The graybox puppy, NPC and player nodes keep working: `Body`, `FacingIndicator` and the controllers are exactly as the other lanes left them.

**Requests and open items (none blocks the PR):**
- **Puppy spawn:** the puppy appears directly behind the 16×32 player and is hidden by it (puppy lane / owner decides; art changed nothing).
- **Bowl and leash state art:** no hook exists to show the full bowl or the empty hook; the room shows one state (world / dialogue + puppy lanes; art is ready: `prop_draft_bowl_full.png`, `prop_draft_hook_empty.png`).
- **Emote balloons are 1.3× the dog:** options A, B, C in the T16 note; the owner decides, a 12×12 redraw is the recommended follow-up.
- **Both tables draw as plain tan blocks** (Kenney Indoor pieces); a table piece with a visible top is a follow-up.
- **Corgi and Beagle** art is the planned follow-up (Retriever approved at G3); Cooper and the fallback are placeholders.
- **Credits panel:** `assets/credits/credits_panel.tscn` is ready for opening-flow's menu (surface in the T17 note).
- **PD-1:** accepted by the owner (2026-12-07); the 2× indoor trial stays on behind `house.zoom`; the toast overlaps a top-anchored dialogue, and encounter dialogue through `UI.say` stays at the bottom.
- **Export check:** **pending exports-e1**, not passed (OQ-D3, OQ-D5, OQ-D6).


## For opening-flow (2026-12-07): placement requirement, Credits panel, leash

Relayed from art-pass-1 PR 2. Nothing here changes a file outside art; these are requirements and a ready surface for opening-flow's tasks.

1. **Where the puppy first appears (requirement).** A 16×32 person's picture covers the cell directly above their feet, so a puppy placed on the cell north of the player at the first spawn is hidden behind the player, and so is its leash line (seen in the first captured frames, `Request to the puppy lane` above; OQ-D22). When opening-flow spawns or places the puppy at the start of the first outing, the puppy's first cell must **not** be `player_cell + Vector2i.UP` (nor any cell the player's picture covers: the player's cell and the cell above it). A cell to the east or west, or one below the player, shows it. The puppy lane's `place_near_leader` currently picks north first; that rule is the puppy lane's, so opening-flow either chooses the cell itself or asks the puppy lane to prefer a side cell. Art does not move the puppy.
2. **The Credits panel** is ready: `assets/credits/credits_panel.tscn`, `open()`, `close()`, signal `closed`, input lock reason `"credits"`, Esc closes (the T17 note has the whole surface). opening-flow adds the menu entry that calls `open()`.
3. **The leash:** opening-flow calls `Leash.attach()` after collection (puppy-m2's helper). The outdoor line is drawn by the puppy lane's `LeashLine` and art leaves it on (`leash_line_enabled` is never touched).
4. **The kneel pose** stays conditional on opening-flow's request (owner decision); no art exists for it.

## What is verified and what is not (2026-12-07)

- **Verified:** the full suite from a fresh clone, the boot smoke, and the in-game captures at the 16:9 base view (480×270 base, 2× indoors, 1× outdoors).
- **Not verified:** **real 16:10 coverage.** No 16:10 frame was captured, because the window kept its 16:9 shape in the capture environment (`visible 480×270` with `--no-window-fit` and a 1440×900 window). The camera rect and limits math and the dialogue anchor rule are tested for taller views, nothing more. PD-1 itself was accepted by the owner on 2026-12-07 after an in-game playtest; 16:10 (not tried by the owner) and fullscreen remain unverified.


## QA round 1 (2026-12-07): both reviewers said NO_SHIP, what was fixed

Reviewers: the Sonnet verifier and Codex (gpt-6-sol), in parallel on the whole diff. Both returned NO_SHIP. Fixed in round 1 (the fixes touch `scripts/core/`, so both reviewers re-run on the whole diff):

- **Toast wider than the screen (verifier):** the encounter's observe toast is up to about 820 px in Monogram 16 and was clipped at both edges. `UI.toast` now wraps at `TOAST_MAX_WIDTH` (440 px) and a later short toast goes back to one line; shared `_fit_label` helper; test `test_a_long_toast_wraps_inside_the_view_and_a_short_one_stays_on_one_line`.
- **A rejected backdrop half-applied a frame (Codex):** an empty or missing backdrop path is now rejected at registry load (a frame needs a non-empty, existing backdrop), and `_apply_framing` applies a frame whole or not at all (no margin if the backdrop cannot be drawn). Two more bad-value fixtures and tests.
- **Weakened cross-lane assertion (both):** `tests/puppy/test_puppy_m2_boot.gd` again asserts the value, `pose_cue_enabled == false` for the Retriever boot puppy (Main gives the boot puppy the first fur, a Retriever); the default (on) stays pinned in `test_dog_poses.gd`.
- **Overclaimed 16:10 (both):** `progress.md` no longer says 16:10 was captured; real 16:10 coverage is stated as unverified everywhere.
- **Cooper's PoseCue (verifier):** the encounter's spawner adds Cooper to the tree and configures him afterwards, so art briefly switched his cue off; `DogVisual` now gives it back once he is an NPC dog. Test with the real add-then-configure order.
- **UI robustness:** an open top-anchored dialogue returns to the bottom when a scene change turns the switch off; the `scene_changed` connection is made on tree entry (survives a remove and re-add). The UI reads the autoload `SceneRouter`'s registry on purpose (the game's router); tests set `top_anchor_enabled` directly.
- **Documentation:** `credits.txt` names the sofa and the house frame; the handoff and `DEV_STATUS` keep the 120 s alarm (suite by directory); comments in `scene_router.gd` and `tile_variants.gd` corrected; the toast statements in this file corrected.
- **Not changed, reported:** `docs/workflow/lanes.md` §10 and `docs/technical-design.md` are the integrator's files, so the paste-ready request stays in this file; the toast still overlaps a top-anchored dialogue if both show at once.


## QA round 2 (2026-12-07): verifier SHIP, Codex NO_SHIP on one new blocker, fixed (fix round 2, the last)

Round 2 re-reviewed the whole diff (the round-1 fixes touch `scripts/core/`). The verifier said **SHIP, no blockers**, and confirmed all four round-1 blockers fixed and tested. Codex confirmed the same four fixed and said **NO_SHIP** on one new point: overlapping `play_dialogue` calls could leave the shared dialogue box stuck at the top (the first call to end cleared the "anchored" flag without restoring the box). The verifier had judged the same overlap theoretical, because the UI queues dialogue; it is a real way to leave presentation state stuck, so it was fixed:

- `scripts/core/ui.gd`: the single `_anchored_top` flag is replaced by a hold count plus a generation. A dialogue that asks for the top takes a hold; the box returns to the bottom only when the last hold of the current generation is released; a scene change that turns the switch off, or the UI leaving the tree, resets the box and makes every outstanding hold stale, so a late release does nothing. A dialogue that does not ask for the top neither moves nor frees the box.
- Tests (`tests/art/test_indoor_framing.gd`): five overlap orders (bottom then top, top then bottom, two top, two bottom, top-bottom-top), leaving the tree while open at the top, and a stale hold from before a scene change not pulling down a newer top dialogue.
- Non-blocking items taken: a test renamed to say what it checks (`test_camera_without_a_helper_applies_only_the_scenes_own_zoom`), the frame margin wording (pixels, not tiles) and the CREDITS.md scope sentence corrected.
- Noted, not changed: the verifier's remaining suggestions (a runtime backdrop-load-failure test, an absolute camera-centre value in `test_scene_router.gd`, pinning zoom 1 in the encounter camera helper when outdoors) are extra strength, not lost checks; the `tests/encounter/test_controller_actions.gd` contact test failed once only while another Godot process ran at the same time, and passed alone three times and in a clean directory run.


## Owner playtest 2 follow-up (2026-12-07, after PR #12 was opened and reviewed)

Owner-authorized fix round on `feat/art-pass-1b`, PR #12 stays unmerged. The owner reported: (1) in the house the interactive furniture could not be told apart and E seemed to do nothing, with no way to find the leash; (2) outside, after Emma's "path where the dogs did not interact" and her goodbye, she seemed to repeat her first greeting 2 to 3 s later, and E did not open or progress a conversation. Method: reproduce first, with real key events (`InputEventKey`, W/A/S/D, E, 1 to 5), Emma's routine running, no debug resets and no placing for the part under test; the probes are scratch scripts outside the repo.

### What reproduced (real keyboard, the real game)

- **The four home props all work with E** when the player faces the adjacent cell: bowl (10,1) from (10,2), bed (1,8) from (1,7), toy basket (2,8) from (2,7), leash hook (7,9) from (7,8). Each fired `Events.interaction_requested` once and opened its dialogue (bowl and bed and basket with choices, the leash hook with a single line that sets `day1.has_leash`). So nothing in the home was broken; nothing told the player what is usable or where to stand. The props are small and unlabelled (the hook is a red ring at the bottom wall by the door, at the very edge of the 2× view).
- **Emma, decline path:** E, the choice menu (key 3), her replies and closing line: the encounter completes (`completed` recorded, her control released, no lock left), the cooldown starts at 8 s. Standing beside her and pressing E afterwards opens the plain placeholder line **"Oh, hi there! Lovely day for a walk."** every time (`npc.emma` has no data of its own; "Emma's repeat meeting" is dialogue content nobody has written yet, mvp-plan §6, npc-m3). That is the only conversation she has after the meeting.
- **Emma, watch then walk away:** the encounter ends with her bubble "Bye for now! Come say hi again." (the `walked_away` resolve, the player is more than `leave_radius` 9 away). Her routine then resumes.
- **The reproduced repeat:** in both paths, once the 8 s cooldown has run out and the player has been outside her notice radius (2), coming back to within 2 cells makes her routine show the proximity bubble **"Aww, is that your puppy? He's adorable!"** again. That text is the encounter's own opening line, and the bubble comes from her routine alone (`NpcActor` `{"bubble"}` action; the only other bubble in the code is the walked-away goodbye), which did not know the encounter was completed. A randomized key-driven session at 4× time (152 cycles of walking, approaching and E presses, scratch script) logged every bubble: all came 8 s or more after her last conversation, none inside the cooldown. **I did not reproduce the owner's "2 to 3 seconds"**; the notice only repeats after the cooldown (8 s or more after the last conversation).
- **Why E can do nothing while the bubble shows:** the bubble shows when the player is within a Manhattan distance of 2, but E acts only on the adjacent faced cell. In the log the bubble appeared at distance 2 and at distance 1 (not facing her) repeatedly. Also, Emma walks away after a conversation (her routine resumes), so E on the cell she left does nothing. During the encounter's staging and observing she does not answer E at all (her talk override ignores it; her interactable is not busy), and nothing says so.
- **A modal can hold the keys:** `neighborhood.park_arrival` (world-m2, once, two lines, "Soft grass stretches out ahead...") opens while the player walks through the park gate, locks input with the `dialogue` reason and stays until E closes it. In the log it opened while Emma was still far away, and her notice bubble appeared on top of it. It is designed to wait for a safe time (world-m2) and E closes it normally: **this is a modal that takes input by design, not a stuck-input state, and no state in which E stopped working was reproduced.** It is not shown to be the owner's cause. Reported, not changed (world lane).

### Owner decision (2026-12-07) and what is claimed

The owner **approved suppressing Emma's first-meeting invitation after the encounter is completed, including on scene re-entry**, keeping her stopping and facing behavior and the normal E dialogue; the repeat-meeting wording stays with npc-m3 (OQ-D27). The owner also confirmed `[E] Interact` / `[E] Talk` and the adjacent-facing rules as implemented (OQ-D28 stays for opening-flow's hints). **Precisely what the evidence supports:**
- **Reproduced:** the invitation bubble replayed after a completed meeting, **8 s or more after the last conversation** (after the cooldown, the player having been outside her notice radius). The home props answered E when faced.
- **Not reproduced:** the owner's **"2 to 3 seconds"** timing, and **an actual stuck-input state** (no state where E stopped working was found; the park-arrival modal takes input by design until E closes it).
- **So the fix is claimed only for the reproduced repeat** (the replayed invitation after a completed meeting). It is **not** claimed as an independent fix for the 2-to-3-second report or for any stuck input; those stay unconfirmed until the owner's final in-game check.

**Open-question ids:** opening-flow's plan reserves OQ-D27 to OQ-D39 (exports-e1 starts at OQ-D40), and this lane also wrote OQ-D27 and OQ-D28. **Request to opening-flow (to acknowledge; I could not identify its session among the running ones, so the owner or the integrator may need to relay it):** art takes OQ-D27 and OQ-D28 (already in PR #12's `OPEN_QUESTIONS.md`), opening-flow starts at OQ-D29. Nothing else in the range is used by this lane. If opening-flow has already written an OQ-D27 or OQ-D28 row of its own, whichever branch merges second renumbers its own rows (the same way D-063 became D-069 here).

### What changed (all additive; every item is a listed contract change, D-074)

1. **E cue** (this lane owns the generic cue, per the owner's instruction). New `scripts/core/interact_cue.gd` and `.uid`, a child `InteractCue` of `scenes/actors/player/player.tscn` (the same additive-child precedent as `Visual`). It shows `[E] Interact` (`[E] Talk` for a target whose `follow_owner_cell` is true) above the player and a 1 px outline on the faced cell, **only while E would act**, by asking the new `PlayerController.get_interact_target()` (the lookup `try_interact()` always did, now shared; `try_interact()` is `get_interact_target()` plus the emission, decision unchanged). Hidden while input is locked, mid-step, a dialogue is open, the target is busy, or the target's actor reports `is_controlled()` (Emma while the encounter has her). The label slides sideways to stay inside the visible view (beside a room's side wall it would run off the screen; found in the first capture). The facing-adjacent rule is untouched.
2. **A finished meeting is no longer greeted again with the invitation bubble.** Additive `NpcRoutine.set_notice_bubble(text)` and `NpcActor.set_notice_bubble(text)` / `get_notice_bubble()` (an override that survives `place_on`; the def and `data/npcs/emma.json` are untouched; `""` = she still stops and turns to face the player, with no bubble). `EncounterController` calls `silence_notice(_emma)` in its completion block, and `EncounterDirector.build_for_current_world` calls it when the encounter is already completed on re-entry (the new Emma node from the NPC director). Files touched in other lanes: `scripts/npc/npc_routine.gd`, `scripts/npc/npc_actor.gd`, `scripts/encounter/encounter_controller.gd`, `scripts/encounter/encounter_director.gd` (about 45 lines, each with its header note). I chose silence over new wording because the wording is the design team's (OQ-D27).
3. **Not touched, on purpose:** leash collection, feeding and the door gate (opening-flow). What collecting the leash does today: the `house.leash` dialogue plays "You take the leash down from its hook. Ready for later.", sets `day1.has_leash` and plays the puppy's temperament line. Nothing calls `Leash.attach()` yet, the hook keeps its drawn leash, no door gate exists. All of that is opening-flow's (mvp-plan row "Opening: feeding, leash, door gate"). The park arrival and `npc.emma` data are not changed either.

### Tests (new, 13 tests; whole groups below)

- `tests/core/test_interact_cue.gd` (7): the cue is a child of the player; each of the four props shows it when faced (text, target equals the player's `get_interact_target()`) and hides it when turned away; hidden while locked, mid-step and during the dialogue and back after; a person says Talk and a controlled person shows none (a real `NpcActor`); disabling hides it; the label sits above the head, centred; the label stays inside the view beside the west wall.
- `tests/encounter/test_post_encounter_notice.gd` (6), **Emma's routine active (a real `NpcRoutine`, ticked) in the four behaviour tests and the player moving with REAL STEPS (`PlayerController.try_move`, which honors the input locks; no `place()` for the walks)**: the first approach still gets the invitation bubble (its text is checked); after a decline through the real UI the player walks away, the 8 s cooldown runs out, the player walks back, and she notices (state NOTICING_PLAYER) with no invitation bubble; the same after the player walked away mid-encounter (the `walked_away` resolve, whose own goodbye bubble is a different, wanted bubble and is not counted); **a real scene round trip** (house and back through the router, the real NPC director spawning a new Emma, an encounter director connected to `scene_changed`, the encounter already completed) gives a new, silent Emma and a real walk from the doorstep to her (closing the park-arrival modal with advance, as a player does with E) gets no invitation bubble; the last two tests are unit-style (the override survives `place_on` and leaves the def untouched, on a parked Emma; `silence_notice` ignores null, plain and freed nodes). **Checked to fail without the fix** (QA round 4, after the first version teleported the player and called the director by hand, which Codex rightly flagged as not matching the claim): with `silence_notice` disabled the decline, walked-away and round-trip tests fail, the other three pass. Not covered: a cue hidden by `is_controlled` returning when an encounter ends by a non-completed path; the cue during a real scene transition; the director's completed branch when Emma is not spawned yet (theoretical: Main installs the NPC director first, and the reviewers confirmed it).

### Evidence (captures from the running game with real keys, movie mode so the frames are exact; kept outside the repo in `~/dev/puppy-companion-art-work/review-followup/`)

`house_00_no_cue_facing_rug`, `house_01_bowl_cue`, `house_02_bowl_after_E`, `house_03_bed_cue`, `house_04_basket_cue`, `house_05_leash_cue`, `house_06_leash_after_E`, `outdoor_1_emma_cue_talk`, `outdoor_2_returned_after_meeting_no_bubble` (the player beside Emma after the finished meeting: `[E] Talk` shows and she shows no bubble). Windowed frame grabs lagged and showed stale frames in this environment, so they were not used.

### For the integrator (paste-ready; lanes.md §11 and technical-design.md are theirs)

"Core: `scripts/core/player_controller.gd` gains `get_interact_target() -> Node` (pure; `try_interact()` uses it). New `scripts/core/interact_cue.gd` (`InteractCue`, child of the player scene: `enabled`, `get_target()`, `is_showing()`, `get_text()`, `refresh()`, static `text_for(target)`). Cross-lane additive: `NpcRoutine.set_notice_bubble(text)`, `NpcActor.set_notice_bubble(text)` and `get_notice_bubble()`, `EncounterController.silence_notice(npc)` (static). Decision D-074, open questions OQ-D27, OQ-D28."


## PR 2 merged (2026-12-07, PR #12, merge commit `370aadd`)

Merged by the lane chat on the owner's explicit instruction ("merge and do post merge routine"). QA: the verifier and Codex SHIP in rounds 1 to 3 and in the follow-up round (`docs/features/art-pass-1/qa.md`). Merged `main` was re-checked after the import step: 1919 passed, 0 failed in eight bounded directory groups under the 120 s alarm (art 164, core 177, dialogue 107, encounter 420 at 96 s, integration 2, npc 400, puppy 487, world 162), boot smoke 0 `ERROR` lines. D-061, D-062, D-069, D-073 and D-074 are now `active`; the earlier "both `planned (art-pass-1b)`" wording above is superseded. R1 is resolved on `main`. PD-1 was accepted by the owner (2× indoor framing, on behind `house.zoom`).

**Still open after the merge** (none blocks anything; kept as recorded):
- Real 16:10 and fullscreen coverage of the PD-1 framing, unverified (OQ-D26); the export check, pending exports-e1 (OQ-D3, OQ-D5, OQ-D6).
- Puppy hidden behind the player at the first spawn: the placement requirement is relayed to opening-flow (OQ-D22). Plain tan tables (OQ-D23, finish before the final release). Oversized emote balloons, a 12×12 redraw (OQ-D24). Corgi, Beagle, Cooper and the fallback still placeholders (OQ-D25).
- Emma's repeat-meeting wording (OQ-D27, npc-m3) and the E cue's reach and opening-flow hints (OQ-D28). opening-flow already starts its own questions at OQ-D29, so there is no id collision.
- Bowl and leash state art needs a world hook; the toast can overlap a top-anchored dialogue; `docs/workflow/lanes.md` §10 and §11 and `technical-design.md` need the integrator's updates (the paste-ready requests are in "PR 2 summary" and "Owner playtest 2 follow-up" above). The reviewers' non-blocking suggestions (an absolute camera-centre value in `test_scene_router.gd`, a cue test across a real scene transition, the cue returning after an encounter ends by a non-completed path) stay as follow-ups.

# art-completion (2026-12-08, `feat/art-completion`)

Lane design and plan: `docs/features/art-completion/`. Evidence (captures, enlargements, probe logs) stays outside the repo in
`~/dev/puppy-companion-art-work/art-completion/` (`cap/`, `review/`, `tools/`).

## T1 (2026-12-08): OQ-D31 measured in the real game

Method: a scratch probe (`tools/peek_probe.gd`, from `docs/workflow/capture_probe.gd`) runs Main in QUICK mode in movie mode (real window, 30 fps),
places the player and the puppy, then walks with real `move_*` input. On every frame it computes the share of the puppy's opaque picture pixels
that no person picture drawn after it covers (the real sprites, regions, positions and draw order). Frames checked with `frame_check.gd` (OK) and
looked at enlarged. Surfaces: honey wood and rug (house, 2×), grass, the park path, the path, sidewalk and road (neighborhood, 1×).

| Candidate | Walk down (5 surfaces): worst frame / frames under half | Up, left, right (7 walks) |
|---|---|---|
| C0, today | **0.00** / 9 per walk (the whole stop after the walk: the puppy catches up to the cell above the player's feet and vanishes) | 1.00 |
| C1, sideways peek 8 px | 0.32–0.38 / 2; at rest 0.59 (a sliver behind the head) | 1.00 |
| C1, 10 px | 0.54 / 0; at rest 0.79 | 1.00 |
| **C1, 12 px (chosen)** | **0.66 / 0; at rest 0.93** (face, ears and body beside the player's head) | 1.00 |
| C3, peek 8 px and draw above | 0.63–0.68 / 0, but the dog is painted over the player's face (wrong depth) | 1.00 |

C2 (draw above only) puts the whole dog on the player's head, the same wrong depth as C3 without the sideways room, so it was not pursued.
While walking the puppy trails two cells behind and is visible in every variant; the problem is the stop. Detection uses the movers' target
cells, so the slide starts with the puppy's last step instead of after it. C4 (a leash-line cue) needs a puppy-lane change (the line starts at
the dog's cell centre) and was not needed.

## T2 (2026-12-08): the peek rule (D-140), visual only

- `assets/actors/dog_visual.gd`: a dog whose cell is behind (above) a taller actor's picture slides its picture `PEEK_PX` = 12 px sideways,
  eased at 96 px/s, away from that actor's centre (east when centred), and back when the overlap ends. Taller = a sibling with a `Visual`
  whose `frame_size.y` is larger; behind = that sibling draws after the dog (a higher `z_index`, or the same `z_index` and lower on screen); overlap ≥ 25% of the dog's frame,
  from the movers' target cells. New public reads: `get_peek_offset()`, `get_covering_actor()`, static `stands_in_front()` and
  `settled_position()`, and the switch `peek_enabled` / `peek_px`. Only the layer sprite moves (it adds to the bed-rest nudge):
  `Visual.position`, `get_rect()` (the bubble anchor), `Body`, the grid, occupancy, facing, the trail, the leash line and every `z_index`
  are untouched. No puppy, encounter or core file changed.
- **Cooper:** `z_index` 1 draws him above every person, so he is never hidden and the rule leaves him alone (design §3): "behind" means drawn
  after the dog (a higher `z_index`, or the same `z_index` and a larger y). **Finding for the owner (OQ-D81):** on the cell above Emma he is
  painted over her face (captured in T2 with a version of the rule that also slid him aside; that version was dropped to keep the design).
  The fix belongs to the NPC lane or the owner (Cooper's `z_index` 1 comes from `scripts/npc/npc_companion.gd`); the art-side switch is one clause of
  `DogVisual.stands_in_front`.
- `assets/actors/emote_icon.gd`: the balloon follows the peek (it read over the person's head otherwise).
- **Contexts captured with the rule on:** the homecoming "curl near you" (stress 90, the puppy lying on the cell above the player): 0.88–0.91
  on every frame; the encounter test scene, staged, talking, choice 3 and after (827 of 830 frames at 1.00; the 3 below were the frames right
  after the probe teleported the puppy); forced: the puppy above the player during the encounter 1.00.
- **What stays:** `get_rect()` (so the `UI.bubble` anchor) does not follow the peek: a bubble on a peeking dog sits 12 px off its picture (no bubble is put on the puppy in play). The leash line still starts at the dog's cell centre, behind the player, while the puppy peeks (the line is the puppy lane's;
  art may restyle or switch it off, not move it). Beside a wall the peeked picture overlaps the wall's edge by up to 12 px while it lasts.
- Tests: `tests/art/test_dog_peek.gd` (9): the peek and what it leaves alone, the ease, the real trail after a walk down, Cooper (left alone; the depth rule), the cases
  that must not peek, the side, the bed nudge, and every fur's idle frame beside every person picture (players, Emma, Mrs. Wilson) at least
  70% uncovered (measured: the lowest is the beagle at 0.74, so the bar is 0.70).

## T3–T5 (2026-12-08): Corgi, Beagle and Cooper (OQ-D25, D-141)

- **Files:** `assets/dogs/{corgi_red,corgi_tricolor,beagle_tricolor,beagle_lemon,npc_cooper}_{walk,idle,happy,sleep,sit,uneasy}.png` (30 sheets, 16×16 frames,
  rows down, left, right, up; walk 6, idle 8, happy 6, sleep 12, sit 6, uneasy 4; the right row is the left row mirrored), wired in
  `assets/dogs/sheets.json` exactly like the Retriever (fur id or the lower-cased NPC name → six sheets). No `breeds.json` field (OQ-D12), no
  new pose, no sprite-size change. The `dog_PLACEHOLDER_corgi_*`, `_beagle_*` and `_npc_cooper_*` files are deleted; only
  `dog_PLACEHOLDER_fallback_*` remains, shown for an unknown fur or an unlisted NPC dog (OQ-D80).
- **Drawn by script** (scratch generators in `~/dev/puppy-companion-art-work/art-completion/tools/`: `dogkit.py`, `build_breed.py`, `corgi.py`,
  `beagle.py`, `cooper.py`) from a shared body plan per breed, so the pairs of furs share one mask and differ in colour only:
  - **Corgi:** upright pointed ears, a long low body, short legs, a fox muzzle with a white blaze, white chest and feet, a stub tail. Red and
    white (orange coat) and tricolor (a black coat with tan accents).
  - **Beagle:** long hanging ears, a small square muzzle, a compact body on medium legs, an upright white-tipped tail. Tricolor (a black
    saddle, tan head and ears) and lemon and white.
  - **Cooper:** an adult, leggier dog, half-folded ears, a longer muzzle, a raised tail; dark brown, a white chest and feet.
- **Checks:** the silhouette comparison of all breeds (`review/silhouettes_all.png`), the previews of every sheet, the surfaces check in the
  running game (`review/gallery_5x5.png`: the four new furs and the Retriever beside the player on honey wood, the rug, grass, sidewalk and
  road at 1×, enlarged for looking) and Cooper in the encounter test scene beside Emma (`review/enc3_f200_2x.png`, `enc4_f200_2x.png`). Every breed reads
  at 16×16 on every surface; the dark Corgi and the black Beagle saddle are the least contrasted on the road and read by their outlines.
- **Tests:** `tests/art/test_breed_sheets.gd` (8): all six poses exist at the contract size and are not empty; the right row mirrors the left; the
  feet line of walk, idle, sit and uneasy; sleep is wider than tall and at most 11 rows; the two furs of a breed share one mask and differ
  in colour; the silhouettes differ (idle and walk by at least 8% of the frame on every row between every pair of breeds and Cooper; sit by
  5% on the side view; a curled sleeper by 3%, because a curled dog is a ball for every breed); the Corgi is long and low; leg rows rank
  Corgi < Beagle ≤ Cooper. `test_dog_visual.gd`, `test_retriever_sheets.gd` and `test_credits_panel.gd` were updated for "only the fallback is a placeholder".
- **Credits:** the five sheets are listed in `CREDITS.md` as original project art (no pack pixels); the Retriever stays Frakassets, modified;
  the fallback stays the Frakassets Shiba recoloured, frames unchanged. `assets/credits/credits.txt` says so in "Changes:" and "Original art".

## T6 (2026-12-08): the tables (OQ-D23, D-142)

- The Kenney Indoor table pieces are plain tan blocks and the honey parquet is the same tan. `assets/props/prop_table_dining.png` (32×32) and
  `prop_table_coffee.png` (16×32) are project-owned pictures with the Kenney table's outline and shadow tones, a lighter lit top with grain,
  a cream runner with teal ends and a fruit bowl (dining), and a book and a mug (coffee, on the rug), in the sofa's teal and cream.
- `ArtTileset.PROPS_CELLS` gained six cells (indices 10–15) and a `cell:X,Y` mode; `table`, `table_tr`, `table_bl`, `table_br`, `coffee_top` and
  `coffee_bottom` now point into the props atlas. Logical ids, `TileVariants._table_piece`, cells, markers and solidity are unchanged
  (`tests/art/test_tables.gd`, `test_props.gd`, `test_tile_variants.gd`). The Kenney Indoor sheet stays for counters, house plants and the
  stand-in couch. Room captures at 2×: `review/room_100_2x.png` and `room_low_2x.png`.

## T7 (2026-12-08): the 12×12 balloons (OQ-D24, D-143)

- `assets/emotes/emote_{question,exclamation,dots3,heart,sleep,music}.png` are redrawn at 12×12 (same names; `emotes.json` ids unchanged): a white
  balloon, a dark outline, a tail pointing down, a glyph in its own colour. `EmoteIcon.BALLOON_POS` is `(-6, -18)`: centred, tail tip 6 px above
  the origin, as before. The `EmoteIcon` interface is unchanged. The Kenney Emotes credit is replaced by a project-art row.
- Captured in the game beside the dog and the player (`review/balloons_in_game_3x.png`; at the 4× of a 1080p screen it is the same pixels):
  the balloon is now about 0.75 of the dog's width instead of 1.3× and no longer reaches a person's head height.
- **Stacked with a bubble:** a bubble placed on the dog (`UI.bubble`, bottom 11 px above the origin) overlaps the balloon, covers its body and
  leaves the tail showing (it did with the 16×16 balloon too). Nothing in play puts a bubble on the puppy (the bubbles are NPC notices), so the
  core `ui.gd` is untouched; if a dog bubble is ever added, the bubble should raise to clear the balloon (a core change for the owner of `ui.gd`).
- Tests: `tests/art/test_emote_balloons.gd` (3): size, rounded body and tail, outline, glyph, distinct pictures, the position;
  `test_dog_visual.gd` pins 12×12.

## Interfaces published by art-completion

| Interface | Where | Contract |
|---|---|---|
| `DogVisual.get_peek_offset() -> int` | `assets/actors/dog_visual.gd` | whole pixels the dog's picture is shifted sideways (0 at rest); the bubble anchor and `get_rect()` are not moved |
| `DogVisual.get_covering_actor() -> Node2D` | same | the sibling actor whose picture covers the dog, else null |
| `DogVisual.peek_enabled`, `peek_px` | same | switch and distance (default on, 12) |
| `DogVisual.stands_in_front(other, actor, other_y, actor_y)`, `settled_position(node)` | same, static | the depth rule (lower on screen or higher `z_index`) and the cell-based position |
| Dog sheets by fur id and `npc_cooper` | `assets/dogs/sheets.json` | six poses each; `fallback` four poses and a warning |
| Balloon size and position | `assets/emotes/*.png`, `EmoteIcon.BALLOON_POS` | 12×12, `(-6, -18)` |
| `ArtTileset.PROPS_CELLS` `cell:X,Y` mode | `assets/tiles/art_tileset.gd` | a 16 px cell of a larger prop; the tables are cells 10–15 |

## art-quality (2026-12-08, `feat/art-quality`, spec 11 lane 3)

Plan: `docs/features/art-quality/design.md` and `progress.md` (Phase A approved with reviewer R9c; Phase B, the
cast-wide rollout, waits for the owner's sample sign-off). Evidence: `docs/features/art-quality/findings.md`.

### T1 (2026-12-08): rendering vs source-art causes

The game is not blurred: owner screenshots and a fresh capture through the normal menus show whole-multiple pixel
runs, and the rendered puppy matches its sheet pixel for pixel. Confirmed faults: the creation preview clipped its
picture (rendering, T2), the walk cycle and idle cadence (animation, T4), and low-contrast edges on some human
presets (source art, T5). All the numbers are in `findings.md`.

### T2 (2026-12-08): the creation preview framing (D-200)

**Listed change in an opening-lane file, for opening's record:** `scripts/menus/preview.gd` now places the stage
in the frame's content area (`MARGIN_X` 8, `MARGIN_Y` 6, `CONTENT` 64×132, matching `MenuStyle.panel_style()`).
The character is centred with its frame on the content bottom edge (1 art pixel higher than before). The dog is
centred across the content area. The swatch fallback uses the same box. Nothing else changed: no API, tint,
preset or fur selection, or fallback behaviour. The creation screens are untouched. Test:
`tests/art/test_preview_framing.gd` checks the opaque extents of every preset, idle frame, layer and fur, plus
the swatch, against the laid-out panel content rect. Capture through the real menus (before vs after, the
character and the Beagle): `docs/features/art-quality/captures/t2/`.

### T4 (2026-12-08): the walk cycle rule and per-frame holds (D-201)

`assets/actors/visual.gd`: one walk cycle spans two steps at any frame count, so a walk frame shows
`2 * step_time / frames` seconds. 4-frame sheets are unchanged (`step_time / 2`). **Every 6-frame dog walk is now
`step_time / 3`** (was `/ 2`, a cycle over three steps): all breeds, both furs each, Cooper and the fallback. An
8-frame walk is `step_time / 4`. `frame_times[pose]` may be an array of per-frame holds, validated with a 0.2 s
fallback and a bounded loop for a large `dt`. The outdoor "glide in the idle pose" bug is fixed: after a scene change
the player controller's `step_finished` handler ran before the Visual's and started the next step inside the signal.
The Visual now stops the walk only when the mover is not moving. Tests: `tests/art/test_visual.gd` (8 new) and
`test_dog_visual.gd` (the dog cadence at 0.30 s is now 0.10 s per frame). `docs/visual-direction.md` §3 updated.

### T5 (2026-12-08): the human sample `male_light` (D-202)

`docs/features/art-quality/tools/humans.py` regenerates all five `player_male_light_*` layers from the CC0 cyanowl
sources in `docs/features/art-quality/source/cyanowl/`. Run it with `python3 -I docs/features/art-quality/tools/humans.py`,
then do the import step. Walk 8 frames (128×128), idle 4 frames (64×128) with per-frame holds in `players.json`
`frame_times` (`PlayerVisual.preset_frame_times`). There is a selective dark outline, a 34→32 fit at the neck and shin,
and side rows that face the way they walk. Found while building it: every other human sheet has the side views
swapped (findings §5; Phase B). The other presets, Emma and Mrs. Wilson are unchanged. Tests:
`tests/art/test_sprite_standard.gd`, and `test_player_visual.gd` (sizes from each sheet; the composite reference in
`tests/fixtures/art/`). Views: `docs/features/art-quality/sample/`.

Doc images are not game assets: `docs/features/art-quality/{captures,sample,source}/` each hold an empty `.gdignore`
(as `docs/features/day-flow/captures/` does), so Godot never imports them and no `.import` files are generated or
committed there. The "commit every `.import`" rule covers the files the game loads. The exports already exclude `docs/*`.

### T6 (2026-12-09): the Beagle sample walk and idle (D-203)

`docs/features/art-quality/tools/dogs.py` regenerates `beagle_{tricolor,lemon}_{walk,idle}.png` from the art-completion
Beagle body plan and palette (one letter map, so both furs share one mask). Run it with
`python3 -I docs/features/art-quality/tools/dogs.py` (add `--view <dir>` for 8x views), then do the import step. Walk: four legs in
the side view in diagonal pairs, three frames per step, a 1 px bob with the ear lagging on the two pass frames, alternating paws
in the front and back views, a readable back view (both ears, saddle, white-tipped tail held up). Idle: breath, tail beat,
blink. Same frame counts, size, rows and feet line. The other Beagle poses and every other dog are unchanged until Phase B.
Tests: `tests/art/test_sprite_standard.gd` (Beagle section); `test_breed_sheets.gd` unchanged and passing. Views:
`docs/features/art-quality/sample/dog_beagle_*`.

### T7 (2026-12-09): sample captures, the standard, the owner preview (SAMPLE_READY)

The standard: `docs/features/art-quality/standard.md` (proposed, not approved). The preview: `docs/features/art-quality/sample-preview.html`
(open it from the repo; `tools/check_page.py` checks its files). Evidence: `captures/after/`, `captures/after-corgi/`, `captures/ba/`,
`captures/motion/` from `tools/sample_evidence.py`. The capture probe takes `--aq-rights=N` (breed) and logs Cooper. Two `visual.gd`
timing fixes came out of the measurements (D-201): the walk cycle is phase-locked to every step start, and a walk that resumes within
0.4 s counts on to the other foot (Cooper). Open: OQ-D130 (owner taste sign-off), OQ-D131 (window and fullscreen coverage).

### For home-actions (art-quality proposal, 2026-12-08)

**Status: proposal, awaiting L4's agreement. The final sheet format is published after it** (R8 condition 5, R9c 6).
This is the finite set of poses and prop states the art lane (L3, art-quality) offers home-actions (L4), so the home
dialogue can show what it describes (spec 11 §"home and social actions visibly match their dialogue"). **L3 draws
every frame and prop picture below. L4 decides when each one shows. L4 never edits `assets/`.** Anything not in
this list goes through a new request in this file.

Rules that hold for every item:
- **Frames and rows.** Same frame sizes (16×32 humans, 16×16 dogs). Same rows: down, left, right, up. Frames read
  left to right. No enlargement.
- **Anchors.** The **foot** line is the actor's origin plus 8 px (the frame's bottom edge for both sizes). It is
  unchanged by every pose. Points that move per frame are published in the sheet data next to the sheets
  (`"anchors": {"<name>": [[x, y] per frame] per row}`, in frame pixels):
  - the **hand** (player) and the **collar** (puppy), for the leash end;
  - the **bowl** (the bowl prop's rim centre, where the puppy's nose goes).
  L4 or the puppy lane reads them; the art lane never moves an actor.
- **Behaviour per pose:** *once* (plays its frames, then holds the last frame until released), *loop* (repeats
  until released) or *hold* (one frame). Timing is the art lane's frame timing (`frame_times`, per-frame holds
  after T4).
- **Choreography is L4's.** L3 never changes `step_time`, mover speed, the grid, facing or input. L4 owns the
  speed of a choreographed move (for example a faster step for `run`), restoring it, and cancelling. The
  gameplay-owned state stays gameplay-owned: `DogController.get_pose()`, the brain, PoseCue and the leash line.
- **Request and release (proposed, minimal; built by L3 once L4 agrees):**
  - `Visual.request_pose(owner: String, pose: String) -> bool` and `release_pose(owner: String)`. The newest
    request wins over the dog's pose table. A step in progress still shows walk, unless the pose is a walk
    variant (`run`).
  - `request_pose` returns false and changes nothing when any layer lacks that pose, so L4 can fall back to idle.
  - `has_pose(pose) -> bool` asks first.
  - `pose_finished(pose)` is emitted when a *once* pose reaches its last frame.
  - Today's `set_pose` / `clear_pose` keep working unchanged. The dog's table reasserts itself each sync, which
    is why an owner-keyed request is needed.
- **No partial enable.** A player pose is enabled for a preset only when all five of that preset's layers (body,
  bottom, shoes, top, hair) have the sheet. Until every preset has it, `has_pose` is false for the missing
  presets and L4 shows idle. A puppy pose is enabled per fur on the same rule (all six furs before it ships).

**Player poses** (L3 draws, L4 shows; four rows each, every preset, all five layers):

| Pose (sheet name) | Frames | Timing | Behaviour | Shown when (L4's choice; examples) | Exists today |
|---|---|---|---|---|---|
| `kneel` | 2: going down, down with a hand out | 0.12 s, 0.4 s | once, holds frame 2 | the first meeting (crouch to the puppy), setting the bowl down | no |
| `reach` | 2: arm out, hand closed | 0.12 s, 0.3 s | once, holds frame 2; `hand` anchor | take the leash from the hook, clip it to the collar | no |
| `throw` | 2: wind-up, underarm release | 0.15 s, 0.25 s | once | rolling the ball | no |
| `carry` | the walk's 8 frames with the arm held at the waist | the walk timing | a walk variant | carrying the bowl or the leash (optional: only if L4 shows carrying) | no |

**Puppy poses** (L3 draws, L4 shows; four rows each, every breed and fur, plus Cooper only if L4 asks):

| Pose (sheet name) | Frames | Timing | Behaviour | Shown when (examples) | Exists today |
|---|---|---|---|---|---|
| `eat` | 4: head down, a chewing nod | 0.15 s each | loop; nose on the `bowl` anchor | breakfast | no |
| `play` | 2: a play bow, a bounce | 0.2 s each | loop | toy play, the first meeting | no |
| `run` | 6: the walk drawn with a longer stride | the walk cycle rule (two steps per cycle) at L4's faster step | a walk variant | chasing the ball | no |
| `sniff` | 2: nose down, a nose twitch | 0.25 s each | loop | hesitation and approach (spec 05 §5, optional) | no |
| `spin` | no new sheet | — | L4 turns the facing through the four rows while `happy` plays | spinning at the leash | yes (`happy` and the rows) |
| `sit`, `sleep`, `happy`, `uneasy` | existing | existing | existing | rest, lie down, excitement, unease | yes (all six furs and Cooper) |

**Props** (L3 draws, L4 or world shows them; each delivered as a props-atlas piece AND a standalone PNG, so either a
tile swap or a small sprite node works; the delivery seam is L4's or world's):

| Prop (file stem) | States | Size | Exists today |
|---|---|---|---|
| `prop_bowl` | `full`, `half` (optional), `empty` | 16×16 cell; `bowl` anchor | drafts `prop_draft_bowl_full.png`, `prop_draft_bowl_empty.png` |
| `prop_leash_hook` | `with_leash`, `empty` | 16×16 cell | drafts `prop_draft_leash_hook.png`, `prop_draft_hook_empty.png` |
| `prop_ball` | one state (an actor-level picture that rolls) | 8×8 | draft `prop_draft_ball.png` (redrawn to the standard) |
| bed | unchanged (a tile) | — | yes |

When L4 agrees (or amends this), L3 publishes the final sheet names, the `sheets.json` / `players.json` keys and
the anchor format here, then draws the set to the standard in `docs/features/art-quality/standard.md` (Phase B or a
follow-up task).
