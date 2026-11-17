# art-pass-1: real art, font, credits, indoor framing trial

Plan alignment: mvp-plan @ d2f5aac · serves AC-11, AC-12, AC-13 · beats 1–5 (the art for every beat) · pending: PD-1 (final acceptance of the 2× indoor framing)

**Status: approved by the owner 2026-11-16 with the answers in §9, which are applied below.** Revision 2 (this file) adds the
Q1 probe result (§2.1, §4), the `Visual` design (§5.2, §5.3), the resolver constraints (§5.1) and the PR split (§9).

Lane: art. Slug `art-pass-1`, branch `feat/art-pass-1`, worktree `../puppy-companion-rpg-art-pass-1`.
Read: CLAUDE.md, mvp-plan (all), specs 05, 06, 07, lanes.md (§3, §4, §6, §10, §11), visual-direction.md,
OQ-D6/D7/D8/D11/D12, D-022, D-043, and the package handoff, manifest, CREDITS, MODIFICATIONS, APPROVALS, both
proposals (package v1.1). Not read in full: GAME_DESIGN.md and technical-design.md (no art-relevant change expected).

## 1. Goal

Replace the graybox with the approved art kit and prove it works from a fresh clone: tiles, people, one Retriever,
Monogram 16, emotes and key prompts, the draft props and a sofa, a Credits panel, and a trial of 2× indoor framing.
Done means AC-12 (readable text, free and credited art) and AC-13 (suite and boot smoke pass from a fresh clone) hold,
and the PD-1 trial is ready for the owner's in-game check.

**In scope:** spec 05 §5 for the first outing, with the required dog poses (walk, idle, sit, lie down, excited, uneasy).
**Out of scope:** Corgi and Beagle until the owner reviews the Retriever (D1). Optional dog animations, long female
hair, grey-bun hair, bench/watering/phone poses, Daniel/Maya/Alex sheets, the camera-shake investigation (07 §2), main
and pause menus (opening-flow), audio, export presets.

## 2. What I verified before designing (2026-11-16)

1. **OQ-D6 is still blocked, and the cause is narrower than "import hangs".** In a fresh clone of this branch
   (scratch dir, no `.godot/`, with a human sheet and the Monogram TTF added), three headless variants each ran the
   full 60 s alarm and exited 142: `--headless --import`, the same with `< /dev/null`, and `--headless --editor --quit`.
   The `--verbose` run stalls at `Regenerating editor help cache`, after "Generating new theme" and before any texture
   import, using almost no CPU (0.23 s user over 60 s), so it is blocked, not slow. `.godot/imported/` stayed empty.
   No Godot processes were left behind.
   **Q1 result (approved bounded run, 2026-11-16 19:45):** one `--headless --verbose --path . --import < /dev/null`
   in a second fresh scratch clone, **outside the tool sandbox**, 120 s alarm: exit 142 after 120 s, the log ends at
   the same line as the sandboxed runs (`Class 'AnchorPresetPicker' is not exposed, skipping.`, 20 lines), and
   `.godot/imported/` is empty. **The tool sandbox is not the cause**, so the stall is deterministic on this machine
   (and a first-run state is still possible: the editor has never run here, no `.godot/` in the main checkout, empty
   editor-settings folder). No process of mine survived; the only Godot process afterwards was another lane's test run.
   Not measured in that run: CPU time (the sandboxed run showed almost none). A web search found no matching report; the
   closest is an unresolved forum thread about an M3 MacBook hanging on the splash screen after the same log line.
   **Per your instruction I stop here.** The next concrete diagnostic is in §4 and needs your OK.
