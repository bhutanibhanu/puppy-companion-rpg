# Credits

Every file under `assets/` is listed here with its author, source, licence, version, files and changes
(`tests/art/test_assets_credits.gd` checks it in both directions).
The in-game Credits panel (art-pass-1, PR 2) draws its text from this file. Art package v1.1 (approved 2026-11-16)
holds the original sources and sourcing notes; they stay outside this repository.

## Import-proof files (`assets/proof/`)

| Asset | Author | Source | Licence | Version | Files | Changes | Credited in game |
|---|---|---|---|---|---|---|---|
| Roguelike tile sheet | Kenney (Kenney Vleugels, www.kenney.nl) | Roguelike pack, https://kenney.nl/assets/roguelike-rpg-pack | CC0 1.0 (credit not required, given anyway) | Roguelike pack, `roguelikeSheet_transparent.png` | `assets/proof/roguelikeSheet_transparent.png` (968×526, 16 px tiles, 1 px gap) | none (unmodified) | Not yet (PR 2) |
| Human walk sheet, male, light skin | cyanowl, "32 pixel human sprites" | https://opengameart.org/content/32-pixel-human-sprites | CC0 1.0 (credit not required, given anyway) | art package v1.1 `adapted/humans/player_male_light_walk.png` | `assets/proof/player_male_light_walk.png` (64×128, 16×32 frames, 4 frames × 4 directions) | Recomposed from cyanowl's base body, tinted clothing layers and hair into 16×32 frames; frames taller than 32 px lose evenly spaced rows and wide hair loses evenly spaced columns; walk uses every second frame of the down and up rows; the right row mirrors the left row. | Not yet (PR 2) |
| Monogram font (extended) | Vinícius Menézio (datagoblin) | https://datagoblin.itch.io/monogram | CC0 1.0 (credit not required, given anyway) | Monogram extended, `monogram-extended.ttf` | `assets/proof/monogram-extended.ttf` | none (unmodified); import settings only: no antialiasing, no hinting, subpixel positioning disabled | Not yet (PR 2) |

The proof files exist to show that real art loads from a fresh clone (OQ-D6). PR 2 moves each file that the game keeps to its final folder and
extends this table; the proof scene and its copies are removed or reduced to the three files the game uses.

## Tile sheets (`assets/tiles/`)

Each sheet below is a copy of a Kenney sheet with a **colour grade baked into every non-transparent pixel**. Layout, size and tile positions are
identical to the source (16 px tiles, 1 px gap, pitch 17), so a tile index is the same in every grade. A grade is a **modification of CC0 art**
(CC0 allows it; stated here anyway). Each grade follows the art package's tile proposal (`proposals/tilemap_proposal.json`, `grades`):
hue shift, then saturation and value multipliers, then a multiplicative warm tint blended by an amount. The grades were applied once with a
script that stays outside the repository (with the sourcing files); only the resulting PNGs are committed. No shader and no engine tint is used.

