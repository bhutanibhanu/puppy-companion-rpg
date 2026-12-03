# QA: encounter-emma-cooper

Newest round on top. One initial review per lane (Sonnet verifier and Codex in parallel), then targeted verification of fixes
(CLAUDE.md "QA rule", mvp-plan §9).

## Verdict: SHIP (2026-11-17)

Verifier SHIP (round 1). Codex SHIP after two fix rounds (targeted verification each time). Full suite **995 passed, 0 failed**, boot smoke
exit 0 with zero ERROR lines, on the merged tree (branch plus `origin/main` at `d2f5aac`).

## Owner playtest 1 fixes (2026-11-18): tests only, no reviewer round yet

Raised by the owner's combined playtest, not by a reviewer: E on Emma stopped working after a scenario; the debug key
list was hard to read; emotes and cues must be visible. Reproduced through the real `try_interact` path: normal
completion followed by E worked (decline and positive greeting); F8 during an open conversation did not (the
Interactable stayed busy, the old menu and its lock stayed open). Fixed (`EncounterTalk.abort`, `NpcActor.play_dialogue`
stops waiting when the override is cleared), plus the key-list panel, Cooper's draw layer and the emote backing. Full
suite 1003 passed, boot smoke and the debug scene boot clean. This touches `npc_actor.gd` (a lanes.md §11 seam row, but
only additively, in the code this PR already adds). No Codex or verifier pass has read this fix diff; one can be run on
`57b218e..HEAD` if the owner wants it before merge.

## Fix round 2 (targeted verification, Codex, fix diff `5a1a6cd..580bde5`): SHIP

Codex's remaining item was blocker 1: a contact whose planned step fails at execution time (after the dry run said possible) could still
record `POSITIVE_GREETING` and the `greeted` tag. Fixed by the session event `contact_failed` (valid only while a contact resolution is
pending; it reverts to GREETING), `_contact()` returning whether the dogs really ended adjacent, and the controller dropping the queued
`resolve` for a contact that did not happen. Codex: FIXED, no new blocker, no non-blocking issues introduced. Tests: 3 session tests, the
execution-time failure test with a documented test seam, and the restored "recorded once" assertion. Full suite 995 passed.

## Fix round 1 (targeted verification, Codex, fix diff `d78eed8..5a1a6cd`): blocker 1 partly fixed, blockers 2 and 3 FIXED

- Blocker 2 (spawning Cooper before validating the data): FIXED. `_data_ok()` runs before any spawn, and a Cooper spawned by a build whose
  controller setup fails is freed.
- Blocker 3 (unbudgeted `go_to` awaits in tests): FIXED. One fixture helper with a time budget; the forced-rollback call still returns the
  router's real `false`.
- Blocker 1 (a fence kept the dogs apart but `POSITIVE_GREETING` was recorded): the dry run `_contact_possible()` fixed the fence case;
  Codex found the execution-time residual, fixed in round 2.
- Also fixed: the `lock_budget_s` and `retreat_steps` notes in `tuning.json` (validated but not used yet).

## Round 1 (initial review, 2026-11-17, reviewed at `3521759`)

### Verifier (Sonnet): SHIP, no blockers

Read the controller, session, rules, stage, observe, talk, director, keeper, spawner, the `npc_actor.gd` and `main.gd` diffs and the data
files. Ran `test_cleanup` and `test_rollback` (15 passed) and the boot smoke (clean). Checked and sound: once-only completion in one
synchronous block (`encounter_controller.gd` `_complete`, `encounter_rules.gd` `complete`); idempotent `teardown()` that pops only its own
lock; the lead invariant enforced in `_cooper_step`; additive shared-file edits; D-004/D-014/D-017/D-027.

Non-blocking:
- `tuning.json` `lock_budget_s` is documented as a lock watchdog that does not exist (nothing reads it). `staging.retreat_steps` is
  validated but unused.
- Contact can be recorded as `POSITIVE_GREETING` when geometry (a fence) keeps the dogs apart; the test asserts it. Player-visible but rare.
- `_give_room()` records `gave_room` and the pressure relief before Emma moves; `_lead_back` can return 0 when Cooper cannot keep up.
- After a completion, Cooper is gone on a later re-entry while Emma walks alone, and her notice bubble stays the intro line (waits on npc-m3).
- The director's `scene_changed` handler runs before the controller's own and frees the controller; a free mid-coroutine could log a
  "resumed after await" message (not seen in tests).
- Known limit, documented and tested: freeing a controller mid-conversation while Emma persists leaves her Interactable busy.
- After completion the director keeps a torn-down controller; Q and Space are harmless no-ops.
- The test scene has F6-F9 only (design §9 planned more jump keys; listed in §14).

Coverage gaps: scene change/rollback during SETUP and CONVERSATION; teardown in the middle of the contact or overwhelmed beats;
`_give_room` when `_lead_back` returns 0; staging when the player is already beyond `leave_radius`; the `_on_talk` interrupted path with
asked questions; a re-entrant `stat_changed` listener during completion; the cooldown with and without `start_cooldown` and the npc-m2
merge.

### Codex: NO_SHIP (3 blockers)

Blockers:
1. `encounter_session.gd:470` marks contact before movement succeeds. If a fence prevents the dogs from becoming adjacent,
   `encounter_controller.gd:1287` still plays the contact line and records `POSITIVE_GREETING` with `greeted`. The fence test
   (`test_controller_actions.gd:657`) accepts that result.
2. `encounter_director.gd:167` spawns Cooper before the encounter data is known to be valid. With invalid tuning, controller setup fails
   (`encounter_controller.gd:342`) and Cooper stays on the grid with no controller (validate-before-side-effects, D-027).
3. `tests/encounter/encounter_fixture.gd:112` and several tests `await router.go_to()` with no per-await budget; a stalled transition
   would hang until the suite alarm (CLAUDE.md: every await has a budget).

Non-blocking: freeing the director mid-conversation leaves Emma's Interactable busy (documented, unreachable today); `retreat_steps` unused.
Suggested tests: the fence test asserts contact needs adjacency; invalid tuning injected into the director spawns no Cooper; sample
Cooper's distance from Emma throughout staging and repositioning.
Codex noted the 46 focused tests it ran passed.

### Decision on round 1

Blockers 1-3 are inside the lane and need no design decision (contact that did not happen must not be recorded as a greeting; validate
before spawning; budget the awaits). Fix tasks are in `progress.md` as T25 (fix round 1 of at most 2). The two non-blocking tuning notes
are fixed in the same task. Everything else is logged as a follow-up in `docs/lanes/encounter.md`.
