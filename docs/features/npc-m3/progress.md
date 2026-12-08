# Progress: npc-m3

_Plan generated 2026-12-07 from design.md (approved with amendments, §9a) · 11 tasks · milestone mode (the owner waived the
plan-approval checkpoint: build runs uninterrupted to the PR, which is opened and not merged)_

Run before each commit: the affected test groups (CLAUDE.md Commands), and the boot smoke when scenes, boot or Main-adjacent
code change. One commit per task, one progress line per task. Merge `origin/main` at each phase boundary.

## Task list
- [x] T1 — NpcDB keys `companion` and `repeat_notice_bubble`, and Emma's data
- [x] T2 — `NpcMemory.record_interaction` `resolves` extension
- [x] T3 — `npc_companion.gd`, `NpcActor` exposure, `NpcDirector` spawns Cooper (6c018fa, with T4 and T5 in one commit)
- [x] T4 — `companion_keeper.gd` (the rollback repair, moved)
- [x] T5 — Encounter side: use Emma's companion, delete the spawner and keeper, migrate tests
- [x] T6 — S7 mapping and `sync` (`npc_encounter_memory.gd`)
- [ ] T7 — `NpcMemoryWiring`: dialogue DB, `met`, encounter signal, "Hi again!" bubble
- [ ] T8 — Emma's dialogue file and content tests
- [ ] T9 — AC-8 integration: keyboard-driven repeat meetings with Emma's routine running
- [ ] T10 — Movie-mode capture and `visual-check.md`
- [ ] T11 — Docs: lanes.md, technical-design, lane notes, DECISIONS, OPEN_QUESTIONS, DEV_STATUS

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Tasks

### T1 — NpcDB keys `companion` and `repeat_notice_bubble`, and Emma's data
- **Goal:** Emma's data describes her dog and her post-encounter bubble, validated like the rest of the NPC data.
- **Depends on:** none
- **Files (expected):** `scripts/npc/npc_db.gd`, `data/npcs/emma.json`, `tests/npc/test_npc_db.gd`, new `tests/npc/test_npc_db_companion.gd`
- **Acceptance:**
  - WHEN a def has `companion` `{name, temperament, color}` with a non-empty name, a snake_case temperament and `#rrggbb`, the system SHALL return it in the normalized def (color lower-cased); a def without it has no `companion`.
  - WHEN any companion field is missing, mistyped or has an unknown key, the system SHALL report it in `get_errors()` naming the file and field and skip the NPC whole.
  - WHEN `repeat_notice_bubble` is a String it SHALL be kept (default ""); a non-String is an error.
  - `emma.json` has `companion` Cooper / playful / `#c8a064` and `repeat_notice_bubble` "Hi again!". The data folder `data/npcs/dialogue/` is NOT read by `NpcDB.load_default` (pinned).
  - Emma's temperament exists in `data/puppy/temperaments.json`, and her companion equals the encounter data's `dog` section (the D6 guard).
- **Tests:** loader validation, defaults, the equality and temperament cross-checks, the folder pin.
- **Status:** done

### T2 — `NpcMemory.record_interaction` `resolves` extension
- **Goal:** record a recovered, stressful encounter atomically as one interaction that resolves its own concern.
- **Depends on:** none
- **Files (expected):** `scripts/npc/npc_memory.gd`, `scripts/npc/npc_dialogue_rules.gd` (header note only), new `tests/npc/test_npc_memory_resolves.gd`
- **Acceptance:**
  - WHEN an interaction has `concern: X` and `resolves: [X]`, the system SHALL store X as `{resolved, acknowledged: false}` in the same single store, add one interaction, keep the actual outcome and tone in `last_outcome`, and `select_variant` SHALL return `concern_resolved` with `concern: X`.
  - WHEN `resolves` names a concern that is already open (and not this interaction's own), the system SHALL resolve exactly that one and leave other concerns untouched.
  - WHEN `resolves` names a concern that is neither the interaction's own nor open, is not a snake_case String list, or is not an Array, the system SHALL reject the whole call (false, nothing written, no signal, a reason in `get_errors()`).
  - A replay by `event_id` is a no-op; a call without `resolves` behaves exactly as before (the existing npc-m2 tests stay green unchanged); a JSON round trip keeps the resolved concern.
- **Tests:** each rule above, plus that an unrelated open concern survives a recovered record.
- **Status:** done

### T3 — `npc_companion.gd`, `NpcActor` exposure, `NpcDirector` spawns Cooper
- **Goal:** the NPC lane spawns, binds and exposes Emma's companion (S6), moving the temporary spawner's behaviour.
- **Depends on:** T1
- **Files (expected):** new `scripts/npc/npc_companion.gd`, `scripts/npc/npc_actor.gd`, `scripts/npc/npc_director.gd`, new `tests/npc/test_npc_companion.gd`
- **Acceptance:**
  - WHEN the director spawns an NPC whose def has a `companion`, the system SHALL add one NPC-mode `DogController` named for the companion under the world's `Actors`, on the first free neighbour of the owner's cell (never a `door:` or `spawn:` cell), `z_index` 1, bound as her follower, and `get_companion()` SHALL return it.
  - WHEN the spawn is repeated for the same world, no second dog appears; WHEN no cell is free or `setup_follow` fails, the dog is freed at once (never left on the grid), the director records an error and Emma still spawns.
  - WHEN the dog is freed or queued for deletion, `get_companion()` SHALL return null. Freeing the world vacates the dog's cell (D-020). Occupancy: nothing is displaced by his spawn (the player's, puppy's and Emma's cells stay theirs).
  - While Emma walks her routine with her pace unchanged (0.30 s), the dog follows her (stays within the leash distance).
