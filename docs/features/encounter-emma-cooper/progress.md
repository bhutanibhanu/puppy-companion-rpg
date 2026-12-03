# Progress: encounter-emma-cooper

_Plan generated 2026-11-16 from design.md (at `add002b`) · 23 tasks · milestone mode. **Approved by the owner at checkpoint 2 with five adjustments, applied 2026-11-16 (T2, T10, T14, T16, T18, T20 and design §12).** Verified tasks commit without per-task approval; the PR is opened and not merged._

Plan alignment: mvp-plan @ d2f5aac · serves AC-5, AC-6, AC-7 · beats 3 · pending: PD-4 (not used)

Every task ends with: the suite green (`perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`), the boot smoke when scenes or boot code changed, and one commit. Each new script carries a header contract. "Real controllers" means the real `PlayerController`, `DogController` and `NpcActor` on the real neighborhood world with a fresh `SceneRouter` and `UI` injected (pattern: `tests/core/test_main_boot.gd`), never mocks.

## Task list
- [x] T1 — Record decisions, open questions and the lanes.md S1–S9 rows
- [x] T2 — Tuning and encounter data files, plus the `EncounterDB` loader and validator
- [x] T3 — Pure rules A: zones, reaction tier, pressure, Cooper's states
- [x] T4 — Pure rules B: outcomes, tags, consequences, menu availability, once-only block
- [x] T5 — Pure `Stage.find` (staging search)
- [x] T6 — Pure `EncounterSession` state machine
- [x] T7 — `npc_actor.gd`: take, step and release control of Emma (S3)
- [x] T8 — `npc_actor.gd`: the talk override (S4)
- [x] T9 — Temporary Cooper spawner (S5)
- [x] T10 — Emma's dialogue data and the `EncounterTalk` presenter
- [x] T11 — Controller core: wiring, locks, teardown, the no-swap guard
- [x] T12 — Controller: conversation → staging, Cooper's setup, blocked staging
- [x] T13 — Controller: observing and greeting, zones, tier reactions, checkpoints, Space menu
- [x] T14 — Controller: Give them more room (lasting), Ask Emma, overwhelm and recovery, contact
- [x] T15 — Completion: record, tags flag, stats, signal; once only and consistent
- [x] T16 — Observation cue table, Q builder and the graybox-truth checks
- [x] T17 — `EncounterDirector`: spawn, Emma lookup, E handling, Q and Space input
- [x] T18 — Main installs the director, boot test, Emma's notice bubble
- [x] T19 — Camera: frame the actors only when they don't fit
- [x] T20 — Branch integration tests, scene-change cleanup, rollback case
- [x] T21 — The test scene with debug keys and tuning reload
- [x] T22 — Movie-mode check of the encounter
- [x] T23 — Docs: DEV_STATUS, technical-design, lanes.md API rows, lane notes final
- [x] T24 — Visual-check fixes: Q before talking shows the dogs, Give them more room moves away from the puppy (added after T22)
- [x] T25 — QA fix round 1: contact must really happen, validate before spawning Cooper, budgeted router awaits in tests

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

**Dependencies at a glance:** T2 → T3 → T4 → T6. T5 needs T2. T6 needs T3, T4. T7 → T8. T9 needs T7. T10 needs T2. T11 needs T6, T7, T8, T9, T10. T12 needs T5, T11. T13 needs T12. T14 needs T13. T15 needs T4, T11. T16 needs T2, T3. T17 needs T11, T15, T16. T18 needs T17. T19 needs T17. T20 needs T14, T15, T17, T18. T21 needs T20. T22 needs T19, T21. T23 last.

**Stop conditions that apply** (CLAUDE.md): a task blocked or ambiguous; the suite red after 2 fix attempts; any change outside the plan (a `scripts/core/` or cross-lane seam not listed in design §7); a gameplay decision reserved for the design team (log an open question with a reversible assumption instead); the gitleaks hook; Codex failing; QA not SHIP after 2 fix rounds.

## Tasks

### T1 — Record decisions, open questions and the lanes.md S1–S9 rows
- **Goal:** Put the design's decisions and the settled interface in the sync docs before any code, so other lanes can read the final names.
- **Depends on:** none
- **Files (expected):** `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/workflow/lanes.md` (§11 only)
- **Acceptance:**
  - WHEN the docs are read, `DECISIONS.md` SHALL hold the next free ids for E1–E12 (design §8), each `planned (encounter-emma-cooper)`, and the assumption rows for the provisional numbers and the dialogue wording.
  - `OPEN_QUESTIONS.md` SHALL list the gameplay questions of design §12 (tier thresholds and consequence numbers, contact at tier 1, `leave_radius`, whether Step Back should move the player), each pointing at its assumption. OQ-D1 and OQ-D10 SHALL move to Resolved with a pointer.
  - `lanes.md` §11 SHALL show S1, S3, S4, S5, S8, S9 as settled with the names in `docs/lanes/encounter.md`. Nothing else in `lanes.md` changes in this task.
- **Tests:** none: docs only. The suite is run to confirm nothing else moved.
- **Status:** done (commit `feat(encounter-emma-cooper): T1`)

