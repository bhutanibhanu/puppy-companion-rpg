# QA: art-completion

Newest round on top. Reviewers: a Sonnet verifier subagent and Codex (`gpt-6-sol`), per CLAUDE.md.

## Round 1 fixes and targeted verification (Codex reading the fix diff): SHIP

Fix commit: "art-completion QA round 1". Codex's targeted check: **Blockers: none. Verdict: SHIP.**
- Non-blocking, fixed: `docs/lanes/art.md` still described the old depth rule (corrected).
- Non-blocking, left: the revised Cooper test does not separately prove that `z_index` takes priority over y (the z-case keeps the person lower on screen too).

The Sonnet verifier had raised no blocker, so it was not re-run (the fix touches art-owned files only: `dog_visual.gd`, its test, docs).

## Round 1: initial review (both reviewers, in parallel)

### Codex: NO_SHIP (two blockers, both fixed)

- **Blocker:** `assets/actors/dog_visual.gd` made Cooper (`z_index` 1) peek when Emma was lower on screen, against design §3 ("the rule must leave him alone"); `test_dog_peek.gd` asserted the opposite. **Fixed:** `stands_in_front` is now the draw order (a higher `z_index`; the same `z_index` compares y); the test asserts Cooper is left alone; the finding that Cooper is painted over Emma's face became **OQ-D81** for the owner (a one-clause slide is available). D-140, art.md and the handoff say so.
- **Blocker:** `handoff.md` was git-ignored (`.gitignore` matches `HANDOFF.md` case-insensitively). **Fixed:** force-added, like the other lanes' handoff files.
- Non-blocking: the handoff said "every fur has its own silhouette" (the two furs of a breed share one): reworded. `credits.txt` section label said "emotes": now "Tiles and people".
- Suggested tests (not added): Cooper's real encounter placement keeps a zero offset; uncovered puppy pixels throughout a real downward walk (covered by the movie-mode measurement, not by a test).

### Sonnet verifier: SHIP (no blockers)

- Non-blocking, handled: Cooper contradicted the design (the Codex blocker above, fixed); the bubble anchor (`get_rect()`) does not follow the peek (now listed as a known limit in `docs/lanes/art.md`); stale CREDITS.md wording on the Kenney Indoor sheet's "stand-in couch" (fixed); the DEV_STATUS count (fixed).
- Non-blocking, recorded and left: reversal jitter when the cover flickers (no hysteresis); the peeked picture overlaps a wall's edge by up to 12 px (documented); cover detection checks `visible`, not `is_visible_in_tree()`; the sleep silhouette bar (0.03) is weak by design (a curled dog is a ball); the 0.70 coverage bar measures idle frames, the 0.66 worst frame is from the real walk (measured in movie mode).
- Coverage gaps noted: several covering actors at once; a dog without a placed `GridMover`; a freed or hidden sibling; `EmoteIcon` without a `Visual`; walk, happy, sit and sleep frames; Cooper following Emma through the real trail.
- Contracts verified: no change to `breeds.json`, `scripts/`, `project.godot`, the pose table and sheet names, `play_homecoming` ids, `NpcActor.get_body`, the emote ids, `emotes.json` keys or Cooper's `z_index`; every shipped asset is credited; the props atlas indices 10 to 15 match the table pieces.