- **Tests:** a port of `test_temp_cooper.gd` against the new API, plus following during a routine and the director paths.
- **Status:** done

### T4 — `companion_keeper.gd` (the rollback repair, moved)
- **Goal:** after a rolled-back scene swap the companion is back on the grid beside his owner as her bound follower.
- **Depends on:** T3
- **Files (expected):** new `scripts/npc/companion_keeper.gd`, `scripts/npc/npc_companion.gd`, new `tests/npc/test_companion_keeper.gd`
- **Acceptance:**
  - WHEN a world is detached and re-added (a rolled-back swap) and the dog is off the grid, the system SHALL, one frame after re-entry, release any hold and place him on the nearest free cell beside the owner as her bound follower.
  - The keeper is idempotent, does nothing when he is already on a grid, never errors when the owner or the dog is freed, and reports "no free cell" through `get_errors()`.
  - `npc_companion.spawn` attaches exactly one keeper per dog.
- **Tests:** ported keeper cases from `tests/encounter/test_rollback.gd`.
- **Status:** done

### T5 — Encounter side: use Emma's companion, delete the spawner and keeper, migrate tests
- **Goal:** the encounter takes Cooper from Emma; the temporary files are gone; every encounter guarantee still holds.
- **Depends on:** T3, T4
- **Files (expected):** `scripts/encounter/encounter_director.gd`, `scripts/encounter/encounter_test.gd` (only if needed), delete `scripts/encounter/temp_cooper_spawner.gd` and `cooper_keeper.gd` (+ `.uid`), `tests/encounter/` (fixture, `test_director`, `test_rollback`, `test_cleanup`, `test_encounter_test_scene`, delete `test_temp_cooper.gd`)
- **Acceptance:**
  - WHEN the encounter is built, the system SHALL use `emma.get_companion()` as Cooper; with no companion it SHALL report one director error and build nothing.
  - WHEN the encounter is completed, no controller or override is built, Emma's invitation bubble stays silent, and Cooper (the companion) is still in the world following her; he is there again after leaving and re-entering the neighborhood.
  - WHEN a swap is rolled back mid-encounter, the existing `test_rollback` guarantees hold with the companion (nothing recorded, Cooper on the grid and not held, follower again, the controller rebuilds).
  - The encounter cleanup guarantees hold (no input lock, hold or override left; the director never frees the companion).
  - `grep` finds no reference to `TempCooper` or `CooperKeeper` in code or tests.
- **Tests:** the migrated encounter tests (the encounter group stays under the alarm), plus completion and re-entry cases for the companion.
- **Status:** done

### T6 — S7 mapping and `sync` (`npc_encounter_memory.gd`)
- **Goal:** a completed encounter becomes exactly one memory record for Emma.
- **Depends on:** T2
- **Files (expected):** new `scripts/npc/npc_encounter_memory.gd`, new `tests/npc/test_npc_encounter_memory.gd`
- **Acceptance:**
  - WHEN an outcome and tags are mapped, the system SHALL produce the §4 table: tone, concern, familiarity per outcome; the 13 tags as they are plus `greeting_declined_politely` (from `declined_politely`) and `requested_more_space` (from `stepped_back`); `event_id` = the encounter id.
  - `DECLINED` SHALL never open a concern, even with `requested_more_space`. `OVERWHELMED` without `recovered` opens `puppy_overwhelmed` (`select_variant` → `concern_open`); with `recovered` it is ONE record with `resolves` (→ `concern_resolved`), `interactions` exactly 1, and the actual outcome and tone kept.
  - WHEN `sync` runs for a completed encounter whose id is not in Emma's `completed`, it SHALL record from the stored outcome and tags flag; WHEN it runs again, after the signal path, after a scene re-entry, or on state restored by `from_dict` (including through JSON), nothing changes and nothing is emitted.
  - It never writes `GameState.encounters` or any stat, and an unrelated open concern is not resolved.
- **Tests:** every outcome, both overwhelmed paths, every idempotence path, serialization.
- **Status:** done

