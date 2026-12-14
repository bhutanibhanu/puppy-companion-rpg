# CLAUDE.md — Puppy Companion RPG

Project-wide rules for every Claude session, in every worktree. This file lives on `main`,
so every new worktree branched from `main` gets it.

## North star (read first)

We're building **the puppy's first outing**: a complete, enjoyable, presentable game of about
ten minutes that ends after coming home and reflecting on the walk (spec 06).

- **Authoritative plan:** [`docs/mvp-plan.md`](docs/mvp-plan.md). It holds the scope, lane order
  and dependencies, quality rules, acceptance checks (`AC-n`) and pending owner decisions (§0).
  Read it before scoping, planning or building.
- **Required reading for every lane** (mvp-plan §11): the plan; the owner-decision specs
  [`06`](docs/specs/06-owner-decisions-2026-11-16.md) and
  [`07`](docs/specs/07-owner-decisions-2026-11-16.md), [`08`](docs/specs/08-owner-decisions-2026-12-03.md)
  (temperament and stats) [`09`](docs/specs/09-owner-decisions-2026-12-07.md) (leash attachment) and [`10`](docs/specs/10-owner-decisions-2026-12-07.md) (house framing accepted), the art-direction spec
  [`05`](docs/specs/05-art-direction.md) (for anything visual), and the specs your lane row cites; [`docs/workflow/lanes.md`](docs/workflow/lanes.md)
  (ownership, contracts, shared interface §11); `docs/GAME_DESIGN.md`; `docs/lanes/<lane>.md`.
- **Precedence:** specs (a newer approved spec supersedes older requirements only where it
  explicitly amends them, and an art spec governs art only) → mvp-plan → lanes.md →
  DECISIONS / OPEN_QUESTIONS → lane notes, feature folders and older notes.
- **Plan alignment:** every `docs/features/<slug>/design.md` starts with
  `Plan alignment: mvp-plan @ <sha> · serves AC-… · beats … · pending: …`.
- **Phase boundaries:** check `origin/main` for planning-doc changes and reread what changed.
  Sync the worktree when integration or relevant changes require it, then run the checks.
  Escalate material scope or contract conflicts.
- Never build a `[pending]` item as if decided. Work outside the plan → stop and ask. Only a
  planning chat changes the plan, on `main`, with the owner's approval.

## Project basics

- Godot 4.7.2, GDScript only. Binary: `/Applications/Godot.app/Contents/MacOS/Godot`.
- Specs from the design team: `docs/specs/` (source of truth, never edit).
- Feature work runs through `/pipeline` in a worktree per milestone (`feat/<slug>`).
- **Lanes:** who owns which paths, merge rules, the contract-change protocol and the core API
  summary are in [`docs/workflow/lanes.md`](docs/workflow/lanes.md). Chat openers per lane:
  [`docs/workflow/lane-prompts.md`](docs/workflow/lane-prompts.md). Only edit paths your lane
  owns. Lane notes go in `docs/lanes/<lane>.md`.

## Where to read

- Specs: `docs/specs/01-technical-handoff.md` (game + tech handoff),
  `02-encounter-spec-v1.md` (Emma & Cooper encounter), `03-npc-memory-routines.md` (NPC
  routines and memory, v2), `04-owner-decisions-2026-11-09.md` (dialogue style, Day 1 gating),
  `06-owner-decisions-2026-11-16.md` (the first outing), `07-owner-decisions-2026-11-16.md`
  (saving deferred, camera-fix deferred), `05-art-direction.md` (art direction, approved with art
  package v1.1, 2026-11-16), `08-owner-decisions-2026-12-03.md` (temperament assigned randomly, debug-only
  stat controls), `09-owner-decisions-2026-12-07.md` (leash attachment, PD-4 Option A), `10-owner-decisions-2026-12-07.md` (house framing accepted, PD-1).
  Confirmed gameplay summary: `docs/GAME_DESIGN.md`.
- Code map, scene tree, data flow: `docs/technical-design.md`. Visual and sprite-sheet
  contract: `docs/visual-direction.md`. **Plan (authoritative): `docs/mvp-plan.md`.** Big decisions:
  `docs/adr/`. Every technical decision: `docs/DECISIONS.md`.
- Each script's header comment is its full contract.

## Commands