### T2 — Tuning and encounter data files, plus the `EncounterDB` loader and validator
- **Goal:** Load and validate the encounter's content and numbers, never crashing or half-applying (D-027).
- **Depends on:** T1
- **Files (expected):** `data/encounters/emma_cooper/tuning.json`, `data/encounters/emma_cooper/encounter.json`, `scripts/encounter/encounter_db.gd`, `tests/encounter/test_encounter_db.gd`
- **Acceptance:**
  - WHEN `EncounterDB.load_default()` runs on the shipped files, it SHALL load with `get_errors()` empty. `tuning.json` SHALL hold every number the design names (zones 5 / 3–4 / 1–2, `walk_max` 8, `observe_min` 5, `lead_reach` 2, `back_room` 2, `step_back_cells` 2, `leave_radius` 9, tier thresholds, overwhelm limits, the per-outcome stat deltas, timings) and be marked provisional.
  - WHEN a tuning value is missing, not a number, out of its sane range, or an outcome/tag/emote/cue id is unknown, the loader SHALL `push_error` naming the file and the record, keep the message in `get_errors()`, and skip only that part.
  - WHEN an observation line contains a digit, the loader SHALL reject that row (spec 02 §7: no numbers or ratings). The loader SHALL NOT reject any text for the words it contains (owner adjustment 2).
  - `encounter.json` SHALL carry the encounter id `emma_cooper`, the outcome list of S1 and the tag list of S9 exactly as in `docs/lanes/encounter.md`.
- **Tests:** a valid load; one test per broken piece (bad id, unknown tag/outcome/emote/cue, a digit in an observation line, non-numeric tuning, a missing file); a test that ordinary words like "tired", "ears" and "tail" load without error in dialogue and closing lines; a test that the shipped ids equal the published lists.
- **Status:** done (commit `feat(encounter-emma-cooper): T2`)

### T3 — Pure rules A: zones, reaction tier, pressure, Cooper's states
- **Goal:** The deterministic core of the distance and reaction logic, with no nodes.
- **Depends on:** T2
- **Files (expected):** `scripts/encounter/encounter_rules.gd`, `tests/encounter/test_rules_zones_tiers.gd`
- **Acceptance:**
  - WHEN given the Manhattan distance between the puppy and Cooper, `zone_of(d)` SHALL return observation for ≥5, approach for 3–4, close for 1–2, and "contact" for 0 or adjacent-overlap cases the tuning names. A diagonal neighbor SHALL be close.
  - WHEN given the puppy's stats, `tier_of(stats)` SHALL return `(stress ≥ 50) + (confidence ≤ 40) + (social_comfort ≤ 40) + (energy ≤ 30)` capped at 2, using the tuning thresholds.
  - WHEN given a tier, `overwhelm_limit(tier)` SHALL return 3, or 2 at tier 2, never below 1. Pressure changes SHALL clamp at 0.
  - WHEN given a temperament id, `tier0_emote(temperament)` SHALL return `excited` for playful and `curious` otherwise, and the temperament SHALL never change a threshold or an outcome (a grid check).
  - Cooper's transitions (`CALM → EXCITED → PULLING → SETTLED → GREETING`) SHALL be a pure function of (state, event).
- **Tests:** zones at every distance 0–9; tier over a stat grid; limit and clamp; temperament grid; every Cooper transition and every illegal one.
- **Status:** done (commit `feat(encounter-emma-cooper): T3`)

### T4 — Pure rules B: outcomes, tags, consequences, menu availability, once-only block
- **Goal:** Decide the outcome, derive the tags, look up the consequences and the menu, deterministically.
- **Depends on:** T3
- **Files (expected):** `scripts/encounter/encounter_rules.gd` (extend), `tests/encounter/test_rules_outcomes.gd`
- **Acceptance:**
  - WHEN given a history of what happened, `decide_outcome(history)` SHALL return the outcome of the design §6.3 table for each row: decline, watch-and-end, greeting-ended-calm, contact, intervention before the limit, pressure at the limit, and walked away.
  - `derive_tags(history)` SHALL return only vocabulary tags, in vocabulary order, no duplicates, following the definitions in `docs/lanes/encounter.md`.
  - `consequences(outcome, recovered)` SHALL return the deltas from `tuning.json`: `DECLINED` empty (no penalty), `OVERWHELMED` softened when `recovered`.
  - `menu(state)` SHALL return only the actions that apply: Give them more room only when there is room behind Emma, Ask Emma only while Cooper is `EXCITED` or `PULLING`, End always in GREETING and OBSERVING.
  - `complete(game_state, id, outcome, tags, deltas) -> bool` SHALL call `record_encounter` first and, only if it returned true, write the tags flag then apply the deltas. WHEN it returns false it SHALL change nothing.
- **Tests:** every branch's outcome and tag set (decline, watch, greet-calm, greet-contact, give-room intervention, ask-owner, end early, overwhelmed, overwhelmed + recovered, walked away); the menu per state; consequence lookup incl. `DECLINED`; `complete()` run twice leaves `to_dict()` identical after the second run (fresh `GameState` instance).
- **Status:** done (commit `feat(encounter-emma-cooper): T4`)

