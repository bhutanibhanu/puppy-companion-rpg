# Feature Handoff: world-m2

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-4 · beats 2 and 3 · pending: none

## Goal
Give the walk to the park its content: five animal discoveries (Interactables with a dialogue and a once-only flag), a park sign, a park-arrival moment that waits for a safe time, and a route that reads as a route, all on the graybox, without touching Emma, the encounter, the puppy or tile rendering.

## Files changed
`git diff --shortstat main...feat/world-m2` at the time of writing: 67 files changed (68 after this handoff commit). Of those, 15 are imported art files (`assets/discoveries/`, two JSON frame files hold about 9,800 lines) and about 3,600 lines are code, data and tests (`git diff --stat main...feat/world-m2 -- scripts tests data scenes`: 32 files).

Code and scene: `scripts/world/discovery.gd`, `park_arrival.gd`, `park_region.gd` (new, with `.uid`), `scenes/world/neighborhood.tscn`, `data/maps/neighborhood.json` (8 cells re-charred, 7 legend entries, no tile id added).
Data: `data/dialogue/walk.json` (new file in the dialogue lane's folder, a listed cross-lane change).
Assets: `assets/discoveries/*` (15 files byte-identical to the art package, 10 `.import`) and 15 rows in `CREDITS.md`.
Tests: ten new files in `tests/world/`, a fixture map, and edits to `tests/core/test_interactable.gd` (listed, integrator-owned) and `tests/world/test_world_interactables.gd`.
Docs: design, progress, handoff, DECISIONS D-070 to D-072 / A-030 / A-031, OPEN_QUESTIONS OQ-D17, DEV_STATUS, `docs/lanes/world.md` and `art.md`, `technical-design.md` §3.

## How to run
- Suite: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd` (run `--import` once in the worktree first)
- Boot smoke: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300`
- Play: `/Applications/Godot.app/Contents/MacOS/Godot --path .` then walk out of the house. Discoveries are the bright yellow blocks with an animal on them: (3,8), (11,8), (12,18), (7,19), (17,18). The park sign is at (9,8). The arrival fires when you step on the park gate (10,13)/(11,13).

## Expected behavior
- Facing a discovery and pressing E plays two animal-only panels, then sets `walk.discovered.<id>` once, after the dialogue ends. A repeat plays one line and sets nothing.
- The discovery nodes are in the group `discovery` with `interaction_id = neighborhood.discovery.<id>` (puppy-m2's seam). The world code never calls anything on the puppy, awards no stat and emits no signal.
- Stepping on the gate plays the two-panel arrival once (`walk.arrived_park`, set before the dialogue). If an input lock, an open dialogue or `EncounterDirector.is_active()` holds, it stays pending and plays when they clear, while the player is still inside the park. Leaving the park cancels it.
- Emma's route and the encounter staging are unchanged by the new solid cells.

## Test plan
Automated (suite 1393 passed, 0 failed; boot smoke exit 0, 0 ERROR lines): map markers and spacing; the park region flood fill; the real-map check (Emma's 5 legs, 18 staging cases with the real `Stage.find`, route length and detours); dialogue content and wording rules; `Discovery` once-only flag, no puppy call (source scan); sprites (pixel placement, frames, lifetime, rollback re-add, missing sheet); `ParkArrival` (pending, deferral by each of three blockers, cancel, once, fallback director); real-scene integration through a real `DialogueDirector`; asset hashes and credits rows.
A mutation check was run at review: making the encounter check always false fails 6 tests.
Manual (done once, movie mode): sprites readable but small at 1×, layering right, panels open and close, arrival fires once, Emma walks unblocked. Not done: a play check by the owner, the wording review.

## Known risks
- The puppy-m2 seam is not tested end to end (puppy-m2 is not merged). The contract is the group `discovery` and the id string.
- Art's request R1 (draw ground under `object:discovery_*` cells, keep id and solidity) is not on this branch. Today a flat yellow graybox block shows under each animal. Once art's real tiles merge the cell would draw art's round-table piece unless R1 is done.
- `Discovery` builds its sprites with a deferred call, one frame after entering the tree.
- Emma's own notice bubble (npc lane) can show over the arrival panel when the player arrives right beside her (OQ-D17).
- The scene's `ParkArrival` listens to the global `Events.player_moved` and reads the real `GameState` and `UI` autoloads; tests inject fresh instances.

## Open questions
- OQ-D17: should Emma's notice bubble defer the arrival? (owner / npc lane)
- Wording of `data/dialogue/walk.json` is a draft for owner review (A-031).
- Ids D-070 to D-072, A-030, A-031 were claimed high; whoever merges second renumbers.
