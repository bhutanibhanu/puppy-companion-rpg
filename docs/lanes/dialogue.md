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
- _More to come from later dialogue-m1 tasks (A-010, A-011)._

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

_To be filled by later dialogue-m1 tasks._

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
