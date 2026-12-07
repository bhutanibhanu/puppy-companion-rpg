# QA: world-m2

## Round 1 (2026-12-06): one initial review of the whole lane diff, both reviewers in parallel

Reviewed at `f2c7bb7` (suite 1393 passed, 0 failed; boot smoke exit 0, 0 `ERROR` lines). Verdicts: **Verifier (Sonnet) SHIP, Codex
(gpt-6-sol) SHIP. No blockers from either.** No fix round was needed for code. Two documentation fixes were made
after the review (below); neither touches shared behavior, so no re-review was run (CLAUDE.md QA rule).

### Verifier (Sonnet, isolated subagent, review only)

**Blockers:** none. It read the whole diff (except the PNGs and the two large JSON frame files) and `discovery.gd`,
`park_arrival.gd`, `park_region.gd`, the scene, the map and the dialogue data. It did not run Godot.

**Non-blocking issues**
- `scripts/world/park_arrival.gd` `is_safe()` always reads the `GameState` autoload for `is_input_locked()`. The `state`
  injection covers only the flags. Documented in the header and guarded in the tests (`_snap`, `_assert_autoload_unchanged`).
- `scripts/world/discovery.gd` `_exit_tree()` frees the sprites with `free()` when the node `is_queued_for_deletion()`. No
  crash path was found (the router frees the whole world, and the sprites are guarded by `is_instance_valid`), but it is the
  one place that could hit a "busy removing children" error if a Discovery were ever `queue_free`d alone in a live world.
- `tests/world/test_world_interactables.gd` `_first_data_speaker()` reads the expected speaker from the same data the
  director plays, so that one assertion is partly self-referential (it was a literal `""`). Pinning `""` for the old props
  and `"Sign"` for the park sign would keep it strict. `test_walk_flow` already asserts `"Sign"`.
- The speaker-not-empty assertion is skipped for `neighborhood.discovery.*` in two tests: documented, listed, reasonable.
  Nothing else in the pre-existing tests was weakened (line-count bounds, marker and cell equalities intact).
- The handoff's file and insertion counts were stale by one commit.
- `docs/lanes/art.md` is edited by this lane: allowed by the owner's amendment 3, and the merge note already says the second
  merger keeps both sides.
- Emma's notice bubble is not a deferral condition (already OQ-D17).

**Coverage gaps**
- `ParkArrival` detach and re-add (a router rollback): no test that `_exit_tree` cancels pending and disconnects and that
  re-entering reconnects, reuses the cached region and can arm again. The leak check runs only on a final `free()`.
- No test runs the scene's own `ParkArrival` against the real autoloads (the rig injects fresh state and UI). The real
  path is covered only by the manual movie-mode capture.
- Not tested: an encounter becoming active mid-pending while an unrelated dialogue is open; leaving and returning to the
  park while a blocker holds; an empty park interior (entrance marker missing, so any non-gate step cancels).
- The puppy-m2 seam is untestable until puppy-m2 merges (the handoff says so).

**Checked and fine (its words):** the 15 asset checksums match the package; map cells and markers match the design; the
gate cells carry `area:park_arrival` on `path`; the wording is animal-only with no digits or rating words; no puppy,
react, router or persistent-actor call in world code (source scans and puppy-double tests enforce it); the flag is set
once after `await super.interact()` and re-checked; `walk.arrived_park` is set before the dialogue; the router detaches
the old world so the global `player_moved` handler only listens while the neighborhood is in the tree (the `door.gd`
pattern); deferred sprite building handles the `_ready` order and rollback without duplicates.

**Verdict:** SHIP

### Codex (gpt-6-sol)

## Blockers
- None found.

## Non-blocking issues
- `CREDITS.md:22` says the new assets are credited in game, but this branch has no Credits panel. The file records the
  publisher's required attribution; the in-game claim should be corrected or verified when the art lane lands.
- `handoff.md:7` reports 67 changed files; the requested diff has 68. This is a stale count.

## Suggested tests
- Free or swap the neighborhood while a discovery or arrival dialogue is awaiting completion; check for errors, leaked
  input locks, and unintended flag changes.
- When the art lane lands, verify the exported game's Credits panel includes the Frakassets attribution and an accurate
  changes statement.

## Verdict
SHIP

## Reasoning
The implementation follows the owner's amendments, stays within the authorized paths, and the test edits retain the
existing behavioral checks. The full suite passed 1393 tests with 0 failures, and the boot smoke exited cleanly; the
remaining issues are documentation and a tracked art-lane dependency.

### Disposition (coordinator)

| Finding | Class | Action |
|---|---|---|
| `CREDITS.md` says "credited in game" with no panel on this branch (Codex) | doc accuracy | **Fixed** in this round: the 15 rows now say credit is required and that the Credits panel (art-pass-1 PR 2, not yet on `main`) draws its text from the file. `test_discovery_assets` and `test_import_proof` re-run green (14 passed). |
| Stale file counts in the handoff (both) | doc wording | **Fixed**: the handoff says "about 67 (68 after this commit)". |
| Speaker assertion partly self-referential; skipped for discoveries (Verifier) | follow-up | Recorded in `docs/lanes/world.md` follow-ups. `test_walk_flow` pins `"Sign"` already. |
| `_exit_tree` frees sprites with `free()` on queued deletion (Verifier) | follow-up | Recorded. No crash path found; consider `queue_free()` if a Discovery is ever freed alone. |
| `is_safe()` reads the autoload lock whatever `state` is injected (Verifier) | follow-up | Recorded. Documented and guarded in tests. |
| Coverage gaps: rollback of `ParkArrival`, the real autoloads, mid-pending stacking, empty interior, free or swap mid-dialogue (both) | follow-up tests | Recorded. Not blockers under the QA rule (no new untested logic of consequence; the behaviors are covered one at a time). |
| puppy-m2 seam untested end to end; R1 open; Emma's bubble (OQ-D17) | known, tracked | Already in DEV_STATUS, DECISIONS and the lane notes. |

**Gate:** both reviewers SHIP, no blockers, no code change after review. Phase set to `approved` per the project's milestone rules.
