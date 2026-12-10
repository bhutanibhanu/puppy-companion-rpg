# Progress: camera-fix

_Plan written 2026-12-08 from design.md · 9 tasks · approved by the coordination reviewer (R9b, 2026-12-08) with the binding
conditions in design.md §8, folded into the tasks below · milestone mode: each task is committed once verified._

## Task list
- [x] T1 (fd70cf1) — Measurement tool `docs/workflow/shake_measure.py` with correct decoded-frame/PTS handling
- [x] T2 (see git log) — Re-measure the owner's two recordings with the tool
- [x] T3 (see git log) — Reusable instrumentation probe `docs/workflow/camera_probe.gd` (per-frame engine log + movie frames)
- [x] T4 (see git log) — BEFORE: reproduce at the recorded fullscreen configuration on unfixed code
- [x] T5 (see git log) — Root cause note from the logged values (stop if unexplained)
- [x] T6 (see git log) — Regression tests + the fix in `follow_camera.gd` (red on unfixed code, green after) + D-180
- [x] T7 (see git log) — AFTER: the identical probe timeline and configuration on the fixed code
- [x] T8 (see git log) — Check matrix (edges, stops/reversals, sizes, resize, fullscreen toggle, house 2× ↔ outdoors)
- [x] T9 (see git log) — Docs, contract-change listing, status, full gates
- [x] F1 — QA round 1 (Codex blocker 1): the bias only on CLAMPED odd axes, never on a free one
- [x] F2 — QA round 1 (Codex blocker 2): shake_measure.py refuses a tie between adjacent shifts; evidence re-checked
- [x] F3 — AFTER re-captured on the F1 code (fullscreen movie, screen recording, house, odd width)

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Build rules for every task

- **Lease:** every Godot process goes through
  `bash /Users/ray/dev/puppy-companion-coordination/heavy-lease.sh camera-fix:<what> -- perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot ...`
  (exit 75 `LEASE_BUSY` = wait and retry, never a failure). `guard-check.sh` before each task and every 30 minutes.
- **Suite:** the five CLAUDE.md groups, one leased process each, each log checked with
  `python3 -I docs/workflow/suite_groups.py verify . <i> <log>` (name-verified; "0 passed" or a count mismatch is a failure).
  **Before every commit: all five groups, name-verified** (CLAUDE.md; R9b condition 7, no waiver). New tests + group 1 are
  for iteration only. Boot smoke when scenes or boot code change, before the fix commit (T6) and before `/ship`.
  `docs/workflow/export-check.sh --check-groups-only` after any test file is added.
- **Captures:** read `docs/workflow/seeing-the-game.md` first; no `--headless` with `--write-movie`; a new folder per attempt
  under `/Users/ray/dev/puppy-companion-camera-fix-scratch/` (outside the repo, never `rm -rf`); `frame_check.gd` must say OK
  and the frames used are opened and looked at; frames 0–20 are never judged. Two failed attempts → stop and report.
  Small derived evidence (reports, logs trimmed to the relevant frames, a few enlarged crops) goes in
  `docs/features/camera-fix/evidence/`; raw PNG sequences stay in the scratch folder.
- **Code rules:** no `class_name`, `const X := preload(...)`, no RNG, no `project.godot` edit, no autoload, never a Linear
  `texture_filter`, tests extend `res://tests/test_case.gd` with a budget on every await, fresh router/UI injected, `GameState`
  restored. Only lane paths: `scripts/core/follow_camera.gd` (+ `window_fit.gd` only if T5 proves the cause is there),
  `tests/core/`, `docs/workflow/`, `docs/lanes/integrator.md`, `docs/features/camera-fix/`, and the sync docs.
- **Phase boundaries** (before T6, before QA, before `/ship`): `git fetch origin`, check `origin/main` for planning-doc and
  `follow_camera.gd`/`scene_router.gd`/`camera_focus.gd` changes, merge `origin/main` when other polish lanes have landed, rerun
  the checks.
- **Ids:** D-180..D-189, A-120..A-124, OQ-D120..OQ-D124 only; rows `planned (camera-fix)`.
- **Stop and ask** (END_STATE: NEEDS_DECISION): T5 finds no cause the log supports; the cause needs `project.godot`, another
  lane's file or a framing change beyond one pixel; movie mode can't reach the recorded configuration; tests red after two
  attempts; Codex or another tool fails.

## Tasks

### T1 — Measurement tool `docs/workflow/shake_measure.py`
- **Goal:** One reusable, honest tool for before/after: detects whole-picture background jumps per decoded frame with real timing.
- **Depends on:** none
- **Files:** `docs/workflow/shake_measure.py` (Python 3 stdlib; ffmpeg/ffprobe for decoding), a usage paragraph in
  `docs/workflow/seeing-the-game.md` ("Measuring camera jumps").
