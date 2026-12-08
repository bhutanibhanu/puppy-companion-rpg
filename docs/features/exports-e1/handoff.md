# Feature Handoff: exports-e1

Plan alignment: mvp-plan @ c1d6593 · serves AC-13 · beats none · pending: none for this lane (E2 pending art PR #12)

## Goal
A runnable, documented export of `main` for macOS (unsigned development build) and single-threaded Web, with the official 4.7.2 templates installed and a fresh-clone chain (clone, import, suite, boot smoke, export, run) that passes and is timed. **E1 only: E2 (real art) is pending until art PR #12 merges, and nothing here claims art or export integration passed.**

## Files changed
23 files, +1838 / -8 (`git diff --stat main...HEAD`):

- `export_presets.cfg` (new): presets `macOS` and `Web`; `include_filter="*.json, *.txt"`; exclude `tests/* docs/* tools/* builds/* *.md ...`.
- `project.godot` (+1 line, **owner-approved contract change**): `textures/vram_compression/import_etc2_astc=true` (Godot refuses arm64 macOS exports without it).
- `.gitignore`, `builds/.gdignore`: `builds/*` plus `!builds/.gdignore` so exports are not imported.
- `tests/core/test_export_presets.gd` (+ `.uid`): 11 tests guarding the presets.
- `docs/workflow/export-check.sh`, `export_probe.gd`, `export_play_probe.gd`, `export_play_build.py` (+ `.uid`s): the scripted chain, the packed-file probe, the play check.
- `docs/workflow/exports.md`, `docs/workflow/lanes.md` (§9, two rows), `README.md` (Build paragraph), `docs/lanes/integrator.md`.
- Sync docs: `docs/DECISIONS.md` (D-090 to D-098, A-040, A-041, `planned (exports-e1)`), `docs/OPEN_QUESTIONS.md` (OQ-D3 resolved; OQ-D5, D6, D16 updated; OQ-D40 new), `docs/DEV_STATUS.md`.
- `docs/features/exports-e1/`: design, progress, measurements (raw evidence), state, handoff, qa.
- Outside the integrator lane: nothing. No file under `scripts/`, `scenes/`, `data/` or `assets/` is touched.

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
- `export-check.sh` ends `PASS`: import 2 s, suite 125 s (four bounded groups, **1761 passed, 0 failed**), boot smoke 2 s, four exports (1 to 6 s each), the probe on both release packs (`MODE pack`, 37 files, `PROBE OK`, loader and scene lines identical to the source tree), the exported macOS app boots headless (exit 0, 0 `ERROR`), the scripted play check passes (`PLAY OK`, same `STEP` lines as the source tree).
- Measured packer behavior: all 22 `.json` files are packed with no filter; `.txt` is not (so `*.txt` is what `credits.txt` from #12 needs).
- The Web build, loaded in a real browser, shows the house, moves the player with a held key and runs the leash dialogue; zero console errors.
- A deliberately broken pack (one data file removed in a scratch copy) makes the probe fail even though the repo still has the file; an emptied `include_filter` or a pasted team id makes `test_export_presets.gd` fail.

## Test plan
Automated: `tests/core/test_export_presets.gd` (11 tests), the existing suite in bounded groups (1750 existing tests unchanged), the boot smoke, and `export-check.sh` itself (fresh clone, development builds).
Manual or tool-driven, recorded in `measurements.md`: the Web build in a real browser (keys, dialogue, console); the failure demonstrations for the probe, the test, the unassigned test directory, the alarm and the alarm-above-120 refusal.
**Not verified:** OS-level keystrokes into the macOS app's GUI window, and any visible rendering of the macOS window (the automation tool had no Accessibility or Screen Recording permission; I did not raise prompts). The macOS play check ran scripted real key events in the exported release and debug binaries through a scratch harness build. **Owner check requested:** open the unzipped app (right-click, Open), press F3, walk with WASD, press E at the leash hook beside the front door.

## Known risks
- `project.godot` has one new line. If the owner prefers not to carry it, macOS arm64 export stops working (the lane's only alternative was an unrunnable x86_64 build). Pinned by a test.
- The macOS build is unsigned and not notarized, with a placeholder bundle id (OQ-D40); another Mac needs right-click Open.
- `tests/encounter/` takes about 90 s, 30 s under the alarm; a slower machine may need that group split (the script fails loudly on exit 142 and on an unassigned test directory).
- The play check walks today's debug quick-start route (A-041); opening-flow's menus will need it updated (an integrator file).
- The 1.2 GiB `.tpz` and 1.9 GiB unpacked templates remain in the session scratchpad because the delete command was denied; the installed templates are verified and complete.
- The scripts were run on macOS arm64 only. The Web path was exercised only in Chromium.

## Open questions
- OQ-D40: the real bundle id, signing and notarization for a shared build.
- OQ-D5 (CI): deferred by the owner; proposal in `design.md` §7.
- **E2 (T12): pending art PR #12.** After it merges, continue in this branch (merge `origin/main`, then the steps in `docs/workflow/exports.md` §7), or a follow-up branch the owner approves.
