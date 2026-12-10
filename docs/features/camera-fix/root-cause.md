# Root cause: why the view jumps one pixel at the southern edge in fullscreen (camera-fix T5, 2026-12-08)

Evidence: `evidence/before.md` (logged engine values linked frame by frame to the picture), the engine source of Godot
4.7.2-stable (cited by file and line below) and a renderer probe (`renderer_probe.gd`, results below). Design §2 hypotheses:
H1 (half-pixel snap boundary) is **confirmed in a form the design did not predict**; H2 (an odd-size framing effect) is the
trigger, H3 (sub-pixel movement of the follow target, unclamped) is ruled out for these jumps.

## The mechanism, in three steps

1. **The clamp lands on a whole pixel, with float error.** At the south edge FollowCamera's Camera2D is clamped by
   `limit_bottom` (448). Camera2D computes the clamped view top as
   `screen_rect.position.y = limit[SIDE_BOTTOM] - (bottom_right_corner.y - screen_rect.position.y)`
   (`scene/2d/camera_2d.cpp` lines 250–252), where `bottom_right_corner` comes from the camera's current (unclamped) position
   (line 230). The camera is a child of the player (D-023), so while GridMover's tween moves the player, that position is
   fractional, and the float32 subtraction leaves an error of one unit in the last place: the logged canvas origin y is
   −147.000000, −147.000031 or **−146.999969** (`before-B120b.csv`, column `canvas_oy`) instead of exactly −147 (= 448 − 301,
   negated). Which of the three appears depends on the player's sub-pixel position, so it changes from frame to frame while
   the player walks, even though the view should not move at all (it is clamped).

2. **With an odd viewport height the engine rounds that origin UP, and the boundary sits exactly on whole pixels.**
   With "snap 2D transforms to pixel" on (D-006), the renderer snaps the canvas origin in `_canvas_get_transform`
   (`servers/rendering/renderer_viewport.cpp` lines 53–80):

   ```
   pixel_snap_offset.y = (p_viewport->size.height % 2) ? 0.0 : -0.5;
   ...
   c_xform.columns[2] = (c_xform.columns[2] + pixel_snap_offset).ceil();
   ```

   For an even height (270, 300) this is `ceil(p − 0.5)`: round to nearest, so ±0.00003 around −147 is −147. For an **odd**
   height (fullscreen below the notch: **301**) it is `ceil(p)`: −147.000000 and −147.000031 give −147, but −146.999969 gives
   **−146**. The whole picture is drawn one pixel lower for that frame. (The engine's comment explains the odd rule: a
   centered camera at an integer position has a half-pixel origin when the size is odd. That is right while the camera
   follows the player, but a clamped origin is a whole number and sits on the rounding boundary.)

3. **The next frame the error is gone, so the picture comes back.** That is the shake: a one-pixel pop for one rendered
   frame, repeated while the player moves (each step's tween revisits the bad values), only where an axis is clamped and
   the view size on that axis is odd.

## Logged proof (not assumed)

| run | view | frames with origin −146.999969 | frames that jumped 1 px | jumps on other frames |
|---|---|---|---|---|
| B120b, fullscreen, 120 fps | 480×301 | 131 | 131 (+1 px, picture down) | 0 (one 6-frame 3-px pan during a reversal, view not clamped) |
| B30, fullscreen, 30 fps | 480×301 | 30 | 30 (15 two-frame pops) | 0 |
| cap2, emulated default window, 60 fps | 480×270 | (−177.999969 seen) | 0 | 0 |

The owner's recordings show the same signature: 52 and 28 pops, every one +1 game px for exactly one decoded frame
(`evidence/owner-clips.md`). The recorded geometry (2880×1806 game picture = 480×301 at 6×) is the logged fullscreen
geometry. The 6× scale makes one game pixel six screen pixels, which is why the owner sees it in fullscreen; the cause is the
odd 301, not the scale.

## Renderer probe (the snap rule measured, independent of the camera)

`renderer_probe.gd` loads the neighborhood with no camera, sets the root viewport's canvas transform origin to
(−264, −147 + dev) for dev in 0, ±0.0000153, ±0.0000305, ±0.001, ±0.1, ±0.49, ±0.51, reads back the rendered image after each
draw and compares it with the dev = 0 picture (shift in rows; "?" = not a pure shift because an animated actor changed, not
counted). Measured outcomes:

| view (window) | dev > 0 (any size, even +0.00003) | dev < 0 (down to −0.49) | ±0.51 |
|---|---|---|---|
| 480×301 (fullscreen 3024×1898) | shift 1 whenever measurable (+0.1, +0.49, +0.001) | 0 | −0.51 → 0 |
| 480×273 (2880×1638 window) | shift 1 (+0.00003, +0.1, +0.49, +0.51) | 0 | −0.51 → 0 |
| 480×270 (2400×1354 window) | 0 up to +0.49 | 0 | +0.51 → 1, −0.51 → −1 |
| 480×300 (2400×1500 window) | 0 up to +0.49 | 0 | +0.51 → 1 |

So odd sizes round up (ceil, boundary on the whole pixel) and even sizes round to nearest, exactly as the source says, and a
negative deviation of up to −0.49 px never moves an odd-size picture.

## Scope of the defect

- Any **odd** visible dimension: fullscreen on this Mac (301 tall), and windowed sizes whose view height or width is odd
  (e.g. a 2880×1638 window → 273). With aspect "expand" the width stays 480 at the base ratio and grows with wider windows,
  so odd widths are possible too.
- Only where the origin is a whole number: a **bottom or right** clamp (`limit − size`, computed with float error), and a
  map **smaller than the view** on that axis (FollowCamera pins the camera with a view-sized limit window, so the bottom/
  right clamp formula runs there too). A **top or left** clamp sets the origin to the limit exactly (line 249), no error,
  so it does not pop. A camera that follows the player on an odd axis has a half-pixel origin, far from the boundary.
- Zoom 2 (house): the view is 150.5 world px tall at 301, the clamped origin in viewport pixels is again `−(2·limit − 301)`, a
  whole number, so the same pop can occur there.

## What the fix must do (T6), and what it must not

Keep the clamped canvas origin strictly away from the odd-size rounding boundary without moving the picture. Camera2D adds
its `offset` after the clamp (`camera_2d.cpp` lines 256–257), so a tiny positive offset on an odd axis
(1/64 viewport pixel, i.e. 1/(64·zoom) world px) turns −147 ± 0.00003 into −147.0156 ± 0.00003, which `ceil` always rounds to
−147; the renderer probe shows such a negative deviation never shifts the picture. **Only while the axis is clamped (or
pinned on a small map):** on a free odd axis the origin is a half pixel and the engine's `ceil` pairs with the canvas items'
own snap, `floor(p + 0.5)` (`renderer_canvas_cull.cpp` lines 361–363), so the followed player stays on one screen row; a bias
there would move the origin's rounding point 1/64 px away from the item's and draw the player one pixel off for frames in
that window (found in QA round 1, pinned by `test_free_odd_axis_draws_exactly_as_the_engine_would` and
`test_crossing_the_clamp_threshold_draws_the_exact_math_picture`; residual: a target within `CLAMP_EPS` = 1e-4 px before a
threshold already gets the bias, a window the float32 clamp decision cannot be told apart from). On even axes nothing changes (offset 0),
so the default window and all existing 480×270 tests are untouched. Not done: no change to stretch, scale, filtering or snap
settings, no standalone camera, no smoothing, no change to the clamp rule or the map framing.