- **Acceptance:**
  - Video input: frames decoded with `-fps_mode passthrough` (no resampling); one PTS per decoded frame from
    `ffprobe -show_frames`; if the decoded frame count ≠ the PTS count the tool exits 2 with both numbers (never prints `-1`).
  - PNG-sequence input (movie-mode folder): frames in name order, time = index / `--fps` (default 30), size read from the files.
  - Measures a strip (`--rect x,y,w,h` in source px) by row-profile and column-profile cross-correlation, so it reports
    vertical **and** horizontal shifts per consecutive decoded pair, in source px and in game px (`--scale`, default 1).
  - An exact duplicate of the previous frame is marked `dup`, compared against the last distinct frame, and excluded from the
    event count. The report lists: frame index, PTS, dx, dy, cumulative, and "pop" groups (a shift that returns to the previous
    position) with their duration from PTS; plus a summary (decoded frames, duplicates, distinct frames, events per axis, pops,
    a net-pan total so a real camera pan is visible as a pan, not as pops).
  - `--self-test` builds synthetic gray frames in memory (a still sequence, a 1-px pop for one frame, a 1-px pop for two
    frames, both axes, a steady pan, duplicates, a mismatched PTS list, a flat/uninformative strip, a periodic strip with tied
    shifts) and exits 0 only if each is classified correctly.
  - (R9b-3) Refuses (non-zero exit, named reason) frame/PTS mismatches and uninformative or ambiguous ROIs (low texture, tied
    best shifts, low confidence margin) instead of reporting zero; each event carries a confidence margin. Duplicates are not
    independent observations, but their PTS span counts in a pop's duration. `--scale` is the measured scale of the source
    (6 for the owner's recordings, 1 for movie frames; never 6 on logical captures).
- **Tests:** `python3 -I docs/workflow/shake_measure.py --self-test` → exit 0 (recorded in the commit message). No Godot run.
- **Status:** todo

### T2 — Re-measure the owner's recordings
- **Goal:** Correct counts and durations for the recorded symptom (R8 condition 3).
- **Depends on:** T1
- **Files:** `docs/features/camera-fix/evidence/owner-clips.md` (+ the two raw reports `owner-clip1.txt`, `owner-clip2.txt`).
- **Acceptance:**
  - Both clips (paths resolved by glob; the names contain a narrow no-break space) measured on the same left background strip
    the coordinator used (recorded x 60..960, rows clear of the player), `--scale 6`.
  - The report states decoded frames = PTS entries, the duplicate count, the distinct frames, the events per axis with PTS
    and durations in ms, and whether every pop is ±1 game px and returns; any frame where the view really pans is reported as a pan.
  - The game-area geometry (bars, 2880×1806 = 480×301 at 6×) is restated with the method. Differences from the coordinator's
    resampled numbers are explained.
- **Tests:** the tool's self-test still passes; numbers cross-checked by opening two jump frames and their neighbours (crops
  at 1:1) and looking at them.
- **Status:** todo

### T3 — Instrumentation probe `docs/workflow/camera_probe.gd`
- **Goal:** A reusable `-s` probe that drives the real game and logs what the camera and viewport actually do each frame.
- **Depends on:** none (T1 for measuring its frames)
- **Files:** `docs/workflow/camera_probe.gd` (+ `.uid`), a paragraph in `docs/workflow/seeing-the-game.md`.
- **Acceptance:**
  - Built from `capture_probe.gd` rules (no top-level preloads; autoloads via `root.get_node`); options through user args
    after `--`: `--window fullscreen|WxH|default`, `--timeline <name>` (named, fixed input timelines: `south_updown`,
    `north_edge`, `west_edge`, `east_edge`, `south_lateral`, `resize`, `fullscreen_toggle`, `house_roundtrip`), `--log <csv>`.
  - Gets to the neighborhood through the router, then reaches the timeline's start cell by walking with real move-key input
    where the path is free (a declared `GridMover.place()` start is allowed only for the start cell, and is logged); every
    measured movement is held `move_*` input with stops, single steps and reversals (never a parked player).
  - Per frame it writes a CSV row: process frame, time, window mode, `DisplayServer.window_get_size()`, screen scale,
    `root.size`, `root.get_visible_rect().size`, `root.get_final_transform()`, `root.get_stretch_transform()`,
    `root.content_scale_factor`, camera current?, zoom, limits, camera global position, `get_screen_center_position()`,
    canvas-transform origin (`%.6f`) and its renderer snap `floor(o + 0.5)`, player position and cell, scene id.
  - (R9b-2) Frame ↔ state alignment: rows are written at the render boundary (`RenderingServer.frame_pre_draw`, after the
    tween and camera updates of that frame) with a sequence number equal to the movie frame index; the header states each
    value's coordinate space (window px, viewport px, world px). A short check run proves the mapping (a known input frame and
    the first moved frame agree between log and PNGs).
  - (R9b-4) `WindowFit.fit()` skips movie runs, so the probe's `default` sets the window to the size the fit would choose and
    the log labels it **emulation**; a normal non-movie launch is inspected separately where that matrix case needs it.
  - Sanity run at the emulated default size: frame_check OK, the log shows the actual sizes and scale, the frames show the
    neighborhood with the player moving.
