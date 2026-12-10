# Integrator lane notes

Running notes for the integrator lane (`export_presets.cfg`, `.gitignore`, `docs/workflow/`, `README.md`, `tests/core/`, `scripts/core/` through the contract-change protocol). Append, don't rewrite
(lanes.md §7). Decisions live in `docs/DECISIONS.md`; this file points at them.

## exports-e1 (2026-12-07, branch `feat/exports-e1`)

Full text: `docs/features/exports-e1/design.md`, evidence: `docs/features/exports-e1/measurements.md`, how-to: `docs/workflow/exports.md`.

### Contract changes

One, an **owner exception**, approved when asked at T2 (2026-12-07). lanes.md §6 and ADR-0004 say a lane never edits `project.godot` and that editing it is never part of a contract change, so §6 is not the mechanism here: the owner's answer is. It is listed here, in D-092 and in the PR so the planning chat can see it:

- **`project.godot`, `[rendering]`: added `textures/vram_compression/import_etc2_astc=true`.** Why: Godot refuses an arm64 or universal macOS export without it ("Cannot export for universal or arm64 if ETC2 ASTC
  texture format is disabled"), and the owner's Mac is arm64 with no Rosetta, so an x86_64-only build could not be run or verified. Effect measured in a scratch copy: one changed line, no `.import` file
  changed, import still exit 0, the exported app boots. No autoload, input or display change. Lanes affected: none (no script reads it). `tests/core/test_export_presets.gd` pins it.
- `.gitignore`: `builds/` became `builds/*` plus `!builds/.gdignore`, and `builds/.gdignore` is tracked, so Godot does not import exported PNGs under `builds/`.

No `scripts/core/` change, no autoload, no `class_name`.

### Ids claimed (collision notes)

D-090 onward, A-040 onward, OQ-D40 onward (opening-flow now uses D-083 to D-089, A-032 to A-039 and OQ-D29 to OQ-D39; art-pass-1b has D-069 to D-073 and OQ-D22 to OQ-D26). Whoever merges second renumbers.

### What the next chats need

- **Every lane that adds a runtime-read data file type** (anything opened with `FileAccess` or `DirAccess` that is not a Godot resource, such as `.txt`, `.cfg`, `.dat`) must add a pattern to
  `include_filter` in both presets of `export_presets.cfg` (an integrator file: request it here). `tests/core/test_export_presets.gd` fails with the file name when one is missing. `.json` is packed by Godot
  anyway (measured), and is listed in the filter as a guard.
- **audio-m1:** audio files are Godot resources (`.ogg`, `.wav` import and pack by themselves); no filter change is expected. Unverified until an audio file exists. The single-threaded Web build is the one
  with audio risk (Godot docs); test it there.
- **art-pass-1b (PR #12) merged:** E2 ran on the integrated tree and passed as a development-build check (`docs/workflow/exports.md` §7). `assets/credits/credits.txt` **needs** the `*.txt` pattern already in the presets; shown on the real file.
- **Any lane adding a `tests/<dir>/`:** `export-check.sh` fails until the directory is put in a suite group (`GROUPS_LIST` in `docs/workflow/export-check.sh`), keeping each group well under the 120 s alarm.
  Today `tests/encounter/` alone takes about 90 s, 30 s under the alarm.
- **opening-flow:** its `main.gd` / menu changes will change what boots; the play check (`docs/workflow/export_play_probe.gd`) walks the quick-start house route (spawn (5, 5), leash hook at (7, 9)) and
  will need updating when the boot flow starts at a menu. That is an integrator file; ask here.

### Suggestions for the planning chat (this lane does not edit `CLAUDE.md` or `mvp-plan.md`)

1. **CLAUDE.md, Commands table:** add an Export row and a Check-a-build row, the same two rows that are now in `docs/workflow/lanes.md` §9.
2. **CLAUDE.md and README.md, Commands and Tests:** the single full-suite command no longer fits the 120 s alarm (1761 tests, about 125 s in four processes). The owner ruled for bounded directory groups with the
   same alarm (checkpoint 2); `docs/workflow/export-check.sh` has the grouping, and OQ-D16 can say so.
3. **OQ-D3 is resolved by this lane, OQ-D6 is partly answered (exports ran from a fresh clone), OQ-D5 stays open (CI deferred by the owner).**

### Open items

- **Template scratch files:** the 1.2 GiB `.tpz` and 1.9 GiB unpacked copy in the session scratchpad could not be deleted by this session (the delete command was denied by the permission system). The installed templates are
  complete and verified. The owner can remove those scratch directories.
- **macOS GUI check:** OS-level keystrokes into the exported app's window are unverified (no Accessibility or Screen Recording permission for the automation tool). One-minute manual check requested in the PR.
- **Repeat the chain** (`docs/workflow/export-check.sh`) after opening-flow and the other gameplay lanes merge: the final playable build needs its own verification. `tests/encounter/` is now about 96 s, 24 s under the 120 s alarm: split it before it crosses.

### After the merge (PR #14, `e63694e`, 2026-12-07)

- **Merged.** Ids D-090 to D-098 are `active`; A-040, A-041 and OQ-D40 stand. Suite 1931 passed in eight single-directory groups on merged `main`, boot smoke clean.
- **Owner's acceptance of the Mac check:** the exported macOS release template was run in a visible window with movie capture and real key events (S, D, S, E, Enter) through a scratch harness build: the window drew the real art, the player moved, and the leash dialogue opened and advanced. A physical keystroke from the keyboard to the app window was not tested; the owner accepted this instead (2026-12-07).
- **opening-flow, when it incorporates `main`:** keep `export_presets.cfg`, the `import_etc2_astc=true` line in `project.godot`, `builds/.gdignore` and the `builds/*` and `!builds/.gdignore` lines in `.gitignore`, and `docs/workflow/export*`. Run `tests/core/test_export_presets.gd` (it pins all of them and the suite-group list). Opening replaces the boot flow, so `docs/workflow/export_play_probe.gd` (A-041) needs its route updated; ask here, it is an integrator file.
- **Still pending:** CI (OQ-D5, deferred), signing and the real bundle id (OQ-D40), the real 16:10 and fullscreen check, and the final-build verification after the remaining gameplay lanes merge (rerun `docs/workflow/export-check.sh` and the Web and macOS play checks in `docs/workflow/exports.md`). The denied cleanup of the scratch template download (1.2 GiB `.tpz`, 1.9 GiB unpacked) in the lane session's scratchpad is left for a separate, explicit step.
- **QA follow-ups (non-blocking, from both reviewers):** the Web server start check in `export-check.sh` could confirm that its own process bound the port (a `kill -0` check exists, a race window remains, and it fails closed); `stat -f %z` and `shasum` assume macOS; the Web debug build was not run in a browser; the `art` stage of the probe hardcodes the Frakassets credit text and the Monogram path (a credits wording change gives a false failure, not a false pass); `tests/encounter/` takes 96 to 98 s, 22 to 24 s under the alarm, so split it before it crosses.


## camera-fix (2026-12-08, branch `feat/camera-fix`, spec 11 lane 1)

Full text: `docs/features/camera-fix/design.md`, cause: `root-cause.md`, evidence: `evidence/before.md`, `evidence/after.md`,
`evidence/matrix.md`, `evidence/owner-clips.md`. Decision: D-180 (`planned (camera-fix)`). Open: OQ-D120.

### Contract changes

One, in shared core (lanes.md §6), additive:

- **`scripts/core/follow_camera.gd`:** new `const SNAP_BIAS := 1.0 / 64.0` and `static func compute_snap_offset(viewport_px: Vector2,
  zoom_v: Vector2) -> Vector2`, `const CLAMP_EPS` and `static func compute_bias(center, viewport_px, zoom_v, limits) -> Vector2`;
  the camera now **owns its Camera2D `offset`**: `SNAP_BIAS / zoom` on each viewport axis whose pixel size is odd **while that
  axis is clamped or pinned**, 0 on a free axis and on even axes, re-decided on its transform change (NOTIFICATION_TRANSFORM_CHANGED,
  the same frame as the step tween), in `refresh()` and on viewport resize. Why: with pixel snapping Godot rounds the
  canvas origin up on an odd axis, and the bottom/right clamp's float32 error made the picture jump one pixel for a frame (the
  fullscreen south-edge shake, 480×301). Every existing name and meaning is unchanged; `get_screen_center_position()` on a clamped
  odd axis is now `compute_position() + compute_snap_offset()` (1/64 px, never visible), exact elsewhere. Lanes affected: none (no caller sets `offset`;
  `scene_router.gd` and `camera_focus.gd` keep calling `follow` / `zoom` / `refresh()`). lanes.md §8 camera row, §10 FollowCamera
  row and technical-design §3 updated.
- **Listed test expectation change (R9b-6):** `tests/core/test_display_fill.gd:151` (a 480×311 view, odd height) expects
  `compute_position() + compute_snap_offset()`; exact, not loosened. New: `tests/core/test_camera_edge_stability.gd` (red on the
  unfixed code at odd sizes, green after).

No `project.godot`, stretch, filter or snap setting change; no autoload, no `class_name`; no other lane's paths.

### Tools left for the next chats (docs/workflow)

- `shake_measure.py`: per-decoded-frame jump measurement with real timestamps (video or movie folders), refuses mismatches and
  ambiguous regions. `camera_probe.gd`: scripted walks with a per-frame engine log linked to movie frames (`--window fullscreen |
  WxH | fit | keep`). See seeing-the-game.md, "Measuring camera jumps".
- A real screen recording works from this session: `screencapture -x -v -V <s> out.mov` (Screen Recording permission was already
  granted); cut a segment losslessly (`ffmpeg -i in.mov -ss A -to B -fps_mode passthrough -an -c:v ffv1 seg.mkv`) before
  measuring, because desktop and transition frames are refused as ambiguous. Recordings show the whole desktop: keep them in scratch,
  never in the repo.

### After the merge

- Flip D-180 to `active`. REMINDERS R3 (main checkout, untracked) is the coordinator's to close.
