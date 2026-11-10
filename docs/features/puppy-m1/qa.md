# QA: puppy-m1

Newest round on top. Both reviewers run every round: the verifier (an Agent subagent on Sonnet)
and Codex (`gpt-6-sol`), per `CLAUDE.md` "Pipeline in this project".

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
  tested, but D-031 still says "only `release()`".
- `DEV_STATUS.md` hasn't been updated yet (line 84 still lists `placeholder_puppy`). D-024 and
  D-027 still name `PlaceholderPuppy` (historical; a "superseded by D-031" pointer would help).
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
  handoff file list, and the D-030 / D-031 wording.

Left as non-blocking, for the lane notes:
- the source-scan test (pre-existing from the foundation);
- caching the BehaviorData default;
- NPC dogs having the bridge on by default. This is intended: the controller's own idle sniff
  needs it. The npc lane's lane note is corrected.