Run from the repo (or worktree) root. Wrap every headless run in `perl -e 'alarm 120; exec @ARGV'`:
headless Godot runs have hung in this environment (a test awaiting a signal that never comes,
`--import`), and macOS has no `timeout`. Exit 142 means the alarm killed it.

| What | Command | Expect |
|---|---|---|
| Test suite (bounded groups) | The whole suite (about 2700 tests) no longer fits one 120 s process (about 5 minutes in one), so it runs in 7 groups, each its own process under the 120 s alarm and each at most about 80 s (the opening and day groups were split on 2026-12-10, home-actions T7b). Run this command with one group's filters each time: `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- <group filters>`, the groups being, in order, (1) `-- tests/puppy/ tests/npc/ tests/art/ tests/audio/ tests/dialogue/ tests/world/ tests/integration/ tests/core/`; (2) `-- tests/encounter/test_branches.gd tests/encounter/test_controller_actions.gd tests/encounter/test_controller_greeting.gd`; (3) `-- tests/encounter/test_cleanup.gd tests/encounter/test_completion.gd tests/encounter/test_controller_core.gd tests/encounter/test_controller_staging.gd tests/encounter/test_director.gd tests/encounter/test_encounter_camera.gd tests/encounter/test_encounter_db.gd tests/encounter/test_encounter_talk.gd tests/encounter/test_encounter_test_scene.gd tests/encounter/test_fixture_helpers.gd tests/encounter/test_npc_control.gd tests/encounter/test_npc_talk_override.gd tests/encounter/test_observation.gd tests/encounter/test_post_encounter_notice.gd tests/encounter/test_rollback.gd tests/encounter/test_rules_outcomes.gd tests/encounter/test_rules_zones_tiers.gd tests/encounter/test_session.gd tests/encounter/test_stage.gd tests/encounter/test_staging_other_npc.gd tests/encounter/test_talk_after_encounter.gd`; (4) `-- tests/opening/test_begin_game.gd tests/opening/test_character_screen.gd tests/opening/test_creation_state.gd tests/opening/test_credits_entries.gd tests/opening/test_cue_integration.gd tests/opening/test_first_meeting.gd tests/opening/test_first_spawn.gd tests/opening/test_leash_attach.gd tests/opening/test_leash_reachability.gd tests/opening/test_menu_list.gd tests/opening/test_new_game.gd tests/opening/test_opening_dialogue.gd tests/opening/test_opening_flow.gd tests/opening/test_pause_menu.gd tests/opening/test_preview.gd tests/opening/test_puppy_screen.gd tests/opening/test_start_modes.gd tests/opening/test_title_screen.gd`; (5) `-- tests/opening/test_home_actions_lifecycle.gd tests/opening/test_home_actions_wiring.gd tests/opening/test_home_feeding.gd tests/opening/test_home_first_meeting.gd tests/opening/test_home_gates.gd tests/opening/test_home_guidance.gd tests/opening/test_home_leash.gd tests/opening/test_home_outdoor_readability.gd tests/opening/test_home_progress.gd tests/opening/test_home_prep_flow.gd tests/opening/test_home_props.gd tests/opening/test_home_rest.gd tests/opening/test_home_sequence.gd tests/opening/test_home_sequences_data.gd tests/opening/test_home_toy.gd`; (6) `-- tests/day/test_complete_outing.gd tests/day/test_day_content.gd tests/day/test_day_data.gd tests/day/test_day_flow_core.gd tests/day/test_day_flow_finish.gd tests/day/test_day_flow_prompt.gd tests/day/test_gate_session_reset.gd tests/day/test_main_install.gd tests/day/test_outing_homecoming.gd tests/day/test_outing_reentry.gd tests/day/test_reflection_home_real.gd`; (7) `-- tests/day/test_claim_lint.gd tests/day/test_complete_outing_pages.gd tests/day/test_end_card.gd tests/day/test_end_card_layout.gd tests/day/test_end_card_pages.gd tests/day/test_home_facts.gd tests/day/test_opening_reset.gd tests/day/test_outing.gd tests/day/test_playtime_clock.gd tests/day/test_reflection_emma.gd tests/day/test_reflection_home_actions.gd tests/day/test_reflection_home_and_changes.gd tests/day/test_reflection_matrix.gd tests/day/test_reflection_mrs_wilson.gd tests/day/test_reflection_rules.gd tests/day/test_reflection_sources.gd tests/day/test_reflection_truth.gd tests/day/test_reflection_walk.gd tests/day/test_reflection_wilson_path.gd tests/day/test_return_cycle.gd`; This list is `GROUPS_LIST` in `docs/workflow/export-check.sh`, and the two must stay equal. A group lists whole directories ending in `/` or full `.gd` paths, never a bare prefix (run_tests.gd matches by substring). Every `tests/**/test_*.gd` file must be in exactly one group: `docs/workflow/export-check.sh --check-groups-only` (seconds, no Godot) fails on an unassigned file, a file matched twice or a listed file that no longer exists, and the export check also compares each group's PASS lines and the total with the discovered `func test_` count. A new test file goes into a group (the check names it). | Every group `N passed, 0 failed` with N > 0, exit 0. Exit 142 is the alarm (a timeout), never a pass. `push_error` lines from error-path tests are expected. |
| Filtered tests | the suite command plus `-- <path-substring> ...` | Only matching test files run. |
| Export (development build) | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release macOS builds/macos/PuppyCompanionRPG-dev.zip` (and `Web builds/web/index.html`). Needs the 4.7.2 export templates (installed once outside the repo) and a prior import. | Exit 0, the file exists. Unsigned, not notarized (`docs/workflow/exports.md`). |
| Check a build | `docs/workflow/export-check.sh <repo> <new scratch dir> [branch]`: a fresh clone, import, the suite in bounded groups, boot smoke, exports, a packed-file probe, an exported-app boot and play check. | `PASS`, about 3 minutes plus the suite (five groups, about 5.5 minutes measured 2026-12-08). Any file type the game reads at runtime must be in `include_filter` in `export_presets.cfg` (`tests/core/test_export_presets.gd` checks it). |
| Boot smoke | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300` | Exit 0 and zero `ERROR` lines. |
| Import art | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import` | Exit 0 in a few seconds. Run once in **every** new clone or worktree, and again after pulling new art, whether or not the lane edits art. Needed before texture-dependent tests and before the boot smoke once any scene references a real PNG or font (D-060, `docs/lanes/art.md`). |
| Play | `/Applications/Godot.app/Contents/MacOS/Godot --path .` (or open the folder in the editor, F5) | Boots into the graybox house. |

Run the suite before every commit, and the boot smoke when scenes or boot code change.
Don't leave Godot processes running.

## Code conventions

- **Exactly four autoloads** (`Events`, `GameState`, `SceneRouter`, `UI`). Never edit
  `project.godot`. A config test fails if an autoload is added (D-004).
- **No `class_name`** on scripts others reference. Use `const X := preload("res://...")`, and
  `const Self := preload(<own path>)` inside a script (D-017). The global class cache needs
  `.godot/`, which a fresh clone doesn't have.
- **Logic in `RefCounted` classes, nodes thin, deterministic** (no RNG in core logic) (D-014).
- **Loaders never crash or half-apply:** validate before side effects, `push_error` naming the
  file and record, keep messages in `get_errors()` (D-027).
- **Input:** the UI facade reads its keys in `_input` and marks them handled. Gameplay key
  events use `_unhandled_input`. Movement is polled each `_process`. `GridMover` never reads
  input or locks (D-021, D-025). Input locks are a set of per-owner reasons (D-018).
- **Grid:** actors vacate the grid before they are freed. Blocked moves only turn, never
  push (D-020).
- **Camera:** call `FollowCamera.refresh()` after changing `zoom` (D-023).
- **Art:** strictly free. Real PNGs and fonts need one scripted import per clone or worktree (see
  Commands, D-060), because `.godot/imported/` is gitignored. Commit each `.import` file and every
  `.uid` file next to a script (never ignore `*.uid`). Never set a node's `texture_filter` to Linear. A
  fur palette-ramp change to `breeds.json` is a contract change (OQ-D12). CI and export coverage of
  the import step is still open (OQ-D6, OQ-D5, OQ-D3).
- **Tests:** `tests/**/test_*.gd` extending `res://tests/test_case.gd`, `test_*` methods,
  strict `assert_eq`. Every `await` has a frame or time budget. Inject fresh
  `SceneRouter`/`UI` instances (`preload(...).new()`) instead of using the autoloads, and inject
  the fresh UI into any world's Interactables. Restore `GameState` after changing it
  (`new_game()` + `from_dict(saved)`). Pattern: `tests/core/test_main_boot.gd` (D-015, D-027).
