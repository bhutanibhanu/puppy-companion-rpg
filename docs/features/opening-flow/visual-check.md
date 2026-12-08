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