### T5 — Pure `Stage.find` (staging search)
- **Goal:** Find where Emma can walk to so the dogs start 5+ apart with room and a safe retreat, from the actual positions.
- **Depends on:** T2
- **Files (expected):** `scripts/encounter/stage.gd`, `tests/encounter/test_stage.gd`
- **Acceptance:**
  - WHEN given the grid and the actual cells of Emma, the player, the puppy and Cooper, `Stage.find(...)` SHALL return the nearest Emma cell (BFS ≤ `walk_max`, `neighbors4` order) that passes all five rules of design §4.1, with her path, Cooper's start cell, and the axis. WHEN none passes it SHALL return `{}`.
  - WHEN Emma is given mid-step, the function SHALL use her step target, and the caller SHALL be told to wait until she stands still.
  - Each rule SHALL be rejectable in isolation: distance to the puppy below the minimum, no free cell beside `E`, no monotone path, fewer than `back_room` cells behind `E`, no safe retreat for the player, a door within `leave_radius`.
  - The same inputs SHALL give the same output.
- **Tests:** on the real neighborhood map, every Emma route waypoint has a stage with the player standing next to her and the puppy behind the player; positions between waypoints along the real path loop; one test per rejected rule on small hand-built grids; a pinched sidewalk gives `{}`; determinism.
- **Status:** done (commit `feat(encounter-emma-cooper): T5`)

### T6 — Pure `EncounterSession` state machine
- **Goal:** The spec 02 §4 states plus SETUP and OBSERVING, as a pure machine that takes events and returns commands.
- **Depends on:** T3, T4
- **Files (expected):** `scripts/encounter/encounter_session.gd`, `tests/encounter/test_session.gd`
- **Acceptance:**
  - WHEN fed events (`talk_started`, `decision(decline|watch|greet)`, `staged`, `no_stage`, `zone(z)`, `action(a)`, `walked_away`, `ended`), the session SHALL move AVAILABLE → CONVERSATION → SETUP → OBSERVING/GREETING ⇄ CONTEXT_DECISION → RESOLUTION → COMPLETE as drawn in design §5.7 and return commands for the controller (push lock, walk Emma, show checkpoint, resolve with outcome and tags).
  - WHEN RESOLUTION has been entered, a second resolving event SHALL be ignored and return no command.
  - WHEN `no_stage` arrives it SHALL offer exactly watch-here and goodbye, never contact.
  - WHEN pressure reaches the limit it SHALL command Emma's room-giving and open the recovery menu, and WHEN any recovery action is answered it SHALL mark `recovered`.
  - Zone events SHALL fire once per entry and again after leaving and re-entering.
- **Tests:** a scripted event sequence for every branch of design §6.3 ending at the right outcome and tags; illegal events in every state are ignored; the second-resolution case; zone once-per-entry; the recovery path; `no_stage`.
- **Status:** done (commit `feat(encounter-emma-cooper): T6`)

### T7 — `npc_actor.gd`: take, step and release control of Emma (S3)
- **Goal:** Let the encounter pause Emma's route, face and step her, and resume it.
- **Depends on:** T1
- **Files (expected):** `scripts/npc/npc_actor.gd`, `tests/encounter/test_npc_control.gd`
- **Acceptance:**
  - WHEN `take_control()` is called on a placed NPC, it SHALL return true, the routine SHALL be fed `interacting = true` and every action it returns SHALL be discarded, so Emma neither steps nor faces on her own. WHEN not placed it SHALL return false. A second call SHALL do nothing.
  - WHEN controlled and idle, `control_step(dir)` SHALL start one grid step and return true. WHEN blocked it SHALL only turn (D-020) and return false. WHEN mid-step or not controlled it SHALL return false and do nothing. `control_face(dir)` SHALL turn in place under the same conditions.
  - WHEN `release_control()` is called, the routine SHALL resume through RETURNING and re-plan if she moved, and SHALL call `routine.start_cooldown()` when the routine has it. A second call SHALL do nothing.
  - No existing npc-m1 test SHALL change.
- **Tests:** all of the above on a real `NpcActor` with `auto_tick = false`; a route resumed after being stepped off a waypoint; the cooldown call is made only when the method exists; the freed-while-controlled case does not error. Existing `tests/npc/` pass untouched.
- **Status:** done (commit `feat(encounter-emma-cooper): T7`)

### T8 — `npc_actor.gd`: the talk override (S4)
- **Goal:** Let the encounter take E on Emma without touching `Interactable`, `UI` or the dialogue handler, and restore the normal talk afterwards.
- **Depends on:** T7
- **Files (expected):** `scripts/npc/npc_actor.gd`, `tests/encounter/test_npc_talk_override.gd`
- **Acceptance:**
  - WHEN `set_talk_override(c)` is set and the player presses E on the NPC, the actor SHALL call `c` (a coroutine) and SHALL NOT play her dialogue. WHILE it runs, a second E SHALL be ignored (the Interactable stays busy).
  - WHEN `clear_talk_override()` is called, or the actor leaves the tree, the Interactable's `ui` SHALL be what `configure()`/`ui` set before, and E SHALL play her normal dialogue again.
  - WHEN no override is set, the actor's Interactable wiring SHALL be identical to npc-m1's (a test compares `interactable.ui` to `actor.ui`).
- **Tests:** override runs, normal talk restored after clear, restored after the actor leaves and re-enters the tree, no override means the exact old wiring, double E ignored. Existing `tests/npc/` pass untouched.
- **Status:** done (commit `feat(encounter-emma-cooper): T8`)

