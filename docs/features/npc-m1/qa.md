# QA: npc-m1

Newest round on top. Both reviewers run every round: a Sonnet verifier subagent and Codex
(`codex exec -m gpt-6-sol`, CLAUDE.md "QA reviewers").

## Round 3 (2026-11-11, at `5987aa3`, after fix round 2): verifier SHIP, Codex SHIP

### Codex

#### Blockers
- None. The round 2 marker-contract blocker is resolved.

#### Non-blocking issues
- `NpcDirector` (`npc_director.gd:142`) doesn't add dropped-waypoint errors to its `get_errors()`
  when enough waypoints remain to spawn, although the design says every validation problem is
  available there. `NpcDB.resolve_route()` returns and logs those errors.
- When another actor takes Emma's last cell during re-entry, `NpcActor` (`npc_actor.gd:157`)
  defers grid restoration, so she can remain off the grid briefly after a failed transition
  returns.
- The handoff said 122 NPC tests; the branch contains 125. Its diff inventory and reported suite
  result match.

#### Suggested tests
- A failed router transition with Emma's last cell claimed, asserting occupancy immediately when
  `go_to()` returns.
- A usable route with one dropped waypoint exposing that error through the director's diagnostic
  API.

#### Verdict
SHIP

#### Reasoning
Marker-contract maps now reject cell-only waypoints, while marker-less maps keep cell fallbacks,
and the new tests exercise both behaviors. The implementation and the committed handoff claims
otherwise align with the design, and the tests cover observable movement, interaction, spawning
and rollback behavior. No security or UI rendering blocker. 579 passed, 0 failed, and the boot
smoke was clean.

### Verifier

#### Blockers
- None. 579 passed, 0 failed.
- The round 2 blocker is resolved per the owner's rule: on a contract map, a waypoint with no
  marker is dropped with an error whether or not it has a `cell`, and only marker-less maps reach
  the fallback.

#### Non-blocking issues
- Stale doc text from before the world-m1 merge: `docs/lanes/npc.md` (the integration
  requirement and the A-015 summary), the DEV_STATUS npc-m2 row, and the design A-015 bullet.
  Fixed before ship.
- DEV_STATUS "PR open" wording: flip it at ship time.
- On a contract map, any single-cell marker name (`object:*`, `area:*`) is accepted as a
  waypoint. Consider requiring the `waypoint:` prefix.

#### Coverage gaps
- G1 didn't weaken coverage: door, spawn, solid and out-of-bounds stay tested on both paths.
- Untested:
  - an out-of-bounds marker cell (stub world)
  - a non-`waypoint:` marker on a contract map
  - a mixed route through the director's `get_errors()`

#### Verdict
SHIP

### Decision (milestone mode)

Both reviewers say SHIP with no blockers, so the phase goes to `approved` and `/ship` runs. The
stale docs and the handoff count were fixed before ship. Deferred to npc-m2 (lane notes):
- the director surfacing dropped-waypoint errors when the route stays usable
- requiring the `waypoint:` prefix on contract maps
- the deferred re-entry path when another actor claimed the cell

## Round 2 (2026-11-11, at `e6086e5`, after fix round 1 and the world-m1 integration): verifier SHIP, Codex NO_SHIP

### Codex

#### Blockers
- `scripts/npc/npc_db.gd:229` accepts a cell-only waypoint on a map with `waypoint:*` markers.
  The approved design (`design.md:92`) requires a marker on such maps and permits cell fallbacks
  only when the map has no waypoint markers. The test (`tests/npc/test_npc_db.gd:472`) currently
  asserts the conflicting behavior. Reject and report markerless waypoints on marker-contract
  maps.

#### Non-blocking issues
- The handoff's diff inventory is slightly stale: it reports 137 lines for itself and 7,001
  insertions, while the reviewed diff has 140 lines and 7,004 insertions.
- The deferred re-entry path still leaves an NPC off the grid until a later engine flush if
  another actor claims its last cell (`npc_actor.gd:157`). The normal rollback path is restored
  synchronously. No security or sensitive-data handling issue was found.

#### Suggested tests
- Replace the cell-only contract-map expectation with a test that the waypoint is dropped and an
  error is reported; retain a test that cell fallbacks work on markerless maps.
- Test a failed router transition where another actor claims Emma's last cell during re-entry,
  checking grid occupancy immediately when `go_to()` returns.

#### Verdict
NO_SHIP

#### Reasoning
The round 1 blocker is resolved for the normal rollback: the test checks occupancy immediately
after `go_to()` returns, and Codex reproduced the 576 passing tests and a clean boot smoke.
Emma's five marker names and cells match the neighborhood map and the world-lane notes, and the
NPC diff leaves world-lane paths untouched. The remaining marker-contract violation conflicts with
an explicit approved rule and needs correction before ship.

### Verifier

#### Blockers
- None. 576 passed, 0 failed.
- The round 1 rollback blocker is resolved: `_enter_tree` → `_reenter_now()` re-registers before
  `go_to()` returns, and `test_npc_reentry.gd:357` asserts it in the same continuation.
- Integration is checked:
  - Emma's five markers and cells match the map and `docs/lanes/world.md`.
  - Every npc reference is D-037 (now D-039) or D-038, and world-m1's D-034–D-036 are untouched.
  - The npc diff has no world-lane edits.
  - There are no ADR or convention violations and no security issues.

#### Non-blocking issues
- `OPEN_QUESTIONS.md`, OQ-D13 Resolved row: it still says "deferred" (stale after F1).
- `DECISIONS.md` A-015: the head and the Revisit column still describe the fallbacks as current.
- A marker-less waypoint on a contract map is accepted. This is the same finding as Codex's
  blocker.
- `design.md` §3 / §4 signatures are stale (`configure(def, cells)`, `place`). The shipped docs are
  right.
- The `NpcDB.ROUTINE_DEFAULTS` comment says "failed retries per round". It should say "failures
  before a re-plan".
- DEV_STATUS says "PR open" before `/ship`. Check the wording at ship time.
- The `scene_router.gd` header still calls OQ-D13 open. That's core and is flagged for the
  integrator.
- The unreachable-leg warning is a `push_error`. Make sure it can't fire on the shipped map; the
  real-map test covers that today.

#### Coverage gaps
- The real-puppy test uses a HELD puppy. An idle FOLLOW puppy moving out of the way mid-wait isn't
  tested.
- A rollback while Emma is mid-step.
- A rollback through the deferred path (taken cell plus a real router).
- The production `ui == null` path.
- Deferred to later lanes:
  - a corridor or two NPCs head-on
  - a partial contract
  - a large `dt`
  - the world freed mid-dialogue
  - director vs. puppy ordering

#### Verdict
SHIP

### Decision (milestone mode)

The Codex blocker is in scope and matches the owner's plan-approval clarification 2 ("fallback
cells apply only to the existing graybox map"). Fix round 2 (the last one allowed):
- **G1:** on a marker-contract map, a waypoint without a `marker` is an error and is dropped.
  Fixtures and tests move their cell-only waypoints to real markers or to marker-less maps. Also
  fix the `ROUTINE_DEFAULTS` comment.
- **G2:** doc nits: the OQ-D13 row, A-015's head and tail, the stale design signatures, and a fresh
  handoff stat.

Codex's deferred-path note stays as is. That path runs only when something claimed the NPC's cell
while its world was out of the tree, which the router never does, and it resolves on the same
frame's deferred flush. It's recorded in the lane notes.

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
- Ownership: only npc-lane paths, plus D-037 (now D-039) and the sync docs.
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
