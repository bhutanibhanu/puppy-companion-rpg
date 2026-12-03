# Visual check: Emma and Cooper encounter (T22)

Real rendered frames of the encounter, captured in Godot movie mode on 2026-11-17. Graybox art only: the
player (blue), Emma (pink), the puppy (orange) and Cooper (tan) are solid placeholder rectangles, and the
player and Emma are 16x32, so they hide the cell above them. Nothing here judges art.

## How it was captured

- Scratch folder (not in the repo):
  `/private/tmp/claude-501/-Users-ray-dev-puppy-companion-rpg-encounter-emma-cooper/f98fea20-525a-4293-a829-98013a39e573/scratchpad/visual/`
  holding `probe.gd` / `probe2.gd` (the `extends SceneTree` probe), `sheet.sh` (ffmpeg contact sheets), the
  `*.log` state logs and the PNG frame folders `calm/`, `greet2/`, `greet3/`, `over3/`.
- Command (one scenario per run, each under the 120 s alarm; scenario = `calm`, `greet` or `overwhelm`):
  `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . --write-movie <scratch>/<dir>/f.png --fixed-fps 30 --max-fps 30 -s <scratch>/probe2.gd -- <scenario> --no-window-fit`
- The probe instances `scenes/debug/encounter_test.tscn` (the real Main, the real encounter), waits for
  `ready_to_play`, then drives the real input: `observe` (Q), `interact` (E), `move_*` held for walking. Menu
  picks go through `UI.handle_action(move_down / confirm)` like the tests do. It logs the frame number, the
  phase, every actor cell, the camera center, toast text and menu options every 10 frames.