### T9 — Temporary Cooper spawner (S5)
- **Goal:** Spawn Cooper as an NPC-mode dog, a bound follower of Emma, once per world, from one file marked TEMPORARY.
- **Depends on:** T7
- **Files (expected):** `scripts/encounter/temp_cooper_spawner.gd`, `tests/encounter/test_temp_cooper.gd`
- **Acceptance:**
  - WHEN `spawn(world, emma)` is called, it SHALL instance `dog.tscn` under the world's `Actors`, `configure("Cooper", "playful", color)` and `setup_follow(emma_mover, grid, free_cell_beside_emma)`, and return the dog. WHEN a Cooper already exists in that world it SHALL return the existing one and spawn none.
  - WHEN Emma walks, Cooper SHALL follow her trail on the grid. WHEN the world is freed, Cooper SHALL have vacated the grid first (D-020).
  - The file header SHALL say TEMPORARY, name npc-m3 (S6) as the owner of its removal, and say it never touches `GameState`.
- **Tests:** real `NpcActor` and `DogController`: spawn, no duplicate, follows a 6-step walk, vacates on free, never reads `GameState`; a spawn with no free cell reports an error and spawns nothing.
- **Status:** done (commit `feat(encounter-emma-cooper): T9`)

### T10 — Emma's dialogue data and the `EncounterTalk` presenter
- **Goal:** Author the conversation as data for the owner's review and play it through the real UI, returning the decisions as visited node ids.
- **Depends on:** T2
- **Files (expected):** `data/encounters/emma_cooper/dialogue.json`, `scripts/encounter/encounter_talk.gd`, `tests/encounter/test_encounter_talk.gd`
- **Acceptance:**
  - WHEN the dialogue is loaded with `DialogueDB.load_files`, it SHALL have no errors and contain: the intro (spec 02 §8 text), the two optional questions (each askable once), the three decisions (decline, watch, gradual greeting), Emma's replies, and the closing line for each of the five outcomes.
  - WHEN `EncounterTalk.play(...)` runs against a fresh UI, it SHALL show the lines with the speaker, offer the choices, and return the visited node ids. The decision SHALL be read from those ids, and nothing SHALL be written to `GameState` flags.
  - The decline reply and the closing line for `DECLINED` SHALL be warm and respect the choice, and no word filter SHALL apply to the text (owner adjustment 2). Authors keep the lines honest about the graybox by hand, and the owner reviews them.
  - Every line SHALL be marked a draft for the owner's review in the file's `_note` (01 §8).
- **Tests:** load and structure; each path through the conversation by scripted choices; Esc on a menu where cancel isn't allowed; no flag written; the "Give them more room" explanation line is present.
- **Status:** done (commit `feat(encounter-emma-cooper): T10`)

### T11 — Controller core: wiring, locks, teardown, the no-swap guard
- **Goal:** The node that binds one session to the live Emma, Cooper, player and puppy, with one idempotent teardown and the no-swap rule enforced.
- **Depends on:** T6, T7, T8, T9, T10
- **Files (expected):** `scripts/encounter/encounter_controller.gd`, `tests/encounter/test_controller_core.gd`
- **Acceptance:**
  - WHEN the controller starts a conversation (E on Emma), it SHALL set Emma's talk override, `take_control()`, face her toward the player, and run the talk. WHEN the encounter ends or is cancelled it SHALL clear the override and release her.
  - WHEN `teardown(reason)` is called for any reason (`completed`, `cancelled`, `scene_changed`, `world_freed`, `controller_freed`), it SHALL, once: pop the `"encounter"` lock only if held, clear the override, release Emma, release Cooper and the puppy if held, restore the swap partner, disconnect signals. A second call SHALL do nothing and SHALL NOT warn about an unheld lock.
  - WHILE the encounter is past CONVERSATION, the player mover's `swap_partner` SHALL be null after every `hold`, `release` and `setup_follow` the controller makes and at every frame (a `_process` with a very low `process_priority`). WHEN torn down it SHALL be restored to the puppy's mover if the puppy is bound to the player, else null.
- **Tests (real controllers):** override set and cleared; each teardown reason in turn leaves no `"encounter"` lock, the player moving, Emma back on her routine; teardown twice; the swap guard after a release and after the dog's scene-change handler; swap restored (a step into the idle puppy swaps again).
- **Status:** done (commit `feat(encounter-emma-cooper): T11`)

### T12 — Controller: conversation → staging, Cooper's setup, blocked staging
- **Goal:** The staging walk, with Cooper following until Emma arrives and then held on his start cell, and the kind fallback when there is no room.
- **Depends on:** T5, T11
- **Files (expected):** `scripts/encounter/encounter_controller.gd` (extend), `tests/encounter/test_controller_staging.gd`
- **Acceptance:**
  - WHEN the player chooses watch or greet, the controller SHALL wait for Emma to stand still, run `Stage.find` from the actual positions, push the `"encounter"` lock, hold the puppy, and walk Emma along the path with `control_step`, waiting on her mover's `step_finished` (at her `step_time`) for each step, with no teleport.
  - WHILE Emma walks, Cooper SHALL stay a bound follower. WHEN she arrives, the controller SHALL `hold()` him and walk him to the start cell with repeated `approach` calls (at most 4 steps, 3 s), then verify `manhattan(puppy, Cooper) ≥ observe_min`, then release the puppy and the lock.
  - WHEN a step is blocked, the controller SHALL retry twice 0.3 s apart, then run `Stage.find` once more from where she stands. WHEN that also fails, or the start check fails, it SHALL release Emma's walk, Cooper, the puppy and the lock, record nothing, and show only watch-here and goodbye.
  - WHEN `Stage.find` returns `{}` at the start, nothing SHALL move.