### T7 — `NpcMemoryWiring`: dialogue DB, `met`, encounter signal, "Hi again!" bubble
- **Goal:** the production wiring, safe standalone and clean on teardown.
- **Depends on:** T1, T6
- **Files (expected):** new `scripts/npc/npc_memory_wiring.gd`, `scripts/npc/npc_director.gd`, new `tests/npc/test_npc_memory_wiring.gd`
- **Acceptance:**
  - WHEN `NpcDirector` enters Main, the wiring SHALL register the rules once, build one DB from `data/dialogue/*.json` plus `data/npcs/dialogue/*.json` with them, and assign it to the dialogue director only while its `db` is null; the real data loads with zero errors and the director's lazy default load never runs.
  - WHEN the director has no dialogue-director parent, is injected, freed, or already has a DB, the wiring SHALL not error and not overwrite it.
  - WHEN `Events.dialogue_ended("npc.<id>")` fires for a known NPC, `met` SHALL be recorded; it SHALL NOT be recorded for `house.*`, `puppy.*`, `emma_cooper.*` or an unknown NPC.
  - WHEN `encounter_completed` fires (or a neighborhood entry finds a completed, unrecorded encounter) the memory SHALL be synced once. WHEN the encounter is completed, one process frame after the scene change Emma's notice bubble SHALL be "Hi again!" (it wins over the silence); the first-meeting invitation never replays and the cooldown is unchanged.
  - WHEN the wiring, the encounter director or Main is freed, every connection the wiring made SHALL be disconnected.
- **Tests:** each criterion, including a teardown connection check and no duplicates on re-entry.
- **Status:** todo

### T8 — Emma's dialogue file and content tests
- **Goal:** Emma's approved memory-aware lines, with the full repeat conversation.
- **Depends on:** T7
- **Files (expected):** new `data/npcs/dialogue/emma.json`, `data/npcs/emma.json` (drop the "Lovely day for a walk" line to a first-meeting line), new `tests/npc/test_emma_dialogue_content.gd`
- **Acceptance:**
  - WHEN the real file loads with the real rules, it SHALL load with zero errors, and every variant (concern_open, concern_resolved, the five outcomes, met, first meeting) SHALL be reachable and play to its end, with the follow-up menu (How's Cooper doing? / Just saying hi / Esc) and the five tag-chosen replies.
  - The check-in and recovery nodes SHALL acknowledge `puppy_overwhelmed` on entering, so each plays once.
  - Panels SHALL fit the dialogue box, contain no `{puppy}`/`{player}` tokens, digits or ratings, and the declined path SHALL contain no distress wording.
- **Tests:** driven through `DialogueRunner` on a fresh state with a real `NpcMemory`.
- **Status:** todo

### T9 — AC-8 integration: keyboard-driven repeat meetings with Emma's routine running
- **Goal:** prove the whole thing in the real boot path with real keys.
- **Depends on:** T5, T7, T8
- **Files (expected):** new `tests/npc/test_npc_companion_integration.gd`
- **Acceptance:**
  - WHEN the encounter completes with each outcome (recovered and unrecovered overwhelmed included), Emma's routine active, and the player walks to her and presses `interact` with real key events, the UI SHALL show that outcome's repeat line and the follow-up menu answers through the choice keys.
  - Cooper SHALL be on the grid and following right after completion and after leaving and re-entering the neighborhood, and a forced rollback SHALL leave him on the grid; re-entering SHALL show the repeat line again.
  - There SHALL be exactly one `emma_cooper` record, no stat change from any repeat talk, and a `to_dict`/`from_dict` round trip SHALL keep the same variant.
- **Tests:** this is the test; budgeted awaits, fresh router and UI, GameState restored.
- **Status:** todo

### T10 — Movie-mode capture and `visual-check.md`
- **Goal:** see it in the real game (CLAUDE.md "Seeing the game").
- **Depends on:** T9
- **Files (expected):** `docs/features/npc-m3/visual-check.md` (frames stay in the scratchpad)
- **Acceptance:**
  - A movie-mode probe SHALL show Emma and Cooper walking together, the "Hi again!" bubble, and the repeat dialogue after a declined run and an overwhelmed run; `visual-check.md` records what was seen and anything odd (for the owner's manual check).
- **Tests:** none, it is the visual check.
- **Status:** todo

### T11 — Docs
- **Goal:** the sync docs and contracts say what is built.
- **Depends on:** T10
- **Files (expected):** `docs/workflow/lanes.md` (§10, §11 S5 and S6, the NPC rows), `docs/technical-design.md`, `docs/lanes/npc.md`, `docs/lanes/encounter.md`, `docs/DECISIONS.md` (D-110..), `docs/OPEN_QUESTIONS.md` (OQ-D27 resolved, OQ-G25), `docs/DEV_STATUS.md`
- **Acceptance:**
  - WHEN the docs are read, the TEMPORARY spawner and keeper rows are gone, S6 and S7 are marked built, the `resolves` extension and the wiring are documented with their header contracts, the new ids are used, and the lane notes list the contract changes for the PR.
- **Tests:** the suite's doc-consistency tests (if any) stay green.
- **Status:** todo