- **Tests:** a run per above (leased, not headless); frame_check OK; frames looked at. No suite test for a probe.
- **Status:** todo

### T4 — BEFORE: reproduce at the recorded configuration (unfixed code)
- **Goal:** The shake in our own capture and log, at the owner's configuration, on unfixed code.
- **Depends on:** T1, T3
- **Files:** `docs/features/camera-fix/evidence/before.md` (+ the trimmed log rows around each jump, an enlarged crop pair).
- **Acceptance:**
  - Probe run `--window fullscreen --timeline south_updown` on this Mac's built-in display (the only display), at
    `--fixed-fps 120 --max-fps 120` (the owner's display rate; a 30 fps run as a second sample). The log's own numbers state
    the window size, mode, view size and stretch scale (expected 3024×1898 / 480×301 / 6×, quoted as logged, not assumed).
  - The tool on the movie frames finds the one-game-pixel jumps (or finds none, which is reported as such and escalated:
    the reproduction would then not match the recording).
  - Each measured jump frame is matched to its log row (canvas origin, snapped origin, camera position, limits).
  - (R9b-5) If movie mode cannot reach native below-notch fullscreen: try another capture/log method at native fullscreen
    first; bounded diagnosis may continue at the closest precisely logged configuration that reproduces the mechanism, but it is
    labelled and never counted as A2/A4. If native remains impossible, report exactly what is reproduced, fixed and unverified.
- **Tests:** frame_check OK; jump frames opened and looked at.
- **Status:** todo

### T5 — Root cause note
- **Goal:** State the mechanism with evidence before any fix.
- **Depends on:** T4
- **Files:** `docs/features/camera-fix/root-cause.md`.
- **Acceptance:** names which of H1/H2/H3 (design §2) or another mechanism the log supports, with the exact logged values on a
  jump frame and the frames either side, the engine source lines involved (4.7.2-stable), why it happens at the south edge in
  fullscreen and not (or less) in the default window, and which other edges/sizes/zooms the same mechanism predicts. If no
  mechanism fits the log: END_STATE NEEDS_DECISION with the evidence.
- **Tests:** none (analysis); every number cites the log file and row.
- **Status:** todo

### T6 — Regression tests + the fix
- **Goal:** Remove the proven cause in `scripts/core/follow_camera.gd` and pin it with tests.
- **Depends on:** T5
- **Files:** `scripts/core/follow_camera.gd` (header contract updated), `tests/core/test_camera_edge_stability.gd` (new),
  existing camera tests only if a listed behaviour changes; `docs/DECISIONS.md` D-180 `planned (camera-fix)`.
- **Acceptance:**
  - Tests written first and run on the unfixed code: the ones that reproduce the proven cause headless FAIL there (output kept
    in the task notes); if the cause cannot be reproduced headless, the note says why and the tests stand as guards.
  - Pure tests: for view sizes 480×270, 480×300, 480×301, 504×327, 481×271, 480×311 and zooms 1, 2, 3, and maps both larger and
    smaller than the view on each axis: the clamped view origin the engine produces is a whole pixel; the view never shows
    outside a map that is at least the view size; a smaller map stays centered within one pixel (unchanged rule).
  - Scene test (SubViewport of 480×301 and 480×270, a real WorldGrid map, a player Node2D with a real `GridMover` step tween,
    the FollowCamera its child): walking along and toward/away from each of the four edges, sampled every process frame
    (budgeted awaits): the snapped canvas origin on a clamped axis never changes; on the free axis the player's snapped screen
    position stays fixed (no lag, D-023) and the view pans by the player's whole-pixel movement; at zoom 2 (the house rule)
    the same holds.
  - (R9b-1/2/6) Only the demonstrated mechanism is fixed (no odd-size compensation without proof); at zoom 2/3 stability is
    judged on the rendered grid (canvas origin in viewport px through the whole zoom transform); assertions only on the clamped
    axis; any necessary change to an existing test expectation is listed, never weakened.
  - Fix: the smallest change at the cause; public API names and meanings unchanged (a new static helper allowed);
    smoothing stays off; no `_process` positioning; integer scaling and nearest filtering untouched.
  - All existing camera tests (`tests/core/test_display_fill.gd`, `test_scene_router.gd`, `test_session_reset.gd`,
    `tests/world/test_camera_focus.gd`, `tests/art/test_indoor_framing.gd`) pass unchanged.
- **Tests:** the new file red → green; all five groups name-verified + boot smoke (core change);
  `export-check.sh --check-groups-only`.
- **Status:** done. Notes:
  - Red on the unfixed code (`tests/core/test_camera_edge_stability.gd`, 2 of 4 failing, odd sizes only): the snapped origin
    took two values at the south edge, e.g. 480×301 zoom 1 `[-147, -146]`, zoom 2 `[-595, -594]`, 480×311 / 504×327 /
    481×271 the same; at zoom 3 the odd sizes sat constantly 1 px short of the edge (`-1032` for `-1033`); the real
    GridMover walk at 480×301 (zoom 1 and 2) and 481×271 saw the flip too. Even sizes (480×270, 480×300) passed.
  - Fix: `compute_snap_offset()` / `SNAP_BIAS` (1/64 viewport px on odd axes), applied in `refresh()` and on resize/tree entry.
  - **Listed expectation change (R9b-6):** `tests/core/test_display_fill.gd:151` (480×311, odd height): the screen center is
    now `compute_position() + compute_snap_offset()` (+1/64 px on y), exact, not loosened. No other test changed.
  - Suite 5 groups name-verified (1828/62/350/159/373), boot smoke exit 0 with 0 ERROR, `--check-groups-only` OK (2772).

### T7 — AFTER: same timeline, same configuration
- **Goal:** Before/after evidence of the same up/down boundary movement.
- **Depends on:** T6
- **Files:** `docs/features/camera-fix/evidence/after.md` (+ before/after crop pair, tool reports).
- **Acceptance:** the T4 command unchanged (fullscreen, same timeline, same fps), on the fixed code: the log shows the same
  window/view/scale as T4; the tool reports **0** clamped-axis events (pops) over the boundary walk; the snapped canvas origin on
  the clamped axis is constant in the log; the `south_lateral` timeline shows the free (horizontal) axis panning whole pixels
  with the player; a vertical walk away from the edge shows the view panning again once unclamped. frame_check OK; frames looked at;
  an enlarged after-frame shows hard pixel edges (crispness).
- **Tests:** captures + tool; no suite change.
- **Status:** done. `evidence/after.md`: A120 0 pops (B120b 131), A30 0 (B30 15), same logged configuration; plus the owner's
  method, a real screen recording of a non-movie fullscreen run: R0 (unfixed code, restored temporarily) 53 pops → R1 0.
  Lateral walk 0 vertical events. frame_check OK; 4× crop shows hard pixel edges.

### T8 — Check matrix
- **Goal:** The spec 11 checks beyond the south edge.
- **Depends on:** T6
- **Files:** `docs/features/camera-fix/evidence/matrix.md`.
- **Acceptance:** one row per case with the command, the logged view size/scale, the tool result and the log-origin result:
  north, west and east edges (fullscreen); stops and reversals at the south edge (from T7); default window (5×, 480×270,
  labelled emulation in movie mode, plus a normal non-movie launch whose logged window size shows the real fit, R9b-4);
  a 16:10 window (e.g. 2880×1800 → 480×300); a dragged odd size (window set by the probe, e.g. 2500×1501); a fullscreen toggle
  mid-walk in the neighborhood (limits follow the resize, no jump outside the resize frame itself); house → neighborhood →
  house through the doors with a walk at the house's edges at 2× (framing unchanged: compare to a before frame).
  Anything that cannot be run (e.g. a real mouse window drag, a second display) is written as not verified, with the reason.
- **Tests:** captures + tool + frame_check.
- **Status:** done. `evidence/matrix.md`: every row 0 clamp pops with a constant clamped origin; house framing identical to the
  unfixed code; not-verifiable items listed (real mouse drag, external display, odd window pixel sizes on Retina). Probe edits:
  `--window keep` (the real WindowFit in a non-movie launch) and a house timeline of key holds (the old goal was a table).

### T9 — Docs, contract change, status, gates
- **Goal:** Close the lane honestly.
- **Depends on:** T7, T8
- **Files:** `docs/lanes/integrator.md` (camera-fix section with **Contract changes**), `docs/DECISIONS.md` (D-180..),
  `docs/OPEN_QUESTIONS.md` (OQ-D120.. for anything unverified, e.g. the 6× screen blit itself is not in movie frames),
  `docs/workflow/lanes.md` §10 camera row and `docs/technical-design.md` §3 only if the API/behaviour text changed,
  `docs/DEV_STATUS.md` (camera-fix status), `docs/features/camera-fix/state.json`.
- **Acceptance:** contract change listed (file, exact API, why, lanes affected: none expected); all five groups name-verified;
  boot smoke zero `ERROR`; `--check-groups-only` OK; `git status` clean. REMINDERS R3 (main checkout, untracked) is left for the
  coordinator to close after the merge (noted in the status file).
- **Tests:** full gates.
- **Status:** done. Contract change listed in `docs/lanes/integrator.md` (camera-fix section); lanes.md §8 and §10 rows and
  technical-design §3.2 row updated; D-180 planned; OQ-D120 (unverified cases); DEV_STATUS row and section. `origin/main` moved
  (npc-m5, PR #21) and was merged (e20d500; DECISIONS rows conflict only), suite green on the merge. REMINDERS R3 (main checkout,
  untracked) is left for the coordinator to close after the merge.

### F1 — QA round 1, Codex blocker 1: no bias on a free axis
- **Finding (confirmed):** the constant 1/64 px bias also applied while an odd axis follows the player. Godot snaps canvas
  items with floor(p + 0.5) in canvas space (renderer_canvas_cull.cpp 4.7.2 lines 361-363), separately from the viewport
  origin's ceil; on a free odd axis the engine keeps the two in step, and a bias moves the origin's boundary 1/64 px away from
  the item's, so frames in that window draw the player one pixel off (shown by the new test on the constant-bias code: the
  player on two rows at zoom 1, 64-80 mismatching positions per size and zoom).