- **Tests (real controllers):** a successful staging (Emma at the stage cell, Cooper on his start cell, the dogs 5+ apart, lock popped, puppy released, step times respected); an actor placed on the path (retry, re-plan, then the fallback menu with everything released); a pinched sidewalk never starts the walk; Cooper blocked from his start cell; a mid-leg start.
- **Status:** done (commit `feat(encounter-emma-cooper): T12 + T15`)

### T13 — Controller: observing and greeting, zones, tier reactions, checkpoints, Space menu
- **Goal:** Free movement with distance zones, Cooper's surge inside his lead, the puppy's stat-driven reaction, and the checkpoints.
- **Depends on:** T12
- **Files (expected):** `scripts/encounter/encounter_controller.gd` (extend), `tests/encounter/test_controller_greeting.gd`
- **Acceptance:**
  - WHEN the puppy enters the approach zone, movement SHALL pause, Cooper SHALL go `EXCITED` (the `!` emote and steps toward the puppy to cells within `lead_reach` of Emma, chosen by the controller and executed with `approach`), the puppy SHALL react by tier (tier 0 `?` or `!` by temperament, tier 1 `...`, tier 2 `...` and a held `retreat` of one step), and the checkpoint menu SHALL open with only the actions that apply.
  - WHEN the puppy enters the close zone, movement SHALL pause at once for the second checkpoint. No collision or following SHALL ever bring the dogs into contact.
  - WHEN Space is pressed in OBSERVING or GREETING, the same menu SHALL open. In OBSERVING it SHALL offer keep watching, go say hi (only if staged) and end.
  - WHEN the player leaves beyond `leave_radius` from Emma, the encounter SHALL end politely with the `walked_away` fact. Cooper SHALL never stand outside his lead.
  - The tier SHALL be read once on entering the approach zone, and temperament SHALL change only the tier 0 emote.
