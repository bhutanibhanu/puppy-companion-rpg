# Lane notes: dialogue

_Lane: dialogue. Milestone: dialogue-m1 (`feat/dialogue-m1`). Running notes for the
integrator and the next milestone's chat. Append, don't rewrite (`docs/workflow/lanes.md` §7)._

Design: [`docs/features/dialogue-m1/design.md`](../features/dialogue-m1/design.md). Data model
and module split: **D-030** in [`docs/DECISIONS.md`](../DECISIONS.md) (`planned (dialogue-m1)`).

## Assumptions

- D-030: dialogue data model (JSON graphs in `data/dialogue/`, data-ordered variants, the
  `DialogueRules` registry, UI-free runner, director on the `UI.set_dialogue_handler` seam).
- _More to come from later dialogue-m1 tasks (A-009, A-010, A-011)._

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

_Dialogue ids, the flags they set, and where each is to be wired: to be filled by later
dialogue-m1 tasks._