2. **Five tests assume `Body` is a `ColorRect`:** `tests/core/test_grid_mover.gd:363`,
   `tests/core/test_main_boot.gd:439` (asserts the puppy's Body color equals the fur color),
   `tests/puppy/test_dog_controller.gd:154`, `tests/npc/test_npc_actor.gd:227-229`. In code, `dog_controller.gd`
   (`get_body()`, fur color, hop, `_body_rest`) and `npc_actor.gd` (`get_body()`, NPC color) cast it to `ColorRect`
   and use `color`. Turning `Body` into a sprite is therefore a cross-lane contract change, not a drop-in swap
   (lanes.md §3 art row says "drop-in only").
3. **The encounter lane already rewrote part of `scripts/npc/npc_actor.gd`** (129 changed lines on
   `feat/encounter-emma-cooper`, plus a temporary Cooper spawner) and claimed decision ids D-044..D-054. npc-m2 has
   touched `npc_db.gd`, not the actor yet. My decision ids start at **D-055**; whichever branch merges second renumbers.
4. **The maps are single-tile-per-cell.** `data/maps/*.json` name 29 tile ids with one visual each
   (`placeholder_tileset.gd`, `WorldMap`, `AsciiMap` and `tests/world/test_ascii_map.gd` use it). The package's tile
   proposal needs multi-tile pieces: the 3×3 rug and pond, house roofs 3 rows tall, fence ends, window upper halves
   in the frame row. One id cannot carry those.
5. `UI.FONT_SIZE = 10`, `BUBBLE_BOTTOM = -27`, and the dialogue box fonts (10 px) are in core `ui.gd` and the
   dialogue lane's `dialogue_box.tscn`. `FollowCamera` supports integer zoom and `refresh()`. `CameraFocus` saves and
   restores zoom, so a per-scene zoom set before a focus should survive release (to be tested, not assumed).
6. Package counts match the handoff (manifest: 113 rows). I did not re-run `verify_package.py`; the package is
   treated as given.

## 3. Build order

_Outline only. `progress.md` has the final task list, numbering and acceptance criteria and wins where they differ
(it splits PR 1 and PR 2 and adds the interface-record task)._

Each task is one commit, suite green before it, boot smoke when scenes or boot change. `G` marks a gate where I stop.

| # | Task | Gate |
|---|---|---|
| T1 | **Import proof (OQ-D6).** See §4. | **G1:** if no reliable import step exists, stop and ask. Nothing else starts. |
| T2 | **Asset intake.** Copy only what is used: Kenney tile sheets, 6 human sheets (4 presets, Emma, Mrs. Wilson; walk and idle), nine discovery animals, Monogram, emotes, key prompts, cursor, the draft props. Add each with its `.import` and a `CREDITS.md` row. Test: every file under `assets/` is in `CREDITS.md` and the reverse. | |
| T3 | **World tiles** (§5.1). Textured tile set with the same ids, tests/world green, movie-mode capture of both maps. | |
| T4 | **People** (§5.2). Player and NPC visuals, clothing tint, animation from `step_started` / `step_finished` / `facing_changed`. | **G2:** contract decision Q2 settled first. NPC part waits for the encounter lane to merge (§7). |
| T5 | **One Retriever + Cooper placeholder** (§5.3), sit and uneasy poses drawn, excited/lie down mapped. Capture at 1× and 3× beside Cooper, indoors and on the street, plus the three-breed silhouette sheet showing the Retriever and the two Shiba placeholders. | **G3: owner review of the Retriever.** Nothing for Corgi or Beagle before it. |
| T6 | **UI** (§5.4): Monogram 16 trial, emotes, key prompt, cursor, the Credits panel and attribution text. | |
| T7 | **Home props and sofa** (§5.5), reviewed as one room. | |
| T8 | **2× indoor framing trial** (§5.6) behind a switch. | |
| T9 | Docs: visual-direction art sections, DECISIONS, OPEN_QUESTIONS, DEV_STATUS, `docs/lanes/art.md`. Fresh-clone check and a movie-mode pass of the whole outing's visuals. | |

T6–T8 do not depend on T5's outcome, so the order can change if G3 waits on you. T3 and T4 gate the visual checks, so
they stay ahead of T5.

## 4. T1: image-import proof

1. **Investigate first, in the scratch clone, repo untouched. The unsandboxed run is done and still hangs** (§2.1), so
   it is not repeated. Next diagnostics, each a different experiment, run only with your OK, one at a time:
   (a) **Stack sample of the stalled process:** start `--import` in the scratch clone, run macOS `sample <pid> 10` on it,
   kill it, and read where the main thread waits (a lock, a semaphore, the doc generator). Narrows the cause directly.
   (b) **Owner-run editor session:** you open the scratch clone in the normal editor window once and tell me whether it
   gets past the help cache and imports. If it does, the cause is headless-specific and the documented step is
   "one editor open per clone" (manual; see Q3 and §4.4).
   (c) Only if (a) points at it: a headless run on an empty project, to see whether the stall depends on this project.
   If none yields a reliable step, **stop and ask**. No fallback loader, and no other art integration starts first.
2. **Proof scene:** `assets/proof/import_proof.tscn` (art-owned `assets/`) referencing as resources one tile sheet
   (`roguelikeSheet_transparent.png`, 968×526), one human sheet (`player_male_light_walk.png`, 64×128) and
   `monogram-extended.ttf`, drawn by a `Sprite2D` region, an `AtlasTexture` and a `Label` at size 16.
   **Test:** `tests/art/test_import_proof.gd` instantiates the scene (not `Image.load_from_file`) and asserts: non-empty
   `Texture2D`s of the expected sizes; nearest filter, mipmaps off, lossless; the font has `?`, `!`, the ellipsis and
   the em dash, with antialiasing, hinting and subpixel positioning off. If the import step has not run, the test must
   fail with one clear message (a pre-check on `ResourceLoader.exists` and the imported file), not a script error or a hang.
3. **Fresh-clone run:** new directory, no `.godot/`, run the documented step, then the suite (new test included) and the
   boot smoke (exit 0, zero `ERROR` lines). The exact commands, timings and output go into the decision.
4. **Record:** a DECISIONS row and an OQ-D6 update (resolved or narrowed). It states the measured time of the step, whether
   it can be scripted, the CI and export implications and who has to run it, because after T3/T4 every lane's fresh
   worktree will need it. **If the step needs manual intervention for every clone or worktree, I bring that result to you
   before any actor scene references a texture** (Q3), and nothing in T2–T9 proceeds until you decide.
5. **Docs that tell other lanes (before PR 1 merges):** `CLAUDE.md`, `README.md` and `docs/workflow/` are integrator-owned.
   I write the exact line and the full procedure in `docs/lanes/art.md` and in the PR 1 description, and ask you to
   hand the request to the planning chat (the normal coordination route) so the integrator adds it to `CLAUDE.md` /
   `README.md` and `lanes.md`. I do not edit those files. PR 1 does not merge until you confirm the request has gone out.

## 5. Design by area

### 5.1 Tiles (T3)
- Art-owned replacement for `scripts/world/placeholder_tileset.gd`: a `TileSet` built from the imported sheets with the
  same tile ids and the same `solid` custom data layer, so `WorldMap`, `AsciiMap` and `WorldGrid` are untouched.
  The Kenney sheet has a 1 px gap between tiles (the proposal says pitch 17), so the atlas source needs
  `separation = (1, 1)`. Not yet checked in Godot: T1 verifies it.
- Variants (rug and pond edges, roofs, fence ends) need more than one visual per id. **Approved (Q4):** an art-owned
  variant resolver that picks the visual from a cell's neighbours, called from one minimal line in `world_map.gd` (a lanes §4
  seam: additive, listed, with tests). Constraints it must keep, each with a test:
  - **Logical ids, solidity, markers, grid coordinates and interaction positions do not change.** The resolver only chooses
    which atlas tile draws a cell. Every variant of a logical id carries the same `solid` custom data as that id, and
    `WorldGrid.from_tile_layer` produces the identical solid-cell set before and after on both maps.
  - **Decorative parts agree with the grid.** Roofs, the sofa and other tall pieces that draw above their cell are placed
    so that what is drawn as blocked is blocked and what is drawn as open is walkable. Where a tall piece overhangs a
    walkable cell (a roof over the tile above a wall, as 16×32 humans do), it draws on a layer above actors or y-sorted,
    never as a solid cell. A test walks both maps' solid sets against the resolved art cell by cell and reports any
    mismatch; a capture of both maps is reviewed by eye.
  - `AsciiMap`, `WorldGrid`, the map JSON and the `solid` layer stay unchanged.
