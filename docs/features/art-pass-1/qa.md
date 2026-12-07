# QA: art-pass-1 PR 2 (art integration), `feat/art-pass-1b`

Two reviewers per round, in parallel, on the whole diff `git diff origin/main...HEAD` (about 290 files): the **Sonnet verifier** (an isolated subagent, review only) and **Codex** (`codex exec -m gpt-6-sol`, review only). Newest round on top. Raw reviewer text is kept outside the repo (`scratchpad/codex_round1.md`, `codex_round2.md`, `codex.md` = round 3).

## Result: SHIP from both reviewers in round 3, no blockers. Fix rounds used: 2 of 2.

| Round | Commit reviewed | Verifier | Codex |
|---|---|---|---|
| 1 | `c145265` | NO_SHIP | NO_SHIP |
| 2 | `5eebe28` (fix round 1 = `f047574`, plus a docs-only merge of main) | **SHIP** | NO_SHIP (one new blocker) |
| 3 | `c832db0` (fix round 2) | **SHIP** | **SHIP** |

## Round 3 (verification of fix round 2, whole diff)

Verifier **SHIP**, Codex **SHIP**. Both confirm the round-2 overlap blocker fixed and tested (`scripts/core/ui.gd` hold count plus generation; `tests/art/test_indoor_framing.gd`: five overlap orders, tree exit, a stale hold) and found no new state-corruption path in the hold and generation logic.
Non-blocking, kept as follow-ups: the cross-lane camera tests compute some expected centres with `FollowCamera.compute_*` instead of absolute numbers (an absolute value for one known cell would strengthen them); placement happens when `play_dialogue` is called, not when its line is shown (cosmetic, input is locked during a dialogue); the toast overlaps a top-anchored dialogue; extra tests the reviewers suggest (a runtime backdrop-load failure, `set_top_anchored` missing on a stub box, an absolute `get_scene_zoom` check of the shipped data).
One real defect found by the verifier **and fixed after the round** (documentation only, so no further review round): the merge of main left stale duplicate rows `D-047` to `D-059` in `docs/DECISIONS.md`; the file was rebuilt from main's version plus exactly my four rows (`D-061`, `D-062`, `D-069`, `D-073`), `git diff origin/main -- docs/DECISIONS.md` now shows those four rows and nothing else, no duplicate ids.

## Round 2 (verification of fix round 1, whole diff because the fixes touch `scripts/core/`)

Verifier **SHIP**: all four round-1 blockers fixed and tested. Codex **NO_SHIP**: the same four fixed, one new blocker: overlapping `play_dialogue` calls could leave the shared dialogue box stuck at the top (the first call to end cleared the flag without restoring the box). The verifier judged the same overlap theoretical (the UI queues dialogue); it was fixed anyway (fix round 2, `c832db0`).

## Round 1

