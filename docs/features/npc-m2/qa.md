# QA: npc-m2

Newest round on top. QA rule: CLAUDE.md "QA rule" and mvp-plan §9 (one initial review with both
reviewers, then targeted verification of fixes).

## Round 1: initial review (both reviewers, in parallel), on `b0b26f7`

### Verifier (Sonnet, isolated subagent): SHIP

**Blockers:** none. It read the whole diff and ran `tests/npc` (390 passed). Ownership clean, no
ADR contradicted (D-004, D-017 hold), `npc_actor.gd` is the speed lines only (no S3 function).
Owner decisions 1–3 and the write-path checks (validation before write, one assignment, signals
after the write and only for new tags, idempotence by `event_id`, `step_time_s` validation,
`WorldPhase`, atomic registration) all hold.

**Non-blocking:**
- `acknowledge` on an already-acknowledged or unknown concern is a `push_error` plus `get_errors()`,
  while a repeat `record_met` and a replayed `event_id` are silent no-ops. (By construction a check-in
  node plays only while the concern is `concern_open`, so a re-entry doesn't happen. Kept as
  designed; npc-m3 should put `acknowledge` only on the check-in and recovery nodes.)
- A write stores the normalized record, which drops malformed entries from stored data (documented
  behavior).
- The pace line in `npc_actor.gd` is long (already a local variable plus one expression).
- `lanes.md` §10 rows are in the integrator's folder (listed in the PR, as design §12 says).
- `test_one_real_step_takes_the_defs_step_time` uses loose wall-clock bounds (could flake under load).
- A fixed `user://` scratch file in `test_npc_db.gd`, removed after the load.
- One test builds `NpcMemory.new()` on the autoloads (it only asserts nothing is written).

**Coverage gaps:** cooldown tests do not cover `cooldown_s` 0, `notice_max_s` > `cooldown_s`, or one
very large `dt`; `start_cooldown()` called from outside while NOTICING / INTERACTING; a stored
`completed` with non-String junk; a signal handler calling back into `NpcMemory`; two `WorldPhase`
instances on one state.

### Codex (`gpt-6-sol`): NO_SHIP

**Blockers:**
- `scripts/npc/npc_routine.gd:272`: a large tick can exhaust the cooldown while the player is away
  and Emma is still in `NOTICING_PLAYER`. Re-arming is skipped, then the notice ends. If the
  player returns on the next tick, that new approach gets no greeting, contrary to the cooldown
  rule.
- `scripts/npc/npc_memory.gd:372`: normalization accepts a stored `interactions` count at the
  maximum signed integer. A valid new interaction increments it past that limit, leaving an invalid
  count or raising an error. The write path needs to handle that malformed stored record before
  committing.

**Non-blocking:**
- `scripts/npc/npc_dialogue_rules.gd:95`: if effect registration ever fails after condition
  registration, `register()` leaves the condition installed despite the atomicity claim (unlikely
  with the current `DialogueRules`).
- `docs/features/npc-m2/handoff.md:11`: the diff summary says 26 files and 5,960 insertions, the
  actual diff has 27 files and 6,072 insertions. The substantive claims match the diff.

**Suggested tests:** exhaust the cooldown in one large tick while the player is away during a
notice, then return on the next tick. Load a record with the maximum integer `interactions` and
record a new event; assert that no invalid state is committed.

### Coordinator assessment (checked against the code)

Both Codex blockers are real and inside this lane's scope, with no design decision needed:

1. **F1, the missed greeting.** Reachable only with a single tick of about `cooldown_s` or more
   (a long stall), but it is wrong player-facing behavior. The `NOTICING` exclusion in the re-arm
   rule is redundant (the re-arm already requires the player to be outside the radius, and a
   notice ends whenever the player is away), so it is removed.
2. **F2, the counter overflow.** Needs a corrupt or hand-edited record, but a wrapped (negative)
   count is state corruption by the QA rule. The count is clamped on read and saturates on write.

Fix round 1: tasks F1 and F2 in `progress.md`. Per the QA rule these touch no shared behavior
(not `scripts/core/`, not a §4/§11 seam, not another lane), so the verification is targeted: the
tests for each fix, plus Codex (the reviewer who raised them) reading just the fix diff. The
verifier's non-blocking items are recorded, not fixed, except the handoff numbers, which are
refreshed.