- Frame numbers below are PNG numbers (`f%08d.png`; the probe's `d` value). 30 frames = 1 second.
- Every run exited 0 with no `ERROR` line. No Godot process of mine was left running. Movie mode worked on
  this Mac after the reboot: no hang and no graphics trouble.
- The test scene's own key list (HUD, top of the frame, about 80 px) sits over the fence row, so toasts and
  emotes drawn near the top overlap it. That is the debug HUD, not the game.
- Seen about 20 frames in total (several as 2x contact sheets of a 240x150 crop).

## Scenario 1: calm branch (stats preset calm), "Let's just watch from a distance"

| Frames | What I saw |
|---|---|
| 123 to 153 (viewed 130) | Q before talking. Toast `a few steps apart`. Frame: Emma (14,16) with Cooper below her at (14,17), the player beside her, the puppy 2 cells left. No emote over either dog. The toast matches the picture on distance and emotes, but it names neither dog's behavior (see follow-up 2). |
| 261 (viewed 262) | Conversation menu with 5 options (`Has Cooper met puppies before?` ... `A gradual greeting sounds good`). The puppy shows `?`. |
| 343 to 409 (viewed 356, 368, 378, 392, 400) | Staging walk. Emma steps one cell at a time: (14,16), (15,16), (16,15). Cooper trails to (15,16), then walks (17,16), (17,14), and ends on (16,14), next to Emma. The puppy stays on (12,16): 6 cells from Cooper, so 5+ apart. The camera center stays (240, 264) the whole time. |
| 409 to 613 (viewed 400, 570) | OBSERVING. Both dogs still. Cooper is behind Emma's tall placeholder sprite (follow-up 3). |
| 559 to 613 (viewed 570) | Q while observing. Toast `Cooper stands calmly next to Emma. far apart`. Matches: no emotes, 6 cells. |

## Scenario 2: greeting with a calm puppy, "Give them more room"

| Frames | What I saw |
|---|---|
| 273 to 315 (attempt 0, before the data fix) | Staging aborted: Emma at (16,16), Cooper stuck on (15,16), then "Oh, there isn't much room around here for them to meet." with the 2-option no-room menu. Same result in every run (5 of 5) where the puppy idled on (12,17) when E was pressed (follow-up 1). |
| 623 to 663 (attempt 1; same walk as scenario 1) | Staging works, ends in GREETING with Emma (16,15), Cooper (16,14). |
| 680 to 714 (viewed 700, 712 full frame) | Player walked east to (15,16). Approach checkpoint: Cooper stepped to (15,14) and shows `!` (drawn over the fence row), the puppy shows `?`, a 4-option menu (`Continue slowly`, `Give them more room`, `Ask Emma to hold Cooper`, `End`) opens to the right and is fully readable. |
| 717 to 781 (viewed 745, 765, 790) | Pick "Give them more room". Emma's line (`Let's give them a little more room. Come on, Cooper, this way.`), then Emma goes (16,15) to (18,15) and Cooper (15,14) to (17,14), one cell at a time and together. The puppy stayed on (14,16), so the puppy to Cooper gap grew from 3 to 5 cells and did not shrink back. |
| 781 to 880 | The next checkpoint menu offers 3 options (no `Ask Emma`, Cooper is no longer pulling). The camera eases after the player. |

## Scenario 3: overwhelmed (stats preset wary, tier 1)

| Frames | What I saw |
|---|---|
| 680, 714, 726 | Three checkpoint menus in a row, each answered `Continue slowly`. The player walked east (15,16), then (17,16). |
| 727 to 752 (viewed 727, 740, 752) | Puppy shows `...` (white dots, readable, drawn over Emma's pink body) at (16,16). Cooper `!` on the fence row. |
| 743 to 765 (viewed 750 full frame) | Emma: `Whoa, Cooper, that's enough. Let's take a step back.` The dialogue box is readable. |
| 768 to 795 (viewed 768, 782, 795 full frame) | Emma (16,15) to (18,15), Cooper (15,14) to (17,14). The puppy backs up (16,16) to (16,17) and shows `...`. The recovery menu opens with 3 options (`Give them more room`, `Ask Emma to hold Cooper`, `End`) and no `Continue`. Readable. |

## Scenario 4: camera

- Staging (scenarios 1 to 3): camera center constant at (240, 264) from the first step to GREETING/OBSERVING. No jump.
- Checkpoints: the camera eases after the player cell by cell: 240, 246.2, 248 (one step), then 264, 280 (two steps). It moves in one direction and does not oscillate. These are samples every 10 frames from the log plus the frames I viewed. I did not diff every consecutive frame pair, so a one-frame wobble would not show here.
- The deferred southern-edge shake (R3) did not recur: no scenario went south.

## Looks right

- Q before talking and while observing: toast text agrees with the frame (distance, no emotes).
- The staging walk is cell by cell, Cooper ends beside Emma, dogs end 6 cells apart, camera steady.
- Approach checkpoint: puppy `?`, Cooper `!`, menu readable and clear of the actors.
- Give them more room: Emma's line, then Emma and Cooper step back together; the gap grew and stayed.
- Overwhelmed: three Continues end in Emma's "step back" line, the puppy shows `...` and backs up, the recovery menu has no `Continue`.
- No errors in any run; every run quit cleanly.

## Problems / follow-ups

| # | Frames | Problem | Suggested fix | Status |
|---|---|---|---|---|
| 1 | 273 to 315 (before fix); 283 to 317 in `greet3/` (after) | Greeting staging aborts to the "not much room" menu when the puppy idles on (12,17) at E. A stage was found (Emma (16,16), Cooper start on the far side of her) but Cooper's route around Emma and the prop on (15,15) is longer than `timings.cooper_start_steps` (4), so `_stage_cooper` fails and the controller aborts. Reproduced in every run whose puppy stood on (12,17). | Quick fix: `cooper_start_steps` 4 to 8 in `data/encounters/emma_cooper/tuning.json`. Better: Stage.find (or the controller) should only accept a Cooper start cell whose actual route fits the budget. | FIXED (data only). After the change the same start reaches GREETING (Cooper walks around Emma, 6 steps). Suite: 980 passed, 0 failed. `docs/DECISIONS.md` should note the changed tuning value (T23 owns the docs). The route-aware Stage.find is not done. |
| 2 | 100 to 153 | Q before talking gives only `a few steps apart`: no Cooper or puppy line. Probable cause (read from `encounter_observe.gd`, not confirmed live): a row is used only when the cue's emote and move match, and before the conversation the dogs report move `none` where the calm rows want `still`. | Make "none" count as "still" for the calm rows, or add an idle row. Cosmetic. | FIXED in T24. The controller's Q view now reports a dog that is not mid-step and has no scripted move as `still` (the calm rows match), so Cooper's line is in the toast before talking; the strict emote/move match is unchanged. |
| 3 | 400, 570 | Cooper, standing next to Emma at (16,14) above her (16,15), is hidden behind Emma's 16x32 placeholder. The `!` and `...` emotes still show. | Art pass (known placeholder issue). | FIXED after owner playtest 1 (a missing prototype cue is not deferred to art): `TempCooper` draws Cooper at `z_index` 1, so he is seen above Emma (new capture below). |
| 4 | 768 to 795 | Give room moves Emma and Cooper along the original stage axis (east), not away from the player. When the player has walked past their column (my probe took a detour to (17,16)), they end 2 cells from the player. A normal approach from the west shows no problem (scenario 2). | Check whether the step-back direction should be recomputed from the player at the time. Edge case, unverified in normal play. | FIXED in T24. `_lead_back` and `_has_room_behind()` now take the direction at the moment of the beat (the dominant axis from the puppy to Emma, horizontal on a tie) instead of the staging axis, so Emma and Cooper move away from where the puppy is now and the action is offered only when that first step is free. |
| 5 | 130 | The test scene's key list covers the top 80 px and overlaps toasts and high emotes. | None needed (test scene only). | FIXED after owner playtest 1, see below. |

## Re-check after owner playtest 1 (2026-11-18, movie mode, same method)

Scratch folders `visual/g4`, `g5`, `w1` (greeting scenario, the same with a backing behind the emotes, the wary
scenario). Zero `ERROR` lines. Seen: about 12 frames, one enlarged 4x.

- **Key list:** white 10 px text on a dark, nearly opaque panel, no outline. It sits bottom left while nothing is
  said (clear of the toast, Emma's bubble, the menus) and moves to the top left, under the toast, while a dialogue
  or menu is open (so it never covers the dialogue lines). The first attempt at the bottom covered the start of
  Emma's dialogue text, which is why it moves.
- **Emotes:** the bare white `!` over the cream fence row was nearly unreadable. Both dogs' emotes now have a dark
  backing during the encounter: `!` on Cooper, `?` on the puppy (approach checkpoint, frame 288 enlarged) and
  `...` on the puppy (wary scenario, frame 405) are clearly readable.
- **Cooper:** seen above Emma after the staging (frame 250), where he used to be hidden.
- **Movement cues:** Emma's staging and the step back still go cell by cell; the menus, the toast and Emma's
  lines are unobstructed. A first capture run (`greet`) only showed a black window: my probe preloaded the scene
  before the autoloads existed (a probe problem, not the game; the game boot smoke was clean). The wary probe
  ended on the alarm (exit 142) only because the probe waited for a "Continue slowly" option the recovery menu
  does not have.

## Manual play checklist (for the owner)

1. Start: `/Applications/Godot.app/Contents/MacOS/Godot --path . res://scenes/debug/encounter_test.tscn` (or open the scene and press F6 in the editor). The key list shows at the top left; the player stands beside Emma, Cooper next to her, the puppy next to you.
2. Press F7 once (stats `calm`, tier 0). Press Q before talking: a toast about the distance appears and matches what you see.
3. Press E on Emma, read the lines, pick `Let's just watch from a distance` (4th option). Expect Emma's staging line, then Emma walking about 2 cells, Cooper ending beside her, the dogs 5+ cells apart, and a steady camera.
4. Press Q while they stand there: the toast describes Cooper and the distance. Press Space, pick `End`: Emma's closing line and the encounter finishes.
5. Press F8 (restart). Press E, pick `A gradual greeting sounds good` (5th option: arrow down 4 times, Enter). If you get "not much room", pick goodbye, press F8 and try again (that was follow-up 1).
6. Walk east toward Cooper (D). At the approach checkpoint expect the puppy `?`, Cooper `!` and a 4-option menu. Pick `Give them more room`: Emma says her line, Emma and Cooper step back together, the gap stays.
7. Pick `Continue slowly` at each checkpoint instead, with calm stats: expect the contact and Emma's positive closing line (`POSITIVE_GREETING`).
8. Press F8, then F7 until the stats show `wary` (tier 1), start the greeting again and pick `Continue slowly` at every checkpoint. Expect the puppy `...` and backing up, Emma's "step back" line and the recovery menu with `Give them more room`, `Ask Emma to hold Cooper` and `End` (no `Continue`).
9. At a checkpoint with a tier 1 puppy, pick `Ask Emma to hold Cooper` (offered only while Cooper is pulling): Emma holds him and the walk resumes.
10. Press F7 until `uneasy` (tier 2), start the greeting: expect the puppy to show `...` and back up earlier.
11. During the greeting, walk away (S, many steps) without picking anything: the encounter ends as `walked_away` and the game is free again.
12. Press F6 to change the temperament and F9 after editing `data/encounters/emma_cooper/tuning.json`: only emotes change with temperament; a valid tuning edit restarts the encounter, a broken one keeps the old one and prints the error in the key list.

Outcomes and stat changes for each of these branches are asserted in `tests/encounter/test_branches.gd`.
