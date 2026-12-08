# Visual check: opening-flow

## Section 1: preliminary (T17, 2026-12-07, graybox art, art #12 not on `main`)

**How:** movie mode, a scratch `extends SceneTree` probe (not committed) that loads `main.tscn` in MENU mode and drives the real game with key events
and held movement actions from the title to the step outside: `godot --path . -s <probe> --write-movie <dir>/f.png --fixed-fps 30 --max-fps 30`
(480×270 frames, about 1100 of them). Frames were read from the numbered PNGs. No Godot process was left running by this lane.

**Looked fine**
- Title: "Puppy Companion RPG", New Game, Continue greyed, Credits, Quit. No Settings.
- Character and puppy screens: centered, readable, dialogue-panel style, a hint line, the name field with a focus outline. The typed name shows in the
  field. No temperament word and no stat anywhere.
- The intro panel ("You did it, Ana. Maple Syrup1 is officially yours.") with a 12-character puppy name fits the panel on one line. The longest first-meeting
  line ("You pat your knees and call Maple Syrup1's name, bright and friendly.") fits on one line too.
- **The puppy is visible at the start** (a dark Corgi swatch three cells east of the player, on the same row), which was the OQ-D22 problem. After the
  meeting it stays beside the player.
- The door hint ("Hold on. You'll want the leash before you head out.") shows once while the key is held, then the player stands one cell above the door.
- The leash dialogue shows the temperament reaction ("... sniffs the leash from one end to the other") and the outdoors frame shows the puppy
  following next to the player.

**Found and fixed in this lane:** the creation screens were drawn in the top-left corner (the subclasses' constructors did not call the base
`_init`, so the anchors never applied). Fixed with `super()`, and a test now asserts both screens fill the viewport.

