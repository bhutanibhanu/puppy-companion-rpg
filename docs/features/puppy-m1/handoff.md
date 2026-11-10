# Feature Handoff: puppy-m1

## Goal
Replace the foundation's placeholder follower with a reusable dog controller and a small
deterministic behavior FSM: Follow, Idle with per-temperament flavor, a timed React overlay,
and a Held (externally driven) mode. It is driven by `GameState.puppy` for the player's puppy and
by code for an NPC dog (Cooper).

## Integration with main (2026-11-10, after dialogue-m1 merged as PR #2)
- `main` was merged into `feat/puppy-m1` (`3a790dd`), keeping the per-task history. Conflicts were
  only in `tests/core/test_main_boot.gd` (header comment) and three sync docs. `scripts/core/main.gd`
  auto-merged: it has both the DogController (`PUPPY_SCENE_PATH` = `dog.tscn`) and the dialogue
  lane's `_install_dialogue()` / `get_dialogue_director()` (D-031), in `_ready()` order puppy,
  overlay, director, first `go_to`.
- **IDs renumbered** (`183b11c`, before the merge) because dialogue-m1 took them on `main`:
  D-030 → **D-032** (TrailFollow walk-back), D-031 → **D-033** (dog FSM), A-009 → **A-012**,
  A-010 → **A-013**, A-011 → **A-014**. Every reference on the branch was updated. OQ-G15
  (off-leash, post-MVP) is unchanged. A-014 now uses main's A-008 clarification
  (`day1.has_leash` = collected only).
