# art-pass-1: real art, font, credits, indoor framing trial

Plan alignment: mvp-plan @ d2f5aac · serves AC-11, AC-12, AC-13 · beats 1–5 (the art for every beat) · pending: PD-1 (final acceptance of the 2× indoor framing)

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
   **Unverified:** why. This machine has never run the editor: there is no `.godot/` in the main checkout and the
   editor-settings folder is empty. Two hypotheses I have not tested: the first-run help-cache step blocks under the
   tool sandbox, or it blocks anywhere on this machine. Testing the first needs a run outside the sandbox, which I
   have not done and will not without your say-so (decision Q1).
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

1. **Investigate first, in the scratch clone, repo untouched.** Candidate import paths, in order: (a) whatever Q1
   unlocks (an unsandboxed `--import` to separate "sandbox" from "this machine"); (b) one editor session by the owner
   (`godot --path . --editor`, wait for import to finish, quit), the "one editor import per clone" option in OQ-D6;
   (c) anything the probe in (a) reveals, such as the help-cache step being skippable. I will not add a fallback
   loader (lane rule).
2. **Proof scene:** `assets/proof/import_proof.tscn` (art-owned `assets/`) referencing as resources one tile sheet
   (`roguelikeSheet_transparent.png`, 968×526), one human sheet (`player_male_light_walk.png`, 64×128) and
   `monogram-extended.ttf`, drawn by a `Sprite2D` region, an `AtlasTexture` and a `Label` at size 16.
   **Test:** `tests/art/test_import_proof.gd` instantiates the scene (not `Image.load_from_file`) and asserts: non-empty
   `Texture2D`s of the expected sizes; nearest filter, mipmaps off, lossless; the font has `?`, `!`, the ellipsis and
   the em dash, with antialiasing, hinting and subpixel positioning off. If the import step has not run, the test must
   fail with one clear message (a pre-check on `ResourceLoader.exists` and the imported file), not a script error or a hang.
3. **Fresh-clone run:** new directory, no `.godot/`, run the documented step, then the suite (new test included) and the
   boot smoke (exit 0, zero `ERROR` lines). The exact commands, timings and output go into the decision.
4. **Record:** a DECISIONS row and an OQ-D6 update (resolved or narrowed). It must state the CI and export implications and
   who has to run the step, because after T3/T4 every lane's fresh worktree will need it (see Q3).
5. **Docs that tell other lanes:** `CLAUDE.md` and `README.md` are integrator-owned. I will request the one-line
   "after a fresh clone, run <step>" addition through `docs/lanes/art.md` rather than editing them.

## 5. Design by area

### 5.1 Tiles (T3)
- Art-owned replacement for `scripts/world/placeholder_tileset.gd`: a `TileSet` built from the imported sheets with the
  same tile ids and the same `solid` custom data layer, so `WorldMap`, `AsciiMap` and `WorldGrid` are untouched.
  The Kenney sheet has a 1 px gap between tiles (the proposal says pitch 17), so the atlas source needs
  `separation = (1, 1)`. Not yet checked in Godot: T1 verifies it.