- `scripts/core/` is shared contract. Change it only through the contract-change protocol in
  `docs/workflow/lanes.md`, never in passing.

## Pipeline in this project (owner's standing instructions)

These project rules sit on top of the user-level `/pipeline`, `/build` and `/ship` skills. Where
a skill asks for approval that these rules already give, these rules win. The skills
themselves are unchanged.

**One chat per lane, start to finish.**
- Start a lane from the main checkout (`~/dev/puppy-companion-rpg`, on `main`) with
  `/pipeline <slug>`. Resume a lane from its own worktree with `/pipeline` (no slug).
- **No duplicate worktrees.** Before Scope creates anything, run `git worktree list` and
  `git show-ref --verify refs/heads/feat/<slug>`. If the lane's worktree already exists,
  don't create one: enter it and resume from its `state.json`. If the branch exists without a
  worktree, stop and ask.
- Before creating the worktree, run `git pull --ff-only origin main` in the main checkout.
  Create it at `../puppy-companion-rpg-<slug>` on `feat/<slug>`, branched from `main`.
- **Right after `git worktree add`, switch this session into the worktree** with the
  `EnterWorktree` tool (`path` = the new worktree's absolute path; load it with ToolSearch
  `select:EnterWorktree` if it's deferred). Check `pwd` and `git branch --show-current`
  before writing anything. **Never write or commit a lane's files in the main checkout.** If
  `EnterWorktree` fails, stop and tell the owner to run
  `cd ../puppy-companion-rpg-<slug> && claude`, then `/pipeline`.
- **After the worktree exists, run the import step once there** (Commands table), in every lane,
  including lanes that don't edit art. Once real art is on `main`, tests that load textures (and the
  boot smoke, once scenes reference art) fail without it, and those failures are not the lane's.
