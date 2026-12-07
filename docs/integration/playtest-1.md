# Integration record: combined playtest 1 (closed 2026-12-03)

Final record of the temporary integration branch that combined npc-m2 (PR #7), the Emma & Cooper encounter (PR #9) and
the art import proof (PR #8) before they were merged one at a time. The temporary branches and worktree are removed. This
file keeps what was learned.

## Outcome
- PR #8 (art import proof), PR #7 (npc-m2) and PR #9 (encounter-emma-cooper) merged on 2026-12-03, in that order, as merge commits
  (`94d69e7`, `57c8405`, `ce4d24d`). Each branch carried its own fixes before merging, so `main` needed no integration commit.
- The owner played the encounter debug scene (owner playtest 1). The fixes that followed (E after F8 mid-conversation, a
  readable key list, visible Cooper and emotes, teardown closing only the dialogue it opened) were reviewed by the verifier and
  Codex (SHIP at `a02ee8a`, encounter head `3f2b528`). **The owner accepted the encounter fix on that debug feedback and the
  reviewer QA, without another manual retest.** No further manual-playtest gate was added.

## Conflicts and how they were resolved (all carried into the PRs before merging)
| File | Resolution |
|---|---|
| `data/npcs/emma.json` | Both kept: the encounter's greeting text ("Aww, is that your puppy? He's adorable!") and npc-m2's `step_time_s` 0.30. Notice radius stays 2. |
| `docs/DECISIONS.md` | Ids in order: D-044..D-046 (npc-m2), D-047..D-059 (encounter), D-060 (art), A-019..A-021 (npc-m2), A-022..A-025 (encounter). |
| `docs/DEV_STATUS.md`, `OPEN_QUESTIONS.md` | Lane rows and counts merged. OQ-D1, OQ-D2 and OQ-D10 are in Resolved. |
| `docs/technical-design.md`, `docs/workflow/lanes.md` | npc-m2's routine and memory rows, the encounter's `npc_actor` row (control and talk override), then the encounter rows. |
| Art `D-055` | Collided with the encounter's `D-055` (S8 staging). Art's decision is **D-060** everywhere. |
| `scripts/npc/npc_actor.gd`, `tests/npc/test_npc_db.gd` | Textual auto-merge, checked by reading: pace comes from `step_time_s`, and `release_control()` calls `routine.start_cooldown()`. |

## Integration fixes (tests only, no production code)
- `tests/integration/test_emma_combined.gd`: Emma's shipped data (pace 0.30, notice radius 2, cooldown 8 s, the encounter's greeting
  text), and a fresh full 8 s cooldown with the greeting disarmed after the encounter's control of her ends.
- `tests/encounter/test_controller_staging.gd`: `test_greet_stages_at_emmas_shipped_pace` (every other encounter test ran the movers
  at 0.02–0.1 s).
- Verified on `main` after the merges: both files and `3f2b528` are on `main`, and all three tests pass.

## Import, UID and onboarding handling (applied through PR #8)
- The import step (`--import`, once per clone or worktree, in every lane) is in `CLAUDE.md`, `README.md`, `technical-design.md` §8 and
  `lanes.md`. OQ-D6 stays open for CI and exports.
- `.uid` files are tracked and never ignored: one baseline commit (84 files) in PR #8, and each lane commits the `.uid` of the scripts it
  adds (npc-m2 9, the encounter 37 plus the integration test). `icon.svg.import` and `placeholder_tiles.png.import` are tracked so an
  imported worktree is clean.

## Results on merged `main` (`ce4d24d`, 2026-12-03)
| Step | Result |
|---|---|
| `--import` | exit 0, 2 s, tree clean afterwards |
| Suite | exit 0, **1293 passed, 0 failed**, **110 s** against the 120 s alarm |
| Boot smoke | exit 0, 0 `ERROR` lines |
| Encounter debug scene (headless boot) | exit 0, 0 `ERROR` lines |

The margin under the alarm is thin (OQ-D16). If a slower run exits 142, split the suite into directory groups (`-- tests/core tests/dialogue`,
then `tests/encounter`, then `tests/npc tests/puppy tests/world tests/art tests/integration`) to tell timing from failures.

## PD-5
Settled with npc-m2 (PD-5 in `docs/mvp-plan.md` §0, "Settled"): 8 s from the greeting bubble, one greeting per approach, a fresh 8 s after a
conversation and after the encounter's control ends, Emma's pace 0.30 s per tile (provisional).
