# QA: encounter-emma-cooper

Newest round on top. One initial review per lane (Sonnet verifier and Codex in parallel), then targeted verification of fixes
(CLAUDE.md "QA rule", mvp-plan §9).

## Verdict: SHIP (2026-11-17)

Verifier SHIP (round 1). Codex SHIP after two fix rounds (targeted verification each time). Full suite **995 passed, 0 failed**, boot smoke
exit 0 with zero ERROR lines, on the merged tree (branch plus `origin/main` at `d2f5aac`).

## Owner playtest 1 fixes (2026-11-18): reviewed, SHIP at `a02ee8a`

Raised by the owner's combined playtest: E on Emma stopped working after a scenario; the debug key list was hard to
read; emotes and cues must be visible. Reproduced through the real `try_interact` path: normal completion followed by
E worked (decline and positive greeting); F8 during an open conversation did not (the Interactable stayed busy, the old
menu and its lock stayed open). Fixed in `098953b` (`EncounterTalk.abort`, `NpcActor.play_dialogue` stops waiting when
the override is cleared or replaced, signal `talk_override_ended`, key-list panel, Cooper's draw layer, emote backing).
It touches `npc_actor.gd` (a lanes.md §11 seam row), additively; `talk_override_ended` is documented in the lanes.md and
technical-design rows. Reviewed range `57b218e..a2ede6f`, both reviewers in parallel (the QA rule: shared interaction).

- **My own finding before the reviews (`a2ede6f`):** the abort's frame-by-frame closing matched the dialogue id only, so
  after F8 then E it could dismiss or answer the NEW conversation's menu. It now acts only on the aborted session's own
  pending menu and lines (`pending_lines()`, `choice_pending()`) and stops when neither remains. Test: abort in the frame
  the menu opened, then a new talk on the same UI (it fails with the old logic).
- **Verifier (Sonnet): SHIP, no blockers.** The owner's three questions: an abort cannot dismiss, confirm or pick on a
  newer talk (the UI shows one menu at a time and its queue is first in, first out); no lock is left by the opening
  talk; teardown resuming `_on_talk` is safe (`_torn_down` is set first). It listed the same gap as Codex as non-blocking.
- **Codex: NO_SHIP, one blocker.** The abort covered only the opening conversation: F8 or a scene swap during the
  staging, no-room, give-room, ask-owner, overwhelmed, contact or closing lines, or a checkpoint menu, left that UI and its
  `choice` or `dialogue` lock until answered. Fixed in `a02ee8a` (QA fix 1 of at most 2): every encounter talk registers
  with the abort; the checkpoint menu is tracked (`_menu_holder`) and closed by `EncounterTalk.abort_menu` only while the
  controller's own `choose` call is pending. Tests: teardown at a checkpoint menu and during a beat line (the menu one
  fails without the fix); the forced-rollback menu test now expects the menu closed by the teardown.
- **Targeted verification (Codex, fix diff `a2ede6f..a02ee8a`): SHIP.** Blocker FIXED, none new; every continuation
  returns on `_torn_down`; a closing line aborted by F8 records and signals once (the record precedes the line).
- Full suite **1007 passed, 0 failed**; boot smoke and the debug scene boot: 0 `ERROR` lines.
- Non-blocking, left as is: no `DECISIONS.md` entry yet for the Cooper draw layer, the emote backing and the new signal
  (these are tuning of a temporary prototype; the signal is in the seam rows); the key list's top and bottom position has
  no automated assertion (checked in frames); Cooper's `z_index` 1 draws him over an actor standing in front of him
  (cosmetic, temporary); an unused test helper `_assert_e_talks`.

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
