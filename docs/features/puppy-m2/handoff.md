# Feature Handoff: puppy-m2

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-9 · beats 1, 2, 4 · pending: none for this lane (PD-4 answered by the owner, Option A, 2026-12-03; the planning chat still has to record it in a spec and update mvp-plan §0)

## Goal
Make the puppy's condition and relationships visible in how it behaves, only for what the first outing needs: Stress and Energy outside encounters, Confidence at discoveries, kneel to reassure, a recognition emote, the homecoming poses, and the PD-4 leash helper (`attach()` / `detach()` / `is_attached()`) with an outdoor leash line.

## Files changed
`git diff --stat origin/main...HEAD`: 65 files, 11507 insertions, 55 deletions. Only these paths: `scripts/puppy/` (new: `needs_data.gd`, `puppy_needs.gd`, `dog_path.gd`, `leash.gd`, `leash_line.gd`; extended: `dog_controller.gd`, `puppy_brain.gd`, `behavior_data.gd`), `data/puppy/` (new `needs.json`, extended `behavior.json`), `tests/puppy/` (16 new files, 2 edited), `tests/fixtures/puppy/` (3 new, 2 edited JSON), and docs (lane notes, DECISIONS D-063..D-068 and A-026..A-029, OPEN_QUESTIONS, DEV_STATUS, technical-design, the owner-approved additive `lanes.md` §10 rows, `docs/features/puppy-m2/`). **Not touched** (verified empty diff): `scripts/core/`, any `.tscn`, `project.godot`, `data/balance/`, `scripts/puppy/trail_follow.gd`, and every other lane's scripts and tests.

## How to run
- Suite in three bounded groups (a single process is at or over the 120 s alarm, owner-authorized grouping; a timeout is not a pass), each as `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- <filters>` with the filters `tests/puppy`, then `tests/encounter tests/npc`, then `tests/core tests/art tests/dialogue tests/world tests/integration`. Run the import step once first (`--import`). Last result: 487 + 814 + 449 = 1750 passed, 0 failed. Details: `verification.md`.
- Boot smoke: `... --headless --path . --quit-after 300` (exit 0, zero `ERROR` lines).
- Play: `Godot --path .`. To see the behaviors by hand: set stats through the F3 debug overlay or a probe (see `visual-check.md`).

## Expected behavior
- Stress at or above 50: the idle puppy stays close and shows `...`. Energy drains 0.15 per step outdoors only. Energy at or below 30: it lies down when idle (after about 2.5 s) with a `z`, and stands when you move.
- A discovery (a node in group `discovery`, E on it): Confidence at or above 40 and not stressed: the puppy investigates (curious at once, playful after 0.4 s with a hop, cautious after 1.5 s), once-only +2 Confidence after a completed sniff (`puppy.discovered.<id>`). Otherwise it only watches. Repeat reactions allowed, repeat rewards not.
- Kneel: E with the puppy within 2 cells and nothing in front, after `day1.met_puppy`: Stress down (more with Bond), no Bond gain, 20 s cooldown, a short non-numeric line if pressed during the cooldown (at most every 4 s).
- Recognition: `happy` for a comfortable person or dog within 3 cells, `curious` for met, nothing else. It never overrides discomfort, tiredness, a reaction, a discovery or an encounter.
- Homecoming (`play_homecoming()`, called by day-flow): Stress 50+ curls up beside the player, else Energy 30 or less sleeps on the free cell beside the bed, else sits (`curious` emote for a curious puppy, `happy` otherwise).
- Leash: attached and outdoors shows a thin line from the puppy to the player, also while the puppy is held. Following is unchanged.
- While the encounter is active (the puppy is NOT held for all of it) all of the above new behavior is suspended and no walking Energy is charged.

## Test plan
- Automated: 16 new test files plus edits (see DEV_STATUS and `docs/lanes/puppy.md`): pure rules, brain conditions, each controller behavior, hold ownership with every interruption, the encounter suspension against the real encounter with an unheld puppy, the real `Main`, and the discovery contract against world-m2's real nodes.
- Visual (movie mode, `visual-check.md`): six scenarios, no code bug.
- Manual (owner play check): the eight items in `visual-check.md`, plus the open art items below.