- **Fix:** `compute_bias()` (bias only where the axis is clamped to a limit or pinned, CLAMP_EPS 1e-4 world px), applied on
  NOTIFICATION_TRANSFORM_CHANGED (scene_tree.cpp 4.7.2 flushes transform notifications right after the tweens, so the same
  frame as the step), on `refresh()` and on resize (now after the limits are recomputed).
- **Tests:** `test_bias_only_where_clamped`, `test_free_odd_axis_draws_exactly_as_the_engine_would` (red on the constant-bias
  code, green now); the walk test's free-axis check tightened from 1/32 px to 1e-3; sweeps deliver the transform notification
  a frame would (`_moved()`). Added by the fresh session: `test_crossing_the_clamp_threshold_draws_the_exact_math_picture`
  (both vertical thresholds, odd sizes, zooms 1-3, compared with the exact-arithmetic picture; red with no bias AND with the
  constant bias, green now). Residual 1e-4 px window before each threshold documented at `CLAMP_EPS`.
- **Status:** done

### F2 — QA round 1, Codex blocker 2: adjacent ties refused
- **Fix:** `match()` also returns the best neighbouring error; `confident()` refuses when the best shift does not beat a
  neighbour by 10 % of its error (ADJ_REL). Self-test 9b: a half-pixel blend is refused (fails with the check disabled).
