# QA: audio-m1 (newest round on top)

## Round 2: targeted re-verification of fix round 1 (commit 51e10a7)

Reviewer: Codex (`gpt-6-sol`), the reviewer who raised both blockers, read only the fix diff. The fix touches audio paths only (no `scripts/core/`, no lanes.md seam), so per the QA rule the whole-diff reviewers were not re-run.

- Blocker 1 (gameplay sound already playing under pause / after reset): **fixed**.
- Blocker 2 (`AudioCatalog` script error on a `version` of the wrong type): **fixed**.
- Non-blocking: none.
- Verdict: **SHIP**.

Checks run on the fix commit: `core` 189, `opening` 159, `audio` 133 passed, 0 failed; boot smoke 0 `ERROR` lines.

## Round 1: initial review (both reviewers in parallel)

### Verifier (Sonnet subagent)

- Blockers: none.
- Non-blocking: `AudioLevels.save_to` replaced the whole file (dropping other sections), a duplicate design section number, some stale counts, `.playwright-mcp/` not in `.gitignore`.
- Coverage gaps: real encounter pipeline timing, the door on a real transition, crossfade interruption, a failed save.
- Verdict: SHIP.

### Codex

Blockers:
- `audio_director.gd`: a gameplay sound already playing kept playing under the pause menu, and `reset_session()` left an active gameplay cue playing into the title.
- `audio_catalog.gd`: `version` was converted before its type was checked; `"version": {}` raised a script error with `get_errors()` empty.

Non-blocking: `measurements.md` called an offline mix a master-output measurement (narrowed); handoff line count was stale.

Verdict: NO_SHIP, then fixed in 51e10a7 (see round 2). The non-blocking items and the verifier's `save_to` and numbering items were fixed in the same commit.

## Not done

Listening was not done by anyone. Levels and clipping are measured (`measurements.md`), not judged by ear. See OQ-D41..44.
