# Progress: day-flow

_Plan generated 2026-12-08 from design.md (checkpoint 1 approved with amendments, 2026-12-08) · 20 tasks · milestone mode: each task is committed once verified, no per-task approval (CLAUDE.md "Pipeline in this project"). The owner asked that the plan be written and the build run without another routine checkpoint._

## Task list
- [x] T1 — Lane docs: decision, assumption and question rows (planned) (4dd3f9e)
- [x] T2 — `Outing`: flags, snapshot, milestones, phase rule (and the `tests/day/` group entry) (01059cf)
- [x] T3 — `DayData` loader and the `data/day/day.json` skeleton (see git log)
- [x] T4 — `ReflectionSources`: tolerant collection of the published sources (see git log)
- [x] T5 — `ReflectionRules`: the engine (conditions, slots, four lines, fallbacks) (see git log)
- [x] T6 — The authored wording and its fact-guard content tests (see git log)
- [x] T7 — `PlaytimeClock` (see git log)
- [x] T8 — `DayFlow` core: first exit, snapshot, phases (see git log)
- [x] T9 — `DayFlow`: the end-of-walk prompt (see git log)
- [x] T10 — `DayFlow`: the confirmed sequence (see git log) (detach, homecoming, verified `home`, narration)
- [x] T11 — `EndCard`: two beats (see git log)
- [x] T12 — `Main._install_day()` (MENU only) and the boot checks (see git log)
- [x] T13 — Complete-outing integration tests on the real `Main` (see git log)
- [x] T14 — Wording pass and the keyboard-driven ending capture (see git log)
- [x] T15 — `SceneRouter.reset_session` (see git log)
- [x] T16 — `OpeningFlow.reset_for_title` and `HomeGates.reset` (see git log)
- [x] T17 — `Main.return_to_title`, the signals, the puppy replacement, the card wiring (see git log)
- [x] T18 — The whole-cycle test: outing → ending → title → a different new puppy (see git log)
- [>] T19 — Docs and status (contract changes, DEV_STATUS, lanes.md §10, technical-design)
- [ ] T20 — Final capture including "Back to the menu", and the lane's own verification run

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Build rules for every task

