# Feature Handoff: art-completion

Plan alignment: mvp-plan @ 71c9166 · serves AC-11, AC-12 · beats 1–5 (the puppy, Cooper, the home, the emotes) · pending: none (PD-2 unaffected)

## Goal
Finish the art lane's loose ends from art-pass-1 without changing gameplay: a visual fix for the puppy hidden behind a player who walks down (OQ-D31), own-silhouette Corgi, Beagle and Cooper sheets (OQ-D25), visible tops for the two tables (OQ-D23) and a hand-drawn 12×12 emote balloon set (OQ-D24).

## Files changed
About 130 files against `origin/main`, almost all art:
- `assets/actors/dog_visual.gd` (the peek, D-140), `assets/actors/emote_icon.gd` (follows the peek, balloon position)
- `assets/dogs/`: 30 new sheets (+ `.import`) for `corgi_red`, `corgi_tricolor`, `beagle_tricolor`, `beagle_lemon`, `npc_cooper`; the 15 `dog_PLACEHOLDER_{corgi,beagle,npc_cooper}_*` sheets and imports deleted; `sheets.json` rewired
- `assets/props/prop_table_dining.png`, `prop_table_coffee.png` (+ `.import`); `assets/tiles/art_tileset.gd` (six props cells, a `cell:X,Y` mode, six table pieces moved to the props atlas)
- `assets/emotes/*.png` (six, 12×12), `emotes.json` note
- `CREDITS.md`, `assets/credits/credits.txt`
- tests: `tests/art/` only (new: `test_dog_peek`, `test_breed_sheets`, `test_tables`, `test_emote_balloons`; updated: `test_dog_visual`, `test_retriever_sheets`, `test_credits_panel`)
- docs: `docs/lanes/art.md`, `DECISIONS.md` (D-140..D-143, `planned`), `OPEN_QUESTIONS.md` (OQ-D23/24/25/31 resolved, OQ-D80 added), `DEV_STATUS.md`, `visual-direction.md`, `docs/features/art-completion/`

No change to `scripts/`, `scripts/core/`, puppy, encounter or npc paths, no `breeds.json` field, no sprite-size, pose or data contract change, no `project.godot` edit.

## How to run
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .` (run `--headless --path . --import` once first).
- Suite in the bounded groups of CLAUDE.md. Boot smoke: `--headless --path . --quit-after 300`.
- Captures (real window, never `--headless`): see `docs/workflow/seeing-the-game.md`; the lane's probes and review images are in `~/dev/puppy-companion-art-work/art-completion/` (`tools/`, `cap/`, `review/`).

## Expected behavior
- Walking down with the puppy behind you: when it stops on the cell above your feet its picture slides 12 px to the side (east by default) so its face and body show beside your head; it eases back when you move on. Worst frame 0.66 of the puppy visible, 0.93 at rest (was 0.00). Cooper (`z_index` 1) is left alone, as the design says. The balloon follows the dog's picture.
- Every breed (Corgi, Beagle, Retriever) and Cooper has its own silhouette and the six poses (the two furs of a breed share one drawing in two colour sets); only an unknown fur shows the labelled Shiba fallback.
- The coffee table on the rug and the dining table have a lighter top with a book and mug, or a runner and fruit bowl.
- The dog's balloon is smaller (12×12), centred above its head.

## Test plan
- Automated, after merging `main` (npc-m3): art group with the new tests green, puppy 487, npc 496, core and the rest 940 (art included), encounter 412 (alone); boot smoke 0 ERROR.
- Evidence from the running game (movie mode, frames checked with `frame_check.gd`): the OQ-D31 measurements on honey wood, rug, grass, paving and road in all four directions, the homecoming and the encounter scene; the five furs on five surfaces; Cooper beside Emma; the rooms at 2×; balloons beside the dog and the player at 3×.
- Manual check worth the owner's eyes: the new breeds' look (approval of their design is the owner's, as for the Retriever at G3), the table tops, the balloon glyphs.

## Known risks
- `DogVisual` now reads its siblings every frame (a few rect tests); the peek relies on the movers' target cells and `z_index`.
- A bubble put on the puppy would cover the balloon's body (no such bubble exists in play); fixing it would be a core `ui.gd` change.
- The Beagle's tricolor saddle and the dark Corgi are the lowest-contrast dogs on the road (they read by outline).

## Open questions
- OQ-D80: may a shipped game keep the labelled fallback placeholder (spec 06 §2.8)? Assumed yes (D-141).
- OQ-D81: Cooper is painted over Emma's face when he stands on the cell above her (his `z_index` 1); art-completion leaves him alone per the design. A one-clause slide is available if the owner wants it.
- D-140..D-143 are `planned`; flip to `active` at merge.
