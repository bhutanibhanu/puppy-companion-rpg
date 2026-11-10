# Progress: dialogue-m1

_Plan generated 2026-11-09 from design.md · 8 tasks · milestone mode (D-029): each verified
task is committed by the coordinator after the suite (plus boot smoke when boot or scenes
change) is green._

## Task list
- [x] T1 (49cbbe9) — DialogueRules: condition/effect registry and built-ins
- [x] T2 (4cdd315) — DialogueDB: loader and validation (D-027)
- [x] T3 (9aff316) — DialogueRunner: UI-free graph walker
- [x] T4 (bf31b75) — DialogueDirector: presenter on the UI handler seam
- [x] T5 (b6f6032) — Boot: Main installs the director (contract change)
- [x] T6 (c8ef4d7) — Home content: bowl, leash, toy basket, bed, door hint
- [x] T7 (73e404a) — First puppy meeting, sign, and real-scene handler tests
- [x] T8 — Lane notes and sync docs for the milestone

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

**Owner clarifications at plan approval (2026-11-09):** T5 follows the contract-change protocol
and stays compatible with opening-flow. T6 flags persist, door hints read naturally, and
repeated interactions never re-grant stat rewards (gating itself is opening/world's). T7 is
natural and personality-driven: temperament shapes reactions, and no choice is an obvious
right or wrong answer. Tests cover invalid content, missing conditions, interrupted
conversations and repeated interactions. Memory-aware dialogue stays an extension point only.

Common to every task: no `class_name` (preload consts, D-017), tests in `tests/dialogue/`
extend `res://tests/test_case.gd`, every `await` has a frame budget, fresh `UI` / `GameState`
instances or a `GameState` restore, and a green full suite.

## Tasks

### T1 — DialogueRules: condition/effect registry and built-ins
- **Goal:** One pure place that validates and evaluates conditions and applies effects (design §4).
- **Depends on:** none
- **Files (expected):** `scripts/dialogue/dialogue_rules.gd`, `tests/dialogue/test_dialogue_rules.gd`,
  `docs/DECISIONS.md` (D-030 `planned (dialogue-m1)`), `docs/lanes/dialogue.md` (created)
- **Acceptance:**
  - WHEN `evaluate` gets `{"flag": id}`, it SHALL return true only if `state.get_flag(id) == true`, and with `"is": v` only if it equals `v` (missing flag = null).
  - WHEN it gets `{"stat": s, <gte|gt|lte|lt>: n}`, it SHALL compare `state.puppy.get_stat(s)`. With `{"temperament": id | [ids]}`, it SHALL match `state.puppy.temperament_id`. `all` / `any` / `not` SHALL combine (empty `all` = true, empty `any` = false).
  - WHEN `apply` gets `{"set_flag": id[, "value"]}` or `{"stats": {...}}`, it SHALL call `state.set_flag` / `state.puppy.apply` and return the actual changes.
  - WHEN `validate_condition` / `validate_effect` see an unknown key, a non-STATS stat name, two comparators, a non-number threshold or an empty id, they SHALL return a non-empty message list. Valid input SHALL return an empty list.
  - WHEN a lane calls `register_condition(key, callable)` / `register_effect(key, callable)` (with an optional validator), that key SHALL validate and evaluate or apply through the callable. Re-registering a built-in key SHALL be refused with a warning.
  - WHEN a condition names a flag that was never set, or a stat or temperament the state's puppy lacks, `evaluate` SHALL return false (no error).
- **Tests:** each built-in condition true and false, missing-flag and missing-data cases, combinators, both effects on a fresh `game_state.gd` instance (clamping included), every validation error, a custom condition and effect, the built-in override refusal.
- **Status:** todo

### T2 — DialogueDB: loader and validation (D-027)
- **Goal:** Load `data/dialogue/*.json` into validated dialogues, never half-applied (design §3, §5).
- **Depends on:** T1
- **Files (expected):** `scripts/dialogue/dialogue_db.gd`, `tests/dialogue/test_dialogue_db.gd`,
  `tests/fixtures/dialogue/` (valid and invalid JSON files)
- **Acceptance:**
  - WHEN `load_dir(path)` runs, it SHALL read every `.json` file in sorted order. `load_default()` SHALL use `res://data/dialogue/`. `load_files(paths)` and `from_data(dict, source)` SHALL exist for tests.
  - WHEN a dialogue has a missing or empty id, a duplicate id (across files), a missing `start`, a `start` / `next` / `to` / `cancel_next` / variant `start` pointing at no node, a node with both `choices` and `next`, empty `choices`, a choice without `text`, a non-string `text` (or an empty array), or an invalid condition or effect (T1 validators), it SHALL `push_error` and record a message naming the file, the dialogue id and the node or choice, SHALL skip that dialogue whole, and SHALL still load the others.
  - WHEN a file isn't valid JSON or lacks a `dialogues` array, it SHALL record an error naming the file and load nothing from it.
  - WHEN a node with `stats` effects can be reached again from itself, the loader SHALL `push_warning` (not an error).
  - `get_dialogue(id)` SHALL return a deep copy (callers can't mutate the DB). `has`, `list_ids` (sorted) and `get_errors` SHALL exist.
- **Tests:** a valid fixture loads, then one fixture or `from_data` case per error above, each checking the message names file and id and that the good dialogue in the same file still loads, plus the loop warning and the copy semantics.
- **Status:** todo

### T3 — DialogueRunner: UI-free graph walker
- **Goal:** Walk a dialogue deterministically, with variants, branches, choices and effects (design §3–4, §5).
- **Depends on:** T2
- **Files (expected):** `scripts/dialogue/dialogue_runner.gd`, `tests/dialogue/test_dialogue_runner.gd`,
  `docs/DECISIONS.md` (A-010)
- **Acceptance:**
  - WHEN `start(id)` runs, the runner SHALL pick the first variant whose `if` holds (authored order), else `start`, and SHALL return false (staying finished) for an unknown id.
  - WHEN a node is entered, its effects SHALL apply once. `current()` SHALL return `{speaker, text: PackedStringArray, choices: [{text, index}], cancel_allowed}` with `{puppy}` / `{player}` replaced. A choice whose `if` fails, or a `once` choice already picked in this run, SHALL be hidden.
  - WHEN `advance()` is called on a line node, it SHALL follow `next` (string, null = end, or the first matching `{if?, to}`; no match = end). On a choice node it SHALL do nothing and return false.
  - WHEN `choose(i)` picks visible choice `i`, the runner SHALL apply that choice's effects, then follow its `next`. An out-of-range `i` SHALL be ignored (false). `choose(-1)` / `cancel()` SHALL follow `cancel_next` only when the node declares it, else return false.
  - `is_finished()`, `get_dialogue_id()` and `get_trail()` (visited node ids in order) SHALL reflect the walk. No RNG, no node or UI access.
- **Tests:** against `from_data` fixtures: a linear walk, a branching walk per choice, a conditional `next` by temperament, variant order (first match wins, fallback), hidden and `once` choices looping back to a menu, cancel with and without `cancel_next`, effects applied once per entry on a fresh `game_state.gd` instance, token substitution, unknown id.
- **Status:** todo

### T4 — DialogueDirector: presenter on the UI handler seam
- **Goal:** A thin Node that plays runner output through `UI.say` / `UI.choose` as one dialogue (design §5).
- **Depends on:** T3
- **Files (expected):** `scripts/dialogue/dialogue_director.gd`, `tests/dialogue/test_dialogue_director.gd`
- **Acceptance:**
  - WHEN the director enters the tree, it SHALL `set_dialogue_handler(handle)` on its `ui` (default the `UI` autoload). WHEN it exits, it SHALL clear the handler only if that handler is still its own.
  - WHEN `handle(id, source)` gets an id the DB lacks, it SHALL return false without touching the UI, so `play_dialogue` plays the placeholder lines.
  - WHEN it gets a known id, it SHALL show each text panel with `say` and each choice node with `choose` (the prompt line stays visible). It SHALL queue the next line before dismissing a prompt line, so the whole conversation is exactly one `dialogue_started` / `dialogue_ended` pair. It SHALL return true at the end, with no input lock left.
  - WHEN `handle` is called while a dialogue is running, it SHALL warn and return true without starting another.
  - WHEN a conversation is interrupted (the director or its UI leaves the tree mid-dialogue, or the player cancels a menu that allows it), the handler SHALL finish without a script error, leave no input lock held, and let a later `handle` start cleanly. Effects already applied stay applied, and nothing else applies.
  - `ui`, `db` and `state` SHALL be injectable before `_enter_tree`.
- **Tests:** a fresh UI under the test tree plus a fixture DB and a fresh state. Drive a branching conversation via `ui.handle_action` (interact, choice_2, cancel), assert the lines and choices shown, the effects on state, a single started/ended pair, and `GameState.get_input_lock_reasons()` empty at the end. Also the unknown id through `ui.play_dialogue` (placeholder lines play), re-entry, interruption (UI freed mid-line, director freed mid-choice, cancel), and handler cleanup on free.
- **Status:** todo

### T5 — Boot: Main installs the director (contract change)
- **Goal:** Dialogue runs in the real game: Main adds a DialogueDirector child (design §7 seam 1, owner-approved).
- **Depends on:** T4
- **Files (expected):** `scripts/core/main.gd`, `tests/core/test_main_boot.gd`, `docs/workflow/lanes.md` (§10 Main row),
  `docs/technical-design.md` (§3 rows), `docs/DECISIONS.md` (D-031), `docs/lanes/dialogue.md` (Contract changes)
- **Acceptance:**
  - WHEN Main's `_ready()` runs, it SHALL add a `DialogueDirector` child before `go_to`, so `UI.has_dialogue_handler()` is true while Main lives. `get_dialogue_director()` SHALL return it.
  - WHEN Main is freed, the autoload handler SHALL be cleared, and `test_ui_queue`'s idle-autoload test SHALL still pass in the full suite.
  - The boot smoke SHALL exit 0 with zero `ERROR` lines. The change SHALL be listed under Contract changes (file, API, why, affected lane: opening).
- **Tests:** a new `test_main_boot.gd` case: the handler is registered after boot, the getter returns the director, and the handler is cleared after Main is freed. Plus the full suite and boot smoke.
- **Status:** todo

### T6 — Home content: bowl, leash, toy basket, bed, door hint
- **Goal:** Day 1 home dialogue as data, with the A-008 flags (design §6).
- **Depends on:** T3 (validated by T2)
- **Files (expected):** `data/dialogue/house.json`, `tests/dialogue/test_content_house.gd`,
  `docs/DECISIONS.md` (A-009), `docs/OPEN_QUESTIONS.md` (OQ-G13 pointer)
- **Acceptance:**
  - `DialogueDB.load_default()` SHALL load with zero errors and contain `house.food_bowl`, `house.leash`, `house.toy_basket`, `house.bed`, `house.front_door.hint`.
  - WHEN the bowl's "fill" branch is walked, `day1.fed_puppy` SHALL be true and the provisional stats SHALL apply. The "not yet" branch SHALL change nothing. A second run SHALL take the already-fed variant with no stat change.
  - WHEN the leash dialogue is walked, `day1.has_leash` SHALL be true. A second run SHALL take the already-taken variant.
  - WHEN `house.front_door.hint` starts with neither flag, food only missing, or leash only missing, it SHALL open the matching variant, with a fallback when both are set.
  - The toy basket and bed SHALL be optional (a decline branch with no effects). Playing sets `day1.played_with_puppy` and resting sets `day1.puppy_rested`, and a repeat run SHALL take a variant with no stat effects (no repeated rewards). The file SHALL carry a `_provisional` note.
  - Hint lines SHALL read as natural speech or thought that names what's missing, not a system message.
- **Tests:** runner walks on a fresh state for each item above, including the three hint states plus the fallback, a temperament-flavoured reaction on the bowl, and a repeat run of every rewarding dialogue asserting no stat change the second time.
- **Status:** todo

### T7 — First puppy meeting, sign, and real-scene handler tests
- **Goal:** `puppy.first_meeting` and `neighborhood.sign` as data, and proof that the real scenes' bowl and sign talk through the director (design §6, seam 2 option a).
- **Depends on:** T4, T6
- **Files (expected):** `data/dialogue/puppy.json`, `data/dialogue/neighborhood.json`, `tests/dialogue/test_content_puppy.gd`,
  `tests/dialogue/test_scene_dialogue.gd`, `docs/DECISIONS.md` (A-011)
- **Acceptance:**
  - WHEN `puppy.first_meeting` is walked with each of kneel / call / give space, for each temperament (curious, cautious, playful), the reaction text SHALL differ by temperament, `day1.met_puppy` SHALL be set, and the provisional effects SHALL apply. Every option SHALL end warmly. Effects are small and no option SHALL be best for every temperament.
  - WHEN it runs again after `day1.met_puppy`, it SHALL take a short repeat variant with no stat effects.
  - WHEN the real `house.tscn` / `neighborhood.tscn` is loaded with a fresh SceneRouter and UI, and the bowl or sign Interactable gets `dialogue_id = interaction_id` and `interact()`, the director SHALL run the data dialogue (not the placeholder `lines`), and the bowl run SHALL set `day1.fed_puppy`.
  - WHEN the same Interactable has no `dialogue_id` (as on `main`), its placeholder lines SHALL still play.
- **Tests:** a 3×3 first-meeting matrix with its flag and effects, the repeat variant, a check that no single option has the highest bond gain for all temperaments, plus real-scene tests for the bowl and sign (with and without `dialogue_id`), with fresh router and UI injected and GameState restored.
- **Status:** todo

### T8 — Lane notes and sync docs for the milestone
- **Goal:** Docs that the integrator, world-m1, opening-flow and npc-m2 can act on.
- **Depends on:** T1–T7
- **Files (expected):** `docs/lanes/dialogue.md`, `docs/technical-design.md` (§3 module rows), `docs/OPEN_QUESTIONS.md` (OQ-D8 note),
  `docs/DEV_STATUS.md`, `docs/workflow/lanes.md` (§10 dialogue API summary)
- **Acceptance:**
  - `docs/lanes/dialogue.md` SHALL list every dialogue id and where it is to be wired (world-m1: `house.food_bowl`, `neighborhood.sign`, `house.leash`, `house.toy_basket`, `house.bed`; opening-flow: `house.front_door.hint`, `puppy.first_meeting`), the flags the content sets, the data format summary, the npc-m2 extension point (`register_condition` / `register_effect`), Contract changes (T5), and assumptions.
  - `technical-design.md` §3 and `lanes.md` §10 SHALL have rows for the four new modules. `DEV_STATUS.md` SHALL show dialogue-m1 "in review" with what works and the test count. OQ-D8 SHALL note the art-lane handoff.
  - `docs/GAME_DESIGN.md` and `docs/specs/` SHALL be untouched (`git diff main --stat` shows neither).
- **Tests:** none (docs only). The full suite and boot smoke are re-run as a final check.
- **Status:** todo