| Asset | Author | Source | Licence | Version | Files | Changes | Credited in game |
|---|---|---|---|---|---|---|---|
| Roguelike tile sheet, home and buildings grade | Kenney (Kenney Vleugels / Lynn Evers, www.kenney.nl) | Roguelike pack (1700 tiles), https://opengameart.org/content/roguelikerpg-pack-1700-tiles | CC0 1.0 (credit not required, given anyway) | Roguelike pack, `roguelikeSheet_transparent.png` (art package v1.1 `source/kenney-roguelike`) | `assets/tiles/roguelike_home.png` (968×526) | Colour grade baked in: warm tint #fff4e2 blended at 20%. Used for house interior, house walls, doors, porch, sign. | Credits panel (T17) |
| Roguelike tile sheet, outdoor grade | Kenney (as above) | Roguelike pack, as above | CC0 1.0 | as above | `assets/tiles/roguelike_outdoor.png` (968×526) | Colour grade baked in: hue +0.005, saturation ×0.72, value ×0.97, then warm tint #fff4e2 blended at 25% (sage grass). Used for grass, path, trees, flower beds, fence, pond. | Credits panel (T17) |
| Roguelike tile sheet, roof variants | Kenney (as above) | Roguelike pack, as above | CC0 1.0 | as above | `assets/tiles/roguelike_roof_1.png`, `assets/tiles/roguelike_roof_2.png`, `assets/tiles/roguelike_roof_3.png` (each 968×526) | Colour grades baked in, one roof colour per sheet: roof 1 hue +0.46, saturation ×0.55, value ×0.95 (blue); roof 2 hue −0.045, saturation ×1.25, value ×0.95 (red); roof 3 hue +0.6, saturation ×0.3, value ×0.78 (grey-violet). No tint. Used for the three roof rows of the other houses. | Credits panel (T17) |
| Roguelike Indoor tile sheet | Kenney (Kenney Vleugels, www.kenney.nl) | Roguelike Indoor pack, https://opengameart.org/content/roguelike-indoor-pack | CC0 1.0 | Roguelike Indoor pack, `roguelikeIndoor_transparent.png` (art package v1.1 `source/kenney-roguelike-indoor`) | `assets/tiles/roguelike_indoor.png` (457×305; 26 full tile columns at pitch 17, 18 rows) | Colour grade baked in: warm tint #fff4e2 blended at 25%. Used for counters, tables, house plants and the stand-in couch. | Credits panel (T17) |
| Roguelike Modern City tile sheet, sidewalk and bench grade | Kenney (Kenney Vleugels, www.kenney.nl) | Roguelike Modern City pack, https://opengameart.org/content/roguelike-modern-city-pack | CC0 1.0 | Roguelike Modern City pack, `roguelikeCity_magenta.png` (the file whose name says magenta holds the real alpha; art package v1.1 `source/kenney-roguelike-modern-city`) | `assets/tiles/roguelike_city.png` (628×475, 37 columns × 28 rows at pitch 17) | Colour grade baked in: saturation ×0.92, value ×1.08, then warm tint #fff2dc blended at 55%. Used for sidewalk and bench. | Credits panel (T17) |
| Roguelike Modern City tile sheet, lightened road grade | Kenney (as above) | Roguelike Modern City pack, as above | CC0 1.0 | as above | `assets/tiles/roguelike_city_road.png` (628×475) | Colour grade baked in: saturation ×0.35, value ×2.6, then warm tint #fff2dc blended at 40% (a mid warm grey so dark dogs stay visible). Used for road and crosswalk. | Credits panel (T17) |

## Draft prop art (`assets/props/`)

| Asset | Author | Source | Licence | Version | Files | Changes | Credited in game |
|---|---|---|---|---|---|---|---|
| Draft puppy-care props: food bowl (empty, full), puppy bed, toy basket, leash hook (with leash, empty), ball, bone, doormat | Original pixel art drawn by Claude for the project owner, in the art direction palette | Art package v1.1 `adapted/props_draft/*` (manifest items P01-P08, H13) | Project-owned original art | art package v1.1, drafts (not final art) | `assets/props/prop_draft_bowl_empty.png` (12×6), `assets/props/prop_draft_bowl_full.png` (12×6), `assets/props/prop_draft_dog_bed.png` (14×8), `assets/props/prop_draft_toy_basket.png` (14×9), `assets/props/prop_draft_leash_hook.png` (10×11), `assets/props/prop_draft_hook_empty.png` (10×4), `assets/props/prop_draft_ball.png` (5×5), `assets/props/prop_draft_bone.png` (10×5), `assets/props/prop_draft_doormat.png` (48×16) | none (copied unchanged) | Credits panel (T17), as project art |

## Project-owned files under `assets/` (code and scenes, no third-party content)

These are listed so that every file under `assets/` has a row. They contain no third-party art.

| File | Author | Licence | What it is |
|---|---|---|---|
| `assets/proof/import_proof.tscn` | the project (art lane) | Project-owned | The import-proof scene (T2), referencing the three proof files above |
| `assets/tiles/art_tileset.gd` | the project (art lane) | Project-owned | Builds the art `TileSet` from the sheets and props above (T7) |
| `assets/tiles/tile_variants.gd` | the project (art lane) | Project-owned | Chooses the art piece of each map cell from its neighbours (T8) |
| `assets/actors/visual.gd` | the project (art lane) | Project-owned | The `Visual` actor picture: sprite layers driven by the mover's facing and step signals and the hidden Body's hop offset (T9) |
