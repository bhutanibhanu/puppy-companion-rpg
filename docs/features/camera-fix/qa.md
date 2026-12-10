# QA — camera-fix (newest round on top)

## Round 2 (2026-12-09): targeted fix verification after F1–F3

Per CLAUDE.md's QA rule: Codex read only the fix diff (`git diff 93763dc..HEAD`: F1 4afa6d5, F2 63c602e, F3 329b33a). Because the
fix touches `scripts/core/` (shared behaviour), the Sonnet verifier re-read the whole lane diff. Gates on the F1 code: suite 2876
passed, 0 failed in the 5 name-verified bounded groups (1924 / 62 / 357 / 159 / 374), groups check OK, boot smoke exit 0 with 0
`ERROR` lines. F2 and F3 change no Godot file.

**Result: both SHIP, no blockers.**

### Codex (gpt-6-sol), fix diff only — SHIP
## Blockers

None found.

## Non-blocking issues

The documented `CLAMP_EPS` window can apply bias up to 1e-4 world pixels before a clamp threshold. A frame landing there could draw the player one pixel off. Given the window’s size, the threshold tests’ explicit exclusion of it, and the recaptured results, I consider this an acceptable residual.

## Verdict

SHIP

## Reasoning

`compute_bias()` limits the odd-axis bias to clamped or pinned axes. Transform notifications re-decide it during movement; `refresh()` and resize re-decide it after limits are computed. Outside the documented epsilon window, the threshold sweep checks the drawn picture against the expected snap, and the free-axis test checks the player’s drawn position. The reported mutation runs show those tests fail on constant-bias and no-bias code.

`confident()` now rejects adjacent-shift ties. Its self-test passes; disabling that check makes the new blend case fail. The F2 report re-check preserved event and pop results. F3’s reports support zero clamp pops, while identifying the remaining six-frame excursions as occurring during free-axis movement. Godot 4.7.2 completed a headless editor parse without script errors.

### Verifier (Sonnet subagent), whole lane diff — SHIP

## Blockers
None. Both round-1 blockers are fixed (no Godot was run in this review; the whole code diff was read against the design and ADRs).
- Blocker 1: `compute_bias()` returns the 1/64 px offset only on an odd axis that is pinned or at a limit (within `CLAMP_EPS`), 0 on
  free and even axes; the zero-zoom guard holds (`compute_snap_offset()` returns 0 before dividing); with no map the default
  ±10,000,000 limits give 0. Re-decided on `NOTIFICATION_TRANSFORM_CHANGED`, in `refresh()` after the limits, on resize and on tree
  entry (covers `follow()` reparenting); setting `offset` in the handler does not recurse.
- Blocker 2: `match()` returns the best neighbouring error and `confident()` refuses unless the best shift beats it by 10 %; equal
  errors are refused; `--self-test` passes; self-test 9b (a half-pixel blend) checks the refusal.
- Contract and conventions: additive `scripts/core/` changes (`compute_snap_offset`, `compute_bias`, `SNAP_BIAS`, `CLAMP_EPS`),
  listed in lanes.md, `integrator.md`, `technical-design.md`; D-180 `planned`; `project.godot` untouched; no new autoload or
  `class_name`; `.uid` files committed; no ADR violated.
- Python tool: list-argument subprocesses, no shell, ffmpeg stderr to a temp file, glob characters in folder paths rejected.

## Non-blocking issues
- `CLAMP_EPS` is a fixed 1e-4 world px while float32 spacing grows with the coordinate (~4.9e-4 near 4096): on a map wider than
  ~2000 px a target at the exact threshold could round below it while the engine clamps, leaving that axis unbiased (a stable
  one-pixel state, not a flicker). Unreachable on the 768×448 map; scaling the epsilon with the coordinate would remove it.
- The documented residual (a frame within 1e-4 px before a threshold gets the bias while still free) is real but negligible
  (~1e-5 chance per approach).
- Fractional view sizes (odd viewport at zoom 2) with a map smaller than the view: `compute_limits` rounds the window (151 vs
  150.5), so `pinned` is false; pre-existing and unreachable with the shipped maps.
- `test_free_odd_axis_draws_exactly_as_the_engine_would` skips clamped samples by calling `compute_bias` itself (mildly circular;
  clamped samples are covered by other tests).
- `shake_measure.py`: a video path starting with `-` would be read by ffmpeg as an option (local tool).
- The 10 % adjacent-tie rule could in principle refuse low-contrast gradient ROIs; none of the 26 committed reports was refused.

## Coverage gaps
- No test crosses free → clamped through `refresh()` or a resize, or checks the offset returning to 0 once unclamped.
- No unit test for `follow()` retargeting to a temporary focus node or `CameraFocus` zoom + `refresh()` checking the offset (captures only).
- Free-axis exactness on an odd X axis only via the walk test's `worst_x`; the threshold and drawn-position sweeps are vertical.
- `SceneRouter.set_map_rect` swaps (house 2× ↔ neighborhood 1×) only in the capture matrix.
- The engine rounding rule is modelled in `engine_snap()`; the renderer probe and the F3 captures carry the rendered claim.
- No test for a map exactly the view size, or a non-integer map edge.

## Verdict
SHIP

### Follow-ups (not blockers)
- Scale `CLAMP_EPS` with the coordinate's float32 spacing before any map wider than ~2000 px ships.
- Add a free → clamped → free offset test through `refresh()`/resize and a horizontal threshold sweep.

## Round 1 (2026-12-08): initial whole-lane review — Verifier SHIP, Codex NO_SHIP

