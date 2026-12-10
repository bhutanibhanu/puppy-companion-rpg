# Exporting and checking a build

_Written by exports-e1 (integrator lane), 2026-12-07. Every number below is from `docs/features/exports-e1/measurements.md` (Godot 4.7.2, macOS on Apple Silicon)
and is marked unverified where it is not._

**These are development builds.** The macOS build is unsigned and not notarized, with a placeholder bundle id. The Web build is single-threaded. Nothing here is a
release candidate or an approval to ship (any release with placeholder art needs the owner's approval, spec 05 §2 and 06 §2.8). **E2 (the same check with real art) ran on 2026-12-07 on the tree integrated with art PR #12, and passed as a development-build check** (section 7); it is not a release approval, 26 of the 120 PNGs
are `PLACEHOLDER` art, and the build must be checked again after opening-flow and the other gameplay lanes merge.

## 1. One-time setup: the export templates

Godot needs the export templates for its exact version, in `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` (the folder name is the version).
They are not in the repo and are never committed.

```sh
# in a NEW EMPTY scratch directory, outside the repo
BASE=https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable
curl -fsSLO $BASE/SHA512-SUMS.txt
curl -fsSLO $BASE/Godot_v4.7.2-stable_export_templates.tpz        # 1,281,349,702 bytes; 41 s measured
grep ' Godot_v4.7.2-stable_export_templates.tpz$' SHA512-SUMS.txt  # the official hash
shasum -a 512 Godot_v4.7.2-stable_export_templates.tpz            # must print the same hash. STOP if it does not.
mkdir unpacked && unzip -q Godot_v4.7.2-stable_export_templates.tpz -d unpacked   # 9 s; a templates/ folder, 35 files, 1.9 GiB
cat unpacked/templates/version.txt                               # 4.7.2.stable
mkdir -p "$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
cp -R unpacked/templates/. "$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable/"
```

Measured 2026-12-07: the hash matched (`ca4d71c4…b84079`), install about 1 minute in all. Delete the scratch directory afterward. The Web preset uses `web_nothreads_*.zip`, the macOS
preset `macos.zip`; both are in the archive.

## 2. Export

Run from the repo root. Exports go to `builds/` (ignored by Git, and `builds/.gdignore` keeps Godot from importing the exported PNGs). Run the import step first in a fresh clone or worktree.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
perl -e 'alarm 120; exec @ARGV' $GODOT --headless --path . --import                                   # once per clone or worktree
perl -e 'alarm 120; exec @ARGV' $GODOT --headless --path . --export-release macOS builds/macos/PuppyCompanionRPG-dev.zip   # about 5 s, 60 MB
perl -e 'alarm 120; exec @ARGV' $GODOT --headless --path . --export-release Web   builds/web/index.html                    # about 2 s, 40 MB
# --export-debug is the same with the debug template (errors print more). Preset names are exactly `macOS` and `Web`.
```

| Preset | Settings (see `export_presets.cfg`, guarded by `tests/core/test_export_presets.gd`) |
|---|---|
| `macOS` | universal (x86_64 + arm64), zip, `codesign/codesign=0` (the template binary arrives pre-signed by the Godot project; the preset adds no signature), notarization off, bundle id `com.example.puppycompanion` (placeholder, OQ-D40) |
| `Web` | single-threaded (`variant/thread_support=false`), no extensions, no PWA |

`project.godot` carries one export-related setting, `textures/vram_compression/import_etc2_astc=true`: Godot refuses to export for arm64 or universal macOS without it, and this Mac is arm64 with
no Rosetta (an owner exception to "lanes never edit `project.godot`", exports-e1 T2; it changed no `.import` file).

## 3. What an export needs (read this when you add a data file)

The export filter is "all resources" with `include_filter="*.json, *.txt"` and `exclude_filter="tests/*, docs/*, tools/*, builds/*, *.md, HANDOFF.md, REMINDERS.md"`.

**Measured on 4.7.2** (the probe on both packs, then samples in a scratch copy):

| File the game reads at runtime | Packed with no include filter? |
|---|---|
| `.json` (all 22 under `data/` and `assets/`) | **Yes**, unchanged (same names and byte lengths as the source). Godot treats JSON as a resource. |
| `.txt` (for example `assets/credits/credits.txt`, which art PR #12 reads) | **No.** Without a `*.txt` pattern the file is silently missing from the build. |
| `.cfg`, `.dat`, `.md` | No. Add a pattern if the game ever reads one. |
| `.csv` | Converted by Godot into a translation resource (`.csv.import` and `.translation`); the raw file is not packed. |
| `.png`, `.ttf`, `.tscn`, `.gd` | Packed as imported or remapped resources. |

So **any new file type that code opens with `FileAccess` or `DirAccess` must be matched by `include_filter` in both presets.** `tests/core/test_export_presets.gd` fails, naming the file, when a file under
`data/` or `assets/` has an extension Godot does not pack by itself and no pattern covers it. Nothing under `tests/`, `docs/`, `tools/` or `builds/` may be read at runtime (the same test scans for it).

## 4. Check that a build works

**Scripted chain** (about 6 minutes with the five suite groups (four groups took 302 s, measured 2026-12-08); from a fresh clone of the committed branch, in a new scratch directory):

```sh
docs/workflow/export-check.sh <repo path or URL> <new scratch dir> [branch]
```

It runs: clone, import, the suite in five bounded groups (`GROUPS_LIST` in `export-check.sh`; each its own process under the 120 s alarm, each about 60 to 70 s; exit 142 is reported as a timeout failure; a test file in no group, in two groups, or a listed file that no longer exists fails the run; `export-check.sh --check-groups-only` checks that in seconds without Godot),
boot smoke (every group must print `N passed, 0 failed` with N > 0, a PASS line for every `func test_` method of its files, and the groups' total must equal the discovered count), both exports in release and debug, the PCK probe on both release packs (every runtime file of the source tree must be in the pack, and the `.json` and `.txt` files SHA-256-identical), the Web files fetched from a local server (status, size, wasm type; **not run in a browser**), the exported macOS app's headless boot, and a play check in the exported macOS release build. It prints each step's seconds
and `PASS` or `FAIL <step>`. Measured 2026-12-07 at 173 s total; step table in `docs/features/exports-e1/measurements.md` (T9). `--skip-suite` is for development and prints that the run is not a full check.

**What each layer proves**

| Layer | Tool | Proves | Does not prove |
|---|---|---|---|
| Packed files | `docs/workflow/export_probe.gd`, run from an empty directory with `--main-pack <pck>` and `--expect-pack` | the pack holds every file the game reads; the real loaders (including the dialogue and NPC **folders**) read the packed data with empty `get_errors()` and the same ids and counts as the source tree. It fails if `res://` is a source folder (no source fallback), and it was shown to fail on a pack with one data file removed. | that the binary runs |
| Boot | the exported app with `--headless --quit-after 300` (script), a browser for Web | the exported engine starts the game with no `ERROR` lines | input |
| Input (macOS, scripted) | `docs/workflow/export_play_probe.gd` plus `export_play_build.py`: a scratch copy of the project, main scene replaced by a harness that plays a route with real key events, exported with the macOS template | in an exported binary the keys move the player, E opens the leash ask `house.leash`, Enter closes it, the leash sequence runs, the result `house.leash_clipped` opens (bounded wait) and Enter closes it, and `day1.has_leash` and `leash.attached` are true, with the same STEP lines as the source tree | that macOS delivers a person's keystrokes to the window, or that the window draws correctly |
| Input (Web) | by hand in a browser: serve `builds/web` with `python3 -m http.server 8765 --bind 127.0.0.1 --directory builds/web`, open `http://127.0.0.1:8765/index.html`, press F3, hold S about 120 ms per step | the Web build moves the player and runs a dialogue (verified 2026-12-07 with the Playwright browser; zero console errors) | |

**By hand, once per build you intend to hand to someone (the macOS window check, about one minute):** unzip `PuppyCompanionRPG-dev.zip`, open the app, press F3, walk with WASD or the arrow keys, and press E
at the leash hook beside the front door. **This is unverified so far** (the automation tool had no Accessibility or Screen Recording permission, 2026-12-07).

## 5. Running a build on another Mac

The app is unsigned, so Gatekeeper blocks a downloaded copy. Right-click the app and choose Open, or run `xattr -dr com.apple.quarantine "Puppy Companion RPG.app"`. Running it from a terminal on the Mac that built it
needs neither (measured: the exported app starts with `--headless`). The Web build needs an HTTP server (localhost or HTTPS); it does not need COOP/COEP headers because it is single-threaded.

## 6. Known limits

- Development builds only: unsigned, not notarized, placeholder bundle id (OQ-D40 for the real one), no installer or dmg.
- The Web build is single-threaded, so it is more exposed to audio and performance problems (there is no audio yet). Performance was not measured.
- A visible-window check of the macOS app and OS-level keystrokes are unverified.
- The probe and play probe cannot see an engine-level `SCRIPT ERROR` on their own; `export-check.sh` fails on one.
- CI is not set up (OQ-D5, deferred by the owner, proposal in `docs/features/exports-e1/design.md` §7).
- An exported binary ignores `-s`, which is why the play check uses a harness build.

## 7. E2: the same check with real art (done 2026-12-07 on the tree integrated with art PR #12; repeat after the other gameplay lanes merge)

Steps (each was run; numbers are in `docs/features/exports-e1/measurements.md`, "E2"):

1. Merge `origin/main` into the branch and run the import step (new PNGs, `.import` files and fonts). Without the import a boot smoke prints `ERROR` lines for the art. Keep `textures/vram_compression/import_etc2_astc=true` in `project.godot`.
2. Run `tests/core/test_export_presets.gd`: it fails if a new `.txt` or other plain file is not covered by the include filter.
3. Run `docs/workflow/export-check.sh` from a fresh clone of the committed tree (about 3 minutes). Every suite group must run more than zero tests. The probe now has an `art` stage: every PNG loads as a texture with a size, the JSON parses, the Monogram font loads,
   `credits.txt` has the attribution and the credits panel shows it. Its `ART` line must equal the source tree's.
4. Look at the exported builds: a movie-mode capture of the macOS app (`<app binary> --write-movie <dir>/f.png --fixed-fps 30 --max-fps 30 --quit-after 90`, then view a frame) and the Web build in a browser with keys (section 4).
5. The result is a development-build check. The `PLACEHOLDER` art still needs the owner's approval for any release.

Result 2026-12-07: `PASS` in 185 s, 1931 tests, 168 files per pack with all 226 source runtime files present, `ART textures=120/120 json=9/9 font=true credits_txt=true credits_panel=true` for the source tree and both packs, `index.pck` 1,653,984 bytes (was 1,037,076), real art visible in the macOS capture and the Web
browser run, dialogue in the Monogram font, 0 console errors. `*.txt` was shown necessary on the real `credits.txt` (without it the file, and the credits panel text, are missing from the build).

## 8. Troubleshooting seen in this lane

| Symptom | Cause and fix |
|---|---|
| `Cannot export for universal or arm64 if ETC2 ASTC texture format is disabled` | the `import_etc2_astc` project setting is missing (section 2) |
| `.import` files appear next to exported PNGs under `builds/` | `builds/.gdignore` is missing |
| An exported build is missing a text or data file, with no error at export time | the file type is not matched by `include_filter` (section 3) |
| `Godot ... -s` on an exported binary runs the game forever (exit 142) | exported binaries ignore `-s` (section 4, Input) |
| The suite exits 142 | a test group is over the 120 s alarm: split the group in `export-check.sh` (never raise the alarm) |