- When Scope's handoff says "run `/pipeline` again from that worktree", don't stop. You're
  already in it, so continue in this chat.

**Milestone mode: uninterrupted after plan approval.** Owner checkpoints:
1. Approve `design.md`.
2. Approve the plan (`progress.md`).
3. Review the PR.
4. Merge it. Only the owner merges.

Between checkpoint 2 and the PR, don't ask for approval:
- **Build:** commit each task once it's verified. The coordinator reruns the suite (plus the
  boot smoke when scenes or boot code changed) on green, one commit per task. Post one
  progress line per task.
- **Verify + QA:** run it automatically, following the QA rule below (mvp-plan §9).
- **If both say SHIP with no blockers:** set `approved` and run `/ship`. It pushes the branch
  and opens the PR. Post the PR body after opening, and the owner reviews it on GitHub.
  Then stop.
- **If there are blockers:** when they're inside the lane's scope and need no design
  decision, add fix tasks to `progress.md`, build them, and verify them as the QA rule says.
  At most 2 fix rounds.

**Stop and ask** when any of these happens:
- A task is ambiguous or blocked.
- Tests stay red after 2 fix attempts.
- A change is needed outside the approved plan: a `scripts/core/` or cross-lane seam change
  that isn't listed, or another lane's paths.
- A gameplay decision is reserved for the design team (spec 01 §8). Record a reversible
  assumption plus an open question instead.
- The gitleaks hook fires.
- Codex or another tool fails.
- QA is still not SHIP after 2 fix rounds.
- The tree is dirty at a phase boundary, or a step is destructive.