**Placeholders and open items (not this lane's to fix)**
- The creation previews are flat swatches (A-035). T21 swaps them for the real sprites after art #12.
- Nothing marks the bowl, the hook or the puppy as interactable (the generic E cue is art's). The hook is a single orange tile in the bottom wall row.
- The outdoor leash line is not shown yet (T22 attaches the leash; the line is the puppy lane's).
- Not observed in this capture: a following puppy standing on the cell above a player who walks down (R5's follow variant). Relay only if seen in T23.
- Emma, discoveries and the park were not part of this capture and were not touched.

## Section 2: final, on the integrated build (T23, 2026-12-07, art #12 merged: real sprites, the E cue, Monogram, the 2x indoor frame)

**How:** the same scratch movie-mode probe (not committed), now with the whole opening on `main` + art #12: title, Credits from the title, New Game, character and
puppy screens, intro, first meeting, a pause with Credits over it, bowl, the door hint with the leash missing, the leash, the goal line, out the door and a few
steps along the road (about 1270 frames, 480×270). The numbers in the probe's log run a few frames ahead of the movie's file index (the first Credits shot was
file 62, not 67); frames were read by looking, not by index.

**Looked right**
- **Real sprites on both creation screens**: the chosen player preset with the chosen clothing colors on the character screen, the chosen fur's puppy on the puppy
  screen. Monogram is the menu font (the font theme arrived with the merge, no menu code changed).
- **Credits from the title**: the art panel opens over the title with the Frakassets attribution, "Up / Down: scroll, Esc: close". **Credits from the pause menu** works
  over the paused game; Esc returns to the pause menu, which Resume then closes.
- **The puppy is visible at the start** in the 2x house, beside the player, at the same row, never under them (OQ-D22 closed in play).
- **The E cue** shows on the bowl (`[E] Interact` above the player and the outline on the faced cell). It is art's; this lane builds none.
- The first meeting, the bowl menu ("1. Fill the bowl / 2. Not yet"), the door hint ("Hold on. You'll want the leash before you head out."), the goal line
  ("Let's take Maple Syrup1 to the park for its first walk.") and the 12-character name in every panel all fit and read well.
- **Outside**: the puppy follows and **the outdoor leash line is drawn** between the puppy and the player (the puppy lane's `LeashLine`), after the leash was attached.
- The pause menu is a small centered panel with Resume, Credits, Quit and no Settings.

**Seen, not this lane's to fix**
- After the gate's step back the puppy can end up standing in the doorway cell (the swap with the following puppy). It is visible and harmless.
- The pause menu is small beside the 2x house (it does not scale with the indoor zoom). It stays readable.
- Not seen: a following puppy hidden under the player outdoors; Emma and the discoveries were not part of this walk.
- 16:10 and fullscreen are still unverified (OQ-D26, art's).

## Section 3: the owner-skipped playtest, done by the lane (2026-12-08, after PR #14 exports merged into the lane)

**Method.** The NORMAL game, no test harness: a scratch probe (not committed) loads the project's main scene with `change_scene_to_file` (so `Main` is the current scene and
`AUTO` resolves to the title by itself, no start mode forced, overlay absent) and presses only real key events through `Input.parse_input_event` (the path a keyboard takes: W, A, S, D, the
arrow keys, Enter, E, Esc, 1 to 3, typed letters, with a key-up after every key-down). Normal actors and routines run (Emma walks her route, the puppy follows). It teleports nothing, calls no
interaction handler and resets nothing; it only READS state (cells, flags, locks) to decide when to press the next key and to print evidence. Movie mode, 480×270, about 1900 frames per run. Two full runs: leash
collected last, and leash collected first. The probe window is set always-on-top: **a covered macOS window stops rendering and the movie then repeats one stale frame** (two earlier runs were
discarded for that; the final clean run has one identical stretch only: the 150 frames the game was paused).

| Area | What the capture and the printed state show |
|---|---|
| Title, Credits | Title with New Game, Continue greyed, Credits, Quit; no overlay, no Settings. Credits opens art's panel (attribution text), Esc closes it, the cursor is where it was. |
| Creation, previews | Character and puppy screens centered, Monogram 16, real sprites that change with the preset, the clothing colors, the breed and the fur. No temperament word, no stat. The typed names reach the intro ("You did it, Maple. Waffles is officially yours."). The temperament was drawn once (printed from state, never on screen). |
| First spawn, meeting, following | The puppy is visible three cells east of the player at control, shows its "?" emote, and the E cue shows on it. The meeting plays, then the puppy follows (beside the player when walking sideways). |
| Leaving early | Both hints in the real game, one per approach: `opening.front_door.meet_first` ("Waffles is still waiting for a proper hello..."), then the "both missing" hint, the leash hint ("Hold on. You'll want the leash...") or the food hint ("...the empty food bowl. Breakfast first, maybe.") as it applies. Holding S through the hint, its dismissal and 40 more frames: **0 new dialogues, scene stays `house`, no stuck lock** (`["opening_gate", "dialogue"]` while the hint is up, `[]` after). |
| Both orders | Collected last and collected first both end with `fed`, `leash`, `leash.attached` and `opening.goal_given` true. The dialogue order in the real game: leash last `…bowl, hint, leash, goal`; leash first `…leash, hint, bowl, goal`. **The goal plays exactly once** in each, and a repeat visit afterwards replays nothing. |
| Pause | Esc pauses (`paused = true`, lock `pause`). Emma `can_process()` false and her cell unchanged over 5 seconds; the 150 frames are **byte-identical** (same md5). Credits opens over the paused game and Esc returns to the pause menu; Resume restores control (`paused = false`, no lock) and the player and Emma move again (`Emma (14,16) -> (9,16)`). |
| Leaving with the leash | Outside, walking sideways, the puppy is beside the player and the leash line is drawn between them. |

**Defects found by this pass, and what was done**

1. **Typing in the name field failed after arrow-key navigation** (fixed). Going to the name row with the arrow keys left the `LineEdit` focused but not editing (`is_editing()` false), so typed letters vanished: the puppy
   name "Waffles" never arrived and the intro said "Biscuit". The key-up of the arrow reached the field. My tests missed it because they pushed key-downs only to the viewport. Fix: the name row consumes the arrow keys'
   key-ups, calls `edit()` after taking focus, and Down now wraps; `Env.press` sends a key-up too and `press_real` / `type_real` use `Input.parse_input_event`. The new regression test fails on the old code and passes on the fix.
2. **The dialogue box covered the player** (fixed): the gate hint, the intro and the goal line had no `source`, so art's top-anchor rule never fired and the bottom box hid the player standing at the bottom of the 2× house. They now pass the player as `source`; a test checks the hint box is at the top and returns to the bottom.
3. **`tests/opening/` was missing from the export check's suite groups** (fixed): after exports (PR #14) merged, `tests/core/test_export_presets.gd` failed for it (PR #15 as shipped would have failed `main`'s suite). Added to `GROUPS_LIST` in `docs/workflow/export-check.sh` (the rule is in `docs/lanes/integrator.md`).
4. **Test-fixture leak** (fixed): see "Leak report" in `docs/lanes/opening.md`.

**Found and NOT fixed here (another lane's code): the following puppy is hidden when the player walks down.** The trail puts the puppy on the cell the player just left, which is the cell directly above the player's feet when walking
down, and the 16×32 player sprite covers it (and the leash line with it). Measured: after leaving the house the player stood at (5,12) and the puppy at (5,11); the enlarged frame shows no puppy at all. It is the same cause as OQ-D22 (the first spawn) but in
follow placement, `scripts/puppy/trail_follow.gd` / `dog_controller.gd` (puppy) and the draw order of the actors (art, `Visual`), which this lane does not own, so it is relayed in `docs/lanes/opening.md`. It was known as a limitation ("hidden when directly behind or above the player", `docs/lanes/puppy.md`) and is not caused by this PR. When walking sideways the puppy and the leash line are visible.
