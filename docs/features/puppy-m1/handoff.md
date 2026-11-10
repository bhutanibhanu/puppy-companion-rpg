# Feature Handoff: puppy-m1

## Goal
Replace the foundation's placeholder follower with a reusable dog controller and a small
deterministic behavior FSM: Follow, Idle with per-temperament flavor, a timed React overlay,
and a Held (externally driven) mode. It is driven by `GameState.puppy` for the player's puppy and
by code for an NPC dog (Cooper).

## Files changed
```
 data/puppy/behavior.json                           |  30 ++
 data/puppy/temperaments.json                       |  12 +-
 docs/DECISIONS.md                                  |   5 +
 docs/OPEN_QUESTIONS.md                             |   7 +-
 docs/features/puppy-m1/design.md                   | 159 ++++++
 docs/features/puppy-m1/progress.md                 | 186 +++++++
 docs/features/puppy-m1/state.json                  |   7 +
 docs/lanes/puppy.md                                | 115 ++++
 docs/technical-design.md                           |  18 +-
 docs/visual-direction.md                           |   2 +-
 docs/workflow/lanes.md                             |  20 +-
 .../dog/{placeholder_puppy.tscn => dog.tscn}       |  17 +-
 scripts/core/main.gd                               |  14 +-
 scripts/puppy/behavior_data.gd                     | 219 ++++++++
 scripts/puppy/dog_controller.gd                    | 597 +++++++++++++++++++++
 scripts/puppy/placeholder_puppy.gd                 | 180 -------
 scripts/puppy/puppy_brain.gd                       | 389 ++++++++++++++
 scripts/puppy/trail_follow.gd                      |  38 +-
 tests/core/test_main_boot.gd                       |  47 +-
 tests/fixtures/puppy/behavior_bad_sections.json    |  10 +
 tests/fixtures/puppy/behavior_bad_values.json      |  30 ++
 tests/fixtures/puppy/behavior_not_json.json        |   3 +
 tests/fixtures/puppy/behavior_root_array.json      |   1 +
 tests/fixtures/puppy/cell_target.gd                |   9 +
 tests/fixtures/puppy/door_like_target.gd           |   5 +
 tests/puppy/test_behavior_data.gd                  | 240 +++++++++
 tests/puppy/test_dog_controller.gd                 | 574 ++++++++++++++++++++
 tests/puppy/test_dog_hooks.gd                      | 548 +++++++++++++++++++
 tests/puppy/test_dog_reactions.gd                  | 342 ++++++++++++
 tests/puppy/test_puppy_brain.gd                    | 535 ++++++++++++++++++
 tests/puppy/test_trail_follow.gd                   | 339 ++++++------
 31 files changed, 4300 insertions(+), 398 deletions(-)
```

## How to run
- Tests: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`
  (puppy only: append `-- tests/puppy`)
- Boot smoke: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300`
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .`. You start in the house with the
  curious puppy "Biscuit".
  - Walk: the puppy trails one cell behind.
  - Stop for about 2.5 s: it sniffs one tile away and back, with a `?` every second sniff.
  - Press E on the food bowl: it turns toward the bowl and shows `?`.
  - Go through the door: it arrives beside you with `?`.
  - F3 shows its cell.

## Expected behavior
- **Follow:** unchanged trail-follow (one cell behind, leash 3, swap with the player).
- **Bridge:** with `bridge_lost_trail` on (the dog only), a dog that sniffed off its spot walks
  back instead of teleporting.
- **Idle:** the dog goes idle 0.5 s after it and the player are still and settled. Then, every
  temperament interval:
  - curious sniffs one tile out and back (in bounds, not solid, not occupied, not a door, not
    the player's cell, within 2 of the player). If no cell qualifies it sniffs in place.
  - cautious turns to face the player.
  - playful hops on its Body; the root and the cell never move.
  - Every second idle action shows the temperament's emote.
- **React:** a timed emote overlay. The base state is kept, idle pauses, and following never
  pauses.
- **Held:** `hold()` stops following and clears the swap partner. No idle action, timer or
  reaction leaves HELD. `approach` / `retreat` take one step, held only. `release()` rebinds:
  a dog beyond the leash snaps, one within it rejoins on the leader's next step. A scene change
  while held releases the hold.
- **Notice:** pressing E on something within the leash makes the player's puppy turn toward it
  and react. NPC dogs and held dogs don't.
- **Arrival:** a reaction after each router scene change, for the attached puppy only.
- **NPC mode:** `configure(name, temperament, color)` never reads or writes `GameState`.
- **`describe()`:** placeholder text matching the visible state, with `{name}` filled in and no
  numbers.

## Test plan
- **Automated:** 280 tests, all green, plus a clean boot smoke.
  - New: `test_puppy_brain` (31, pure FSM), `test_behavior_data` (17, loader + error paths),
    `test_dog_controller` (13, follow wiring, idle flavors on a grid, bridge, emote),
    `test_dog_hooks` (10, hold/approach/retreat/release/react, NPC mode with a GameState
    snapshot, describe, scene change while held), `test_dog_reactions` (9, notice and arrival).
    TrailFollow got 5 new tests; its existing tests are unchanged. The boot walkthrough was
    updated.
- **Manual (owner):**
  - Do the idle flavors and emotes read well at 480×270?
  - Does the hop feel right?
  - Does the one-cell follow feel right (OQ-D9)?
  - Emote label legibility with the default font (OQ-D8).

## Known risks
- **Idle timing in the boot test:** the curious puppy sniffs after 2.5 s of stillness. The
  boot walkthrough takes about 1.3 s, and only its two post-pause checks accept a one-tile sniff.
  If it gets flaky, look at `tests/core/test_main_boot.gd` `_on_or_sniffing_from`.
- **Timing races:** the TrailFollow generation counter drops a leader step that started just
  before a dog's own sniff step. The bridge or the leash snap recovers. Look at
  `dog_controller.gd` `tick()` and `trail_follow.gd` `update()`.
- **`main.gd` is a core file**, changed here (path, const and types only), and the opening lane
  edits its `_ready()` next. The calls are unchanged.
- **IDs:** D-030, D-031 and A-009 to A-011 may collide with a parallel lane's rows. Whichever
  lane merges second renumbers.

## Open questions
- OQ-G15 (new, post-MVP): off-leash behavior (wander, chase, fright, run away, recall). Not built.
- OQ-G14: leash pickup. Following is unchanged for now (A-011).
- OQ-D9: follow feel kept per the owner; refine after playtesting.
- OQ-D10: the mechanism exists (`hold()`); the encounter lane decides when to use it.
- OQ-D8: emote font and legibility (art and dialogue lanes).
