# QA: puppy-m2

Newest round on top. Reviewers: a Sonnet verifier subagent (isolated, review only) and Codex (`codex exec -m gpt-6-sol`, static review), run in parallel on the same branch state (`feat/puppy-m2` at the pre-QA handoff, `origin/main` 080cbeb merged in).

## Fix round 1: targeted verification

Fixes F1 and F2 (commit `fix(puppy-m2): QA round 1 ...`), built by an Implementer subagent and checked by the coordinator.
- **F1:** `_update_conditions()` now also ends an idle `lie_down` activity of the player's puppy while the encounter is active (`brain.end_activity("lie_down")` plus `_sync_pose()`). `stay_close` is left alone (it is also the cautious temperament's native idle action) and a homecoming's `lie_down` is a different mechanism (`_plan_pose`), also untouched.
- **F2:** new `_end_internal_hold_in_place()`: when the owner being cleared is `discovery` or `homecoming` and the brain is still held, it forgets the leader and the plan pose and calls `brain.release()`, with no grid, follow or placement call. Used by `detach_from_player()` and by the non-router branch of `_exit_tree`. External holds and the router-swap branch are unchanged. `_release_own()` was deliberately not used in `detach_from_player()`: it rebinds follow and calls `follow.update()`, which could snap a dog beyond the leash, while detach is documented as "the dog stays where it is".
- **Tests:** `test_an_encounter_starting_ends_a_lie_down_in_progress`, `test_an_encounter_leaves_a_homecoming_plan_pose_alone`, detach and tree-exit tests for each owner (discovery in STEP_OUT and SNIFF, homecoming mid-walk and posed, external survives), including re-entry and 10 s of ticks.
- **Results:** `tests/puppy` 487 passed, 0 failed. Whole suite as three groups: 487 + 814 + 449 = **1750 passed, 0 failed**, each group under its own 120 s alarm. The real-discovery integration passed 6 of 6 runs.
- **Targeted verification (Codex, reading only the fix diff): SHIP, no blockers.** Both blockers fixed, the new tests would fail if the fixes were reverted, and avoiding `_release_own()` in `detach_from_player()` is correct. One non-blocking note: the detach tests keep the dog on its cell but do not place it beyond the leash, so they would not catch a later switch to `_release_own()` that snaps it. Recorded as a follow-up.
- The Sonnet verifier raised both items as non-blocking in round 1 and had given SHIP; no second pass was needed (CLAUDE.md QA rule: targeted verification by the reviewer who raised the blocker, no broader re-review, because the fix touches only the puppy lane's own file and changes no shared seam, no `scripts/core/`, and no saved data).

**Outcome: both reviewers SHIP, no open blockers, one fix round used (of two).** Phase set to `approved`.

## Round 1 (initial review, both reviewers in parallel)

Branch state reviewed: the pre-QA handoff commit (suite 1744 passed, 0 failed in three bounded groups, boot smoke clean).

### Verifier (Sonnet subagent)

**Verdict: SHIP.** No blockers.

Blockers: none found. `tests/puppy` ran clean (481 passed, 0 failed). No change to `scripts/core`, `scripts/encounter`, `project.godot`, any `.tscn`, `data/balance` or `trail_follow.gd`.

Non-blocking issues:
- **Orphaned internal hold** (`dog_controller.gd` `detach_from_player` and the non-router branch of `_exit_tree`): both call `_clear_hold_owner()`, which clears the owner and cancels the sequence but never releases the brain. If a discovery or homecoming sequence is live the puppy stays HELD with no owner. The real game does not reach these paths (the router swap is handled by `scene_changed`), but it would be cleaner to release the lane's own hold. The existing tests assert only that the owner is cleared.
- `_encounter_active()` runs the root-children scan on every inactive call (about 10 `has_method` checks per tick, per `step_started`, `player_moved` and E press). Cheap.
- **`lie_down` survives an encounter start:** conditions go false, but an activity already set to `lie_down` stays until the leader moves (visual only, no stat or hold effect).
- Walking Energy is not charged while a discovery or homecoming hold is active (matches the design, about 3 s).
- `test_puppy_m2_boot.gd` mixes real-frame tweens with synthetic `tick(0.02)`: tuned to frame pace, still timing-sensitive, and it asserts several private fields.

Coverage gaps: nothing tests that `detach_from_player()` or a non-router tree exit mid-sequence leaves the puppy free; nothing tests the `lie_down` pose at the moment the encounter becomes active; kneel with an interact-trigger door versus a step door, and kneel while the player faces the puppy's own cell (the swap case), were not found as dedicated tests.

Checked with no blocker: hold ownership and `_seq_id` staleness, the once-only reward (written only in `_finish_sniff`, `leash.attached` only in `leash.gd`), encounter suspension including a step that starts during the encounter and ends after it, kneel priority and gates, shared seams (`EMOTE_KINDS` / `is_emote_kind()` unchanged), spec 06 and 08, runtime risks, test quality, and the world-m2 integration (first discovery, repeat, three interruptions, separate flags).

### Codex

**Verdict: NO_SHIP.**

Blockers:
1. `scripts/puppy/dog_controller.gd:1225` resets the stressed and tired flags during an encounter, but does not clear an idle activity already in progress. `scripts/puppy/puppy_brain.gd:455` keeps a puppy that was lying down in `lie_down` until the leader moves; an existing `stay_close` activity can also remain visible. This violates C1's encounter suspension for an unheld puppy.
2. `scripts/puppy/dog_controller.gd:519` clears an internal hold's owner and sequence when the dog leaves the tree outside a router transition, but leaves the brain `HELD` and follow unbound. If that dog is re-added without an explicit rebind, no sequence owns the hold or releases it. The tree-exit tests check the cleared owner, then free the dog; they do not cover re-entry.

Non-blocking issues:
- The handoff's 65-file diff count and the design's 1640-test count are stale. The verification record's three groups do add to 1744 passed and 0 failed; these counts are documented results, not runs performed in the review.
- The homecoming tests mix simulated `tick(dt)` time with real tween time. The smaller `dt` and repeated clean runs reduce the observed flakiness, but timing remains machine-dependent.
- `LeashLine` checks visibility and redraws each visible frame, including a fresh outdoor-scene array lookup. Bounded work for one puppy.

Suggested tests: start an encounter while an unheld puppy is already lying down or showing `stay_close`; remove and re-add a dog during discovery and homecoming holds without a router transition; start an encounter after a homecoming has reached its pose.

### Coordinator's triage (round 1)

Both reviewers independently found the same two defects, so they are treated as one set of in-scope fixes (a player-visible state during an encounter, and a state that nothing can free). No design decision is needed, no other lane's paths are involved, and no shared contract changes.

| # | Finding | Decision |
|---|---|---|
| F1 | `lie_down` activity survives an encounter start (Codex blocker 1, verifier non-blocking) | Fix: end the needs-driven `lie_down` activity when the encounter is active. `stay_close` is left alone: it is also the cautious temperament's native idle action, so it is not a needs behavior to suspend. |
| F2 | An internal hold is orphaned on `detach_from_player()` and on a non-router tree exit (Codex blocker 2, verifier non-blocking) | Fix: release the lane's own hold in both paths (an in-place brain release on tree exit). External holds and the router-swap branch stay exactly as they are. |
| Follow-up | Stale counts (handoff 65 files, design 1640) | Doc wording, not a blocker. Corrected in the final docs pass. |
| Follow-up | Per-tick root scan in `_encounter_active()` | Not changed: the scan is needed when an ancestor `Main` has no director (the encounter test fixture), and it is about ten `has_method` checks. Recorded as a follow-up. |
| Follow-up | Test timing mix, private-field assertions, kneel-door and swap-case coverage | Recorded as follow-ups. The integration test passed 22 of 22 runs, 10 of them under parallel load, after the tick-rate fix. |
