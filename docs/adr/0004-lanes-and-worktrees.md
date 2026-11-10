# ADR-0004: Lane ownership, a worktree per milestone, and four fixed autoloads
- **Status:** Accepted
- **Date:** 2026-11-05
- **Deciders:** Ray (owner), Claude (dev)
- **Related:** ADR-0000, ADR-0003, D-004, D-005, D-009, D-010, D-016
## Context
One developer runs several Claude chats in parallel (world, puppy, dialogue, then npc,
encounter, opening, art), each starting with no memory. Without a shared spine and clear
ownership, each chat would invent its own player, grid and UI. Godot's `project.godot` and
`.tscn` files merge badly, so two lanes touching the same project file means conflicts.

Spec 03 §11 suggests several "managers" (NPC memory, world state, interaction, save). In
Godot those would usually become autoloads, and every autoload is a `project.godot` edit.

The design team works in a separate conversation and reads the project through GitHub `main`.
Spec 03 also adds a body of work (routines, memory, NPC interaction) that has no owner among
the original lanes.
## Decision
We chose to split work into lanes with owned paths, run each milestone as a `/pipeline`
feature on `feat/<slug>` in its own git worktree (one reviewed commit per task, merged to
`main` by the owner on the private GitHub repo), freeze the autoloads at exactly four
(`Events`, `GameState`, `SceneRouter`, `UI`, enforced by a config test), and add an `npc`
lane for spec 03 that starts after `dialogue-m1`.
## Alternatives considered
- **One branch, sequential work** — rejected because it can't meet early December with one
  developer. Parallel lanes are the throughput lever.
- **Shared branch with parallel chats** — rejected because chats would overwrite each other's
  uncommitted work and collide on `project.godot` / `.tscn` files.
- **An autoload per spec 03 manager** — rejected because every addition edits
  `project.godot`. Manager state fits in `GameState` slots (`npcs`, `world_phase`), and logic
  fits in lane modules (03 §11 "modular without overengineering").
- **Local-only merges, no remote** — rejected because the design conversation needs to read
  current `main`, and the owner wanted backup and reviewable history (D-009).
- **Folding spec 03 into the encounter lane** — rejected because routines and memory are a
  prerequisite for Emma's repeat encounter and big enough to need their own owner (D-016).
## Consequences
**Positive:**
- Lanes rarely touch the same files. Core changes are additive and go through a
  contract-change protocol (`docs/workflow/lanes.md`).
- Every task is a reviewed rollback point. Every milestone is a PR the owner merges.
- No lane ever needs to edit `project.godot`. Settings, inputs and autoloads are fixed, and
  the suite fails if one is added.
- Four sync docs on `main` (`GAME_DESIGN`, `DECISIONS`, `OPEN_QUESTIONS`, `DEV_STATUS`)
  give the design conversation one place per kind of information (D-010).

**Negative / costs:**
- The spine had to be built first and guess the contracts lanes need. Wrong guesses cost
  contract-change rounds.
- Review is a bottleneck with up to three lanes plus per-task approvals (design §5 risk 2).
- Each worktree is a separate checkout, and tooling (Godot, hooks) must work in all of them.
  `core.hooksPath` is per clone (D-011).

**Neutral / things to watch:**
- At most three lanes at once.
- Spec 03 M3 (Emma integration) depends on the encounter system, so the npc lane is split
  around `encounter-emma-cooper` (`docs/mvp-plan.md`).
- Decision rows for lane work stay `planned` until merged to `main`.
## References
- docs/features/foundation/design.md §3, §4, §5
- docs/specs/03-npc-memory-routines.md §11, §13
- CLAUDE.md ("Sync docs", "Git and GitHub")
- tests/core/test_project_config.gd (`test_autoloads_are_exactly_the_four_in_order`)
- docs/DECISIONS.md D-004, D-005, D-009, D-010, D-016
