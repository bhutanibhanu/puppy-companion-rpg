# QA: npc-m1

Newest round on top. Both reviewers run every round: a Sonnet verifier subagent and Codex
(`codex exec -m gpt-6-sol`, CLAUDE.md "QA reviewers").

## Round 1 (2026-11-10, at `16f05e5`): verifier SHIP, Codex NO_SHIP

### Codex

#### Blockers
- **Rollback can finish before Emma is back on the grid.** `scripts/npc/npc_actor.gd:146-149`
  defers re-registration, but `scripts/core/scene_router.gd:298-302` clears the fade and releases
  input as soon as the failed swap returns. Restore NPC occupancy before the transition
  completes; this is a required rollback guarantee.

#### Non-blocking issues
- The design still describes a per-waypoint cell fallback (`docs/features/npc-m1/design.md`,
  "Waypoints resolve marker-first"), while the implementation uses the later approved map-wide
  marker rule (`scripts/npc/npc_db.gd:219-233`). Update the design to reflect that clarification.
- The handoff's diff inventory omits `handoff.md` itself and reports 42 files; the actual diff has
  43 (`docs/features/npc-m1/handoff.md:10-36`). Its behavior claims otherwise match the reviewed
  code and tests.

#### Suggested tests
- Assert that immediately after a failed `go_to()` returns, Emma occupies a grid cell and input
  cannot resume before restoration. The current rollback tests wait for her to be placed.
- Test Emma's route against the final world-m1 marker map before integration; the current
  real-map tests exercise graybox fallbacks.

#### Verdict
NO_SHIP

#### Reasoning
The implementation largely matches the approved behavior, and the tests exercise observable
movement, interaction, spawning, and cleanup; the full headless suite passed 530 tests with no
failures. The rollback timing gap leaves an explicit design guarantee unmet, so it needs a fix and
a test before ship.

### Verifier

#### Blockers
- None. The full diff was reviewed against merge-base `6a83879`, together with the touched core
  code. The suite was re-run and gave 530 passed, 0 failed.
- No ADR violations (0001–0004).
- Conventions hold:
  - no `class_name` and no RNG in `scripts/npc/`
  - `project.godot` and the world, maps and dialogue paths are untouched
  - the four autoloads are unchanged
  - loaders validate first
  - test awaits are budgeted, with a fresh UI and router and GameState restored
- Ownership: only npc-lane paths, plus D-034 and the sync docs.
- No security or data-handling risk.

#### Non-blocking issues
- `blocked_retries = 2` means 2 failed attempts (one real retry) before a re-plan. The handoff and
  design say "retries, twice". The docs should say "failures before re-plan".
- The `scene_router.gd` header still calls OQ-D13 an open limit, while lanes.md §10 was updated.
  Flag it in the PR body for the integrator.
- DEV_STATUS says "PR open" before `/ship`. Confirm the wording at ship time.
- `NpcDirector` doesn't forward `get_db().get_errors()`. A broken `data/npcs/*.json` shows only as
  `push_error` and an empty NPC list.
- The facing-name map is duplicated in `NpcRoutine.FACE_DIRS`, `NpcDirector.FACINGS` and
  `NpcDB.FACINGS`, which is a small drift risk.
- `NpcDB._is_int` accepts huge integral floats (`1e30`). It's harmless for shipped data.
- The T9 feel (8 s cooldown, 6 s notice cap) isn't automated (A-016 provisional). This is already
  in the handoff.

#### Coverage gaps
- The production `ui == null` path (bubble via the `UI` autoload) is never exercised.
- No test uses a real `DogController` puppy as the blocker (the T9 case).
- No test covers a one-cell corridor with the player blocking, or two NPCs head-on. This matters
  from npc-m3 on.
- The puppy/director event ordering on arrival isn't tested.
- A partial marker contract (for example only `waypoint:porch_plants` on the map) and
  non-4-connected markers aren't tested. Reachability isn't checked in code, so an unreachable
  waypoint would cycle STUCK skips with no error.
- No test runs a large `dt` through the actor across notice, interact and return.
- No test frees the world while a dialogue with Emma is running. That's probably unreachable,
  because the locks stop doors firing.

#### Verdict
SHIP

### Decision (milestone mode)

The Codex blocker is inside the lane's scope and needs no design decision. It goes into fix
round 1 as F1:
- In the normal case (last cell free), re-register synchronously on re-entry.
- Defer only the fallback (cell taken) until after the router re-places the player.
- Test that occupancy holds right after a failed `go_to()` returns.

Cheap non-blocking items go into F2:
- the design wording for the map-wide marker rule
- the handoff file count and the retry wording
- the director forwarding DB errors
- a real-`DogController` blocker regression test for the T9 case
- an "unreachable waypoint" director warning, since reachability isn't validated

Deferred to npc-m2 or later (lane notes):
- the facing-map duplication
- the `_is_int` range
- the corridor / two-NPC deadlock (npc-m3)
- a partial-contract map test, once world-m1's map exists
- a large `dt` through the actor
- the world freed mid-dialogue
