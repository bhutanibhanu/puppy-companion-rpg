Plan alignment: mvp-plan @ 88919da · serves AC-11 (the southern camera shake must not recur; reopened by spec 11 lane 1, the 07 §2 condition met) and AC-12 (crisp, readable in window and fullscreen) · beats 2–4 outdoors (explore, Emma & Cooper, Mrs. Wilson) plus the house ↔ neighborhood transitions of beats 1 and 4 · pending: none (PD-1 settled by spec 10; the 2× indoor framing is kept). Owner authority for this polish lane: spec 11 (2026-12-08) lane 1 "CAMERA STABILITY" and coordination reply R8 (conditions 1, 2, 3, 8).

# camera-fix: the southern-edge camera shake

Integrator lane. Branch `feat/camera-fix`, worktree `../puppy-companion-rpg-camera-fix`, from `main` 9ffe1c5.
Reserved ids: D-180..D-189, A-120..A-124, OQ-D120..OQ-D124.

## 1. Goal

Reproduce the shake the owner recorded on 2026-12-08, prove its cause in the engine, fix it, and close only with before/after
evidence at the recorded configuration and regression tests. Preserve crisp integer scaling, nearest filtering, 2D pixel
snapping (D-006), the child-camera no-lag rule (D-023), the resize-aware limits (D-037) and the intended map framing
(outdoors 1×, the house at `zoom` 2 with its `frame` in `data/scenes.json`, accepted by spec 10).

## 2. What is known now (and how sure)

| # | Fact | Source | Status |
|---|---|---|---|
| K1 | Both owner recordings are 3024×1964 h264, variable frame rate (clip 1: 939 decoded frames over 16.28 s; clip 2: 377 over 6.50 s; nominal r_frame_rate 120). | `ffprobe` on `/Users/ray/dev/puppy-companion-evidence/Screen Recording 2026-12-08 at 11.*.mov` | measured (this lane) |
| K2 | The game picture in clip 2 (first decoded frame) spans recorded columns 72..2951 (2880 px) and rows 112..1917 (1806 px): **480×301 game px at 6×**, black bars 72/72 px left/right and 46 px top and bottom of a 1898-px-tall area that starts at row 66 (below the notch). This matches D-037's earlier measurement ("MacBook fullscreen, measured 3024×1898 below the notch, shows 480×301 at 6×"). | row/column means of the decoded frame (`-fps_mode passthrough`, no resampling) | measured from the recording; the engine's own numbers are still to be logged (R8 condition 3: recorded dimensions do not establish the engine view size) |
| K3 | The coordinator's shift report (`polish/evidence-analysis/shift.py`) finds only ±6-recorded-px (one game pixel) vertical background pops that return within one to two frames while the view is otherwise still (clamped at the south limit). | coordinator, independently corroborated by the R8 reviewer | symptom confirmed; **counts and durations invalid** (ffmpeg resampled to 120 fps: clip 2 decoded to 782 "frames" against 377 real ones, and the report prints `-1` timestamps past its timestamp list) |
| K4 | Godot 4.7.2 `Camera2D::get_camera_transform()` (scene/2d/camera_2d.cpp, tag 4.7.2-stable, lines 227–267) clamps the screen rect with the integer limits, then `xform.set_origin(screen_rect.position)`; with the bottom limit active, `screen_rect.position.y = limit_bottom - (bottom_right_corner.y - screen_rect.position.y)`, i.e. limit − view height, computed in 32-bit floats from the (fractional, tweened) camera position. | engine source read | read, not yet instrumented |
| K5 | With `snap_2d_transforms_to_pixel`, the renderer snaps each item's parent transform (for top-level items: the canvas transform) and own transform with `floor(origin + 0.5)` (servers/rendering/renderer_canvas_cull.cpp lines 127–129 and 361–363, 4.7.2-stable). | engine source read | read, not yet instrumented |

**Hypotheses (none is proven; T2 decides):**

