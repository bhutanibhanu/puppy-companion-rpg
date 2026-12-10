# Feature Handoff: camera-fix

## Goal
Reproduce the southern-edge shake (spec 11 lane 1), prove its cause in the engine, fix it, and close it only with before/after
evidence and regression coverage, keeping crisp integer scaling, nearest filtering, the child-camera rule (D-023) and the framing.

## Files changed
`git diff --stat origin/main..HEAD` (main at 90a3c20), grouped:

- **Code (shared core, contract change):** `scripts/core/follow_camera.gd`: `SNAP_BIAS`, `CLAMP_EPS`, `compute_snap_offset()`,
  `compute_bias()` (clamp-only, QA round 1), `_apply_snap_offset()` called from `_notification(TRANSFORM_CHANGED)`,
  `refresh()` and `_on_viewport_size_changed()`, header contract paragraph.
- **Tests:** `tests/core/test_camera_edge_stability.gd` (+240, 7 tests, new), `tests/core/test_display_fill.gd` (one listed
  expectation, line 151, exact).
- **Tools (docs/workflow):** `shake_measure.py` (+561), `camera_probe.gd` (+437), `seeing-the-game.md` (+22).
- **Feature folder:** `design.md`, `progress.md`, `state.json`, `root-cause.md`, `renderer_probe.gd`, `evidence_align.py`,
  `evidence/` (before.md, after.md, matrix.md, owner-clips.md, trimmed CSV logs, tool reports, 4 PNG crops, `.gdignore`).
- **Sync docs:** `DECISIONS.md` (D-180 planned), `OPEN_QUESTIONS.md` (OQ-D120), `DEV_STATUS.md`, `lanes/integrator.md`,
  `technical-design.md` (FollowCamera row), `workflow/lanes.md` (§8 camera, §10 FollowCamera rows).
- 66 files, about 26,000 lines, nearly all of it evidence logs and reports; the code change is 33 lines.

## How to run
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .`, make the window fullscreen (green button or Ctrl+Cmd+F), leave the
  house, walk to the neighborhood's south edge and walk down and up repeatedly. Before the fix the whole picture jumped 1 px
  (6 screen px) for single frames; now it stays still.
- Tests: the five bounded groups (CLAUDE.md), the new file alone:
  `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- tests/core/test_camera_edge_stability.gd`
- Evidence re-run: `docs/workflow/seeing-the-game.md`, "Measuring camera jumps" (probe + tool); `evidence/before.md` commands.

## Expected behavior
- On a viewport axis of odd pixel size (fullscreen below the notch 480×301, windows giving 481 or 273), FollowCamera's `offset`
  is `SNAP_BIAS / zoom` (1/64 viewport px) on that axis while the view is clamped there (map edge, or pinned on a small map);
  0 while the view follows the player on that axis, and 0 on even axes. The snapped canvas origin of a clamped axis never changes
  while the player walks (it flipped between −147 and −146 before).
- Nothing visible moves: same framing (house and neighborhood snapped origins identical before/after), same pixels, no smoothing,
  camera still a child of the player.
- `get_screen_center_position()` on a clamped odd axis = `compute_position() + compute_snap_offset()` (1/64 px); exact on a free
  axis, so a followed player is drawn exactly where Godot draws it without this fix.

## Test plan
- Automated: `test_camera_edge_stability.gd` (10 tests): the engine snap model (pinned against the renderer probe's measured rule), the
  helper values, the bias arithmetic for whole-pixel origins with ±4 ulp error, offset tracking across resize and zoom, a clamp
  sweep at all four edges for six view sizes × zooms 1–3 on a real Camera2D, the house pinned axes, and a real GridMover walk
  down/up at the south edge (480×301, 480×270, 481×271; zoom 1 and 2) sampled every frame, including the no-lag check on the free
  axis; QA round 1: the clamp-only rule (`compute_bias`) and a free-axis sweep checking that the player is drawn exactly where
  the engine draws it with no offset (red on the constant-bias code), and a sweep through both clamp thresholds against the
  exact-arithmetic picture (red with no bias and with the constant bias). Red on the unfixed code (odd sizes), green after (T6, F1).
- Manual/captured (done): `evidence/after.md` (real fullscreen, movie frames and a real screen recording: 131 → 0 and 53 → 0
  pops), `evidence/matrix.md` (edges, odd width/height, real default window, resize, toggle, house at 2×).
- Still manual: a real mouse drag of the window edge, an external display, the Web build (OQ-D120).

## Known risks
- The snap model in the tests is a copy of Godot 4.7.2's renderer rule (`renderer_viewport.cpp`); an engine upgrade that changes
  it would need the model updated (the renderer probe re-run shows it).
- Anyone who sets `offset` on the FollowCamera would be overwritten on the next refresh/resize (no caller does; lanes.md says so).
- If a future caller changes `zoom` without `refresh()` (against D-023's rule), the offset stays for the old zoom: 1/64 px at the
  old zoom is still below a pixel, so the effect is at most that the bias is a different tiny amount.

## Open questions
- OQ-D120: unverified cases (mouse drag, external display, Web). D-180 flips to `active` after the merge.