- Variants (rug and pond edges, roofs, fence ends) need more than one visual per id. **Recommendation:** an art-owned
  variant resolver that picks the tile from a cell's neighbours when the layer is filled, called from one line in
  `world_map.gd`. That is a lanes §4 seam, so it is a listed contract change (additive, with tests). The alternative is
  new ids in `data/maps/*.json` (world's files, pinned by tests), which means re-authoring both maps. Decision Q4.
- Colour grades in the proposal (sage grass, lightened road, roof hue shifts) are build-time. **Bake them into
  imported sheets** under `assets/tiles/` (adapted sheets documented in `CREDITS.md` as modified CC0 art) rather than
  tint in the engine: simpler, pixel-exact, no shader. Revisit only if a grade needs per-cell variation.
- `tools/make_placeholder_tiles.gd` and `assets/tiles/placeholder_tiles.png` are world's. They stay while the
  placeholder table stays as the fallback id list; a test keeps the new tile set and the id table in step.

### 5.2 People (T4)
- Six sheets (walk 64×128, idle 32×128, rows down, left, right, up). Right row is the mirrored left row, as delivered.
- Clothing recolor: the package delivers composited sheets with grey clothing layers separately. The preset hex colours
  in `data/player/presets.json` can only be applied by layers plus tint, or a tint shader. **Recommendation:** layer
  nodes (body+hair sheet, then `top`, `bottom`, `shoes` tinted sheets) driven by the same frame index, no shader.
  This needs the layer PNGs imported too (T2 adds them for the player; NPCs use the baked sheets). Q5 asks whether a
  shader is preferred.
- Animation is driven only by the mover signals, not velocity (no velocity exists). 2 walk frames per 0.15 s step.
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
- Dog scenes: see Q2 for how `Body` changes. Hop moves the visual with Body; sits and lies are driven by the
  existing behavior states (`get_state()`), not by new logic.
- **Emote:** the 8 px `Emote` label becomes the 16×16 Kenney balloons. The dog controller reads the emote text from
  `data/puppy/behavior.json`; mapping `?`/`!`/`...`/heart/zzz to icons is a presentation layer only if the existing
  text values are kept. Where the controller sets `label.text`, a small additive hook is needed (puppy lane request).

### 5.4 UI, font, credits (T6)
- **Monogram 16 trial (D5):** `UI.FONT_SIZE`, bubble and toast metrics, `BUBBLE_BOTTOM` (core `ui.gd`, contract change)
  and the two font overrides in `dialogue_box.tscn` (dialogue lane's file, request). The font is loaded as a resource
  from an art-owned theme, not via `project.godot` (never edited).
- **Risk, not yet measured:** at 16 px, a speaker line plus three body lines may exceed the 72 px panel, and
  110-character dialogue may need more than three lines in 440 px. T6 measures with real content (three-line dialogue,
  four choices, bubbles, emotes) and reports; if it does not fit I stop and bring you the choice (smaller panel text,
  taller panel, speaker inline) rather than changing spec 05 §7 myself.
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

| Change | File / owner | Kind | Needs |
|---|---|---|---|
| `Body` visual for actors | `dog.tscn`, `player.tscn`, `npc.tscn`; puppy, integrator, npc | contract (Q2) | owner OK |
| Hop and emote hooks | `dog_controller.gd` (puppy) | request, additive | puppy-lane note; no puppy lane is active |
| Variant resolver call | `world_map.gd` (world seam) | contract, additive (Q4) | owner OK |
| `FONT_SIZE`, bubble, toast, `BUBBLE_BOTTOM`, top-anchored dialogue | `ui.gd` (core) | contract | owner OK; update lanes.md §10 |
| Font overrides | `dialogue_box.tscn` (dialogue) | request | dialogue-lane note |
| Per-scene `zoom` and frame | `scene_router.gd` (core), `data/scenes.json` (world shape) | contract, additive | owner OK |
| Fresh-clone import line | `CLAUDE.md`, `README.md` (integrator) | request | planning chat |
| Register `tests/art/` | lanes.md §3 | request | planning chat, before I rely on it |
| Credits entries in menus | `scripts/menus`, `scenes/menus` (opening) | request | opening-flow note |
| Tests assuming ColorRect Body | five tests above | edit only if Q2 = replace | listed in the PR |

Never touched: `project.godot`, autoloads, `class_name`, `breeds.json` shape, the sprite size contracts.

## 7. Cross-lane timing

- `feat/encounter-emma-cooper` already edits `npc_actor.gd`. I do the NPC half of T4 after it merges (Slice A target
  about Nov 20) and rebase then; the player and dog halves do not wait.
- The Retriever review (G3) and the in-game house check (T8) both need you at the keyboard. I will say when each is ready.
- Phase boundaries: `git fetch`, diff the planning docs against `d2f5aac`, reread what changed, merge `origin/main`
  before `/ship`.

## 8. Tests (new `tests/art/`, to be registered)

`test_import_proof`; asset/credits cross-check; frame size, row order and transparency of every imported sheet;
tile set ids equal the table and `solid` matches; people and dog visuals follow `facing_changed` and the step signals
(deterministic, no real-time waits); hop leaves grid occupancy unchanged; credits panel opens, closes on Esc and holds
and releases its lock; per-scene zoom applied and restored across a door; font properties. Existing tests pass
unchanged unless Q2 changes `Body`. Fresh-clone import, boot smoke and an export run are the QA checks for art per mvp-plan §9;
no export presets exist yet (exports-e1 owns them), so the export run is a stated gap until that lane lands.

## 9. Decisions I need from you

**Q1. How do we separate "sandbox" from "this machine" for the import hang?** Recommended: I run one `--headless --import`
outside the tool sandbox in the scratch clone only (needs your explicit OK). The alternative is that you run the editor
once on the scratch clone and tell me what happened. Either unlocks T1; neither is done yet.

**Q2. How does `Body` change?** (a) **Recommended:** keep `Body` as a `ColorRect` (still carries fur/NPC color and the
hop rest position, hidden) and add one art-owned `Visual` sibling; all five tests stay unchanged, but each actor scene
gains a node (a contract change). (b) Replace `Body` with a sprite node: matches the handoff literally, breaks five
tests and the `as ColorRect` casts, and needs puppy/npc/core edits. (a) is smaller; (b) is cleaner long-term.

**Q3. After T3/T4, every fresh worktree's suite depends on the import step (actor scenes reference textures).** Accept that
once T1 shows the step is cheap and documented, or keep actor scenes texture-free in tests (that is the fallback loader
the lane rule forbids unless you approve it)? Recommended: accept it, decided at G1 with T1's evidence. If the step turns
out to be manual per clone, I stop and bring you the cost.

**Q4. Tile variants:** resolver in art code with one `world_map.gd` call (recommended), or new ids in the maps?

**Q5. Clothing recolor:** layered tinted sprites (recommended, no shader) or a palette shader?

**Q6. PR shape.** Recommended: two PRs from this lane. PR 1 is T1 only (proof, decision, procedure), merged soon so the
encounter and npc lanes learn the fresh-clone requirement before art lands; PR 2 is T2 to T9 with the Retriever review
in the middle. The default in CLAUDE.md is one PR at the end. After G3, Corgi and Beagle would be a follow-up task round
in this chat if you approve it, since the plan row ends at "one Retriever, then review".

**Q7. Registering `tests/art/`** and the **`docs/lanes/art.md`** requests above go to the planning chat; confirm you will pass
them on, or that I may treat the registration as approved for this branch.

## 10. Sync docs

DECISIONS rows from D-055, status `planned (art-pass-1)`; OQ-D6 updated at T1; OQ-D8 (font), OQ-D11 (frame counts) and
OQ-D12 (furs by sheet lookup) updated as they are settled; DEV_STATUS before `/ship`; `docs/lanes/art.md` kept as the
running notes (contract changes, requests, credits surface for opening-flow); `docs/visual-direction.md` art sections
updated for what is decided. `docs/GAME_DESIGN.md`, specs and `mvp-plan.md` are not edited.
