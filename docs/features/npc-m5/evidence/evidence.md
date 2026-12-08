# npc-m5 evidence (T7)

Everything here is **scripted or simulated, not a human playthrough.** No person played the game for this evidence. `evidence_probe.gd` (in this folder, copied
from `docs/workflow/capture_probe.gd`) presses the production keys (`move_*`, `interact`, `confirm`, `cancel`, `move_down`) through `Input`, the way a player would, but a
script decides where to walk and when to press. Its one shortcut: it leaves the house with `SceneRouter.go_to("neighborhood", "from_house")` instead of walking to the
door. In every run below the real Main, real NpcDirector, real conversation gate, real UI, and **both** routines (Emma's and Mrs. Wilson's) run on their own clock.
Owner feel check (OQ-G62): not done by anyone; see the end.

## How the frames were made

`docs/workflow/seeing-the-game.md` was read first. Each capture is a real window (never `--headless`), run through the heavy lease, into a new folder, with
`--write-movie <dir>/f.png --fixed-fps 30 --max-fps 30`; the first 20 frames are not used; `docs/workflow/frame_check.gd` was run on the folders and the
frames quoted below were opened and looked at. Frames are kept outside the repo (scratch, not committed):

| folder | scenario | frames | frame_check |
|---|---|---|---|
| `/tmp/npc-m5/cap1` | talk to Mrs. Wilson, Emma's route running | 237 | `frame_check: OK 10 frames` (means 117 to 149, 62-64 colours per sampled frame) |
| `/tmp/npc-m5/cap2` | toward Emma: **failed attempt** (probe bug: Esc does not close Emma's offer menu, so the probe sat in the menu until the frame cap; the frames were fine, the script was wrong) | 2703 | not used |
| `/tmp/npc-m5/cap3` | toward Emma, decline picked; ended the probe while Emma's closing lines were still open (probe bug, fixed) | 474 | not used |
| `/tmp/npc-m5/cap4` | **toward Emma, decline picked, ends clean** | 524 | `frame_check: OK` for cap4 and cap6 together (20 sampled frames, means 119 to 152, 62-64 colours) |
| `/tmp/npc-m5/cap5` | encounter: ended 90 frames after the staging started (probe tail too short, fixed) | 549 | not used |
| `/tmp/npc-m5/cap6` | **encounter (gradual greeting accepted), Mrs. Wilson roaming** | 909 | see cap4 |

The two "failed" tries (cap2, cap3) were script mistakes, not black or empty frames; the final runs are cap1, cap4 and cap6. The log lines below come from the probe's
`[ev]` output of those runs (`t` = seconds of game time, cells are `(x, y)`; `gate` 0 OPEN, 1 BLOCKED, 2 GRACE, 3 SPACING).

## 1. Approaching and talking to Mrs. Wilson with Emma's route running (cap1)

Log: the player leaves at (5,6); at t=3.0 stands at (13,7) beside Mrs. Wilson at the porch plants (14,7), her greeting bubble is showing and the gate is in SPACING (3);
the player presses E at t=3.1: her dialogue opens, `gate=1` BLOCKED (t=4.0); her petting menu was answered with Esc; `gate=2` GRACE at t=5.0 and `gate=0` OPEN at t=7.0.
Emma meanwhile walked on her own: (14,16) -> (16,16) at t=5 -> (19,16) at t=6 -> (19,19) at t=7 (the new loop corner order).
Frames looked at: `f00000078` (the player beside Mrs. Wilson, Emma at the bottom in the park), `f00000104` (Mrs. Wilson's line "Oh, aren't you precious! May I pet your puppy?", the
three-choice menu, her own greeting bubble still above her: the speaker's bubble is left alone), `f00000181` (after the talk: the `[E] Talk` cue over her, Emma walking the
path at the bottom). **Seen:** the talk works through the real keys while both routines run; the gate blocks during the talk and reopens after the grace window.
**Not seen:** a second NPC's bubble being removed (nobody else was near), any frame of a human reacting.

## 2. The same toward Emma (cap4)

Log: the player walks the sidewalk to the park gate; at t=4.0 the park-arrival line opens (`gate=1`, a conversation of its own, nobody greets during it); at t=5.0 `gate=2`; at t=6.0
Emma, who has left her bench for the north-east loop corner (18,16), shows her greeting bubble (`bubbles=["emma"]`, `gate=3`); E at t=6.9 opens her conversation (`gate=1`);
Mrs. Wilson keeps pottering the whole time: (14,7) -> (13,6) -> (10,6) -> (10,7) -> (11,6) -> (13,7) -> (14,7) while the offer menu (five options) is open; the probe picks
"No thanks, let's give them space"; by t=15.0 Emma is released (`gate=2`), walking on (19,17) -> (19,20) -> (19,23) and `gate=0` at t=16.0. Frame looked at: `f00000231` (Emma's
greeting bubble and her line "This is Cooper. He loves meeting other dogs. Do you want them to say hi?" with Cooper beside her; Mrs. Wilson's sprite at the top edge of the
screen). **Seen:** Emma's route runs from the bench to the loop and on after the talk, Mrs. Wilson is never frozen by Emma's conversation, nothing greeted during the park-arrival line.
**Not seen:** a bubble removed by a conversation starting (the greeting that was showing belonged to the speaker).

## 3. The encounter with Mrs. Wilson roaming (cap6)

Log: the same approach; the probe picks "A gradual greeting sounds good" at about t=13 and the encounter starts; from t=15.2 Emma is controlled by the encounter and walks to her stage
cell (19,19) while the player stays at (19,15); `gate=1` BLOCKED the whole time (t=15 to 30, the `encounter` lock, no dialogue open); Mrs. Wilson keeps walking her route in the
north: (10,7) -> (11,6) -> (13,7) -> (14,7) -> (13,6) -> (10,6) -> (10,7) -> (11,6) -> (13,7) until the probe ended at t=30.2. Frames looked at: `f00000503` and `f00000905`
(Emma and Cooper on the loop path at their stage cell, the puppy near the player, the sprite of Mrs. Wilson at the top edge). **Seen:** staging at the new loop corner works
with the other NPC roaming, no one is pushed, the gate stays blocked through the encounter. **Not seen:** the rest of the encounter (the probe does not drive the later
phases) and the gate reopening after it; both are covered by tests (`tests/encounter/test_staging_other_npc.gd`, `tests/npc/test_npc_gate_integration.gd`), not by this capture.

## 4. Both NPCs' positions over several minutes, and the meeting table

- **Live log** (`live_log.txt`, summary in `live_summary.txt`): the real game headless with `--fixed-fps 30` for 433 game seconds, the player parked at (45,17), both routines on the
  director's clock, one line per second. Emma: 66 distinct cells, rows 12 to 23 (south of the road), moving in 77 % of the sampled seconds, longest stay on one cell 5 s.
  Mrs. Wilson: 37 distinct cells, rows 6 to 9 (north of it), moving in 60 % of the sampled seconds, longest stay 4 s. Closest the pair was at a sampled second: 4 cells (Manhattan).
  The gate stayed OPEN throughout (nobody near, no conversation). Neither NPC ever stood still for long or crossed to the other half.
- **Simulation** (`route_sim_summary.txt`, from `tests/npc/test_npc_route_sim.gd`, 600 simulated seconds with a shared fixed clock, labelled SIMULATION): Emma moves 71 % of the
  time, longest stay 4.4 s; Mrs. Wilson 48 %, longest stay 3.4 s; closest the pair ever ended a tick: 3 cells; every stop of both routes reached; nothing teleports; two polite-blocker
  runs pass. `(t, cell)` CSV logs are written to `$NPC_M5_SCRATCH` (default `/tmp/npc-m5/route_sim_*.csv`) by the test and not committed (12000 lines each).
- **Meeting table** (`route_meeting.md`, from `tests/npc/test_npc_route_meeting.gd`): a scripted player on the modelled house-to-park walk; outbound at t = 3, 20, 45, 75 s she is within
  reach (a path of 5 steps or fewer to a cell beside her) in **3 of 4**, return at t = 120, 240, 360, 480 s in **4 of 4**, and in every one of the ten 60 s windows she comes within 5 cells
  of the walk corridor. This is her unperturbed timeline (a simulation); it assumes the player follows the sidewalk and the west crosswalk; the 30 x 17 "on screen" window is an estimate
  (the frames above are 480 x 270 px, 30 x 16.9 cells of 16 px), not read from the camera. The first route tried (each stop once) gave return 1 of 4, so her stop order was tuned in data
  (see `docs/lanes/npc.md`); no threshold was lowered.

## Limits

No human played this. Nothing here shows how the new routes or the quieter greetings feel (OQ-G62 is open for the owner): whether pottering between the porch and the front yard four
times before the east walk reads as natural, whether 1.5 s of quiet after a conversation and 3 s between greetings feel right (A-125, provisional), and whether a player finds Mrs. Wilson
when they want her. Viewport-size claims are estimates. The capture and log runs are a few seconds to 7 minutes long, not a full ten-minute outing.
