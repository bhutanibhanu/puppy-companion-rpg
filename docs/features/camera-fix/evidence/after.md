# AFTER: the same walk, the same fullscreen configuration, on the fixed code (camera-fix T7, 2026-12-08)

Code: `feat/camera-fix` at 1b44e25 (T6, D-180). Commands: exactly the T4 commands (`before.md`), only the capture names differ.
Configuration as logged: macOS fullscreen, window 3024×1898, view **480×301**, final transform scale 6, offset (72, 46), zoom 1,
0 undrawn iterations in the measured phase, the same as BEFORE.

## Movie-mode runs (frames linked to the logged state)

| | BEFORE `B120b` | **AFTER `A120`** | BEFORE `B30` | **AFTER `A30`** |
|---|---|---|---|---|
| frames measured | 1342 | 1342 | 383 | 383 |
| one-pixel pops (jump and back) | **131** (+1 px, 1 frame each) | **0** | **15** (2 frames each) | **0** |
| other events | 1 six-frame 3-px pan during a quick reversal (view following the player, not clamped) | the same pan (1 six-frame 3-px excursion at raw origin −131.29) | 12 pan events | 12 pan events |
| logged raw canvas origin y while clamped | −147.000000 / −147.000031 / **−146.999969** | **−147.015625** / −147.015656 / −147.015594 | the same three | −147.015625 ± 1 ulp |
| logged snapped origin y while clamped | −147, and **−146 on 131 frames** | **−147 on every clamped frame** | −147, −146 on 30 frames | −147 on every clamped frame |

Files: `after-A120.csv`, `after-A120-frames.txt`, `after-A30.csv`, `after-A30-frames.txt` (trimmed logs and tool reports).

`south_lateral` (`after-AL120-lateral.*`, AFTER only): walking left and right along the south edge, 624 frames: snapped origin y
−147 on all 624 rows, 0 vertical events; the 112 horizontal events are the view panning one whole pixel at a time with the player
(net 0). The walk away from the edge in `south_updown` (up 1.4 s) shows the view panning again once unclamped (the 30 pan events,
snapped origin −129…−146, raw values like −145.515625: the half-pixel origin of a following camera, minus the 1/64 bias).

## The owner's method: a real screen recording of a normal (non-movie) fullscreen run

R9b condition 5 and the coordinator's notice of 14:45: the probe ran WITHOUT the movie writer, in real macOS fullscreen, while
`screencapture -v` recorded the built-in display (3024×1964, h264, variable frame rate, ~57 recorded frames per second while the
game drew at 120), the way the owner recorded the two clips. Same probe timeline `south_updown`, same logged configuration
(3024×1898, 480×301, 6×, (72, 46)), 0 undrawn iterations. The edge part of each recording (from the first clamped steps to just
before the timeline's deliberate walk away from the edge; the tool refuses the pan frames there as ambiguous at this ROI) was cut
losslessly (`-fps_mode passthrough -c:v ffv1`, every frame kept with its own timestamp) and measured with
`shake_measure.py video --rect 132,262,1020,1500 --scale 6`:

| | BEFORE `R0` (unfixed code, temporarily restored from 355ee12 for this run only) | **AFTER `R1`** |
|---|---|---|
| recorded segment | 5.0–12.4 s, 426 decoded frames = 426 timestamps | 5.5–13.2 s, 443 = 443 |
| one-pixel pops | **53**, each +1 game px (6 screen px) for exactly one recorded frame (8–25 ms) | **0** (0 events of any kind) |
| logged clamped origin | 130 frames at −146.999969 (snapped −146) | −147.015625 ± 1 ulp, snapped −147 on every clamped row |

This is the signature of the owner's clips (52 and 28 pops, every one +1 game px for one decoded frame, `owner-clips.md`), now
reproduced by our own recording and gone after the fix. Picture: `before-screenrec-pop-frames7-9.png` (recorded frames 7, 8, 9 of
the BEFORE segment, a 360×240 crop at native recorded pixels: the middle frame is 6 screen px lower). Files:
`before-screenrec-R0.csv`, `before-screenrec-R0-edge.txt`, `after-screenrec-R1.csv`, `after-screenrec-R1-edge.txt`. The two
recordings (31–36 MB each) stay in the lane's scratch folder, not in the repo.

## Crispness

The fix changes no scaling, filtering or snap setting (`project.godot` untouched). Movie frames are the logical 480-wide image
(nearest, no resampling: the 301-tall view is center-cropped by the movie writer); the screen recordings show the 6× picture with
hard 6-px pixel steps (the crop above). `after-frame800-4x.png` (A120 frame 800, the player at the south edge, 4× nearest):
hard pixel edges, no blending. frame_check: `frame_check: OK 120 frames` over 12 AFTER folders (`matrix/framecheck.txt`).

## Re-captured on the clamp-only code (QA round 1 fix F1, 4afa6d5; 2026-12-09)

The runs above used the first fix (a constant 1/64-px bias on every odd axis). After F1 (the bias only while the axis is clamped
or pinned) the same commands were run again on 4afa6d5 (same probe, timelines, sizes, ROIs and tool arguments; every Godot run
leased, `caffeinate -d -u`, 0 undrawn iterations in every measured part). Reports in `f3/`, the log summary in
`f3/F3-log-summary.txt`, frame check `f3/framecheck.txt` (`frame_check: OK 30 frames`, 3 movie folders).

| case | before F1 (constant bias) | **after F1 (clamp-only)** |
|---|---|---|
| fullscreen `south_updown`, movie 120 fps (`A120` → `F3A120`), 1342 frames, 3024×1898 / 480×301 / 6× | 0 clamp pops; 1 six-frame 3-px excursion during a reversal while following | **the same**: 0 clamp pops, the same excursion (raw origin −131.28, not clamped) |
| the same, real screen recording of a non-movie run (`R1` → `F3R1`, edge segment 5.5–13.2 s) | 0 events in 443 recorded frames | **0 events in 442 recorded frames** |
| clamped rows' snapped origin y (log) | −147 on every clamped row (raw −147.015625 ± 1 ulp) | **−147 on all 1300 (movie) / 1241 (recording) clamped rows**, raw −147.015625 ± 1 ulp |
| free rows' raw origin y | half pixel minus 1/64 (e.g. −145.515625) | **exact half pixels (−145.500000)**: no bias while the view follows |
| odd width 481 at the east edge (`MO` → `F3MO`, 2886×1620 window) | 0 events; x −287 on all 767 rows | **the same**: 0 events, x −287 (raw −287.015625) on all 767 rows |
| house at zoom 2 ↔ neighborhood (`MH3` → `F3MH3`) | in-house 0 one-frame pops, 1 six-frame reversal excursion; house again 0 pops, 33 pans | **the same counts**; snapped origins by scene identical (house x 32, y 64 / −51 / 7 / −25; neighborhood 0, −17) |
| drawn player position on free axes (snapped origin + zoom × floor(player + 0.5)) | south walk y 151, x 240; house y 150/151/152 (the unfixed `MH0` has the same three values: the engine's own sub-pixel follow at zoom 2) | **identical distributions** |

So F1 keeps every clamped-axis result and leaves the free axes exactly as the engine draws them without any bias.
