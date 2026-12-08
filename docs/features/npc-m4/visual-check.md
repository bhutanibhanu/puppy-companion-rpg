# npc-m4 visual check (T7)

Plan alignment: mvp-plan @ e38cbf6 · serves AC-10 (and AC-1, AC-2 indirectly) · beats 2 · pending: none

What this is: a movie-mode run of the real game (CLAUDE.md "Seeing the game", `docs/workflow/seeing-the-game.md`), looked at frame by frame. It
is a look, not a test; the tests are `tests/npc/test_mrs_wilson_integration.gd` and the rest of `tests/npc/`. **Evidence kind: scripted.** A
probe placed the player and drove real input events; no human played it.

## How it was run

- An `extends SceneTree` probe (in the session scratchpad, not committed: a `.gd` outside `scripts/` would get a `.uid` and an import entry)
  built from `docs/workflow/capture_probe.gd`: it `load()`s the real `res://scenes/main/main.tscn` at runtime, waits for `is_booted()`, then
  `SceneRouter.go_to("neighborhood", "from_house")`, sets the puppy's temperament and Stress (the arguments), snaps the player two cells
  below her porch (14,10) with the puppy beside it, parks Emma, walks up to her with a held `move_up`, and drives the conversation with real
  events through `Input.parse_input_event` (`interact` for lines, `move_down` and `confirm` for the menu). It picks the second choice
  ("Could you let it sniff your hand first?"), reads her reply, and presses E again for the remembered line.
- Command (from the worktree root, run WITHOUT `--headless`, a new existing folder per attempt):
  `perl -e 'alarm 100; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . -s <scratch>/probe.gd --write-movie <scratch>/capN/f.png --fixed-fps 30 --max-fps 30 --quit-after 900 -- <temperament> <stress>`
- First attempt `cap1` wrote nothing: the movie writer needs the output folder to exist (log: `Condition "d.is_null()"`). It was a missing `mkdir`,
  not a black window. `cap2` (curious, Stress 0) and `cap3` (cautious, Stress 70) are the two runs below. Both exit 0 with no `SCRIPT ERROR`
  (the log's `f_wav` errors are movie mode's own WAV writer, D-105).
- `frame_check.gd`: `frame_check: OK 10 frames` for both folders (mean brightness 115 to 150, 64 distinct colours). The first frames (fade-in)
  were ignored. Frames viewed: cap2 168, 225, 320, 394, 402, 412, 432, 512, 742; cap3 396, 432, 512, 742.

## What I saw

| Moment | Seen |
|---|---|
| Mrs. Wilson on the real street (cap2 168, 225) | She stands on the grass in front of the neighbor's porch (the second house), the existing `npc_mrs_wilson` sprite (light hair, maroon top), the player directly below her, the puppy below the player. The contextual **"[E] Talk"** cue is above her. |
| The question (cap2 320) | Dialogue box, speaker **Mrs. Wilson**: "Oh, aren't you precious! May I pet your puppy?" with the menu **1. Sure. Please go slowly. / 2. Could you let it sniff your hand first? / 3. Sorry, not today. It's still settling in.** The cursor starts on option 1. |
| Comfortable, curious puppy (cap2 394 to 412) | Narration "Your puppy sniffs her hand all over, then leans in for a scratch behind the ears." with a **"?"** balloon over the puppy (the curious style). About 1.5 s later (cap2 432) the balloon becomes a **heart**: that is the puppy lane's existing recognition reaction to a person it is now comfortable with (familiarity `comfortable`), not a change from this lane. |
| Her reply (cap2 512) | "Oh, how lovely! Thank you for letting it say hello first." (the sniff-first reply; a second panel follows). |
| Uneasy, cautious puppy, Stress 70 (cap3 396, 432) | Narration "Your puppy shrinks back against your leg. It would rather not be touched right now." with a **"..."** balloon over the puppy right after the choice. |
| Her reply when it held back (cap3 512) | "That's quite all right. Some little ones like to take their time." No failure framing. |
| Remembered line (cap2 742, cap3 742) | Second E, same visit: one line and no menu. cap2: "Hello again, you two! Thank you for letting me say hello earlier. Such soft ears!" cap3: "Hello again! I'll just wave from here. Some little ones like to take their time." (the cap3 frame also shows the "..." balloon: the puppy's own stressed idle cue, Stress 70.) |

## Not seen, stated plainly

- **Her notice bubble ("Oh! Hello there, little one.")** was not caught: the probe waited 45 frames after the first step, and the bubble had
  already gone by then. Its text and the cooldown are covered by `tests/npc/test_mrs_wilson_def.gd` and `test_npc_petting_wiring.gd`.
- **Her routine resuming** is not in these frames: her porch dwell is 6 s and she was still at the plants when the run ended. Resuming (she
  leaves the plants and walks on, no stuck state) is covered by `test_she_resumes_her_routine_and_remembers_it_in_the_same_visit`.
- **The decline choice** and the **playful** temperament were not captured (the tests cover all three temperaments and all three choices).
- The player was **snapped** to a cell near her to save walking time, and Emma was parked; the last step to her was a real held move.

## Anything odd

1. **The temperament emote is short-lived on a comfortable petting.** The puppy lane's recognition (a comfortable familiarity) replaces it with
   a heart after a moment. That reads well (it shows the puppy now likes her) and needs no change, but the design team may want it known
   (OQ-G60). It is the puppy lane's own behavior, so this lane did not touch it.
2. No overlap, no stuck lock, the dialogue box and menu fit the 480x270 frame.