**QA rule (spec 06 §2.2, mvp-plan §9):** one initial review per lane, with both reviewers in
parallel. After fixes, targeted verification only: the tests for each fix, plus the reviewer
who raised it, reading just the fix diff. Re-run both reviewers on the whole lane diff only
when a fix affects shared behavior (`scripts/core/`, a lanes.md §4/§11 seam, saved or memory
data, another lane's paths). Blockers: crashes or errors, wrong player-facing behavior, state
corruption, duplicate rewards, broken import or build paths, spec or contract violations, and
new logic without tests. Doc wording and stale counts are follow-ups. Scale testing to the
change (mvp-plan §9).

**QA reviewers:**
- **Verifier:** an Agent tool subagent with `model: sonnet`, using the skill's verifier
  prompt. Review only.
- **Codex:** run the skill's prompt with this working invocation (verified 2026-11-09). Write
  the output to a scratch file, then assemble `qa.md` with the newest round on top:
  `NODE_OPTIONS=--max-old-space-size=4096 codex exec -m gpt-6-sol "<prompt>" < /dev/null > <scratch>/codex.md 2> <scratch>/codex.err`
  - `< /dev/null` is required, because otherwise `codex exec` waits on stdin forever.
  - `-m gpt-6-sol` is required, because the configured default isn't available on this
    ChatGPT account.
  - The `NODE_OPTIONS` override works around a stale `--require` from the terminal wrapper.
  - If Codex fails, stop and report the stderr tail.

**Pausing and resuming:** state lives in the lane's committed `state.json` and `progress.md`,
so a lane can stop at any point. Resume with `cd ../puppy-companion-rpg-<slug> && claude`,
then `/pipeline`. Use `/checkpoint` only when stopping mid-task with uncommitted work.
Cross-lane "later" items go in `REMINDERS.md` via `/reminder` (untracked, main checkout).

**Seeing the game (read [`docs/workflow/seeing-the-game.md`](docs/workflow/seeing-the-game.md)
before any capture; black windows have cost the owner time repeatedly):** headless runs render
nothing. Copy the template `docs/workflow/capture_probe.gd`, run it **without `--headless`**
(`--write-movie <scratch>/capN/f.png --fixed-fps 30 --max-fps 30 --quit-after N`, a new folder
per attempt, never `rm -rf`), and check the frames with `docs/workflow/frame_check.gd` before
using or reporting them. Never `preload()` a game scene at the top of a `-s` probe (autoloads
aren't registered yet, so the window stays empty), and ignore the first 20 frames (the
SceneRouter fade). If frames are still empty after two tries, stop and report it.

## Sync docs (GitHub ↔ design conversation)

The owner syncs a separate game-design conversation through these files on GitHub `main`.
Keep them accurate. Update them **on the same branch as the work** so merges carry them.

| File | Holds | Update when |
|------|-------|-------------|
| `docs/GAME_DESIGN.md` | Confirmed gameplay requirements, summarized with spec § citations | Only when the design team confirms new gameplay (a new spec, or an explicit owner instruction). **Never change a confirmed gameplay decision on your own.** |
| `docs/DECISIONS.md` | Technical decisions, deviations from specs, reversible assumptions | In the same commit or task as the decision. Mark `planned` on a feature branch and flip to `active` when it merges. |
| `docs/OPEN_QUESTIONS.md` | Unresolved gameplay (design team) and development questions | When a question arises. Move it to Resolved, with a pointer, when answered. |
| `docs/DEV_STATUS.md` | Progress, what works, architecture, tests | At every milestone boundary: before `/ship` opens the PR, and whenever a milestone's status changes. |

Rules:
- **New design spec pasted?** Save it verbatim as `docs/specs/NN-<slug>.md` with the
  standard "source of truth, do not edit" header. Then update `GAME_DESIGN.md`, and add its
  open questions and any foundation/lane impacts.
- **Gameplay vs technical:** spec 01 §8 lists what dev may decide alone. Anything else goes to
  `OPEN_QUESTIONS.md` with a reversible assumption in `DECISIONS.md`, not a decision.
- **Before `/ship`:** confirm all four docs reflect the milestone, then commit them with it.
- `docs/mvp-plan.md` is the authoritative plan. Only a planning chat edits it (on `main`, with the
  owner's approval). Lanes never do, and the plan holds no status (that's `DEV_STATUS.md`).
- `docs/decision-log.md` is only a pointer (the specs cite it). Don't write entries there.

## Git and GitHub

- Remote: `origin` = `https://github.com/bhutanibhanu/puppy-companion-rpg` (private). Shared
  by all worktrees.
- Push completed milestones: the feature branch is pushed when `/ship` opens its PR, and the
  owner merges to `main`. Push `main` after any direct commit to it. Never force-push `main`.
- **Secrets:** never commit `.env*`, keys, keystores, export credentials, or
  `.claude/settings.local.json`. The `.githooks/pre-commit` gitleaks scan blocks secrets. If it
  fires, stop and tell the owner. **Never bypass it with `--no-verify`.**
- New clone? Run `git config core.hooksPath .githooks` once. It covers all its worktrees.