Fix tasks raised: F1 (bias only on clamped odd axes, Codex blocker 1), F2 (adjacent-tie refusal, Codex blocker 2), F3 (AFTER
re-captured on the F1 code). See progress.md.

### Codex (gpt-6-sol) — NO_SHIP
## Blockers

- [follow_camera.gd](/Users/ray/dev/puppy-companion-rpg-camera-fix/scripts/core/follow_camera.gd:87) applies the bias on every odd axis, including while that axis follows the player freely. At 480×301 and zoom 1, a free camera at player y=297.49 has canvas origin −146.99; the bias changes it to −147.005625, changing Godot’s snapped origin from −146 to −147 while the [item snap](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_canvas_cull.cpp) has not changed. That can move the rendered player one pixel for a narrow part of a tween, contrary to the no-lag rule and the handoff’s “nothing visible moves” claim. The [walk test](/Users/ray/dev/puppy-companion-rpg-camera-fix/tests/core/test_camera_edge_stability.gd:229) checks raw centering, so it misses this rendered case. Resolve it before ship.
- [shake_measure.py](/Users/ray/dev/puppy-companion-rpg-camera-fix/docs/workflow/shake_measure.py:121) excludes shifts one pixel apart when finding the second-best match. Equal-error adjacent shifts can therefore pass its confidence check. R9b condition 3 explicitly requires refusal of tied best shifts; fix this and recheck the affected evidence reports.

## Non-blocking issues

- The matrix records that the requested 16:10 window was capped to a different size; it does not claim a verified 480×300 capture.
- The ffmpeg and ffprobe calls use argument lists, so no shell injection is apparent. The local measurement tool has no media size or runtime bound; an untrusted video could consume substantial resources.

## Suggested tests

- Render or model the **snapped player position** across the free-axis threshold above, at odd heights and widths and zooms 1–3. Compare frames on both sides of the threshold.
- Add an adjacent tied-shift refusal case to the measurement tool’s self-test.
- Capture a true 480×300 window where available, and check the house framing and CameraFocus handoff through zoom and scene transitions.

## Verdict

NO_SHIP

## Reasoning

The logged before/after evidence supports the stated clamp rounding cause, and the diff respects the listed code scope and settings restrictions. The unconditional bias can alter rendered free-axis behavior, while the evidence tool misses a refusal required by R9b; both need resolution before the ship claim is supported.

### Verifier (Sonnet subagent) — SHIP

## Blockers
- None found.

## Non-blocking issues
- `scripts/core/follow_camera.gd:183-192` (`_apply_snap_offset`): the 1/64 px bias is applied on every odd axis, including when the camera is following the player and not clamped. The renderer probe only proves the bias is needed where the origin is clamped to a whole pixel. On an unclamped odd axis the origin is normally a half pixel, and the bias is harmless there; during a step tween it moves the `ceil` boundary by 1/64 px of tween phase, invisible, and the walk test's 1/32 px tolerance covers it. For R9b-1, `root-cause.md` or D-180 should say explicitly why the bias is unconditional and not clamp-only (gating it on the clamp would need per-frame logic, against the "no `_process` positioning" rule).
- `scripts/core/follow_camera.gd:165-172`: `_on_viewport_size_changed()` updates `offset` but does not call `force_update_scroll()` when `map_rect` is empty; the offset can lag until the next engine scroll update (harmless).
- `docs/features/camera-fix/handoff.md` (risks) notes that a caller who changes `zoom` without `refresh()` keeps the old bias. Nothing enforces "never set `offset`" beyond docs (`lanes.md:164`); a one-line test that `refresh()` resets a hand-set `offset` would pin it.
- `docs/workflow/shake_measure.py`: `int()` on `--rect`/`--scale` raises a bare `ValueError` on bad input, not a clean exit 64; a source path starting with `-` would be parsed by `ffprobe` as an option (~line 295). Subprocess use is otherwise safe (list arguments, no shell, stdin closed, stderr to a temp file, a cleanup `finally` that kills the child).
- `tests/core/test_camera_edge_stability.gd`: `engine_snap()` is a hand copy of the 4.7.2 renderer rule, pinned only by constants from the probe, so an engine upgrade will not fail any automated check (the handoff mentions it). Consider a note to re-run `renderer_probe.gd` on engine upgrades.
- Design §5 A5 lists a fractional case (240×150.5 at zoom 2) and a 480×300 pure-limit case; tests use integer viewport sizes only (realistic). Say explicitly that fractional views are out of scope.
- `docs/DECISIONS.md` D-180 stays `planned (camera-fix)` until merge (correct; flip it after the merge).

## Coverage gaps
- Reparenting and tree entry: no test calls `follow()` into a viewport of a different size, or enters the tree with an odd viewport and a map rect already set (`_enter_tree` → `_on_viewport_size_changed`).
- Out-of-tree `refresh()`: the fallback to the project-setting size (480×270, offset 0) is not asserted.
- Callers on an odd viewport: `SceneRouter._apply_framing` (house zoom 2 ↔ neighborhood zoom 1) and `CameraFocus.focus/release` are exercised only on even viewports; a router-level test at 480×301 would pin that the offset follows zoom across a swap and a focus release.
- The real-walk test samples about 20-30 real-time frames and might miss the bad ulp on unfixed code if headless timing is coarse; the deterministic sweep tests carry detection.
- Left/top clamps on an odd axis with non-zero `limit_*` (pinned small maps) are covered only by the house sweep.
- No test checks that the bias leaves a following (unclamped) odd axis's snapped origin unchanged beyond the single -131.5 case.
- Real `Window` root viewport resize/stretch: only by the captured matrix (mouse drag, external display, Web listed in OQ-D120).

## Verdict
SHIP