- Colour grades in the proposal (sage grass, lightened road, roof hue shifts) are build-time. **Bake them into
  imported sheets** under `assets/tiles/` (adapted sheets documented in `CREDITS.md` as modified CC0 art) rather than
  tint in the engine: simpler, pixel-exact, no shader. Revisit only if a grade needs per-cell variation.
- `tools/make_placeholder_tiles.gd` and `assets/tiles/placeholder_tiles.png` are world's. They stay while the
  placeholder table stays as the fallback id list; a test keeps the new tile set and the id table in step.

### 5.2 People (T4)
- **The `Visual` node (Q2 = a, approved).** Each actor scene (`player.tscn`, `npc.tscn`, `dog.tscn`) keeps its hidden
  `ColorRect` `Body` and `FacingIndicator` exactly as they are (hidden by `visible = false`, so `Body.color`, `position`,
  `size`, the `as ColorRect` casts and the five existing tests are unchanged) and gains one art-owned sibling, `Visual`,
  with an art-owned script. `Visual` only **reads** existing public state, so no puppy, npc or core code needs a new call:
  - **Facing and animation:** connects to the sibling `GridMover`'s `facing_changed`, `step_started`, `step_finished`.
  - **Hop:** follows the hidden `Body`'s `position` each frame (the dog's hop already moves `Body`), so the sprite hops
    without any change to `dog_controller.gd`, and no hop touches grid occupancy.
  - **Appearance:** a `Visual.set_appearance(...)` entry point plus a per-actor default read from existing data (the
    puppy's `fur_id` from `GameState.puppy`, an NPC's id from its def). Where a producer must call it, that call is a
    listed additive hook, recorded before it is written (§6).
  - **Checks of `Visual` itself** (in `tests/art/`, not only the hidden rectangle): the displayed frame row equals the facing
    (down, left, right, up) after `facing_changed`; the frame column advances while a step is in progress and returns to
    the idle pose after `step_finished`; the sprite's offset equals `Body`'s offset during a hop and is back at rest after;
    the sheet chosen for a given fur or NPC id is the expected one; tint applies to the intended layers only.
