# Check matrix on the fixed code (camera-fix T8, 2026-12-08)

Code: 1b44e25 (fix, D-180) plus the probe's `keep` window option and a reachable house timeline (T8 edits to
`docs/workflow/camera_probe.gd`). Every Godot run went through the heavy-job lease, wrapped in `caffeinate -d -u`; every row below
had **0 undrawn iterations** in its measured part unless stated. "Pops" = one-frame (or few-frame) jumps that come back, measured
by `shake_measure.py` on the frames; "origin" = the logged snapped canvas origin on the axis that is clamped (viewport px). Per-row
tool reports are in `matrix/`, the per-state origin tables in `matrix/origins-by-state.txt`, the frame check in
`matrix/framecheck.txt` (`frame_check: OK 120 frames`, 12 folders). Movie commands use
`cap.sh <name> 120 <window> <timeline> [rect]` (the T4 command shape, `before.md`).

QA round 1 fix F1 (4afa6d5, bias only while clamped): the south edge (movie and screen recording), the odd width and the house
round trip were re-captured on that code with the same commands; every result is the same (`after.md`, last section; `f3/`).

| case | command (window, timeline) | logged window / view / scale | tool (frames) | clamped-axis origin (log) |
|---|---|---|---|---|
| **South edge, up/down, stops, taps, reversals** (the owner's case) | fullscreen, `south_updown` (T7 `A120`, `A30`) | 3024×1898 fullscreen / 480×301 / 6× | 0 clamp pops (was 131 and 15) | y −147 on every clamped frame (raw −147.015625 ± 1 ulp) |
| South edge, real screen recording (owner's method) | non-movie fullscreen + `screencapture -v` (T7 `R1`; BEFORE `R0`) | same | 0 events in 443 recorded frames (BEFORE: 53 pops) | y −147 (BEFORE: −146 on 130 frames) |
| South edge, walking along it | fullscreen, `south_lateral` (`AL120`) | same | 0 vertical events; 112 horizontal pan events (whole-pixel pans with the player), net 0 | y −147 on all 624 rows |
| North edge | fullscreen, `north_edge`, rect 10,10,160,250 (`MN`) | same | 0 pops; 2 pan events (the view leaves the top clamp by 1 px when the player walks down past it, and comes back) | y 0 (raw −0.015625) while clamped; x 0 (left clamp too) |
| West edge | fullscreen, `west_edge`, rect 290,10,170,250 (`MW`) | same | 0 events | x 0 on all 767 rows (y also clamped at 0) |
| East edge | fullscreen, `east_edge` (`ME`) | same | 0 events | x −288 on all 767 rows (480 is even: no bias, raw −288.000000) |
| **Odd width** at the east edge | window 2886×1620, `east_edge` (`MO`) | 2886×1620 windowed / **481**×270 / 6× | 0 events (movie frames are resampled from 481 to 480 wide, so the log is the stronger evidence here) | x −287 on all 767 rows (raw −287.015625: the bias on the odd axis) |
| **Odd height, windowed** | window 2880×1638, `south_updown` (`MW273b`; a first attempt `MW273` stopped drawing after 12 rows and was discarded) | 2880×1638 / 480×**273** / 6× | 0 clamp pops; 1 six-frame 3-px excursion during a quick reversal while the view follows the player (raw −145.29, not clamped; the same excursion appears in every south_updown run, BEFORE included) | y −175 on every clamped frame (raw −175.015625) |
| Default window, movie mode (**EMULATION** of WindowFit, R9b-4) | `fit`, `south_updown` (`MF`) | 2400×1350 / 480×270 / 5× | 0 clamp pops; the reversal excursion; 61 pan events | y −178 while clamped. 65 rows at −177 are the player standing on row 19 (y 312), one pixel short of the clamp (313): a real one-pixel pan when stepping to row 20, the "−177 vs −178" in the coordinator's note, unchanged by the fix (even axis) |
| **Default window, normal launch (real WindowFit)**, screen-recorded | non-movie, `--window keep`, `south_updown` (`RK`) | 2400×1350 / 480×270 / 5× (`window_note` "as launched (real WindowFit.fit)") | edge cut: 0 events in 416 recorded frames; with the walk away from the edge: 30 pan events, net 0 (the tool sees motion in this recording) | y −178 while clamped (raw −178.000000 / −178.000031, harmless on an even axis) |
| 16:10 window and resize | `fit`, `resize` (`MR`): 2400×1350 → asked 2880×1800 → 2500×1501 → 2400×1350 | macOS gave **2880×1708** (480×284, 6×) and **2500×1500** (480×288, 5×): the screen's height limit and whole-point window sizes | each size measured alone (first 30 frames after a resize skipped): 0 events in all four | y −178, −164, −160, −178: constant within each size; the change happens only at the resize frame |
| Fullscreen toggle mid-walk | `fit`, `fullscreen_toggle` (`MT`) | 2400×1350 / 480×270 / 5× ↔ 3024×1898 / 480×301 / 6× | each mode measured alone: 0 events in all three parts | y −178 windowed, −147 fullscreen, constant within each; the macOS fullscreen animation draws nothing (398 undrawn iterations, expected for a toggle; not part of any measured part) |
| House ↔ neighborhood through the door, house at **zoom 2** | fullscreen, `house_roundtrip` (`MH3`) | 3024×1898 / 480×301 / 6×, zoom 2 indoors, 1 outdoors | inside the house: 0 one-frame pops; 1 six-frame 5-px excursion during a reversal while the view follows the player (raw y 10.04, not clamped); back in the house: 0 pops, 33 pans | house: x 32 (pinned, even width); y **64** at the top edge, **−51** at the bottom edge; outdoors y 0 / x 0 |
| House framing unchanged | the same timeline on the unfixed code (`MH0`, FollowCamera temporarily restored from 355ee12, then restored from git) | same | – | every state has the same snapped origin before and after: house x 32, y 64 / −51 / 7 (following); neighborhood 0, −17, −1, −5. Only the raw values differ by the 1/64-px bias. (This unfixed house run happened to clamp exactly at −51.000000, so it showed no house pop either.) |
| Crispness | `A120` frame 800, 4× nearest crop (`after-frame800-4x.png`) | – | hard pixel edges, no blending | – |

## Not run or not verifiable here (honest list)

- **A real mouse drag of the window edge.** The probe sets sizes through `Window.size` (the same `size_changed` path), so
  intermediate drag sizes and the live-resize loop of macOS were not exercised. The tests cover every view size through the same
  signal (`tests/core/test_camera_edge_stability.gd`, `test_display_fill.gd`).
- **An external display or another scale factor.** Only the built-in Retina display exists on this Mac.
- **Odd window pixel sizes** cannot be requested on this Retina display (window sizes are whole points: 2500×1501 became
  2500×1500). Odd **view** sizes come from the window/scale division instead (1898 → 301 in fullscreen, 1638 → 273, 2886 → 481),
  and those are covered above.
- **The 6× blit itself** is not in movie frames (movie frames are the 480-wide image). It is covered by the two screen recordings
  (`R1` fullscreen 6×, `RK` window 5×), which measure the picture the display actually showed.
- The first house attempt (`MH`) was **closed by the owner** (16:15, it looked like it was looping: the old timeline's goal cell
  (10, 7) is a table, so the walk oscillated); `MH2` hit the same unreachable goal and the 120 s alarm. Both were discarded. The
  timeline now uses key holds only (`MH3`).
