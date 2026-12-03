# Progress: npc-m2

_Plan generated 2026-11-16 from design.md (as amended at checkpoint 1) · 17 tasks · milestone mode_
_Status: **awaiting owner approval (checkpoint 2).** After approval the build runs uninterrupted
(CLAUDE.md "Milestone mode"): one commit per task after the coordinator reruns the suite (plus the
boot smoke when scenes or boot code change), then Verify + QA, then `/ship`._

Plan alignment: mvp-plan @ d2f5aac · serves AC-8, AC-11 · beats 3 · pending: none (PD-5 chosen by
the owner; the planning chat records it in `mvp-plan.md` §0)

## Task list

- [x] T1 (86cd7a9) — NpcMemory: record shape, normalization, read API
- [x] T2 (76eba2a) — NpcMemory: the write path and `record_met`
- [x] T3 (6ad8464) — Puppy familiarity (raise-only)
- [x] T4 (8ac5d84) — `record_interaction`: outcome, tags, relationship, idempotence
- [x] T5 (f5d6fe4) — Concerns: open, boundary rules, resolve, acknowledge
- [x] T6 (5d47ef8) — `select_variant`: the fixed priority
- [x] T7 (296c28a) — World-phase setter
- [x] T8 (b8cbcbd) — `step_time_s` in the NPC data loader
- [x] T9 (9657fc1) — The actor takes `step_time_s`; Emma at 0.30
- [x] T10 (be413d3) — Cooldown from the greeting bubble, `start_cooldown()`
- [x] T11 (b7078b0) — Cooldown case tests: early, late, staying, talking
- [x] T12 (414673e) — Memory-aware dialogue forms (`npc` condition, `npc_event` effect)
- [x] T13 (c845208) — Fixture-dialogue proof of the seam, incl. learned-name gate
- [x] T14 (7f15eaa) — Serialization round-trip tests (07 §1)
- [x] T15 (9082d3f) — Sync docs: DECISIONS, OPEN_QUESTIONS, lane notes
- [x] T16 (87de7b1) — Sync docs: lanes.md §10, technical-design, DEV_STATUS
- [x] T17 (verification-log) — Final verification: suite, boot smoke, pace check, ownership check
- [x] F1 (4187925) — QA fix: re-arm the greeting when a large tick ends a notice (Codex blocker 1)
- [x] F2 (7b2b48d) — QA fix: clamp the stored `interactions` count (Codex blocker 2)

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Plan-level notes (read before approving)