- Six sheets (walk 64×128, idle 32×128, rows down, left, right, up). Right row is the mirrored left row, as delivered.
- **Clothing (Q5, approved):** layered tinted sprites, no shader: body+hair sheet, then `top`, `bottom` and `shoes` layer
  sheets, each tinted by its own colour (`top_color`, `bottom_color` from the profile), all sharing one frame index. Only the
  clothing layers are tinted; body, skin, hair and shoes-if-fixed never are, and a test checks each layer's `modulate`.
  Layer PNGs are imported for the four player presets (T2). Emma and Mrs. Wilson use their baked sheets.
- **Animation speed follows the mover.** Frame timing is derived from the mover's actual `step_time` at `step_started`
  (two walk frames per step), never a constant 0.15 s. Emma's per-NPC step time from npc-m2 must therefore slow her walk
  cycle with her movement; a test sets `step_time` to 0.15 and 0.30 and checks the walk-frame cadence halves.
- `data/player/presets.json` `skin_color` becomes unused (the sheet's skin is chosen). Documented, not changed (opening's file).

### 5.3 Dogs (T5)
- Sheets are looked up by fur id from an art-owned `assets/dogs/sheets.json`, so `data/puppy/breeds.json` keeps its
  shape (no OQ-D12 change).
- The delivered Retriever sheets are recoloured Shibas (walk 6, idle 8, happy 6, sleep 12). The Retriever must read as a
  Retriever, so I redraw its ears, tail and body on the Shiba frames (floppy ears, sweeping tail, softer body), keep
  frame counts and anchors, and **update the modification line in `CREDITS.md`, MODIFICATIONS and the panel** to say
  exactly what was redrawn. Required poses: walk, idle, sit, uneasy are drawn or adapted; excited uses the happy
  frames, lie down the sleep frames.
