# Feature Handoff: art-pass-1 (PR 2 of 2: art integration)

Plan alignment: mvp-plan @ d2f5aac · serves AC-11, AC-12, AC-13 · beats 1–5 (the art for every beat) · pending: the export check (exports-e1); PD-1 (2× indoor framing) accepted by the owner 2026-12-07, real 16:10 unverified

## Goal
Put real, credited art into the first outing without changing how the game plays: tiles, people, the Retriever, emotes, the Monogram 16 UI, a Credits panel, the draft props and sofa, and the PD-1 2× indoor trial, behind the shared interfaces the other lanes published. PR 1 (#8, the import proof) is merged.

## Files changed
Run `git diff --stat origin/main...HEAD`. By area:
- **Art-owned:** `assets/` (tiles, props, characters, dogs, emotes, frames, credits, ui, actors, `.import` and `.uid` files), `tests/art/`, `tests/fixtures/art/`, `CREDITS.md`.
- **Shared, additive, listed in `docs/lanes/art.md` ("PR 2 summary"):** the three actor scenes, `world_map.gd` (+2 lines), `scene_router.gd`, `ui.gd`, `dialogue_box.gd` and `.tscn`, `data/scenes.json`, and five other-lane tests edited for the framed house or the retired graybox cue.
- **Docs:** `docs/lanes/art.md` (the full record per task), `docs/DECISIONS.md` (D-061, D-062, D-069, D-073, `planned`), `docs/OPEN_QUESTIONS.md`, `docs/visual-direction.md`, `docs/DEV_STATUS.md`, `docs/features/art-pass-1/`.

## How to run
```
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import      # once per clone or worktree
# the suite, by directory group, each under the 120 s alarm (never raised): tests/art/ core/ dialogue/ encounter/ integration/ npc/ puppy/ world/
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- tests/<directory>/
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
/Applications/Godot.app/Contents/MacOS/Godot --path .          # play: the house starts at 2×, the trial on
```
To turn the 2× trial off: set `house.zoom` to `1` in `data/scenes.json` (the backdrop stays).

## Expected behavior
- The home, the street and the park draw with art; the player, Emma (and Mrs. Wilson when npc-m3 adds her), the Retriever and the five discovery animals show real sprites; no table or block under a discovery animal; collision and markers are exactly as before.
- The puppy stands, sits and lies down with distinct art, shows balloons for happy and sleepy, rests a little toward the bed, and the outdoor leash line is visible; the graybox `PoseCue` is off for real art.
- Dialogue, choices, bubbles and the toast use Monogram 16; in the house a dialogue about something in the lower half of the view appears at the top.
- The Credits panel (`assets/credits/credits_panel.tscn`) opens and closes with Esc and names the true attribution; a test keeps it in step with `CREDITS.md`.

## Test plan
Suite by directory group, art 164, core 170, dialogue 107, encounter 414, integration 2, npc 400, puppy 487, world 162 = 1906 passed, 0 failed; every directory run alone under `perl -e 'alarm 120; exec @ARGV'`, slowest (encounter) 93 s, the rest 0 to 17 s; boot smoke 2.5 s, exit 0, 0 ERROR lines; a fresh clone of the branch passed import (2.0 s) and the whole suite (1898 at that commit) and the boot smoke; `tests/art/` holds the checks for sheets, tiles, resolver, visuals, NPCs, UI font, the Credits panel and the credits cross-check, props, R1 and the framing trial. By hand: the owner's PD-1 in-game check (movement, scrolling, doors, leash, front door, bed, basket and bowl, window and fullscreen, 16:9 and 16:10).

## Known risks
- The export check is **pending exports-e1**; the credits text is read with `FileAccess`, so an export needs `*.txt` under `assets/credits/` and the JSON data files.
- The whole suite in one run takes about 135 s here, over the 120 s alarm in CLAUDE.md (OQ-D16). The alarm is kept: the suite is run by directory, eight groups, the slowest 93 s. Real 16:10 coverage is **unverified** (no 16:10 frame exists).
- Screenshot pipeline: a viewport texture can lag a frame behind; the captures were checked by eye.
- The Retriever, sofa, props and frame are drawn by script and judged by eye; Corgi, Beagle and Cooper are labelled placeholders.

## Open questions
Real 16:10 and fullscreen coverage of the PD-1 framing (PD-1 itself accepted 2026-12-07); the emote balloon size (options in the T16 note); the puppy spawn behind the player; bowl and leash state art (a world hook); table pieces; Corgi and Beagle art; CI and export coverage of the import step (OQ-D3, OQ-D5, OQ-D6).
