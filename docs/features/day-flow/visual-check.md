# Visual check: day-flow (T14, 2026-12-08)

## How it was captured

The real `Main` (MENU start, the branch after the audio-m1 merge), a scratch `extends SceneTree` probe (not committed) that wraps `tests/day/day_env.gd`
(real keys: Enter on New Game, the number key per menu option, E per line, held movement actions through the real doors) and saves the viewport after each
step. Run in movie mode: `godot --path . --write-movie <scratch>/f.avi --fixed-fps 30 --max-fps 30 -s <probe>`. The probe saves PNGs of the viewport
(480x270) at the named moments, so the movie file itself was thrown away. The real `Main._show_end_card` built the card (real Quit / Back to the menu;
neither was pressed). Per run: the opening with real keys, out of the house door, optionally Emma, back through the house door, the prompt, "Yes" (key 1),
the narration line (E), the card, Continue (Enter). Actors walked at the real step time (0.15 s). Only these test-setup steps were used: the
puppy's stress/energy were set for the `bed` and `calm` runs (the documented AC-9 precondition), nothing else was written.

Four variants (all four card texts differ), plus one synthetic worst-case card:

| Variant | Puppy | Walk | Home (verified) |
|---|---|---|---|
| decline | playful | walked to Emma, picked "No thanks, let's give them space" (DECLINED) | sit beside the player |
| none | cautious | straight back in, no Emma, no park | sit |
| leave | curious | Emma, "A gradual greeting sounds good", then walked away with a held key | sit |
| bed | cautious | no encounter, energy set to 5 before "Yes" | bed (lie down, the puppy walked across the room to its bed) |
| calm (stress set to 60) | playful | no encounter | beside (lie down by the player) |
| worst case | n/a | the longest expanded line of each rule list, with a 12-character name and four discoveries, over a plain backdrop | n/a |

## What each frame showed

Frames kept in `captures/` (the numbers are the file prefixes):

- **1_prompt.png (the prompt).** "Done with the walk for today?" in the bottom dialogue box, "1. Yes / 2. Not yet" in the small menu above it at the right, cursor on
  Yes. Both fit, readable. The player stands above the door; the puppy is visible on its left, just above the box's top edge (its emote bubble shows above it).
  The question box covers the doorway and the strip below it, nothing important.
- **2_after_yes_narration_sit.png (right after Yes).** The leash is gone (no leash line; the puppy is beside the player, it had followed already, so the homecoming
  was a sit in place). The narration "Biscuit sits down beside you, happy to be home." is in the box **at the top** (after the fix below), the puppy and its heart
  emote are fully visible beside the player. One line, fits.
- **6_bed_puppy_walking_home.png.** With low energy the puppy walks away from the player toward the bed at the left of the room, the leash line is gone, the
  puppy is clearly visible in the open room.
- **7_bed_narration.png.** "Biscuit wanders over to its bed and settles in to rest." at the top, the puppy lying at its bed with the sleepy "Z" bubble, the bed
  next to it. Visible and in its place.
- **3_decline_card_beat1.png, 5_none_card_beat1.png, 8_bed_card_beat1.png, 9_leave_card_beat1.png (card beat 1).** A full-width panel with the yellow title
  ("Biscuit's first walk"), four lines (one or two rows each, wrapped inside the panel, nothing cut off) and one entry "> Continue", inside the frame with margin
  on every side. Light text on a dark panel, readable at 480x270. No raw `{slot}`, no digit, no stat or temperament word. The real texts:
  - decline: "You chatted with Emma and chose some space from the dogs for Biscuit, which was a good call." / "Biscuit came home and sat down beside you, happy to be home." / "Taking things at a pace that suits Biscuit is a fine way to begin." / "Next time, ask Emma a question or two about the dogs before you decide."
  - none: "You and Biscuit took a quiet, easy walk around the neighborhood." / "Biscuit came home and sat down beside you, happy to be home." / "A calm first walk is a fine start." / "Next time, look for Emma and Cooper and say hello."
  - leave: "You and Biscuit walked away from the dogs and carried on with your walk." / the same sit line / "Taking things at a pace that suits Biscuit is a fine way to begin." / "Next time, ask Emma a question or two about the dogs before you decide."
  - bed: the none text with "Biscuit came home and rested at its bed."
  - calm: the none text with "Biscuit came home and curled up near you."
  The peaceful runs (decline, leave, none) read with the same warmth as a greeting would; none of them says "only", "just" or "didn't".
- **4_card_beat2.png (card beat 2).** A small centered panel: "Thanks for playing", then "> Back to the menu" and "Quit", the cursor on Back to the menu (Quit
  is not the default, as designed). The room behind is not dimmed, but the panel's own dark fill keeps the text readable. Fits.
- **10_worst_case_card_beat1.png (synthetic).** Every line at its longest (108 to 115 characters, a 12-character puppy name, four discoveries): each wraps to two
  rows (each label 29 px high, 448 px wide), the panel is 196 px high in the 270 px frame. Nothing cut, no overflow. (It says "every surprise" with four items only
  because the synthetic input lists four; the real "all" rule lists five, still under the 140 character limit.)

## Defects found