- Combined suite: **411 passed, 0 failed** after the merge (307 on `main` + 104 from puppy-m1), and
  **412** with the QA round 4 integration test `tests/puppy/test_dog_with_dialogue.gd` (real house,
  player, DogController and DialogueDirector with the real dialogue data; mutation-checked: it fails
  when the dog's notice handler is disabled). Boot smoke exit 0, zero ERROR lines. Before that test,
  a live probe (real Main and autoloads, not committed) walked to the bowl, set
  its `dialogue_id`, and pressed E: the puppy turned and showed `?` while the DialogueDirector
  played `house.food_bowl`. "Fill the bowl" set `day1.fed_puppy`, the locks were released, the dog
  kept following, and the handler cleared when Main was freed.
- Review this round with `git diff origin/main..HEAD` (the puppy-m1 changes on top of today's
  `main`). The file list below predates the merge.

## Files changed
`git diff --stat 5c924e1..HEAD` at `77e09ac` (after QA round 3, before this final handoff
refresh, which changes only `handoff.md`, `state.json` and `progress.md`):
```
 data/puppy/behavior.json                           |  30 +
 data/puppy/temperaments.json                       |  12 +-
 docs/DECISIONS.md                                  |   7 +-
 docs/DEV_STATUS.md                                 |  34 +-
 docs/OPEN_QUESTIONS.md                             |   7 +-
 docs/features/puppy-m1/design.md                   | 159 +++++
 docs/features/puppy-m1/handoff.md                  | 130 ++++
 docs/features/puppy-m1/progress.md                 | 250 ++++++++
 docs/features/puppy-m1/qa.md                       | 240 +++++++
 docs/features/puppy-m1/state.json                  |   7 +
 docs/lanes/puppy.md                                | 141 ++++
 docs/technical-design.md                           |  18 +-
 docs/visual-direction.md                           |   2 +-
 docs/workflow/lanes.md                             |  22 +-
 .../dog/{placeholder_puppy.tscn => dog.tscn}       |  17 +-
 scripts/core/main.gd                               |  14 +-
 scripts/puppy/behavior_data.gd                     | 219 +++++++
 scripts/puppy/dog_controller.gd                    | 708 +++++++++++++++++++++
 scripts/puppy/placeholder_puppy.gd                 | 180 ------
 scripts/puppy/puppy_brain.gd                       | 442 +++++++++++++
 scripts/puppy/trail_follow.gd                      |  91 ++-
 tests/core/test_main_boot.gd                       |  47 +-
 tests/fixtures/puppy/behavior_bad_sections.json    |  10 +
 tests/fixtures/puppy/behavior_bad_values.json      |  30 +
 tests/fixtures/puppy/behavior_not_json.json        |   3 +
 tests/fixtures/puppy/behavior_root_array.json      |   1 +
 tests/fixtures/puppy/cell_target.gd                |   9 +
 tests/fixtures/puppy/door_like_target.gd           |   5 +
 tests/puppy/test_behavior_data.gd                  | 240 +++++++
 tests/puppy/test_dog_controller.gd                 | 689 ++++++++++++++++++++
 tests/puppy/test_dog_hooks.gd                      | 630 ++++++++++++++++++
 tests/puppy/test_dog_reactions.gd                  | 342 ++++++++++
 tests/puppy/test_dog_release_path.gd               | 191 ++++++
 tests/puppy/test_puppy_brain.gd                    | 622 ++++++++++++++++++
 tests/puppy/test_trail_follow.gd                   | 590 ++++++++++++-----
 35 files changed, 5730 insertions(+), 409 deletions(-)
```

## How to run
- Tests: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`
  (puppy only: append `-- tests/puppy`)
- Boot smoke: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300`
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .`. You start in the house with the
  curious puppy "Biscuit".
  - Walk: the puppy trails one cell behind.
  - Stop for about 3 s: it sniffs one tile away and back, with a `?` every second sniff.
  - Press E on the food bowl: it turns toward the bowl and shows `?`.
  - Go through the door: it arrives beside you with `?`.
  - To see the other flavors, set `Main.TEMPERAMENT_ID` to `cautious` or `playful`.
  - F3 shows its cell.

## Expected behavior
- **Follow:** unchanged trail-follow (one cell behind, leash 3, swap with the player).
- **Walk-back (`bridge_lost_trail`, the dog only):** a dog off its trail but within the leash
  walks a short BFS path back (`bridge_path`) and never teleports. It snaps only beyond the leash
  or when no path exists.
- **Idle:** the dog goes idle 0.5 s after it and the player are still and settled. Then, every
  temperament interval:
  - curious sniffs one tile out and back (in bounds, not solid, not occupied, not a door, not
    the player's cell, within 2 of the player). If no cell qualifies it sniffs in place.
  - cautious turns to face the player.
  - playful hops; its Body and facing indicator rise together and return exactly. `hold()`,
    a reaction, or the leader moving stop a hop at once (QA round 2).
  - Every second idle action shows the temperament's emote.
- **React:** a timed emote overlay. The base state is kept, idle pauses, and following never
  pauses.
- **Held:** `hold()` stops following and clears the swap partner. No idle action, timer,
  reaction or scene change leaves HELD.
  - A scene change while held places the dog beside the player in the new world, still held.
  - `approach` / `retreat` take one step, held only.
  - `release()` rebinds: a dog within the leash walks back, one beyond it snaps.
  - A repeated `hold()` is a no-op.
  - An explicit `setup_follow()` rebind by code ends the hold.
- **Notice:** pressing E on something within the leash makes the player's puppy turn toward it
  and react. NPC dogs and held dogs don't.
- **Arrival:** a reaction after each router scene change, for the attached, unheld puppy only.
- **NPC mode:** `configure(name, temperament, color)` never reads or writes `GameState`.
- **`describe()`:** placeholder text matching what is visible now. An idle activity is described
  only while it is in progress: a sniff until the dog is back, an in-place sniff for `sniff_s`, a
  hop until its tween ends. Then the text is generic idle. Cautious "stays close" is a posture
  and lasts the whole idle stretch.

## Test plan
- **Automated:** 412 tests after the integration (303 before it), all green, plus a clean boot
  smoke (exit 0, zero `ERROR` lines).
  - Puppy files: `test_puppy_brain` (35), `test_behavior_data` (17), `test_dog_controller`
    (16), `test_dog_hooks` (11), `test_dog_reactions` (9), `test_dog_release_path` (5, the QA
    round 1 release scenarios), `test_trail_follow` (36: 26 original, unchanged, plus bridge and
    path tests).
  - `tests/core/test_main_boot.gd` (9 after the merge: 8 updated for the switch, plus main's
    dialogue-director test unchanged).
- **Visual:** a movie-mode capture on 2026-11-09 showed the arrival `?`, and the curious sniff
  one tile aside with `?`.
- **Manual (owner):**
  - Do the idle flavors and emotes read well at 480×270?
  - Does the hop feel right?
  - Does the one-cell follow feel right (OQ-D9)?
  - Emote label legibility with the default font (OQ-D8). The placeholder 16×32 player still
    hides the puppy on the tile above (known, left for the art pass).

## Known risks
- **Idle timing in the boot test:** the curious puppy sniffs after about 2.5 s of stillness.
  The boot walkthrough takes about 1.3 s, and only its two post-pause checks accept a one-tile
  sniff. If it gets flaky, look at `tests/core/test_main_boot.gd` `_on_or_sniffing_from`.
- **Detours:** when the leader walks toward a dog that is walking back, the trail can cut back
  past the dog, so it takes a short detour. Every step is adjacent and it ends behind the leader.
- **Timing races:** the dog's own sniff steps clear TrailFollow's trail, the same way a swap
  does. That is safe because sniffs run only with an empty trail and a still leader. A future
  ROAM state must keep that in mind (see `dog_controller.gd` `tick()`).
- **`main.gd` is a core file**, changed here (path, const and types only), and the opening lane
  edits its `_ready()` next. The calls are unchanged.
- **IDs:** already renumbered after dialogue-m1 (see the integration section). If another lane
  merges first with D-032+ or A-012+, renumber again.

## Open questions
- OQ-G15 (new, post-MVP): off-leash behavior (wander, chase, fright, run away, recall). Not built.
- OQ-G14: leash pickup. Following is unchanged for now (A-014).
- OQ-D9: follow feel kept per the owner; refine after playtesting.
- OQ-D10: the mechanism exists (`hold()`); the encounter lane decides when to use it.
- OQ-D8: emote font and legibility (art and dialogue lanes).
