# Lane notes: dialogue

_Lane: dialogue. Milestone: dialogue-m1 (merged to `main` in PR #2, 2026-11-10). Running notes for the
integrator and the next milestone's chat. Append, don't rewrite (`docs/workflow/lanes.md` §7)._

Design: [`docs/features/dialogue-m1/design.md`](../features/dialogue-m1/design.md). Data model
and module split: **D-030** in [`docs/DECISIONS.md`](../DECISIONS.md) (`active` since the PR #2 merge).

## Assumptions

- D-030: dialogue data model (JSON graphs in `data/dialogue/`, data-ordered variants, the
  `DialogueRules` registry, UI-free runner, director on the `UI.set_dialogue_handler` seam).
- A-009 (T6): home dialogue wording and stat effects are provisional dev drafts; rewards are
  guarded by `day1.*` flag variants so they apply once.
- A-010 (T3): variant priority is authored order per dialogue (first matching `variants`
  entry wins, else `start`) until OQ-G9 is answered. Reordering data changes it, not code.
- A-011 (T7): `puppy.first_meeting` sets `day1.met_puppy` on every option. Not a gate. Effects
  are small and balanced so no option is best for every temperament.
- D-031 (T5): Main installs the director (see Contract changes).
- OQ-D8 (font): left to the art lane. `dialogue_box.gd` and its scene are unchanged in
  dialogue-m1, so a font swap is a theme or `font` override in `scenes/ui/dialogue_box.tscn`
  with no API change.

## Data format (summary)

Full contract: the header of `scripts/dialogue/dialogue_db.gd` and design §3–4. Every `.json`
in `data/dialogue/` loads in sorted order. `{"dialogues": [{id, start, nodes, variants?}]}`.
A node has an optional `speaker`, `text` (a string or a list of panels) and `effects`, then
`choices` or `next`. `next` is a node id, `null` (end), or `[{if?, to}]` (the first match wins).
A choice has `text`, `next`, and optional `if`, `effects` and `once`. `cancel_next` on a menu
enables Esc. `{puppy}` / `{player}` are substituted. Keys starting with `_` are comments.
An invalid dialogue is skipped whole and reported in `get_errors()` (D-027).

## Extension point for npc-m2 (memory-aware dialogue, 03 §8)

Don't edit the runner. In `scripts/npc/`, build a `DialogueRules`, register your forms on it,
and load the DB with those rules: `rules.register_condition("npc", evaluator, validator)`,
`rules.register_effect("npc_event", applier, validator)`, then
`DialogueDB.load_default(rules)`. Evaluators get `(cond, state)` and return a bool. Appliers get
`(effect, state)` and return the changes. Validators return a `PackedStringArray` of problems.
Built-in keys can't be overridden. The DB validates against its rules, so an `npc` condition in
the data is an error until the form is registered. Hand that DB to the director before its
first conversation: assign `Main.get_dialogue_director().db` (the director loads its own DB
lazily only while `db` is null). Then author per-NPC variants
(`{"if": {"npc": "emma", ...}, "start": "..."}`) in the order OQ-G9 settles. If you need a
nicer hook (for example a `DialogueDirector.rules` export), add it through lanes.md §6.

## Contract changes

- **`scripts/core/main.gd` (T5, D-031, owner-approved 2026-11-09, additive).**
  - API added: `const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")`,
    `get_dialogue_director() -> DialogueDirector` (null before `_ready()`), and the helper
    `_install_dialogue()` (idempotent), which adds a `DialogueDirector` child named
    `"DialogueDirector"` with default injections (UI and GameState autoloads, lazy DB). `_ready()`
    calls it after the debug overlay and before the first `go_to`. Nothing existing was renamed,
    removed or changed in meaning.
  - Why: the director must register `UI.set_dialogue_handler` in the real game, nothing the
    dialogue lane owns runs at boot, and a fifth autoload is ruled out (D-004). The director
    clears the handler when Main leaves the tree, so the `UI` autoload is idle again after Main
    is freed (`test_ui_queue`'s idle-autoload test still holds).
  - Affected lanes: **opening** (owns `_ready()`): keep calling `_install_dialogue()` before
    the first dialogue can play when replacing the quick-start body. **integrator**:
    `tests/core/test_main_boot.gd` gained `test_main_installs_the_dialogue_director_while_it_lives`;
    `docs/workflow/lanes.md` §10 (Main row, new Dialogue subsection) and `technical-design.md` §3
    rows were updated.

## Requests to other lanes

- **world-m1:** set `dialogue_id = interaction_id` on the existing `house.food_bowl` and
  `neighborhood.sign` Interactables (`house.tscn`, `neighborhood.tscn`), and add Interactables
  for `house.leash`, `house.toy_basket` and `house.bed` with `dialogue_id` set to those ids.
  Then `tests/core/test_interactable.gd`'s "no dialogue id yet" assertion needs updating.
  `tests/dialogue/test_scene_dialogue.gd` already proves the bowl and sign talk through the
  director once the id is set (design §7 seam 2, option a).
- **opening-flow:** at the front-door gate, play `house.front_door.hint` (for example
  `UI.play_dialogue("house.front_door.hint", "", PackedStringArray(["Not quite ready to head
  out yet."]))`) instead of `go_to` while `day1.fed_puppy` or `day1.has_leash` is missing
  (A-008). Always pass non-empty fallback `lines`: if the id is missing or its dialogue failed
  validation, the director returns false and `UI.play_dialogue` plays those lines (empty
  `lines` show nothing). Play `puppy.first_meeting` for the first puppy interaction during the
  arrival (01 §3 step 5), the same way; it sets `day1.met_puppy` (A-011). Keep calling
  `Main._install_dialogue()` before the first dialogue can play when replacing Main's
  quick-start body (D-031).

## Follow-ups (QA round 1, non-blocking)

Both reviewers said SHIP. Points to pick up in a later dialogue milestone or npc-m2:

- **Interrupted effects: effects apply on entering a node**, before its line is read (design
  §4.2). If a conversation is interrupted mid-line, the node's flags and stats already apply. For
  example, the bowl's `fill` node sets `day1.fed_puppy` as "You pour in a scoop..." appears.
  Keep this in mind for every new dialogue (npc-m2, encounter, opening-flow). Where an
  interruption must not count, put the effect on the choice, which applies only when the choice
  is picked. Or change the runner to apply on leaving the node, as a deliberate design change
  with tests.
- **Handler ownership** is tracked through UI meta `dialogue_director`, because `ui.gd` has no
  handler getter. Any other code that calls `UI.set_dialogue_handler` after the director would
  be cleared when the director exits. A `get_dialogue_handler()` on `ui.gd` (§6) would make
  this exact.
- **`ui.choose()` returning -1 at once** (another choice already open) is treated as a cancel.
  The director could check `is_choice_open()` first.
- **One-frame tail:** after a conversation ends on a dismissed line, the director stays
  `running` for one process frame, so a `handle()` call in that exact frame is dropped with a
  warning.
- **Freed in the frame a menu opens:** if the director is freed in that frame, the menu stays
  open (and holds the choice lock) until the player picks. Nothing applies.
- **Exports:** `DialogueDB.load_dir` lists `res://data/dialogue/` with `DirAccess`. At the
  exports milestone, check that the listing works in a packed build and that `*.json` is in
  the export filter.
- **Temperament ids** are validated only as non-empty strings, so a typo silently falls to
  the default reaction. A content test could cross-check them against `temperaments.json`.
- **Director coverage to add:** multi-panel text before a menu, a menu leading straight to
  another menu with text, the director freed mid-line, `choose()` returning -1 at once, an id
  skipped by validation (expect `false`), a custom condition run end to end, and real
  `InputEvent`s through `ui._input`.
- **Long-name readability:** the panel-length tests count authored characters, but `{puppy}` and
  `{player}` expand at run time and the box shows at most three wrapped lines. Check the longest
  allowed puppy and player names against every line that uses a token (a content test, or a
  movie-mode capture), together with the font pick (OQ-D8).

## Ids

Dialogue ids, the flags they set, and who wires each. Wire one by setting the Interactable's
`dialogue_id` (or, for the door gate, asking the director to play it). Wording and stat numbers
are provisional dev drafts (A-009, OQ-G13).

`data/dialogue/house.json` (T6):

| Id | Wired by | Sets | Notes |
|---|---|---|---|
| `house.food_bowl` | world-m1 (the bowl Interactable exists, it needs `dialogue_id`) | `day1.fed_puppy` (A-008 gate flag) | Fill / not yet (Esc = not yet). Fill applies `{energy +10, bond +2}` once; later runs take the already-fed variant. |
| `house.leash` | world-m1 (adds the leash Interactable) | `day1.has_leash` (A-008 gate flag) | No stats. Later runs take the already-have-it variant. Wording leaves OQ-G14 open. |
| `house.toy_basket` | world-m1 (adds the Interactable) | `day1.played_with_puppy` (dialogue-owned, not a gate) | Optional: tug `{bond +3, energy -8}` / ball `{bond +2, energy -6, stress -2}` / leave it (Esc = leave). Later runs take a no-effects variant. |
| `house.bed` | world-m1 (adds the Interactable) | `day1.puppy_rested` (dialogue-owned, not a gate) | Optional: nap `{energy +15, stress -5}` / not now (Esc = not now). Later runs take a no-effects variant. |
| `house.front_door.hint` | opening-flow (front-door gate, A-008) | nothing | Variants in order: both missing, food missing, leash missing; `start` = an all-set line, which plays only if something calls it with both flags set. |

`data/dialogue/puppy.json` (T7):

| Id | Wired by | Sets | Notes |
|---|---|---|---|
| `puppy.first_meeting` | opening-flow (the puppy's interaction during the arrival, 01 §3 step 5) | `day1.met_puppy` (A-011, dialogue-owned, not a gate) | Kneel / call / give space, no Esc (the opening moment; every option is kind). Each option sets the flag; the small stat effect sits on the temperament reaction, so each option is the biggest bond gain for one temperament (A-011). Later runs take a one-line variant with no effects. |

`data/dialogue/neighborhood.json` (T7):

| Id | Wired by | Sets | Notes |
|---|---|---|---|
| `neighborhood.sign` | world-m1 (the sign Interactable exists, it needs `dialogue_id`) | nothing | Two narration lines, no effects. Names no street or park. |

## Flag semantics (post-merge, 2026-11-10)

- **`day1.has_leash` means "the player collected the leash today",** and nothing more. It is a
  Day 1 story and gate flag (A-008, owner clarification 2026-11-10). It is **not** "the puppy is on
  the leash". A future attached or leashed state (OQ-G14, for example `is_leashed`) is separate
  state, owned by whichever lane builds leash attachment (puppy or encounter). Don't reuse,
  rename or derive it from `day1.has_leash`, and don't make `house.leash` set it. If the design
  team decides collecting attaches the leash at once, the attaching lane sets its own state next
  to the flag. The flag keeps its meaning.
