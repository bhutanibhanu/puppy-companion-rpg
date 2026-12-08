# exports-e1: measurements (raw evidence)

Written task by task; `docs/workflow/exports.md` (T10) summarizes it. Machine: macOS, Darwin 27.2, Godot `4.7.2.stable.official.ed1daf0bf`.
Everything here was run in this worktree or in a scratch clone, never in the main checkout. These are **development builds**, never release approval.

## T1: export templates (2026-12-07)

| Item | Value |
|---|---|
| Source | `https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz` (the non-mono archive) |
| Official hash file | `.../4.7.2-stable/SHA512-SUMS.txt` (5,682 bytes), fetched from the same release over HTTPS |
| Expected SHA-512 (from that file) | `ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079` |
| Actual SHA-512 (`shasum -a 512`) | `ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079` |
| **Match** | **yes** (the two strings are identical) |
| Size | 1,281,349,702 bytes, equal to the size read from the HTTP HEAD request before downloading |
| Download time | 41 s (`curl`, one connection) |
| Unpack | 9 s into a separate empty scratch directory (`unzip -q`); layout is a single `templates/` folder (35 files, 1.9 GiB unpacked) holding `version.txt` and the macOS, Web (including `web_nothreads_*`), Windows, Linux, Android and iOS templates |
| `version.txt` | `4.7.2.stable` (matches the folder name Godot expects) |
| Install | copied to `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` in 1 s; 35 entries, 1.9 GiB; `macos.zip` 123,597,580 bytes, `web_nothreads_debug.zip` 10,232,720, `web_nothreads_release.zip` 10,245,903 |
| Repo | nothing from the download is in the repo (`git status` shows only this lane's own files) |

**Open item, scratch cleanup:** the plan says to delete the scratch download and extraction after the install. The `rm -rf` of
`<session scratchpad>/tpl-download` (the `.tpz`, 1.2 GiB) and `<session scratchpad>/tpl-extract` (1.9 GiB) was **denied by the permission system**, and I did
not look for another way to delete them. They are outside the repo, in the session scratchpad, and can be removed by the owner. The installed templates
are complete and verified, so nothing else depends on them.

Note on the Web preset: `variant/thread_support=false` selects the `web_nothreads_*.zip` templates, which are present.

## T2: presets and trial exports (2026-12-07)

**Preset keys checked against the engine itself.** `Godot --headless --doctool <empty dir>` dumps the 4.7.2 class reference; every key under
`[preset.0.options]` and `[preset.1.options]` in `export_presets.cfg` is a documented member of `EditorExportPlatformMacOS` or
`EditorExportPlatformWeb` (the comparison printed no undocumented key). Two keys from my first draft (`binary_format/embed_pck`,
`notarization/apple_team_id`) were not documented and were removed or moved (`codesign/apple_team_id`) before the first export.

**Finding 1, a project setting blocks arm64 and universal macOS exports.** The first macOS export failed with: "Cannot export for universal or arm64 if
ETC2 ASTC texture format is disabled. Enable it in the Project Settings (Rendering > Textures > VRAM Compression > Import ETC2 ASTC)."
This Mac is `arm64` (Apple M5 Pro) and has no Rosetta (`arch -x86_64 /usr/bin/true` fails: "Bad CPU type"), so an x86_64-only build could not be run
here. In a throwaway copy in the scratchpad (not in the repo) I added `textures/vram_compression/import_etc2_astc=true` under `[rendering]` of
`project.godot`: the import ran with exit 0, a diff of the whole copy against the worktree showed **one changed line (that one) and no `.import` change**, and the macOS export then
succeeded. **The owner approved this one-line change** (asked at T2, "Approve the one-line edit"). It is an owner exception to the "lanes never edit project.godot" rule (lanes.md §6, ADR-0004): the line
is in `project.godot`, no autoload or input change; the `tests/core` project-config tests and the full suite stay green (below).

**Finding 2, exports inside the project folder get imported.** After the first Web export, Godot wrote `index.png.import`, `index.icon.png.import` and
`index.apple-touch-icon.png.import` next to the exported PNGs in `builds/web/`, because `builds/` is inside the project. Fix: a tracked, empty
`builds/.gdignore`, with `.gitignore` changed from `builds/` to `builds/*` plus `!builds/.gdignore`. After deleting the six stray `.import` files and
re-exporting, none came back (0 `.import` files under `builds/`).

**Trial exports** (worktree, under `perl -e 'alarm 120; exec @ARGV'`, headless):

| Preset | Mode | Exit | Seconds | Output | Size |
|---|---|---|---|---|---|
| macOS | debug | 0 | 5 | `builds/macos/PuppyCompanionRPG-dev-debug.zip` | 65,052,453 bytes |
| macOS | release | 0 | 5 | `builds/macos/PuppyCompanionRPG-dev.zip` | 60,378,109 bytes |
| Web | debug | 0 | 2 | `builds/web-debug/` (`index.wasm` 39,514,754 bytes, `index.pck` 1,037,076 bytes, `index.js` ~0.3 MB) | 38 MiB (`du`) |
| Web | release | 0 | 1 to 2 | `builds/web/` (same files) | 39 MiB (`du`) |

The Web export used the single-threaded templates (`variant/thread_support=false`; `web_nothreads_*.zip` are installed). No export needed more than
the 120 s alarm.

**Signature observation (scratch export, debug, `codesign/codesign=0`):** `codesign -dv` on the exported `.app` shows the template binary arrives already
signed by the Godot project's team (`Identifier=godot.macos.template_debug.arm64`, `TeamIdentifier=6K46PWY5DM`, universal x86_64 + arm64,
`Info.plist=not bound`); our preset adds no signature of its own. That scratch app ran `--headless --quit-after 300` with **exit 0 and zero `ERROR` lines**
on this Apple Silicon Mac. (The real check on the committed presets is T8/T9.)

