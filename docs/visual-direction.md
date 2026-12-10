# Visual direction

_Foundation milestone, as built on `feat/foundation` (not merged to `main` yet). Last updated
2026-11-06._

Spec 01 §9 deliverable 2 (01 §6 Task C). Values marked **as built** are in the code now.
Values marked **provisional** are proposals for the art lane. The art lane may change them
by updating this file and [`DECISIONS.md`](DECISIONS.md) on its branch. Tone (01 §1, §6
Task C): cozy, charming, readable, classic top-down RPG (FireRed/LeafGreen).

## Art status (art-pass-1 PR 2, 2026-12-07, on `feat/art-pass-1b`; the full record is `docs/lanes/art.md`)

Real art is in the game. As built: tiles are Kenney sheets with baked colour grades drawn by an art-owned tile set and a neighbour-based
variant resolver (D-061); people are 16×32, five tinted layers for the player and baked sheets for Emma and Mrs. Wilson (D-062, D-069); dogs are 16×16
sheets chosen by fur id, the Retriever redrawn (owner-approved at G3) and, since art-completion (2026-12-08, D-141), original Corgi, Beagle and Cooper sheets, with only the fallback still a labelled placeholder (OQ-D80); emotes are hand-drawn 12×12
balloons (D-143); the two tables have their own pictures (D-142); a dog hidden behind a taller person slides its picture 12 px aside (D-140); UI text is Monogram 16 (D-073); the house runs the PD-1 trial at integer zoom 2 with a backdrop and wall frame, accepted by the owner on 2026-12-07 (16:10 unverified)
(D-073); discovery animals draw on grass (R1). Sections 2 to 8 below still describe the foundation contract and remain correct for sizes and row order;
where they say "placeholder" or "default font at 10 px", the lane note above is newer.

## 1. Resolution and scaling (as built, D-006)

| Setting | Value | Where |
|---|---|---|
| Base (game) resolution | **480×270** | `display/window/size/viewport_width/height` |
| Window override | **1440×810** (3×): the launch size. `WindowFit` only resizes a window still at this size, so a run that sets its own (`--resolution`) keeps it. To keep exactly 1440×810, add `-- --no-window-fit` | `window_width/height_override` |
| Stretch | mode `viewport`, aspect `expand`, scale mode `integer` (D-037) | `display/window/stretch/*` |
| Boot window (D-037) | the largest whole multiple of 480×270 that fits 90% of the screen: 2400×1350 (5×) on a 2× MacBook screen, 1440×810 real pixels (3×) on a 1080p monitor (whole real pixels per art pixel, D-037) | `scripts/core/window_fit.gd` |
| Fullscreen 1920×1080 | 4× (exact) | follows from integer scaling |
| Other shapes | `expand` grows the view on the roomier axis (16:10 1920×1200: 480×300; MacBook fullscreen, measured 3024×1898 below the notch: 480×301 at 6×). Bars smaller than one scale step remain. Very wide screens show more width (3440×1440 gives 645×270 at 5×), still inside the 768-px neighborhood, so it scrolls; only a map smaller than the view on an axis (the house) is centered there. | D-037 |
| Visible area | at least 30×16.875 tiles (480/16 × 270/16); taller or wider screens show more | |

The game renders at the 480×270 base, grown on one axis to the window's shape (`expand`), and
scales by whole numbers only, so every art pixel is a square block of screen pixels. Don't design UI or art that needs sub-pixel placement.
The view can be taller or wider than 480×270 (D-037): anchor UI to the screen edges, never to
fixed 270/480 coordinates, and don't rely on a map edge being off screen.

## 2. Grid and sprite sizes (as built)

| Thing | Size | Anchor |
|---|---|---|
| Tile | **16×16 px** (`WorldGrid.TILE_SIZE`) | Cell (x, y) covers pixels (16x..16x+15, 16y..16y+15). An actor's origin is the cell center (`WorldGrid.cell_to_world`). |
| Human (player, NPCs) | **16×32 px** | **Feet on the cell's bottom edge.** The bottom 16×16 overlaps the actor's cell, and the head extends one tile up. Relative to the origin: x -8..+8, y -24..+8 (the placeholder `Body` in `player.tscn`). |
| Dog (puppy, NPC dogs) | **16×16 px** | Fills its cell, centered on the origin: x -8..+8, y -8..+8 (`scenes/actors/dog/dog.tscn`). |
| Speech bubble anchor | bottom edge at y = -27 (`UI.BUBBLE_BOTTOM`) | 3 px above a 16×32 head. On a 16×16 dog this floats about one tile high. Tune per actor if needed (dialogue lane). |

