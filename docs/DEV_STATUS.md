# Dev status

_Last updated: 2026-11-05 · Reflects `main` unless a row says otherwise_

## Summary

- **On `main`:** design specs 01–03, the four sync docs, repo rules (`CLAUDE.md`), and the
  secret-scan hook. **No game code yet.**
- **In progress:** the `foundation` milestone on branch `feat/foundation`. That's the shared
  Godot project, core contracts, graybox, and tests every later lane builds on. It isn't
  merged, so nothing below under "Architecture" is on `main` yet.
- **Playable build:** none yet. The first one is the foundation graybox (house ↔ neighborhood).

## Milestones

| Milestone | Branch | Status | Notes |
|-----------|--------|--------|-------|
| foundation | `feat/foundation` | building, task 1 of 14 | Plan amended for spec 03 contract reservations (DECISIONS D-012). T1 was blocked on headless boot. Resolved by D-008. |
| world-m1, puppy-m1, dialogue-m1 | — | not started | Start in parallel after foundation merges. |
| npc (spec 03 milestones 1–2) | — | not started | After dialogue-m1 (D-016). |
| encounter-emma-cooper | — | not started | After puppy + dialogue + npc. |
| opening-flow, art-pass-1 | — | not started | |
| day-flow integration → exports → playtest | — | not started | |

## Current functionality

None playable on `main`.

## Architecture (planned in foundation, not on `main` yet)

- **Engine:** Godot 4.7.2, GDScript, GL Compatibility renderer (D-001, D-007).
- **Autoloads (only these four, D-004):** `Events` (signal bus), `GameState` (player profile,
  puppy state, flags, encounter records, NPC memory slot, world phase, input-lock stack,
  serialization), `SceneRouter` (scene registry, fades, spawn points), `UI` (facade:
  `say`, `choose`, `bubble`, `toast`).
- **Core logic (`scripts/core/`, headless-testable `RefCounted`):** `PuppyState`,
  `PlayerProfile`, `ContentDB` (JSON loader + validation), `WorldGrid` (16px cells,
  solidity, occupancy, distance helpers), `GridMover` (code-drivable steps), trail-follow
  (leader/follower), `Interactable`.
- **Content (`data/`):** breeds, fur colors, temperaments, player presets, provisional balance.
- **Scenes:** `house` and `neighborhood` graybox maps from generated placeholder tiles.

## Tests

None yet on `main`. Planned (foundation):
- `godot --headless --path . -s tests/run_tests.gd` (full suite, exits non-zero on failure)
- `godot --headless --path . --quit-after 300` (boot smoke)

## How to run

Not runnable yet. Instructions arrive with the foundation milestone (README).

## Known placeholders

All art is placeholder. All balance numbers are provisional (A-002).