**Boot smoke** after the `project.godot` change: `--quit-after 300`, exit 0, 2 s, 0 `ERROR` lines.

**Full suite in bounded directory groups** (one process per `tests/<dir>`, each under the 120 s alarm), after the preset and `project.godot` change:

| Group | Exit | Seconds | Result |
|---|---|---|---|
| `tests/art` | 0 | 0 | 8 passed, 0 failed |
| `tests/core` | 0 | 4 | 170 passed, 0 failed |
| `tests/dialogue` | 0 | 1 | 107 passed, 0 failed |
| `tests/encounter` | 0 | **90** | 414 passed, 0 failed (30 s under the alarm) |
| `tests/integration` | 0 | 0 | 2 passed, 0 failed |
| `tests/npc` | 0 | 10 | 400 passed, 0 failed |
| `tests/puppy` | 0 | 15 | 487 passed, 0 failed |
| `tests/world` | 0 | 5 | 162 passed, 0 failed |
| `tests/fixtures` | n/a | n/a | no `test_*.gd` files |
| **Total** | | about 125 s | **1750 passed, 0 failed** (matches OQ-D16's 1750) |

`git status` after the exports: tracked changes are `.gitignore`, `project.godot`; new files are this lane's (`export_presets.cfg`, `builds/.gdignore`,
`measurements.md`); `builds/` content is ignored; no credentials file exists.

## T3: the PCK probe (2026-12-07)

`docs/workflow/export_probe.gd` (a `SceneTree` script, never shipped: `docs/*` is in the exclude filter). Run for a pack as
`cd <empty dir> && Godot --headless --main-pack <pck> -s <repo>/docs/workflow/export_probe.gd -- --expect-pack=<pck>`; for the source tree as
`Godot --headless --path <repo> -s docs/workflow/export_probe.gd`.

**`--main-pack` with the editor binary works** (the fallback in design §9 was not needed). From an empty directory the probe reports `MODE pack`,
`ROOT ` (empty: `res://` has no folder behind it), `RES_PROJECT_GODOT false`, and its top-level listing shows `project.binary` (not `project.godot`) and only
`.godot`, `assets`, `data`, `scenes`, `scripts`, `icon.svg(.import)`.

**Bugs found in the probe's first draft and fixed before this commit:** (1) it preloaded `scene_router.gd` at compile time, which fails because that script
names the `GameState` autoload (`Identifier not found: GameState`), and a script error inside a stage did not stop the run, so it printed `PROBE OK` anyway.
Now `SceneRouter` is loaded at runtime, and `PROBE OK` also requires every stage to have finished. (2) It guessed pack mode from `OS.get_cmdline_args()`, which does not
contain `--main-pack`; it reported `MODE source` on a pack run. Now mode comes from the facts above.

**No source fallback (owner ruling), shown three ways:**
1. The run starts in an empty directory with no `project.godot`; `res://` has an empty root and `res://project.godot` does not exist. With `--expect-pack` the
   probe also requires that the source-only files `res://project.godot`, `res://docs/workflow/export_probe.gd`, `res://tests/run_tests.gd`, `res://tests/test_case.gd` are
   **absent** (all four printed `ABSENT ... true`), that the pack file exists, and that the mode is `pack`, else `PROBE FAIL`.
2. **Negative demonstration.** I copied the project to the scratchpad, deleted `data/npcs/emma.json` **in the copy only**, imported and exported a Web release from it, and
   ran the probe on that pack: `PROBE FAIL` and exit 1 with `required file missing: res://data/npcs/emma.json`, `npc_db: res://data/npcs/: npc directory not found`
   and `npc_db loaded zero ids`, **while `data/npcs/emma.json` still exists in the repo worktree** (1,317 bytes, listed after the run). A source fallback would have
   found it.
3. A source-mode run with `--expect-pack` fails (`expected to run from a pack, but res:// is a source folder`) by construction (the check is in the script; not run as a separate demonstration).

**Source vs pack (Web release export, include filter still empty):** the `LOADER` and `SCENE` lines are **identical**
(`diff <(grep -E '^(LOADER|SCENE)' source.txt) <(grep -E '^(LOADER|SCENE)' pack.txt)` printed no difference): content_db breeds=3 presets=4 temperaments=3,
dialogue_db ids=14, npc_db ids=1, scene registry scenes=2, both scenes load, maps house markers=7 and neighborhood markers=19, every `errors=0`. This is the packaged data read by the
real folder loaders (`DirAccess` over `res://data/dialogue/` and `res://data/npcs/` inside a pack works).