## Known risks
- `dog_controller.gd` grew by about 1200 lines. It is a shared seam (`lanes.md` §4), changes are additive and the pre-existing hook tests pass unchanged.
- The encounter is detected through `EncounterDirector.is_active()` (found through `Main`, with a fallback to the tree root's direct children). If the encounter lane changes that interface the suspension silently stops. Tests in `tests/puppy/test_dog_encounter_suspension.gd` cover it.
- Everything numeric is provisional (`data/puppy/needs.json`, A-026). The suite is at the alarm (OQ-D16).
- The graybox is weak at showing poses and emotes indoors (see `visual-check.md`); art-pass-1 covers it.

## Open questions
- Final bed anchor with art (OQ-D18), `happy`/`sleepy` glyph check (OQ-D19), discovery polish (OQ-D20), indoor emote readability (OQ-D21), hesitation toward an upsetting dog is not built (OQ-G21).

## Cross-lane calls (PD-4 = Option A, owner decision 2026-12-03) and handoffs
- **Planning chat:** record PD-4 in a new owner-decisions spec and update mvp-plan §0. `lanes.md` §11's last sentence still says "PD-4, pending" (integrator-owned, not edited here).
- **opening-flow:** call `Leash.attach()` after the leash is collected (its last task). Never write `leash.attached` yourself (`leash.gd` is the only writer, a test enforces it). `day1.has_leash` keeps meaning "collected". The kneel is silent until `day1.met_puppy`.
- **day-flow:** call `Leash.detach()` when the walk is confirmed finished. Call `DogController.play_homecoming()` at the homecoming (returns the pose id for the reflection, `""` if it could not run) and `release()` to end it.
- **world-m2:** nothing to do. Its real discoveries already match the contract (group `discovery`, `interaction_id`); the puppy owns the reaction and the once-only Confidence reward, world owns visit flags and dialogue; no extra react call, no new `Events` signal.
- **art:** `get_pose()`, `pose_changed`, `POSES`, `pose_cue_enabled`, `leash_line_enabled`, `get_rest_toward()`, the dog emote kinds `happy` and `sleepy` (`DOG_EMOTE_KINDS`; `EMOTE_KINDS` stays the original three for the encounter lane). Interfaces unchanged since they were published.

## Integration result: real world-m2 discovery to the puppy reaction (main at 080cbeb merged)
Tested in `tests/puppy/test_puppy_m2_boot.gd` against the REAL discovery nodes of the real neighborhood (`neighborhood.discovery.cat`), with the real E path (`player.try_interact()` to `Events.interaction_requested`). Only the UI facade is a one-frame stand-in, so world's dialogue cannot hang; the nodes, groups, flag writes and the E path are real. 12 of 12 clean runs (about 4 s per run for the file).
- **First discovery:** the puppy reacts through the single E path, steps out (or sniffs in place when already adjacent), sniffs, returns and is released. `puppy.discovered.neighborhood.discovery.cat` is set once and Confidence rises by exactly the gain (+2). World's own `walk.discovered.cat` is written by world after its dialogue, before the puppy has finished, and is a different key. Each lane only ever wrote its own flag (the only keys added to `GameState.flags` are those two).
- **Repeat:** a second E plays world's dialogue and the puppy investigates again, with no second reward (flags and Confidence unchanged).
- **Interrupted, three ways, each with no reward and no stuck hold:** (1) a foreign `hold()` mid step-out and again mid sniff: the hold is kept with owner `external`, nothing releases it over 10 s of ticks, no puppy flag, no Confidence change; after `release()` a fresh E completes and rewards once. (2) a scene change mid investigation (through the real router into the house): nothing is left held, the sequence is clean, the puppy is bound and following in the new world; back outside a fresh E rewards once. (3) the player placed beyond the leash during step-out and during sniff: released, clean, no reward; a later E rewards once. World's flag is unaffected by every interruption.
- **No extra world-side reaction and no new `Events` signal** were needed or used.
