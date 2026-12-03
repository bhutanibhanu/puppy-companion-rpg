# Feature Handoff: art-pass-1 (PR 1 of 2: import proof)

Plan alignment: mvp-plan @ d2f5aac · serves AC-11, AC-12, AC-13 · beats 1–5 (the art for every beat) · pending: PD-1 (final acceptance of the 2× indoor framing)

## Goal
Prove that a tile sheet, a human sheet and the Monogram font load through real Godot scene resources from a fresh clone, with the suite and boot smoke passing, and write down the reproducible import procedure (OQ-D6). PR 2 (art integration) is a separate branch after this merges.

## Files changed
Run `git diff --stat main..HEAD`. In short:
- `assets/proof/`: `import_proof.tscn` plus the three proof files and their committed `.import` files (font import: no antialiasing, no hinting, subpixel positioning disabled).
- `tests/art/`: `import_check.gd` (pre-check), `test_import_proof.gd` (8 tests), and the `.uid` files of those two scripts.
- `CREDITS.md` (new): the three files with author, source, licence, version, changes.
- `docs/lanes/art.md` (new): procedure, measured times, troubleshooting, paste-ready lines for the integrator, discovery-animal record for world-m2.
- `docs/DECISIONS.md` (D-060, `planned`), `docs/OPEN_QUESTIONS.md` (OQ-D6 narrowed), `docs/visual-direction.md` §4, `docs/DEV_STATUS.md`.
- `docs/features/art-pass-1/` (design, progress, state, this file).
- No code under `scripts/`, `scenes/`, `data/` or `project.godot` changed.

## How to run
```
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
```
Fresh-clone check: `git clone <repo> <dir>`, check out `feat/art-pass-1`, run the three commands above in `<dir>`.

## Expected behavior
- Fresh clone, import step then suite: import exit 0 in 2–3 s, `601 passed, 0 failed`, boot smoke exit 0 with zero `ERROR` lines.
- Fresh clone without the import: `600 passed, 1 failed`; the one failure is `test_a_import_has_run` and its message names the three files and `docs/lanes/art.md`. No script error, no hang.
- The game itself is unchanged: nothing in `scripts/`, `scenes/` or `data/` references the proof files.

## Test plan
Automated (`tests/art/test_import_proof.gd`): the pre-check on a file with no import, and on an import that points at a missing imported file; scene nodes reference the imported resources by `res://` path (Sprite2D region, AtlasTexture at pitch 17, Label size 16 with Monogram); sheet sizes 968×526 and 64×128; both `.import` files lossless with no mipmaps, project default filter Nearest and no node override; font glyphs `?`, `!`, ellipsis, em dash and the three render settings read from the loaded `FontFile`.
Measured by hand (recorded in D-060 and `docs/lanes/art.md`): the fresh-clone chain with and without the import.
Not covered: CI and exports (OQ-D5, OQ-D3, exports-e1); the boot smoke failing on an un-imported texture (first exercised in PR 2, when art enters actor scenes); `get_image()` pixel check is skipped when the headless renderer returns no image.

## Known risks
- **The import hang was environmental.** A stack sample showed the old `--import` blocked in a macOS camera-service call; it cleared after the owner's restart and macOS update (which of the two is not isolated). It rests on one boot session. If it returns, see `docs/lanes/art.md`.
- **The import creates untracked files** (a `.uid` per script, `icon.svg.import`, `placeholder_tiles.png.import`). `lanes.md` §5 says to commit `.uid` files, but `main` tracks none. Left as an integrator decision; lanes should `git add` explicit paths.
- `CLAUDE.md`, `README.md` and `lanes.md` still say headless import hangs; the integrator owns them. Paste-ready replacements are in `docs/lanes/art.md`.

## Open questions
- **PR 1 must not merge until the owner confirms the import instructions reached the planning chat** (`docs/lanes/art.md`, "paste-ready lines").
- Integrator: track or ignore `.uid` files (see above).
- OQ-D6 stays open for CI and exports; mark it resolved once those have run the same step.
