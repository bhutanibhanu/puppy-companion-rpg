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
