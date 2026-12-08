# Progress: audio-m1

_Plan generated 2026-12-08 from design.md (checkpoint 1 approved, §0; the owner also approved starting the build without a second checkpoint) · 13 tasks · milestone mode_

Plan alignment: mvp-plan @ 275bf29 · serves AC-12, AC-13 · beats 1–5 · pending: none

## Task list
- [x] T1 (85701f9) — Lane notes, id reservations and the shared-edit rules (`docs/lanes/audio.md`, planned rows D-100.., A-042.., OQ-D41..)
- [x] T2 (c423a2c) — Import the 15 audio files (`assets/audio/`), `.ogg.import` with loop on the music, `CREDITS.md` rows, `credits.txt` paragraph, credits tests
- [x] T3 (3bad2e8) — `default_bus_layout.tres` and `AudioLevels` (pure level to dB, apply, persistence), with tests
- [x] T4 (1a506d5) — `data/audio/audio.json`, `AudioCatalog` (D-027 loader), `MusicRules`, `SfxRules` (guards), with tests (the loop seam moved to T10: GDScript cannot decode PCM from an Ogg stream, so it is measured with ffmpeg)
- [x] T5 (f13e238) — `AudioDirector`: music and crossfade, cue and step voices, guards, session reset, play log, with tests
- [x] T6 — Wiring: `Main._install_audio()` and `get_audio_director()`, `MenuList.moved`, `OpeningFlow.title_shown` and `bind_opening`, tests (listed changes)
- [x] T7 (4c24685, 26fd227; `export-check.sh` PASS, measurements in `measurements.md`) — Exports for the first half: `tests/audio/` in `GROUPS_LIST`, the probe's `audio` stage, `export-check.sh` run, `export_presets.cfg` decision from the pack
- [ ] T8 — Phase boundary: fetch and merge `origin/main`, re-read changed planning docs, keep every lane's `main.gd` and `GROUPS_LIST` edits, suite and boot smoke
- [x] T9 (T8 was a no-op: `origin/main` stayed at `275bf29`) — **Settings last:** `VolumePanel`, persistence wiring, the Settings entry on the title and the pause menu, `OpeningFlow.open_settings`, with tests
- [x] T10 (05483b3, de58277) — Measured audio checks: clipping (files and an offline worst-case mix), loop and playback state, volume controls
- [x] T11 (de58277; the final `export-check.sh` run is recorded in measurements.md) — Web and macOS verification: the browser run (AudioContext state, console, bus read-back, pack size), the final `export-check.sh`, a movie-mode capture of the Settings panel
- [x] T12 — Sync docs: DECISIONS, OPEN_QUESTIONS, assumptions, `DEV_STATUS.md`, `technical-design.md` row, `docs/lanes/audio.md` (contract changes, day-flow note, follow-ups including the `.playwright-mcp/` cleanup)
- [ ] T13 (handoff written, QA next) — Handoff, QA (verifier and Codex), at most 2 fix rounds, `/ship` (PR opened, **not merged**)

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Rules for every task (from CLAUDE.md, design.md and the owner's 2026-12-08 instructions)

- **Paths:** only the paths in design §4. A change outside them, or to `project.godot`, `docs/mvp-plan.md`, `docs/specs/`, `GAME_DESIGN.md`, stops the task and is reported.
- **Commit:** one commit per verified task, `git add` of **named paths only** (never `-A` or `.`). **`.playwright-mcp/` stays untracked and unstaged** (it holds the browser's downloads; its deletion was refused by the auto-mode rules and the owner said to leave it: no other deletion route is tried, cleanup is a follow-up). `builds/`, `.godot/`, scratch and credentials are never staged. The message ends with the attribution line. The gitleaks hook runs; if it fires, stop. Never `--no-verify`.
- **Suite before every commit:** `python3 -I docs/features/opening-flow/verify_groups.py [group ...]` (each group a real process under the 120 s alarm, passed count equals the discovered `func test_` count, exit 142 is a failure). Run only the groups the task can affect while building, and **all groups** at T8, T11 and before `/ship`. The encounter group (about 100 s) runs alone. The boot smoke runs when scenes or boot code change (T6, T8, T9, T11).
- **No gameplay reward, distress or failure sound from initialization, loading, a session reset, a decline, an end, a request for space or any encounter outcome** (design 3.7). A change that weakens a guard needs a test first.
- **Tests:** `tests/audio/test_*.gd` extending `res://tests/test_case.gd`; fresh `preload(...).new()` instances of `SceneRouter` and `UI` injected, the autoloads left idle; `GameState` restored after a test that changes it; every `await` has a budget; a key press in a UI test sends the key-up too. The ids reserved for this lane are D-100 to D-109, A-042 to A-049 and OQ-D41 to OQ-D49.
- **Shared edits:** re-read `main.gd`, `opening_flow.gd` and `export-check.sh` from `origin/main` before touching them; keep other lanes' lines (day-flow's `_install_day()` and `tests/day/`, npc-m3's) when merging.
- **Honest reporting:** a check is "measured" (file, state, level) or "listened". Nothing here is listened to. Say which it is in every note.

## T1 — Lane notes and ids
Create `docs/lanes/audio.md` (what the lane owns, the published interface: `AudioDirector`, `reset_session()`, `title_shown`, `MenuList.moved`, the catalog; a "For day-flow" note: calling `reset_session()` is optional because `title_shown` does it, a second New Game adds no connection, keep both lanes' `main.gd` lines; the `.playwright-mcp/` follow-up). Add `planned (audio-m1)` rows D-100.. (assets and sources, the guard table, the step and cue voices, the settings file, the Main wiring) as each decision is built, not up front; this task adds only the notes file and the reserved-range sentence.
**Done when:** the file exists, the reserved ranges are stated, nothing else changed. Tests: none (docs).

## T2 — Import the audio files and credit them
Copy the 15 files from the scratch directory (`/private/tmp/claude-501/s/955791447881/scratchpad/audio-dl/`) to `assets/audio/music/` and `assets/audio/sfx/` under the design's ids (OGG bytes unchanged, checked by sha256 against the downloaded originals, recorded in `docs/lanes/audio.md`). Run the import step. Commit each `.ogg.import`; set `edit/loop=true` on the two music files (a `.import` edit, then re-import). Add 15 rows and an "Audio" section to `CREDITS.md` (author, source URL, licence, version, files, "renamed only", "Credited in game: Credits panel"), and an "Audio" paragraph to `assets/credits/credits.txt` (Kenney, MintoDog; CC0, credit not required, given anyway).
**Done when:** `tests/audio/test_audio_credits.gd` passes (every audio file has a row, every row a file, `credits.txt` names each author) and art's `test_assets_credits.gd` and `test_credits_panel.gd` still pass. Tests: those three.

## T3 — Buses and levels
`default_bus_layout.tres` (Master, Music, SFX with sends, no effects). `scripts/audio/audio_levels.gd`: `db_for(level)`, `apply`, `load`, `save`, injectable path, errors in `get_errors()`.
**Done when:** `tests/audio/test_buses.gd` and `test_audio_levels.gd` pass: the layout file has exactly the three buses with the right sends and no effects; levels 0 (mute), 1, 7, 10 map as designed and are monotonic; `apply` moves only the named bus; a round trip through a temp path; missing, empty and corrupt files give defaults and a message. The `.uid` files are committed.

## T4 — Catalog and rules
`data/audio/audio.json`, `audio_catalog.gd`, `music_rules.gd`, `sfx_rules.gd` with `may_play`. The 3.7 guard table is a pure function of a context dictionary (armed, paused, locks, encounter active, seconds since an encounter completed, seconds since the last `good`).
**Done when:** `test_audio_catalog.gd` (the shipped file loads clean, every path loads as a stream, music loops, effects under 1 s, bad records rejected with a message naming file and record, the valid part kept), `test_music_rules.gd`, `test_sfx_rules.gd` (one test per row of the guard table, stress and energy and decreases silent) pass; the shipped music streams are checked to loop (`loop` true, offset 0) in the catalog test. Randomness is injected, never inside the rules.

## T5 — The director
`scripts/audio/audio_director.gd`: two music players with a 1.2 s crossfade, four cue voices, two step voices (steps never take a cue voice, a cue may take a step voice), `PROCESS_MODE_ALWAYS`, the armed flag, `reset_session()`, `bind_opening()`, `bind_main()`, the bounded play log, signals connected once with `is_connected` guards and undone in `_exit_tree`. No input read, no lock.
**Done when:** `test_audio_director.gd` and `test_audio_guards.gd` pass: the music sequence home, outside, home with one track at a time and no restart; step and cue voice bounds; **initialization** (`new_game`, `from_dict`, a puppy swap, stats set before `game_started`) gives an empty play log; **session reset** and **a second New Game** (connection counts unchanged, one sound per event); **all five encounter outcomes** through the real `encounter_completed` with their real stat deltas give exactly one `encounter_done` and no `good`; a decline gives nothing else; **pause** drops gameplay sounds, keeps music and menu sounds; no input lock held; connections undone on exit.

## T6 — Wiring (listed changes)
`scripts/core/main.gd`: `_install_audio()` after `_install_encounters()` and before `_install_opening()`, `get_audio_director()`, one line in `_install_opening()` calling `bind_opening`, header comment. `scripts/menus/menu_list.gd`: additive `moved(id)`. `scripts/menus/opening_flow.gd`: additive `title_shown`, emitted by `show_title()`. One added test in `tests/core/test_main_boot.gd`'s style (in `tests/audio/` if an existing file would need an edit); no existing assertion changes.
**Done when:** `test_main_audio.gd` (QUICK has one director and the install order is kept; MENU starts the home loop under the title and `title_shown` and `game_started` drive the armed state), `test_menu_sounds.gd` (a real cursor move with key down and up emits `moved` and plays `menu_move`; construction emits nothing; confirm and cancel play their sounds), the existing `tests/core/`, `tests/opening/` groups and the boot smoke are green.

## T7 — Exports, first half
Add `tests/audio/` to a group of `GROUPS_LIST` in `docs/workflow/export-check.sh` (token only; keep `tests/day/` if it is there). Add the `audio` stage to `docs/workflow/export_probe.gd` (every `.ogg` resource loads from the pack with a length, the catalog loads with empty errors, bus names read back). Run `export-check.sh <repo> <new scratch dir> feat/audio-m1` from the committed branch. Decide `export_presets.cfg` from the pack: no filter change unless the probe finds a file missing.
**Done when:** `PASS`, every group ran more than zero tests, both packs hold the audio files and `audio.json`, the probe's `AUDIO` line is equal for the source tree and both packs, and `tests/core/test_export_presets.gd` is green. The measured pack sizes are recorded in `docs/features/audio-m1/measurements.md`.

## T8 — Phase boundary: merge main
`git fetch origin`, `git diff --stat 275bf29 origin/main -- docs/mvp-plan.md docs/specs docs/workflow/lanes.md CLAUDE.md docs/GAME_DESIGN.md`; reread what changed and update the alignment sha. Merge `origin/main`; keep every lane's lines in `main.gd` and `GROUPS_LIST`; re-run the import step; all groups and the boot smoke.
**Done when:** the tree is clean after the merge commit, all groups pass with counts equal to the discovered tests, and the boot smoke has zero `ERROR` lines. If main brought nothing, say so and still run the groups.

## T9 — Settings, last
`scripts/audio/volume_panel.gd` (two rows, Left/Right steps, `menu_move` on the SFX row, the lock `settings`, `PROCESS_MODE_ALWAYS`, keyboard handed back), loading the saved levels at director start and saving on change. `title_screen.gd` Settings entry and `settings_chosen`; `pause_menu.gd` Settings entry and `settings_requested`; `opening_flow.gd` `open_settings(source)` and the signal wiring; update the opening tests that count entries.
**Done when:** `test_volume_panel.gd` (levels and buses move, persistence to an injected path, the lock held and released exactly once, Esc returns the keyboard, works while the tree is paused) and the updated `tests/opening/` tests pass; the title and the pause menu list Settings; the existing Credits behavior is unchanged; the boot smoke is clean; a movie-mode capture of the panel (evidence outside the repo).

## T10 — Measured audio checks
`ffmpeg volumedetect`/`astats` on every shipped file; an offline worst-case mix (one music loop at its default level, a cue and two step voices at their `volume_db`, through the default slider levels) with the summed peak; adjust `volume_db` in `audio.json` if the sum is above -1 dBFS; playback position advancing and wrapping on the music player (headless dummy driver); runtime bus peak from `AudioServer` if the driver reports one. Record raw numbers and commands in `measurements.md`.
**Done when:** the numbers are recorded, the worst-case peak is below 0 dBFS with the margin stated, and the report says these are measured file and mix levels, not listening.

## T11 — Web and macOS verification
Export both presets; serve `builds/web` locally; with the Playwright browser: wrap `AudioContext` before load, press a key past the title, record the context state and `currentTime` over a few seconds, read the console (zero errors), read the director's log line, change both sliders with real keys and read the bus volumes back, and record the pack and memory sizes. Run `export-check.sh` again on the final commit. Report **what was measured and that nothing was heard**. `.playwright-mcp/` is not touched.
**Done when:** `PASS`, the Web run's numbers are in `measurements.md`, and any failure (context suspended, bus volume ineffective in Sample mode) is reported as a finding with the next step, not hidden. A finding that needs a design change stops the lane and asks.

## T12 — Sync docs
`DECISIONS.md` rows D-100.. (`planned (audio-m1)`), `OPEN_QUESTIONS.md` OQ-D41.. (open points: listening pass, barks, ducking, Web bitrate), assumptions A-042.., `DEV_STATUS.md` row, `technical-design.md` §3 row, `docs/lanes/audio.md` (contract changes list, paste-ready lines for `lanes.md` §10, the day-flow note, the follow-ups and the `.playwright-mcp/` cleanup).
**Done when:** the four sync docs reflect the milestone and the lane notes list every shared change.

## T13 — Handoff, QA, ship
`handoff.md`, then the verifier (Sonnet subagent) and Codex in parallel, one initial review of the whole lane diff; the shared edits (`main.gd`, `menu_list.gd`, `opening_flow.gd`, the menus, `export-check.sh`, `export_probe.gd`, `credits.txt`) make any fix touching them a whole-diff re-review. At most 2 fix rounds, then stop and ask. On SHIP with no blockers: `/ship` opens the PR with the plan alignment line, the contract changes, the measured-versus-listened statement and the follow-ups. **Do not merge.**
