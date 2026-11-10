# QA: puppy-m1

Newest round on top. Both reviewers run every round: the verifier (an Agent subagent on Sonnet)
and Codex (`gpt-6-sol`), per `CLAUDE.md` "Pipeline in this project".

## Round 4 (2026-11-10): integration with main after dialogue-m1. Verifier SHIP, Codex SHIP

dialogue-m1 merged into `main` (PR #2), so `main` was merged into this branch (`3a790dd`), after
the puppy IDs were renumbered (`183b11c`: D-030/D-031 → D-032/D-033, A-009–A-011 → A-012–A-014).
Both reviewers read `git diff origin/main..HEAD`, the merge commit and the renumbering, and ran
the suite (411 passed / 0 failed) and the boot smoke (exit 0, zero ERROR lines).

### Codex (gpt-6-sol): SHIP

#### Blockers
- None.

#### Non-blocking issues
- `docs/lanes/puppy.md:35` says NPC dogs are unaffected unless they opt in, but the recommended `DogController` enables the bridge for every dog, as the same file says at line 119.
- `docs/DEV_STATUS.md:140` counts 19 test files on `main`; there are 20. `docs/technical-design.md:107` still lists `data/dialogue/` as empty.
- `git diff --check` reports a trailing blank line at `tests/puppy/test_trail_follow.gd:953`.

#### Suggested tests
- Commit an end-to-end test using real Main, DogController, UI, and DialogueDirector: press E on a bowl with `dialogue_id` set; check the notice emote, dialogue and choice locks, the `day1.fed_puppy` effect, and lock and handler cleanup. The `handoff’s live probe` reports this flow, but the committed tests cover its parts separately.

#### Verdict
SHIP

#### Reasoning
The merge retains both boot paths and all nine Main boot tests; dialogue lane files are unchanged from `origin/main`. Decision IDs and OQ-G15 are preserved, and I found no breaking interaction between notice reactions and dialogue locks. The suite passed **411/0**, and the boot smoke exited 0 with no `ERROR` lines; the handoff’s run claims match those results.

### Verifier (Sonnet subagent): SHIP

#### Blockers
- None. `main.gd` keeps both the DogController boot and `_install_dialogue()` /
  `get_dialogue_director()`. `test_main_boot.gd` keeps main's director test unchanged next to the
  puppy checks. The branch diff against `origin/main` touches no dialogue-lane file. Every
  renumbered reference points to the right lane's row. OQ-G15 is preserved. `GAME_DESIGN.md` and
  `docs/specs/` are unchanged.

#### Non-blocking issues
- `state.json` still has the 2026-11-09 timestamp (the phase `shipped` is the PR-opened marker).
- D-032, D-033 and A-012–A-014 stay `planned (puppy-m1)` until the merge flips them.
- D-024 / D-027 still name the placeholder historically (D-024 points to D-033).
- The dog's idle sniff is not gated on input locks, so it can sniff a tile and walk back while a
  dialogue panel is open. Cosmetic; `GameState.is_input_locked()` is the hook if the design team
  wants the dog still during dialogue.

#### Coverage gaps
- No committed test runs a real Interactable with a `dialogue_id` through the director with a live
  DogController (the handoff's probe was not committed).
- The notice reaction when the target is the puppy itself (`puppy.first_meeting`, opening-flow).
- A door scene change while a dialogue or choice lock is held, with the arrival reaction.
- Connect order between the dog's notice handler and the Interactable's handler (the dog only
  turns and emotes, so order should not matter).

### Coordinator (round 4)
- **Both SHIP, no blockers.** In-scope, non-blocking follow-ups done in `test(puppy-m1)` after
  this round (no behavior change):
  - New `tests/puppy/test_dog_with_dialogue.gd`, the end-to-end test both reviewers suggested:
    real house, player, DogController and DialogueDirector with the real dialogue data. It doesn't
    boot Main itself, so the UI autoload stays idle (the fresh-UI pattern, D-027); Main's install of
    the director is covered by `test_main_boot.gd`. A mutation check (notice handler disabled)
    makes it fail.
  - `docs/lanes/puppy.md` npc line, the technical-design empty-folder list, the DEV_STATUS
    test-file count (it excludes `tests/test_case.gd`), and the trailing blank line.
- Suite after them: **412 passed, 0 failed**. Boot smoke exit 0, zero ERROR lines.
- Left for later (lane notes): the dog sniffing during an open dialogue (a design call); the
  first-meeting notice and the door-under-lock cases (opening-flow wires those).

## Round 3 (2026-11-09): verifier SHIP, Codex SHIP. Approved for ship

Both reviewers confirmed the round-2 blocker (a hop running on after `hold()`, `react()` or leader
movement) is resolved by G1, with no regressions. Suite 303 passed / 0 failed. Boot smoke exit 0
with zero ERROR lines.

### Codex (gpt-6-sol): SHIP

#### Blockers
- None.

#### Non-blocking issues
- `puppy_brain.gd:322` limits sniff distance to two cells without checking the configured
  leash. The shipped leash is three, but a leash setting of one could let a sniff step exceed it.
- `handoff.md:13` labels its diff snapshot as pre-G1/G2. The behavior and test claims match, but
  the file list is stale.

#### Suggested tests
- Curious sniffing with `leash_max = 1`.
- The `!` and `...` emotes in a rendered 480×270 frame.

#### Reasoning
The round-2 hop blocker is resolved: `hold()`, `react()` and leaving IDLE stop the tween and
restore both visual nodes, with a behavioral test covering all three. The full suite passed 303
tests, the boot smoke was clean, and the remaining findings don't block the shipped
configuration.

### Verifier (Sonnet subagent): SHIP

#### Blockers
- None. G1 resolves the hop blocker (`_stop_hop()` on `hold()`, on a successful `react()`, on
  leaving IDLE, and in `_exit_tree`). G1/G2 introduced no regression. No ADR violated, and no
  security concerns.

#### Non-blocking issues
- The hop-stop test uses wall-clock waits (budgeted). It could be flaky on a heavily loaded
  machine.
- `_stop_hop()` tells the brain only when a tween was running (the `HOP_MAX_S` safety net covers
  the rest).
- `react()` ends a hop for good. This is consistent with the design.
- `choose_sniff_cell` approximates walk-back (already accepted).
- DEV_STATUS "in review" wording vs the "in QA" row. Fix it at the pre-ship doc pass.

#### Coverage gaps
- The same controller-level gaps as round 2, plus a hop interrupted by a scene change
  (`_exit_tree`). None block, because the behavior is covered at brain or TrailFollow level.

### Coordinator (pre-ship)
- `leash_max = 1`: TrailFollow already documents "keep it at 2 or more" (`trail_follow.gd`,
  `data/balance/puppy.json` `_note`). It's recorded in the lane notes as a constraint on the sniff
  rule. Not changed here.
- The handoff file list and the DEV_STATUS status were refreshed in the pre-ship doc commit.

## Round 2 (2026-11-09): verifier SHIP, Codex NO_SHIP. Fix round 2 = G1–G2 in progress.md

Both reviewers confirmed the round-1 blockers are resolved: the release walk-back (F1),
`describe()` accuracy (F2), HELD across scene changes (F3) and DEV_STATUS (F4). Suite 302/0,
boot smoke clean.

### Codex (gpt-6-sol): NO_SHIP

#### Blockers
- A playful dog keeps hopping after `hold()` or leader movement changes its brain state. Those
  transitions clear the idle activity, but the controller leaves the hop tween running, so the dog
  still moves autonomously while HELD and `describe()` can say it is held or following while it
  visibly hops. Stop the tween on those transitions (`scripts/puppy/dog_controller.gd:473`,
  `:453`, `:602`).

#### Non-blocking issues
- `docs/DEV_STATUS.md:24` says QA passed and the PR is in review while round 2 is still underway.
- `tests/puppy/test_trail_follow.gd:384` checks source text rather than behavior.
- Emote legibility at 480×270 remains a manual check. The capture covered the curious emote only.

#### Suggested tests
- Start a hop, then call `hold()` mid-tween: Body and FacingIndicator return to rest and
  `describe()` matches HELD.
- Start a hop, then move the leader: the hop stops as the dog returns to FOLLOW.
- Inspect `!` and `...` in a rendered 480×270 frame.

#### Reasoning
The round 1 fixes are present, the suite passes 302 tests and the boot smoke exits cleanly. The
mid-hop transition still violates the design's overriding HELD and visible-description
requirements.

### Verifier (Sonnet subagent): SHIP

#### Blockers
- None. Each round-1 blocker was re-checked against the code and tests and is resolved. No ADR
  violated, and no security or data-handling concerns.

#### Non-blocking issues
- D-032 says NPC dogs keep today's behavior unless they opt in, but `DogController._init` turns
  `bridge_lost_trail` on for every dog. Step 3 of the lane note is stale.
- DEV_STATUS overclaims ("QA passed, PR in review"), and "Test files (12)" is stale.
- D-024 / D-027 still name `PlaceholderPuppy` (a pointer would help).
- The BFS can still snap a dog within the leash when every path is longer than `leash_max + 1`.
  That is the documented fallback, but "within the leash always walks back" is worded too
  strongly.
- A held scene change with no free cell leaves the dog unplaced until `release()`, which places
  it. This is documented.
- The sniff-step invariant (TrailFollow treats the dog's own steps as swaps) needs a comment for
  future states.
- `BehaviorData.load_default()` runs per instance (deferred).
- A hop in progress when `hold()` is called keeps animating (cosmetic). This is the same as the
  Codex blocker.
- The source-text scan test (pre-existing).

#### Coverage gaps
- `hold()` during an in-flight sniff step, then release beyond the leash.
- A leader swap into a sniffing dog.
- `react` / `hold` during an arrival or notice reaction at controller level.
- Release with no bridge path at controller level.
- `choose_sniff_cell` beside a real door.
- A sniff at distance 2 or 3 after a release.
- A held scene change with no free adjacent cell.
- `approach()` onto the dog's own cell at controller level.

### Coordinator triage (round 2, the last allowed fix round)

- **G1 (Codex blocker, verifier cosmetic note):** `hold()`, a successful `react()` and leaving
  IDLE stop a running hop at once. New test
  `test_hold_react_or_leader_movement_stops_a_hop_at_once` covers all three interrupts. A
  mutation check (hop-stop calls removed) makes it fail. The sniff-step invariant comment was
  added at `_own_try_step`.
- **G2 (docs):**
  - D-032 now says every DogController has the bridge on, a bare pair doesn't, and the walk-back
    needs a path within the leash.
  - Lane note step 3 fixed. The lanes.md §10 wording is softened.
  - D-024 has a pointer to D-033.
  - The DEV_STATUS status is "in QA" until ship. The test-file count is fixed.

Left as non-blocking (lane notes / later milestones): the source-scan test; caching
BehaviorData; the controller-level coverage gaps above, since their behavior is covered at
TrailFollow or brain level; the 480×270 legibility check of `!` and `...` (owner's manual check,
OQ-D8).

## Round 1 (2026-11-09): verifier SHIP, Codex NO_SHIP. Fix round 1 = F1–F4 in progress.md

### Codex (gpt-6-sol): NO_SHIP

#### Blockers
- **Release can teleport a dog that is still within the leash.** `TrailFollow.update()` snaps
  whenever the trail head is more than one bridge step away, even if the dog remains in range
  (`scripts/puppy/trail_follow.gd:282-289`). For example, release a dog three cells from its
  leader, then move the leader toward it: the dog snaps instead of walking back, contrary to
  owner clarification 2.
- **`describe()` can report an idle action after it ends.** The brain retains `"sniff"` after
  the dog steps back and `"hop"` after the hop finishes (`scripts/puppy/puppy_brain.gd:319-357`;
  `scripts/puppy/dog_controller.gd:545-548`). Owner clarification 3 requires the description to
  match the action actually in progress.
- **The required status update is missing.** `docs/DEV_STATUS.md:24` still says puppy-m1 has not
  started, although the design requires it to be updated before ship.

#### Non-blocking issues
- The handoff's file list omits `handoff.md` itself, and the task details in `progress.md` still
  say `todo` despite its checked task list. The claimed 280 passing tests and clean boot smoke
  match my runs.
- Most new tests check behavior. `tests/puppy/test_trail_follow.gd:254-261` instead checks
  source text, making it brittle under harmless refactoring.
- The hop moves the Body while the FacingIndicator stays fixed
  (`scripts/puppy/dog_controller.gd:531-543`); check how that looks at game resolution.

#### Suggested tests
- Release a dog two or three cells from its leader, then move the leader toward it; assert the
  dog walks without being placed.
- Check `describe()` after a sniff has returned and after a hop tween has finished.
- Visually inspect the hop and `...` emote at 480×270.

#### Reasoning
The suite passes 280 tests and the boot smoke is clean, but the release and description behavior
conflict with the design's overriding owner clarifications. The milestone status also needs to be
made accurate before ship.

### Verifier (Sonnet subagent): SHIP

#### Blockers
- None.

#### Non-blocking issues
- **Owner clarification 2 is not fully honored, and the deviation is unrecorded.** The
  clarification says "Only `release()` leaves HELD". But `dog_controller.gd` `setup_follow()`
  calls `_end_hold()`, and `_on_scene_changed` reaches it through `follow_player()`. So any
  router scene change silently ends a hold on the attached puppy. The behavior is documented and
  tested, but D-033 still says "only `release()`".
- `DEV_STATUS.md` hasn't been updated yet (line 84 still lists `placeholder_puppy`). D-024 and
  D-027 still name `PlaceholderPuppy` (historical; a "superseded by D-033" pointer would help).
- The sniff-cell filter only approximates "able to walk back". It checks Manhattan <= 2 from the
  leader, not that a free bridge exists. A dog settled two cells away with a wall as the common
  neighbor would snap. This is rare.
- A repeated `hold()` resets the describe text from "approach" to "held". Cosmetic.
- TrailFollow treats the dog's own sniff steps as swaps (it clears the trail and bumps the
  generation). This is safe only because sniffs run with an empty trail and a still leader. A
  comment would help future states such as ROAM.
- If the dog leaves the tree mid-hop, the Body stays raised until the next hop. Practically
  unreachable.
- `BehaviorData.load_default()` runs once per dog instance. A cached default would be cleaner.

#### Coverage gaps
- `hold()` during an in-flight sniff at controller level, and then release after the leader
  walked beyond the leash.
- `choose_sniff_cell` beside a real door on a loaded map (only tested at brain level).
- The leader swapping into a sniffing dog.
- `approach` onto the dog's own cell.
- `react` or `hold` during an arrival or notice reaction at controller level.
- Idle when the leader is freed or unbound.
- The bridge available while the leash is exceeded in the same step.
- Whether NPC dogs should get `bridge_lost_trail` on by default (`_init` turns it on).

#### Notes
- Suite 280 passed / 0 failed. Boot smoke exit 0 with zero ERROR lines.
- No ADR violated (0001–0004): no new autoload, no `project.godot` edit, no `class_name`, no RNG.
- All cross-lane edits are listed in `docs/lanes/puppy.md`.

### Coordinator triage (round 1)

These fixes are in scope and need no design decision, so they don't stop for the owner:

- **F1 (Codex blocker 1, verifier sniff-cell note):** generalize the opt-in bridge to a short
  deterministic path (BFS bounded by the leash) so a dog within the leash always walks back.
  It snaps only beyond the leash or when no path exists.
- **F2 (Codex blocker 2):** `describe()` reports an idle activity only while it is visible. A
  sniff ends when the dog is back or gives up, a hop when its tween ends, an in-place sniff after
  `sniff_s`. Cautious `stay_close` is a standing posture. The hop also moves the
  FacingIndicator.
- **F3 (verifier, owner clarification 2):** a scene change keeps HELD. The dog travels with the
  player and is placed beside them, still held, and only `release()` rebinds. A repeated
  `hold()` is a no-op.
- **F4 (Codex blocker 3, non-blocking docs):** `DEV_STATUS.md`, the progress task statuses, the
  handoff file list, and the D-032 / D-033 wording.

Left as non-blocking, for the lane notes:
- the source-scan test (pre-existing from the foundation);
- caching the BehaviorData default;
- NPC dogs having the bridge on by default. This is intended: the controller's own idle sniff
  needs it. The npc lane's lane note is corrected.
