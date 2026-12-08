# npc-m3 visual check (T10)

Plan alignment: mvp-plan @ 275bf29 · serves AC-8, AC-7, AC-11 · beats 3 · pending: PD-2 (item 4 only, not taken)

What this is: a movie-mode run of the real game (CLAUDE.md "Seeing the game"), looked at frame by frame. It is a look, not a test; the
tests are `tests/npc/test_npc_companion_integration.gd` and the rest of `tests/npc/`.

## How it was run

- An `extends SceneTree` probe (kept in the session scratchpad, not committed: a `.gd` outside `scripts/` would get a `.uid` and an
  import entry) that loads the real `res://scenes/main/main.tscn`, waits for `is_booted()`, stores a completed Emma and Cooper
  encounter in `GameState` exactly as `EncounterRules.complete` does (outcome plus the tags flag, no stat deltas), then
  `SceneRouter.go_to("neighborhood", "from_house")`. The NpcDirector, its NpcMemoryWiring and the encounter director are the real
  ones; the scene-entry sync writes Emma's memory.
- It places the player six tiles west of the bench (a snap, to save walking time), lets Emma's routine run for about 6 s, walks the
  player up beside her with real `try_move` steps, turns toward her, then drives the conversation with real key events through
  `Input.parse_input_event` (`interact` for lines, `move_down` and `confirm` for the menu).
- Command (from the worktree root, three runs, about 25 s each):
  `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . --write-movie <scratch>/f.png --fixed-fps 30 --max-fps 30 --quit-after 1500 -s <scratch>/probe.gd -- DECLINED`
  and the same with `-- OVERWHELMED` and `-- OVERWHELMED recovered`. Exit 0, no `SCRIPT ERROR` or `ERROR` lines in any run.
- Frames viewed: DECLINED 150, 215, 240, 262, 300, 420, 570; OVERWHELMED (unrecovered) 420, 560. The recovered run was checked
  through its logged lines only (below), not frame by frame.

## What I saw

| Moment | Seen |
|---|---|
| Emma and Cooper walking (DECLINED, frame 150) | Emma, with Cooper right beside her, standing on the path while her routine runs; the player and puppy to their left. Cooper is the labelled placeholder (small dark sprite), drawn above Emma, not hidden by her. |
| The short bubble (DECLINED, frame 215) | A white speech bubble reading **"Hi again!"** over Emma as the player comes within two tiles. The puppy shows its own "?" bubble at the same time. By frame 240 the bubble is gone and by frame 262 it is replaced by the contextual "[E] Talk" cue (cooldown and cue unchanged). The invitation ("Aww, is that your puppy?") never appeared. |
| Repeat dialogue, DECLINED (frame 420) | Box with **Emma** and "No pressure at all. Take all the time you need." Logged lines: "Hey, it's you two again! Don't worry, I'll keep Cooper over here." then that line, then the menu, then "Always nice to see you two. Enjoy the walk!". |
| Follow-up menu (OVERWHELMED unrecovered, frame 560) | "Anything you wanted to ask?" with the menu **1. How's Cooper doing? / 2. Just saying hi.** at the right; the cursor ">" on option 2 after `move_down`. Panels fit the box. |
| Check-in (OVERWHELMED unrecovered, frame 420) | "I'm keeping him closer from now on. Is your pup doing okay?" after "Oh, hey. I'm so sorry about Cooper earlier. He got way too worked up." |
| Recovery (OVERWHELMED recovered, log only) | "There you two are! Thank you for giving Cooper room earlier." then "I keep telling him to slow down. He's trying, I promise." |

## Anything odd (for your manual check)

1. **The check-in ends on a question the player cannot answer.** "Is your pup doing okay?" is followed directly by the menu
   ("Anything you wanted to ask?"), and neither choice answers it. The wording is the approved draft, so I left it. A two-word fix
   would be to end the panel on a statement ("I'm keeping him closer from now on. I hope your pup is doing okay.").
2. **A red "!" shows over Cooper** for about a second while the menu or the goodbye line is on screen (seen at DECLINED frame 570
   and OVERWHELMED frame 560, not at the other frames I looked at). I did not trace its cause, so I can't say it is Cooper's own dog
   brain reacting to the puppy next to him. It is not something this lane draws. Worth a look in play.
3. The walk to Emma was a snap placement six tiles away (then real steps), so the first-approach walk-in from the house door was not
   filmed; `tests/npc/test_npc_companion_integration.gd` walks the whole way on real steps and keys.
4. The recovered run was not looked at frame by frame (its logged lines match the file).