- **Re-check:** every committed report re-run with the new tool and the same arguments, compared line by line
  (scratch `qa1/recheck.py`, output `qa1/recheck-f2.out`): 25 of 26 identical, no refusal. `owner-clip2.txt` differed only
  in the x-margin column of its pop frames (same dx/dy, events, pops, summary); the pre-F2 tool (93763dc) gives the same
  output as the new one, so the committed report predates the T3 decode change, not F2. Refreshed with the current output.
  Self-test OK; with the adjacent check disabled it fails on 9b (teeth).
- **Status:** done

### F3 — AFTER re-captured on the F1 code
- **Goal:** the AFTER evidence was captured with the constant bias; re-run the fullscreen south walk (movie and screen
  recording), the house at 2x and the odd width on the clamp-only code, and check the rendered player position on free axes
  from the logs (snapped origin + zoom x floor(player + 0.5)).
- **Status:** done. `evidence/after.md` (last section) and `evidence/f3/`: F3A120 0 clamp pops (1342 frames), F3R1 screen
  recording 0 events (442 recorded frames), F3MO 0 events, F3MH3 the same counts and identical snapped origins by scene; clamped
  rows −147 throughout, free rows exact half pixels (no bias); drawn player positions on free axes identical to before.
  frame_check OK; frames looked at (house at 2x, fullscreen recording peeks).