- **Honest caveat:** this is pixel editing by me through scripts, judged only by looking at the output. I expect the
  first Retriever to need iterations. The edit scripts live outside the repo with the sourcing files (lane rule); only
  the resulting PNGs and the credit text are committed.
- Visibility is judged at actual size (3×, fullscreen) on wood, rug, grass, paving and road; contrast numbers are
  supporting evidence only. Cooper stays the recoloured Shiba at 16×16 (D2) and is reviewed beside the Retriever.
- **Dog `Visual`:** as §5.2, with the dog's pose chosen from public state: the sibling `GridMover` signals (walk vs idle),
  the controller's `behavior_changed` signal and `get_state()` / `brain.get_emote_kind()` (reactions). The pose table (state or
  reaction → sheet: idle, walk, sit, lie down = sleep frames, excited = happy frames, uneasy) is recorded in
  `docs/lanes/art.md`. Lying down when Energy is low and the homecoming poses are triggered by puppy-m2/day-flow later; this
  lane supplies the poses and the mapping, not new behavior logic.
- **Emotes keep their current behavior.** The `Emote` `Label` stays: its text, its `visible` flag and
  `get_emote_text()` are untouched, so every existing emote test and the Q observation path behave exactly as today. The
  label is made visually transparent in the scene (a font colour override, still `visible`), and an art-owned `EmoteIcon`
  sibling mirrors it: when the label is visible and its text maps in `assets/emotes/emotes.json` (`?`, `!`, `...`, heart,
  zzz, music), it shows the 16×16 Kenney balloon above the head; an unmapped text falls back to showing the label's
  text. Checks: `get_emote_text()` returns the same strings as before in every case, and the icon shown matches the label.

