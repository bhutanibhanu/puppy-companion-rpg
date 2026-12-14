# Dev status

_Last updated: 2026-12-14 (polish pass complete with open items, coordination review R12; R10c acceptance capture recorded; reflection-m2 T10 merged PR #26 `9606855` (coordination review R10h), implementation complete, acceptance recorded separately; merged main re-verified 3224 passed in 7 groups; home-actions merged PR #25 `ad7e1c3` on an owner exception (Codex round-4 NO_SHIP accepted as OQ-D147, coordination review R10f); merged main re-verified 3207 passed in 7 groups; reflection T10 can now consume the published home facts; art-quality merged as PARTIAL (PR #24, `9ac816d`, coordination review R10d; owner stopped the art lane, OQ-D130; merged main re-verified 3061 passed); reflection-m2 merged as PARTIAL (PR #23, `400ed28`, coordination review R10c; T10 open; merged main re-verified 3031 passed); camera-fix merged (PR #22, `37a3805`, coordination review R10b; merged main re-verified); npc-m5 merged (PR #21, `16255dc`, 2026-12-08); overnight integration by the coordinator under the owner's merge authorization and coordination reviews R4–R6: test-suite split landed on `main` (`b3c603f`); art-completion merged (PR #18, `1ac49a1`); npc-m4 merged (PR #19, `1bf4b06`); day-flow merged (PR #20, `f34a7e6`); npc-m3 merged (PR #16, `e38cbf6`, 2026-12-08, merged by the overnight coordinator under the owner's merge authorization and coordination review R2); audio-m1 merged (PR #17, `03897c1`, 2026-12-08); exports-e1 merged (PR #14, `e63694e`, 2026-12-07); art-pass-1 PR 2 merged (PR #12, `370aadd`, 2026-12-07); puppy-m2 merged (PR #11, `6b80934`, 2026-12-07); world-m2 merged (PR #10, `180ca4a`, 2026-12-07); 2026-12-03: art-pass-1 PR 1 (PR #8), npc-m2 (PR #7) and encounter-emma-cooper (PR #9) merged; first-outing plan adopted 2026-11-16: `mvp-plan.md`, spec 06) · Describes `main` after `foundation` (PR #1, `7dd57ab`),
`dialogue-m1` (PR #2, `6113f91`), `puppy-m1` (PR #3, `16fe0f0`), `world-m1` (PR #4, `b6ea4d3`),
`display-fill` (PR #6, `80534ce`), `npc-m1` (PR #5, `11e07df`), `art-pass-1` PR 1 (PR #8, `94d69e7`), `npc-m2` (PR #7, `57c8405`), `encounter-emma-cooper` (PR #9, `ce4d24d`), `world-m2` (PR #10, `180ca4a`) `puppy-m2` (PR #11, `6b80934`) and `art-pass-1` PR 2 (PR #12, `370aadd`) merged. Items marked
**dialogue-m1** came with PR #2, **puppy-m1** with PR #3, **world-m1** with PR #4, **npc-m1** with
PR #5. **encounter-emma-cooper** came with PR #9 (merged 2026-12-03). **world-m2** came with PR #10 and **puppy-m2** with PR #11 (both merged 2026-12-07)._

## Summary

- **Foundation:** done and merged to `main` (PR #1, 2026-11-09). 16 tasks, one commit per task
  (code T1–T12, docs T13–T14, QA fixes T15–T16). QA round 3 passed (Codex and verifier both
  SHIP). The owner signed off on the controls in a play-test.
- **Playable build:** the graybox on `main`. You boot into the house and can walk
  outside and back with the puppy following, idling by temperament when you stop. (That was the foundation. Since then: real art, the title and creation menus, NPCs, the encounter and the opening, see below.)
- **dialogue-m1:** merged to `main` (PR #2, 2026-11-10). It adds data-driven branching
  dialogue (JSON in `data/dialogue/`, conditions and effects, a UI-free runner, a director on the UI seam that
  Main installs) and the Day 1 home content. 8 tasks, one commit each. QA round 1: verifier and
  Codex both SHIP. In play nothing changes yet: the data dialogues start once world-m1 and
  opening-flow wire the ids (see `docs/lanes/dialogue.md`).
- **puppy-m1:** merged to `main` (PR #3, 2026-11-10, integrated with dialogue-m1 first). The dog controller and behavior FSM replace the placeholder puppy: idle flavor by
  temperament, emotes, notice and arrival reactions, `describe()`, NPC-dog mode, and the
  `hold` / `approach` / `retreat` / `release` / `react` hooks. 8 tasks plus 2 QA fix rounds; QA
  rounds 3 and 4 (integration): verifier and Codex both SHIP. The owner's play check of the feel
  is still to come (OQ-D8, OQ-D9).
- **world-m1:** merged to `main` (PR #4, 2026-11-11, squash merge). The first real layouts: a cozy 14×10
  home with four Interactables wired to the dialogue data, a 48×28 neighborhood (4 houses,
  road with crosswalks, fenced park with path loop, bench and pond, an 18×10 encounter meadow),
  the 8 `waypoint:` markers agreed with npc-m1 (D-035), per-prop tiles (D-034) and an encounter
  camera focus helper (D-036). 8 tasks, one commit each. QA round 1: verifier and Codex both
  SHIP. The owner approved the layouts as the initial playable version; their visual feel is
  reviewed in playtesting and refined in the art pass.
- **display-fill:** merged to `main` (PR #6, 2026-11-10, merge commit; owner request, D-037).
  Fullscreen and other screen shapes fill with more world instead of black bars (crisp
  whole-number scaling kept), the window opens at the largest whole multiple that fits the
  screen (2400×1350 on a 2× MacBook screen instead of a half-size 1440×810; 1440×810 real pixels
  on a 1080p monitor), and the camera keeps the map edges right while resizing.
- **npc-m1:** merged to `main` (PR #5, 2026-11-11, merge commit). Spec 03 M1. Emma walks a short waypoint route in the neighborhood
  (park bench → path loop → park entrance → sidewalk), on world-m1's `waypoint:*` markers
  (D-035), idles and does placeholder ambient activities, pauses and retries when blocked
  (re-plans around blockers, never pushes or teleports), stops and greets with one nonblocking
  bubble when approached, stops for the whole conversation (E), and resumes. Spawned at runtime
  from `data/npcs/` by an `NpcDirector` that Main installs (contract change D-039); NPCs put
  themselves back on the grid after a failed transition (D-038, resolves OQ-D13). 10 tasks plus a
  T9 follow-up and two QA fix rounds, one commit each. Integrated with `main` after world-m1 and display-fill.
- **encounter-emma-cooper:** merged to `main` (PR #9, 2026-12-03, merge commit). Slice A of the
  first outing: the Emma and Cooper encounter on the graybox (design: `docs/features/encounter-emma-cooper/design.md`,
  lane notes: `docs/lanes/encounter.md`). 25 tasks, one commit each (T22 is the movie-mode check and the owner's
  manual checklist, `docs/features/encounter-emma-cooper/visual-check.md`; T24 and T25 are fixes from that check and
  from QA round 1, plus a contact-rollback fix in round 2). **Built on the graybox.** Owner playtest 1 (the debug scene, 2026-11-18) led to fixes (E after F8 mid-conversation, a readable key list, visible Cooper and emotes, teardown closing only its own dialogue). **The owner accepted the fixes on that debug feedback and the reviewers' QA (verifier and Codex SHIP at `a02ee8a`) without another manual retest (2026-12-03).**
  QA record: `docs/features/encounter-emma-cooper/qa.md`. Contract
  changes outside the lane's paths, known limits and merge notes are in `docs/lanes/encounter.md`.
- **world-m2:** **merged to `main` in PR #10 (`180ca4a`, 2026-12-07); QA done, both reviewers SHIP, no blockers.** The walk to the park gets its
  content (design: `docs/features/world-m2/design.md`, lane notes: `docs/lanes/world.md` "world-m2 as built"): five animal
  discoveries (hedgehog, cat, duckling, frog, bunny) as `Discovery` Interactables with a once-only flag after their
  dialogue, a park sign, and a park-arrival moment that waits for any lock, open dialogue or active encounter. 13 tasks
  done, one commit each. **Suite 1393 passed, 0 failed; boot smoke exit 0, 0 `ERROR` lines;** movie-mode
  capture done. Real-map check: Emma's five route legs are unchanged and all 18 encounter-staging cases keep a stage.
  **Open items:** (1) art's request **R1** (the tile resolver should draw ground, not the `object` table piece, under the
  animals) is not on `main`, so the yellow graybox block shows under each animal until it lands (owner accepted it as
  temporary). **R1 is resolved: it merged with art PR 2 (PR #12, D-073): the five animals stand on grass.** (2) the **puppy-m2 seam** (group `discovery`, `interaction_id`) is now tested end to end against these real nodes by puppy-m2 (PR #11, merged 2026-12-07; first visit, repeat and three interruptions); (3) the discovery, sign and arrival wording is approved by the owner for this MVP (2026-12-07, A-031); final wording is the design team's later; (4) Emma's notice bubble
  can show over the arrival panel (OQ-D17). D-070 to D-072 are `active` and A-030 and A-031 stand as recorded assumptions.
- **puppy-m2:** **merged to `main` in PR #11 (`6b80934`, 2026-12-07); QA done: the Sonnet verifier said SHIP, Codex said NO_SHIP in round 1 and SHIP after one fix round, and the owner approved the merge.** The puppy's needs and outing behavior
  (design: `docs/features/puppy-m2/design.md`, lane notes: `docs/lanes/puppy.md` "puppy-m2 as built", verification:
  `docs/features/puppy-m2/verification.md`): Stress and Energy conditions (a stressed puppy stays close, a tired one lies down), walking
  Energy drain outdoors, a kneel to reassure, the discovery reaction and once-only Confidence reward keyed on world-m2's group `discovery`, a
  recognition emote, `play_homecoming()`, and the `Leash` helper with the outdoor `LeashLine` (owner decision PD-4 Option A, 2026-12-03). 19 tasks, one commit each.
  **Suite 1750 passed, 0 failed on merged `main` (three directory groups, 124 s summed); boot smoke exit 0, 0 `ERROR` lines;** movie-mode capture done, no code bug. Only the lane's
  paths and docs are touched (ownership check in `verification.md`). D-063 to D-068 are `active`; A-026 to A-029 stand as recorded assumptions. **Open items:** the final bed anchor with art (OQ-D18), the `happy` and `sleepy`
  glyph check (OQ-D19), discovery polish (OQ-D20), weak emotes indoors (OQ-D21), hesitation not built (OQ-G21), the suite sitting at the 120 s alarm (OQ-D16), and **nothing calls `Leash` or `play_homecoming()` in play yet**
  (opening-flow and day-flow). **For the planning chat:** the PD-4 row in `mvp-plan.md` section 0 and the last sentence of `docs/workflow/lanes.md` section 11 still say PD-4 is pending. It is settled (Option A, 2026-12-03).
- **Art direction (planning, 2026-11-16):** spec 05 is saved and the art package v1.1 is approved (PD-6 settled, D-043). It was sourced outside the repo (`/Users/ray/dev/puppy-companion-art-work/package/`, handoff `package/docs/ART_PASS_1_HANDOFF.md`). **art-pass-1 can start** (import proof first, then one Retriever and an owner review). The 2× indoor framing trial is approved, and PD-1 final acceptance is pending the in-game play check. No implementation changed.
- **npc-m2 and art-pass-1 PR 1:** merged (PR #7 and PR #8, 2026-12-03). The merged `main` has the NPC memory and
  world-phase setter, Emma's 0.30 s pace and the 8 s greeting cooldown from the bubble (PD-5 settled), and the scripted art
  import step (D-060: run `--import` once per clone or worktree; `.uid` files are tracked). art-pass-1 PR 2 (art integration,
  `feat/art-pass-1b`) **merged as PR #12 (`370aadd`, 2026-12-07)**. After the owner's second playtest it gained a generic **E cue**
  (`[E] Interact` / `[E] Talk`, only where E acts) and silences Emma's invitation bubble once the meeting is completed
  (D-074, owner-approved 2026-12-07; the repeat reproduced was 8 s or more after the last conversation, the owner's 2-to-3-second timing and a stuck-input state were not reproduced, `docs/lanes/art.md` "Owner playtest 2 follow-up"; **PD-1 (the 2× indoor framing) was accepted by the owner on 2026-12-07**; real 16:10 and fullscreen coverage stay unverified (the owner did not try 16:10); leash collection and the door gate are opening-flow's).
- **opening-flow:** **merged to `main` in PR #15 (`1442c36`, 2026-12-08), on the owner's explicit OK.** The real beginning of the game: the title (New Game, Continue greyed, Credits, Quit), character and puppy creation with real sprites and no visible temperament, the once-only temperament draw (spec 08), the intro, the first meeting, feeding, the leash clipped on at collection (`Leash.attach()`, spec 09), the outing-goal line and the front-door gate, plus a pause menu that really pauses and Credits entries. `Main.start_mode` (`AUTO`/`MENU`/`QUICK`) and `game_started` are published (`booted` now means boot wiring done). Design `docs/features/opening-flow/design.md`, lane notes `docs/lanes/opening.md`, QA `docs/features/opening-flow/qa.md`, captures `visual-check.md`. **Open items:** OQ-D31 (the following puppy hidden behind a player who walks down, owner-accepted dependency, fix before the final release), OQ-D29 (return to the title: integrator, then day-flow), OQ-D30 (audio-m1's Settings entry), the wording of `opening.json` and the clip-on `house.leash` line are dev drafts (A-033), and the QA follow-ups in `qa.md` (a shutdown-only guard in `HomeGates._step_back`, recovering a leash whose dialogue ended without an end event, extra tests).
- **day-flow:** `feat/day-flow`, built and in QA, not merged. The end of the first outing: after the walk, re-entering the house asks "Done with the walk for today?" (Yes or Not yet; Not yet and Esc keep the outing). Yes sets the world phase `RETURN_HOME`, detaches the leash, plays the verified homecoming, then an end card with four lines built only from recorded facts (no temperament claims, "both dogs", equal warmth whether the walk was peaceful, declined or gave space), then "Thanks for playing" with "Back to the menu" and "Quit". "Back to the menu" is a genuinely fresh session (new `GameState`, a new puppy, directors reset, audio back to the home music). The playtime instrument is built; **natural playtime is still pending** (OQ-D60): no scripted duration is claimed as natural. Cross-lane edits are listed in `docs/lanes/day.md` (two isolation lines in `tests/opening/test_home_gates.gd`, additive `Main`, `SceneRouter`, `OpeningFlow`, `HomeGates` changes, and the five-group test split with `docs/workflow/suite_groups.py`).
- **Tests:** **2090 headless tests pass on `main`** (after PR #15, 2026-12-08, which adds the 159 opening tests; nine bounded directory groups; 1931 after PR #14, 2026-12-07, which adds 12 export-preset tests; 1919 after PR #12; 1750 after PR #11; 1393 after PR #10; 1293 after PR #9, 2026-12-03, in 110 s against the 120 s alarm, thin margin, OQ-D16),
  run as eight bounded directory groups because one process no longer fits the alarm (see Tests). Boot smoke exits 0 with no `ERROR` lines. The combined-lane checks
  (`tests/integration/`, the shipped-pace staging test) are on `main`.

## Milestones

Order and dependencies: [`mvp-plan.md`](mvp-plan.md). MVP target: one first day, 15–20 min,
early December 2026.

| Milestone | Branch | Status | Notes |
|-----------|--------|--------|-------|
| foundation | `feat/foundation` | **merged (PR #1, 2026-11-09)** | T1–T16 done (T15–T16 = QA fixes). Spec 03 contract reservations included (D-012). Lane workflow in `docs/workflow/`. |
| dialogue-m1 | `feat/dialogue-m1` | **merged (PR #2, 2026-11-10)** | T1–T8 done. D-030 and D-031 active. Contract change: `main.gd` installs the DialogueDirector (D-031). Requests for world-m1 / opening-flow in `docs/lanes/dialogue.md`. |
| puppy-m1 | `feat/puppy-m1` | **merged (PR #3, 2026-11-10)** | Dog controller + behavior FSM (Follow / Idle per temperament / React overlay / Held), hooks for the npc and encounter lanes, NPC-dog mode, `describe()`, notice and arrival reactions. Replaces the placeholder puppy. D-032 and D-033 active, A-012–A-014 (renumbered from D-030/D-031, A-009–A-011 after dialogue-m1 took those). Lane notes: `docs/lanes/puppy.md`. |
| world-m1 | `feat/world-m1` | **merged (PR #4, 2026-11-11)** | T1–T8 done. D-034 (per-prop tiles), D-035 (waypoint contract), D-036 (camera focus) active. Listed test edits: `tests/core/test_interactable.gd`, `tests/core/test_scene_router.gd`, `tests/dialogue/test_scene_dialogue.gd` (owner-approved). Markers, cells, npc/encounter contracts and QA follow-ups: `docs/lanes/world.md`. |
| display-fill (owner request) | `feat/display-fill` | **merged (PR #6, 2026-11-10)** | Aspect expand + boot window fit + resize-aware camera (D-037 active). Opt-out: `-- --no-window-fit`. Touches `project.godot`, `scripts/core/` (window_fit.gd new, follow_camera.gd, main.gd) and `tests/run_tests.gd` with owner approval. |
| npc-m1 (spec 03 M1) | `feat/npc-m1` | **merged (PR #5, 2026-11-11)** | Emma on a waypoint routine on world-m1's markers, spawned from `data/npcs/` by the NpcDirector Main installs. D-038 (NPC re-entry, OQ-D13) and D-039 (Main installs the NPC director) active, A-015–A-018. Lane notes and npc-m2 follow-ups: `docs/lanes/npc.md`. |
| **First-outing plan** (spec 06) | — | **adopted 2026-11-16** | Queue, dependencies and checkpoints: `mvp-plan.md` §7. Pending owner decisions: §0 (only PD-2 remains). Status of each lane below. |
| encounter-emma-cooper | `feat/encounter-emma-cooper` | **merged (PR #9, 2026-12-03)** | Slice A on the graybox: Emma and Cooper encounter, five outcomes (`POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`, `OVERWHELMED`, `DECLINED`), 13 tags in the flag `encounter.emma_cooper.tags`, Q observe, Space actions, test scene `scenes/debug/encounter_test.tscn`. D-047..D-059 and A-022..A-025 are `active`. Owner playtest 1 fixes accepted on debug feedback and reviewer QA, no further manual retest (2026-12-03). npc-m3 (Cooper into Emma's data, S6–S7) is unblocked. Lane notes: `docs/lanes/encounter.md`. Seam: lanes.md §10/§11. |
| npc-m2 (spec 03 M2) | `feat/npc-m2` | **merged (PR #7, 2026-12-03)** (queue #2) | The NPC memory record and API (relationship Stranger to Acquaintance, puppy familiarity, concerns, the fixed variant priority, idempotent events), the world-phase setter, Emma's pace as per-NPC data (0.30 s per tile, provisional), the greeting cooldown from the bubble (PD-5 (a)), the memory-aware dialogue forms (fixture-proven), and the serialization round-trip tests (07 §1). D-044 to D-046, A-019 to A-021. Production dialogue wiring and `met` recording from ordinary conversations are npc-m3's. (`docs/lanes/npc.md`, `docs/features/npc-m2/`). |
| camera-fix | `feat/camera-fix` | **Merged** (PR #22, merge commit 37a3805, 2026-12-09) (spec 11 lane 1 reopened it) | T1–T9 and QA fixes F1–F3 done (bias only while clamped; adjacent-tie refusal; re-captures), QA round 2 SHIP from both reviewers. Cause proven (odd view size + Camera2D clamp float error vs Godot's ceil snap), fixed in FollowCamera (D-180 planned), before/after in real fullscreen incl. a screen recording. OQ-D120. |
| art-quality (spec 11 lane 3) | `feat/art-quality` | **Merged as PARTIAL** (PR #24, merge commit 9ac816d, 2026-12-10): retained Phase A work; **the owner stopped the art lane** (not satisfied; no further artwork without a new owner direction) | Phase A (the R11b-approved sample) merges as is: preview clipping fix (D-200), two-step walk cadence (D-201), `male_light` human standard (D-202), Beagle standard (D-203); D-204 pose proposal not approved. The rest of the cast keeps its earlier sheets. Phase B is stored unverified on `wip/art-quality-phase-b`. See `docs/features/art-quality/stop-handoff.md`. OQ-D130 (owner not satisfied), OQ-D131 open. |
| art-pass-1 | PR 1 **merged (PR #8, 2026-12-03)**; PR 2 (art integration) **merged (PR #12, `370aadd`, 2026-12-07; QA SHIP, owner playtest passed, PD-1 accepted)** (T1-T20 done, `main` merged twice: world-m2 and puppy-m2) | PR 1: one scripted import step proven from a fresh clone (D-060). PR 2: tiles with a variant resolver, people and NPCs, the Retriever (owner-approved at G3; Corgi and Beagle are the follow-up), Monogram 16 UI, emote balloons, the Credits panel, the draft sofa and props, the PD-1 2x trial (accepted by the owner 2026-12-07, 16:10 unverified), discovery ground (R1), puppy-m2's poses and emotes wired | Encounter work proceeds on the graybox meanwhile (07 §4). The E2 build check (real art in an exported build) ran in exports-e1 on 2026-12-07 as a development-build check. |
| art-completion | `feat/art-completion` | **merged (PR #18, `1ac49a1`, 2026-12-08)**; D-140 to D-143 `active`; OQ-D80, OQ-D81 open (owner) | T1–T8 done: OQ-D31 solved visually (a dog behind a taller person slides its picture 12 px aside, D-140), Corgi, Beagle and Cooper original six-pose sheets (D-141, OQ-D25; only the fallback stays a placeholder, OQ-D80), the two tables with visible tops (D-142, OQ-D23), a hand-drawn 12×12 balloon set (D-143, OQ-D24). Art-owned paths and tests only, plus no puppy, encounter or core change. Suite at the merge with `main` (npc-m3): art 188, puppy 487, npc 496, core and the rest 940 (art included), encounter 412; boot smoke 0 ERROR. Evidence (captures) in `~/dev/puppy-companion-art-work/art-completion/review/`. |
| exports-e1 | `feat/exports-e1` | **merged (PR #14, `e63694e`, 2026-12-07); E1 and E2 are development-build checks** (queue #4) | 12 tasks done. Official 4.7.2 export templates installed (SHA-512 verified). `export_presets.cfg` with `macOS` (unsigned, development build) and `Web` (single-threaded). Measured: JSON is packed without a filter, `.txt` is not, so `include_filter="*.json, *.txt"`. A PCK probe reads the packed data with the real loaders (no source fallback, shown by a negative test). `tests/core/test_export_presets.gd` (12 tests). `docs/workflow/export-check.sh`: a fresh clone passes in **173 s on `main` before art PR #12 and 185 s on the tree integrated with it** (import 1 s, suite 135 s in four bounded groups, each required to run more than zero tests, **1931 passed, 0 failed**, boot smoke 3 s, exports 1 to 6 s each, probe, Web files fetched, exported app boot, scripted play check). Web: real-browser keys move the player and open a dialogue, 0 console errors (by hand; the script only fetches the Web files from a local server). macOS: the scripted play check passes in the exported release binary (the script) and the debug binary (run by hand); **OS-level keystrokes into the macOS window were not tested** (no automation permission); the owner accepted the scripted windowed run of the exported release template (real key events, movie capture of the window, 2026-12-07) as the Mac check. **Still pending:** CI (OQ-D5), signing and the real bundle id (OQ-D40), the real 16:10 and fullscreen check, and the final-build verification after opening-flow and the other gameplay lanes merge (rerun `docs/workflow/export-check.sh`). Opening-flow must keep the export configuration when it merges `main`. One owner exception to "lanes never edit `project.godot`": `project.godot` `textures/vram_compression/import_etc2_astc=true` (arm64 export). Docs: `docs/workflow/exports.md`, `docs/lanes/integrator.md`. **E2 (real art, 2026-12-07, on the tree merged with PR #12): passed as a development-build check.** Both packs hold all 226 source runtime files (168 files, `index.pck` 1,653,984 B), the probe loads 120/120 textures, 9/9 JSON, the Monogram font, `credits.txt` and the credits panel from the pack, the exported macOS app and the Web build show the real art, the Web dialogue is in the Monogram font, and `*.txt` is shown necessary on the real `credits.txt`. **Not a release candidate** (26 PLACEHOLDER PNGs), and the build needs this chain again after opening-flow and the other gameplay lanes merge. CI deferred by the owner (OQ-D5). Development builds only, no release approval. |
| puppy-m2 | `feat/puppy-m2` | **merged (PR #11, 2026-12-07)** (queue #5) | 19 tasks done. QA: verifier SHIP, Codex NO_SHIP then SHIP after one fix round. Needs conditions, walking Energy, kneel, discovery reaction and reward on group `discovery`, recognition emote, `play_homecoming()`, `Leash` (PD-4 Option A) and `LeashLine`. Suite 1750 passed, 0 failed on merged `main` (three groups); boot smoke clean. D-063 to D-068 `active`, A-026 to A-029 recorded. Additive contract changes in `docs/workflow/lanes.md` section 10 and `docs/technical-design.md`, listed in the PR. Open: bed anchor with art (OQ-D18), glyph check (OQ-D19), discovery polish (OQ-D20), indoor emotes (OQ-D21), hesitation not built (OQ-G21), OQ-D16. Stale PD-4 text for the planning chat: mvp-plan section 0 PD-4 row and the last sentence of lanes.md section 11. Next: opening-flow calls `Leash.attach()`, day-flow calls `Leash.detach()` and `play_homecoming()`. Lane notes: `docs/lanes/puppy.md`. |
| world-m2 | `feat/world-m2` | **merged (PR #10, 2026-12-07)** (queue #8) | 13 tasks done. Five discoveries, park sign, park arrival, `data/dialogue/walk.json` (wording approved for the MVP), `assets/discoveries/` + 15 `CREDITS.md` rows. Suite 1393 passed, 0 failed; boot smoke clean. D-070 to D-072 `active`, A-030 and A-031 recorded. Listed test edits: `tests/core/test_interactable.gd`, `tests/world/test_world_interactables.gd`. Open: art request R1 (graybox block under the animals), OQ-D17. The puppy-m2 seam is tested end to end by puppy-m2 (PR #11). Lane notes: `docs/lanes/world.md`. |
| opening-flow | `feat/opening-flow` | **merged (PR #15, `1442c36`, 2026-12-08)** (queue #6) | 23 tasks done. QA: verifier SHIP, Codex NO_SHIP then SHIP after one fix round (the `opening` lock was taken before `new_game()` cleared it); a real-keyboard verification pass found and fixed four more defects (typing after arrow-key navigation, the dialogue box covering the player, `tests/opening/` missing from the export check's suite groups, a test-fixture leak); both reviewers SHIP on the whole lane diff after the exports merge. Title, character and puppy creation with the actual sprites, the once-only temperament (spec 08), the first spawn that never hides the puppy (OQ-D22 solved), intro, first meeting, the door gate proven with real held movement, a pause menu that really pauses, Credits entries, `Leash.attach()` on collection (spec 09), the goal line after the attachment. 159 tests in `tests/opening`; **2090 passed in the nine groups on merged `main`**, each counted against the discovered methods; boot smoke clean; the fresh-clone export chain PASS. D-083 to D-089 are `active`. **Tracked dependency (OQ-D31, owner-accepted, fix before the final release):** the following puppy is hidden behind a player who walks down (puppy and art lanes). Needs from others: return-to-title teardown (integrator, for day-flow, OQ-D29), audio-m1's Settings entry (OQ-D30). Notes: `docs/lanes/opening.md`, `docs/features/opening-flow/qa.md`. |
| npc-m3 | `feat/npc-m3` | **merged (PR #16, `e38cbf6`, 2026-12-08)** (queue #7) | 11 tasks done. Cooper is Emma's permanent companion from data (`NpcCompanion`, `CompanionKeeper`, `NpcActor.get_companion()`); the encounter's temporary spawner and CooperKeeper are deleted. The encounter outcome and tags become one memory record (`NpcEncounterMemory.sync`, with the new optional `resolves` key on `NpcMemory.record_interaction` so a recovered OVERWHELMED is one record). `NpcMemoryWiring` (a child of `NpcDirector`) registers the `npc` rules, builds the dialogue DB, records `met`, syncs the encounter and sets Emma's "Hi again!" bubble. Emma's memory-aware lines are `data/npcs/dialogue/emma.json` (provisional wording). Suites: puppy 487, encounter 412, npc 496, core and the rest 916 (with audio), all 0 failed; boot smoke clean. D-110 to D-112 and A-050 to A-053 `planned`; OQ-D27 resolved, OQ-G25 added. Visual check: `docs/features/npc-m3/visual-check.md`. |
| audio-m1 | `feat/audio-m1` | **merged (PR #17, `03897c1`, 2026-12-08)** (queue #11) | 13 tasks. Two music loops, nine sounds, Music and SFX buses, Settings sliders on the title and the pause menu, saved levels. Suite 2223 passed, 0 failed (audio group 133), the same on merged `main`; boot smoke clean; `export-check.sh` PASS; D-100 to D-105 are `active`; Web run in a browser measured (`docs/features/audio-m1/measurements.md`). **Listening quality is unverified** (OQ-D41). Listed changes outside its paths: D-104. Lane notes: `docs/lanes/audio.md`. |
| npc-m4 | `feat/npc-m4` | **merged (PR #19, `1bf4b06`, 2026-12-08)** (queue #9); D-160 to D-162 `active` | 8 tasks done. Mrs. Wilson (`mrs_wilson`): street routine on the two existing markers, a brief petting scene (let her approach slowly / ask her to let the puppy sniff first / politely decline; Esc = no answer yet), rules in `data/npcs/petting/mrs_wilson.json` and `NpcPetting` (comfort from Stress and Confidence only, temperament picks the emote, recorded once with event id `mrs_wilson_petting`, +1 Bond and +1 Confidence once only for a comfortable petting, never a concern), `NpcMemoryWiring` registers the effect, makes the puppy react and sets her repeat bubble. Her record shape is published in `docs/lanes/npc.md` for day-flow. Suites: puppy 487, encounter 412, npc 530, core and the rest 916, all 0 failed; boot smoke clean. D-160 to D-162 `planned`, A-100 to A-104, OQ-G60, OQ-G61, OQ-D100 added. Visual check (scripted capture): `docs/features/npc-m4/visual-check.md`. |
| npc-m5 | `feat/npc-m5` | **Merged** PR #21 (`16255dc`, 2026-12-08; polish pass lane 2, spec 11); D-190 to D-193 `active`. Merged main verified: fresh-clone chain, 2866/2866 name-verified, boot 0 ERROR | 8 tasks done. Routes: four additive markers (`front_yard`, `north_sidewalk`, `flower_beds`, `sidewalk_east`), Emma south (8 stops) and Mrs. Wilson north (10 entries on 4 cells), no road crossing, always moving (simulation 600 s: Emma 71 % and Mrs. Wilson 48 % of the time on the move; live log 433 s agrees). Meeting scenarios on the house-to-park walk: outbound 3 of 4, return 4 of 4, every 60 s window revisited (probes, not lowered; her order was tuned from them). Conversation gate (`NpcConversationGate`, published for L4 as `hold`/`release`): no greeting bubble during any dialogue, choice, `encounter` lock, busy or controlled NPC or hold, a 1.5 s grace window (A-125), at most one greeting after it, a showing bystander bubble removed at once, resets on scene change and return to title. Encounter staging avoids other NPC cells (D-193); 79 approaches over all 8 Emma stops have a stage. Evidence is scripted, not a human playthrough; OQ-G62 (owner feel check) and OQ-D125 (road crossing) open. |
| day-flow | `feat/day-flow` | **merged (PR #20, `f34a7e6`, 2026-12-08)** (queue #10); D-120 to D-128 `active`; natural playtime not measured (OQ-D60) | 20 tasks. The end of the first outing (mvp-plan beats 4 and 5, serves AC-9, AC-10, AC-14): the "Done with the walk for today?" prompt on re-entering the house, `Leash.detach()` and `play_homecoming()` (spec 09), the homecoming checked before it is described, four recorded-fact reflection lines, the end card with "Thanks for playing", "Back to the menu" and "Quit", the world phase (`RETURN_HOME`), a stats snapshot at the first exit, the playtime instrument, and the owner-approved return to a **fresh** title (OQ-D29). 369 tests in `tests/day` and two new files in `tests/core`; 2703 passed in the five bounded groups. Decisions D-120 to D-128 and assumptions A-060 to A-065 are `planned (day-flow)` until the merge. **Natural playtime: instrument built, measurement pending (OQ-D60, AC-14).** Notes: `docs/lanes/day.md`, design `docs/features/day-flow/design.md`. |
| reflection-m2 | `feat/reflection-m2` | **Merged, implementation complete** (PR #23 400ed28 as PARTIAL, then T10 as PR #26, merge commit 9606855, 2026-12-14, coordination review R10h); **the R10c production-outing acceptance gate is closed (2026-12-14)**: a normal-game-time MENU run on main b9fede2 with key events through Godot's input pipeline (not OS keystrokes, not a human playtest) showed title, creation, all five home actions, both NPC routines moving, one Emma encounter (watched from a distance, ended early), return, all four card pages with the T10 wording, Thanks, title and a clean second New Game; evidence outside the repo in `puppy-companion-coordination/polish/evidence-final/` (cap3.log, playthrough-final.mp4); the polish pass is **complete with open items** (coordination review R12): owner feel, human playtime, OS-level input in the exported GUI, Web in a browser, external display, a successful greeting and other encounter outcomes in a normal run, art (stopped, OQ-D130/131), OQ-D145/146/147; merged main re-verified: import rc 0, 7 name-verified groups 1988/62/357/137/134/174/372 = 3224 passed, 0 failed (93/63/61/52/73/53/49 s), boot 0 ERROR (polish pass lane 5, spec 11 §5); D-220 to D-228 and D-240 to D-242 `active` | T1 to T11 done. The paged, consequence-based ending: Before the walk, Emma and Cooper, Along the way, Looking back, then Thanks; every line is gated by a recorded fact and a claim linter plus real-history fixtures F1 to F22. The home page now tells home-actions' completed facts (which way the player said hello and how the puppy came over, fed, which toy was played, the nap, the clipped leash) and falls back to the choice-level wording or silence when an action was cancelled, blocked or only partly published. Notes: `docs/lanes/day.md`, design `docs/features/reflection-m2/design.md`, evidence `verification.md`. |
| home-actions | `feat/home-actions` | **Merged** PR #25 (merge commit ad7e1c3, 2026-12-10; polish pass lane 4, spec 11 §4) **on an owner exception**: fix rounds 3 and 4 owner-authorized; the verifier said SHIP, Codex stayed NO_SHIP on three re-entrancy hazards that the owner accepted as follow-ups (OQ-D147); coordination review R10f approved on that limited basis. D-229 to D-239 `active`. Merged main re-verified: import rc 0, 7 name-verified groups 1988/62/357/137/134/171/358 = 3207 passed, 0 failed (93/64/63/54/74/51/49 s), boot 0 ERROR. Not established: a normal-pace keyboard outing, tug motion and uncaptured variants, native display, Web browser play, owner feel | T0 to T13. The first meeting, feeding, leash attach, toy play (bone tug or ball) and rest now visibly happen as short sequences (3 to 7 s, cap 8 s) on real steps with existing art, synchronized with the narration; the preparation path is shown by an unordered read-only checklist. Ask, act, result: a cancelled, blocked or capped action writes nothing and a reward is paid once; the completion effects are applied by `HomeActions` with the run's game checked before each, and the result dialogues are text only (D-237, D-238). The `home.*` completed-action facts are published for reflection T10 (OQ-D144). Eight Mrs. Wilson narration lines reworded to the emote shown. **Integrator contract change: the suite runs in 7 groups** (D-236). Notes: `docs/lanes/opening.md`, design `docs/features/home-actions/design.md`, evidence `docs/features/home-actions/evidence/`. |
| npc-m5, other encounters, save/Continue | — | future | mvp-plan §2. |

## What works (on `main`)

- **Boot:** running the project opens `scenes/main/main.tscn`. It starts a new game from
  content data (player "Sam", first preset. Puppy "Biscuit", Retriever / Golden, curious)
  and fades into the house at `spawn:start` facing down (D-026).
- **Movement:** four-direction grid steps (0.15 s tween) with WASD or the arrow keys. A
  held key walks continuously. With several keys held, the most recent wins (D-021).
- **Collision:** walls, furniture, trees, fences, house walls, the bench, plants and the
  bright prop tiles block (**world-m1:** one gold/amber tile per prop, plus counters, tables,
  couch, houseplants, windows and the pond). A blocked step only turns the player. Actors never
  overlap (D-020).
- **Puppy:** a 16×16 placeholder in its fur color trail-follows the player and snaps back
  if more than 3 cells behind (provisional). **puppy-m1:** the dog controller
  (`dog_controller.gd` + `puppy_brain.gd`) adds idle behavior per temperament after the player
  stops (curious sniffs one tile out and back, cautious faces you, playful hops), timed emotes
  (`?` `!` `...`), turning toward what you press E on, a reaction on arriving in a new area, and a
  `describe()` observation line for the encounter's Q. A sniffing puppy walks back instead of
  teleporting (D-032). It travels through doors and appears beside the
  player, never on a door (its trail can still cross one). Walking back into it swaps places, so it can't trap the player
  (D-024).
- **Interaction:** face the food bowl (house) or the sign (neighborhood) and press E. A
  dialogue panel opens with a speaker name. **world-m1:** the house also has the toy basket,
  bed and leash, and all five Interactables set `dialogue_id = interaction_id`, so in play they
  run the dialogue lane's data (menus, flags `day1.fed_puppy` / `day1.has_leash`, stat effects)
  through the DialogueDirector. The front door is gated in the real game since opening-flow (PR #15; the quick-start still leaves freely). E or Enter advances. It closes after the last
  line. Input is locked while it's open, and closing never re-opens it (D-025).
- **Scene transitions:** stepping on the house's front door fades to the neighborhood at
  `spawn:from_house` (facing down). The player-house door leads back to `spawn:from_outside`
  (facing up). Input is locked during the fade (D-023).
- **Camera:** follows the player with no lag or smoothing. It centers the small house map and
  clamps to the neighborhood's edges (D-023). **world-m1:** `scripts/world/camera_focus.gd`
  frames several targets at an integer zoom for encounters and hands the camera back (D-036);
  nothing uses it in play on `main` (`feat/encounter-emma-cooper` does, for the encounter). The camera also
  re-clamps when the window is resized or goes fullscreen (D-037).
- **UI facade:** `say`, `say_lines`, `choose` (1–4 or arrows + Enter, optional Esc cancel),
  non-blocking `bubble` (tracks its node) and `toast`, and a dialogue-lane handler seam
  (D-025). Only `say_lines` is used by the graybox so far. The rest is covered by tests.
- **F3 debug overlay:** scene id, player cell and facing, input-lock reasons,
  dialogue/choice state, puppy identity, stats, health and cell. Works during dialogue (D-026).
- **Data-driven content:** 3 breeds × 2 furs, 3 temperaments, 4 player presets + 8 clothing
  colors, provisional puppy balance, 2 ASCII maps (**world-m1:** house 14×10, neighborhood
  48×28 with `area:encounter` and 8 `waypoint:` markers), a scene registry. Everything is validated
  on load (D-003, D-019, D-022, D-023).
- **Dialogue (dialogue-m1):** dialogue is JSON graphs in `data/dialogue/` (`house.json`,
  `puppy.json`, `neighborhood.json`), validated on load. Conditions on flags, puppy stats and
  temperament. Effects set flags and apply clamped stat changes. Variants are picked in
  authored order. Menus use 1–4 or arrows + Enter, with Esc where the data allows it. A
  conversation is one dialogue panel session with one input lock. Main adds a
  `DialogueDirector` that answers `UI.play_dialogue` for any id in the data (D-030, D-031).
  Content: food bowl (sets `day1.fed_puppy`), leash (`day1.has_leash`), toy basket and bed
  (optional, rewards once), front-door hint variants, first puppy meeting (by temperament,
  sets `day1.met_puppy`), sign. **In play** (since world-m1) the bowl, basket, bed, leash and
  sign run this data. The door hint and first meeting stay data only until opening-flow wires
  them. Tests prove the real scenes
  talk through the director once the id is set.
- **NPC routines (npc-m1):** going outside spawns Emma (placeholder 16×32 pink body) at the
  park bench. She walks her route one cell per step, sits / stands / looks around at her stops,
  and goes around anyone in her way after about a second. Walk within 2 cells and she stops,
  turns to you and says "Oh, hello!" in a bubble (once per approach; it comes back only after
  you leave and her 8 s cooldown, counted from the greeting bubble, ends (npc-m2, D-046); a conversation starts a fresh one; input is never locked). Face her and press E for her
  placeholder line; she stays still until the dialogue closes, then walks on. Re-entering the
  neighborhood restarts her route (A-017). Data: `data/npcs/emma.json`; tuning is provisional
  (A-016).
- **Spec 03 reservations:** `GameState.npcs`, `GameState.world_phase` (default `FIRST_EXIT`,
  serialized), `Events.world_phase_changed` / `npc_event_recorded` (declared in the foundation, emitted by `WorldPhase` and `NpcMemory` since npc-m2),
  code-drivable `GridMover.try_step`, generic leader/follower trail-follow, and Interactables
  that follow a moving owner (D-012).

## What works: the Emma and Cooper encounter (on `main` since PR #9)

Built on the graybox with placeholder art. The owner played the debug scene (playtest 1) and accepted the fixes
without another manual retest. The manual checklist is in `docs/features/encounter-emma-cooper/visual-check.md`.

- **Start:** going outside spawns Emma and her dog Cooper (Emma's permanent companion, an NPC-mode `DogController` spawned from her data by the NpcDirector, npc-m3)
  beside her. Press E on Emma while the encounter is not completed and the encounter starts instead of her
  placeholder line (talk override on `NpcActor`). After it is completed, E plays her normal line again.
  Emma's notice bubble is now "Aww, is that your puppy? He's adorable!" (spec 02 §8).
- **Conversation:** Emma talks to you and the opening menu has five options: two optional questions, then give
  them space, watch from a distance, or a gradual greeting. The UI binds number keys 1-4, so the 5th option needs
  the arrow keys (see `docs/lanes/encounter.md`).
- **Staging:** for watch and greet, Emma walks at most 8 steps to a cell with room (no teleport). If there is
  no room, you can watch from where you are or say goodbye.
- **Observing and greeting:** Manhattan zones (5+ / 3-4 / 1-2). The puppy's reaction tier (0 to 2, from stress,
  confidence, social comfort and energy) picks its cue (an emote, and at tier 2 one step back). Checkpoints and
  the Space menu offer Continue, Give them more room (Emma leads Cooper back and the separation lasts), Ask
  Emma to hold Cooper, and End. Pressure at the limit makes Emma step in (`OVERWHELMED`), then a recovery menu.
  The dogs touch only at the scripted contact. Walking past `leave_radius` (9) ends it as `walked_away`.
- **Q (observe):** a toast built from what the graybox draws (the puppy's emote and move, Cooper's, and the
  distance). It never uses `DogController.describe()`. Q on your own puppy outside an encounter is still
  unbuilt (puppy-m2 added no Q handling).
- **Completion (once per game):** `GameState.record_encounter("emma_cooper", outcome)`, then the flag
  `encounter.emma_cooper.tags`, then the stat changes, then the signal
  `EncounterDirector.encounter_completed(id, outcome, tags)`. No stat changes for `DECLINED`.
- **Cleanup:** a scene change, a freed world or a cancelled conversation tears the encounter down with no
  record and every lock, hold and override released. A forced router rollback restores Emma, Cooper and the
  puppy and the encounter can be started again (see "Rollback" in `docs/lanes/encounter.md`).
- **Camera:** zoom stays 1. The four actors are framed only when they don't fit the view.
- **Test scene:** `Godot --path . res://scenes/debug/encounter_test.tscn` loads the real game, puts you beside
  Emma, and adds keys F6 (temperament), F7 (stat preset), F8 (restart), F9 (reload `tuning.json`).
- **Tuning and wording** are provisional: numbers in `data/encounters/emma_cooper/tuning.json` (A-022), lines
  in `data/encounters/emma_cooper/dialogue.json` and `encounter.json` (A-023).

**How it is tested:** 21 test files in `tests/encounter/` plus one test in `tests/core/test_main_boot.gd`.
Pure parts (rules, session, stage, observation, DB, talk presenter) have unit tests. The integration tests
use the real `PlayerController`, `DogController` and `NpcActor` on the real neighborhood with a fresh
`SceneRouter` and `UI` (shared fixture `tests/encounter/encounter_fixture.gd`), never mocks. They cover every
outcome branch, cleanup for each teardown reason, the camera, the test scene, and a **forced router rollback**
(`go_to` into a world that refuses the player, so the router frees the new world and re-adds the old one) that
must leave Emma, Cooper, the puppy and the controls usable. At the last run: **995 passed, 0 failed**, wall
time about 89 s against the 120 s alarm in `CLAUDE.md` (little headroom: OQ-D16), and the boot smoke exited 0
with zero `ERROR` lines. A movie-mode check of the real encounter was done in T22 (`visual-check.md`).

**Known limits** (full list and follow-ups in `docs/lanes/encounter.md`): the staging search can pick a spot with
a fence between the dogs (OQ-D14); the 5th opening-menu option needs the arrow keys (OQ-D15); Q for a tier-2 puppy
shows no puppy line while watching; the recovery menu label is the data label "Ask Emma to hold Cooper". Owner playtest 1 (2026-11-18) fixes:
F8 or a freed controller during the opening conversation no longer leaves Emma's E dead (conversation aborted, her
Interactable freed); the debug key list is a dark panel without an outline; Cooper is drawn above Emma's tall
placeholder; the dogs' emotes get a dark backing during the encounter.

## What works: world-m2, the walk to the park (merged, PR #10)

Built on the graybox with real animal sprites. Wording approved by the owner for this MVP, 2026-12-07 (A-031).

- **Park sign:** a sign at (9,8), where the sidewalk meets the crosswalk, names the goal (`neighborhood.park_sign`). It
  is an ordinary Interactable and sets no flag.
- **Five discoveries:** hedgehog (3,8), cat (11,8), duckling (12,18), frog (7,19), bunny (17,18). Each shows its animal and
  shadow standing on its cell (idle animation) and plays a two-panel, animal-only dialogue on E. The flag
  `walk.discovered.<id>` is set once, after the dialogue, and a repeat plays a one-line variant. The dog's own reaction and
  the Confidence reward are puppy-m2's (built, see below).
- **Park arrival:** stepping onto the gate plays two neutral panels once (`walk.arrived_park`). If a lock, a dialogue or
  Emma's encounter is active it waits, and plays when that clears while the player is still in the park. Leaving the park
  cancels it.
- **Route:** spawn to the gate is 12 steps. Emma's route and her encounter staging are unchanged by the props (real-map
  tests).
- **Not done / open:** (resolved by art PR 2, PR #12: R1 landed, the five animals stand on grass; the flat graybox block and the table piece are gone). The seam with puppy-m2
  is tested end to end by puppy-m2 (PR #11, `tests/puppy/test_puppy_m2_boot.gd`, against the real nodes). Emma's notice bubble can overlap the arrival panel (OQ-D17).
- **How it is tested:** 10 test files in `tests/world/` (`test_walk_map`, `test_park_region`, `test_walk_route`,
  `test_walk_content`, `test_discovery`, `test_discovery_assets`, `test_discovery_sprite`, `test_park_arrival`,
  `test_walk_scene`, `test_walk_flow`) plus a fixture map, and edits to two Interactable-list tests.

## What works: puppy-m2, the puppy's needs and outing behavior (merged, PR #11)

Built on the graybox. Every number is provisional (A-026) and nothing shows a number to the player. Contract and as-built detail: `docs/lanes/puppy.md`.

- **Stress and Energy conditions:** a stressed puppy (Stress 50 or more, clears at 40) stays on the cell beside you, faces you and shows `...`. A tired puppy (Energy 30 or less,
  clears at 40) lies down after about 2.5 s of standing still, and stands on your first step. A curious tired puppy may sniff once first (A-029).
- **Walking Energy:** each outdoor step costs 0.15 Energy, charged when the step starts. Indoors costs nothing, and nothing is charged during the Emma encounter.
- **Kneel:** after `day1.met_puppy`, E with the puppy within 2 cells and nothing else in front of you (no prop, NPC or door) reassures it. Stress drops by 8, up to 12 at full Bond,
  the puppy shows `<3` and a temperament line appears as a toast. A second E inside the 20 s cooldown shows a "calm and content for now" line instead of silence.
- **Discovery:** E on a node in group `discovery` makes the puppy react once, by temperament (curious at once, playful after 0.4 s, cautious after 1.5 s). If it is calm and has Confidence 40 or more,
  it steps to the spot, sniffs and returns, and the Confidence reward (+2) is given once, after the dialogue, through the flag `puppy.discovered.<interaction_id>`. Otherwise it only watches, with no reward.
  An interruption never repeats or loses the reward. Proven against world-m2's real nodes (`puppy.discovered.neighborhood.discovery.<id>`).
- **Recognition:** a familiar person or dog within 3 cells gets an emote (`<3` for comfortable, `?` for met), below every other cue.
- **Homecoming:** `play_homecoming()` returns `lie_down` for a stressed puppy (beside you) or a tired one (walking to the free cell beside the bed, A-028), and `sit` otherwise. It returns `""` when it cannot run.
- **Poses:** `get_pose()` and the `pose_changed` signal. A code-built `PoseCue` bar marks any non-stand pose (the same bar for `sit` and `lie_down` until art replaces it).
- **Leash (PD-4 Option A):** `Leash.attach()` and `Leash.detach()` are the only writers of `leash.attached`. An outdoor 1 px `LeashLine` joins the puppy and the player and stays
  visible during holds. Following is unchanged (A-014).
- **Holds:** every hold has one owner. A `hold()` that arrives during a discovery or the homecoming takes it over, and this lane never releases a hold it does not own (D-064).
- **Encounter:** all the new behavior is suspended while `EncounterDirector.is_active()` is true. The encounter keeps its holds, its Energy cost and its Q.
- **Not built:** no stat or temperament UI (spec 08), no hesitation at someone that upset the puppy (OQ-G21), and nothing calls `Leash` or `play_homecoming()` in play yet (opening-flow and day-flow), so the leash line and the homecoming do not show in a normal run.
- **How it is tested:** 16 new test files and 350 new test methods in `tests/puppy/` (487 in the directory), edits to `test_behavior_data.gd` and `test_puppy_brain.gd`, and 5 fixtures
  in `tests/fixtures/puppy/` (3 new, 2 edited). Pure rules (`PuppyNeeds`, `NeedsData`, `DogPath`, the brain conditions) have unit tests. The controller tests use the real `DogController` with injected `SceneRouter`
  and `UI`. The integration tests use the real `Main` (`test_puppy_m2_boot.gd`), the real encounter director with the puppy unheld (`test_dog_encounter_suspension.gd`) and world-m2's real discovery nodes
  (`test_the_real_discovery_nodes_honour_the_puppy_contract`). The integration test ticks at frame pace after a flaky tick-rate fix (22 of 22 clean runs, 10 under parallel load).
  A movie-mode check of six scenarios is in `docs/features/puppy-m2/visual-check.md`.

**What each next lane must call:** opening-flow calls `Leash.attach()` after the leash is collected (it returns false and writes nothing unless `day1.has_leash` is true). day-flow calls `Leash.detach()` when the walk is confirmed finished and
`DogController.play_homecoming()` at the homecoming (it returns `""` when it cannot run, so keep a fallback line). Nobody else writes `leash.attached`. world-m2 needs nothing (it already matches and is proven end to end). art gets the pose, emote, `PoseCue` and `LeashLine` interface in `docs/lanes/art.md`.

**Status:** **merged to `main` in PR #11 (`6b80934`, 2026-12-07).** QA: the Sonnet verifier said SHIP. Codex said NO_SHIP in round 1 and SHIP after one fix round (F1 `lie_down` ends when the encounter starts, F2 the lane's own hold is released on detach and tree exit); details in `docs/features/puppy-m2/qa.md`. The owner approved the merge. Verification record: `docs/features/puppy-m2/verification.md`. D-063 to D-068 are `active`. **Still open:** OQ-D18 (bed anchor with art), OQ-D19 (`happy` and `sleepy` glyph check), OQ-D20 (discovery polish), OQ-D21 (weak emotes indoors), OQ-G21 (hesitation), OQ-D16 (suite at the alarm), and the QA follow-ups in `docs/lanes/puppy.md` "Status" (non-blocking). **Stale text for the planning chat:** `mvp-plan.md` section 0 (PD-4 row) and the last sentence of `docs/workflow/lanes.md` section 11 still say PD-4 is pending.

## What works: opening-flow, the beginning of the game (merged, PR #15)

- **Boot modes:** the real run opens the title (`Main.start_mode` `AUTO` becomes `MENU` for the project's main scene). `-- --quick-start` or any test run keeps the old straight-into-the-house start,
  and `-- --debug-overlay` adds the F3 overlay (which prints temperament and stats, so it is off in the normal game). `booted` means boot wiring done, `game_started` means the player can act (D-083).
- **Title and creation:** New Game, Continue (greyed), Credits, Quit. Character (4 presets, top and bottom colors, name) and puppy (3 breeds, 2 furs, name) screens, keyboard only, with the actual sprites.
  The temperament is drawn once through an injected picker and never shown (D-084, spec 08).
- **The first minutes:** the intro, the puppy three cells east and held (never under the player), E on it plays `puppy.first_meeting`, the bowl, the leash (clipped on when the dialogue ends, spec 09),
  the goal line about the park (once, after the attachment) and the front-door gate (meeting, food and leash; one hint per approach; no stuck lock) (D-085 to D-087).
- **Pause and Credits:** Esc opens Resume, Credits, Quit and really pauses the tree (NPCs, the puppy, its timers); Credits opens art's panel from the title and the pause menu (D-088).
- **Not built:** return to the title after the end card (OQ-D29), save and Continue (spec 07). (Settings: audio-m1, below.)

## What works: audio-m1, music, sounds and volume (`feat/audio-m1`, merged: PR #17, `03897c1`)

- **Music:** the home loop plays under the title and in the house, the outside loop in the neighborhood, one track at a time with a 1.2 s crossfade; a repeated scene never restarts a track (D-100, D-101).
- **Sounds:** nine effects: menu move, confirm and back; interact; one small cue when bond, confidence or social comfort rises; a neutral end sound for every encounter outcome; the door; quiet wood and grass footsteps on every step with bounded overlap. **There is no failure or distress sound**, and loading, a new game, a reset, declining, ending or asking for space make none (D-102).
- **Pause:** music and menu sounds go on under the pause menu, gameplay sounds are suspended.
- **Settings:** a Settings entry on the title and the Esc menu opens Music and Sound effects sliders (0 to 10, default 7), keyboard only. Levels are saved in `user://settings.cfg` (a settings file, not a save game) and applied at start (D-101, D-104).
- **Assets:** 15 CC0 files (MintoDog and Kenney), 8.2 MB, a `CREDITS.md` row each, named in the Credits panel (D-103).
- **Checked by measurement, not by listening (A-042, A-043):** file peaks and a worst-case mix (-0.2 dBFS at slider 10), loop seams and playback wrap, the exports (macOS and Web packs carry and load every file), and a Chromium run of the Web build: the AudioContext resumes on the first click, the bus volume reaches the output, footsteps reach the output, 0 console errors. Safari and Firefox are untested (A-044).
- **Open:** OQ-D41 (listening pass), OQ-D42 (the Web pack is 79% audio), OQ-D43 (a page error seen once after a test-browser reload), OQ-D44 (delete the untracked `.playwright-mcp/` folder in the lane's worktree).

## What works: day-flow, the end of the first outing (`feat/day-flow`, not merged)

Design `docs/features/day-flow/design.md`, lane notes `docs/lanes/day.md`, captures and reading `docs/features/day-flow/visual-check.md`, run record `docs/features/day-flow/verification.md`.

- **The prompt:** after the first exit, entering the house asks "Done with the walk for today?" with Yes and Not yet. "Not yet" and Esc keep the outing and ask again on a later entry (A-060). It waits until no scene swap runs and no input lock is held.
- **Yes:** one sequence, once. It takes the lock `day_finish`, sets `day1.walk_finished`, moves the world phase to `RETURN_HOME`, detaches the leash, calls `play_homecoming()`, waits (capped) for the puppy to really arrive, narrates what it did, collects the recorded facts, builds the four lines, shows the end card, records the playtime and releases the lock. If the puppy cannot reach the bed, the text describes what it really did (D-128).
- **The world phase** is written only here (`FIRST_EXIT`, `EXPLORING`, `LATER_WALK`, `RETURN_HOME`, never lowering, D-125). A stats snapshot is saved at the first exit.
- **The end card** is two beats: the title and four lines, then "Thanks for playing" with "Back to the menu" and "Quit". Esc does nothing on it. The lines come from `data/day/day.json` templates keyed on recorded facts (what you did, how the puppy responded, what changed for the puppy, what might come next); tests guard the facts, the 140-character worst case and the warm register, and check the text against `data/dialogue/walk.json` for drift.
- **Back to the menu:** `Main.return_to_title()` inside `SceneRouter.reset_session`: a new `GameState`, the old puppy freed and a new one made, the opening flow and the home gates reset, the directors' per-world state gone. A late callback from the old session does nothing. Audio returns to the home music, gameplay sounds stop and arm again on the next New Game, and volume settings are unchanged. Proved by a whole-cycle test (a full outing, the ending, the title, a different new puppy and a second complete outing).
- **Playtime:** `PlaytimeClock` counts unpaused seconds from `game_started(true)` to the confirmation, stores `day1.play_seconds`, and appends a line to the local `user://playtime.log`. **Natural playtime: instrument built, measurement pending (OQ-D60, AC-14).** The 10-minute target is not claimed; no scripted run counts as natural.
- **Not built, by plan:** saving and Continue (spec 07), any stat or temperament line on the card, a second ending.
- **Known limits (also in the PR):** card line 2 and the homecoming narration say much the same thing ("home again" and "came home and sat down beside you"; a test asserts that on purpose); with no puppy in a test fixture the narration says "your puppy is home with you." in lower case; OQ-D31 (the following puppy hidden behind a player who walks down) was not observed or cleared in the captures.

## What works: reflection-m2, the ending that follows what happened (PR #23 400ed28 as PARTIAL, T10 in the second PR)

Design `docs/features/reflection-m2/design.md`, evidence `verification.md`, wording samples `card-samples.md` and `matrix.md` (generated from the real engine), lane notes `docs/lanes/day.md`.

- **The card is paged:** up to four content pages (Before the walk, Emma and Cooper, Along the way, Looking back; unvisited scenes are skipped, a quiet outing is two pages), then the existing Thanks beat. Dots mark the page, lines reveal one by one (0.40 s apart; the first Enter completes the reveal, the next advances), a 0.15 s debounce, and a 0.40 s guard before Back/Quit on Thanks. Esc does nothing.
- **Truth:** every sentence comes from a recorded fact (the encounter outcome and tags, each NPC's own familiarity, the five home flags, the stats delta since the first exit). Observation alone never says "stayed calm" or "nothing was pushed"; confidence and dog-social comfort stay apart; no stat, temperament, number or reward is shown; Emma's dog is told apart from a puppy named Cooper.
- **Home (T10):** the home page reads home-actions' published facts through `HomeFacts.collect_details` (D-233, D-240): "You stayed still and watched Biscuit come over after hesitating, fed it, played tug with it, watched it lie down for a nap and clipped the leash on it." A detail counts only with its own action's flag, so a cancelled, blocked, capped or repeated action says nothing extra; a flag without detail keeps the choice-level wording ("chose to play with", "took the leash"). `kneel` is told as "stayed still" (the legacy Stay still choice).
- **Tests:** `tests/day/` is split over groups 6 and 7 (53 s and 49 s of the 120 s alarm; the claim linter, golden files for F1 to F22, the all-subset and name-hazard tests, real-path outings through the real Main, `test_reflection_home_real.gd`, `test_reflection_home_actions.gd`, the paged card and its hand-off).

## What works: home-actions, the home actions visibly happen (merged PR #25, `ad7e1c3`, owner exception OQ-D147)

Design `docs/features/home-actions/design.md`, evidence `docs/features/home-actions/evidence/README.md`, notes `docs/lanes/opening.md`, D-229 to D-239 `active`.

- **Sequences:** the first meeting (three choices, temperament variants), breakfast (bowl swap, walk, eat, empty bowl), the leash (hook swap, preview line, clip), toy play (bone tug or ball fetch) and rest (the puppy walks to the bed, turns, lies down; the player makes room first) are short readable sequences on real steps with existing art only, 3 to 7 s, cap 8 s.
- **Truth:** the ask only acknowledges, the result narrates what was shown; a cancelled, blocked or capped action writes nothing and can be retried; a reward is paid once; the `home.*` facts (D-233) exist only for completed actions.
- **Preparation:** an unordered read-only checklist in the house ("Before the walk (any order):"), no input lock, no enforced order; proved with three orders through real keys and the real driver (`test_home_prep_flow.gd`).
- **Outdoor:** eight Mrs. Wilson petting narration lines say what the emote shows; rules and staging unchanged (pinned).
- **Suite:** 3207 test methods in 218 files, run in **7 groups** (an integrator contract change, D-236); every group name-verified at the T12 gate: 94, 64, 63, 55, 73, 51, 48 s.
- **Open:** outdoor `kneel()` toast (OQ-D145); owner feel check of the hesitation variants (OQ-D146).

## What works: camera-fix, the southern-edge shake (merged PR #22, 37a3805)

Design `docs/features/camera-fix/design.md`, cause `root-cause.md`, evidence `evidence/` (before, after, matrix), lane notes `docs/lanes/integrator.md`.

- **The bug:** in fullscreen on the owner's Mac (view 480×301 at 6×), walking at the neighborhood's south edge made the whole picture jump one pixel for one frame, again and again (52 and 28 such pops in the owner's two clips).
- **The cause (proven per frame):** Godot snaps the canvas origin with `ceil(p)` on a viewport axis of odd pixel size; Camera2D's bottom/right clamp leaves float32 error around a whole pixel, so −146.999969 was drawn at −146. 131/131 jumps sat on exactly those frames.
- **The fix (D-180):** FollowCamera gives an odd-sized axis a 1/64-px `offset` (after the clamp) while that axis is clamped, so the origin never reaches the rounding boundary; free axes (the view following the player) and even axes are untouched. Framing, scaling, filtering, snap settings, smoothing and the child-camera rule are unchanged.
- **Measured after:** 0 pops in the same fullscreen walk (was 131 at 120 fps, 15 at 30 fps) and in a real screen recording (was 53); 0 at every edge, odd widths and heights, the real default window, resize, the fullscreen toggle and the house at 2×. Not run: a real mouse drag, an external display, the Web build (OQ-D120).
- **Tools:** `docs/workflow/shake_measure.py` (jump measurement with real timestamps) and `docs/workflow/camera_probe.gd` (scripted walks with a per-frame engine log).

## Architecture (matches the code)

Full module map, scene tree and data flow: [`technical-design.md`](technical-design.md).
Visual standards: [`visual-direction.md`](visual-direction.md). Big decisions: [`adr/`](adr/).

- **Engine:** Godot 4.7.2, GDScript only, GL Compatibility renderer. 480×270 base, integer
  scaling, Nearest filtering, pixel snap (D-001, D-006, D-007). 1440×810 window override; the
  boot fit resizes it to the largest whole multiple that fits the screen,
  and aspect `expand` grows the view to the window's shape (D-037).
- **Autoloads (exactly four, in order, test-enforced, D-004):** `Events` (signal bus),
  `GameState` (player, puppy, flags, encounters, `npcs`, `world_phase`, input-lock reason
  set, `to_dict/from_dict`), `SceneRouter` (registry `data/scenes.json`, `go_to`, fades,
  persistent player + camera, persistent actors, doors. `go_to` refuses a spawn that is off
  the map or solid before changing anything, and rolls back to the old world if the player
  can't be placed. Only the player and persistent actors are re-placed; NPCs re-place themselves, D-038), `UI` (dialogue/choice/bubble/toast
  facade). `SceneRouter` and `UI` are idle until first use.
- **Core (`scripts/core/`):** RefCounted logic (`PuppyState`, `PlayerProfile`, `ContentDB`,
  `WorldGrid`, `DirectionInput`) and thin nodes (`GridMover`, `player_controller`,
  `FollowCamera`, `Interactable`, `main`, `debug_overlay`).
- **Lane modules:** `scripts/world/` (`world_map`, `ascii_map`, `placeholder_tileset`,
  `door`), `scripts/puppy/` (`trail_follow`; puppy-m1: `dog_controller`, `puppy_brain`,
  `behavior_data`, replacing `placeholder_puppy`; puppy-m2: `puppy_needs`, `needs_data`, `dog_path`, `leash`, `leash_line`), `scripts/dialogue/`
  (`dialogue_box` for presentation, plus dialogue-m1's `dialogue_rules`, `dialogue_db`,
  `dialogue_runner` and `dialogue_director`), `scripts/npc/` (npc-m1: `grid_path`, `npc_db`,
  `npc_routine`, `npc_actor` with `scenes/actors/npc/npc.tscn`, `npc_director`),
  `scripts/encounter/` (encounter-emma-cooper, branch only: a pure rules/session/stage/observation core
  and a thin controller and director, `docs/technical-design.md` §3.3).
- **Scene layout:** `Main` → `World` (router's world parent) → world scene (`Tiles`
  TileMapLayer + y-sorted `Actors` + Interactables + router-created doors). The player (with
  the camera as its child) and the puppy persist across swaps. Canvas layers: UI 10, debug 50,
  fade 100.
- **Movement and collision:** pure grid, no physics. GridMover reserves the target cell in
  the scene's WorldGrid and then tweens. Blocked = turn only (D-002, ADR-0002).
- **Data:** JSON in `data/`, loaders that never crash and report through `get_errors()`
  (D-003, D-027, ADR-0003).

## Tests

Binary: `/Applications/Godot.app/Contents/MacOS/Godot` (shown as `godot`). macOS has no
`timeout`. Wrap runs with `perl -e 'alarm 120; exec @ARGV' ...` (exit 142 = timed out).

| Command | Expect |
|---|---|
| `godot --headless --path . -s tests/run_tests.gd` | **307 passed, 0 failed** on `main` (2026-11-10); **412 passed, 0 failed** on `feat/puppy-m1` integrated with that `main`, exit 0 (2026-11-10); **467 passed, 0 failed** on `feat/display-fill` merged with world-m1 `main`, exit 0 (2026-11-11); **467 passed, 0 failed** on `main` after PR #6, exit 0, boot smoke clean (2026-11-10). **593 passed, 0 failed** on `feat/npc-m1` integrated with that `main` (2026-11-11). **593 passed, 0 failed** on `main` after PR #5, exit 0, boot smoke clean (2026-11-11). Expected `push_error` output from error-path tests is normal. **995 passed, 0 failed** on `feat/encounter-emma-cooper` (not merged), exit 0, wall time about 89 s against the 120 s alarm, boot smoke exit 0 with zero `ERROR` lines. **1293 passed, 0 failed** on `feat/encounter-emma-cooper` integrated with `main` (after PR #8) and npc-m2 (PR #7), including the owner-playtest-1 fixes and the integration tests (2026-12-03): import 2 s, suite **110 s** against the 120 s alarm (thin margin, OQ-D16), boot smoke and the encounter test scene exit 0 with no `ERROR` lines. **1293 passed, 0 failed** on `main` after PR #9 (2026-12-03): import 2 s, suite 110 s (alarm 120 s, OQ-D16), exit 0, boot smoke clean. |
| `godot --headless --path . -s tests/run_tests.gd -- <group>` (npc-m3, `feat/npc-m3`, 2026-12-08) | **puppy 487, encounter 412, npc 496, core + art + dialogue + world + integration + opening + audio 916 passed, 0 failed**, exit 0 for each group. Boot smoke exit 0, 0 ERROR lines. |
| `godot --headless --path . -s tests/run_tests.gd -- <group>` (npc-m4, `feat/npc-m4`, 2026-12-08) | **puppy 487, encounter 412, npc 530, core + art + dialogue + world + integration + opening + audio 916 passed, 0 failed**, exit 0 for each group (each count equals the discovered methods). Boot smoke exit 0, 0 ERROR lines. |
| `docs/workflow/export-check.sh` groups (integrated `main` `f34a7e6` after PRs #18, #19, #20 and the split, 2026-12-08 07:39) | **5 groups: 1821 / 62 / 350 / 159 / 373 = 2765 passed, 0 failed**, each verified by method name (`suite_groups.py verify`), longest 81 s under the 120 s alarm; no duplicate or unassigned file; boot smoke exit 0, 0 ERROR lines. The canonical fresh-clone chain on the identical tree `136f8ee5` (PR head `c4f56be`) PASSED in 395 s (exports, pack probes, exported-app boots, scripted play check). A scripted real-key movie-mode playthrough (title to card to title to a second New Game) passed on the pre-fix tree. Not verified: listening, feel, natural playtime (OQ-D60), a browser run of the Web build. |
| the five bounded groups (reflection-m2 at /ship, after QA round 1, 2026-12-10, through the heavy-job lease, each name-verified; `export-check.sh --check-groups-only` OK) | **5 groups: 1924 / 62 / 357 / 159 / 529 = 3031 passed, 0 failed** (3031 `func test_` methods in 201 files); `tests/day/` took about 93 s of the 120 s alarm (OQ-D143); boot smoke 0 `ERROR`. Not run here: the fresh-clone `export-check.sh` chain and exports (coordinator at merge). |
| the five bounded groups via `docs/workflow/suite_groups.py verify` (camera-fix at /ship, after QA fixes F1–F3, 2026-12-09) | **5 groups: 1924 / 62 / 357 / 159 / 374 = 2876 passed, 0 failed**, each name-verified (2873 after the npc-m5 merge before F1; 1828 / 62 / 350 / 159 / 373 = 2772 before that merge); +10 in `tests/core/test_camera_edge_stability.gd` (red on the unfixed code at odd view sizes), one listed expectation change in `test_display_fill.gd`; boot smoke 0 `ERROR`. |
| `godot --headless --path . -s tests/run_tests.gd` (art-pass-1 PR 1) | **601 passed, 0 failed** on `feat/art-pass-1` from a fresh clone after the import step (2026-11-17), exit 0; 600 passed, 1 failed without it (the one art message). Boot smoke exit 0, 0 ERROR lines. |
| `godot --headless --path . -s tests/run_tests.gd` (art-pass-1 PR 1, re-run 2026-12-03 after merging `main` and adding the onboarding docs and `.uid` baseline) | **601 passed, 0 failed**, exit 0, 17 s, after a fresh `.godot/` and the import step (2 s, exit 0). Boot smoke exit 0, 0 ERROR lines, 3 s. Tree clean after the import (the `.uid` and `.import` files are tracked). |
| `docs/workflow/export-check.sh --check-groups-only`, then each group's `godot --headless --path . -s tests/run_tests.gd -- <filters>` (`feat/day-flow`, merged with `main` at audio-m1 and npc-m3, after the import step, 2026-12-08, idle machine) | **2703 passed, 0 failed** in the five bounded groups of CLAUDE.md Commands, each accepted only when its passed count equals its discovered `func test_` count: (1) puppy, npc, art, audio, dialogue, world, integration, core **1763** in 68 s; (2) three encounter files **62** in 64 s; (3) twenty encounter files **350** in 58 s; (4) `tests/opening/` **159** in 67 s; (5) `tests/day/` **369** in 71 s. 169 test files, each in exactly one group. The final verification-run numbers are in `docs/features/day-flow/verification.md`. |
| `python3 -I docs/features/opening-flow/verify_groups.py` (merged `main` `1442c36` after PR #15, main checkout, after the import step, 2026-12-08) | **2090 passed, 0 failed** in nine bounded directory groups, each accepted only when its passed count equals the number of `func test_` methods on disk (art 164, core 189, dialogue 107, encounter 420, integration 2, npc 400, opening 159, puppy 487, world 162), boot smoke exit 0 with 0 `ERROR` lines. A "0 passed, 0 failed" is an invalid run (the empty runs seen earlier were unquoted `$grp` in zsh loops). |
| `godot --headless --path . -s tests/run_tests.gd -- <dir>` (merged `main` `e63694e` after PR #14, main checkout, after the import step, 2026-12-07) | **1931 passed, 0 failed**, run as eight bounded groups, each alone under the 120 s alarm: art 164, core 189, dialogue 107, encounter 420 (98 s, 22 s under the alarm), integration 2, npc 400, puppy 487, world 162; boot smoke exit 0, 0 `ERROR` lines. |
| `godot --headless --path . -s tests/run_tests.gd -- <group>` (merged `main` `c038599` after PR #13, main checkout, after the import step, 2026-12-08) | **1931 passed, 0 failed** in the four bounded groups of CLAUDE.md Commands: puppy 487 (17 s), encounter 420 (95 s, the slowest, OQ-D16), npc 400 (10 s), core + art + dialogue + world + integration 624 (15 s); boot smoke 0 ERROR lines. PR #13 (test-only) removed an order-dependent failure: the one-process run also passes now (1931 passed, 136 s, needs `alarm 300`). |
| `godot --headless --path . -s tests/run_tests.gd -- <dir>` (merged `main` `370aadd` after PR #12, main checkout, after the import step, 2026-12-07) | **1919 passed, 0 failed**, run as eight bounded groups, each alone under the 120 s alarm: art 164, core 177, dialogue 107, encounter 420 (96 s, the slowest, margin shrinking, OQ-D16), integration 2, npc 400, puppy 487, world 162; every group exit 0. Boot smoke exit 0, 0 `ERROR` lines. The export run is still **pending exports-e1**. |
| `godot --headless --path . -s tests/run_tests.gd` (art-pass-1 PR 2, `feat/art-pass-1b` with `main` at PR #11 merged, 2026-12-07) | **1906 passed, 0 failed** run by directory, each alone under the 120 s alarm: art 164, core 170, dialogue 107, encounter 414, integration 2, npc 400, puppy 487, world 162 (encounter is the slowest at 93 s, the rest 0 to 17 s); boot smoke 2.5 s, 0 ERROR lines. A fresh clone of the branch passed the import (2.0 s) and the whole suite (1898 at that commit, 2 min 15 s in one run, which is over the alarm: OQ-D16) with no untracked file after the import. The export run is still **pending exports-e1**, not passed. |
| `godot --headless --path . -s tests/run_tests.gd` (world-m2 PR head `b41ab2a`, identical to merged `main` `180ca4a`, 2026-12-07) | **1393 passed, 0 failed** (T11 and T12 add no tests), exit 0; boot smoke exit 0, 0 `ERROR` lines; imported once in the worktree (D-060). |
| `godot --headless --path . -s tests/run_tests.gd -- <dir>` (merged `main` `6b80934` after PR #11, main checkout, after the import step, 2026-12-07) | **1750 passed, 0 failed**, run as three bounded groups under one 120 s alarm each (owner-authorized for this lane): `tests/puppy` 487 in 16 s, `tests/encounter` + `tests/npc` 814 in 98 s, `tests/core` + `tests/art` + `tests/dialogue` + `tests/world` + `tests/integration` 449 in 10 s. 124 s summed, every group exit 0. One process no longer fits the alarm (OQ-D16). Baseline at the branch cut: 1293 passed, 110 s. Boot smoke exit 0, 0 `ERROR` lines. Without the import step 11 tests fail on missing imports. |
| `godot --headless --path . -s tests/run_tests.gd -- test_world_grid` | Only files whose path contains the filter. |
| `godot --headless --path . --quit-after 300` | Boot smoke: exit 0, no `ERROR` lines. |
| `godot --headless --path . -s tools/make_placeholder_tiles.gd` | Rewrites the reference tile PNG (only after changing the tile table. A test fails while it's stale). |

Test files, not counting the `tests/test_case.gd` base (19 on `main`, 26 on `feat/puppy-m1`): `tests/core/` (project config, puppy state, game state, content DB, world
grid, grid mover, scene router, interactable, UI queue, main boot), `tests/puppy/`
(trail-follow; puppy-m1 adds puppy brain, behavior data, dog controller, hooks, reactions,
release path, and the dog-with-dialogue integration test), `tests/world/` (ASCII maps, tiles, world scenes;
world-m1 adds world Interactables, waypoints, door round trip, camera framing and camera focus).
dialogue-m1 adds `tests/dialogue/` (rules, DB, runner, director, house/puppy content, real-scene
handler tests) with fixtures in `tests/fixtures/dialogue/`, plus one test in `test_main_boot.gd`.
npc-m2 adds `tests/npc/` memory, world phase, cooldown cases, dialogue rules, a fixture-dialogue proof and serialization round trips (`feat/npc-m2`: **868 passed, 0 failed**, 593 on `main` before it; **876 passed, 0 failed** after merging `main` with the art import proof, PR #8, 2026-12-03: 2 s import, 21 s suite, boot smoke exit 0 with no `ERROR` lines).
npc-m1 adds `tests/npc/` (grid path, NPC DB, routine FSM, actor, re-entry and rollback,
director with the real neighborhood) with fixtures in `tests/fixtures/npc/`, plus one test in
`test_main_boot.gd` (D-039).
encounter-emma-cooper adds `tests/encounter/` (21 test files plus a shared fixture, a flow helper and `rollback_scenes.json`) and one test in `test_main_boot.gd`, and edits one line of `tests/npc/test_npc_db.gd` (Emma's new notice bubble).
puppy-m2 adds 16 files to `tests/puppy/` (needs data and rules, brain conditions, the dog's needs, poses, hold ownership, kneel, discovery, recognition, homecoming, path, leash, leash line, encounter probe and suspension, and the real-`Main` boot and discovery-contract test), edits `test_behavior_data.gd` and `test_puppy_brain.gd`, and adds fixtures in `tests/fixtures/puppy/`.
Conventions: see `technical-design.md` §7 and D-027.

## How to run

- **Editor:** open the project folder in Godot 4.7.2 and press Play (F5). Or run
  `godot --path .` from the repo root.
- **Controls:** WASD / arrows move, E interacts / advances, Enter confirms, 1–4 pick a
  choice, Esc cancels a cancellable choice, F3 toggles the debug overlay. Q (observe) and
  Space (actions) work while the Emma encounter is live (PR #9) and do nothing otherwise.
- **Fresh clone:** the graybox needs no import (tiles are built in code, D-022), but real art does. Once art-pass-1 PR 1 is on `main`, run
  `perl -e 'alarm 120; exec @ARGV' godot --headless --path . --import` once per clone or worktree (2–3 s, no editor; D-060, `docs/lanes/art.md`).
  Run `git config core.hooksPath .githooks` once (gitleaks pre-commit, D-011).

### Manual play checklist

The automated walkthrough (`tests/core/test_main_boot.gd`) covers the flow. Feel and
rendering need a person.

**Owner play-test 2026-11-09:** movement and controls signed off ("walking smooth", satisfied
with the control mechanics). Items 1–4, 6 and 7 passed. Dialogue (items 5, 9b) wasn't tried by the owner. A windowed
capture with real key events showed the bowl panel opening and readable. Seen and **left as is
until the art pass** (owner's call): the solid 16×32 placeholder player covers the tile above it,
so the puppy can hide behind the player (always at boot, where it spawns on the cell above) and an
object above looks walked into. Collision is by the feet cell (D-006, intended). Only the head
overlaps.

1. **Boot:** the window opens at the largest whole multiple of 480×270 that fits the screen
   (2400×1350 on a 2× MacBook screen, 1440×810 real pixels on a 1080p monitor; exactly 1440×810
   with `--resolution 1440x810 -- --no-window-fit`, D-037) and fades in on the house: player on the rug facing
   down, puppy beside it in golden. No errors in the output.
2. **Walk:** WASD and arrows each move one cell per press, and holding walks smoothly without
   stutter or stops between cells. Holding two directions follows the most recent key.
   Pixels stay crisp (no blur) (OQ-D9).
3. **Collide:** walls, furniture and the bright prop tiles block. Pressing into them only turns
   the facing indicator.
4. **Puppy follows:** it walks the player's path, never overlaps the player, catches up when
   the player stops, and swaps places if the player walks back into it in a narrow spot.
5. **Dialogue:** face the food bowl (top right of the room) and press E. It plays the data dialogue
   ("Biscuit's bowl is empty...", then a Fill / Not yet menu; a second visit takes the
   already-fed line). The toy basket and bed (bottom left) and the leash (beside the door) talk
   the same way. E or Enter advances. It closes after the last line and doesn't re-open on the
   same press. The player can't move while it's open.
6. **Door out:** step onto the teal door at the bottom wall. Fade to the neighborhood, player
   just outside the house facing down, puppy beside it (not on the door). The camera
   scrolls and stops at the map edges. The house map was centered.
7. **Door back:** E on the sign shows its line. Walk onto the player-house door: back in the
   house above the door facing up, puppy beside.
8. **F3:** toggles the overlay. Scene, cell, facing, locks (`dialogue` while a panel is open,
   `scene_transition` during a fade) and puppy stats update. It also works with a dialogue open.
9. **Feel and readability** (from T12's checklist, D-026):
   - While walking, the puppy trails one cell behind. The gap closes when you stop. Walking
     back into it swaps you visibly, with the two passing through each other for one step
     (OQ-D9, OQ-D10).
   - The dialogue panel's 10 px text is readable at 3× scale (OQ-D8). Exact spots: the bowl
     is at (10,1), so stand at (10,2) facing up. The sign is at (7,7), so stand at (7,8)
     facing up.
   - The fade out and back looks right.
   - The F3 overlay's 8 px text is readable and doesn't cover the dialogue panel. It dims
     during fades because it sits under the fade layer.
10. **Puppy behavior (puppy-m1):**
    - Stand still for about 3 s. The curious puppy (the debug default) steps one tile aside, sniffs
      and steps back, with a `?` on every second sniff. A movie-mode capture on 2026-11-09 showed
      the sniff and the `?`.
    - Walk off mid-sniff: it walks back, never jumps.
    - E on the bowl: it turns toward the bowl with a `?`.
    - Through the door: a `?` on arrival.
    - Change `Main.TEMPERAMENT_ID` to `cautious` (faces you, `...`) or `playful` (hops, `!`) to
      see the other flavors. Judge the feel and the emote legibility at 3× (OQ-D8, OQ-D9).

## Known placeholders and limits

- **Art:** none in the game yet. Tiles are flat colors from one table (`placeholder_tileset.gd`), and actors
  are colored rectangles with a facing square. art-pass-1 PR 1 adds only an import proof (`assets/proof/`, `tests/art/`):
  a tile sheet, a human sheet and Monogram load through scene resources. Real art needs the scripted import step (D-060);
  the earlier "headless `--import` hangs" was a blocked macOS camera-service call, cleared by a restart and update (OQ-D6 still open for CI and exports).
  The default puppy fur (Retriever Golden `#d9a441`) is almost the house floor color
  (`#d9a66c`), so the placeholder puppy is hard to see on bare floor (fine on the rug).
  Placeholder colors only.
  The placeholder player is a solid 16×32 block, so its head hides whatever is on the tile above
  (the puppy at boot, the bowl while using it). Owner chose to leave it for the art pass
  (2026-11-09). Interim fix if needed: a head-shaped placeholder, a side spawn for the puppy, a
  puppy outline.
- **Numbers:** all stat start values, bounds, temperament flavor and `leash_max` are
  provisional (A-002, OQ-G1).
- **Dialogue:** the five world Interactables (food bowl, toy basket, bed, leash, sign) play the
  dialogue-m1 data in the game (world-m1). The front door is still ungated (A-008, opening-flow). Wording and numbers are dev drafts (A-009, OQ-G13), and the font is the art
  lane's (OQ-D8).
- **Not built (lane work):** off-leash behavior (post-MVP, OQ-G15; puppy-m1 built the FSM and puppy-m2 the stress and energy reactions), observe (Q) and contextual actions
  (Space) outside the Emma encounter, the other encounters, menus and character
  or puppy creation (Main is a debug quick-start), save files (A-004), art, audio. (world-m1
  replaces the graybox maps with the first real layouts, still placeholder tiles. world-m2 (PR #10) adds the
  walk's discoveries and park arrival. puppy-m2 (PR #11) adds the dog's discovery reaction and reward, the needs behavior and the `Leash` helper, which nothing calls in play yet.)
- **Assumptions to revisit:** the door always works, with no feeding/leash gating (A-006,
  OQ-G12). The player can swap with its puppy (A-007, OQ-D10).
- **Environment:** the Godot 4.7.2 export templates are installed on the owner's Mac by exports-e1 (`~/Library/Application Support/Godot/export_templates/4.7.2.stable/`, outside the repo; setup in `docs/workflow/exports.md`). Presets and `docs/workflow/export-check.sh` are on `main` (PR #14; OQ-D3 resolved). No CI (OQ-D5, deferred by the owner, 2026-12-07).