Actors sit under a y-sorted `Actors` node, so a human standing south of another draws in
front. A 16×32 human's upper half overlaps the tile above, which is intended (classic RPG
look). Furniture and trees taller than one tile need the same care: draw the overhang on a
layer above actors, or as y-sorted props (world/art lane).

## 3. Sprite-sheet contract

Fixed parts (as built / D-006): frame size 16×32 for humans and 16×16 for dogs. **One row
per facing, in this order: down, left, right, up** (row 0 = down). Left and right each get
a row, so code never flips sprites, and art may still mirror one into the other. The
direction names match `GridMover.facing` (`Vector2i.DOWN/LEFT/RIGHT/UP`).

**Frame counts (provisional, art lane decides):**

| Sheet | Columns per row | Proposed animations |
|---|---|---|
| Human walk | 4 | contact-left, pass, contact-right, pass (the classic 3-pose cycle with the pass frame repeated) |
| Human idle | 1–2 | standing pose (frame 2 optional: blink or breathe) |
| Dog walk | 4 | same pattern as humans |
| Dog idle | 2 | stand + small motion (tail, head) |
| Dog states (later, puppy lane) | per state | sit, lie down / rest, excited / play, look around, hesitate / seeking safety (01 §5, 02 §9). One sheet per state, same row order. |

**Timing (as built, art-quality T4, D-201):** one step takes `GridMover.step_time`
(0.15 s for the player and the puppy; Emma 0.30 s). **One walk cycle spans two steps,
whatever the sheet's frame count:** each walk frame shows `2 × step_time / frames`
seconds, read from the mover at each `step_started`. So:
- a 4-frame walk is `step_time / 2` (0.075 s, about 13 fps), exactly the old
  two-frames-per-step rule (every human and NPC sheet today);
- a 6-frame dog walk is `step_time / 3` (0.05 s). Before T4 it was 0.075 s, and the
  cycle spanned three steps. This applies to every breed and fur, Cooper and the
  fallback;
- an 8-frame walk (the art-quality human standard) is `step_time / 4` (0.0375 s).

Each foot lands once per step at any frame count. Mover speed and `step_time` are never
changed by art. A chained step (a held key, a trail step, or any step that starts within 0.4 s
of the last one finishing) continues the cycle on the other foot; after a longer pause it starts again. A step that a controller starts inside `step_finished` also keeps the walk: the
Visual stops only when the mover is no longer moving.

**Phase lock (art-quality T7, D-201):** a chained step restarts the frame clock at its half
of the cycle: the first step of a walk shows frame 0 at its start, the next frame
`frames / 2`, then 0 again, and so on. Measured in the running game, a chained 0.15 s step
lasts 10 frames of 1/60 s (the next step starts one frame after the last finishes), so an
unlocked cycle drifted about one frame every two steps (step-start frames 0, 4, 0, 5, 1, 6, 2
for the 8-frame walk). With the lock each contact frame lands on a step start; the last frame
of a step may show one rendered frame longer.
Before T7 the chain window was 0.05 s, so Cooper (0.15 s steps every ~0.32 s while he trails Emma)
restarted the cycle on every step and repeated the same diagonal pair; he now alternates.

Non-walk poses use `frame_times[pose]`. That is either one number of seconds per frame,
or one positive number per frame (for example an idle that holds its rest frame and
blinks briefly). A malformed value falls back to 0.2 s per frame with one warning.
Drive animation from `step_started` / `step_finished` / `facing_changed`, not from
velocity. There is no velocity, because movement is tweened.

**Layout:** one PNG per character per animation set, e.g. `walk.png` = 4 columns × 4 rows
(64×128 for a human, 64×64 for a dog). No padding between frames. Transparent background.
File locations: `assets/characters/<id>/`, `assets/tiles/`, `assets/props/`.

## 4. Import and filtering

As built in `project.godot`:
- `rendering/textures/canvas_textures/default_texture_filter = 0` (**Nearest**). Godot 4
  filters at the CanvasItem, not on import, so this default covers every sprite and tile.
  Never set a node's `texture_filter` to Linear.
