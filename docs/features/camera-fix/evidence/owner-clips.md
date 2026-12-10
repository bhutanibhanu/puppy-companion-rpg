# Owner recordings, re-measured (camera-fix T2, 2026-12-08)

Tool: `docs/workflow/shake_measure.py` at fd70cf1 (T1). Sources (read-only, outside the repo; the names contain a narrow
no-break space before "AM", resolve them with a glob):

- clip 1: `/Users/ray/dev/puppy-companion-evidence/Screen Recording 2026-12-08 at 11.09.08 AM.mov`
- clip 2: `/Users/ray/dev/puppy-companion-evidence/Screen Recording 2026-12-08 at 11.10.35 AM.mov`

Raw reports (every decoded frame with its timestamp and offset, every event and pop): `owner-clip1.txt`, `owner-clip2.txt`.

## Geometry of the recorded game picture

Both recordings are 3024×1964 h264 (the built-in display), variable frame rate. In clip 2's first decoded frame (decoded with
`-fps_mode passthrough`, grey, row/column means over the middle of the picture) the game picture spans recorded columns
72..2951 (**2880** px) and rows 112..1917 (**1806** px): **480×301 game pixels at 6×**. Bars: 72 px left and right, 46 px above
and below inside a 1898-px-tall area that starts at row 66 (the strip above is the notch area). This agrees with D-037's 2026-11-10
measurement ("MacBook fullscreen, measured 3024×1898 below the notch, shows 480×301 at 6×"). It is the recording's geometry;
the engine's own view size is logged in T4 (R8 condition 3).

## Commands

```
python3 -I docs/workflow/shake_measure.py video "<clip 1>" --rect 90,1560,1260,350 --scale 6 --range 36 --out owner-clip1.txt
python3 -I docs/workflow/shake_measure.py video "<clip 2>" --rect 90,130,900,1600  --scale 6             --out owner-clip2.txt
```

ROIs: clip 2 uses the left third of the picture (park fence, trees, the road at the top; the player and puppy stay right of
recorded x ≈ 1450, the capture bar right of x ≈ 1650). Clip 1 pans horizontally and has NPCs walking in the left and top areas,
so it uses the bottom strip (south fence and hedge, recorded rows 1560..1909, x 90..1349), left of the player and the capture bar.
A wider ROI on clip 1's meadow was refused by the tool as ambiguous (flat grass), as designed. Clip 1 needs `--range 36` because
its horizontal pan moves up to 3 game px between consecutive recorded frames.

## Results

| | clip 1 | clip 2 |
|---|---|---|
| decoded frames / timestamps | 938 / 938 (the container header says 939; `ffprobe -show_frames` lists 938 and ffmpeg decodes 938) | 377 / 377 |
| exact duplicate frames | 0 | 0 |
| frame interval | mostly 16.7 ms (60 Hz), up to 58 ms | 348 × 16.7 ms, 28 × 25.0 ms |
| vertical events | 104, all inside pops | 56, all inside pops |
| **vertical pops** | **52**, each **+1 game px** (the picture moves down 6 recorded px) for **exactly one decoded frame** (48 × 16.7 ms, 4 × 25.0 ms), then back | **28**, each **+1 game px** for **exactly one decoded frame** (26 × 16.7 ms, 2 × 25.0 ms), then back |
| vertical pans | none: the view never scrolls vertically | none |
| horizontal | 63 events, all pan (the view follows the player east/west); 0 horizontal pops | 0 |

Pop start frames, clip 2: 27 31 36 38 43 47 52 76 81 83 90 92 97 99 101 116 125 132 137 139 146 148 181 183 188 197 206 213
(none after 3.69 s, when the player stops at the edge). Clip 1: 41 50 57 62 134 136 141 145 150 157 196 198 271 362 367 369 390
397 406 425 432 437 441 446 463 465 470 479 486 518 523 525 532 534 549 551 556 565 572 592 594 599 601 603 608 646 648 655 657
662 664 666. The pops come 2–5 frames apart while the player walks, about two per 0.15 s grid step.

Visual cross-check: `owner-clip2-frames26-28.png` (clip 2 decoded frames 26, 27, 28; recorded x 300..539, y 1700..1879, enlarged
2× nearest): the fence and hedge in frame 27 sit one game pixel (6 recorded px) lower than in frames 26 and 28.

## Compared with the coordinator's resampled report

The earlier `polish/evidence-analysis/shift.py` decoded through a 120 fps resample (clip 2: 782 frames for 377 real ones) and
printed `-1` timestamps past its timestamp list. Its shift counts (clip 1: 104 = 52 pairs; clip 2: 56 = 28 pairs) match the
event counts here, but its "one to two frames" duration was an artefact of the duplicated frames: every pop lasts exactly one
recorded frame. Read: while the view is clamped vertically (it never scrolls vertically in either clip) and the player walks,
single rendered frames show the whole background one game pixel lower; the cause is for T4/T5.
