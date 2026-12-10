# BEFORE: the shake reproduced at the recorded configuration (camera-fix T4, 2026-12-08)

Code: `feat/camera-fix` before the fix (FollowCamera as on `main` 9ffe1c5). Tools: `docs/workflow/camera_probe.gd` (log at the
render boundary) and `docs/workflow/shake_measure.py` (frames), linked by `docs/features/camera-fix/evidence_align.py`.

## Configuration (as LOGGED by the engine, not assumed)

The owner's Mac, its only display (built-in 3024×1964 Retina), the game in macOS fullscreen:

| logged value | 120 fps run `B120b` | 30 fps run `B30` |
|---|---|---|
| window mode / size (`DisplayServer.window_get_size`, physical px) | 3 (fullscreen) / 3024×1898 | 3 / 3024×1898 |
| root visible rect (viewport px) | **480×301** | 480×301 |
| final transform (viewport → window) | scale 6, offset (72, 46) | same |
| camera zoom, limits | 1; left 0, top 0, right 768, bottom 448 (the 48×28 neighborhood) | same |
| undrawn iterations during the measured walk | 0 | 0 |

This is exactly the geometry of the owner's recordings (`owner-clips.md`: 2880×1806 recorded px = 480×301 at 6×, bars 72 and 46
inside the 1898-px area below the notch).

## Commands

```
caffeinate -d -u perl -e 'alarm 120; exec @ARGV' Godot --path . -s docs/workflow/camera_probe.gd \
  --write-movie <scratch>/B120b/f.png --fixed-fps 120 --max-fps 120 -- --window fullscreen --timeline south_updown --log <scratch>/B120b.csv
python3 -I docs/features/camera-fix/evidence_align.py subset <scratch>/B120b.csv <scratch>/B120b <scratch>/B120b_m
python3 -I docs/workflow/shake_measure.py frames <scratch>/B120b_m --fps 120 --rect 10,10,170,250 --scale 1
python3 -I docs/features/camera-fix/evidence_align.py match <scratch>/B120b.csv <report> 324
```

(each Godot run inside `heavy-lease.sh`; `caffeinate -d -u` keeps the display awake for the run, because a sleeping or idle
display makes macOS stop drawing the window: two earlier attempts had 451 and 1312 undrawn iterations and were discarded, see
"Attempts" below). The timeline `south_updown` (in the probe) places the player once at the meadow cell (31, 16), walks to
(31, 19) with held keys, and then, all with held or tapped move keys: down to the south edge, stop, up 4, down, single steps
up/up/down/down, quick reversals up/down/up/down, up 1.4 s (out of the clamped zone, the view pans), down 1.6 s back to the edge.
The puppy follows on the leash; QUICK mode, NPC routines running.

Movie frames are 480×270: the movie writer center-crops the 480×301 view to rows 15..284 without resampling (movie_writer.cpp
4.7.2 lines 204–231), so pixels are exact. The ROI (x 10..179, y 10..259 of the movie frame) is park fence, path and trees left
of the player's column.

## Results

| | 120 fps (`before-B120b-frames.txt`, `before-B120b.csv`) | 30 fps (`before-B30-frames.txt`, `before-B30.csv`) |
|---|---|---|
| frames measured (movie frames of the measured phase) | 1342 (330 exact repeats while nothing moved) | 383 (54 repeats) |
| **pops (one-pixel jumps that come back)** | **131 × +1 px (picture down), each exactly 1 frame**, plus 1 six-frame, 3-px excursion during a quick reversal while the view follows the player (a real pan, not a jump) | **15 × +1 px, each 2 frames** (30 frames) |
| logged raw canvas origin y on the jump frames | −146.999969 on **131 of 131** | −146.999969 on 30 of 30 |
| logged raw origin y on all other clamped frames | −147.000000 (1033) or −147.000031 (136): no jump | same pattern |
| measured frames with origin −146.999969 that did NOT jump | 0 | 0 |

The match is one to one: a frame jumps one pixel down if and only if the camera's clamped canvas origin is −146.999969 (one
float32 step above the whole pixel −147). The log's `snap_oy` column applies the viewport's own snap rule (`T5`) and shows −146
on exactly those frames. Picture: `before-pop-frames446-448.png` (movie frames 446, 447, 448, ROI x 10..169 y 200..269, 4×
nearest): the middle frame is one pixel lower.

Frame mapping check: a movie frame's index is its row's `process_frame` (the movie writer adds one frame per iteration). With
that mapping 131/131 jumps sit on −146.999969 rows; shifted by ±1 or ±2 the jumps land on −147.000000/−147.000031 rows instead
(checked in scratch on the first valid run, `align.py`).

## The owner's method: a screen recording of a normal fullscreen run (added in T7)

A non-movie run of the same timeline on the unfixed code (`R0`, recorded with `screencapture -v` at 3024×1964, logged
3024×1898 / 480×301 / 6× / (72, 46)) shows **53 pops in 7.4 s at the edge, each +1 game px (6 screen px) for exactly one recorded
frame**, the owner's signature, and its log has 130 frames at −146.999969. Details and the fixed counterpart: `after.md`.

## Default window, for contrast (emulated, R9b condition 4)

A 60 fps run at the size WindowFit would choose here (2400×1350 window, view 480×270, 5×; set by the probe because movie runs
skip the real fit) walked the same timeline: the clamped origin was −178 with float error (e.g. −177.999969 at one frame) and
the frames showed **no** jump (only the real one-pixel pan when the camera reached the clamp). Scratch run `cap2`, not kept
in the repo; repeated in the T8 matrix with the final probe.

## Attempts (honest list)

- `cap1`, `cap2` (60 fps, emulated default window): probe development (a walk overshot its goal; the window size was applied
  too early). In `cap2` an unplanned switch to fullscreen happened mid-run (cause unknown; not in the timeline); its log already
  showed 3024×1898 / 480×301 / 6× / (72, 46).
- `cap3` (120 fps fullscreen): first reproduction (132 pops, correlated in scratch), before the probe's snap column was corrected.
- `before120`, `before120b` (fullscreen): 451 and 1312 undrawn iterations (display idling): discarded. `before120c`: valid,
  identical result to `B120b`. `before30`: fullscreen animation overlapped the timeline (104 undrawn): discarded; the probe now
  waits for 30 drawn iterations in a row before the timeline starts.
- `B120` (fullscreen requested): macOS did not apply fullscreen (window stayed 1440×810); the probe now raises the window,
  retries and fails the run (exit 3) if fullscreen is not reached. `B120b`, `B30`: the valid runs above.