- `2d/snap/snap_2d_transforms_to_pixel = true` and `snap_2d_vertices_to_pixel = true`
  (**pixel snap**), so tweened actors and the camera land on whole pixels.

Import conventions for real art:
- **No mipmaps** (`mipmaps/generate` off), compress mode **Lossless**.
- Commit each `<file>.png.import` next to its PNG. `.godot/imported/` stays gitignored.
- **Import once per clone or worktree** (D-060, `docs/lanes/art.md`): `perl -e 'alarm 120; exec @ARGV' godot --headless --path . --import`
  (2–3 s measured, no editor needed). A fresh clone has the PNG and its committed `.import` file but not `.godot/imported/`, so any scene that
  loads real art fails until the step has run; `tests/art/import_check.gd` reports that with one message naming the files. The earlier
  "headless `--import` hangs" was a blocked macOS camera-service call, not an import fault (stack sample in `docs/lanes/art.md`).
- Godot 4.7 web export requires the Compatibility renderer (D-007), which this project
  already uses. Avoid shaders that need Forward+ features.

## 5. Camera (as built, D-023, `scripts/core/follow_camera.gd`)

- One `FollowCamera` (`Camera2D`), owned by `SceneRouter`, **a child of the player** at
  offset 0. It moves in the same frame as the step tween, so the player never jitters.
- **Limits = the map.** Each swap calls `set_map_rect()` with the map's pixel rect.
- **Small maps are centered.** On any axis where the map is smaller than the view, the limits
  are a view-sized window centered on the map. The house (14×10 tiles = 224×160 px) sits
  centered in the view (480×270 or larger, D-037) with letterbox around it. The neighborhood (48×28 =
  768×448 px, world-m1) scrolls and clamps at its edges.
- **No smoothing.** `position_smoothing_enabled` and `limit_smoothed` are off, and every map
  change snaps (`reset_smoothing()` + `force_update_scroll()`), so a swap never pans.
- **Zoom:** 1 by default. Spec 02 §2 allows a slight encounter zoom. Whoever changes `zoom`
  must call `refresh()` (limits use the zoomed view size). Only integer zoom keeps pixels
  uniform. A slight zoom like 1.25× gives uneven pixel widths (OQ-D7).
- **Retargeting** (`follow(node)`) reparents the camera. An encounter that focuses on another
  node must `follow()` the player again before freeing that node.

## 6. Dialogue UI style (as built in T11, D-025)

All sizes in game pixels (480×270). Colors are the code values (`Color(r, g, b, a)`). Hex
values are approximate.

| Element | Spec |
|---|---|
| Line panel | **464×72**, 8 px from the left and right edges, 6 px from the bottom (y 192–264). `StyleBoxFlat` bg `Color(0.16, 0.12, 0.2, 0.94)` (soft dark plum, ≈ `#291f33`), 1 px border `Color(0.93, 0.86, 0.74)` (warm light, ≈ `#eddbbd`), corner radius 3, anti-aliasing off. Inner margins 8 left, 4 top, 16 right, 4 bottom. |
| Speaker name | Godot default font, **10 px**, accent `Color(1, 0.84, 0.45)` (warm yellow, ≈ `#ffd673`). Hidden when the speaker is empty. |
| Body text | default font, **10 px**, `Color(0.96, 0.94, 0.9)` (≈ `#f5f0e6`), smart word-wrap, **at most 3 visible lines**. Keep lines short. Long text should be split into more `say()` calls. |
| Advance hint | 6×4 px downward triangle in the accent color, drawn in code, bottom-right of the panel (no font glyph needed). |
| Choice panel | Same style, right-aligned with the line panel (8 px from the right edge), bottom edge 82 px above the screen bottom (4 px above the line panel), grows up and left. Margins 6/3/10/3. One option per row: `"> 1. Text"` in the accent color for the cursor, `"  1. Text"` in the text color otherwise. Options past 4 show no number (arrows only). |
| Speech bubble | `PanelContainer` child of the node, bg `Color(0.98, 0.96, 0.9)` (≈ `#faf5e6`), text and 1 px border `Color(0.2, 0.16, 0.22)` (≈ `#332938`), radius 3, margins 5/5/1/2, 10 px font. Centered over the node, `z_index` 100 (not relative), so it's above y-sorted actors. Default 2 s, one line. |
| Toast | Line-panel colors, 10 px, top center 6 px from the top, default 2 s, non-blocking. |
| Debug overlay (F3) | Not player-facing. Default font 8 px, text `Color(0.92, 0.95, 0.88)` on a 60% black panel, top-left at 4 px. |

