# audio-m1: music, sound effects, Music and SFX buses, volume sliders

Plan alignment: mvp-plan @ 275bf29 · serves AC-12 (volume controls work; art and audio free and credited) and AC-13 (the Web and macOS builds still run from a fresh clone, audio plays in the single-threaded Web build) · beats 1–5 (music and sound run through the whole outing; the sliders are in the title's Settings and the Esc pause menu) · pending: none (PD-2 never cuts audio)

_Lane: audio. Branch `feat/audio-m1`, worktree `../puppy-companion-rpg-audio-m1`. Status: **scoped, awaiting owner approval (checkpoint 1).**_
_Sources read: CLAUDE.md, `mvp-plan.md` (all; row §7 #11, §4 "Audio", §6 "Audio", §0, §9, §10 AC-12 and AC-13), specs 06 (§1, §2), 07, 08, 09, 10, `lanes.md` (the audio row, §3 to §6, §8, §10), `exports.md`, `docs/lanes/art.md` (the import step, the CREDITS conventions, the credits panel), `GAME_DESIGN.md`, `docs/lanes/opening.md` ("Status after merge"), `lane-prompts.md` (audio-m1 prompt and addendum), `scripts/core/main.gd`, `scripts/menus/` (title, pause menu, menu list, opening flow), `tests/art/test_assets_credits.gd`, `tests/core/test_export_presets.gd`, `docs/workflow/export-check.sh`, `assets/credits/credits.txt` and `CREDITS.md`. `origin/main` is `275bf29`: opening-flow (PR #15) is merged, so the menus exist and this worktree already contains them._

## 1. Goal

The outing has a modest, free, credited sound track: **two music loops** (home, outside), **ten sound effects**, **separate Music and SFX buses**, and **two volume sliders** (Music, SFX) reachable from the title's Settings and from the Esc pause menu. Audio must work in the macOS build and in the single-threaded Web build (exports.md §6 says there is "no audio yet" and flags this as the exposed spot).

**Not in this lane:** spoken dialogue, dog barks and whines (no free pack with a licence I verified fits; see §3), ambient beds, music that reacts to stats or the encounter, a Master slider, mute-on-focus-loss, per-speaker positional audio, audio effects on buses (the Web default playback mode, Sample, does not support them: Godot docs, "Exporting for the Web, audio playback"), changes to `project.godot` (it is never edited), a fifth autoload (D-004), and `docs/mvp-plan.md` (never edited by a lane).

## 2. Assets (sourced and licence-verified 2026-12-08)

All three packs were opened on their source pages with a browser, and each licence was read there and in the pack's own file. Nothing was scripted against itch.io. Downloads went to a scratch directory outside the repo. The browser's `.playwright-mcp/` folder in the worktree is untracked and is not committed (see §9, open point 1).

| Pack | Author | Source | Licence (verified) | Used |
|---|---|---|---|---|
| Interface Sounds (100 files, released 2020-02-11) | Kenney (www.kenney.nl) | https://kenney.nl/assets/interface-sounds | **CC0 1.0.** The page says "CC0 License" and links the CC0 deed, and the pack's `License.txt` says "License: (Creative Commons Zero, CC0)", "Interface Sounds (1.0)", "Support us by crediting Kenney or www.kenney.nl (this is not mandatory)". | 7 files |
| Impact Sounds (130 files, released 2019-12-19) | Kenney | https://kenney.nl/assets/impact-sounds | **CC0 1.0**, same wording on the page and in `License.txt` ("Impact Sounds (1.0)"). | 7 files |
| Cozy Puzzle In-Game 3, bpm108 (posted 2026-03-26) and Cozy Puzzle In-Game 1, bpm118 (posted 2026-02-05) | MintoDog | https://opengameart.org/content/cozy-puzzle-in-game-3 and https://opengameart.org/content/cozy-puzzle-in-game-1 | **CC0** (the "License(s): CC0" line on each page, linked to the CC0 1.0 deed). Both pages say "This music is loopable", OGG and MP3 offered. | 2 files |

All are credited in `CREDITS.md` anyway (CC0 does not require it, and the owner asked for a row for every file). No CC BY file is used, so the Credits panel's single CC BY group (Frakassets) stays the only one.

**Files** (each is copied unchanged, renamed to a stable id; the OGG is not re-encoded, so "Changes" is "renamed only"):

| Id | Source file | Used for | Length |
|---|---|---|---|
| `music/home_loop.ogg` | `cozy_puzzle_in-game_3_bpm108.ogg` (acoustic guitar, bass, mallet, wind; 108 bpm) | the house, and the title screen | 124.4 s, 4.4 MB |
| `music/outside_loop.ogg` | `cozy_puzzle_in-game_1_bpm118.ogg` (sax, flute, mallets, bossa nova; 118 bpm) | the neighborhood | 130.2 s, 4.0 MB |
| `sfx/menu_move.ogg` | Interface `select_001` | cursor moves in a menu and a slider step | 0.04 s |
| `sfx/menu_confirm.ogg` | Interface `confirmation_001` | a menu entry chosen | 0.29 s |
| `sfx/menu_back.ogg` | Interface `back_001` | Esc out of a menu or the settings screen | 0.06 s |
| `sfx/interact.ogg` | Interface `click_001` | E on a target | 0.10 s |
| `sfx/good.ogg` | Interface `pluck_001` | a good outcome for the puppy (§4) | 0.10 s |
| `sfx/uneasy.ogg` | Interface `drop_002` | the puppy gets stressed | 0.19 s |
| `sfx/encounter_done.ogg` | Interface `bong_001` | the Emma and Cooper encounter ends | 0.12 s |
| `sfx/door.ogg` | Impact `impactWood_medium_002` | a door between house and street | 0.33 s |
| `sfx/step_wood_0..2.ogg` | Impact `footstep_wood_000..002` | the player's steps indoors (three variants) | 0.25 s |
| `sfx/step_grass_0..2.ogg` | Impact `footstep_grass_000..002` | the player's steps outdoors (three variants) | 0.67 to 0.78 s |

That is **10 effect ids from 14 files**, plus two music files: **16 files, 8.7 MB** (the macOS and Web packs each grow by about that much; the Web pack is 1.6 MB today because it holds only the art and data, so it roughly quintuples. I measure it in the export task and report it, because a Web visitor downloads it before the title appears). I could not listen to the files here (no audio device in this session). They are chosen by name, length and the pack's own tags; the owner's ear is the check, and swapping a file is a data edit (§4). The music loop seam is checked by a test that compares the waveform at the loop point, not by ear (§6, T3).

**Why these.** Kenney is the project's established CC0 source (the tiles and emotes), the packs include footsteps by surface, and their pages and license files are unambiguous. MintoDog's "cozy" loops are CC0, instrumental, warm and unhurried, which fits a first walk with a puppy. Two music pieces are of different tempo and instrumentation, so the change from home to outside is audible. **Rejected:** Kenney "Music Jingles" (jingles, not loops), and OpenGameArt packs whose page I could not open or whose licence was not CC0 or CC BY. I did not search for dog barks: a bark that is not the puppy's breed or temperament would contradict "personality shows through behavior" (spec 01 §7F); this is a follow-up, listed in §9.

## 3. Design

### 3.1 Buses

`default_bus_layout.tres` (root, a new file in this lane's row of lanes.md §3) holds three buses: **Master**, **Music** (send: Master) and **SFX** (send: Master). Godot loads this path by default (`audio/buses/default_bus_layout`), so `project.godot` is not touched. No effects (the Web Sample mode ignores them). Both new buses start at 0 dB; the sliders move them.

### 3.2 The audio node (no fifth autoload)

A single `AudioDirector` Node under Main, in the same pattern as the other directors (`_install_dialogue()`, `_install_npcs()`, `_install_encounters()`):

- `scripts/audio/audio_director.gd` is the node. It builds its players in code (no `.tscn`): two `AudioStreamPlayer`s for music (a crossfade pair, bus `Music`) and a small pool of four `AudioStreamPlayer`s for effects (bus `SFX`). It runs `PROCESS_MODE_ALWAYS`, so music continues and the sliders are audible while the pause menu holds the tree paused (D-088).
- It never reads input and holds no input lock. It only listens: the `Events` autoload signals `scene_changed`, `player_moved`, `interaction_requested` and `puppy_stat_changed`, the `EncounterDirector`'s own `encounter_completed` signal (found through `Main`), and, for menus, the `chosen`, `cancelled` and new `moved` signals of every `MenuList` that enters the tree (§3.4).
- **Main change (a listed contract change, lanes.md §6):** `Main` gains `_install_audio()` and `get_audio_director()`. `_ready()` calls it **after `_install_encounters()` and before `_install_opening()`**, so music can start under the title in MENU mode and the order the other lanes rely on (`WindowFit.fit`, dialogue, npcs, encounters, first `go_to`) is unchanged. Additive, with a test in `tests/core/test_main_boot.gd`'s style and the header comment updated. Nothing else in `main.gd` changes.

### 3.3 Pure rules, data and the catalog

- `scripts/audio/music_rules.gd` (RefCounted, pure): `track_for_scene(scene_id, catalog) -> String` (`house` gives `home`, `neighborhood` gives `outside`, an unknown scene keeps the current track, none yet gives `home`) and the crossfade plan (duration 1.2 s, never restarts the track that is already playing).
- `scripts/audio/sfx_rules.gd` (RefCounted, pure): which effect a `puppy_stat_changed` makes (`good` when bond, confidence or social comfort rises, `uneasy` when stress rises by 5 or more, with a 0.6 s cooldown so one encounter beat is one sound), the step surface for a scene id, and "play every step" (every step gets a sound; the volume is low, section 3.5).
- `data/audio/audio.json` (the catalog, validated by `scripts/audio/audio_catalog.gd` with the D-027 pattern: validate before any side effect, `push_error` naming the file and record, messages in `get_errors()`, skip only the invalid part): `music` (id, path, bus `Music`, `volume_db`, `scenes`), `sfx` (id, `paths` list, `volume_db`, `pitch_jitter`), and the defaults for the sliders. A file that does not exist is a loader error, not a crash, and the director plays nothing for it.
- Randomness (which step variant, pitch jitter) comes from an injected `RandomNumberGenerator`, never inside the rules (D-014), so tests pass a seeded one.

### 3.4 Menu hooks (listed change in the opening lane's `scripts/menus/`)

`MenuList` gets one **additive** signal `moved(id)` (emitted when the cursor changes to a different enabled entry, never on construction). The director connects to every `MenuList` that enters the tree (`SceneTree.node_added`), so the title, the pause menu and the settings list get their effects without any of them calling audio. The sounds are `menu_move`, `menu_confirm` and `menu_back` (Esc, `cancelled`). No menu's existing behavior or signal changes.

### 3.5 Volumes, and the sliders (built last)

- `scripts/audio/audio_levels.gd` (RefCounted): a level is an integer 0 to 10 (`DEFAULT_LEVEL` 7). `db_for(level)` maps 0 to mute (`-80 dB`) and 1 to 10 to a perceptual curve (linear amplitude squared, so the steps feel even), `apply(bus_name, level)` sets the bus through `AudioServer`, and `load`/`save` read and write `user://settings.cfg` (a `ConfigFile`, path injectable in tests). A missing or corrupt file gives the defaults and a `get_errors()` message, never a crash. **This is a settings file, not a save game:** spec 07 §1 defers player-facing save/load of the game, and a volume that resets every launch would fail "practical volume control" (spec 06 §1). Recorded as assumption A-xxx, reversible by not calling `save`.
- `scripts/audio/volume_panel.gd` (a `Control` the menus open, keyboard only, in the menus' own style through `MenuStyle`): two rows, **Music** and **Sound effects**, each shown as `Music   [#######   ] 7`. Up/Down changes the row, Left/Right changes the level by one (`menu_move` plays as the SFX row steps, so the SFX slider is audible), Esc or Enter on **Back** closes it. It holds the input lock `settings` while open and releases exactly that reason, runs `PROCESS_MODE_ALWAYS` (it opens over the paused tree), and restores the keyboard to the menu that opened it, as art's Credits panel does.
- **The listed change in `scripts/menus/`** (OQ-D30), done last, after `main` is merged again: `title_screen.gd` gains the entry **Settings** (between Continue and Credits) and signal `settings_chosen`; `pause_menu.gd` gains **Settings** (between Resume and Credits) and signal `settings_requested`; `opening_flow.gd` adds `open_settings(source)`, the twin of `open_credits(source)`. Files in the opening lane's row, edits additive, with the existing menu tests updated for the new entry.

### 3.6 Behavior details that need a decision at review

| # | Behavior | Assumption (reversible) |
|---|---|---|
| a | Music starts when the title shows (home loop), switches to the outside loop when the player crosses to the street (1.2 s crossfade), back to home when they return. The pause menu does not pause or duck the music. | A-xxx. Ducking is cheap to add later. |
| b | A step sound plays on every `player_moved`, at about -12 dB with a +-4% pitch variation. The puppy makes no step sound. | The player's steps are the most frequent effect; if the owner finds them tiring this is one `volume_db` or one "every second step" data edit. |
| c | The `good` sound plays on a rise of bond, confidence or social comfort, `uneasy` on a stress rise of 5 or more. Raw stats and temperaments are never shown or announced (spec 08 §1): the sound is the only signal and it names no stat. | A-xxx. The thresholds live in `data/audio/audio.json`. |
| d | The title uses the home loop. No separate title theme. | Two loops is the approved scope. |
| e | Slider levels persist in `user://settings.cfg`. | See 3.5. |

## 4. Files this lane touches

| Path | Change | Owner |
|---|---|---|
| `assets/audio/music/*.ogg`, `assets/audio/sfx/*.ogg`, and their committed `.ogg.import` files | new, 16 files | audio (assets/audio/ is the audio lane's, lanes.md §3) |
| `default_bus_layout.tres` | new | audio |
| `scripts/audio/` (`audio_director.gd`, `audio_catalog.gd`, `music_rules.gd`, `sfx_rules.gd`, `audio_levels.gd`, `volume_panel.gd` and their `.uid` files) | new | audio |
| `data/audio/audio.json` | new | audio |
| `tests/audio/` | new | audio |
| `CREDITS.md` | 16 new rows, an "Audio" section, and a sentence in the header | art's file, **audio rows are the audio lane's** (lanes.md §3) |
| `assets/credits/credits.txt` | an "Audio" paragraph (Kenney, MintoDog), so the Credits panel stays true | art's file, **listed change** |
| `scripts/core/main.gd` | `_install_audio()`, `get_audio_director()`, header comment | integrator (core), **listed contract change** |
| `tests/core/test_main_boot.gd` | one added test for the audio director, no existing assertion edited | integrator, listed |
| `scripts/menus/menu_list.gd` | additive `moved` signal | opening, **listed change** |
| `scripts/menus/title_screen.gd`, `pause_menu.gd`, `opening_flow.gd`, and the opening tests that count menu entries | Settings entry and `open_settings` (built last) | opening, **listed change** (OQ-D30) |
| `docs/workflow/export-check.sh` | `tests/audio/` added to a group in `GROUPS_LIST` | integrator, **listed change** (required by `tests/core/test_export_presets.gd`) |
| `export_presets.cfg` | **no change expected.** `.ogg` is an imported resource (like `.png`), so it is packed without a filter, and the game loads it with `load()`, not `FileAccess`. `data/audio/audio.json` is a `.json`, already in `include_filter`. This is verified in T11 against the pack, and the filter is edited only if the probe says a file is missing. | integrator |
| `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/DEV_STATUS.md`, `docs/lanes/audio.md` (new), `docs/technical-design.md` §3 row | rows and notes | audio's own rows |

`project.godot`, `docs/mvp-plan.md`, `docs/specs/`, `GAME_DESIGN.md` are not touched.

## 5. Contract changes (lanes.md §6)

1. `Main.get_audio_director()` and `Main._install_audio()` (core, additive; install order kept).
2. `MenuList.moved(id)` (menus, additive signal).
3. `TitleScreen.settings_chosen`, `PauseMenu.settings_requested`, `OpeningFlow.open_settings(source)` (menus, additive).
4. `assets/credits/credits.txt` Audio paragraph (art's file).
5. `GROUPS_LIST` in `export-check.sh` (integrator's file).

Each is listed in `docs/lanes/audio.md` and in the PR. None renames or removes a name. I do not expect these to affect a lane in flight: npc-m3 does not touch menus or `main.gd`'s boot (its prompt says so), and day-flow reads `game_started`, which is unchanged.

## 6. Tests (`tests/audio/`, plus the listed core and menu tests)

Matched to the change (mvp-plan §9): data and logic get unit tests, the node and the menus get scene tests, and the export gets the real check.

- **Catalog:** the shipped `audio.json` loads with empty `get_errors()`, every path exists and loads as an `AudioStream`, every music stream loops (`loop` is true on the imported stream), every effect is shorter than 1 s, bad records (a missing file, a bad bus, a negative duration, duplicate ids) are rejected with a message naming file and record, and the valid part still loads.
- **Music rules:** scene to track for every registered scene, unknown scene keeps the track, the same track is never restarted, the crossfade plan.
- **SFX rules:** the stat thresholds and cooldown, the step surface per scene, seeded variant choice.
- **Levels:** level to dB for 0, 1, 7, 10, monotonic, mute at 0; `apply` moves exactly the named bus; save and load round trip through an injected path; a missing, empty and corrupt file give defaults with a message.
- **Buses:** `default_bus_layout.tres` has Master, Music and SFX with the right sends and no effects (a test reads the file, since `project.godot` is not edited).
- **Director:** a fresh `Main` in QUICK mode has one director; `scene_changed` house then neighborhood then house plays home, outside, home with one track playing at a time and no restart on a repeat; a step plays one effect on the SFX bus; a `puppy_stat_changed` plays `good` or `uneasy` once per cooldown; the pool never plays more than four at once; the director holds no input lock; it keeps playing while `SceneTree.paused`; the real `Events` signals are disconnected when the director leaves the tree.
- **Menus:** `MenuList.moved` is emitted for a real cursor move (key down and key up sent, as the opening notes require) and not on construction; the title and the pause menu list **Settings**; choosing it opens the panel and Esc returns the keyboard to the menu; the panel changes the Music and SFX buses and persists them; it holds and releases exactly the `settings` lock; opened from the pause menu it works while the tree is paused.
- **Credits:** every file under `assets/audio/` has a row in `CREDITS.md` and every audio row names an existing file (art's test excludes `assets/audio/`, so this lane adds the direction it skips), and `credits.txt` names every author in those rows (art's `test_credits_panel.gd` already fails otherwise, and still passes).
- **Loop seam:** for each music file, the first 50 ms and the last 50 ms of the decoded waveform have no jump larger than the loudest step inside the file (a click at the seam would be audible); reported honestly if a file has a seam, with the fix being a short crossfade at the loop point in the director.
- **Not covered by tests, covered by the export check (T11):** audio actually playing in the Web build.

## 7. Verification of export and Web

1. `tests/core/test_export_presets.gd` and the full suite in the bounded groups, with `tests/audio/` in `GROUPS_LIST`.
2. `docs/workflow/export-check.sh <repo> <new scratch dir> feat/audio-m1` (about 3 minutes): the PCK probe lists the `.ogg` imported resources and `audio.json` in both packs; I add an `audio` stage to the probe that loads each stream from the pack and checks `get_length()`, in the same style as its `art` stage (a listed change to `docs/workflow/export_probe.gd`; the probe's own decision D-096 allows new stages).
3. **Web, in a real browser** (the Playwright browser, serving `builds/web` from `python3 -m http.server`, as exports.md §4 does): the game boots, the title key press starts audio, the browser's `AudioContext` reports `running`, the console has zero errors, and the director's one start-up log line for the first music track appears. I cannot hear it in this environment, so what I report is **state** (the context runs, the streams are registered, no error), and I say so; the owner's ears decide loudness and taste.
4. macOS: `--headless` boot of the exported app with zero `ERROR` lines (the check script), and `AudioServer` bus names read back from the exported pack.

## 8. Risks

| Risk | Where it shows | Plan |
|---|---|---|
| The two 4 MB loops make the Web download several times larger. | A slow first load. | Measure the pack and report it. If the owner objects, re-encode to a lower bitrate in a follow-up (the files are unmodified OGG, 256 kbit/s) or ship one loop. |
| In Web Sample mode a 2 minute stereo file is decoded to memory (about 20 MB each at 44.1 kHz). | Memory on a small device. | Measure in the browser; report. Not changing the playback type (it needs `project.godot`). |
| A browser blocks audio until a key press. | The title is silent for a moment. | Godot resumes the context on the first input; the title needs a key press anyway. Checked in the Web run. |
| Bus volume might not apply to Sample playback in the Web build. | The sliders do nothing on the Web. | The Web run reads the bus volume back and plays an effect at level 0 and 10 to see the context's output change; if it does not work, I report it and stop (this would need an owner decision, e.g. per-player `volume_db`, which is a different design). |
| Footsteps on every step are repetitive. | Playtest. | One data edit (§3.6 b). |

## 9. Open points for the owner

1. **`.playwright-mcp/` in the worktree.** The browser downloads wrote the zips and the OGGs there (4 MB, 4 MB, 0.8 MB, 0.8 MB, snapshots, a log). The rule you gave says delete it afterwards. My delete command (`rm -rf`) was refused by the auto-mode rules, which block `rm -rf` outright, and I did not look for another way around that. The folder is untracked and I never `git add` it (every commit in this lane is staged by explicit path). **Please delete it yourself (`rm -r <repo>/.playwright-mcp`) or tell me a command you accept.** I keep the verified copies in my scratch directory only.
2. **Dog barks and a title theme** are not in this build (no verified fitting pack, and two loops is the scope). Listed as follow-ups.
3. **Assumptions to confirm** (they are reversible and live in data): the ten effects and their triggers (§2, §3.6), the home loop under the title, and settings persistence (§3.5).

## 10. Order of work (the task list is `progress.md`)

Assets and catalog first, then the buses and the director with the `main.gd` change, then the credits, then the export check, and the sliders and the menu changes **last** (after merging `origin/main` again, as the lane prompt requires): assets, buses and player node, then credits and export checks of that half, then Settings.
