# Feature Handoff: exports-e1

Plan alignment: mvp-plan @ 5efcb7c · serves AC-13 · beats none · pending: none for this lane (phase-boundary check before ship, 2026-12-07: `origin/main` `5efcb7c` adds spec 10, which settles PD-1 (the 2x indoor framing accepted, the real 16:10 check still pending) and updates statuses; it does not affect this lane and was reread and merged)

## Goal
A runnable, documented export of the project for macOS (unsigned development build) and single-threaded Web, with the official 4.7.2 templates installed and a fresh-clone chain (clone, import, suite, boot smoke, export, run) that passes and is timed: E1 on `main` before art PR #12 (173 s) and **E2 on the tree integrated with #12 (185 s)**. Both are **development-build checks, not release approval.** Opening-flow and the other gameplay lanes are not merged, so the final playable build needs this chain again after they are.

## Files changed
24 files, +2068 / -9 (`git diff --stat origin/main...HEAD`; `origin/main` is `f50dba1`, art PR #12 merged in):

- `export_presets.cfg` (new): presets `macOS` and `Web`; `include_filter="*.json, *.txt"`; exclude `tests/* docs/* tools/* builds/* *.md ...`.
- `project.godot` (+1 line, **an owner exception, approved when asked**): `textures/vram_compression/import_etc2_astc=true` (Godot refuses arm64 macOS exports without it). Preserved through the merge with `main`.
- `.gitignore`, `builds/.gdignore`: `builds/*` plus `!builds/.gdignore` so exports are not imported.
- `tests/core/test_export_presets.gd` (+ `.uid`): 12 tests guarding the presets, the filter, credentials and the suite-group list.
- `docs/workflow/export-check.sh`, `export_probe.gd`, `export_play_probe.gd`, `export_play_build.py` (+ `.uid`s): the scripted chain, the packed-file probe (with an art stage), the play check.
- `docs/workflow/exports.md`, `docs/workflow/lanes.md` (§9, two rows), `README.md` (Build paragraph), `docs/lanes/integrator.md`.
- Sync docs: `docs/DECISIONS.md` (D-090 to D-098, A-040, A-041, `planned (exports-e1)`), `docs/OPEN_QUESTIONS.md` (OQ-D3 resolved; OQ-D5, D6, D16 updated; OQ-D40 new), `docs/DEV_STATUS.md`.
- `docs/features/exports-e1/`: design, progress, measurements (raw evidence), state, handoff, qa.
- Nothing under `scripts/`, `scenes/`, `data/` or `assets/` is touched.

## How to run
Templates are already installed on this Mac; elsewhere follow `docs/workflow/exports.md` §1 (download, verify SHA-512, install).

```sh
docs/workflow/export-check.sh /Users/ray/dev/puppy-companion-rpg-exports-e1 <new empty scratch dir> feat/exports-e1   # about 3 minutes, prints PASS
# single steps (from the repo root, after the import step):
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release macOS builds/macos/PuppyCompanionRPG-dev.zip
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release Web builds/web/index.html
# the guard test alone:
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- test_export_presets
```

## Expected behavior
- `export-check.sh` ends `PASS` (E2, 186 s after the last QA fix): suite in four bounded groups under the 120 s alarm, each running more than zero tests, **1931 passed, 0 failed** (`tests/encounter/` 96 s); boot smoke clean; four exports; the probe on both release packs: `MODE pack`, 168 files, **all 226 source runtime files present**, every `.json` and `.txt` SHA-256-identical to the source (27 files), and `LOADER`, `SCENE` and `ART` lines identical to the source tree (`ART textures=120/120 json=9/9 font=true credits_txt=true credits_panel=true`); the Web files fetched from a local server; the exported macOS app boots headless; the scripted play check passes in the exported release binary.
- Measured packer behavior: `.json` is packed with no filter, `.txt` is not. Shown on the real `credits.txt` from #12: with only `*.json` in the filter the file and the credits panel text are missing and the probe fails.
- The exported macOS app (movie-mode capture) and the Web build (real browser) show the real art; the Web dialogue is in the Monogram font; the player moves with a held key and the leash dialogue opens and closes; zero console errors.
- A deliberately broken pack makes the probe fail even though the repo still has the file; an emptied filter, a raw CSV, a pasted team id or a new unassigned test directory makes `test_export_presets.gd` fail.

## Test plan
Automated: `tests/core/test_export_presets.gd` (12 tests), the whole suite in bounded groups (1931 on the integrated tree), the boot smoke, `export-check.sh` (fresh clone, development builds).
Tool-driven or by hand, recorded in `measurements.md`: the Web build in a real browser (keys, dialogue, console, real art); the macOS movie capture; the failure demonstrations (probe, test, unassigned directory, alarm, alarm limits, missing `*.txt`).
**Not verified:** OS-level keystrokes into the macOS app's GUI window and a look at the on-screen window (the automation tool had no Accessibility or Screen Recording permission; I did not raise prompts); 16:10 and fullscreen; the Web build beyond Chromium; performance. **Owner check requested (about a minute):** open the unzipped app (right-click, Open), press F3, walk with WASD, press E at the leash hook beside the front door.

## Known risks
- `project.godot` has one new line (an owner exception to "lanes never edit it"). Without it no arm64 macOS export exists. Pinned by a test.
- 26 of the 120 PNGs are `PLACEHOLDER` art (Corgi, Beagle, Cooper, fallback dog, neutral NPC): these builds are not release candidates (spec 05 §2).
- The macOS build is unsigned and not notarized, with a placeholder bundle id (OQ-D40); another Mac needs right-click Open.
- `tests/encounter/` takes about 96 s, 24 s under the alarm; split it before it crosses. The script fails loudly on exit 142, on an unassigned test directory and on a group that runs zero tests.
- The play check walks today's debug quick-start route (A-041); opening-flow's menus will need it updated (an integrator file).
- The script's Web check fetches the files from a local server; it does not run the Web build in a browser.
- The 1.2 GiB `.tpz` and 1.9 GiB unpacked templates remain in the session scratchpad because the delete command was denied; the installed templates are verified and complete.
- Run on macOS arm64 only (scripts use BSD `stat`).

## Open questions
- OQ-D40: the real bundle id, signing and notarization for a shared build.
- OQ-D5 (CI) and the rest of OQ-D6: deferred by the owner; proposal in `design.md` §7.
- Repeat the chain after opening-flow and the other gameplay lanes merge (the final playable build).