1. **One small deviation from design §6.** The design mentions a "tag-recording" effect form. The
   published memory API has no bare tag write (and I won't add one: it is already published).
   T12 builds the effect forms as `acknowledge`, `met` and `interaction` (the last runs
   `record_interaction` with an authored dictionary, so a dialogue can record a tag-bearing event
   such as `puppy_enjoyed_petting`). No API change, no owner decision needed, but it is a change in
   wording from the design.
2. **`record_interaction` rejects unknown keys** (a typo such as `tones` must not be silently
   dropped). The published key list is exact, so this isn't a contract change.
3. **Order is dependency order.** T1–T6 build the memory API in layers, T7–T11 are independent of
   it (the world phase, speed and cooldown), T12–T14 prove the seams, T15–T17 close out. T7–T11 may
   be built in any order after T1 if a task blocks, but I'll run them in numeric order.
4. **Test baseline.** `main` is at 593 passing with a clean boot smoke (docs/lanes/npc.md). T1
   re-confirms it in this worktree before writing anything.
5. **No `scripts/core/`, `main.gd`, `project.godot`, dialogue or other-lane path is touched.** T17
   checks that with `git diff --stat main...feat/npc-m2`. The one integrator-folder edit is T16's
   additive `lanes.md` §10 rows, listed in the PR.
6. **Tests follow project conventions:** `tests/npc/test_*.gd` extending `res://tests/test_case.gd`,
   strict `assert_eq`, fresh instances (never the autoloads' state), restore `GameState` if touched,
   no unbudgeted awaits. Every `push_error` that a test provokes is expected output.
7. **Stop conditions** that would pause the lane (CLAUDE.md): a task is ambiguous or blocked, tests
   red after 2 fix attempts, a change outside this plan (another lane's paths, a `scripts/core/`
   edit, an S3 function), or a gameplay decision reserved for the design team.

## Tasks

### T1 — NpcMemory: record shape, normalization, read API
- **Goal:** Create `NpcMemory` with the record's defaults and a defensive reader, and every read call. No writes yet.
- **Depends on:** none
- **Files (expected):** `scripts/npc/npc_memory.gd` (new), `tests/npc/test_npc_memory.gd` (new)
- **Acceptance:**
  - `NpcMemory.new(state = GameState, events = Events)` holds injectable `state` and `events`; a header comment is the full contract (D-017: `const Self := preload(...)`, no `class_name`).
  - WHEN `get_record(id)` is called for an id with no entry, the system SHALL return the default record `{met: false, interactions: 0, completed: [], relationship: "stranger", tags: [], last_outcome: {}, concerns: {}, familiarity: {}}` and SHALL NOT add an entry to `state.npcs`.
  - WHEN a stored record has wrong-typed fields, missing fields, or numbers stored as integral floats (a JSON round trip), `get_record` SHALL return a normalized deep copy: a wrong-typed field falls back to its default, `interactions` is an int, and unknown extra keys are kept as they are.
  - WHEN the `state.npcs[id]` dictionary is changed after `get_record` returned, the returned copy SHALL be unaffected, and mutating the copy SHALL not change `state.npcs`.
  - The reads `has_met`, `get_relationship`, `has_tag`, `knows_puppy_name`, `knows_player_name`, `get_last_outcome`, `get_concerns`, `get_familiarity(id, subject)` SHALL return `false` / `"stranger"` / `false` / `false` / `false` / `{}` / `{}` / `"unfamiliar"` for an unknown NPC, and the stored values otherwise. `knows_*` are `has_tag` on `learned_puppy_name` / `learned_player_name`.
  - WHEN an NPC id is empty or doesn't match `^[a-z][a-z0-9_]*$`, reads SHALL return the defaults and record a message in `get_errors()` (and `push_error`).
  - A stored `relationship` of `familiar` or `friendly` SHALL be returned as stored (reserved names are readable). Any other string normalizes to `stranger`.
- **Tests:** defaults with no write; normalization of every field (wrong type, missing, junk, float-to-int, unknown key kept); copy independence both ways; each read for unknown and populated NPCs; bad id; reserved relationship names readable.
- **Status:** done (86cd7a9)

### T2 — NpcMemory: the write path and `record_met`
- **Goal:** One validated, all-or-nothing write path that emits signals afterwards, and the first writer, `record_met`.
- **Depends on:** T1
- **Files (expected):** `scripts/npc/npc_memory.gd`, `tests/npc/test_npc_memory.gd`
- **Acceptance:**
  - WHEN `record_met(id)` is called for an NPC that hasn't met the player, the system SHALL store `met: true`, add the tag `met_player`, set `relationship` to `acquaintance`, leave `interactions` at 0, return true, and emit `npc_event_recorded(id, "met_player")` once, after the record is stored.
  - WHEN `record_met(id)` is called again, or after the NPC was met another way, it SHALL return false, change nothing and emit nothing.
  - WHEN `record_met` is called with an invalid id, it SHALL return false, write nothing, emit nothing, and add a message naming the NPC and the field to `get_errors()`.
  - The write path SHALL build the new record on a copy, store it with a single assignment to `state.npcs[id]`, and emit one `npc_event_recorded` per newly added tag only after that assignment, in tag order. It SHALL keep unknown extra keys on the stored record.
  - A stored `friendly` or `familiar` relationship SHALL never be changed by `record_met`.
- **Tests:** first call (record, relationship, tag, one signal, signal arrives after the state is readable), repeat call, bad id leaves `state.npcs` byte-identical, reserved relationship untouched, unknown keys preserved, interactions still 0.
- **Status:** done (76eba2a)

### T3 — Puppy familiarity (raise-only)
- **Goal:** Per-subject puppy familiarity on the NPC record with the three levels, raise-only.
- **Depends on:** T2
- **Files (expected):** `scripts/npc/npc_memory.gd`, `tests/npc/test_npc_memory.gd`
- **Acceptance:**
  - Levels, in order, are `unfamiliar` < `met` < `comfortable`. A subject is a snake_case id (`^[a-z][a-z0-9_]*$`), for example `emma` or `cooper`.
  - WHEN `raise_familiarity(id, subject, level)` names a level above the stored one (an absent subject counts as `unfamiliar`), the system SHALL store it, return true, and leave other subjects untouched.
  - WHEN the level equals or is below the stored one, it SHALL return false and change nothing (no error: this is the raise-only rule).
  - WHEN the level or subject is invalid, it SHALL return false, write nothing, and name the field in `get_errors()`.
  - WHEN a person and a dog are both recorded on one NPC (`emma`, `cooper`), each SHALL keep its own level.
  - Writing familiarity SHALL NOT change `met`, `relationship`, `tags` or `interactions`, and SHALL NOT emit `npc_event_recorded`.
- **Tests:** raise, equal, lower, invalid level, invalid subject, two subjects independent, no side effects on other fields, no signal.
- **Status:** done (6ad8464)

### T4 — `record_interaction`: outcome, tags, relationship, idempotence
- **Goal:** The S7 entry point without concerns: validate, dedupe by `event_id`, record the outcome, tags, relationship and familiarity.
- **Depends on:** T3
- **Files (expected):** `scripts/npc/npc_memory.gd`, `tests/npc/test_npc_memory.gd`
- **Acceptance:**
  - `record_interaction(id, interaction)` accepts exactly the keys `event_id`, `outcome`, `tone`, `tags`, `concern`, `familiarity`. WHEN any other key is present, it SHALL reject the call whole.
  - It SHALL reject whole (return false, write nothing, emit nothing, name the field in `get_errors()`) WHEN `event_id` or `outcome` is missing, empty or not a String, `tone` is not one of `positive` / `calm` / `stressful`, `tags` is not an array of snake_case strings, `familiarity` is not `{subject: level}` with valid subjects and levels, or `concern` is malformed. **Owner clarification (2026-11-17): an omitted `concern`, or `""`, means "no concern" and is valid; any other non-empty value that isn't a snake_case String is rejected.** The published API's default of `""` and this rule are the same thing, and the docs and tests say so.
  - WHEN `event_id` is already in `completed`, it SHALL return false and change nothing: no second count, no signal.
  - WHEN valid and new, it SHALL set `met`, append `event_id` to `completed`, add 1 to `interactions`, set `last_outcome` to `{id: outcome, tone: tone}`, append new tags (unique, first-seen order, with `met_player` added first if the NPC had not been met), move `stranger` to `acquaintance`, and apply each `familiarity` entry with the raise-only rule (a lower or equal level is a no-op, not an error). It SHALL return true.
  - It SHALL emit `npc_event_recorded` once per newly added tag, after the record is stored, and never for a tag already present.
  - A stored `friendly` or `familiar` relationship SHALL never be lowered.
  - WHEN the same tag is listed twice in one interaction, it SHALL be stored and emitted once.
  - (Concern handling arrives in T5. Until then a non-empty `concern` is validated for shape only and has no effect.)
- **Tests:** every rejection leaves `state.npcs` identical and names the field; replay of one `event_id` (no second count, no signal); first-time and repeat-NPC cases; a calm decline with only `greeting_declined_politely` stays valid and keeps the relationship; signal order; duplicate tags; reserved relationship; familiarity equal/lower in an interaction.
- **Status:** done (8ac5d84)

### T5 — Concerns: open, boundary rules, resolve, acknowledge
- **Goal:** The concern life cycle, with the corrected boundary rules (owner decision 2).
- **Depends on:** T4
- **Files (expected):** `scripts/npc/npc_memory.gd`, `tests/npc/test_npc_memory.gd`
- **Acceptance:**
  - WHEN an interaction has tone `stressful` and a `concern` id, the system SHALL store `concerns[id] = {status: "open", acknowledged: false}` (resetting a previously resolved or acknowledged one of the same id).
  - WHEN an interaction has a `concern` with tone `calm` or `positive`, it SHALL be rejected whole.
  - WHEN a `concern` id is `greeting_declined_politely` or `requested_more_space` (a boundary tag), it SHALL be rejected whole, naming the rule.
  - A tag, including a boundary tag, SHALL never open a concern by itself, and no code path SHALL lower a relationship.
  - **The mixed case is valid:** WHEN an interaction has tone `stressful`, `concern: puppy_overwhelmed` and tags `puppy_became_overwhelmed` and `requested_more_space`, the system SHALL store the open concern and BOTH tags, emit both signals, and keep or set the relationship at `acquaintance`.
  - WHEN an interaction has tone `positive` or `calm`, every concern with status `open` SHALL become `{status: "resolved", acknowledged: false}`; concerns already resolved are unchanged.
  - WHEN an interaction has tone `stressful` and no `concern`, it SHALL record the outcome and tags and resolve nothing.
  - WHEN `acknowledge(id, concern_id)` is called on an open unacknowledged concern, or a resolved unacknowledged one, it SHALL set `acknowledged: true` (status unchanged) and return true. WHEN the concern is unknown or already acknowledged, it SHALL return false, change nothing and name the reason in `get_errors()`.
  - A new stressful concern SHALL NOT affect other concerns' state.
- **Tests:** open; reopen after resolve; calm/positive resolve all open; stressful without concern; rejection of concern with calm and with positive; rejection of a boundary-tag concern id; boundary tag alone (calm and stressful-without-concern) leaves no concern and a healthy relationship; **the mixed case** with both tags, both signals, concern open; acknowledge for open and for resolved; repeat acknowledge; unknown concern; two concerns at once.
- **Status:** done (f5d6fe4)

### T6 — `select_variant`: the fixed priority
- **Goal:** The deterministic variant order from the plan (06 §2.5).
- **Depends on:** T5
- **Files (expected):** `scripts/npc/npc_memory.gd`, `tests/npc/test_npc_memory.gd`
- **Acceptance:**
  - `select_variant(id)` SHALL return the first that applies, as a Dictionary with a `variant` key: `concern_open` (an open, unacknowledged concern; also returns `concern: <id>`), `concern_resolved` (a resolved, unacknowledged concern; also returns `concern`), `outcome` (a non-empty `last_outcome`; also returns `outcome` and `tone`), `met` (met, no outcome), `first_meeting` (never met).
  - WHEN more than one concern qualifies at the same level, the lowest id in sorted order SHALL be returned.
  - WHEN a check-in is acknowledged, the variant SHALL fall to `outcome`; WHEN a later calm or positive interaction resolves the concern, `concern_resolved` SHALL be returned exactly until it is acknowledged, then `outcome` (now the calm or positive one).
  - A later positive interaction SHALL supersede an earlier stressful one: the `outcome` variant's id and tone are the latest's.
  - The call SHALL be deterministic and SHALL NOT write.
- **Tests:** all five variants; the design's worked example (first meeting → stressful+concern → check-in acknowledged → calm resolves → recovery acknowledged → outcome); sorted-id tie-break; a stressful interaction without concern gives `outcome`; `record_met` only gives `met`; no write on read; determinism over repeated calls.
- **Status:** done (5d47ef8)

### T7 — World-phase setter
- **Goal:** The npc lane's writer for `GameState.world_phase` (A-001), emitting the existing signal.
- **Depends on:** none
- **Files (expected):** `scripts/npc/world_phase.gd` (new), `tests/npc/test_npc_world_phase.gd` (new)
- **Acceptance:**
  - `WorldPhase.new(state = GameState, events = Events).set_phase(phase) -> bool`.
  - WHEN `phase` is one of `GameState.WORLD_PHASES` and differs from the current one, the system SHALL set `state.world_phase`, emit `world_phase_changed(phase)` exactly once after the change, and return true.
  - WHEN `phase` equals the current one, it SHALL return false, change nothing, emit nothing, and push no error.
  - WHEN `phase` is not a valid phase (unknown string, empty, not a String), it SHALL return false, leave `world_phase` unchanged, emit nothing, and add a message to `get_errors()` (and `push_error`).
  - Any valid phase MAY follow any other (no ordering rule), and nothing else is changed (no routine reads the phase).
- **Tests:** a change to each of the four phases from another; same phase silent; invalid inputs; signal count and payload; the state value when the signal fires.
- **Status:** done (296c28a)

### T8 — `step_time_s` in the NPC data loader
- **Goal:** Per-NPC walking speed as validated data, with a default that keeps today's pace.
- **Depends on:** none
- **Files (expected):** `scripts/npc/npc_db.gd`, `tests/npc/test_npc_db.gd`
- **Acceptance:**
  - `step_time_s` is an optional top-level NPC key, added to the allowed keys, documented in the file header. A normalized def SHALL always contain `step_time_s` as a float, `0.15` (`NpcDB.DEFAULT_STEP_TIME_S`) when absent.
  - WHEN the value is a number (int or float, not a bool) greater than 0 and at most `NpcDB.MAX_STEP_TIME_S` (2.0), the system SHALL accept it (an int such as `1` becomes `1.0`).
  - WHEN the value is zero, negative, above 2.0, or not a number, the system SHALL skip that whole NPC (D-027), name the file, the NPC and `step_time_s` in the `push_error` and `get_errors()`, and still load other files.
  - An NPC def without the key SHALL be unchanged in every other field.
- **Tests:** absent → 0.15; 0.30; integral int; boundary 2.0 accepted, 2.001 rejected; 0, negative, string, bool, null rejected with the whole NPC skipped and another file still loading; existing loader tests still pass.
- **Status:** done (b8cbcbd)

### T9 — The actor takes `step_time_s`; Emma at 0.30
- **Goal:** Apply the speed to the NPC's mover and set Emma's provisional pace. `notice_radius` stays 2.
- **Depends on:** T8
- **Files (expected):** `scripts/npc/npc_actor.gd` (**one line in `configure()` only**), `data/npcs/emma.json`, `tests/npc/test_npc_actor.gd`
- **Acceptance:**
  - WHEN `configure(def, ...)` runs, the system SHALL set the actor's `GridMover.step_time` to `def.step_time_s` (0.15 when the def has none, for a def not normalized by `NpcDB`).
  - `data/npcs/emma.json` SHALL contain `"step_time_s": 0.30` and keep `notice_radius` at 2. The loaded Emma def SHALL report 0.30 and radius 2, and the file SHALL still load with no errors.
  - WHEN an NPC with `step_time_s` 0.30 takes one step in a real `GridMover`, the step SHALL take about 0.30 s (not less than 0.28 s), and WHEN an NPC without the key takes one, about 0.15 s.
  - No function the encounter lane adds for S3 is touched, and nothing else in `npc_actor.gd` changes (the diff for this file is the one line plus its comment).
- **Tests:** configure with 0.30 and with no key (mover value); the timed single step for both, driven with a frame or time budget on every await (lower bound exact, upper bound loose to avoid flakes); Emma's shipped def (0.30, radius 2); the existing actor tests still pass.
- **Status:** done (9657fc1)

### T10 — Cooldown from the greeting bubble, `start_cooldown()`
- **Goal:** PD-5 (a): the 8 s starts at the greeting, ending the notice doesn't restart it, a closed conversation starts a fresh 8 s.
- **Depends on:** none
- **Files (expected):** `scripts/npc/npc_routine.gd`, `scripts/npc/npc_db.gd` (the `ROUTINE_DEFAULTS` comment only), `tests/npc/test_npc_routine.gd`
- **Acceptance:**
  - A new public `NpcRoutine.start_cooldown()` SHALL set the cooldown to a fresh full `cooldown_s` (even if one is running) and disarm the greeting.
  - WHEN the routine enters NOTICING_PLAYER (with or without a bubble text), it SHALL call `start_cooldown()`, so the 8 s counts from that tick.
  - WHEN a notice ends (the player leaves the radius, or `notice_max_s` passes), the system SHALL NOT restart the cooldown; the remaining time from the bubble keeps running.
  - WHEN a conversation closes (`interacting` turns false after INTERACTING), the system SHALL call `start_cooldown()`, so a fresh full `cooldown_s` begins, whether or not a notice preceded the talk.
  - The greeting SHALL stay one per approach: it re-arms only when the cooldown has run out AND the player is outside `notice_radius`, as before. A player who stays nearby SHALL get no repeat bubble.
  - The routine's header comment, the cooldown wording in `ROUTINE_DEFAULTS`' comment, and every statement that said "starts when the notice ends" SHALL say "starts at the greeting bubble".
  - Existing routine tests that pinned the old start time SHALL be updated to the new timeline in the same commit; every other routine test is unchanged and green.
- **Tests:** the updated pins; `start_cooldown()` alone (fresh timer, disarmed, repeatable); no restart on a notice ending by leaving and by the 6 s cap; a talk with no notice still starts a fresh cooldown on close; a notice with no bubble text still starts the cooldown.
- **Status:** done (be413d3)

### T11 — Cooldown case tests: early, late, staying, talking
- **Goal:** The owner's four required cases (plus the earliest repeat), end to end through the real routine with Emma's numbers.
- **Depends on:** T10
- **Files (expected):** `tests/npc/test_npc_cooldown.gd` (new)
- **Acceptance (times in seconds from the first bubble, with a 0.1 s tick and ±0.2 s tolerance):**
  - **Staying nearby:** one bubble at 0; the notice ends at 6; the cooldown ends at 8; no second bubble over the next 30 s while the player stays within the radius.
  - **Early return** (leave at 3, back at 6): no bubble at 6; staying beside her, no bubble when the cooldown ends at 8; leaving again and returning later gives exactly one bubble on the return.
  - **Late return** (leave at 3, back at 12): the greeting is armed from 8, and the bubble fires on re-entering at about 12, once.
  - **Talking** (bubble at 0, talk 1 to 4): the cooldown restarts at 4 and ends at 12; standing there gives no bubble; leaving at 5 and returning at 10 gives none; returning after 12 gives one.
  - **Earliest repeat:** leaving at 0.2 and returning at 8.1 gives a second bubble about 8 s after the first, not earlier.
  - The tests drive the real `NpcRoutine` with the routine numbers of the shipped Emma (radius 2, notice cap 6 s, cooldown 8 s), with the player positions scripted in the test and Emma held still at a waypoint.
- **Tests:** the five scripted timelines above, asserting bubble counts and times and the cooldown / armed flags at the checkpoints.
- **Status:** done (b7078b0)

### T12 — Memory-aware dialogue forms (`npc` condition, `npc_event` effect)
- **Goal:** Register the memory forms on a `DialogueRules` so dialogue data can use them. The production wiring is npc-m3's.
- **Depends on:** T6
- **Files (expected):** `scripts/npc/npc_dialogue_rules.gd` (new), `tests/npc/test_npc_dialogue_rules.gd` (new)
- **Acceptance:**
  - `NpcDialogueRules.register(rules: DialogueRules, memory: NpcMemory) -> bool` registers the condition `npc` and the effect `npc_event` on that rules object, bound to that memory. It touches no autoload, `Main`, director or `data/dialogue/`.
  - Condition `{"npc": id, "variant": v}` (v one of the five variants) SHALL be true exactly when `memory.select_variant(id).variant == v`. With `variant: "outcome"` it MAY add `outcome` (a string) and/or `tone`, which SHALL also have to match. `{"npc": id, "tag": t}` and `{"npc": id, "relationship": r}` SHALL test the tag and the relationship.
  - A condition SHALL have `npc` plus exactly one of `variant` / `tag` / `relationship`. Anything else (a missing `npc`, two selectors, an unknown variant, a malformed id, `outcome` without `variant: outcome`, an unknown key) SHALL fail validation with a message naming the form and the field.
  - Effect `{"npc_event": {"npc": id, "acknowledge": concern_id}}` SHALL call `acknowledge`. `{"npc_event": {"npc": id, "met": true}}` SHALL call `record_met`. `{"npc_event": {"npc": id, "interaction": {...}}}` SHALL call `record_interaction` with that dictionary. Each SHALL return the applier result the rules API expects, and an invalid body SHALL fail validation naming the field.
  - Built-in forms SHALL still work, and a second `register` call on the same rules SHALL fail without changing anything (built-in and earlier forms can't be overridden).
- **Tests:** each condition form true and false across the variants; tie to `select_variant`; validators (valid and every invalid shape); each effect form's memory result; re-registration; a DB loaded from a data dictionary with the rules accepts a valid `npc` form and skips a dialogue with an invalid one, reporting it in `get_errors()`.
- **Status:** done (414673e)

### T13 — Fixture-dialogue proof of the seam, incl. learned-name gate
- **Goal:** Show the extension working end to end with fixture dialogue only, as the repeatable first-meeting / repeat-meeting test method (spec 03 §14, OQ-D2).
- **Depends on:** T12
- **Files (expected):** `tests/fixtures/npc/memory_dialogue.json` (new), `tests/npc/test_npc_memory_dialogue.gd` (new)
- **Acceptance:**
  - A fixture dialogue with `variants` for `concern_open`, `concern_resolved`, `outcome` (positive, calm, stressful), `met` and a default `start` for the first meeting, run through the UI-free `DialogueRunner` with a fresh `DialogueDB` built with the registered rules.
  - WHEN no memory exists, the first-meeting line SHALL play. After `record_met` the `met` line plays. After each fixture outcome the matching `outcome` line plays.
  - WHEN a stressful interaction with a concern is recorded, the check-in line SHALL play, and its node's `acknowledge` effect SHALL mark it; the next run SHALL play the stressful `outcome` line. WHEN a calm interaction is then recorded, the recovery line SHALL play once, and the run after it SHALL play the calm `outcome` line.
  - **Learned-name gate:** WHEN `learned_puppy_name` is not set, the line SHALL NOT contain the puppy's name; WHEN it is set, the line SHALL use `{puppy}` and the runner SHALL substitute the name taken from the puppy in the state at that moment (not from memory). The record itself SHALL contain no name string.
  - The order of variants in the fixture file SHALL NOT change which one plays (the memory selects exactly one).
  - The test touches no autoload state (fresh instances) and no production dialogue data.
- **Tests:** the five variants end to end; the check-in and recovery sequence with acknowledge effects; the learned-name gate with a different puppy name in the state (to prove it is read at play time); shuffled variant order gives the same result.
- **Status:** done (c845208)

### T14 — Serialization round-trip tests (07 §1)
- **Goal:** Prove NPC memory, flags and the world phase survive `to_dict()` / `from_dict()` and a JSON trip. The player-facing save stays deferred (D-042).
- **Depends on:** T6, T7
- **Files (expected):** `tests/npc/test_npc_serialization.gd` (new)
- **Acceptance:**
  - WHEN a game state holds NPC records and a world phase, `to_dict()` then `from_dict()` into a fresh state SHALL restore equal records, flags, `world_phase` and the same `select_variant` result, including the repeated trip.
  - WHEN the dictionary is also sent through `JSON.stringify` and `JSON.parse_string` (every number becomes a float), the restored state SHALL give the same `get_record` (ints as ints), the same variants and the same familiarity.
  - Covered cases: a first meeting (no record), a repeat meeting after `record_met`, each remembered outcome (positive, calm, stressful), an open concern surviving a trip and then resolving, an acknowledged concern staying acknowledged, a resolved-and-acknowledged concern staying done, the mixed distress-plus-space case, familiarity for a person and a dog, a world phase other than the default, a `completed` event id still blocking a replay after the trip, and a record with junk fields (normalized on read, nothing crashes).
  - An existing encounter record (`GameState.record_encounter` with a fixture id) SHALL be restored by the same trip, and the memory code SHALL NOT write `GameState.encounters` (S2).
  - Every test uses fresh state instances, or restores the `GameState` autoload with `new_game()` + `from_dict(saved)`.
- **Tests:** the cases above (this task is tests only).
- **Status:** done (7f15eaa)

### T15 — Sync docs: DECISIONS, OPEN_QUESTIONS, lane notes
- **Goal:** Record the decisions, assumptions and resolved questions, and finalize the lane notes.
- **Depends on:** T14, T11
- **Files (expected):** `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/lanes/npc.md`
- **Acceptance:**
  - `DECISIONS.md` gains **D-044** (memory shape, `NpcMemory` API, idempotence by `event_id`, learned names as tags, the boundary rules, the priority), **D-045** (the world-phase setter), **D-046** (cooldown from the bubble, a fresh cooldown after a conversation, `start_cooldown()`), and **A-019**, **A-020**, **A-021** (concern life cycle; raise-only familiarity; Emma's 0.30 pace), all `planned (npc-m2)`, using the next free ids (renumbered if another branch took them). The A-016 row notes it is amended by D-046.
  - `OPEN_QUESTIONS.md`: OQ-D2 moves to Resolved with a pointer to the fixture-dialogue and round-trip tests. OQ-G9 stays open with the plan's priority recorded as the working assumption.
  - `docs/lanes/npc.md` gets an npc-m2 section: what shipped, the final published API (amended if the build changed any name, and any such change flagged), the T12 wording deviation (`interaction` form), the cooldown change and its numbers, the test method, and the backlog (the four cleanup items plus `met` from ordinary conversations, dialogue wiring and routine-by-phase for npc-m3). It states "Contract changes: none in `scripts/core/`".
  - The S3 ownership statement and the `start_cooldown()` offer for the encounter lane are in the notes.
- **Tests:** none — docs only. A read-through checks every id, path and API name against the code.
- **Status:** done (9082d3f)

### T16 — Sync docs: lanes.md §10, technical-design, DEV_STATUS
- **Goal:** Bring the API summary, the module map and the status table up to date.
- **Depends on:** T15
- **Files (expected):** `docs/workflow/lanes.md` (§10 NPC rows only, additive), `docs/technical-design.md` (§3 row), `docs/DEV_STATUS.md`
- **Acceptance:**
  - `lanes.md` §10 NPC table gains rows for `npc_memory.gd`, `world_phase.gd` and `npc_dialogue_rules.gd`, extends the `npc_routine.gd` row (`start_cooldown`, the cooldown starts at the bubble) and the `npc_db.gd` row (`step_time_s`), and the Events and GameState rows that said "nobody yet" / "No setter yet" point to the new writers. Nothing existing is renamed or removed.
  - `technical-design.md` §3 lists the new modules and tests.
  - `DEV_STATUS.md` has npc-m2's row: what works, the test count, the open items (PD-5 recorded by the planning chat, Emma's pace judged in play).
  - `GAME_DESIGN.md` and `mvp-plan.md` are untouched.
- **Tests:** none — docs only. Names are checked against the code.
- **Status:** done (87de7b1)

### T17 — Final verification: suite, boot smoke, pace check, ownership check
- **Goal:** Prove the whole lane on this branch before Verify + QA.
- **Depends on:** T1–T16
- **Files (expected):** `docs/features/npc-m2/progress.md` (a verification log only)
- **Acceptance:**
  - WHEN the full suite runs (`perl -e 'alarm 120; exec @ARGV' ... -s tests/run_tests.gd`), it SHALL report `N passed, 0 failed` with exit 0 and N above the 593 baseline.
  - WHEN the boot smoke runs (`--quit-after 300`), it SHALL exit 0 with zero `ERROR` lines.
  - A scratch movie-mode or headless probe of the real neighborhood SHALL show Emma advancing about one tile every 0.30 s on her route, with her notice radius still 2. The result is logged here, with the note that comfort is judged by the owner in play.
  - `git diff --stat main...feat/npc-m2` SHALL touch only `scripts/npc/`, `data/npcs/`, `tests/npc/`, `tests/fixtures/npc/`, `docs/features/npc-m2/`, and the listed docs. No `scripts/core/`, `scripts/dialogue/`, `data/dialogue/`, `main.gd`, `project.godot` or other lane's path.
  - `git diff main...feat/npc-m2 -- scripts/npc/npc_actor.gd` SHALL be the one `configure()` line.
  - No Godot process is left running.
  - The phase boundary check (`git fetch`, `git diff --stat bd592c8 origin/main -- <planning docs>`) runs before Verify + QA, and `origin/main` is merged if the encounter lane or anything else has landed that affects this lane.
- **Tests:** none — verification only (no source change).
- **Status:** done (verification-log)

## Verification log (T17, 2026-11-17)

- **Suite:** `858 passed, 0 failed`, exit 0, on the branch merged with `origin/main` (`d2f5aac`),
  with no `ObjectDB` leak and no "resources still in use" lines. Baseline on `main`: 593.
  The 265 new tests: `NpcMemory` (T1–T6), `WorldPhase` (T7), `NpcDB` / actor (T8–T9), routine and
  cooldown cases (T10–T11), dialogue rules and fixture dialogue (T12–T13), serialization (T14).
- **Boot smoke:** `--quit-after 300`, exit 0, zero `ERROR` lines (also run after T9 and after the
  merge).
- **Pace in the real game** (a throwaway probe booting `Main`, going to the neighborhood and timing
  Emma's real route with the shipped `emma.json`, 40 s): `step_time` 0.3, `notice_radius` 2, **80
  steps, 75 back-to-back gaps: min 0.302 s, median 0.304 s, mean 0.304 s, max 0.311 s, about 3.3
  tiles per second** (the player walks 6.7). Whether that pace is comfortable is for the owner's
  play check (A-021).
- **Cooldown** (`tests/npc/test_npc_cooldown.gd`, the real routine with Emma's numbers): staying
  nearby, bubble at 0 and the cooldown ends at 8.0 with no repeat; early return (leave 3, back 6):
  none at 6 or 8, then one bubble at 13 after leaving again; late return (leave 3, back 12): armed
  from 8, one bubble at 12; talking (1 to 4): a fresh 8 s ending at 12, a bubble only after
  leaving and returning after 12; earliest repeat: a second bubble at 8.1, none at 7.5.
- **Ownership:** `git diff --name-only origin/main...HEAD` touches only `scripts/npc/`,
  `data/npcs/`, `tests/npc/`, `tests/fixtures/npc/`, `docs/features/npc-m2/`, `docs/lanes/npc.md`,
  and the sync docs (`DECISIONS`, `OPEN_QUESTIONS`, `DEV_STATUS`, `technical-design`, and the
  additive `lanes.md` §10 rows). **No `scripts/core/`, `scripts/dialogue/`, `data/dialogue/`,
  `main.gd`, `project.godot`, `GAME_DESIGN.md` or `mvp-plan.md`.**
- **S3:** the whole `npc_actor.gd` code change is the speed lines in `configure()` (plus comments).
- **Phase boundary:** `origin/main` moved to `d2f5aac` (spec 05 art direction, PD-6 settled, the art
  lane's row). None of it touches npc scope or a contract this lane uses. It took **D-043**, so this
  branch renumbered to **D-044 to D-046** (lanes.md §7) and the alignment sha is now `d2f5aac`.
  Merged `origin/main` (one conflict, `DECISIONS.md`, resolved by ordering only).
- **Left running:** nothing of this lane's. (Another session's Godot `--import` in a fresh-clone
  scratch directory was observed and left alone.)

## QA fix round 1 (from `qa.md` round 1; both are Codex blockers, assessed by the coordinator)

### F1 — QA fix: re-arm the greeting when a large tick ends a notice
- **Goal:** One very large tick that exhausts the cooldown while Emma is still NOTICING and the player is away must not cost the next approach its greeting.
- **Depends on:** T10
- **Files (expected):** `scripts/npc/npc_routine.gd`, `tests/npc/test_npc_cooldown.gd`, `tests/npc/test_npc_routine.gd` (only if an existing pin needs it)
- **Acceptance:**
  - WHEN the cooldown has run out and the player is outside `notice_radius`, the greeting SHALL re-arm in any state except INTERACTING, including NOTICING_PLAYER (the redundant NOTICING exclusion in the re-arm check is removed).
  - WHEN a single tick of at least `cooldown_s` seconds arrives while Emma is NOTICING and the player is away (so the cooldown runs out and the notice ends in that tick), and the player comes back on the next tick, the system SHALL show exactly one greeting bubble for that new approach.
  - A player who stays within the radius SHALL still get no repeat greeting (unchanged), and the early-return, late-return, staying and talking timelines SHALL be unchanged.
- **Tests:** the Codex scenario (large tick during a notice with the player away, return on the next tick: one bubble); the same large tick with the player staying near (no bubble); `notice_max_s` greater than `cooldown_s` (the cooldown can run out while NOTICING with the player staying near: no repeat bubble); every existing routine and cooldown test unchanged and green.
- **Status:** done (4187925)

### F2 — QA fix: clamp the stored `interactions` count
- **Goal:** A stored `interactions` count at or near the maximum integer must not wrap to a negative or invalid value when a new interaction is recorded.
- **Depends on:** T4
- **Files (expected):** `scripts/npc/npc_memory.gd`, `tests/npc/test_npc_memory.gd`
- **Acceptance:**
  - A constant `MAX_INTERACTIONS` (1,000,000) bounds the count: WHEN a stored `interactions` is an int or integral float above it, `get_record` SHALL return `MAX_INTERACTIONS` (a float too large for an int, such as 1e30, is clamped before the conversion, never converted unchecked).
  - WHEN `record_interaction` adds an interaction to a record whose count is `MAX_INTERACTIONS` (or the maximum signed integer as stored), the stored count SHALL stay at `MAX_INTERACTIONS` (it saturates), never negative, and the interaction is otherwise recorded normally (event id, outcome, tags, signals).
  - Counts below the bound, negative counts (normalize to 0) and the JSON round trip are unchanged.
- **Tests:** a record with `interactions` at the maximum signed integer (9223372036854775807) reads as `MAX_INTERACTIONS`; recording a new interaction on it leaves exactly `MAX_INTERACTIONS` with the event recorded; an integral float 1e30 and 1.0e15 clamp; a count just below the bound increments by one; the existing normalization tests pass.
- **Status:** done (7b2b48d)

### After QA fix round 1 (2026-11-17)

- Suite `868 passed, 0 failed` (858 + 10 new: three F1 cooldown cases, seven F2 count cases), no leak
  lines. Boot smoke clean. `origin/main` unchanged at `d2f5aac`.
- QA: round 1 verifier SHIP, Codex NO_SHIP (2 blockers, both fixed). Round 2 (targeted, Codex on
  the fix diff): SHIP. See `qa.md`.