1. **Fixed (this lane): the narration box covered the puppy resting at its bed.** Said through `UI.say` with no `source`, the box stayed at the bottom over the lower
   part of the 2x house, and in the bed run the puppy and the bed were half behind it (a frame, not a guess). `DayFlow._narrate` now says the line through
   `UI.play_dialogue` with the player as `source` when the UI has that method (the same pattern the opening lane's gate hint uses), so art's top-anchor rule moves
   the box to the top. Re-captured: frames 2 and 7. Two new tests in `tests/day/test_day_flow_finish.gd` (the source is the player, and no player still plays); the first
   fails on the old code.

## Seen, not changed

- **Card line 2 repeats the narration almost word for word** ("Biscuit sits down beside you, happy to be home." then "Biscuit came home and sat down beside you, happy to be home.").
  `tests/day/test_outing_homecoming.gd` asserts "the card says the same" on purpose, so I left it. It reads slightly doubled when the player has just read the narration;
  an owner wording decision (for example dropping ", happy to be home" from the card line) if it bothers them.
- **The puppy was visible at its place in every homecoming frame** (beside the player at the door, or at the bed). It was never hidden behind the player in the
  house, because it ends beside the player (to the left), not above. OQ-D31 (the following puppy hidden behind a player walking down) was **not observed**, and
  this capture did not walk the outdoor road with a camera on it, so it neither confirms nor clears it.
- In the `calm` run the puppy shows a "!" emote while lying near the player after "Biscuit curls up near you." It is the puppy lane's emote for that state, not this lane's.
- With the real `UI` autoload the top-anchor switch follows the router's zoom; the probe used the test UI instance, which reads the same autoload table, so the top placement
  seen here is the same rule the real game uses. A real playthrough with the autoload UI was not run.
- The movie driver renders slowly (about 100 ms a frame when it writes PNGs), so the probe's real-time budgets only held with the `.avi` writer; an early run with PNG output
  failed the opening for that reason (a probe artifact, not a game defect).

## Final capture (T20, 2026-12-08): the whole ending, "Back to the menu" and the returned title

**How:** the same method as above, rerun at the end of the lane on the merged tree (HEAD after T19), following `docs/workflow/seeing-the-game.md`: a windowed
run (not headless) in movie mode (`--write-movie ... --fixed-fps 30 --max-fps 30`, a scratch probe that `load()`s its script at runtime), the viewport saved as PNG at
named moments into a new folder, then `docs/workflow/frame_check.gd`, which printed `frame_check: OK 9 frames` (exit 0; every frame has between 6 and 64 colours,
none empty). The frames are in `captures/final/`. This run uses **Main's own end card** (`Main._show_end_card`: the real Quit and the real "Back to the menu"
callback, Quit not pressed), with real keys all the way from the title: New Game, the character and puppy screens, the opening, out of the door, no encounter,
back in, "Yes", E on the narration, Enter on Continue, Enter on "Back to the menu", Enter on New Game. The one test-setup step is Emma's routine parked (as every
encounter fixture does). Temperament pick 0 was injected, as in the tests.

| Frame | What it shows |
|---|---|
| `00_title_first.png` | The title: "Puppy Companion RPG", New Game (cursor), Continue greyed, Settings, Credits, Quit. |
| `01_house_after_intro.png`, `02_walk_outside.png` | The house after the intro, and the player outside on the walk. |
| `03_prompt.png` | "Done with the walk for today?" with "1. Yes" (cursor) and "2. Not yet". The puppy stands beside the player with a "?" emote, visible. |
| `04_narration.png` | The line "Biscuit sits down beside you, happy to be home." in the box at the top, the puppy sitting beside the player, nothing hidden. |
| `05_card_beat1.png` | Card beat 1: the yellow title "Biscuit's first walk", four lines inside the panel (nothing cut off), "> Continue". Text printed by the probe: "You and Biscuit took a quiet, easy walk around the neighborhood." / "Biscuit came home and sat down beside you, happy to be home." / "A calm first walk is a fine start." / "Next time, look for Emma and Cooper and say hello." |
| `06_card_beat2.png` | Beat 2: "Thanks for playing", "> Back to the menu" (cursor, so Quit is not the default) and "Quit". |
| `07_title_returned.png` | After Enter on "Back to the menu": `returned_to_title` fired once, the card is gone, no input lock is held, and the title is up with New Game under the cursor and Continue still greyed. |
| `08_new_game_first_screen_again.png` | Enter on New Game from that title: the character screen again ("Who are you?"). The name field shows the greyed default "Sam" (the placeholder), which is also the name typed in game 1, so this frame alone does not prove a clean session; the whole-cycle tests do (`tests/day/test_return_cycle.gd`). |

What the probe printed at the end of the run: `returned 1 card still false locks []` and the playtime line `DayFlow playtime: play=0m08s wall=0m02s outcome=none`.
**That 8 seconds is a scripted run with held keys and parked actors. It is not a natural playtime and is not quoted as one** (OQ-D60 stays pending).

Seen, nothing changed: no new defect. The movie's `.avi` was not written (the probe's output folder did not exist, so the writer logged `ERR_UNCONFIGURED` per frame;
the game and the PNG snapshots are unaffected). OQ-D31 was again not exercised (no outdoor walk with the camera on the following puppy).

**Wording note (after QA round 1).** The frames above were captured before one wording change: the `sit` homecoming text no longer says "happy to be home" (no recorded fact supports an
emotion). The narration now reads "Biscuit sits down beside you, home again." and card line 2 "Biscuit came home and sat down beside you." Layout is unchanged (the new texts are shorter), so
the frames were not recaptured; the strings are asserted in `tests/day/test_day_data.gd` and `tests/day/test_outing_homecoming.gd`.