- Commands are CLAUDE.md's. Every headless run is wrapped in `perl -e 'alarm 120; exec @ARGV'`. The suite runs as bounded groups through `python3 -I docs/features/opening-flow/verify_groups.py [group ...]`, accepted only when the passed count equals the discovered `func test_` count ("0 passed" is invalid). Before each commit: the new tests, the touched lane's group, and the whole suite when a seam or core file changed. Boot smoke when scenes or boot code change (T12, T17).
- No `class_name`; `const X := preload(...)`. Logic in `RefCounted`, nodes thin, deterministic (D-014). Loaders validate before side effects and never crash (D-027). Tests extend `res://tests/test_case.gd`, every `await` has a budget, fresh `SceneRouter` and `UI` instances are injected, `GameState` is restored after a test.
- Nothing in this lane runs through a pause: no `create_timer`, no `process_frame` timing awaits (design §3, D-121). Every coroutine captures the session serial and re-checks it after each await.
- Phase boundaries (before T8, before T13, before T15, before QA, before `/ship`): `git fetch origin`, diff the planning docs from `275bf29`, merge `origin/main` when npc-m3 or audio-m1 has landed, rerun the groups. npc-m3 merges first.
- A needed change outside the approved plan (another lane's file not listed in design §9 or §10, a private field that cannot be replaced, a contract change not listed) is a stop-and-ask.
- Ids: D-120 to D-139, A-060 to A-079, OQ-D60 to OQ-D79, OQ-G40 on. Rows are `planned (day-flow)`.

## Tasks

### T1 — Lane docs: decision, assumption and question rows (planned)
- **Goal:** Record the lane's decisions, assumptions and open questions where the sync docs expect them, before code depends on them.
- **Depends on:** none
- **Files (expected):** `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/lanes/day.md`
- **Acceptance:**
  - WHEN the rows are added, `DECISIONS.md` SHALL hold D-120 to D-128 and A-060 to A-065 as `planned (day-flow)` with the wording of design §12, and `OPEN_QUESTIONS.md` SHALL hold OQ-D60 (natural playtime pending, AC-14) and a Resolved pointer for OQ-D29 to design §10.
  - No id outside D-120 to D-139, A-060 to A-079, OQ-D60 to OQ-D79, OQ-G40 on is used, and no existing row changes.
- **Tests:** none, docs only (the suite is unaffected; rerun the core group to prove no doc test reads these files).
- **Status:** todo

### T2 — `Outing`: flags, snapshot, milestones, phase rule (and the `tests/day/` group entry)
- **Goal:** The pure rules of the outing, so every later task reads one source for flag names, the snapshot, the milestone phase and the monotonic rule.
- **Depends on:** T1
- **Files (expected):** `scripts/day/outing.gd` (+ `.uid`), `tests/day/test_outing.gd`, `docs/workflow/export-check.sh` (one token, keeping every existing entry)
- **Acceptance:**
  - WHEN `should_prompt(scene_id, state)` is asked, it SHALL be true only for `house` with `day1.walk_started` Bool true and `day1.walk_finished` not Bool true, and false for every other scene id, a missing flag, or a String `"true"`.
  - WHEN `take_snapshot(puppy)` runs, it SHALL return exactly the five stats as floats, and `deltas(snapshot, puppy)` SHALL return current minus snapshot per stat, or `{}` for a missing or malformed snapshot.
  - WHEN `milestone_phase(state)` runs, it SHALL return `EXPLORING` after the first exit with any `walk.discovered.*` or `walk.arrived_park`, `LATER_WALK` once `emma_cooper` is completed (even straight from `FIRST_EXIT`, and not on park arrival alone), `RETURN_HOME` when `day1.walk_finished` is true, and `FIRST_EXIT` otherwise.
  - WHEN `advances(current, target)` runs, it SHALL be true only for a strictly later phase and false for the same, an earlier or an unknown one.
  - WHEN `tests/day/` has a test file, `docs/workflow/export-check.sh` SHALL list `tests/day/` in the last group beside every entry already there, and `tests/core/test_export_presets.gd` SHALL pass.
- **Tests:** a unit test per branch above, plus wrong-typed flags.
- **Status:** todo

### T3 — `DayData` loader and the `data/day/day.json` skeleton
- **Goal:** A D-027 loader for the lane's one data file, with built-in fallbacks, so a bad file never leaves the prompt or the card empty.
- **Depends on:** T2
- **Files (expected):** `scripts/day/day_data.gd` (+ `.uid`), `data/day/day.json`, `tests/day/test_day_data.gd`, `tests/fixtures/day/` (bad files)
- **Acceptance:**
  - WHEN `data/day/day.json` loads, `DayData` SHALL expose the prompt wording, the homecoming narration per `home` value, the card text, the stat-delta thresholds, the discovery names and hints, the NPC ids to read (`emma`, `mrs_wilson`) and the four rule lists, and `get_errors()` SHALL be empty.
  - WHEN the file is missing, unreadable, or has a wrong type, an unknown `when` key, an unknown slot, or a list without a final empty-`when` rule, `DayData` SHALL `push_error` naming the file and the record, keep the message in `get_errors()`, skip only the bad rule or section, and fall back to a built-in line so each of the four lists still yields a line.
  - WHEN accessors are used, they SHALL return copies.
- **Tests:** valid file; each bad-data case above with the exact error and the fallback; copies.
- **Status:** todo

### T4 — `ReflectionSources`: tolerant collection of the published sources
- **Goal:** Build the one sources dictionary from the published sources only, without ever crashing on a missing or malformed one.
- **Depends on:** T2, T3
- **Files (expected):** `scripts/day/reflection_sources.gd` (+ `.uid`), `tests/day/test_reflection_sources.gd`, `tests/fixtures/day/`
- **Acceptance:**
  - WHEN `collect(state, memory, npc_db, snapshot, home, data)` runs, it SHALL read only `GameState.encounters`, the flag `encounter.emma_cooper.tags`, `walk.discovered.<id>` and `walk.arrived_park` flags, `NpcMemory` reads (`get_record`, `has_met`, `get_relationship`, `has_tag`, `get_last_outcome`, `get_familiarity`) and `NpcDB.has`, and the shape SHALL be the design §5 sources dictionary.
  - WHEN a source is missing or has the wrong type (no snapshot, a String where a Bool belongs, no tags flag, a tag that is not a String, no `mrs_wilson`, a record missing a field), `collect` SHALL return a valid dictionary with that part empty or false (`has_snapshot` false, `exists` false, not met) and SHALL not raise an error.
  - WHEN a tag is unknown to the vocabulary, it SHALL be kept.
  - WHEN source files are scanned, none SHALL reference `EncounterController`, `EncounterRules` or any encounter script (a source scan test).
- **Tests:** each missing and malformed case; the unknown tag; the source scan; a fixture shaped like npc-m3's table (familiarity `emma` and `cooper` as `comfortable` or `met`, nothing after `DECLINED`).
- **Status:** todo

### T5 — `ReflectionRules`: the engine
- **Goal:** Pure, deterministic selection of exactly four lines from a sources dictionary and the data.
- **Depends on:** T3, T4
- **Files (expected):** `scripts/day/reflection_rules.gd` (+ `.uid`), `tests/day/test_reflection_rules.gd`
- **Acceptance:**
  - WHEN `build(sources, data)` runs, it SHALL return exactly four Strings (did, responded, changed, next), each from the first rule of its list whose `when` matches, and the last empty-`when` rule SHALL match anything.
  - WHEN a `when` key is used (`outcome`, `tags_all`, `tags_any`, `tags_none`, `encounter`, `park`, `discoveries`, `home`, `delta`, `familiarity`, `npc`), the rule SHALL match exactly as design §5 says, with all keys ANDed, tested with a fixture file (not the shipped wording).
  - WHEN a text uses a slot, `{puppy}` SHALL be the puppy's name, `{found}` SHALL be a natural list ("a hedgehog, a cat and a duckling") of the discovered ids in a fixed order, and `{missing_hint}` SHALL be the hint of the first undiscovered id; an empty `found` SHALL never reach a text that uses it because its rule requires `discoveries`.
  - WHEN the same sources and data are given twice, the output SHALL be identical (no randomness).
- **Tests:** a test per condition key and per slot, first-match order, the fallbacks, determinism, a `none` homecoming, no snapshot, no encounter, no npc.
- **Status:** todo

### T6 — The authored wording and its fact-guard content tests
- **Goal:** The handwritten rule set in `data/day/day.json`, with tests that make the owner's fact rules mechanical.
- **Depends on:** T5
- **Files (expected):** `data/day/day.json`, `tests/day/test_day_content.gd`
- **Acceptance:**
  - WHEN the shipped file loads, `get_errors()` SHALL be empty and every list SHALL end in a fallback.
  - WHEN every rule's text is expanded with worst-case slots, it SHALL be at most 140 characters, contain no digit, no stat name and no temperament name, and never say the player "stepped back".
  - WHEN a rule's text uses `{found}`, names a discovery, mentions the park, names the bed, a curl-up or a sit, says the puppy settled, or says it knows Emma or Cooper, the rule SHALL require `discoveries` some or all, `park` true, the matching verified `home`, `recovered`, or the matching `familiarity` respectively (a test over the whole file).
  - WHEN sources have no discoveries, a `none` homecoming and no familiarity, no output line SHALL claim a discovery, a bed or a familiarity (a test over every encounter outcome and tag).
  - WHEN a rule is for `declined_politely`, `watched_from_distance`, `ended_early`, `stepped_back`, `asked_owner` or a quiet walk, its text SHALL contain none of "only", "just", "didn't", "missed", "failed", and SHALL say "both dogs" or "the dogs" and never "Emma's dogs".
  - WHEN every one of the 13 tags and 5 outcomes is fed alone, the first line SHALL name something true for it, and the "next time" line SHALL come only from something absent in the sources and SHALL mention Mrs. Wilson only when she exists.
  - WHEN `data/dialogue/walk.json` has a `neighborhood.discovery.<id>`, `day.json` SHALL have a name and a hint for that id (a read-only drift check).
- **Tests:** as above, over the shipped file. The wording is the owner's to review in the PR (design §5).
- **Status:** todo

### T7 — `PlaytimeClock`
- **Goal:** The playtime instrument (AC-14): unpaused seconds, a formatter and the log line, with no claim of natural playtime.
- **Depends on:** T2
- **Files (expected):** `scripts/day/playtime_clock.gd` (+ `.uid`), `tests/day/test_playtime_clock.gd`
- **Acceptance:**
  - WHEN `tick(delta)` is called, `seconds()` SHALL accumulate only positive finite deltas and SHALL not advance without a call (so a paused tree adds nothing).
  - WHEN `format()` runs, it SHALL give minutes and seconds ("8m12s") for any non-negative value.
  - WHEN `log_line(outcome_id)` runs, it SHALL contain the formatted unpaused time and the outcome id and no name, and `append_to(path)` SHALL append one line and report a write failure without crashing.
  - The test SHALL assert that it counts, never a duration of any run.
- **Tests:** accumulation, bad deltas, the formatter, the line contents, an append to a temp path and a failing path.
- **Status:** todo

### T8 — `DayFlow` core: first exit, snapshot, phases
- **Goal:** The node that notices the first exit, saves the snapshot once and keeps the world phase right through `WorldPhase`.
- **Depends on:** T2, T3, T7
- **Files (expected):** `scripts/day/day_flow.gd` (+ `.uid`), `tests/day/test_day_flow_core.gd`
- **Acceptance:**
  - WHEN `scene_changed` reports a scene other than `house` for the first time, `DayFlow` SHALL set `day1.walk_started` true and write `day1.outing_snapshot` once from the current puppy, and a second exit SHALL change neither.
  - WHEN a milestone happens (a `walk.discovered.*` or `walk.arrived_park` flag after `dialogue_started` or `dialogue_ended` or `scene_changed`, or `encounter_completed`), `DayFlow` SHALL call `WorldPhase.set_phase` with `Outing.milestone_phase` only when it advances, so `world_phase_changed` fires once per change, never lowers, and skips no needed phase when the encounter finishes first.
  - WHEN the tree is paused, the node SHALL advance nothing of its own.
  - WHEN the source of `scripts/day/` is scanned, `world_phase` SHALL not be assigned and `WorldPhase` SHALL be the only writer (a source scan, like the leash helper's).
  - WHEN `reset()` is called, the session serial SHALL change so a coroutine captured before it does nothing.
- **Tests:** fakes for router, state and a `WorldPhase`; each milestone; the monotonic rule; a skipped encounter; an encounter before the park; the pause; the scan; the serial.
- **Status:** todo

### T9 — `DayFlow`: the end-of-walk prompt
- **Goal:** Ask "Done with the walk for today?" on a return to the house, and only then.
- **Depends on:** T8
- **Files (expected):** `scripts/day/day_flow.gd`, `data/day/day.json` (prompt text), `tests/day/test_day_flow_prompt.gd`
- **Acceptance:**
  - WHEN `scene_changed("house")` fires with `Outing.should_prompt` true, `DayFlow` SHALL wait until the router is not transitioning and no input lock is held, then show the question with the choices "Yes" and "Not yet" (the first behavior of `UI.choose` is verified in this task: its returned index base is recorded in the test).
  - WHEN the player picks "Not yet" or presses Esc, nothing SHALL change (no flag, no phase, no leash change) and the next house entry SHALL ask again.
  - WHEN the first entry into the house happens at the start of the game, or after the walk was finished, no prompt SHALL show.
  - WHEN a lock cannot be waited out within 5 unpaused seconds, `DayFlow` SHALL warn, abandon this entry and ask on the next one.
  - WHEN the prompt is open, the pause menu SHALL not open (the choice holds a lock), and every lock `DayFlow` pushed SHALL be popped exactly once, including when the tree exits.
- **Tests:** fakes for UI and router; the entry conditions; "Yes" reported; "Not yet", Esc, re-prompt; the abandon; lock accounting; the pause.
- **Status:** todo

### T10 — `DayFlow`: the confirmed sequence
- **Goal:** On "Yes", end the outing correctly and describe only what was verified.
- **Depends on:** T4, T5, T9
- **Files (expected):** `scripts/day/day_flow.gd`, `data/day/day.json` (narration), `tests/day/test_day_flow_finish.gd`
- **Acceptance:**
  - WHEN the player confirms, `DayFlow` SHALL, once and in this order: take the lock `day_finish`, set `day1.walk_finished` true, set the phase `RETURN_HOME` through `WorldPhase`, call `Leash.detach()`, call `play_homecoming()`, wait for the puppy to settle (tick-driven, capped), compute the verified `home`, play one narration line for it, collect the sources, build the four lines, and hand them to the card.
  - WHEN verifying `home`, it SHALL give `bed` only for a settled `lie_down` with a non-zero `get_rest_toward()`, `beside` only for a settled `lie_down` within 2 cells of the player, `sit` only for a settled `sit` within 2 cells of the player, and `none` for an empty return, a timeout, a freed dog, a missing pose or anything else, and `none` SHALL give a neutral narration and no bed or curl-up claim.
  - WHEN it finishes, `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash` and `opening.goal_given` SHALL still be set, `leash.attached` SHALL be false, no puppy stat SHALL have changed, and a second house entry SHALL not prompt.
  - WHEN `Main` or the tree exits mid-sequence, or the dog is freed, every lock pushed SHALL be popped exactly once and no error SHALL be raised.
- **Tests:** fakes for the dog (each `home` outcome, an empty return, a timeout, a freed dog), UI, state; the order of effects; the flags; the locks; the pause; the serial.
- **Status:** todo

### T11 — `EndCard`: two beats
- **Goal:** The card with the four lines, then "Thanks for playing" with "Back to the menu" and "Quit".
- **Depends on:** T10
- **Files (expected):** `scripts/day/end_card.gd` (+ `.uid`), `tests/day/test_end_card.gd`
- **Acceptance:**
  - WHEN `show(title, lines, options)` runs, beat 1 SHALL show the title and the four lines with "Continue", and choosing it SHALL show beat 2: "Thanks for playing" with "Back to the menu" and "Quit".
  - WHEN a line is longer than the panel, it SHALL wrap inside it and never be cut off (the layer is built at 480×270 and the labels' wrapped height is asserted to fit).
  - WHEN "Quit" is chosen, the injected quit Callable SHALL run once; WHEN "Back to the menu" is chosen, the injected return Callable SHALL run once and a `false` result SHALL leave the card up with a toast, no lock change.
  - The card SHALL hold the lock `day_end` and pop it exactly once on every path (free, tree exit, return), and the pause menu SHALL not open over it.
  - WHEN the font theme is unavailable (a checkout without import), the card SHALL still show with the default font.
- **Tests:** the two beats by real key events (`opening_env.gd`'s `press` helpers), wrapping, both callables, the failed return, the lock, the missing font.
- **Status:** todo

### T12 — `Main._install_day()` (MENU only) and the boot checks
- **Goal:** Install `DayFlow` under `Main` without disturbing any other mode or test.
- **Depends on:** T10, T11
- **Files (expected):** `scripts/core/main.gd`, `tests/core/test_main_boot.gd` (one assertion), `tests/day/test_main_install.gd`
- **Acceptance:**
  - WHEN `Main` boots in MENU mode, `get_day_flow()` SHALL return the `DayFlow`, built with the router, the UI, the encounter director and `game_started` connected, and the install order `WindowFit.fit` → dialogue → npcs → encounters → first `go_to` SHALL be unchanged.
  - WHEN `Main` boots in QUICK mode, `get_day_flow()` SHALL be null and every existing boot test SHALL pass unchanged apart from the one added assertion.
  - WHEN the boot smoke runs, it SHALL exit 0 with zero `ERROR` lines.
- **Tests:** the install, QUICK null, the wiring, the full suite groups, the boot smoke.
- **Status:** todo

### T13 — Complete-outing integration tests on the real `Main`
- **Goal:** Prove the lane against the real game for each route.
- **Depends on:** T12
- **Files (expected):** `tests/day/day_env.gd`, `tests/day/test_complete_outing.gd`
- **Acceptance:**
  - WHEN a game is played from the first exit with real movement and real key events for each temperament and for the routes peaceful-and-leaving, full greeting, overwhelmed-and-recovered, decline, and no encounter at all, the prompt, "Yes", the real `play_homecoming()` and the card SHALL appear, and `leash.attached` SHALL be false afterwards.
  - WHEN the test sets high Stress, low Energy, or neither, the verified `home` SHALL be beside the player, at the bed, or a sit respectively (AC-9).
  - WHEN a walk had no discovery, no output line SHALL mention one, and WHEN the homecoming is forced to fail (the puppy held by someone else, unplaced, or cut short), the output SHALL carry the neutral line and no bed claim.
  - WHEN the card is built, its four lines SHALL name the encounter's real tags (AC-10), and the five flags `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `leash.attached` (before the detach) and `opening.goal_given` SHALL have stayed set through the outing.
  - The pause menu SHALL not open during the prompt, the sequence or the card.
  - WHEN the player re-enters the house with `day1.walk_finished` unset (owner amendment 2026-12-08, after T12 made two opening tests need an isolation flag), the prompt SHALL appear; "Not yet" and Esc SHALL preserve the outing (no flag, phase or leash change, asked again on the next entry); "Yes" SHALL finish it exactly once. The runs set `DayFlow.playtime_log_path` to a temp path.
- **Tests:** as above; each run asserts no `push_error` or `SCRIPT ERROR`.
- **Status:** todo

### T14 — Wording pass and the keyboard-driven ending capture
- **Goal:** Read the real card and prompt as a player would see them, and fix what the frames show.
- **Depends on:** T13
- **Files (expected):** `data/day/day.json`, `docs/features/day-flow/visual-check.md` (the capture probe is a scratch script and is not committed)
- **Acceptance:**
  - WHEN a movie-mode run presses real keys from the first exit through the prompt, "Yes", the homecoming, the narration and both card beats, frames of each SHALL be captured and read, and `visual-check.md` SHALL state what was seen: text fit and cut-off, whether the puppy is visible at its place, contrast, and anything wrong.
  - WHEN a frame shows a defect inside this lane (overflow, a cut line, an unreadable panel), it SHALL be fixed and re-captured in this task; a defect in another lane's files SHALL be reported, not edited.
  - WHEN the text changes, the content tests of T6 SHALL still pass.
- **Tests:** the capture itself and the T6 and T13 tests.
- **Status:** todo

### T15 — `SceneRouter.reset_session`
- **Goal:** The router half of the return to the title: a first-use router again, with nothing stale and nothing destroyed that the router does not own.
- **Depends on:** T12
- **Files (expected):** `scripts/core/scene_router.gd`, `tests/core/test_session_reset.gd`
- **Acceptance:**
  - WHEN `await reset_session(while_black)` runs idle with a world loaded, the router SHALL fade to black, take the player and its camera out of the world without freeing them, free the world and its doors, clear the scene id, put the camera at zoom 1 with no map rect and refreshed, run `while_black` once synchronously, fade back, and return true.
  - WHEN it runs during a transition, or the router is not in the tree, it SHALL return false and change nothing.
  - WHEN `go_to` runs after a reset, it SHALL behave as a first `go_to` (the player placed at the spawn with the registry facing, no stale held direction).
  - The reset SHALL never touch `GameState`, and `Events.scene_changed` SHALL not be emitted by it.
- **Tests:** each acceptance line, the persistent actors list unchanged, no leaked doors, the second `go_to`.
- **Status:** todo

### T16 — `OpeningFlow.reset_for_title` and `HomeGates.reset`
- **Goal:** The opening lane's two additive resets, so the title is a clean start.
- **Depends on:** T15
- **Files (expected):** `scripts/menus/opening_flow.gd`, `scripts/menus/home_gates.gd`, `tests/day/test_opening_reset.gd` (in this lane's folder, so the opening lane's `tests/opening/` is only read through `opening_env.gd`)
- **Acceptance:**
  - WHEN `reset_for_title(new_dog)` runs, it SHALL clear `_beginning`, `_own_hold`, `_goal_running`, the creation state, the profile, the screens and any open Credits panel, pop any lock the flow holds, disable the pause menu, call `HomeGates.reset()`, take the new dog, and call `show_title()`.
  - WHEN `HomeGates.reset()` runs, it SHALL bump the serial so a resumed hint does nothing, release its lock, and re-arm.
  - WHEN `begin_game` runs afterwards with a new puppy, it SHALL behave exactly as for a first game.
  - No existing name or meaning in those two files SHALL change, and every test in `tests/opening/` SHALL pass unchanged.
- **Tests:** each field cleared, the locks, a begin-game after a reset, the opening group unchanged.
- **Status:** todo

### T17 — `Main.return_to_title`, the signals, the puppy replacement, the card wiring
- **Goal:** The return, as a fresh session, with the contract of design §10.
- **Depends on:** T15, T16
- **Files (expected):** `scripts/core/main.gd`, `scripts/day/day_flow.gd`, `scripts/day/end_card.gd`, `tests/core/test_return_to_title.gd`
- **Acceptance:**
  - WHEN `await return_to_title()` runs in MENU mode with a game running and no dialogue, choice or pause menu open, it SHALL emit `returning_to_title`, take the lock `returning`, run `router.reset_session` with a callable that, while black, resets `DayFlow`, detaches and frees the old puppy and builds a new one through `_make_puppy()` (behavior identical to `_ready()`) attached to the router, pops `returning`, calls `GameState.new_game()`, runs `OpeningFlow.reset_for_title(new puppy)` and updates the debug overlay's puppy, and then emit `returned_to_title` after the fade-in and return true.
  - WHEN a dialogue, choice or pause menu is open, a transition runs, no game is running, the mode is QUICK, or a return is already running, it SHALL return false and change nothing.
  - WHEN `DayFlow.reset()` runs, it SHALL free the card, pop its locks, change the serial, and clear the clock and sources.
  - WHEN "Back to the menu" is chosen on the card, `DayFlow` SHALL call `return_to_title` and the card SHALL stay up with a toast if it returns false.
  - The code SHALL not touch `AudioServer`, any bus, or any node it does not own.
- **Tests:** each refusal; the full sequence on a real `Main` in MENU; a fake listener for the two signals fires once each; the boot smoke.
- **Status:** todo

### T18 — The whole-cycle test: outing → ending → title → a different new puppy
- **Goal:** Prove a genuinely fresh second New Game, with every assertion of design §11.
- **Depends on:** T13, T17
- **Files (expected):** `tests/day/test_return_cycle.gd`
- **Acceptance:**
  - WHEN game 1 is played to the end card with puppy A, "Back to the menu" is chosen, and New Game runs through the real creation screens with a different puppy B (a different name, breed, fur and an injected, different temperament), the title SHALL be up after the return with no world, player placement or puppy in the tree.
  - After the return and again after game 2 starts, `GameState` SHALL hold no `day1.*`, `walk.*`, `puppy.discovered.*`, `leash.attached`, `opening.*` or `encounter.*` flag, no encounter record, no NPC memory, and phase `FIRST_EXIT`; no stale lock SHALL be held (only what game 2's flow holds, and no `pause` lock) and the pause menu SHALL work; the new puppy SHALL be B in name, breed, fur and temperament, and none of A's hold, brain, kneel cooldown, recognition memory or homecoming pose SHALL carry over.
  - Game 2 SHALL have exactly one Emma (and one Cooper once npc-m3 has merged) and a new encounter that is not completed; the router's player SHALL start at the spawn with the registry facing and no held key.
  - The connection count of every `Events` signal after a full cycle SHALL equal the count before game 1; a fake audio node connected to both new signals SHALL see each exactly once per return; non-default bus volumes SHALL be unchanged; a `DayFlow` token and a `HomeGates` hint captured in game 1 SHALL do nothing late; and the log SHALL hold no `push_error` or `SCRIPT ERROR`.
  - WHEN game 2 has no encounter, its card SHALL carry no claim from game 1's encounter, and its own prompt SHALL work.
- **Tests:** the test above, run for two different B puppies and for a game 1 ended with and without an encounter.
- **Status:** todo

### T19 — Docs and status
- **Goal:** Make the sync docs and the contract tables true before the PR.
- **Depends on:** T18
- **Files (expected):** `docs/DEV_STATUS.md`, `docs/lanes/day.md`, `docs/workflow/lanes.md` (§10 rows, §11 note), `docs/technical-design.md` (§3), `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`
- **Acceptance:**
  - WHEN the docs are updated, `docs/lanes/day.md` SHALL list every contract change (file, exact API, why, lanes affected) including the two cross-lane test edits in `tests/opening/test_home_gates.gd` (already tabled there; the PR lists them too), `lanes.md` §10 SHALL carry the `Main`, `SceneRouter`, `DayFlow` and opening reset rows, `technical-design.md` §3 SHALL carry the `scripts/day/` row, and `DEV_STATUS.md` SHALL give the lane's row, the test counts and "natural playtime: instrument built, measurement pending" with no scripted duration quoted as natural.
  - Decisions stay `planned (day-flow)` (the integrator flips them at merge); OQ-D29 is moved to Resolved with a pointer; the numbers quoted SHALL be the numbers the final run printed.
  - `docs/GAME_DESIGN.md` and `docs/mvp-plan.md` SHALL be untouched.
- **Tests:** none, docs only; the whole suite rerun to confirm nothing reads these files.
- **Status:** todo

### T20 — Final capture including "Back to the menu", and the lane's own verification run
- **Goal:** One last look at the real ending and the title coming back, and the full bounded-group run that the PR quotes.
- **Depends on:** T19
- **Files (expected):** `docs/features/day-flow/visual-check.md`, `docs/features/day-flow/verification.md`
- **Acceptance:**
  - WHEN the movie-mode probe presses real keys through the ending and "Back to the menu", frames of the card, "Thanks for playing" and the returned title SHALL be captured and read, and `visual-check.md` SHALL describe them.
  - WHEN the groups run through `verify_groups.py` (all nine, each accepted only when the passed count equals the discovered count) and the boot smoke runs, `verification.md` SHALL record the exact counts and exit codes, and any failure SHALL be fixed or reported, never rounded away.
  - WHEN `git diff --stat main...feat/day-flow` is read, it SHALL touch only the day lane's paths, the listed contract changes and the lane's own sync-doc rows.
- **Tests:** the run itself.
- **Status:** todo