- **H1 (REMINDERS R3):** an odd or fractional view height at `limit_bottom` puts the clamped view on a half pixel and the snap
  flips with the player's tweened position. *Caveat from K4/K5:* with an integer view height (301) the clamped canvas origin is
  `limit − 301`, a whole number up to float rounding, which `floor(x + 0.5)` cannot flip. H1 therefore only holds if the value
  the camera actually uses is not a whole number (e.g. a half-pixel view size, a zoom, an offset, or float error far larger than
  expected) or if the clamped value is not the one rendered. T2 must log the exact floats.
- **H2:** the canvas transform is set from a different state on some frames (limits recomputed with a transient view size, a
  second `_update_scroll` in the frame from another source, the camera briefly not current, a focus anchor, the puppy or leash
  touching the camera's parent chain).
- **H3:** the jump is not the canvas transform at all (y-sort subtree snapping composition, the viewport-to-screen blit, the
  screen recorder), so the canvas origin is stable while the picture moves.

Each predicts something different in the per-frame log (H1: the unsnapped clamped origin sits within float error of x.5;
H2: the origin or limits change for 1–2 frames; H3: the logged, snapped origin never changes while the captured frames move).

## 3. Approach

1. **A correct measurement tool first** (`docs/workflow/shake_measure.py`, Python 3 stdlib + ffmpeg/ffprobe, like the existing
   `export_play_build.py` and `suite_groups.py`). It decodes every frame with `-fps_mode passthrough` (no resampling), reads one
   PTS per decoded frame with `ffprobe -show_frames`, refuses to run if the decoded frame count and the PTS count differ, and
   marks exact duplicate frames (they are reported, never counted as independent evidence). It measures vertical **and**
   horizontal shifts of a background strip by profile cross-correlation (in recorded px and in game px via `--scale`), and
   reports events with frame index, PTS and duration from PTS. It reads both owner videos and movie-mode PNG sequences
   (timing = index / fps). A `--self-test` builds synthetic shifted frames and checks detection, duplicates and the PTS guard.
2. **Re-measure the owner recordings** with the tool (true event counts and durations, R8 condition 3).
3. **Reproduce in the engine at the recorded configuration:** this Mac, its built-in 3024×1964 display, the game in fullscreen
   below the notch. A reusable probe (`docs/workflow/camera_probe.gd`, built from `capture_probe.gd`, no top-level preloads) runs
   **without `--headless`** in movie mode, puts the window in fullscreen, goes to the neighborhood, walks to the south-east
   meadow (x≈31) and then walks **up and down with real held move keys**, approaching and retreating from the bottom edge, with
   stops, single steps, held runs and reversals (the clip's pattern). Each frame it logs: process frame, window mode, window size,
   `root.size`, visible rect size, `root.get_final_transform()`, `root.get_stretch_transform()`, content scale factor, camera
   zoom, camera limits, camera global position, `get_screen_center_position()`, the viewport canvas transform origin (raw floats,
   `%.6f`) and its snapped value `floor(origin + 0.5)`, the player position, and which camera is current. The movie frames go to a
   scratch folder outside the repo (`/Users/ray/dev/puppy-companion-camera-fix-scratch/capN/`), are checked with `frame_check.gd`
   and looked at, and are measured with the tool. If movie mode cannot produce the fullscreen size, the probe logs it and the plan
   stops for a decision rather than substituting another size (R8 condition 3: no hiding behind a different window size).
4. **Root cause note** (`docs/features/camera-fix/root-cause.md`): which hypothesis the log supports, the exact values on a
   jump frame and a still frame, and the engine source lines. If the log rules out all three hypotheses, the lane stops
   (NEEDS_DECISION) with the evidence instead of guessing a fix.
5. **Fix at the proven cause, smallest change, in `scripts/core/follow_camera.gd`** (`window_fit.gd` only if the cause is in the
   window sizing). Candidates, chosen only after step 4: (a) make the clamped view origin a whole pixel on any axis whose view
   size is odd or fractional (e.g. FollowCamera derives the limits / a compensating `offset` from the actual view size so the
   engine's clamped origin is integral, within the framing rule below); (b) if the cause is a transient state (H2), remove that
   source (e.g. no limit recomputation from a transient size, no second scroll update); (c) any other change the evidence
   points to. Out of bounds: `project.godot` (stretch/snap settings stay; D-004/ADR rules), a standalone `_process` camera
   (breaks D-023), non-integer scaling, linear filtering, smoothing, changing the 480×270 base.
   **Framing rule** (kept and tested): the view never shows outside the map on an axis where the map is at least the view
   size; a smaller map stays centered (to within the one pixel an odd leftover already gives today, `compute_limits`); the
   house's 2× framing (margins, backdrop, room origin) is unchanged.
6. **Regression tests** in `tests/core/` (group 1 already covers the directory). Headless tests can't render, so they check
   the engine's camera transform (which the renderer snaps with the formula in K5) in a `SubViewport` of the sizes that matter.
7. **Check matrix and before/after captures** (section 5), then the docs and QA.

## 4. Contract change (lanes.md §6)

`scripts/core/follow_camera.gd` is shared core. The expected change keeps every public name and meaning (`follow`,
`get_target`, `set_map_rect`, `refresh`, `get_view_size`, `compute_limits`, `compute_position`, `map_rect`); a new pure static
helper may be added for tests. It is listed under **Contract changes** in `docs/lanes/integrator.md` and the PR, with a
`DECISIONS.md` row (D-180, `planned (camera-fix)`), the lanes.md §10 camera row and `technical-design.md` §3 module row updated
if the API or the documented behavior changes. Callers today: `scene_router.gd` (owner of the camera), `scripts/world/camera_focus.gd`
(follow/zoom/refresh), tests in `tests/core/`, `tests/world/test_camera_focus.gd`, `tests/art/test_indoor_framing.gd`; their
tests must stay green unchanged unless the change is listed. No other lane's paths are edited.

## 5. Acceptance

- **A1 tool:** `shake_measure.py --self-test` passes; on the owner clips it reports decoded-frame counts equal to the PTS counts,
  no `-1` timestamps, duplicate frames marked and excluded, and the jump events with PTS-based durations (written to
  `docs/features/camera-fix/evidence/owner-clips.md`).
- **A2 before:** at the recorded configuration (engine log shows fullscreen, the window size and the 480×301 view at 6×, or
  whatever the engine actually reports, quoted), the same up/down boundary walk on unfixed code shows the one-game-pixel jumps
  in the movie frames (tool) and the matching values in the per-frame log.
- **A3 cause:** `root-cause.md` names the mechanism with logged values; the fix addresses that mechanism.
- **A4 after:** the identical probe timeline and configuration on the fixed code: **0** shift events on the clamped axis in
  the movie frames and a constant snapped canvas origin on the clamped axis in the log, while the free axis still pans
  whole pixels with the player (horizontal walking at the south edge; vertical walking away from the edge pans again).
- **A5 regression tests** (fail on the unfixed code where the cause is reproducible headless, pass after): pure limit/origin
  tests across view sizes even/odd/fractional (e.g. 480×270, 480×300, 480×301, 504×327, 481×271, 240×150.5 at zoom 2) and
  zooms 1–3; and a scene test with a **tweened** player (real GridMover step tween) walking along each map edge (bottom, top,
  left, right) and away from it, asserting per frame that the snapped canvas origin on the clamped axis never changes, that
  the free axis tracks the player (the player's snapped screen position stays fixed while unclamped: D-023 no lag), and that
  the view never leaves the map (framing rule).
- **A6 matrix** (logs + frame_check'ed captures, summarized in `docs/features/camera-fix/evidence/matrix.md`): south edge
  approach/retreat with stops and reversals; north, west and east limits; the default window (WindowFit's windowed 5×, 480×270);
  a 16:10 window (480×300); a dragged odd window size; a fullscreen toggle in the neighborhood; house (2×) → neighborhood and back
  through the doors, with a walk at the house's edges. Each row states what was measured and how; anything that cannot be run is
  written down as not verified.
- **A7 crispness:** integer scale and nearest filtering unchanged (the existing display-fill/config tests stay green; a
  zoomed-in after-frame shows hard pixel edges); no `project.godot` change.
- **A8 gates:** all five bounded suite groups pass with name-verified counts, boot smoke has zero `ERROR` lines, every Godot run
  goes through the heavy-job lease; `export-check.sh --check-groups-only` passes.

## 6. Risks

- Movie mode may not honour fullscreen or may record at a different size → logged and escalated, never silently substituted.
- The recorded shake may depend on the 120 Hz display timing; the probe can run `--fixed-fps 120` to sample the step tween as
  densely as the owner's display did, and the cause is proven from the log, not from frame counts alone.
- A fix that nudges the clamped view by up to one pixel moves the framing by one pixel at that edge; the framing rule and the
  indoor framing test bound it.
- Running captures needs the owner's screen for a few seconds per run (the window opens and closes itself).

## 7. Not in scope

NPC routes, art, home actions, reflection (the other spec 11 lanes); encounter zoom (OQ-D7); `project.godot`; the indoor framing
decision itself (spec 10).

## 8. Plan approval R9b (2026-12-08, coordination reviewer): binding conditions

Recorded verbatim in substance from `reply-coord-R9b-plan-camera-fix-1415.json`; they amend sections 3–5 and `progress.md`.

1. Sequence stays reproduce → instrument → supported root cause → minimal fix → identical before/after. H1/H2/H3 stay
   hypotheses. **No whole-pixel compensation just because the view is odd-sized**: fix only the demonstrated mechanism. If the
   evidence contradicts all hypotheses or needs other product paths/settings, report the bounded finding (NEEDS_DECISION).
2. **Frame ↔ state alignment:** each captured frame is matched to the transform/state that actually rendered it (log at the
   render boundary, `RenderingServer.frame_pre_draw`, with a sequence number that maps to the movie frame index), not a
   process-frame row taken before the tween/camera update. Transforms logged with enough precision (`%.6f`) and their coordinate
   space stated. At zoom 2/3 the rendered pixel grid is assessed through the complete zoom/stretch transform (canvas origin in
   viewport pixels), not by requiring integral world coordinates. Stability is asserted only on the clamped axis; free-axis
   following/no-lag and map/indoor framing are preserved.
3. **Tool:** refuses frame/PTS mismatches **and** uninformative or ambiguous regions (flat strip, tied best shifts, low
   confidence) instead of reporting zero shake; ROIs are stable textured background inside the game picture, away from actors,
   bubbles and recording UI; both-axis synthetic checks; exact repeats are not independent observations but their PTS span counts
   in a pop's duration. Owner 6× recordings use `--scale 6`; logical movie frames use scale 1 (never 6). Raw evidence and source
   timing are referenced.
4. **WindowFit in movie mode:** `WindowFit.fit()` skips `--write-movie` runs, so a default movie capture does not prove the normal
   5× fit. Log actual sizes; for the default-window matrix case either inspect a normal non-movie launch or configure the
   equivalent size and label it an **emulation**. BEFORE/AFTER use identical configuration, timeline and frame rate, logging
   native dimensions, drawable view, zoom and stretch.
5. If movie mode cannot reach the native below-notch fullscreen configuration, bounded diagnosis may continue at the closest
   precisely logged configuration that reproduces the mechanism, but it is **not** silently A2/A4. Try another capture/log method
   at native fullscreen first; if still impossible, report exactly what is reproduced, fixed and unverified. The lane does not
   claim the recorded fullscreen bug closed on emulation alone. No owner display sign-off is implied.
6. Scope: `follow_camera.gd`; `window_fit.gd` only if proved necessary; named core tests; diagnostic/docs paths. No
   `project.godot`, base resolution, scaling/filter/snap settings, standalone camera, smoothing, NPC or art edits. Named callers'
   checks preserved; any genuinely necessary test expectation change is listed, never a weakened assertion. Regression checks
   fail on the unfixed mechanism where possible; actual-frame evidence carries the rendered claim where headless can't.
7. Lease, 120 s per-process budget, usage checkpoints and both QA reviewers stay. **The full name-verified bounded suite runs
   before every commit** (CLAUDE.md); new tests + group 1 are for iteration only. All exact-method-verified groups, boot and the
   capture matrix before `/ship`; the exact integrated candidate goes to pre-merge approval. Matrix rows not exercised are
   recorded honestly; a simulated resize is not a mouse-drag claim.
