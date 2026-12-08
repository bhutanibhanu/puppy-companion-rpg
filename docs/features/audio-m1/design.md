# audio-m1: music, sound effects, Music and SFX buses, volume sliders

Plan alignment: mvp-plan @ 275bf29 · serves AC-12 (volume controls work; art and audio free and credited) and AC-13 (the Web and macOS builds still run from a fresh clone, and audio is active in the single-threaded Web build) · beats 1–5 (music and sound run through the whole outing; the sliders are in the title's Settings and the Esc pause menu) · pending: none (PD-2 never cuts audio)

_Lane: audio. Branch `feat/audio-m1`, worktree `../puppy-companion-rpg-audio-m1`. Status: **approved by the owner (checkpoint 1, 2026-12-08) with the amendments in section 0; building.**_
_Sources read: CLAUDE.md, `mvp-plan.md` (all; row §7 #11, §4 "Audio", §6 "Audio", §0, §9, §10 AC-12 and AC-13), specs 06 (§1, §2), 07, 08, 09, 10, `lanes.md` (the audio row, §3 to §6, §8, §10), `exports.md`, `docs/lanes/art.md` (the import step, the CREDITS conventions, the credits panel), `GAME_DESIGN.md`, `docs/lanes/opening.md` ("Status after merge"), `lane-prompts.md` (audio-m1 prompt and addendum), `scripts/core/main.gd`, `scripts/menus/` (title, pause menu, menu list, opening flow), `data/encounters/emma_cooper/tuning.json`, `tests/art/test_assets_credits.gd`, `tests/core/test_export_presets.gd`, `docs/workflow/export-check.sh`, `assets/credits/credits.txt`, `CREDITS.md`, and (read only) day-flow's committed `design.md` in its own worktree. `origin/main` is `275bf29`: opening-flow (PR #15) is merged, so the menus exist and this worktree already contains them._

## 0. Owner approval and amendments (2026-12-08)

Approved for implementation: the design and the sourced assets; home music under the title and outside music outdoors with the 1.2 s crossfade; quiet footsteps on each step with bounded overlap; persistent Music and SFX levels in `user://settings.cfg`; no barks and no separate title theme. **Listening quality is unverified** (no audio device in this session) and the owner does not want overnight work blocked on it: every check below is a *measured* check of files, state and levels, never a claim that anything sounds good.

| # | Amendment | Applied in |
|---|---|---|
| 1 | **Guard the feedback.** Initialization, loading and session resets never trigger a gameplay reward sound. Declining, ending or requesting space never gets a failure sound. Encounter completion is neutral across every outcome. | 3.7 |
| 2 | **No failure sound exists.** The `uneasy` effect from the first draft is **dropped**: a stat-triggered one cannot be made safe against rule 1, and a distress cue elsewhere would be an unreviewed design call. The slice has **9 effects from 13 files**, plus 2 music files: 15 files. `drop_002` is not imported. | 2, 3.3, 3.7 |
| 3 | **Pause** keeps the music and the menu sounds playing; gameplay sounds (steps, interact, door, `good`, encounter end) stay suspended. | 3.2, 3.7 |
| 4 | **Return to title.** day-flow proposes `Main.return_to_title()` (OQ-D29, not yet approved or merged). The audio lane exposes `AudioDirector.reset_session()` and reacts to a new additive `OpeningFlow.title_shown` signal: back to the home loop and **disarmed**; the next `game_started` re-arms. Every connection is made once and guarded with `is_connected`, so a second New Game adds none. day-flow's side is written in `docs/lanes/audio.md`. | 3.2, 3.7 |
| 5 | **Shared edits are preserved.** `main.gd` gets the audio lines beside day-flow's `_install_day()`, and `export-check.sh`'s `GROUPS_LIST` keeps both `tests/day/` and `tests/audio/`. Whoever merges second keeps both. | 4, 5 |
| 6 | **Reserved ids:** DECISIONS **D-100 to D-109**, assumptions **A-042 to A-049**, open questions **OQ-D41 to OQ-D49**. | 11 |
| 7 | **`.playwright-mcp/` is left alone**, unstaged. No other deletion route is tried and the owner is not asked to clean it overnight. Cleanup is recorded as a follow-up. | 9 |
| 8 | **Verification** covers exports, browser audio activation, loop and playback state, clipping and volume controls. The report separates **measured output** from **actual listening**. | 7 |

## 1. Goal

The outing has a modest, free, credited sound track: **two music loops** (home, outside), **nine sound effects**, **separate Music and SFX buses**, and **two volume sliders** (Music, SFX) reachable from the title's Settings and from the Esc pause menu. Audio must work in the macOS build and in the single-threaded Web build (exports.md §6 says there is "no audio yet" and flags this as the exposed spot).

**Not in this lane:** spoken dialogue, dog barks and whines, a separate title theme, a failure or distress sound anywhere, ambient beds, music that reacts to stats or the encounter, a Master slider, mute-on-focus-loss, positional audio, audio effects on buses (the Web default playback mode, Sample, does not support them: Godot docs, "Exporting for the Web, audio playback"), changes to `project.godot` (never edited), a fifth autoload (D-004), and `docs/mvp-plan.md` (never edited by a lane).

## 2. Assets (sourced and licence-verified 2026-12-08)

All three packs were opened on their source pages with a browser, and each licence was read there and in the pack's own file. Nothing was scripted against itch.io. Downloads went to a scratch directory outside the repo; the browser's own `.playwright-mcp/` folder in the worktree stays untracked (section 9).

| Pack | Author | Source | Licence (verified) | Used |
|---|---|---|---|---|
| Interface Sounds (100 files, released 2020-02-11) | Kenney (www.kenney.nl) | https://kenney.nl/assets/interface-sounds | **CC0 1.0.** The page says "CC0 License" and links the CC0 deed, and the pack's `License.txt` says "License: (Creative Commons Zero, CC0)", "Interface Sounds (1.0)", "Support us by crediting Kenney or www.kenney.nl (this is not mandatory)". | 6 files |
| Impact Sounds (130 files, released 2019-12-19) | Kenney | https://kenney.nl/assets/impact-sounds | **CC0 1.0**, same wording on the page and in `License.txt` ("Impact Sounds (1.0)"). | 7 files |
| Cozy Puzzle In-Game 3, bpm108 (posted 2026-03-26) and Cozy Puzzle In-Game 1, bpm118 (posted 2026-02-05) | MintoDog | https://opengameart.org/content/cozy-puzzle-in-game-3 and https://opengameart.org/content/cozy-puzzle-in-game-1 | **CC0** (the "License(s): CC0" line on each page, linked to the CC0 1.0 deed). Both pages say "This music is loopable", OGG and MP3 offered. | 2 files |

All are credited in `CREDITS.md` anyway (CC0 does not require it, and the owner asked for a row for every file). No CC BY file is used, so the Credits panel's single CC BY group (Frakassets) stays the only one.

**Files** (each is copied unchanged and renamed to a stable id; the OGG is not re-encoded, so "Changes" is "renamed only"):

| Id | Source file | Used for | Length |
|---|---|---|---|
| `music/home_loop.ogg` | `cozy_puzzle_in-game_3_bpm108.ogg` (acoustic guitar, bass, mallet, wind; 108 bpm) | the house, and the title screen | 124.4 s, 4.4 MB |
| `music/outside_loop.ogg` | `cozy_puzzle_in-game_1_bpm118.ogg` (sax, flute, mallets, bossa nova; 118 bpm) | the neighborhood | 130.2 s, 4.0 MB |
| `sfx/menu_move.ogg` | Interface `select_001` | cursor moves in a menu, and a slider step | 0.04 s |
| `sfx/menu_confirm.ogg` | Interface `confirmation_001` | a menu entry chosen | 0.29 s |
| `sfx/menu_back.ogg` | Interface `back_001` | Esc out of a menu or the settings screen | 0.06 s |
| `sfx/interact.ogg` | Interface `click_001` | E on a target | 0.10 s |
| `sfx/good.ogg` | Interface `pluck_001` | a small positive cue when a bond, confidence or social-comfort stat rises (3.7) | 0.10 s |
| `sfx/encounter_done.ogg` | Interface `bong_001` | the Emma and Cooper encounter ends: **the same neutral sound for every outcome** | 0.12 s |
| `sfx/door.ogg` | Impact `impactWood_medium_002` | a door between house and street | 0.33 s |
| `sfx/step_wood_0..2.ogg` | Impact `footstep_wood_000..002` | the player's steps indoors (three variants) | 0.25 s |
| `sfx/step_grass_0..2.ogg` | Impact `footstep_grass_000..002` | the player's steps outdoors (three variants) | 0.67 to 0.78 s |

That is **9 effect ids from 13 files**, plus two music files: **15 files, 8.7 MB**. The macOS and Web packs each grow by about that much; the Web pack is 1.6 MB today (art and data only), so it roughly quintuples. I measure it in the export task and report it, because a Web visitor downloads it before the title appears. The files are chosen by name, length and the pack's own tags, not by ear. The loop seam is checked by a test that compares the waveform at the loop point (6, T3); swapping any file is a data edit.

**Why these.** Kenney is the project's established CC0 source (the tiles and emotes), the packs include footsteps by surface, and their pages and licence files are unambiguous. MintoDog's "cozy" loops are CC0, instrumental, warm and unhurried, which fits a first walk with a puppy. The two pieces differ in tempo and instrumentation, so the change from home to outside is audible. **Rejected:** Kenney "Music Jingles" (jingles, not loops), and any OpenGameArt pack whose page I could not open or whose licence was not CC0 or CC BY. No dog barks (approved: not in this slice).

## 3. Design

### 3.1 Buses

`default_bus_layout.tres` (root, new, in the audio row of lanes.md §3) holds three buses: **Master**, **Music** (send: Master) and **SFX** (send: Master). Godot loads this path by default (`audio/buses/default_bus_layout`), so `project.godot` is not touched. No effects (the Web Sample mode ignores them). Both new buses start at 0 dB; the sliders move them.

### 3.2 The audio node (no fifth autoload)

A single `AudioDirector` Node under Main, in the same pattern as the other directors (`_install_dialogue()`, `_install_npcs()`, `_install_encounters()`):

- `scripts/audio/audio_director.gd` builds its players in code (no `.tscn`): two `AudioStreamPlayer`s for music (a crossfade pair, bus `Music`), a **cue pool of four** `AudioStreamPlayer`s and a **step pool of two** (both bus `SFX`). The two pools are separate (amended at T5): steps use only their own two voices and never take a cue voice, and a cue never cuts a step short, so footsteps cannot drown or displace other sounds. A burst of steps retakes the oldest step voice. It runs `PROCESS_MODE_ALWAYS`, so music keeps playing and the sliders are audible while the pause menu holds the tree paused (D-088).
- It never reads input and holds no input lock. It listens: the `Events` signals `scene_changed`, `player_moved`, `interaction_requested`, `puppy_stat_changed`, `dialogue_started` and `dialogue_ended`; the `EncounterDirector`'s `encounter_completed` (through `Main`); `Main.game_started`; `OpeningFlow.title_shown`; and the `chosen`, `cancelled` and new `moved` signals of every `MenuList` that enters the tree (3.4). Each connection is made once, guarded by `is_connected`, and undone in `_exit_tree`.
- **Main change (a listed contract change, lanes.md §6):** `Main` gains `_install_audio()` and `get_audio_director()`. `_ready()` calls it **after `_install_encounters()` and before `_install_opening()`**, so music can start under the title in MENU mode and the order the other lanes rely on (`WindowFit.fit`, dialogue, npcs, encounters, first `go_to`) is unchanged. `_install_opening()` gains one line that hands the opening flow to the director (`bind_opening`, idempotent). Additive, with a test and the header comment updated. day-flow adds `_install_day()` next to it; the merge keeps both.

### 3.3 Pure rules, data and the catalog

- `scripts/audio/music_rules.gd` (RefCounted, pure): `track_for_scene(scene_id, catalog)` (`house` gives `home`, `neighborhood` gives `outside`, an unknown scene keeps the current track, none yet gives `home`) and the crossfade plan (1.2 s, never restarts the track already playing).
- `scripts/audio/sfx_rules.gd` (RefCounted, pure): `stat_cue(stat, old, new)` (`good` only when `bond`, `confidence` or `social_comfort` rises; `stress` and `energy` never make a sound), the step surface for a scene id, the cooldowns, and `may_play(kind, context)`, the guard table of 3.7.
- `data/audio/audio.json` (the catalog, validated by `scripts/audio/audio_catalog.gd` with the D-027 pattern: validate before any side effect, `push_error` naming file and record, messages in `get_errors()`, skip only the invalid part): `music` (id, path, bus `Music`, `volume_db`, `scenes`), `sfx` (id, `paths`, `volume_db`, `pitch_jitter`, `kind`: `menu` or `gameplay`, `voices`: `cue` or `step`), the cooldowns and the slider defaults. A file that does not exist is a loader error, not a crash, and the director plays nothing for it.
- Randomness (step variant, pitch jitter) comes from an injected `RandomNumberGenerator`, never inside the rules (D-014), so tests pass a seeded one.

### 3.4 Menu hooks (a listed change in the opening lane's `scripts/menus/`)

`MenuList` gets one **additive** signal `moved(id)` (emitted when the cursor changes to a different enabled entry, never on construction). The director connects to every `MenuList` entering the tree (`SceneTree.node_added`), so the title, the pause menu and the settings list get `menu_move`, `menu_confirm` and `menu_back` without any of them calling audio. `OpeningFlow` gets the additive signal `title_shown` (emitted by `show_title()` after the title is up), which is also what day-flow's return to the title will emit through. No menu's existing behavior or signal changes.

### 3.5 Volumes, and the sliders (built last)

- `scripts/audio/audio_levels.gd` (RefCounted): a level is an integer 0 to 10 (`DEFAULT_LEVEL` 7). `db_for(level)`: 0 is mute (-80 dB), 1 to 10 follow a perceptual curve (amplitude is `(level/10)^2`, so level 10 is 0 dB). `apply(bus_name, level)` sets the bus through `AudioServer`, and `load`/`save` use `user://settings.cfg` (a `ConfigFile`, path injectable). A missing or corrupt file gives the defaults and a `get_errors()` message, never a crash. **This is a settings file, not a save game** (spec 07 §1 defers saving the game; owner-approved here).
- `scripts/audio/volume_panel.gd` (a `Control` the menus open, keyboard only, in the menus' own style through `MenuStyle`): two rows, **Music** and **Sound effects**, each as `Music   [#######   ] 7`. Up/Down changes the row, Left/Right changes the level by one (the SFX row plays `menu_move` so the slider is audible), Esc or Enter on **Back** closes it. It holds the input lock `settings`, releases exactly that reason, runs `PROCESS_MODE_ALWAYS` (it opens over the paused tree) and returns the keyboard to the menu that opened it, as art's Credits panel does.
- **The listed change in `scripts/menus/`** (OQ-D30), **done last**, after `origin/main` is merged again: `title_screen.gd` gains **Settings** (between Continue and Credits) and signal `settings_chosen`; `pause_menu.gd` gains **Settings** (between Resume and Credits) and signal `settings_requested`; `opening_flow.gd` adds `open_settings(source)`, the twin of `open_credits(source)`. The opening tests that count menu entries are updated for the new entry.

### 3.6 Behavior (approved)

| # | Behavior |
|---|---|
| a | Music starts when the director is installed in MENU mode (home loop under the title) and on every `scene_changed` (home in the house, outside in the neighborhood; a 1.2 s crossfade; a repeat of the same track never restarts it). The pause menu does not pause or duck the music. |
| b | A step sound plays on every `player_moved`, at about -12 dB with a +-4% pitch variation, on the two step voices. The puppy makes no step sound. |
| c | `good` plays on a rise of bond, confidence or social comfort, with the guards of 3.7. |
| d | The title uses the home loop. There is no separate title theme. |
| e | Slider levels persist in `user://settings.cfg`. |

### 3.7 The guards (owner amendments 1 to 4)

The director is **armed** only between `Main.game_started(ok = true)` and the next `title_shown` or `reset_session()`. Every gameplay sound goes through one function, `SfxRules.may_play(kind, context)`; menu sounds and music do not.

| Rule | Effect |
|---|---|
| Not armed (boot, the title, character and puppy creation, loading, `GameState.new_game()`, `from_dict()`, a puppy swap, a session reset) | **no gameplay sound**: no step, interact, door, `good`, encounter end. A stat set during initialization therefore never plays `good`. |
| `SceneTree.paused` (the pause menu) | gameplay sounds are dropped, **music and menu sounds keep playing** |
| The input lock `scene_transition` is held | no step, interact or `good`. The door sound is played by the `scene_changed` handler itself, once per real change of scene (not for the first arrival). |
| An encounter is active, or an `encounter_completed` was seen in the last 2 s | **no `good`**, so a stat applied by the encounter (calm observation, intervention, decline, overwhelmed, recovered, walking away) never gets a reward or a distress cue. The completion plays **`encounter_done` only**: the same sound for every outcome. |
| Any decline, "end", "ask owner" or "step back" | no sound of its own and no failure sound exists. |
| `good` cooldown 0.6 s | one beat is one sound |
| `stress` or `energy` changes, and stat decreases | never a sound |

`reset_session()` clears the cooldowns and windows, drops the armed flag, stops the step voices, resets the remembered scene and returns the music to the home loop. It is public and idempotent, so day-flow can call it, and `title_shown` calls it too. A second New Game goes `title_shown` then `game_started` again and adds **no** connection (a test counts them).

## 4. Files this lane touches

| Path | Change | Owner |
|---|---|---|
| `assets/audio/music/*.ogg`, `assets/audio/sfx/*.ogg` and their committed `.ogg.import` files | new, 15 files | audio (lanes.md §3) |
| `default_bus_layout.tres` | new | audio |
| `scripts/audio/` (`audio_director.gd`, `audio_catalog.gd`, `music_rules.gd`, `sfx_rules.gd`, `audio_levels.gd`, `volume_panel.gd` and their `.uid` files) | new | audio |
| `data/audio/audio.json` | new | audio |
| `tests/audio/` | new | audio |
| `CREDITS.md` | 15 new rows, an "Audio" section, a header sentence | art's file, **audio rows are this lane's** (lanes.md §3) |
| `assets/credits/credits.txt` | an "Audio" paragraph (Kenney, MintoDog) so the Credits panel stays true | art's file, **listed change** |
| `scripts/core/main.gd` | `_install_audio()`, `get_audio_director()`, one hand-over line in `_install_opening()`, header comment | integrator (core), **listed contract change** |
| `tests/core/test_main_boot.gd` | one added test, no existing assertion edited | integrator, listed |
| `scripts/menus/menu_list.gd`, `opening_flow.gd` | additive `moved` and `title_shown` signals | opening, **listed change** |
| `scripts/menus/title_screen.gd`, `pause_menu.gd`, `opening_flow.gd`, and the opening tests that count menu entries | the Settings entry and `open_settings` (built last) | opening, **listed change** (OQ-D30) |
| `docs/workflow/export-check.sh` | `tests/audio/` added to a group in `GROUPS_LIST` (keeps `tests/day/` if it has landed) | integrator, **listed change** |
| `docs/workflow/export_probe.gd` | an `audio` stage in the style of the `art` stage | integrator, **listed change** |
| `export_presets.cfg` | **no change expected.** `.ogg` is an imported resource (like `.png`), packed without a filter and loaded with `load()`; `data/audio/audio.json` is a `.json`, already in `include_filter`. Verified in T11 against the pack; the filter is edited only if the probe finds a file missing. | integrator |
| `docs/DECISIONS.md` (D-100 to D-109), `docs/OPEN_QUESTIONS.md` (OQ-D41 to OQ-D49), assumptions A-042 to A-049, `docs/DEV_STATUS.md`, `docs/lanes/audio.md` (new), `docs/technical-design.md` §3 row | rows and notes | audio's own rows |

`project.godot`, `docs/mvp-plan.md`, `docs/specs/` and `GAME_DESIGN.md` are not touched.

## 5. Contract changes (lanes.md §6)

1. `Main.get_audio_director()`, `Main._install_audio()` and one hand-over line in `_install_opening()` (core, additive; install order kept; the line next to day-flow's `_install_day()` is kept by whoever merges second).
2. `MenuList.moved(id)`, `OpeningFlow.title_shown` (menus, additive signals).
3. `TitleScreen.settings_chosen`, `PauseMenu.settings_requested`, `OpeningFlow.open_settings(source)` (menus, additive).
4. `assets/credits/credits.txt` Audio paragraph (art's file).
5. `GROUPS_LIST` in `export-check.sh` and an `audio` stage in `export_probe.gd` (integrator's files).

Each is listed in `docs/lanes/audio.md` and in the PR. None renames or removes a name. npc-m3 does not touch menus or `main.gd`'s boot, and day-flow reads `game_started`, which is unchanged.

## 6. Tests (`tests/audio/`, plus the listed core and menu tests)

Matched to the change (mvp-plan §9): data and logic get unit tests, the node and the menus get scene tests, and the export gets the real check. The director keeps a bounded **play log** (the last 32 `{id, voice, bus}`), which is what the tests assert on.

- **Catalog:** the shipped `audio.json` loads with empty `get_errors()`, every path exists and loads as an `AudioStream`, every music stream loops, every effect is under 1 s, and bad records (a missing file, a bad bus, a negative duration, duplicate ids) are rejected with a message naming file and record while the valid part still loads.
- **Music rules:** scene to track for every registered scene, unknown scene keeps the track, the same track is never restarted, the crossfade plan.
- **SFX rules and guards:** each row of the 3.7 table as a unit test (unarmed, paused, `scene_transition`, encounter active, 2 s window, cooldown, stress and energy and decreases are silent), the step surface per scene, seeded variant choice.
- **Levels:** level to dB for 0, 1, 7, 10, monotonic, mute at 0; `apply` moves exactly the named bus; save and load round trip through an injected path; a missing, empty and corrupt file give defaults with a message.
- **Buses:** `default_bus_layout.tres` has Master, Music and SFX with the right sends and no effects (read from the file, since `project.godot` is not edited).
- **Director (scene tests):** a fresh `Main` in QUICK mode has one director; `scene_changed` house, neighborhood, house plays home, outside, home with one track at a time and no restart on a repeat; a step plays one effect on a step voice; four steps in one frame never use a cue voice and never exceed two voices; a cue arriving while both step voices run still plays; **initialization**: `GameState.new_game()`, `from_dict()`, a puppy swap and stat changes before `game_started` produce an empty play log; **session reset**: `title_shown` goes disarmed and home, and `game_started` re-arms; **a second New Game** leaves the same number of connections on every signal and produces one sound per event; **every encounter outcome** (all five S1 outcomes through the real `encounter_completed` signal with their real stat deltas) plays exactly one `encounter_done` and zero `good`; a decline produces no sound beyond that; **pause**: gameplay sounds are dropped while `SceneTree.paused`, menu sounds and music continue; the director holds no input lock; all connections are undone when it leaves the tree.
- **Menus:** `MenuList.moved` is emitted for a real cursor move (key down and key up sent, as the opening notes require) and not on construction; the title and the pause menu list **Settings**; choosing it opens the panel and Esc returns the keyboard to the menu; the panel changes the Music and SFX buses and persists them; it holds and releases exactly the `settings` lock; opened from the pause menu it works while the tree is paused.
- **Credits:** every file under `assets/audio/` has a row in `CREDITS.md` and every audio row names an existing file (art's test excludes `assets/audio/`, so this lane adds the direction it skips), and `credits.txt` names every author in those rows.
- **Loop seam (amended at T4):** GDScript cannot decode PCM from an Ogg stream, so the waveform at the loop point is **measured with ffmpeg in T10** (first and last 50 ms: the largest sample step across the seam against the file's own largest step), not asserted in a test. The test checks that each music stream loops (`loop` true, offset 0). If a seam is audible in the numbers, the fix is a short crossfade at the loop point in the director.
- **Not a test, a measurement (T11/T12):** audio active in the Web build, peak levels and clipping.

## 7. Verification (what is measured, what is listened to)

| Check | How | Kind |
|---|---|---|
| Full suite in bounded groups, `test_export_presets` | `verify_groups.py` (count equals discovered tests) | measured |
| Boot smoke | exit 0, zero `ERROR` lines | measured |
| Packed files and loading | `export-check.sh <repo> <scratch> feat/audio-m1` (about 3 min): the PCK probe lists the `.ogg` resources and `audio.json` in both packs; the new `audio` stage loads each stream from the pack and reads `get_length()` and the loop flag; macOS exported-app headless boot with zero `ERROR` lines | measured |
| Web audio activation | the Playwright browser serving `builds/web`; a script wraps `AudioContext` before the page loads and records every context's `state` and `currentTime` after the first key press; console messages (zero errors); the director's one start-up log line for the first track; the bus volumes read back | measured state: **the context runs and time advances**. This is not proof of audible sound. |
| Loop and playback state | tests on `get_playback_position()` advancing and wrapping past the stream length on the music player (headless dummy driver), and the log of track changes | measured |
| Clipping | `ffmpeg` `volumedetect`/`astats` on every shipped file (peak and RMS), plus an offline mix of the worst case (one music loop at its default level, a cue, and two step voices at their `volume_db`) to read the summed peak; the music `volume_db` is set so that sum stays below 0 dBFS with headroom. Where possible the runtime bus peak is read from `AudioServer`. | measured, on files and on a rendered mix |
| Volume controls | tests on the buses (level to dB, apply, persistence); in the Web build the sliders are exercised with real keys and the bus volumes read back; the panel in a movie-mode capture | measured; **the audible effect of a slider is not verified by listening** |
| Taste, loudness balance, whether the loops sound good together, whether footsteps are tiring | **not verified**: no audio device in this session; left to the owner's ears and listed in the PR | not verified |

## 8. Risks

| Risk | Plan |
|---|---|
| The two 4 MB loops make the Web download several times larger. | Measure the pack and report it. A lower-bitrate re-encode or one loop is a follow-up if the owner objects. |
| In Web Sample mode a 2-minute stereo file is decoded to memory (about 20 MB each at 44.1 kHz). | Measure in the browser; report. The playback type is not changed (it needs `project.godot`). |
| A browser blocks audio until a key press. | Godot resumes the context on the first input; the title needs a key press anyway. Checked in the Web run. |
| Bus volume might not apply to Sample playback in the Web build. | The Web run reads the bus volume back and checks the context after a slider change. If it does not take effect, I report it and stop: the alternative (a per-player `volume_db`) is a different design. |
| Footsteps on every step are repetitive. | One data edit (`volume_db`, or play every second step). |
| day-flow's `return_to_title` is not decided. | The audio lane does not depend on it: `title_shown` and `reset_session()` work when it lands and cost nothing when it does not. |

## 9. Open points

1. **`.playwright-mcp/` in the worktree** holds the browser's downloads and snapshots (untracked). My `rm -rf` was refused by the auto-mode rules and the owner told me to leave it, so I try no other route and the folder stays unstaged (every commit in this lane stages explicit paths). **Follow-up:** delete `<repo>/.playwright-mcp/` after the lane, recorded in `docs/lanes/audio.md`, `DEV_STATUS.md` and the PR. The verified copies of the packs are in my scratch directory only.
2. **Follow-ups, not in this slice:** dog barks (the owner approved omitting them), a separate title theme, a ducking of music under dialogue, a lower-bitrate Web re-encode, an owner listening pass.
3. **Assumptions** (A-042 to A-049, reversible, in data): the nine effects and their triggers, home loop under the title, persistence of levels, the 1.2 s crossfade, the step volume.

## 10. Order of work (the task list is `progress.md`)

Assets and catalog first, then the buses and the director with the `main.gd` change and the guards, then credits and the export checks of that half, then (after merging `origin/main` again) Settings and the menu changes **last**, then the Web and clipping verification, docs, QA and the PR.

## 11. Reserved ids

DECISIONS **D-100 to D-109**, assumptions **A-042 to A-049**, open questions **OQ-D41 to OQ-D49** (the owner reserved these for this lane). I take the next free id in each range on commit; unused ids stay unused.

## 11. Amendments made while building (after the owner's approval; all inside the approved scope)

- **T5:** the cue and step voice pools are separate (a cue never cuts a step short). The loop-seam check moved to T10 (GDScript cannot decode PCM from an Ogg stream; measured with ffmpeg).
- **T6/T7:** the director releases its players on `tree_exiting` and waits 100 ms for the mixer (D-105); the boot smoke found a leaked playback at exit that `_exit_tree` could not stop.
- **T9:** the director owns the levels (`settings_path`, `levels`, `get_level`, `set_level`); `Main.audio_settings_path` is a test hook; `OpeningFlow.audio` carries the director to the Settings screen; the panel draws on layer 13 with a 0.75 dim (a movie-mode capture showed it hidden under the title at layer 12). The Settings entry sits between Continue and Credits on the title and between Resume and Credits on the pause menu.
- **T11:** in the Web build the director prints one `AudioDirector:` line per music start and per level change with the bus volume read back (`bus_report`), which the browser check reads.
