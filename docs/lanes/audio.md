# Audio lane notes

Running notes for the audio lane (`assets/audio/`, `scripts/audio/`, `data/audio/`, `tests/audio/`, `default_bus_layout.tres`, and the audio rows of `CREDITS.md`). Append, don't rewrite (lanes.md §7). Decisions live in `docs/DECISIONS.md`; this file points at them. Milestone: `audio-m1` (`docs/features/audio-m1/`).

## Reserved ids (owner, 2026-12-08)

DECISIONS **D-100 to D-109**, assumptions **A-042 to A-049**, open questions **OQ-D41 to OQ-D49**. This lane takes the next free id in each range when it records a row. Unused ids stay unused.

## Rules this lane follows

- No fifth autoload (D-004): the `AudioDirector` node is installed under Main (a listed `main.gd` change).
- Free assets only, a `CREDITS.md` row for every file, and the Credits panel text (`assets/credits/credits.txt`) must stay true (tests in `tests/audio/` and art's `tests/art/`).
- No gameplay reward, distress or failure sound from initialization, loading, a session reset, a decline, an end, a request for space or any encounter outcome (design 3.7).
- Listening quality is unverified: every audio check in this lane is a measurement of files, state or levels, not listening.

## For day-flow (return to the title, OQ-D29)

- The audio side needs nothing from day-flow beyond showing the title through `OpeningFlow.show_title()`: that emits the additive signal `OpeningFlow.title_shown`, and the `AudioDirector` then disarms gameplay sounds, goes back to the home loop and re-arms on the next `Main.game_started`.
- `AudioDirector.reset_session()` is public and idempotent. Calling it from a teardown is allowed and optional.
- A second New Game adds **no** connection (every connection is made once, guarded with `is_connected`).
- `main.gd`: the audio lines (`_install_audio()` between `_install_encounters()` and `_install_opening()`, and one hand-over line in `_install_opening()`) sit beside day-flow's `_install_day()`. Whoever merges second keeps both. `export-check.sh`'s `GROUPS_LIST` must keep both `tests/day/` and `tests/audio/`.

## Follow-ups (not in audio-m1)

- **Delete `<repo>/.playwright-mcp/`** in the `puppy-companion-rpg-audio-m1` worktree after the lane. The browser downloads and snapshots from the sourcing session are there, untracked and never staged. The deletion command was refused by the auto-mode rules and the owner said to leave it; no other deletion route was tried. The verified downloads were also kept in a scratch directory outside the repo.
- An owner listening pass (loudness balance, the two loops together, whether footsteps are tiring).
- Dog barks (omitted by the owner's decision), a separate title theme, ducking music under dialogue, a lower-bitrate re-encode for the Web build.

## Contract changes made by audio-m1 (D-104; none touches `scripts/core/` except Main)

All additive. Nothing existing changed its behavior or signal.

- `scripts/core/main.gd`: `_install_audio()` (between `_install_encounters()` and `_install_opening()`), `get_audio_director()`, `audio_settings_path` (a test hook, empty = default), one line in `_install_opening()` handing the flow over (`bind_opening`, `audio`), header text. Install order is now `WindowFit.fit` → dialogue → npcs → encounters → **audio** → opening / first `go_to`.
- `scripts/menus/menu_list.gd`: signal `moved(id)`, emitted only when a key really changed the cursor.
- `scripts/menus/opening_flow.gd`: signal `title_shown` (every time the title is shown), property `audio`, `open_settings(source)`, `get_settings_panel()`.
- `scripts/menus/title_screen.gd`: **Settings** between Continue and Credits, signal `settings_chosen`. `scripts/menus/pause_menu.gd`: **Settings** between Resume and Credits, signal `settings_requested`.
- Opening tests updated for the new entry: `test_title_screen.gd`, `test_pause_menu.gd`, `test_credits_entries.gd`, `test_opening_flow.gd`.
- `docs/workflow/export-check.sh`: `tests/audio/` appended to the last group of `GROUPS_LIST`; the pack/source probe diff now includes the `AUDIO` line. `docs/workflow/export_probe.gd`: an `audio` stage.

Paste-ready lines for `docs/workflow/lanes.md` §10 (Core API summary), to add when the integrator merges:

```
Main.get_audio_director() -> AudioDirector (null before _ready). Main._install_audio() runs after _install_encounters() and before _install_opening().
Main.audio_settings_path: String (tests only; "" = user://settings.cfg).
OpeningFlow.title_shown (signal); OpeningFlow.open_settings(source: "title"|"pause") -> bool; OpeningFlow.audio (the AudioDirector).
MenuList.moved(id) (signal). TitleScreen.settings_chosen, PauseMenu.settings_requested (signals).
AudioDirector: get_level(channel) / set_level(channel, level) with channel "music" | "sfx"; reset_session(); bind_main(main); bind_opening(flow).
```

## Measured, not listened

Every number is in `docs/features/audio-m1/measurements.md`: file levels and a worst-case mix, loop seams and playback wrap, pack sizes, and a Chromium run of the Web build (AudioContext state, bus read-back after each key, output RMS at several levels, footsteps at the output, console). None of it says the audio sounds good. The owner's listening pass is OQ-D41.

## Follow-ups (updated at the end of the lane)

- OQ-D41 listening pass, OQ-D42 Web pack size (79% audio, lower bitrate), OQ-D43 one page error after a test-browser reload, OQ-D44 the untracked `.playwright-mcp/` folder.
- Not covered in a browser: the outside music, the crossfade, the door, `good` and `encounter_done` in the Web build, and Safari or Firefox.
- When day-flow adds return-to-title: show the title through `OpeningFlow.show_title()` and the audio resets by itself (above).

## Status after merge (2026-12-08)

**Merged to `main`: PR #17, merge commit `03897c1`** (the owner's explicit OK). Verified on merged `main` after the import step: the ten groups by discovery count, **2223 passed, 0 failed** (art 164, audio 133, core 189, dialogue 107, encounter 420, integration 2, npc 400, opening 159, puppy 487, world 162), boot smoke exit 0 with no `ERROR` lines. The pre-merge `export-check.sh` on the branch was PASS. D-100 to D-105 are `active`; A-042 to A-044 stand as recorded assumptions; OQ-D30 is resolved; OQ-D41 to OQ-D44 are open.

**Next calls for other lanes**
- **day-flow:** return to the title through `OpeningFlow.show_title()`; the audio resets by itself (`title_shown`). Your `main.gd` and `export-check.sh` edits merge on top of `_install_audio()` and the `tests/audio/` group entry: keep both.
- **owner:** the listening pass (OQ-D41), and delete the untracked `.playwright-mcp/` in the audio worktree or add it to `.gitignore` (OQ-D44).
- **integrator / lanes.md:** the paste-ready §10 lines are in "Contract changes" above and have not been pasted into `lanes.md` (only a planning chat or the integrator edits it).