Layers: world 0 → UI 10 → debug 50 → fade 100. The dialogue lane may restyle or replace
`scenes/ui/dialogue_box.tscn` (portraits, focused encounter views, 01 §4) as long as it keeps
the `dialogue_box.gd` method set the facade calls. Font and readability at 10 px on a 3×
window are unconfirmed (OQ-D8). A free pixel font sized for the grid is the likely
replacement.

## 7. Home vs outdoor detail density (01 §2D)

- **Home interior:** visually richer, warmer, more detailed. Furniture, rug, small props,
  small animations (01 §2D). Denser detail per tile, warm palette (the placeholder uses honey
  floor `#d9a66c`, rose rug `#b8475c`, walnut furniture `#7b5236`, dark wall `#3d2a22`).
- **Neighborhood:** classic overworld readability first. Simpler tiles, larger calm areas
  (grass, sidewalk, road), muted palette (placeholder grass `#6f9a5a`, sidewalk `#b4b4aa`,
  road `#56565e`), with detail concentrated at points of interest (porch plants, park bench,
  path loop).
- **Consistent across both:** the same 16 px grid, the same character sprites and outline
  treatment, and one shared palette family. The home is a denser use of the same style, not
  a different style.
- **Readability rule (from the placeholders):** a solid tile must read as solid at a glance.
  Placeholder solids have a darker 1 px border. Interactable props use bright gold/amber
  tiles (one id per prop, D-034) so the player knows where E works. Real art needs an
  equivalent cue.

## 8. Placeholder strategy (as built)

- **Tiles:** one table, `TILES` in `scripts/world/placeholder_tileset.gd` (29 tiles: id,
  area, `#rrggbb` color, solid). The TileSet is built from it at runtime (D-022). Solid:
  wall, window, furniture, counter, table, couch, houseplant, object, food_bowl, toy_basket,
  pet_bed, leash_hook, sign, house_wall, tree, fence, bench, plants, water. Walkable: floor,
  rug, doormat, door, grass, sidewalk, road, crosswalk, path, porch. Props use per-prop ids
  (`food_bowl`, `toy_basket`, `pet_bed`, `leash_hook`, `sign`) in place of the shared
  `object` tile, so art can draw each one (D-034). `object` stays for fixtures.
- **Reference PNG:** `assets/tiles/placeholder_tiles.png` (464×16, tile *i* at x = 16*i in
  table order), written by `tools/make_placeholder_tiles.gd`. The game never loads it, and
  a test fails if it drifts from the table. Real art replaces the builder. Maps only name
  tile ids, so they stay unchanged.
- **Actors:** ColorRects. The player is a 16×32 blue body (`Color(0.25, 0.45, 0.85)`) with a
  4×4 yellow facing indicator. The puppy is a 16×16 body in its fur color from
  `data/puppy/breeds.json` (gray `Color(0.6, 0.6, 0.6)` before a fur is chosen) with a dark
  facing indicator. Known clash: the default fur, Retriever Golden `#d9a441`, is almost the
  house `floor` `#d9a66c`. Real art needs the outline/contrast cue from §7.
- **Palette-swap idea for dog furs (provisional, art lane):** one base sheet per breed drawn
  in a small indexed ramp (3–4 shades), recolored per fur by a palette shader or pre-baked
  per fur. That gives 3 bases instead of 6 sheets, and new furs become data. Today a fur has
  exactly `id`, `label`, `color`, and ContentDB warns on other keys (D-019). A ramp per fur
  is a data-shape change that goes through the contract-change protocol (lanes.md).
- **Player presets:** `skin_color`, `top_color`, `bottom_color` in `data/player/presets.json`
  are placeholder hexes. The same swap approach fits clothing colors (01 §2A).

## 9. Free-art constraint

Art is strictly free (foundation design §1). Prefer CC0. CC-BY is acceptable if every asset
is credited. No paid, "free for personal use", or unclear licenses. Record source URL, author
and license for every imported asset in the art lane's credits file. Free packs rarely have
4-direction dogs in several breeds, so the art lane may hand-draw or edit one dog base and
palette-swap it (design §5 risk 3). Keep free packs to 16 px tiles and 16×32 characters, or
resample by hand, never by filtering.