Both **NO_SHIP**. Blockers, all fixed in `f047574`:
1. **Observe toast wider than the 480 px view** (verifier): `UI.toast` had no width limit (the encounter's observe toast is up to about 820 px in Monogram 16). Now wraps at `TOAST_MAX_WIDTH` 440 px; test `test_a_long_toast_wraps_inside_the_view_and_a_short_one_stays_on_one_line`.
2. **A frame with a rejected backdrop half-applied** (Codex): empty or missing backdrop paths are rejected at registry load; a frame is applied whole or not at all. Fixtures and tests added.
3. **A cross-lane assertion weakened** (both): `tests/puppy/test_puppy_m2_boot.gd` asserted only that `pose_cue_enabled` exists; it again asserts the value (`false` for the Retriever boot puppy).
4. **16:10 overclaimed in `progress.md`** (both): removed; real 16:10 coverage is stated as unverified everywhere.
Also fixed from the verifier's list: Cooper's `PoseCue` being left off when configured after `add_child`; an open top-anchored dialogue not resetting on a scene change; the `scene_changed` connection only made in `_ready`; stale or wrong comments and docs (`credits.txt` naming the sofa and the frame, the handoff's 300 s alarm advice, frame margins described as tiles).

## The five other lanes' test changes (the owner asked for explicit verification)

Both reviewers compared the old and new version of each file in all three rounds. Verdict in round 3: **no original behaviour check was removed or made vacuous.**

| File | What changed | Original checks |
|---|---|---|
| `tests/core/test_scene_router.gd` | the house's expected rect and view are the framed ones (zoom 2, rect -16,-32,256,208); outdoors zoom 1 asserted | rollback and camera-follow checks kept, zoom assertions added; the absolute house-centre literal became `compute_position(...)` (slightly weaker oracle, noted) |
| `tests/world/test_camera_focus.gd` | `_assert_restored` takes the scene's zoom (default 1); the house cases expect zoom 2 and the framed rect; one test renamed | parent, zoom, view, limits and current-camera checks all kept, outdoors identical |
| `tests/encounter/test_encounter_camera.gd`, `tests/encounter/encounter_flow.gd` | the camera-on-player helper compares zoom with the current scene's own zoom instead of a literal 1 | target, zoom and no-anchor checks kept; outdoors (where the encounter runs) identical to before |
| `tests/puppy/test_puppy_m2_boot.gd` | `pose_cue_enabled` asserted `false` for the Retriever boot puppy instead of `true` (art retires the cue for real pose art) | real value check restored after round 1; default-on stays pinned in `test_dog_poses.gd`, switching in `tests/art/test_dog_visual.gd` |

`scripts/puppy/dog_controller.gd`, `scripts/npc/npc_actor.gd`, `scripts/core/follow_camera.gd`, `project.godot` and the five tests that assert a `ColorRect` `Body` are **not** in the diff. The dialogue lane's `dialogue_box.gd` `FONT_SIZE` (10 to 16) was judged by both reviewers the minimal necessary change (an explicit label override beats the theme) and honestly reported.

## Coverage, counts and timings (the 120 s alarm kept, never raised)

Every directory run alone under `perl -e 'alarm 120; exec @ARGV' … -s tests/run_tests.gd -- tests/<directory>/` at `c832db0` (the 110 test files of the 8 directories, plus the shared base `tests/test_case.gd`):

| Directory | Passed | Failed | Wall time |
|---|---|---|---|
| `tests/art/` | 164 | 0 | 5 s |
| `tests/core/` | 170 | 0 | 4 s |
| `tests/dialogue/` | 107 | 0 | 1 s |
| `tests/encounter/` | 414 | 0 | 92 s |
| `tests/integration/` | 2 | 0 | 1 s |
| `tests/npc/` | 400 | 0 | 9 s |
| `tests/puppy/` | 487 | 0 | 17 s |
| `tests/world/` | 162 | 0 | 6 s |
| **Total** | **1906** | **0** | slowest 92 s |

Boot smoke (`--headless --path . --quit-after 300`): exit 0, 2.5 s, 0 ERROR lines. The same eight groups were re-run independently by both reviewers in round 3 with the same counts. Earlier, a fresh clone of the branch (commit `9c9f19e`): import 2.0 s, whole suite in one run 1898 passed 0 failed in 2 min 15 s (over the 120 s alarm, which is why the suite is run by directory, OQ-D16), boot 2.4 s, no untracked file after the import.
One flake observed, not a regression: `tests/encounter/test_controller_actions.gd` (contact at tier 2) failed once while another Godot process ran at the same time; it passed alone three times and in a clean directory run, and nothing in the diff touches `scripts/encounter/`.

## Not verified (stated plainly)

- **PD-1 final acceptance** is the owner's in-game check and stays pending.
- **Real 16:10 coverage is unverified:** no 16:10 frame exists (the window kept its 16:9 shape in the capture environment). Fullscreen is likewise only the owner's check.
- The **export check is pending exports-e1**, not passed (OQ-D3, OQ-D5, OQ-D6).
- The captures were taken at the 16:9 base view only and checked by eye.

---

# Earlier: QA of art-pass-1 PR 1 (import proof, merged as #8)

## Round 1 (2026-11-17): Sonnet verifier + Codex, in parallel, on `0ae9dc6`+1 (docs and tests only)

**Verdicts: verifier SHIP, Codex SHIP. No blockers from either.**

### Verifier (Sonnet subagent)
- **Blockers:** none. Art tests ran 8 passed; no Godot process left behind. Credit hashes match the package checksums; authors and URLs match the package CREDITS.md.
- **Non-blocking:**
  - Clone counts differed between `docs/lanes/art.md` and D-060. *Fixed: art.md lists each clone and sandbox state.*
  - "Any editor-mode launch" / "GUI editor" generalised beyond what was observed. *Fixed: D-060 and art.md say `--import` and `--editor` were observed, the rest inferred.*
  - "launchd restarts them" stated as fact next to an unverified fix. *Fixed: "expected to restart".*
  - "Headless import hangs" remains in OQ-D8 and `docs/technical-design.md` §8. *Fixed: OQ-D8 marked superseded; technical-design added to the integrator's paste list in art.md.*
  - `.uid` files for `tests/art/` are committed while `main` tracks none. *Kept, disclosed (integrator decision).*
  - `state.json` carries an absolute worktree path. *Same as the other features' tracked state.json files.*
- **Coverage gaps:** multi-file missing-set check; vacuous passes of the gated tests when the import is missing (documented as `600 passed, 1 failed`); the font `.import` params are asserted through the loaded `FontFile`, not the `.import` text; `valid=false` imports. *Follow-ups, not blockers.*

### Codex (gpt-6-sol)
- **Blockers:** none. Codex re-derived `601 passed, 0 failed` with the import and, in a fresh scratch checkout without it, `600 passed, 1 failed` with the stated message and no script error.
- **Non-blocking:**
  - `state.json` commits an absolute path containing a username. *Same as the other features' tracked state.json; no secret.*
  - D-060 timings and the stack finding cannot be re-derived from the diff. *The procedure and commands are in `docs/lanes/art.md`; the stack frames are quoted there. Logs stay in the scratchpad, outside the repo.*
  - The visible-pixel assertion was skipped when `get_image()` returned nothing. *Fixed: the test now reads the source PNG, so the check always runs.*
- **Suggested tests:** make the pixel check unconditional (done); remove one imported cache file and confirm one clear failure (the missing-import path is already unit-tested on a stale `.import`).

### Fix round (doc wording and one test; no behavior change)
Touched `docs/lanes/art.md`, `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `tests/art/test_import_proof.gd`. Art tests 8 passed after the change; full suite rerun before commit. Per the QA rule, only the reviewers' own points were re-checked; no shared behavior changed.
