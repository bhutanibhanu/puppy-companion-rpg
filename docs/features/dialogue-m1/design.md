# dialogue-m1: data-driven branching dialogue

_Scope brief, 2026-11-09. Lane: dialogue. Branch `feat/dialogue-m1`._
_Specs: 01 §3 steps 4–7 and §4, 02 §3 and §12, 03 §8, 04 (all). Relevant: D-003, D-014, D-018,
D-025, D-027, A-005, A-008, OQ-D8, OQ-G9, OQ-G13, OQ-G14._

## 1. Goal

A handcrafted, data-driven dialogue system with branching and conditions. Dialogue is JSON in
`data/dialogue/`. A UI-free `DialogueRunner` walks it, with conditions on `GameState` and
effects on the puppy and on flags. A thin presenter node plugs it into the existing
`UI.set_dialogue_handler` seam. No LLM (04 §1). It ships the Day 1 home content: feeding
(required), the leash, optional play and rest, the front-door hint variants, and the first
puppy interaction.

## 2. Out of scope

- NPC actors, routines, proximity bubbles, NPC memory records (npc lane). This milestone only
  leaves an extension point for memory conditions (§4.4).
- The front-door gate itself and the opening sequence (opening-flow). Wiring new world
  Interactables (world-m1).
- Encounter logic, Q observe, Space actions (encounter lane).
- A real pixel font (OQ-D8). Fonts are assets, so the art lane owns them, and headless import
  hangs here (D-022). The dialogue box keeps its look in this milestone.
- Save files (A-004). Final wording and stat numbers (01 §8, 04 §5).

## 3. Data format (`data/dialogue/*.json`)

Every `.json` file in `data/dialogue/` is loaded in sorted filename order. One file per area:
`house.json`, `puppy.json`, `neighborhood.json`.

```json
{
  "_provisional": true,
  "_note": "Placeholder wording and stat numbers (01 §8, 04 §5).",
  "dialogues": [
    {
      "id": "house.food_bowl",
      "variants": [
        {"if": {"flag": "day1.fed_puppy"}, "start": "already_fed"}
      ],
      "start": "intro",
      "nodes": {
        "intro": {"text": "{puppy}'s bowl is empty.", "next": "ask"},
        "ask": {
          "text": "Fill it now?",
          "choices": [
            {"text": "Fill the bowl", "next": "fill"},
            {"text": "Not yet", "next": null}
          ]
        },
        "fill": {
          "text": "You pour in a scoop of kibble.",
          "effects": [{"set_flag": "day1.fed_puppy"}, {"stats": {"energy": 10, "bond": 2}}],
          "next": [
            {"if": {"temperament": "playful"}, "to": "fill_playful"},
            {"to": "fill_default"}
          ]
        }
      }
    }
  ]
}
```

- **Dialogue:** `id` (unique across all files), `start` (fallback start node), `nodes`, and
  optional `variants`.
- **Variants** are an ordered list of `{if, start}`. The **first match in authored order**
  wins, else `start`. The priority order lives in the data, not the code, so OQ-G9 can be
  settled by reordering data (03 §8: deterministic, with a fallback).
- **Node:** optional `speaker` (empty = no name row), optional `text` (a string, or an array
  shown as consecutive panels), optional `effects`, then either `choices` or `next`.
- **`next`:** a node id, `null` (end), or a list of `{if?, to}` where the first match wins
  (a conditional branch). A list with no match ends the dialogue.
- **Choice:** `text`, `next`, optional `if` (hidden when false), optional `effects`, optional
  `once: true` (hidden after being picked in this run, for optional questions that loop back
  to the menu, 04 §2).