The probe exits 0 only on `PROBE OK` (all stages finished, no failure) and 1 otherwise. It cannot catch an engine-level `SCRIPT ERROR` line by itself, so
`export-check.sh` (T7) also fails on any `SCRIPT ERROR` in the probe's output.

## T4: what the packer does to JSON and text, with NO include filter (2026-12-07)

Both presets exported (release) from the worktree with `include_filter=""`, then the probe ran on each pack from an empty directory
(`--expect-pack`, `MODE pack`, `PROBE OK`). The macOS pack is `Puppy Companion RPG.app/Contents/Resources/Puppy Companion RPG.pck` inside the release zip.

| Measure | macOS pack | Web pack |
|---|---|---|
| Pack size | 1,037,076 bytes | 1,037,076 bytes (identical size) |
| Files listed under `res://data` + `res://assets` | 37 | 37 |
| **`.json` files** | **22 present** (source has 22) | **22 present** |
| `.json` names and byte lengths vs source | identical (`diff` of the `FILE ... .json` lines printed nothing) | identical |
| `.import` / `.remap` entries | 14 / 1 (`assets/proof/import_proof.tscn.remap`) | 14 / 1 |
| Top-level folders in the pack | `.godot` (26 files), `assets` (20), `data` (17), `scenes` (8), `scripts` (116), plus `icon.svg`, `icon.svg.import`, `project.binary` | same |
| `tests/`, `docs/`, `tools/`, `builds/` in the pack | **none** | **none** |
| Loaders on the packaged data | every `LOADER` and `SCENE` line **identical to the source run**, all `errors=0` (dialogue ids 14, npc ids 1, scenes 2, maps 7 and 19 markers) | same |

**Measured result, one sentence per preset:** the macOS pack and the Web pack each contain **all 22 JSON files unchanged without any include filter**, and
the dialogue and NPC folder loaders read them successfully from the pack. (My earlier assumption that JSON would be omitted was wrong for 4.7.2.)

**Other file types, measured in a scratch copy** (sample files added there only, Web release, `include_filter=""`, then `"*.json, *.txt"`; the repo
tree was not touched):

