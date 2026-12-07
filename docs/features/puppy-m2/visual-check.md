# puppy-m2 visual check (T17, movie-mode capture)

Plan alignment: mvp-plan, puppy-m2 design.md §4.2 to §4.7, §4.9 · serves AC-2, AC-9 · captured 2026-12-07 on `feat/puppy-m2` at 82f4edb.

## Summary

- All six scenarios were captured and reviewed on the real `Main`, with zero `ERROR` or `SCRIPT ERROR` lines in every run.
  The behavior matches the design in each one: the stress `...`, lying down and standing up, the three discovery styles with their
  timing differences (curious 0 s, playful 0.4 s, cautious 1.5 s), the kneel and its cooling line, the three homecoming poses, and the outdoor-only leash line.
- Readable: the emotes (`...`, `?`, `!`, `z`, `<3`) outdoors, the kneel and cooling toasts, the curious/playful/cautious difference, the leash line outdoors.
- Weak in the graybox (no bug, for art or the owner's eye): `sit` and `lie_down` look the same (same dark `PoseCue` bar); the 16x32 player box hides
  a puppy that is directly behind it (and its leash line); the dog's emote has no dark backing indoors, so the homecoming `z`/`?` is a faint white glyph on the beige floor;
  the playful hop is 3 px for about 4 frames.
- No code bug found. One cross-lane observation: the dark emote backing outdoors comes from `encounter_controller.gd` `_style_emotes` (line 1689), not the puppy lane.

## How it was captured

- Probe: an `extends SceneTree` script (kept in the session scratchpad, not committed) instantiates `res://scenes/main/main.tscn`, waits for
  `is_booted()`, then scripts the game with the real autoloads. One short run per scenario, `--write-movie ... --fixed-fps 30 --max-fps 30`.
  Movement uses `player.try_move`, interact uses `Input.parse_input_event(InputEventAction "interact")` pressed then released, stats and
  `temperament_id` are set on `GameState.puppy`, the neighborhood is reached with `SceneRouter.go_to("neighborhood", "from_house")`.
  The probe also printed a line each time the dog's emote text, cell, pose or held state changed, with the frame number, so frames could be picked exactly.
- Frames are 480x270 (the game viewport). To judge small glyphs I cropped and scaled regions 5x to 7x with `sips`; "frame N" below is the PNG file number.
  Frames are not committed. Windows opened briefly on screen (Movie Maker), then closed. No Godot process of this task is left running.
- Setup facts: outdoors the player stands at (5,6) facing down on the path and the puppy settles at (4,6), left of the player. In the house the
  puppy starts at (5,4), directly above the player at (5,5).
- Not pixel-perfect: the owner's window scales these frames; I did not capture the window itself.

## 1. Stress `...` idle emote (stress 80, player still outdoors)

- Did: set stress 80 and energy 100 at frame 48 (file ~48), stood still 7 s.
- Frames looked at: 150 (before), 190 (during), 230 (after). Events: `...` shown frames 176 to 211.
- Reads clearly: the dog stays on the cell beside the player the whole time (no sniff wander, no hop), faces the player (facing dot toward the player),
  and shows a dark rounded bubble with `...`. The three dots are small but distinct at 5x to 6x zoom. At 1x the dots are single pixels, so it reads as "three tiny dots".
- Timing: the emote appeared about 4 s after stress was set (it shows on every second idle action). A player who waits 3 s may not see it yet.
- Does not read / looks wrong: nothing wrong. The bubble overlaps the top of the player box and the house wall behind it.

## 2. Lying down (energy 10, player still, then a step)

- Did: energy 10, stress 0, stood still 6 s, then stepped the player right.
- Frames looked at: 170 (lying, `z`), 210 (lying, no emote), 245 (after the step). Events: one sniff step out and back (frames 116 to 140, "an unfinished sniff finishes first"),
  then `lie_down` with `z` at 159 to 194, stood at 229 when the player moved, dog moved on at 233.
- Reads clearly: the `PoseCue` flat dark-brown bar covers the lower half of the dog, the `z` bubble is clear, and the dog visibly changes on the player's first step (bar gone, dog follows).
- Does not read: "lying down" is a darker lower half with the facing dot staying in the upper half. It reads as "something changed" more than "lying down". The bar is the same for
  every non-stand pose (see 5).
- Timing: lay down about 2.6 s after the sniff ended, as designed (`lie_down_after_s` 2.5).

## 3. Discovery at each temperament

- Did: neighborhood, confidence 60, stress 0, player at (5,6) facing down. A fixture `Interactable` (`interaction_id "probe.spot"`, cell (5,7), group `discovery`) added to the world.
  The fixture has no graphic, so the target cell is just the path tile below the player. Pressed E at frame 59.
  After each run: flag `puppy.discovered.probe.spot` true and confidence 60 to 62 (once).
- Frames looked at: curious 58, 60, 74, 92; playful 61, 63, 65, 67, 69, 80; cautious 70, 100, 118; stressed (curious, stress 70) 70.
- Per temperament (frame numbers from E at 59):

| Temperament | What the frames and events show | Hold length |
|---|---|---|
| curious | `?` at once, steps to (4,7) on frame 60, sniffs, back on (4,6) at 88, released 92 | 33 frames, 1.1 s |
| playful | `!` at once, a 3 px hop over frames 61 to 64 (dog top shifts 3 px, then 1 px, then rest), steps at 71 (0.4 s), back 99, released 103 | 44 frames, 1.5 s |
| cautious | `...` frames 59 to 94 while the dog stays at your feet, nothing for about 0.3 s, steps at 104 (1.5 s), `?` appears at 108 and stays through the sniff, back 132, released 136 | 77 frames, 2.6 s |
| curious, stress 70 | `?` frames 59 to 94, dog does not move, no flag, confidence stays 60 (watching only) | n/a |

- Reads clearly: the temperaments are distinct by timing (immediate / short pause / long pause) and by emote (`?` / `!` plus hop / `...` then `?`). The cautious puppy visibly hesitates, then goes.
  A stressed puppy visibly does not go.
- Does not read or looks off:
  - The playful hop is 3 px for about 4 frames; at 1x it is a small flick, easy to miss. Worth a look at the owner's 3x window.
  - Facing: at (4,6) the dog faces the player, then steps down to (4,7) facing down while the target is to its right, so it faces the ground, not the target. After the retreat step it faces up, away from the player.
  - The cautious `?` only appears at the spot, not "as it goes" (design 4.4 says "`?` as it goes"): there is a blank gap of about 0.3 s, and the `...` is gone before the step starts.
  - There is no visible target, so the step out looks like a sniff of grass beside the player. Real discoveries (world-m2) will have a prop or tile to read against.
  - The player box covers the player's own cell and the cell above it, so the dog at (4,6) is fully visible only because it is beside, not behind.

## 4. Kneel (stress 70, `day1.met_puppy` true, player facing an empty path cell)

- Did: curious puppy, stress 70, pressed E three times: at once, ~2 s later, ~2 s after that.
- Frames looked at: 90 (first E), 140 (second E). Events: first E at frame 79 shows the `<3` emote 79 to 114 and the toast "Biscuit sniffs your hand, then leans in." (toast top-center banner);
  second E at 129 shows "Biscuit is calm and content for now." with no emote and no stat change; third E at ~177 did nothing visible (rate limited), the toast expired at 189.
- Reads clearly: the toast banner is legible and sits well clear of the action. `<3` is readable as "less-than three" and reads as a heart-ish mark at zoom; at 1x it is a tight two-glyph mark.
- Does not read: the dog already faced the player, so there is no visible "turns to you". The kneel itself (player pose) is text-only by design (spec 05 §5).
- The second toast replaced the first immediately. Nothing wrong.

## 5. Homecoming poses (house; `play_homecoming()`)

- Did: two runs per row. (a) Straight at boot: dog at (5,4) directly above the player (5,5). (b) After walking the player right three cells and waiting 1.3 s, so the dog follows
  to (7,5) beside the player at (8,5). Stress/energy set then `play_homecoming()` called.
- Frames looked at (b): stress 70 frames 75 (before), 120 (after); calm 100; energy 10 frame 140. (a): the sit/lie frames around 45 to 60.

| Row | Return | What was seen |
|---|---|---|
| stress 70 | `lie_down` | Dog curls up on its cell beside the player (7,5), dark lower half, no emote. Clear enough. |
| energy 10 | `lie_down`, `get_rest_toward()` (0,1) | Walked (7,5) down to (7,7) and left to (1,7), 8 steps (one per 5 frames, about 1.4 s), lay at (1,7) with `z` at frames 129 to 164. The bed tile (1,8) (bright orange) is directly below, and the dog's facing dot points down to it. It reads as "lying right beside the bed" (not on it), which matches the design (the bed is solid). |
| calm | `sit` | Dog stays beside the player, `?` at 89 to 123 (curious). Same dark bar as lie_down. |

- Reads clearly: the bed case, the walk to it, and the `z`. The dog clearly goes to the bed corner rather than staying with the player.
- Does not read or looks off:
  - `sit` and `lie_down` look identical (same `PoseCue` bar): only the text (`describe()`) tells them apart. For art to replace.
  - (a): with the dog directly above the player, the 16x32 player box covers it completely. The homecoming `?` bubble floats above the player and the dog cannot be seen. The player's position at the moment day-flow calls `play_homecoming()` decides this; the plan may want the player to stand somewhere the dog is visible.
  - Indoors the dog's emote has no dark backing (see "Findings" below), so `z` is a faint white glyph on the beige floor. It is still legible at 7x zoom, but at 1x it is easy to miss.
  - A stale arrival `?` (1.2 s) can still be on screen for ~3 frames when `play_homecoming()` is called within 1.2 s of a reaction (seen in run (a)). It is cleared by the hold. Cosmetic only.

## 6. Leash line

- Did: `day1.has_leash` true, `Leash.attach()` returned true. Indoors: attached, player stepped three cells, dog beside. Outdoors: stood, then walked down the path, along the front yard, onto the sidewalk and the road.
- Frames looked at: indoors beside 60 (run `s6i`), indoors dog-behind 30; outdoors standing 85, walking 140, 205.
- Reads clearly: outdoors a 1 px dark line runs from the middle of the dog (under the facing dot) into the player box, drawn over both. It is visible on the orange dog, the blue player, and the grass at 5x zoom, and
  it follows both as they move (checked while the dog trailed one cell behind). Indoors nothing is drawn, even with the leash attached (`is_leash_line_visible()` false, node hidden), with the dog visible beside the player.
- Does not read:
  - The line is always short (the dog follows one cell behind), so it is mostly hidden by the two boxes. It reads as "a dark stroke between the two boxes", not as a leash with slack. At 3x it is 3 px thick.
  - When the dog is directly behind the player on the grid (walking down), both the dog and the line are hidden behind the player box (frame 205: line visible per the code, nothing visible on screen).
  - The line starts at the dog's centre, where the dark facing dot also is, so the two merge.

## Findings

- **No bug in puppy-m2 code.** Every behavior matched the design and every flag, stat and pose matched what the events log showed.
- **Cross-lane (not puppy-m2, for the owner to know):** the emote's dark rounded backing outdoors is not part of `dog.tscn`; `scripts/encounter/encounter_controller.gd:1689`
  (`_style_emotes`, setting a `StyleBoxFlat` on both dogs' `Emote` labels) applies it when the encounter controller is built outdoors, and removes it at teardown. Indoors (the homecoming) the emote is the bare white glyph from `dog.tscn`,
  which the encounter's own comment says was unreadable over light cells ("owner playtest 1"). The homecoming `z`, `?` and `<3` are therefore the weakest emotes in the game. Art or world could back the dog's emote in every scene (not done here: not this lane's file).
- **Cosmetic, for art:** one `PoseCue` bar for both `sit` and `lie_down`; 3 px playful hop; dog does not face the discovery.

## Owner play check

1. Stand still outdoors with a stressed puppy for about 5 s: do you notice the `...`? Is a 4 s wait to the first one too long?
2. Run the walk until the puppy is tired (a long outing) and stop: does it lie down, and stand again on your first step? Is the dark bar enough of a "lying down" cue?
3. At a real discovery, try all three temperaments if you can (the temperament is random, so retry new games): are curious, playful and cautious easy to tell apart? Is the playful hop big enough?
4. Does the puppy facing the ground (not the target) during the sniff look wrong with real world-m2 props?
5. Kneel: is the toast text OK, is `<3` readable on your screen, and is the "calm and content for now" line enough when you press E again?
6. Homecoming: at the end of a walk, are you somewhere you can see the puppy (not directly in front of it)? Does `z` read on the beige floor? Is "lying beside the bed" acceptable until the art anchor?
7. Leash: pick up the leash and attach it, walk outdoors. Is the 3 px line readable on grass, path and road? Is it too short to feel like a leash?
8. Walk directly away from the puppy (so it follows straight behind you): you cannot see the puppy or the line at all in the graybox. Acceptable for now?
