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
| Check-in (OVERWHELMED unrecovered, frame 420) | "I'm keeping him closer from now on. We'll give your pup some room." (changed per owner review; frame taken before) after "Oh, hey. I'm so sorry about Cooper earlier. He got way too worked up." |
| Recovery (OVERWHELMED recovered, log only) | "There you two are! Thank you for giving Cooper room earlier." then "I keep telling him to slow down. He's trying, I promise." |

## Anything odd, and what became of it (owner review 2026-12-08)

1. **The check-in ended on a question the player could not answer.** Fixed on the owner's instruction: the second panel is now
   "I'm keeping him closer from now on. We'll give your pup some room." (no new menu). The frame above was taken before the change.
2. **The red "!" over Cooper is his own playful idle cue, not leftover encounter state.** Traced with a per-frame log of his
   emote, brain state and idle action in a fresh movie-mode run (DECLINED, encounter stored as completed, so no encounter controller
   ever existed): at t=405 `emote='!' bstate=1 kind=excited idle=hop held=false`, gone by t=480. State 1 is his idle state, `kind=excited`
   is the playful flavor's reaction emote, and the bubble is the normal white style (the encounter's dark emote backing is not
   applied). A headless sample of 1500 frames in the same setup showed it only intermittently, which fits a timer-driven idle cue.
   Kept as an expected personality cue: `tests/npc/test_npc_companion.gd` pins that a calm playful Cooper shows "excited" and never
   "uneasy" with no encounter backing, and `tests/npc/test_npc_companion_integration.gd` checks that after a real completed
   encounter he is not held, no encounter backing is left on his or the puppy's emote, and any cue he shows at that moment is one of his idle cues (excited or curious; a single-frame sample, so it cannot rule out a different cue at another moment).
3. The walk to Emma was a snap placement six tiles away (then real steps), so the first-approach walk-in from the house door was not
   filmed; `tests/npc/test_npc_companion_integration.gd` walks the whole way.
4. The recovered run was not looked at frame by frame (its logged lines match the file).
