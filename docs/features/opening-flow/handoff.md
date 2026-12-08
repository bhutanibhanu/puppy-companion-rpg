# Feature Handoff: opening-flow

Plan alignment: mvp-plan @ 5efcb7c · serves AC-1, AC-2, AC-3, AC-4 · beats 1 · pending: none (PD-1 accepted, spec 10)

## Goal

Replace the debug quick-start with the real beginning of the game: main menu, character and puppy creation (the temperament drawn once, spec 08), the "just adopted" intro, the first meeting, feeding, the leash (clipped on, spec 09), the front-door gate and the outing-goal line, with the Credits entries, a pause menu that really pauses, and a puppy that is never hidden behind the player at the start.

## Files changed

About 92 files, +7200 / -27 against `main` (bd10535, which already holds exports-e1, PR #14, merged into the lane), of which about 2/3 are tests. The ones that matter:

- **New, this lane's paths:** `scripts/menus/` (15 scripts: `opening_flow.gd`, `new_game.gd`, `creation_state.gd`, `creation_screen.gd`, `character_screen.gd`, `puppy_screen.gd`, `title_screen.gd`, `preview.gd`, `menu_list.gd`, `menu_style.gd`, `first_spawn.gd`, `first_meeting.gd`, `home_progress.gd`, `home_gates.gd`, `pause_menu.gd`), `tests/opening/` (20 files, 159 tests), `tests/fixtures/opening/house_other_entries.json`, `data/dialogue/opening.json`, `docs/lanes/opening.md`, `docs/features/opening-flow/`.
- **Listed contract changes (lanes.md §6):** `scripts/core/main.gd` (+112: start modes, `ui`, `game_started`, `get_opening()`), `tests/core/test_main_boot.gd` (+1), `data/dialogue/house.json` (the `house.leash` wording only), `tests/dialogue/test_content_house.gd` (the leash wording test), `tests/world/test_walk_content.gd` (the id count ignores `opening.json`).
- **Integrator-owned, listed:** `docs/workflow/export-check.sh` (one token: `tests/opening/` in a suite group, required by exports-e1's `test_export_presets.gd`), reviewed by both reviewers on the whole lane diff (`qa.md`).
- **Docs:** `docs/DECISIONS.md` (D-083 to D-089, A-032 to A-036), `docs/OPEN_QUESTIONS.md` (OQ-D29, OQ-D30; OQ-D22 resolved), `docs/workflow/lanes.md` §10, `docs/technical-design.md` §3, `docs/DEV_STATUS.md`.

## How to run

```
# One-time per worktree
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
# The real game (opens the title; New Game starts the opening)
/Applications/Godot.app/Contents/MacOS/Godot --path .
# The old straight-into-the-house start (debugging): add  -- --quick-start     The F3 overlay in the normal game: -- --debug-overlay
# The suite, one directory group at a time, accepted only when passed == discovered (never trust "0 passed")
python3 -I docs/features/opening-flow/verify_groups.py            # all nine groups, about 3 minutes
python3 -I docs/features/opening-flow/verify_groups.py opening    # this lane, about 15 s
# Boot smoke
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
```

## Expected behavior

- Title: New Game, Continue (greyed), Credits, Quit. No Settings anywhere. Credits opens the art panel from the title and the pause menu, by keyboard, Esc closes.
- Character screen (4 presets, top and bottom colors, name) and puppy screen (3 breeds, 2 furs, name) show the actual sprites. Nothing shows a temperament or a stat.
- The temperament is drawn once, when the puppy screen is confirmed, and never again.
- The house starts with the puppy three cells east, held, visible. Walking to it and pressing E plays `puppy.first_meeting`; afterwards it follows and E reaches the kneel.
- The door gives one hint per approach until the puppy was met, fed and the leash collected; the meeting's hint comes first. A held key never overlaps hints or sticks a lock.
- Collecting the leash clips it on at once (`Leash.attach()` when `house.leash` ends); the goal line ("Let's take {puppy} to the park") plays once, after the attachment.
- Esc in play pauses the whole tree (NPCs, the puppy, its timers) and restores the pause state it found.

## Test plan

- **Automated (159 in `tests/opening/`, 2090 in all nine groups, each group's passed count equals the `func test_` count found on disk):** start modes, `NewGame` and the single draw, menus and screens on real key events, `FirstSpawn`, the first meeting and its cleanup on interruption, the gate with real held movement, the pause menu freezing NPCs and the puppy, Credits, the sprite previews, `Leash.attach()` and the goal line after it, and the full keyboard-driven opening for each temperament with the leash collected last and first.
- **Boot smoke:** exit 0, zero `ERROR` lines, in the real MENU mode.
- **Manual / visual:** two movie-mode captures (`visual-check.md`, sections 1 and 2). Not checked: 16:10 and fullscreen (art's, OQ-D26), real keyboard layouts other than the project's mapped keys, a human reading the dev-draft wording (spec 01 §8).

## Known risks

- `scripts/core/main.gd` changed its boot: `booted` now means "boot wiring done" (MENU: the title is up, nothing loaded) and `game_started` means "the player can act". Other lanes' code that waited on `booted` for a loaded world must wait on `game_started`. QUICK (tests, debugging) is unchanged and `AUTO` resolves to QUICK under the test runner (verified).
- The gate pushes its lock on `Events.player_moved` before the doors exist; it depends on installing before the first `go_to`.
- The flow holds the puppy until the meeting ends and only releases a hold it recorded taking. The dog's API cannot tell another caller's hold from its own, so nothing more is claimed.
- The creation previews fall back to a flat swatch only when the art was not imported.

## Open questions

- OQ-D29: returning to the title after the end card needs a core teardown (owner: the integrator, consumer: day-flow). Not built.
- OQ-D30: audio-m1 adds Settings to the title and the pause menu with the sliders.
- The wording of `opening.json`, the clip-on `house.leash` line and the menu copy are dev drafts for the design team (A-033).