### 5.4 UI, font, credits (T6)
- **Monogram 16 trial (D5):** `UI.FONT_SIZE`, bubble and toast metrics, `BUBBLE_BOTTOM` (core `ui.gd`, contract change)
  and the two font overrides in `dialogue_box.tscn` (dialogue lane's file, request). The font is loaded as a resource
  from an art-owned theme, not via `project.godot` (never edited).
- **Risk, not yet measured:** at 16 px, a speaker line plus three body lines may exceed the 72 px panel, and
  110-character dialogue may need more than three lines in 440 px. T6 measures with real content (three-line dialogue,
  four choices, bubbles, emotes) and records the measurements (line height, characters per line, lines that fit, from real
  dialogue data in `data/dialogue/`, longest lines first). **Only after that do I recommend anything** about the panel
  (smaller panel text, taller panel, speaker inline), and I do not change spec 05 §7's 464×72 panel myself.
- **Credits panel:** `assets/credits/credits_panel.tscn` plus its text file, built in the dialogue panel style at
  Monogram 16. Public surface for opening-flow: `open()` / `close()`, a `closed` signal, Esc closes (in `_input`, marks
  handled), and it takes the input lock reason `"credits"` while open. Text: the CC BY attribution (title, author, source,
  licence link, true changes line) plus the CC0 credits. A test checks that the text names every non-CC0 file group in
  `assets/` and that the panel closes on `cancel`. The menu entries stay with opening-flow; I only record the surface in
  `docs/lanes/art.md`. An end-card use is optional and not planned.

### 5.5 Props and sofa (T7)
Draft props (bowl empty/full, bed, basket, leash hook with and without leash, ball, bone, doormat) become tiles or
overlay sprites under the existing per-prop ids (D-034). The sofa (16×32, side view, left wall) is original art drawn
in the same palette. The home is reviewed as one capture.
**Behavior to preserve:** props keep their ids, solidity and interaction markers. The bowl's full/empty and the leash
hook's empty state are state changes driven by flags; no flag logic is written here. The graybox bowl does not change
state today, so a "full" or "empty" look needs a world/dialogue hook (a request in `docs/lanes/art.md`); until then the
draft shows one state.

### 5.6 2× indoor framing trial (T8)
- House is 224×160 px. At 2× the view is 240×135 world px (at 480×270), so the width fits and the height scrolls. The
  frame recipe adds a 2-tile border (camera rect 256×208 at origin (128, 64)) so the player sees the wall frame, not gray.
- **Switch (recommendation):** an additive per-scene `zoom` key (integer, default 1) in `data/scenes.json`, applied by
  `SceneRouter` on arrival, plus a `frame` margin for the camera rect. The trial is on by setting `house.zoom = 2`
  and falls back to 1× by setting it to 1, with the backdrop kept either way (spec 05 §8.8). Core change to `SceneRouter`
  and `FollowCamera` use, and a shape change to a world-owned file: contract change.
- Dialogue anchors to the top when the target is in the lower half of the view: additive, behind the same switch (core
  `ui.gd`, `dialogue_box`).
- Check that the encounter lane's `CameraFocus` (outdoors only today) restores a per-scene zoom correctly.
- Acceptance is your in-game check: movement, scrolling, doors, and the leash, front door, bed, basket and bowl
  interactions, in window and fullscreen. I supply movie-mode captures, not the verdict. Camera-shake work stays deferred
  (07 §2). If something jitters, I report it and do not investigate.

## 6. Contract changes and requests (all listed in `docs/lanes/art.md` and the PR)

The owner approved these bounded shared changes in principle (actor visuals and presentation hooks, the tile resolver,
UI/font metrics, dialogue presentation, the per-scene framing trial). **The exact interface of each, and the lanes it affects,
is written into `docs/lanes/art.md` in task T2a before any shared file is edited.** Nothing outside this table is touched.

| Change | File / owner | Kind | Handling |
|---|---|---|---|
| `Visual` + `EmoteIcon` siblings, `Body`/`FacingIndicator` hidden, `Emote` label transparent | `dog.tscn`, `player.tscn`, `npc.tscn` (puppy, integrator, npc) | additive scene change, approved (Q2) | no script edits in those lanes; encounter and npc-m2 changes preserved (§7) |
| Appearance hook, only if a producer must name a sheet (for example NPC-mode dog colour → sheet) | `dog_controller.gd` / `npc_actor.gd` | additive call, recorded first | decided in T2a after reading both lanes' current code |
| Variant resolver call | `world_map.gd` (world seam) | additive, approved (Q4) | one call; tests below |
| `FONT_SIZE`, bubble, toast, `BUBBLE_BOTTOM`, top-anchored dialogue | `ui.gd` (core) | contract | update lanes.md §10 request |
| Font overrides | `dialogue_box.tscn` (dialogue) | presentation change | dialogue-lane note |
| Per-scene `zoom` and frame | `scene_router.gd` (core), `data/scenes.json` (world shape) | additive | trial switch |
| Fresh-clone import procedure | `CLAUDE.md`, `README.md`, `lanes.md` (integrator) | request via the owner to the planning chat | **before PR 1 merges** |
| Credits entries in menus | `scripts/menus`, `scenes/menus` (opening) | request | opening-flow note; art builds no menus |

`tests/art/` and `assets/proof/` are already registered in the art row of lanes.md (planning commit `d2f5aac`, verified by the
owner); no registration request is needed. Never touched: `project.godot`, autoloads, `class_name`, `breeds.json` shape,
the sprite size contracts, the five existing `ColorRect` Body tests.

## 7. Cross-lane timing

- `feat/encounter-emma-cooper` already edits `npc_actor.gd` (S3 control, talk override, temporary Cooper spawner), and
  `feat/npc-m2` will add per-NPC step time (and the "met" recording). I make **no edits to `npc_actor.gd` or its tests**:
  `Visual` reads `GridMover` and the hidden `Body`, and the scene addition is in `npc.tscn`, not the script. The NPC visual
  task (T14 in `progress.md`) starts after both lanes' branches are merged or at least their current heads are read, so I preserve their
  changes and rebase onto them; the player and dog halves do not wait. Before touching `npc.tscn` I read both branches'
  versions of it and record the result in `docs/lanes/art.md`.
- The Retriever review (G3) and the in-game house check (T8) both need you at the keyboard. I will say when each is ready.
- Phase boundaries: `git fetch`, diff the planning docs against `d2f5aac`, reread what changed, merge `origin/main`
  before `/ship`.

## 8. Tests (new `tests/art/`, already registered in lanes.md)

`test_import_proof`; asset/credits cross-check; frame size, row order and transparency of every imported sheet;
tile set ids equal the table and `solid` matches; people and dog visuals follow `facing_changed` and the step signals
(deterministic, no real-time waits); hop leaves grid occupancy unchanged; credits panel opens, closes on Esc and holds
and releases its lock; per-scene zoom applied and restored across a door; font properties. Existing tests pass
unchanged unless Q2 changes `Body`. Fresh-clone import, boot smoke and an export run are the QA checks for art per mvp-plan §9;
no export presets exist yet (exports-e1 owns them), so the export run is a stated gap until that lane lands.

## 9. Owner answers (2026-11-16), applied

- **Q1 import investigation:** one bounded unsandboxed run, scratch clone only. Done: it still hangs at the same line, so the
  sandbox is ruled out (§2.1). Not repeated; the next diagnostic is §4.1 and waits for the owner.
- **Q2 `Body`:** option (a). Hidden `ColorRect` `Body` stays, art-owned `Visual` sibling added (§5.2). Public behavior,
  including `get_emote_text()` and emote behavior, is unchanged (§5.3). `Visual` gets its own checks.
- **Q3 import dependency:** accepted once a reliable, documented fresh-clone step exists; its measured time and automation
  implications are reported; manual-per-clone is brought back before textures spread through actor scenes; no fallback loader (§4.4).
- **Q4 tiles:** art-owned resolver and a minimal `world_map.gd` call, with the logical-id, solidity, marker, coordinate and
  interaction-position constraints in §5.1.
- **Q5 clothing:** layered tinted sprites, no shader, only clothing layers tinted, animation timing from each mover's actual
  step time including Emma's slower pace (§5.2).
- **Q6 PRs:** two. **PR 1** = import proof, tests and the reproducible procedure, with the import instructions passed to
  the other lanes through the owner and the planning chat **before it merges**. **PR 2** = art integration, with the
  Retriever review gate. The owner merges each. Corgi and Beagle stay a follow-up after the Retriever review.
- **Q7 ownership:** the `tests/art/` and proof-scene registration already exists (`d2f5aac`); that blocker is removed.
- **Also fixed by the owner:** the main and pause menus stay with opening-flow; camera-shake investigation stays deferred;
  Monogram is **measured with real dialogue before any panel-size change is recommended** (§5.4); the **export check stays
  explicitly pending exports-e1** (§8), reported as such in QA and the PR, not as passed.
- **Task numbering:** `progress.md` is the task authority. The table in §3 is the earlier outline; where numbers differ,
  `progress.md` wins.

## 10. Sync docs

DECISIONS rows from D-055, status `planned (art-pass-1)`; OQ-D6 updated at T1; OQ-D8 (font), OQ-D11 (frame counts) and
OQ-D12 (furs by sheet lookup) updated as they are settled; DEV_STATUS before `/ship`; `docs/lanes/art.md` kept as the
running notes (contract changes, requests, credits surface for opening-flow); `docs/visual-direction.md` art sections
updated for what is decided. `docs/GAME_DESIGN.md`, specs and `mvp-plan.md` are not edited.
