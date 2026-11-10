# Feature Handoff: dialogue-m1

## Goal
A handcrafted, data-driven, branching dialogue system (JSON in `data/dialogue/`, conditions on
GameState, effects on the puppy and flags, no LLM), plugged into the `UI.set_dialogue_handler`
seam, with the Day 1 home content.

## Files changed
```
 data/dialogue/house.json                           | 179 +++++++
 data/dialogue/neighborhood.json                    |  17 +
 data/dialogue/puppy.json                           | 104 ++++
 docs/DECISIONS.md                                  |   5 +
 docs/DEV_STATUS.md                                 |  35 +-
 docs/OPEN_QUESTIONS.md                             |   4 +-
 docs/features/dialogue-m1/design.md                | 211 ++++++++
 docs/features/dialogue-m1/progress.md              | 139 ++++++
 docs/features/dialogue-m1/state.json               |   7 +
 docs/lanes/dialogue.md                             | 108 ++++
 docs/technical-design.md                           |   8 +-
 docs/workflow/lanes.md                             |  11 +-
 scripts/core/main.gd                               |  33 +-
 scripts/dialogue/dialogue_db.gd                    | 470 ++++++++++++++++++
 scripts/dialogue/dialogue_director.gd              | 294 +++++++++++
 scripts/dialogue/dialogue_rules.gd                 | 390 +++++++++++++++
 scripts/dialogue/dialogue_runner.gd                | 305 ++++++++++++
 tests/core/test_main_boot.gd                       |  74 ++-
 tests/dialogue/test_content_house.gd               | 367 ++++++++++++++
 tests/dialogue/test_content_puppy.gd               | 280 +++++++++++
 tests/dialogue/test_dialogue_db.gd                 | 422 ++++++++++++++++
 tests/dialogue/test_dialogue_director.gd           | 411 ++++++++++++++++
 tests/dialogue/test_dialogue_rules.gd              | 388 +++++++++++++++
 tests/dialogue/test_dialogue_runner.gd             | 546 +++++++++++++++++++++
 tests/dialogue/test_scene_dialogue.gd              | 306 ++++++++++++
 tests/fixtures/dialogue/ (8 fixture files)
 33 files changed, 5173 insertions(+), 16 deletions(-)
```

## How to run
- Suite: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`
- Dialogue tests only: the same, plus `-- tests/dialogue`
- Boot smoke: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300`
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .`. The director is installed, but
  in play the bowl and sign still show their placeholder lines, because their `dialogue_id` is
  empty on `main` (owner decision, design §7 seam 2 option a). world-m1 sets it. Data
  dialogues are exercised by the tests.

## Expected behavior
- `DialogueDB.load_default()` loads `data/dialogue/*.json` with zero errors. An invalid
  dialogue is skipped whole and reported with its file and id.
- `UI.play_dialogue(id, ...)` for an id in the data runs the data dialogue through
  `say` / `choose` as one UI dialogue (one started/ended pair, one lock). An unknown id plays
  the placeholder lines.
- Bowl "Fill" sets `day1.fed_puppy` and gives bond +2 / energy +10 once. The leash sets
  `day1.has_leash`. Basket and bed are optional and reward once. The door hint picks a variant
  by what's missing. The first meeting reacts by temperament and sets `day1.met_puppy`.
- Main has a `DialogueDirector` child while it lives. The handler is cleared when Main is freed.

## Test plan
- Automated (307 tests, 108 of them new): rules (built-ins, validation, registry), DB
  (every validation error, sorted load, duplicates, deep copies), runner (branching,
  variants, conditional next, once, cancel, effects, tokens, repeats), director (one-dialogue
  presentation, re-entry, interruption by UI or director free, cancel, handler ownership),
  content (house and puppy: flags, effects, temperament reactions, no repeated rewards,
  panel length), real house and neighborhood scenes through the director, and the Main boot
  install.
- Manual: none possible in play for the data dialogues until world-m1 wires `dialogue_id`.
  Readability (OQ-D8) belongs to the art lane.

## Known risks
- `dialogue_director.gd` presentation timing relies on `ui.gd`'s documented ordering: a
  dismissed line's awaiters run before the UI checks for an empty queue. If `ui.gd` changes
  that, conversations could split into several dialogues. The director tests would catch it.
- When the director is freed mid-menu, it closes its own menu with
  `ui.handle_action(&"choice_1")` and ignores the pick. Known edge: a menu opened in that same
  frame stays open until the player closes it (nothing applies).
- The `main.gd` contract change: opening-flow must keep calling `_install_dialogue()` when it
  replaces `_ready()`.
- Handler ownership is tracked through UI meta `dialogue_director` (ui.gd has no handler getter).

## Open questions
- OQ-G9 (variant priority): authored order for now (A-010).
- OQ-G13 (hint wording): drafts in `house.json`. OQ-G14 (leash carried or attached): the
  wording avoids it.
- OQ-D8 (font): art lane.
- Wording and stat numbers are dev drafts (A-009, A-011).
