# Credits

Every file under `assets/` is listed here with its author, source, licence, version, files and changes.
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
