# Decisions — technical decisions and rationale

_Last updated: 2026-11-05_

Technical decisions development may make on its own (01 §8 "may decide independently"),
deviations from specs, and reversible assumptions. Gameplay requirements live in
[`GAME_DESIGN.md`](GAME_DESIGN.md), and unresolved items in [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md).

**Status values:** `active` = on `main` and in force · `planned` = agreed, being built on a
feature branch, not on `main` yet · `superseded` = replaced (points to its successor).

## Technical decisions

| ID | Date | Decision | Rationale | Source | Status |
|----|------|----------|-----------|--------|--------|
| D-001 | 2026-11-05 | **Godot 4.7.2 stable, GDScript only** (static typing where practical). | Built for 2D (TileMapLayer, AnimationPlayer, text scenes), one-click web/desktop export, lowest complexity for a solo student, and the handoff's stated preference. C# can't export to web in Godot 4. Phaser + TS: no editor, so tilemaps/animation/UI are hand-rolled. Unity 2D: heavier, slower iteration, weaker web builds. | 01 §6 Task A; foundation design §3 | active |
| D-002 | 2026-11-05 | **Pure grid movement, no physics.** Actors are `Node2D`s tweened cell to cell (~0.15 s). Collision = `WorldGrid.is_blocked(cell)` (solid tile or occupied). | Matches the Pokémon-style feel (01 §2D) and makes spec 02 distance zones exact and testable. | 01 §2D; 02 §5 | planned (foundation) |
| D-003 | 2026-11-05 | **JSON content data** in `data/`, loaded by small validated loaders. | Diffable, writer-friendly, and content can be added without code changes (01 §6 Task E). | 01 §6 Task E | planned (foundation) |
| D-004 | 2026-11-05 | **Exactly four autoloads:** `Events`, `GameState`, `SceneRouter`, `UI`. Spec 03 §11's NPC Memory / World State / Interaction / Save "managers" are **not** autoloads. Their state lives in `GameState`, and their logic in lane modules. A config test enforces it. | Lanes never edit `project.godot` (it merges badly). Keeps 03 §11 "modular without overengineering". | 03 §11; foundation amendment A1 | planned (foundation) |
| D-005 | 2026-11-05 | **Lanes + worktree per milestone.** Each milestone is a `/pipeline` feature on `feat/<slug>` in its own worktree, with one commit per approved task. Lanes start after the foundation merges to `main`. | Parallel work without `project.godot`/`.tscn` merge fights. Every task is a reviewed rollback point. | foundation design §4 | active |
| D-006 | 2026-11-05 | **Visual base:** 480×270 viewport, integer scaling (window 1440×810), nearest filtering, 2D pixel snapping, 16×16 tiles, 16×32 humans, 16×16 dogs. | Classic RPG readability, crisp pixels at 1080p (4×), and matches free 16px asset packs. | 01 §6 Task C; foundation design §2 | planned (foundation) |
| D-007 | 2026-11-05 | **Renderer: GL Compatibility.** | Web export requires it, and web is a stated target. | foundation T1 | planned (foundation) |
| D-008 | 2026-11-05 | **Foundation T1 ships an empty `scenes/main/main.tscn`** and sets `run/main_scene`. T12 fills the scene in. | With no main scene, `godot --headless --quit` errors and hangs, so the boot check can't pass. This also spares T12 a `project.godot` edit (see D-004). | foundation T1 blocker | planned (foundation) |
| D-009 | 2026-11-05 | **GitHub private repo** `bhutanibhanu/puppy-companion-rpg` as `origin`. `main` is what the design conversation reads. Feature work reaches it when the owner merges. | Syncs development with the separate design conversation, provides backup and reviewable history. Resolves the "GitHub vs local merges" question. | owner request | active |
| D-010 | 2026-11-05 | **Four sync docs** replace the planned single decision log: `GAME_DESIGN.md`, `DEV_STATUS.md`, `OPEN_QUESTIONS.md`, `DECISIONS.md`. `docs/decision-log.md` is a pointer, because specs 01–03 cite it and are do-not-edit. Upkeep rules are in `CLAUDE.md`. | One place per kind of information, readable by the design conversation. | owner request | active |
| D-011 | 2026-11-05 | **gitleaks pre-commit hook** in `.githooks/`, enabled with `git config core.hooksPath .githooks` (shared by all worktrees of a clone). Secret patterns are also in `.gitignore`. | Mechanical guard against committing credentials. No reliance on memory. | owner request | active |
| D-012 | 2026-11-05 | **Spec 03 contract reservations in the foundation** (slots only, no NPC logic): `GameState.npcs` (npc_id → memory record) and `GameState.world_phase` (default `FIRST_EXIT`), both serialized. `Events.world_phase_changed` and `Events.npc_event_recorded`. `GridMover.try_step(dir)`, which is code-drivable and ignores player input locks. Generic leader/follower trail-follow. Interactable that follows a moving owner. `UI.bubble` that tracks its node and doesn't block. | Freezes the contracts spec 03 needs before lanes start, so the npc lane builds additively. Blocked steps only turn the mover, which gives the "pause/retry, never push" behavior. The existing `record_encounter` double-record refusal covers "no stat farming". | 03 §4, §6, §7, §12; foundation amendments A2–A5 | planned (foundation) |
| D-013 | 2026-11-05 | **Debug default player name "Sam"** (not "Alex"). | Spec 03 adds a pedestrian NPC named Alex. | 03 §2; foundation amendment A6 | planned (foundation) |
| D-014 | 2026-11-05 | **Deterministic core logic** (no RNG in core). Gameplay logic in `RefCounted` classes testable headless. Nodes stay thin. | Spec 02 §11 prefers deterministic, testable outcomes, and 02 §14 requires branches testable without replays. | 02 §11, §14; foundation design §2 | planned (foundation) |
| D-015 | 2026-11-05 | **Dependency-free headless test runner** `tests/run_tests.gd` discovering `tests/**/test_*.gd`. No test addon. | No plugin to install in every worktree. Runs in CI later. | foundation design §4 | planned (foundation) |
| D-016 | 2026-11-05 | **New `npc` lane** owns `scripts/npc/` and `data/npcs/` (routines, memory, interaction). It runs after `dialogue-m1` and before `encounter-emma-cooper`. | Spec 03 needs a single owner. Emma's repeat encounter depends on memory + routines. | 03 §13; foundation amendment A9 | planned (foundation) |
| D-017 | 2026-11-05 | **No `class_name` for scripts that other scripts or tests reference.** Reference by path: `const PuppyState := preload("res://scripts/core/puppy_state.gd")`. A script that needs its own type uses `const Self := preload("<its own path>")`. | Global class names resolve through `.godot/global_script_class_cache.cfg`, which only the editor (or an import pass) writes, and `.godot/` is gitignored. Verified in T3 on a fresh copy with no `.godot/`: `-s tests/run_tests.gd` failed with `Identifier "ProbeThing" not declared`, and `--headless --import` hung here (timeout). The preload version passes. Tests must pass from a fresh clone. | foundation T3 | planned (foundation) |

## Assumptions (reversible)

| ID | Date | Assumption | Revisit when |
|----|------|------------|--------------|
| A-001 | 2026-11-05 | The foundation declares `world_phase_changed` / `npc_event_recorded` but never emits them. The npc lane adds the setters that emit. | npc lane starts. |
| A-002 | 2026-11-05 | All numbers in `data/balance/*.json` (stat start values, bounds, leash length) are placeholders, marked provisional in the file. | Design team supplies balance values. |
| A-003 | 2026-11-05 | Spec 02 zone distances (5+ / 3–4 / 1–2 tiles) are tuning starting points. `WorldGrid` offers both Manhattan and Chebyshev distance. The encounter lane picks one (OQ-D1). | encounter-emma-cooper milestone. |
| A-004 | 2026-11-05 | No save files in the foundation. `GameState.to_dict()/from_dict()` is the save hook. | Spec 03 milestone 2 (persistent memory needs save/load, see OQ-G6). |
| A-005 | 2026-11-05 | Placeholder dialogue/content is handcrafted JSON. No AI dialogue integration is designed for yet beyond keeping presentation and logic separate. | Design team decides on AI dialogue (OQ-G2). |
