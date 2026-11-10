# Lane notes: dialogue

_Lane: dialogue. Milestone: dialogue-m1 (`feat/dialogue-m1`). Running notes for the
integrator and the next milestone's chat. Append, don't rewrite (`docs/workflow/lanes.md` §7)._

Design: [`docs/features/dialogue-m1/design.md`](../features/dialogue-m1/design.md). Data model
and module split: **D-030** in [`docs/DECISIONS.md`](../DECISIONS.md) (`planned (dialogue-m1)`).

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
  `UI.play_dialogue("house.front_door.hint", "", PackedStringArray(), "", null)`) instead of
  `go_to` while `day1.fed_puppy` or `day1.has_leash` is missing (A-008). Play
  `puppy.first_meeting` for the first puppy interaction during the arrival (01 §3 step 5), the
  same way; it sets `day1.met_puppy` (A-011). Keep calling `Main._install_dialogue()` before
  the first dialogue can play when replacing Main's quick-start body (D-031).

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