- **Tests (real controllers):** each tier shows its emote and its move (checked on the real dogs' `get_emote_text()` and cells); the zone events fire once per entry and again on re-entry; Cooper's cells never exceed the lead over a long scripted approach; the menu for each Cooper state; Space in each state; `leave_radius`; no swap while walking into the puppy.
- **Status:** done (commit `feat(encounter-emma-cooper): T13`)

### T14 — Controller: Give them more room (lasting), Ask Emma, overwhelm and recovery, contact
- **Goal:** The actions that change the situation, each visible and lasting, and the safe retreat.
- **Depends on:** T13
- **Files (expected):** `scripts/encounter/encounter_controller.gd` (extend), `tests/encounter/test_controller_actions.gd`
- **Acceptance:**
  - WHEN the player picks Give them more room, Emma SHALL first say what is happening ("Let's give them a little more room…"), then take `step_back_cells` steps straight away from the puppy (fewer if the room runs out) with `control_step`, **interleaved with Cooper's steps** to the heel position beside her (`approach`): before each Emma step the controller SHALL check that Cooper stays within `lead_reach` of her new cell and, if not, step Cooper first. So Cooper's Manhattan distance to Emma SHALL never exceed `lead_reach` at any frame of the movement.
  - Both SHALL stay there afterward (Emma controlled, Cooper held), and the puppy–Cooper distance SHALL be greater by the cells moved, and SHALL stay greater after 3 s while the player waits, and while the player walks away and the puppy follows. Walking toward them again SHALL be able to close the gap and fire the zone events as usual. WHEN Emma has no room, the action SHALL not be offered.
  - WHEN the player picks Ask Emma to hold Cooper, Cooper SHALL go `SETTLED` (no emote, standing still) and pressure SHALL drop by 1.
  - WHEN pressure reaches the limit, Emma SHALL give room automatically, the puppy SHALL show `...` and back up, and the recovery menu SHALL open. WHEN the player answers it, `recovered` SHALL be set and the escalation SHALL end.
  - WHEN Continue is chosen at the close checkpoint with a tier-0 puppy (or tier 1, pressure 0, Cooper `SETTLED`), the brief contact SHALL play (Cooper within his lead, the puppy held and approaching the remaining step, both shown next to each other). At tier 2 it SHALL add pressure and SHALL NOT make contact until Cooper is settled.
  - WHILE the puppy is directly behind the player and the swap is off, the player SHALL be able to get 2+ cells farther from Cooper in a bounded number of moves, and Space → End SHALL work at every state.
- **Tests (real controllers):** Cooper's distance to Emma sampled every frame during Give them more room never exceeds the lead; lasting distance after it (immediately, after 3 s of waiting, and while the player walks away with the puppy following); re-approach closes the gap; action hidden at the room limit; Ask Emma; overwhelm → recovery → `recovered`; contact at tier 0, no contact at tier 2; safe retreat with the puppy behind; End from every state.
- **Status:** done (commit `feat(encounter-emma-cooper): T14`)

### T15 — Completion: record, tags flag, stats, signal; once only and consistent
- **Goal:** Resolve exactly once, in the order that keeps the record, tags and stats consistent, and emit only afterwards.
- **Depends on:** T4, T11
- **Files (expected):** `scripts/encounter/encounter_controller.gd` (extend), `scripts/encounter/encounter_director.gd` (the signal declaration only), `tests/encounter/test_completion.gd`
- **Acceptance:**
  - WHEN the session resolves, the controller SHALL, in one synchronous block, call `record_encounter`, and only if it returned true write `encounter.emma_cooper.tags`, apply the outcome's deltas, then emit `encounter_completed(id, outcome, tags)`. WHEN `record_encounter` returns false, nothing SHALL change and nothing SHALL be emitted.
  - WHEN completion has run, `GameState.is_encounter_completed("emma_cooper")` SHALL be true and the flag SHALL be present, and a fresh `GameState` loaded through `from_dict(to_dict())` SHALL read the same tags with no signal.
  - WHEN the encounter is cancelled, torn down by a scene change, or freed, nothing SHALL be recorded, no stat SHALL change and no signal SHALL be emitted.
  - WHEN Emma is talked to after completion, her normal dialogue SHALL play and no stat SHALL change.
- **Tests (real controllers):** the outcome, flag and stats after each outcome; the whole `to_dict()` identical after a second completion attempt; no signal on the second; no signal when cancelled; the saved-state round trip reads the tags; `DECLINED` changes no stat.
- **Status:** done (commit `feat(encounter-emma-cooper): T12 + T15`)

### T16 — Observation cue table, Q builder and the graybox-truth checks
- **Goal:** Q lines that describe only what is drawn and done, tied to the same state that picks the emote and the move.
- **Depends on:** T2, T3
- **Files (expected):** `data/encounters/emma_cooper/encounter.json` (cue table, unchanged: T2 already covers it), `scripts/encounter/encounter_observe.gd` (the builder, its own file so it did not clash with T4), `tests/encounter/test_observation.gd`
- **Acceptance:**
  - WHEN given the dogs' current shown emote, held action and the zone, `observe(...)` SHALL find the cue row and return the puppy line, Cooper's line and a distance phrase in words (far apart / a few steps apart / right next to each other), with no numbers.
  - EVERY row SHALL have a cue naming a drawn emote kind that exists in `behavior.json` and/or a move that exists in the hooks, a non-empty line and no digits. It SHALL NOT use `DogController.describe()`. There SHALL be no word filter (owner adjustment 2); the discipline is the cue table, these focused tests and the visual review (T22).
  - Q SHALL change no stat, push no lock and cost no Energy. Its only effect SHALL be recording `observed_first` when used before the decision.
- **Tests:** every row (the cue's emote exists, the line is non-empty, no digits); in the real dogs, the displayed emote and performed move equal each row's cue; a state with no matching row falls back to a neutral distance line; no stat changed by Q.
- **Status:** done (commit `feat(encounter-emma-cooper): T16`)

### T17 — `EncounterDirector`: spawn, Emma lookup, E handling, Q and Space input
- **Goal:** The Main child that owns the encounter for the current world and the Q and Space keys.
- **Depends on:** T11, T15, T16
- **Files (expected):** `scripts/encounter/encounter_director.gd`, `tests/encounter/test_director.gd`
- **Acceptance:**
  - WHEN its router swaps into the neighborhood, the director SHALL find Emma through `NpcDirector.get_npc("emma")` (retrying once on the next frame if she isn't there), spawn Cooper once, and build one controller. It SHALL ignore another router's swaps.
  - WHEN `emma_cooper` is already completed, it SHALL build no controller and set no override.
  - WHEN Q is pressed while an encounter is available and Emma and Cooper are within `observe_range`, or active, it SHALL emit `Events.observe_requested` and show the observation through `UI.toast`. WHEN Space is pressed in OBSERVING or GREETING it SHALL open the menu. Otherwise neither key SHALL do anything. `is_active()` SHALL report true while an encounter runs.
  - WHEN the director leaves the tree, it SHALL tear the controller down (`controller_freed`).
- **Tests (real controllers, fresh router/UI):** both install orders find Emma; no controller when completed; one Cooper; Q and Space only in the right states; a second router's swap ignored; freed director tears down.
- **Status:** done (commit `feat(encounter-emma-cooper): T17`)

### T18 — Main installs the director, boot test, Emma's notice bubble
- **Goal:** Make the encounter part of the real game, in the documented install order.
- **Depends on:** T17
- **Files (expected):** `scripts/core/main.gd`, `tests/core/test_main_boot.gd`, `data/npcs/emma.json`
- **Acceptance:**
  - WHEN Main's `_ready()` runs, it SHALL call `WindowFit.fit` first, then `_install_dialogue()`, `_install_npcs()`, `_install_encounters()`, then the first `go_to`. `get_encounter_director()` SHALL return null before `_ready()` and the director after. `_install_encounters()` SHALL be idempotent. The header and the lane notes SHALL name the order and say opening-flow must keep it.
  - WHEN Main is freed, the director SHALL be freed and the `UI` autoload SHALL be idle again.
  - `data/npcs/emma.json` `notice_bubble` SHALL be "Aww, is that your puppy? He's adorable!" and nothing else in that file SHALL change. Before this task and again before `/ship`, `git diff main...feat/npc-m2 -- data/npcs/emma.json scripts/npc/npc_actor.gd` SHALL be checked, and when npc-m2 has merged, integration SHALL keep **both** its `step_time_s` and this greeting text, and its one-line speed edit in `configure()` next to the S3/S4 additions.
  - Boot smoke SHALL exit 0 with zero `ERROR` lines, and every existing `test_main_boot.gd` check SHALL pass unchanged.
- **Tests:** the new `test_main_installs_the_encounter_director_while_it_lives` and the idempotence check; the boot smoke; the existing npc tests that read `emma.json` still pass.
- **Status:** done (commit `feat(encounter-emma-cooper): T18`)

### T19 — Camera: frame the actors only when they don't fit
- **Goal:** Keep all four actors visible without changing zoom, and add no shake.
- **Depends on:** T17
- **Files (expected):** `scripts/encounter/encounter_director.gd` (extend), `tests/encounter/test_encounter_camera.gd`
- **Acceptance:**
  - WHEN the four actors fit the view at zoom 1 (`CameraFraming.fits`), the director SHALL leave the camera on the player and call nothing on `CameraFocus`.
  - WHEN they don't fit, it SHALL call `CameraFocus.focus(points, 1)` and SHALL never change the zoom. It SHALL release on resolution, on a scene change and on teardown, and the helper SHALL live under the director, not the world.
- **Tests (real world):** fits → no focus; a stage near the map edge forces focus and the zoom stays 1; release on each teardown reason leaves the camera on the player at zoom 1.
- **Status:** done (commit `feat(encounter-emma-cooper): T19`)

### T20 — Branch integration tests, scene-change cleanup, rollback case
- **Goal:** Prove every spec branch from E on Emma to the outcome, with the real UI and controllers, and the clean-up paths.
- **Depends on:** T14, T15, T17, T18
- **Files (expected):** `tests/encounter/test_branches.gd`, `tests/encounter/test_cleanup.gd`
- **Acceptance:**
  - WHEN each branch is driven from E on Emma with scripted input (decline, watch, greeting with no unease, greeting with contact, give-room intervention, ask-owner, end early, overwhelmed, overwhelmed + recovered, no-stage fallback, walked away), the encounter SHALL end with the outcome and tags of design §6.3, and the puppy's stats SHALL change by exactly the table once.
  - WHEN a router swap happens mid-encounter, the controller SHALL tear down with nothing recorded and Emma, Cooper, the puppy, the locks, the swap and the camera restored.
  - WHEN a swap is **forced to fail and roll back** (not just recorded) mid-encounter, the result SHALL be **safe cancellation or safe restoration**: nothing recorded, no stat change, no signal; Emma back on the grid on her routine; **Cooper back on the grid as her bound follower**; the puppy placed and released; no `"encounter"` lock; the player able to move and to talk to Emma normally. Leaving Cooper off the grid SHALL fail the task, not be recorded as a finding. The repair SHALL stay inside encounter-owned paths: the controller cancels when Emma leaves the tree (`world_detached`), and a helper attached by `temp_cooper_spawner.gd` re-registers Cooper beside Emma when he re-enters the tree. IF a shared contract (the router or `DogController`) must change, the build SHALL stop and ask the owner.
  - Temperament SHALL never change an outcome across a three-temperament × stat grid.
- **Tests:** the branch matrix above; each teardown reason's restored controls; a forced rollback (find the technique in the existing router and npc rollback tests) asserting every item above; the temperament grid; one Cooper per world across a re-entry.
- **Status:** done (commit `feat(encounter-emma-cooper): T20`)

### T21 — The test scene with debug keys and tuning reload
- **Goal:** Let the owner reach any branch in seconds and adjust the numbers after playing (spec 02 §14 last line; owner decision 6).
- **Depends on:** T20
- **Files (expected):** `scenes/debug/encounter_test.tscn`, `scripts/encounter/encounter_test.gd`, `tests/encounter/test_encounter_test_scene.gd`
- **Acceptance:**
  - WHEN the scene runs, it SHALL load the real neighborhood with Emma and Cooper and the player beside her, and an on-screen key list.
  - Debug keys SHALL set the puppy's temperament (three presets), set its stats to a low-tier or high-tier preset, restart the encounter (reset `GameState`'s encounter record and flags in the scene only), and **reload `tuning.json` without restarting**.
  - It SHALL change nothing in the real game's boot, and SHALL boot headless with zero `ERROR` lines.
- **Tests:** the scene instantiates headless; the key handlers set the stats and temperament and reset the record; the tuning reload picks up a changed value and rejects a broken file without half-applying; the boot smoke still passes.
- **Status:** done (commit `feat(encounter-emma-cooper): T21`)

### T22 — Movie-mode check of the encounter
- **Goal:** See it in frames and record what the tests can't show.
- **Depends on:** T19, T21
- **Files (expected):** `docs/features/encounter-emma-cooper/visual-check.md` (the notes), scratch capture outside the repo
- **Acceptance:**
  - WHEN the calm branch, the staging walk, Give them more room and the overwhelmed branch are captured with `--write-movie` and scripted input, I SHALL read the frames and write down: the emotes shown, Emma's walk, Cooper's start cell, that a Q line matches what the frame shows, and that the camera adds no shake.
  - Anything that looks wrong SHALL be fixed within this task if it is in scope, or logged as a follow-up with the frame number. No Godot process SHALL be left running.
- **Tests:** none: this is a visual check. The suite is rerun after any fix.
- **Status:** done (commit `feat(encounter-emma-cooper): T22`)

### T23 — Docs: DEV_STATUS, technical-design, lanes.md API rows, lane notes final
- **Goal:** Make the sync docs and the lane notes match what was built, before `/ship`.
- **Depends on:** T1–T22
- **Files (expected):** `docs/DEV_STATUS.md`, `docs/technical-design.md` (the encounter row), `docs/workflow/lanes.md` (§10 rows), `docs/lanes/encounter.md`, `docs/DECISIONS.md`
- **Acceptance:**
  - `DEV_STATUS.md` SHALL show the milestone's row, what works, the test counts and the boot smoke result. `technical-design.md` §3 SHALL have the encounter module row. `lanes.md` §10 SHALL document the director, the actor additions, the flag and the signal.
  - `docs/lanes/encounter.md` SHALL list every contract change as built (exact API), the router-rollback repair, the follow-ups from the visual check, and the open gameplay questions. `DECISIONS.md` rows SHALL stay `planned` (the integrator flips them at merge).
  - `GAME_DESIGN.md` and `docs/mvp-plan.md` SHALL be untouched. The PR description SHALL repeat the plan alignment line.
- **Tests:** none: docs only. The suite and boot smoke are run once more.
- **Status:** done (commit `feat(encounter-emma-cooper): T23`)

## After T23 (not tasks, per CLAUDE.md "Pipeline in this project")

Verify + QA run automatically: the Sonnet verifier and Codex in parallel, once, then targeted verification of any fix (broader only if a fix touches `scripts/core/`, the §11 seam, saved data, or another lane's paths). Both SHIP with no blockers → `approved` and `/ship` opens the PR. The owner reviews and merges.

### T24 — Visual-check fixes (added after T22, owner milestone mode: in scope, no design decision)
- **Goal:** Fix the two player-facing problems the movie-mode check found (visual-check.md problems 2 and 4).
- **Depends on:** T22
- **Files (expected):** `scripts/encounter/encounter_controller.gd`, `scripts/encounter/encounter_observe.gd` (only if needed), `tests/encounter/*`, `docs/features/encounter-emma-cooper/visual-check.md`, `docs/DECISIONS.md` (A-022 text)
- **Acceptance:**
  - WHEN the player presses Q before talking, with Emma and Cooper near and idle, the toast SHALL include the puppy and Cooper lines, not only the distance phrase. A dog that is standing still and not mid-step SHALL be described as still. The cue-to-frame rule is unchanged: a line is shown only when the dog's displayed emote and move equal the row's cue.
  - WHEN the player picks Give them more room, Emma and Cooper SHALL move directly away from the puppy's current position (the dominant axis from the puppy to Emma at that moment), not along the axis stored at staging time, and SHALL stop early when the next cell is not free. The interleaving rule (Cooper within `lead_reach` at every frame) and the lasting-gap rule still hold.
  - The changed `timings.cooper_start_steps` (4 to 8, found in the frames) SHALL be recorded in A-022.
- **Tests:** a pre-talk Q test asserting both dog lines appear and match the displayed emotes; a Give-room test where the player has walked around to the opposite side of the stage axis and the gap still grows away from the puppy with the lead sampled every frame; existing tests unchanged and the full suite green.
- **Status:** done (commit `feat(encounter-emma-cooper): T24`)

### T25 — QA fix round 1 (Codex blockers 1-3; verifier non-blocking notes)
- **Goal:** Fix the three blockers of QA round 1 (`qa.md`) without a design change.
- **Depends on:** T24
- **Files (expected):** `scripts/encounter/encounter_session.gd`, `scripts/encounter/encounter_controller.gd`, `scripts/encounter/encounter_director.gd`, `data/encounters/emma_cooper/tuning.json` (notes only), `tests/encounter/*`
- **Acceptance:**
  - WHEN the puppy could not physically meet Cooper (no reachable cell adjacent to him inside his lead), choosing Continue at the close checkpoint SHALL NOT play the contact line, SHALL NOT mark `contact`, and SHALL NOT resolve as `POSITIVE_GREETING` or add the `greeted` tag; it behaves like the tier-2 case (movement resumes, Cooper stays), so the player can still End (`CALM_OBSERVATION`). The controller decides feasibility by a dry run of the same route planning `_contact` uses and passes it to the session in the action event (`contact_possible`). WHEN contact is possible and the tier allows it, the behavior is unchanged, and WHEN `_contact` runs the dogs SHALL end adjacent (Manhattan <= 1).
  - WHEN the encounter data is invalid (db not valid or tuning missing), `EncounterDirector.build_for_current_world()` SHALL spawn NO Cooper and build no controller, and report an error. WHEN controller `setup()` fails after Cooper was spawned by this build, the director SHALL free that Cooper so no dog is left on the grid without a controller.
  - Every `await ...router.go_to(...)` in tests/encounter (the fixture and the tests) SHALL have a per-await time budget through one fixture helper, so a stalled transition fails the test instead of hanging until the suite alarm.
  - `tuning.json` notes for `lock_budget_s` and `staging.retreat_steps` SHALL say they are validated but not used yet (no watchdog, one fixed retreat step).
- **Tests:** the existing fence test now asserts no contact, no `greeted`, still End -> `CALM_OBSERVATION`; a contact-possible case still reaches `POSITIVE_GREETING` with the dogs adjacent; a director test with an invalid db spawns no Cooper; a director test where setup fails frees the spawned Cooper; a fixture helper test (a go_to that exceeds its budget fails the test, not the suite); full suite and boot smoke green.
- **Status:** done (commit `feat(encounter-emma-cooper): T25`)