- **Esc on a menu:** a node may set `cancel_next` (node id or `null`). Then Esc is allowed and
  goes there. Without it, Esc is ignored (UI's existing behaviour).
- **Text tokens:** `{puppy}` and `{player}` become the names in `GameState`. Nothing else is
  substituted.

## 4. Conditions and effects

### 4.1 Built-in conditions

| Form | True when |
|---|---|
| `{"flag": id}` / `{"flag": id, "is": value}` | `get_flag(id) == value` (default `true`; a missing flag is `null`) |
| `{"stat": name, "gte"/"gt"/"lte"/"lt": number}` | the puppy stat compares. One comparator per condition, names from `PuppyState.STATS`. |
| `{"temperament": id}` or `{"temperament": [ids]}` | the puppy's `temperament_id` matches |
| `{"all": [...]}`, `{"any": [...]}`, `{"not": cond}` | combinators |

Breed and fur are deliberately not conditions: they're cosmetic only (01 §2B).

### 4.2 Built-in effects

| Form | Does |
|---|---|
| `{"set_flag": id}` / `{"set_flag": id, "value": v}` | `GameState.set_flag(id, v)` (default `true`) |
| `{"stats": {name: delta, ...}}` | `GameState.puppy.apply(deltas)` (clamped, provisional numbers) |

Node effects apply when the node is entered. Choice effects apply when the choice is picked,
before moving on. Each applies once per entry: a node reached again in a loop applies again,
so loops shouldn't carry stat effects (the loader warns when it finds one).

### 4.3 State injection

The runner reads and writes through a `state` object with `get_flag`, `set_flag`, `puppy` and
`player`. By default that's the `GameState` autoload. Tests pass a fresh
`preload("res://scripts/core/game_state.gd").new()`, so the autoload is never touched.

### 4.4 Extension point for NPC memory (03 §8, npc-m2)

`DialogueRules` holds the condition and effect evaluators in one registry:
`register_condition(key, callable)` / `register_effect(key, callable)`. The npc lane adds
`{"npc": "emma", ...}` conditions and `{"npc_event": ...}` effects from `scripts/npc/`
without editing the runner. The loader validates against the registry, so an unknown key is an
error and not a silent `false`.

## 5. Modules (all in `scripts/dialogue/`, no `class_name`, D-017)

| File | Kind | Role |
|---|---|---|
| `dialogue_rules.gd` | RefCounted | Condition/effect registry plus the built-ins: `evaluate(cond, state) -> bool`, `apply(effect, state)`, `validate_condition(cond) -> PackedStringArray` (and one for effects). Pure, deterministic. |
| `dialogue_db.gd` | RefCounted | Loader (D-027). `static load_default()`, `static load_dir(path)`, `static load_files(paths)`, `get_errors()`, `has(id)`, `get_dialogue(id)`, `list_ids()`. It validates a whole dialogue before keeping it: an invalid dialogue is skipped as a whole (never half-loaded), and the rest still load. Errors name the file, the dialogue id and the node or choice. |
| `dialogue_runner.gd` | RefCounted | `start(id) -> bool` picks the variant. `current() -> Dictionary` returns `{speaker, text (PackedStringArray), choices [{text, index}], cancel_allowed}`, or `{}` once finished. `advance()` on a line node. `choose(visible_index)` on a choice node (-1 = cancel). `cancel()`, `is_finished()`, `get_dialogue_id()`, `get_trail()` (visited node ids, for tests and debug). No UI, no nodes. |
| `dialogue_director.gd` | Node | The presenter. On `_enter_tree` it registers `handle(dialogue_id, source)` with its `ui` (default the `UI` autoload). On `_exit_tree` it clears the handler if it's still its own. `handle` returns `false` for an unknown id (the placeholder lines play), else it runs the dialogue through `ui.say` / `ui.choose` and returns `true`. A re-entrant call while one runs: warning, returns `true`, does nothing. Injectable `ui`, `db` and `state`. |

**Presentation detail.** A node that has both text and choices shows its text as a line and
then opens the menu (`UI.choose` takes input before the open line). The presenter queues the
next line **before** dismissing the prompt line. The conversation then stays one UI dialogue
(one `dialogue_started` / `dialogue_ended` pair, and the lock is never dropped mid-talk). A
node with choices and no text keeps the previous line on screen. `dialogue_box.gd` and its
method set don't change.

## 6. Content (placeholder wording, provisional numbers)

| Id | Where | Content |
|---|---|---|
| `house.food_bowl` | world Interactable (exists) | Branching: fill now / not yet. Fill sets **`day1.fed_puppy`** and applies `{energy +10, bond +2}`, with a temperament-flavoured reaction line. Variant once fed. |
| `house.leash` | world-m1 adds the Interactable | Pick up the leash, which sets **`day1.has_leash`**. Variant once taken. Wording avoids settling OQ-G14 (carried or clipped on). |
| `house.toy_basket` | world-m1 | Optional (04 §4): play tug / roll a ball / leave it. Small `bond +`, `energy -`, temperament reaction. |
| `house.bed` | world-m1 | Optional: let the puppy rest (`energy +`, `stress -`), or not. |
| `house.front_door.hint` | opening-flow gate (A-008) | Variants by what's missing: both / food / leash, with a fallback line. A puppy-name cue. Wording is a draft for OQ-G13. |
| `puppy.first_meeting` | opening-flow (01 §3 step 5) | Kneel and offer a hand / call the puppy over / give it space, with a reaction per temperament (curious, cautious, playful). Small provisional `bond` / `stress` effects. Sets `day1.met_puppy`. |
| `neighborhood.sign` | world Interactable (exists) | A short line, to show the handler outdoors. |

Flag ids `day1.fed_puppy` and `day1.has_leash` are the A-008 seam and stay exactly as named.
All ids are listed in `docs/lanes/dialogue.md` for world-m1 and opening-flow.

## 7. Cross-lane seams

**Owner decisions 2026-11-09:** design approved. Seam 1: yes, the additive `main.gd` change.
Seam 2: option (a), tests only, and world-m1 wires `dialogue_id`.

1. **Registering the handler at boot.** Nothing that boots is owned by this lane, and there
   can't be a fifth autoload (D-004). Proposal: an additive contract change to `main.gd`
   `_ready()` (the opening lane's body, not started yet). Preload `DialogueDirector`, add it as
   a child of Main before `go_to`, plus a `get_dialogue_director()` getter. The director clears
   the handler when Main leaves the tree, so `test_ui_queue`'s idle-autoload test still holds.
   One test is added to `tests/core/test_main_boot.gd`. Listed under Contract changes.
2. **The bowl and sign have no `dialogue_id` on `main`.** `UI.play_dialogue` asks the handler
   only when `dialogue_id` is set, so today the handler never sees them. world-m1 is already
   told to set `dialogue_id = interaction_id`. Options:
   - **(a) Recommended:** no cross-lane edit. Tests prove the bowl and sign talk through the
     handler by loading the real house and neighborhood scenes and setting `dialogue_id` on
     the instanced nodes. In play, they switch over when world-m1 merges. Request recorded in
     `docs/lanes/dialogue.md`.
   - (b) Set `dialogue_id` on the two nodes in `house.tscn` / `neighborhood.tscn` (world's
     scenes) and update `test_interactable.gd`'s "no dialogue_id" assertion. Visible in play
     now, but it edits another lane's scene while world-m1 may be editing the same files.
   - (c) Change `UI.play_dialogue` to ask the handler with `fallback_id` when `dialogue_id`
     is empty. That changes the meaning of an existing contract and breaks a core test
     assertion, so it isn't recommended.

## 8. Decisions and questions to record

- **D-030** Dialogue data model (§3–4): JSON graphs, data-ordered variants, a rules registry,
  a UI-free runner, and a director on the seam. Status `planned (dialogue-m1)`.
- **D-031** Handler registration via a Main child (seam 1), if approved.
- **A-009** Placeholder dialogue wording and stat effects are dev drafts (01 §8, 04 §5):
  feeding `{energy +10, bond +2}`, play, rest and first-meeting numbers.
- **A-010** Variant priority = authored order per dialogue until OQ-G9 is answered.
- **A-011** `day1.met_puppy` flag set by the first puppy interaction (new, for opening-flow and
  the day's end, OQ-G4). Not a gate.
- **OQ-D8** stays open, handed to the art lane, with a note that the dialogue box is ready for
  a font swap.
- **OQ-G13** gets a pointer to the drafted hint variants.

## 9. Acceptance (done when)

- Runner unit tests: line and choice flow, conditional `next`, hidden `if` choices, `once`
  choices, Esc / `cancel_next`, variant selection order, node and choice effects (flags and
  clamped stats), `{puppy}` / `{player}` tokens, a finished state, and a fresh state object.
- Loader tests (fixtures in `tests/fixtures/dialogue/`): valid files load; each invalid case
  (bad JSON, duplicate id, missing start, dangling `next`, unknown condition or effect key,
  bad stat name, empty choices) is reported in `get_errors()` naming file and id, the bad
  dialogue is skipped whole, and the others still load. A registered custom condition
  validates and evaluates.
- Director tests with a fresh UI and state: an unknown id returns `false` (placeholder plays),
  and a known id plays through `say` / `choose` and returns `true`. A whole branching
  conversation is driven through `handle_action`, with exactly one `dialogue_started` /
  `dialogue_ended` pair and no input lock left. Re-entry is ignored.
- Content tests: `data/dialogue/` loads with zero errors. The food bowl sets
  `day1.fed_puppy`, the leash sets `day1.has_leash`, the door hint picks the right variant for
  each of the three missing states, and the first meeting differs by temperament.
- The real house and neighborhood scenes: the bowl and sign talk through the director (seam 2).
- Docs: `docs/lanes/dialogue.md` (ids, requests, contract changes), DECISIONS / OPEN_QUESTIONS
  rows, DEV_STATUS before ship, and the `technical-design.md` §3 rows for the new modules.
- Suite and boot smoke green (zero `ERROR` lines).