| Sample file | Empty filter | `*.json, *.txt` |
|---|---|---|
| `assets/characters/sample_sheets.json` | **present** (8 bytes) | present |
| `assets/credits/credits.txt` (the shape art PR #12 adds) | **absent** | **present** (13 bytes) |
| `data/sample/conf.cfg` | absent | absent (not matched, not needed) |
| `data/sample/blob.dat`, `plain.dat2` | absent | absent |
| `data/sample/notes.md`, root `HANDOFF.md` | absent (also `*.md` is excluded) | absent |
| `data/sample/table.csv` | imported: `table.csv.import` and `table.b.translation` (462 bytes) are packed; the raw `.csv` is not | same |
| `tests/sample_in_tests.json` | absent (`tests/*` excluded) | absent |

So: **`.json` does not need the filter, `.txt` does** (a Godot resource type versus plain text). PR #12 reads `assets/credits/credits.txt` at runtime
(`credits_panel.gd`, `TEXT_PATH`), so without a `*.txt` pattern the credits panel would be empty in an export, with no error at export time.

## T5: include filter set and re-verified (2026-12-07)

**Setting:** `include_filter="*.json, *.txt"` on both presets. The measurement in T4 says `.json` is already packed and `.txt` is not, so the filter's effect today is nil
(the packs are byte-for-byte the same size before and after: 1,037,076 bytes each) and its **purpose** is `credits.txt` from art PR #12 plus a guard if Godot ever stops
treating `.json` as a resource. It is deliberately minimal: no `.cfg`, `.dat`, `.md` or other extension is read by the game, and none is added.

**Re-export and re-probe (release, worktree):** macOS zip 60,378,005 bytes (5 s), Web 2 s. For both packs the probe, from an empty directory with `--expect-pack`, printed `MODE pack`
and `PROBE OK` with `--require-present` on `res://data/scenes.json`, the folders `res://data/dialogue` and `res://data/npcs`, `data/npcs/emma.json`, `data/puppy/needs.json`,
`data/encounters/emma_cooper/dialogue.json`, `data/maps/house.json` and `scenes/world/neighborhood.tscn` (all present). The `FILE`, `EXT`, `TOP`, `LOADER` and `SCENE`
lines before and after the filter are **identical** for each pack, and the macOS pack's `LOADER` and `SCENE` lines are identical to the source-tree run.

**Probe fix on the way:** `--require-present` rejected a folder (`res://data/dialogue`); it now accepts a file, an imported resource or a folder (the pack was fine, the
check was too narrow).

**Gate:** boot smoke exit 0 with 0 `ERROR` lines; the full grouped suite again 1750 passed, 0 failed (`encounter` 90 s again the longest; `puppy` 16 s, `npc` 9 s, `world` 5 s, `core` 4 s).

## T6: tests/core/test_export_presets.gd (2026-12-07)

11 tests in `tests/core/`: presets and platforms and order; export paths relative and under `builds/`; Web single-threaded without extensions or PWA; macOS unsigned, not
notarized, universal, placeholder bundle id; the `import_etc2_astc` project setting; dev-only folders excluded and `export_filter` all resources in every preset; the include
filter covers every plain-data file under `data/` and `assets/` whose extension Godot does not pack itself; the filter matches `assets/credits/credits.txt`, `data/scenes.json`
and not `tests/`; no shipped `.gd`/`.tscn`/`.tres`/`.json`/`.txt`/`.cfg` under `scripts/`, `scenes/`, `data/`, `assets/` names `res://tests/`, `docs/`, `tools/` or `builds/`
(89 files scanned); no credential-like option holds a value (names the key, never the value); no `export_credentials.cfg`, and `.gitignore` keeps `builds/*`,
`!builds/.gdignore` and `export_credentials.cfg`.

**Failure demonstrations (each reverted, never committed; `git status` clean afterward):**
1. `include_filter=""` on both presets: `test_include_filter_covers_every_plain_data_file_the_game_ships` and `test_include_patterns_match_the_credits_text_and_data_json` fail, one line per uncovered
   file naming it and the preset (for example `preset.0 include_filter covers res://data/scenes.json (extension '.json' is not packed by Godot itself; add a pattern)`), 9 passed and 2 failed.
2. `codesign/apple_team_id="ABCDE12345"`: `test_no_credential_like_option_holds_a_value` fails with `preset.0.options codesign/apple_team_id holds a value; credentials must never be committed`;
   the value does not appear in the output.

One mistake of mine fixed during the task: the "files scanned" sanity floor was 100 and the real count is 89, so the floor is now 50 (it only proves the scan ran).

**Gate:** full grouped suite, 1761 passed (the 1750 before plus these 11), 0 failed: art 8, core 181, dialogue 107, encounter 414 (90 s), integration 2, npc 400, puppy 487, world 162.

## T7: docs/workflow/export-check.sh (2026-12-07)

`docs/workflow/export-check.sh [--skip-suite] <repo> <scratch dir> [branch]`: clone, import, suite in 4 bounded groups, boot smoke, export (macOS and Web, release and debug),
the PCK probe on both release packs plus a loader/scene diff against the source tree, and the exported macOS app's headless boot (release and debug). It writes only inside the
scratch directory, never touches a credentials file, kills only its own children on exit, and refuses an alarm above 120 s.

**Suite groups (E-9):** `tests/puppy/`; `tests/encounter/` (alone, it is the 90 s one); `tests/npc/`; and `tests/core/ tests/art/ tests/dialogue/ tests/world/ tests/integration/`.
A `tests/<dir>/` that holds `test_*.gd` and is in no group fails the run before the import.

**End-to-end run against the committed branch** (clone of `feat/exports-e1` at `df9d202` into a fresh scratch directory, development builds):

| Step | Seconds | Result |
|---|---|---|
| clone | 1 | no `.godot/` in the fresh clone |
| import | 1 | exit 0 |
| suite group 1, `tests/puppy/` | 16 | 487 passed, 0 failed |
| suite group 2, `tests/encounter/` | 89 | 414 passed, 0 failed |
| suite group 3, `tests/npc/` | 10 | 400 passed, 0 failed |
| suite group 4, core, art, dialogue, world, integration | 9 | 460 passed, 0 failed |
| boot smoke | 3 | exit 0, 0 `ERROR` lines |
| export macOS release / debug | 5 / 5 | exit 0 (58 MB / 121 MB in `builds/macos`) |
| export Web release / debug | 2 / 1 | exit 0 (39 MB / 38 MB) |
| probe, macOS pack / Web pack | 0 / 1 | `MODE pack`, 37 files, `PROBE OK` |
| probe LOADER and SCENE lines vs the source tree | 0 | identical for both packs |
| run exported macOS app headless, release / debug | 3 / 3 | exit 0, 0 `ERROR` lines |
| **Total** | **153 s** | `PASS`; suite total 1761 passed |

**Demonstrations (each by running the script):**
1. **Unassigned directory.** A scratch repo with one extra commit adding `tests/zzz/test_x.gd`: `FAIL suite groups (unassigned: tests/zzz/)`, exit 1, before the import ran.
2. **Alarm is a failure.** `ALARM_SECONDS=1 ... --skip-suite`: the import was killed, the script printed "killed by the 1s alarm: that is a FAILURE, not a pass" and `FAIL import (exit 142)`.
3. **No alarm increase.** `ALARM_SECONDS=300`: "ALARM_SECONDS may not exceed 120 (owner rule: no alarm increase)", exit 2.
`bash -n` passes. After the runs no Godot process of this lane was running (one `Godot` process visible belongs to another lane's session in a different scratchpad and was left alone).

A mistake of mine in the demonstration helper (a scratch script that joined two git commands on one line) was a typo in scratch, not in the script under test.

## T8: play check in the exported builds (2026-12-07)

Owner's rule: a non-blank canvas is not evidence; keyboard movement and one interaction must work in the exported builds.

### Web (release export, single-threaded), real browser keyboard: PASSED

Served with `python3 -m http.server 8765 --bind 127.0.0.1 --directory builds/web` and loaded in the Playwright Chromium browser (server stopped afterward).
Console over the whole session: **3 messages, 0 errors, 0 warnings**, including `Build configuration: Emscripten 4.0.20, single-threaded, no GDExtension support.`
and `OpenGL API OpenGL ES 3.0 (WebGL 2.0 ...) - Compatibility`. Keys went through Playwright's keyboard (`keyboard.down`, 120 ms, `keyboard.up` for movement, because movement is polled each
frame; `press` for F3, E and Enter). The F3 debug overlay printed the state each time (screenshots in `.playwright-mcp/`, not committed):

| Action | Overlay reading |
|---|---|
| boot, F3 on | `scene: house`, `player: (5, 5) facing down`, `locks: none`, `dialogue: closed`, puppy Biscuit retriever_golden curious |
| `S` held 120 ms | `player: (5, 6) facing down` |
| `S`, `S`, `D`, `D` | `player: (7, 8) facing right` |
| `S` (blocked by the leash hook wall: turn only), then `E` | `player: (7, 8) facing down`, `locks: dialogue`, `dialogue: open`; box text "You take the leash down from its hook. Ready for later." |
| `Enter` | second line "Biscuit sniffs the leash from one end to the other, very interested.", still `locks: dialogue` |
| `Enter` | `locks: none`, `dialogue: closed` |

### macOS exported app: scripted play check PASSED; real OS keystrokes into the GUI window UNVERIFIED

**What blocked the GUI check:** the computer-use tool's daemon reports `accessibility: false` and `screen_recording: false` (`check_permissions` with `prompt: false`), so it can neither post keys to the exported
app's window nor screenshot it. I did not raise the permission prompts or change any permission on the owner's Mac.

**What I did instead.** An exported binary ignores `-s` (both exported binaries ran the game until the 120 s alarm, exit 142, and printed no probe output), so a script cannot be injected into it.
`docs/workflow/export_play_probe.gd` plays the route with real `InputEventKey` events through `Input.parse_input_event` (the project's input map turns them into actions); it runs from the source tree
as `-s`. `docs/workflow/export_play_build.py` makes a **scratch copy** of the project whose main scene is a Node harness running that same code, and that copy is exported with the real macOS template
and run as the exported binary (`<app>/Contents/MacOS/Puppy Companion RPG --headless`). The repo is not changed; the harness build differs from the real export only in its main scene and two extra files.

| Run | Result |
|---|---|
| source tree (`--path . -s docs/workflow/export_play_probe.gd`) | `PLAY OK` |
| exported macOS **release** build (scratch harness) | exit 0 in 6 s, `PLAY OK`, 0 `ERROR` lines |
| exported macOS **debug** build (scratch harness) | exit 0, `PLAY OK`, 0 `ERROR` lines |
| `STEP` and `PLAY` lines, source vs exported release / debug | **identical** (`diff` printed nothing for both) |

The route and values (same in all three): boot `scene=house cell=(5, 5) facing=(0, 1)`; `S` to (5, 6), (5, 7), (5, 8); `D` to (6, 8), (7, 8); `S` turns, cell stays (7, 8), facing (0, 1); `E` opens
`house.leash` ("You take the leash down from its hook. Ready for later."); `Enter` advances to "Biscuit sniffs the leash from one end to the other, very interested."; `Enter` closes it.

**What this proves and does not prove.** It proves key events reach the game through the exported build's own engine, input map, packed data (map, scene registry, dialogue) and UI. It does **not**
prove that macOS delivers a person's keystrokes to the app's window, or that the window draws correctly (a headless run has no visible window). **Owner check requested (about one minute):** unzip
`PuppyCompanionRPG-dev.zip` (from `export-check.sh` or `builds/macos/` after an export), open the app (right-click, Open, because it is unsigned), press F3, walk with WASD or the arrow keys, and press E at the leash hook beside the front door.

**Mistakes of mine while doing this, all in scratch:** (1) I first tried `-s` on the exported binaries and lost two 120 s alarm windows before concluding the flag is ignored there; (2) a stray text file written to a mistyped
`/tmp` path was deleted at once (it held no data); (3) the Playwright server resolves relative screenshot paths in its own directory, so the first clip failed with ENOENT (the key presses had already happened, and the next run used absolute paths).

## T9: the timed fresh-clone chain (2026-12-07)

`docs/workflow/export-check.sh /Users/ray/dev/puppy-companion-rpg-exports-e1 <new scratch dir> feat/exports-e1`: a clone of the **committed branch** (at `96ee7dd`, the T8 commit; E-7) into a new
empty scratch directory, Godot 4.7.2 on macOS (Apple M5 Pro), **development builds**, every Godot run under the 120 s alarm. Result: **`PASS`, 173 s total.**

| Step | Seconds | Result |
|---|---|---|
| 1 clone | 2 | fresh clone, no `.godot/` |
| 2 import | 2 | exit 0 |
| 3 suite, `tests/puppy/` | 15 | 487 passed, 0 failed |
| 3 suite, `tests/encounter/` | 90 | 414 passed, 0 failed (30 s under the alarm) |
| 3 suite, `tests/npc/` | 10 | 400 passed, 0 failed |
| 3 suite, `tests/core/ tests/art/ tests/dialogue/ tests/world/ tests/integration/` | 10 | 460 passed, 0 failed |
| 3 suite total | 125 | **1761 passed, 0 failed**, equal to the worktree's count (1750 on `main` + 11 new tests) |
| 4 boot smoke | 2 | exit 0, 0 `ERROR` lines |
| 5 export macOS release / debug | 6 / 5 | exit 0; zips 60,377,882 / 65,052,226 bytes |
| 5 export Web release / debug | 1 / 2 | exit 0; `builds/web` 39,944 KiB (`index.wasm` 39,514,754 B, `index.pck` 1,037,076 B, `index.js` 279,815 B, icons, `index.html` 5,451 B), debug 38,404 KiB |
| 6 PCK probe, macOS pack / Web pack | 0 / 0 | `MODE pack`, 37 files each, `PROBE OK`; `LOADER` and `SCENE` lines identical to the source tree |
| 7 exported macOS app, headless, release / debug | 3 / 3 | exit 0, 0 `ERROR` lines |
| 8 play check in an exported macOS build (scratch harness, real key events) | 5 (export and import about 15 more) | `PLAY OK`, same `STEP` lines as the source tree |
| **Total** | **173** | `PASS` |

**Not in this run (by design, see T8):** the Web build's real-browser key check (done separately in T8) and OS-level keystrokes into a macOS GUI window (unverified). **E2 (real art) not run.**

After the chain: `git status` in the worktree shows nothing (no stray `.uid`, no `builds/` content tracked); the Playwright screenshots from T8 were moved out of the worktree and are not committed.
The 1.19 GiB template download and install, done once in T1: 41 s download, 9 s unpack, 1 s copy.

Compared with the earlier T7 run (153 s, 4 steps fewer): the extra 20 s is the new play-check step.

## QA fix round 1 (2026-12-07)

Initial QA (one round, both reviewers on the whole lane diff): the Sonnet verifier said SHIP with no blockers and ten non-blocking items; Codex said NO_SHIP with four blockers. All were inside this lane and none needed a design decision. Fixed:

| Finding | Source | Fix |
|---|---|---|
| The play check's exit code was overwritten by the next Godot run, so an exported process printing `PLAY OK` and then crashing could pass; its seconds were also the source run's | Codex B4, verifier | `PLAY_RC` and `PLAY_SECS` are captured at once and `PLAY_RC` must be 0 |
| The pack was compared with the source only through a fixed `--require-present` list and the loader lines, so a missing runtime file outside it could pass | Codex B2 | the required list is now built from the source tree (every file under `data/`, `assets/`, `scenes/`, `scripts/` plus `icon.svg`, minus `.import`, `.uid`, hidden and `.md`); resources by `ResourceLoader.exists`, plain data by the file; every `.json` and `.txt` must also match byte for byte (`FILE res://<path> <size>`) |
| The Web build from the fresh clone was exported but never launched or fetched | Codex B1 | a local server serves `builds/web` and every file is fetched (HTTP 200, size equal, `index.wasm` is `application/wasm`); **it is still not run in a browser by the script**, and the script says so. The browser run (T8) stays a by-hand or tool check |
| The guard test whitelisted `csv` (the raw file is not packed) and skipped files the exclude filter drops | Codex B3, verifier | `csv` removed from the self-packed list; a plain-data file (`json`, `txt`, `csv`, `cfg`, ...) that the exclude filter drops now fails; the credential scan covers every section, not only `.options`, and `encryption_key` is a credential word; shown to fail on a raw `data/zz_demo.csv` |
| "`ALARM_SECONDS=0`" would disable the alarm | verifier | the script refuses an alarm below 1 as well as above 120 |
| The trap that "kills only its own children" killed nothing (`CHILD_PIDS` was never filled), and the handler did not exit | Codex, verifier | the claim is gone; the one background process, the Web server, is tracked and stopped by the trap on exit, INT and TERM |
| "writes only inside the scratch directory" was too strong (Godot writes editor settings and `user://` logs) | verifier | header says repo-side writes only |
| A failed clone printed the clone log (a URL could carry credentials) | Codex | the log is not printed; the failure names the log file |
| The exported-app boot ran from the clone (which holds `project.godot` and `.godot/`) | verifier | it runs from the work directory, like the play check |
| An export that exited 0 with `ERROR` lines passed | verifier | an `ERROR` line in an export log fails the step |
| Nothing pinned the suite group list against `tests/` | verifier | `test_every_test_directory_is_in_exactly_one_export_check_suite_group` (12 tests now); shown to fail on a new `tests/zzz_demo/` |
| Groups could run zero tests | owner, 2026-12-07 | a group must report more than zero passed tests |
| The docs said "release and debug" for the scripted play check; only release is scripted | verifier | DEV_STATUS, DECISIONS D-096 and `exports.md` now say the debug run was by hand in T8 |
| The `project.godot` line was called a "listed contract change, lanes.md §6", but §6 and ADR-0004 say that file is never part of one | verifier | D-092, `integrator.md` and T2's measurement text now say it is an owner exception |

Not changed (non-blocking, left as follow-ups): the Web debug build in a browser; the `*.txt` pattern is exercised with a synthetic path until E2; `--skip-suite` is labelled "NOT a full check" in its output.
Full grouped suite after the fixes: **1762 passed, 0 failed** (core 182, art 8, dialogue 107, encounter 414 at 89 s, integration 2, npc 400, puppy 487, world 162).

## E2 (T12): the chain on the integrated tree with real art (2026-12-07)

**This is a development-build check, not release approval.** Art PR #12 (`370aadd`) is merged to `main`; opening-flow and the other gameplay lanes are not, so the build still boots the debug quick-start.
The final playable build needs this verification again after the remaining gameplay lanes merge (owner, 2026-12-07). **26 of the 120 PNGs under `assets/` are named `PLACEHOLDER`** (Corgi, Beagle, Cooper,
fallback dog, neutral NPC), so this is not a release candidate (spec 05 §2, 06 §2.8).

**Integration.** `git fetch`: the planning docs (`mvp-plan.md`, specs, `lanes.md`, `CLAUDE.md`, `GAME_DESIGN.md`), `project.godot`, `.gitignore` and `export_presets.cfg` were unchanged on `origin/main` since the lane's base
`c1d6593`. `origin/main` (`f50dba1`) was merged into the branch: conflicts only in `DECISIONS.md`, `OPEN_QUESTIONS.md` and `DEV_STATUS.md`, resolved by keeping both sides (main's D-073, D-074, OQ-D22 to OQ-D28 and the merged art-pass-1 row
next to this lane's D-090 to D-098, OQ-D40 and the exports-e1 row). **The approved `import_etc2_astc=true` line is still in `project.godot`** (`grep` after the merge: line 99). `--import` after the merge: exit 0, 2 s.
Before the import, a boot smoke on the merged tree printed 9 `ERROR` lines (the new art was not imported yet, as `docs/lanes/art.md` predicts); after the import: exit 0, 0 `ERROR` lines.

**Probe extension for real art** (`export_probe.gd`, new `art` stage; identical output required for the source tree and both packs): every PNG under `assets/` loaded as a `Texture2D` with a size, every JSON under `assets/` parses, the
Monogram font loads with glyphs, `credits.txt` holds the Frakassets and CC BY 4.0 attribution, and the credits panel scene, instantiated from the pack, shows exactly that text. First run found a probe bug of mine (the panel's `_ready` had
not run yet when read; the probe now waits one frame). Result line in the source run, the macOS pack and the Web pack, identical: `ART textures=120/120 json=9/9 font=true credits_txt=true credits_panel=true`.

**The chain** (`docs/workflow/export-check.sh` from a fresh clone of the committed branch at `dba18ec`, every Godot run under the 120 s alarm, every suite group required to run more than zero tests): **`PASS`, 185 s.**

| Step | Seconds | Result |
|---|---|---|
| clone / import | 2 / 1 | fresh clone; exit 0 |
| suite `tests/puppy/` | 15 | 487 passed, 0 failed |
| suite `tests/encounter/` | **96** | 420 passed, 0 failed (**24 s under the alarm**, up from 90 s) |
| suite `tests/npc/` | 9 | 400 passed, 0 failed |
| suite core, art, dialogue, world, integration | 15 | **624 passed**, 0 failed (art alone is now 164) |
| suite total | 135 | **1931 passed, 0 failed** (1750 on `main` before #12, plus art's tests and this lane's 12) |
| boot smoke | 3 | exit 0, 0 `ERROR` lines |
| export macOS release / debug | 5 / 6 | exit 0; zips 60,928,452 / 65,602,796 bytes |
| export Web release / debug | 1 / 2 | exit 0; `builds/web` 40,544 KiB (`index.wasm` 39,514,754 B, `index.pck` 1,653,984 B) |
| probe macOS pack / Web pack | 0 / 0 | `MODE pack`, **168 files** in the pack, `PROBE OK`; **all 226 source runtime files present** and every `.json` and `.txt` byte-identical; `LOADER`, `SCENE` and `ART` lines identical to the source tree |
| Web fetch from a local server | 0 | 9 files, HTTP 200, sizes equal, `index.wasm` is `application/wasm` |
| exported macOS app headless, release / debug | 4 / 3 | exit 0, 0 `ERROR` lines |
| play check, exported macOS release build (scratch harness, real key events) | 6 | `PLAY OK`, same `STEP` lines as the source tree |

Pack growth from the real art: `index.pck` 1,037,076 B (E1) to **1,653,984 B** (+616,908 B, +59%); pack files 37 to 168 (the 37 counted only `data/` and `assets/`; the 168 now counts the same folders: 121 `.import` entries (120 textures and the font), 26 `.json`, 1 `.txt`, 9 `.gdc` and 11 `.remap`).
Packed art data: `assets/dogs/sheets.json` (3,746 B), `assets/emotes/emotes.json` (695 B), `assets/characters/npcs.json` (658 B) and `players.json` (952 B), `assets/credits/credits.txt` (1,438 B).

**`*.txt` is needed for real, shown on the actual file.** A Web export from a scratch copy with `include_filter="*.json"` only: the pack has 167 files, the probe fails with `required file missing: res://assets/credits/credits.txt`,
`credits.txt is missing or lacks the Frakassets / CC BY 4.0 attribution` and `the credits panel does not show credits.txt` (`ART ... credits_txt=false credits_panel=false`), and exits 1. With the committed filter all three pass.

**Visible checks with real art in the exported builds** (development builds, from the fresh clone's exports):
- **macOS app, movie-mode capture** (`--write-movie`, 90 frames, `--quit-after 90`, exit 0, 0 `ERROR` lines): the frames show the real tiles, the red-haired player sprite, bookshelves, the teal couch, props
  and the 2x indoor framing (frame 80 viewed), not a blank or graybox scene. The puppy is hidden behind the 16x32 player at spawn (known, OQ-D22).
- **Web build in a real browser** (Playwright Chromium, served from the fresh clone's `builds/web`): boot frame shows the same real art; keys: `F3`, `S` x3, `D` x2, `S` (turn), `E`. Overlay after the route: `scene: house`, `player: (7, 8) facing down`, `locks: dialogue`,
  `dialogue: open`. The screenshot shows the leash dialogue ("You take the leash down from its hook. Ready for later.") in the **Monogram UI font**, the golden Retriever with a `?` emote balloon beside the player, and the props. `Enter` twice: `locks: none`, `dialogue: closed`.
  Console: 3 messages, **0 errors, 0 warnings** (Godot version, WebGL 2.0 Compatibility, "single-threaded").
- **Credits panel:** there is no menu entry until opening-flow merges, so it was checked the way the pack contains it: instantiated from both packs by the probe (`credits_panel=true`, text equal to `credits.txt`). Not opened by a player key.

**Still unverified:** OS-level keystrokes into the macOS app's GUI window and a visible on-screen window (the movie capture renders frames, but the window itself was not looked at); the Web build beyond Chromium; performance;
16:10 and fullscreen (PD-1's own caveat). **Not E2 scope:** audio (none yet), the opening menus and the other gameplay lanes. These builds need the chain again after those lanes merge.

## QA fix round 2 (2026-12-07)

Targeted re-verification of fix round 1 and the E2 additions (the Sonnet verifier: SHIP, no blockers; Codex: all seven earlier findings FIXED, one new blocker). Codex's blocker was right: **the "byte-identical" claim for `.json` and `.txt` was only a size comparison**
(`FILE <path> <size>`), so a same-length change would have passed, and the claim was repeated in this file, the handoff and `exports.md`. Fixed: `export_probe.gd` prints `SHA256 <path> <hash>` (from `FileAccess.get_sha256`) for every packed `.json` and `.txt`, and
`export-check.sh` compares each source file's `shasum -a 256` with it. Checked on the E2 pack: **27 of 27** plain-data files (26 `.json`, 1 `.txt`) match; a one-letter change to `data/scenes.json` keeps the size (1836 bytes) and changes the hash. The E1 and E2 chain runs recorded above were made
before this fix, so where they say "byte-identical" they mean the sizes matched; **the chain was re-run after the fix** (section "E2, re-run after fix round 2").
Also fixed from the two reviews: the Web server start check confirms our own process is still alive (`kill -0`) and `curl` has timeouts; the source file list must have more than 50 entries (a wrong working directory cannot shrink the check); the closing "NOT COVERED" line no longer says
real art is untested; stale "11 tests", "E2 pending" and "contract change" wording in DEV_STATUS, D-095 and `exports.md`.

### E2, re-run after fix round 2 (2026-12-07)

`docs/workflow/export-check.sh` from a fresh clone of the committed branch at `b6b5a55` (integrated with art PR #12; development builds): **`PASS`, 186 s**, with the SHA-256 comparison. Suite 1931 passed in four groups (`tests/puppy/` 487, `tests/encounter/` 420 at 96 s, `tests/npc/` 400,
core/art/dialogue/world/integration 624), boot smoke 2 s, four exports, probes on both packs (`MODE pack`, 168 files, 226 source runtime files present, **json and txt SHA-256-identical**, `LOADER`, `SCENE` and `ART` lines identical to the source tree), Web files fetched (HTTP 200, sizes equal, `application/wasm`),
the exported macOS app boots headless in release and debug (0 `ERROR` lines), and the scripted play check passes in the exported release build. The results above for pack contents, art loading and the visible checks still hold: the builds are produced by the same code and the same data.

## Phase-boundary check before ship (2026-12-07)

`git fetch`: `origin/main` moved to `5efcb7c` ("PD-1 accepted (spec 10), plan §0 and statuses, reminders for 16:10 and export checks"). Changed: `CLAUDE.md` (lists spec 10), `docs/mvp-plan.md` (PD-1 settled, §7 art-pass-1 row marked delivered), `docs/specs/10-owner-decisions-2026-12-07.md` (new),
`docs/GAME_DESIGN.md`, `docs/OPEN_QUESTIONS.md` (OQ-G16), `docs/DEV_STATUS.md` (two rows). Reread: nothing conflicts with this lane's scope or contracts (PD-1 is house framing; the real 16:10 and fullscreen check stays pending and is not claimed here). The plan alignment sha in the lane's docs is now `5efcb7c`. The row of `mvp-plan.md` §7 for exports-e1 is unchanged and still describes the E1 scope.
