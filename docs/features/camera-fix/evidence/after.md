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
