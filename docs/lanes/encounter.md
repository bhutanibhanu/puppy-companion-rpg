# Lane notes: encounter

Notes for the encounter lane (`scripts/encounter/`, `data/encounters/`,
`scenes/debug/encounter_test.tscn`, `tests/encounter/`). Decisions live in `docs/DECISIONS.md`
(D-047..D-059, A-022..A-025; `active` since the merge, PR #9, 2026-12-03); this file points
at them. The text below is **as built** on `feat/encounter-emma-cooper` (written after T21).

Design: [`docs/features/encounter-emma-cooper/design.md`](../features/encounter-emma-cooper/design.md)
(§14 lists where the build differs from the design). Plan: [`progress.md`](../features/encounter-emma-cooper/progress.md).
Owner's manual checklist: [`visual-check.md`](../features/encounter-emma-cooper/visual-check.md) (written by T22,
a separate step).

_This file is written on `feat/encounter-emma-cooper` and reaches `main` when the lane merges. Another
lane's chat can read it now with `git show feat/encounter-emma-cooper:docs/lanes/encounter.md`._

## Status after build

- Tasks T1-T21 are committed, one per task. T22 (movie-mode check and `visual-check.md`) and T23 (these docs) are
  written next to this file. Verify and Codex QA have **not** run yet. The PR is not open.
- Tests at the last full run: **995 passed, 0 failed**, wall time about 89 s against the 120 s alarm in
  `CLAUDE.md` (see follow-up (h)). Boot smoke: exit 0, zero `ERROR` lines.
- **Built on the graybox and not yet playtested by the owner.** All numbers (`tuning.json`) and all wording
  (`dialogue.json`, `encounter.json`) are provisional dev drafts (A-022, A-023).
- Where the data is: `data/encounters/emma_cooper/{encounter,tuning,dialogue}.json`. The lane's tests are in
  `tests/encounter/` (21 test files plus a shared fixture, a flow helper and `rollback_scenes.json`).

## Published interface (as built)

Names below are final. A change to one is a contract change (lanes.md §6): list it here and in the other lane's
notes.

### S1: ids

- Encounter id: **`emma_cooper`**.
- Outcome ids (a fixed list, case as written):
  `POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`, `OVERWHELMED`, `DECLINED`.
- `DECLINED` is a valid, polite completion with **no stat penalty** (owner decision 4). Choosing space is a
  reasonable decision.
- How the outcome is chosen (`EncounterRules.decide_outcome`, deterministic): `DECLINED` if the player chose
  space in the conversation; else `OVERWHELMED` if the pressure limit was reached; else `POSITIVE_GREETING` if the
  dogs met; else `SUCCESSFUL_INTERVENTION` if unease was shown and the player acted before the limit; else
  `CALM_OBSERVATION`.

### S2/S9: completion, and how to read it

- The completion record is the core call `GameState.record_encounter("emma_cooper", outcome)`
  (`get_encounter`, `is_encounter_completed`), unchanged. The encounter never writes `GameState.npcs`.
- **Tags** are the flag **`encounter.emma_cooper.tags`**: an Array of Strings (each matching
  `^[a-z][a-z0-9_]*$`, in the vocabulary order below, no duplicates). Read it with
  `GameState.get_flag("encounter.emma_cooper.tags", [])`. It is saved with the flags, so you can read it later
  without having seen any signal.
- **A completed record always has the flag.** The write order is one synchronous block
  (`EncounterRules.complete`, called by the controller): `record_encounter` first (if it returns false nothing
  else happens), then the flag, then the stat changes, then the signal.
- **Signal:** `EncounterDirector.encounter_completed(encounter_id: String, outcome: String, tags: PackedStringArray)`,
  **declared on the director**. The director forwards the controller's own `completed(encounter_id, outcome, tags)`
  signal, so it fires once, from inside the controller's completion block, after the record, the tags and the stat
  changes are all in place. Get the director with `Main.get_encounter_director()` (null before `_ready`). A repeat
  completion changes nothing and emits nothing. There is no new `Events` signal (owner decision 2).
- The tags and the stat changes apply once per game (`record_encounter` is the guard). Repeat conversations with
  Emma change no stat. Once `emma_cooper` is completed, the director builds no controller, so E on Emma plays her
  normal line.

### S9: the tag vocabulary (13, fixed)

`asked_questions`, `observed_first`, `declined_politely`, `watched_from_distance`, `approached_gradually`,
`noticed_discomfort`, `stepped_back`, `asked_owner`, `ended_early`, `pushed_past_discomfort`, `recovered`,
`greeted`, `walked_away`.

| Tag | Means (derived by `encounter_rules.gd`, never typed by hand) |
|---|---|
| `asked_questions` | at least one of Emma's two optional questions was asked |
| `observed_first` | Q was used before the decision |
| `declined_politely` | the player chose space in the conversation |
| `watched_from_distance` | the player chose to watch, or the encounter was watch-only |
| `approached_gradually` | a greeting was accepted, staging happened, and Continue was never chosen while the puppy showed unease |
| `noticed_discomfort` | Give them more room, Ask Emma or End chosen after unease was shown and before the limit |
| `stepped_back` | the player **gave them more room** ("Give them more room", the spec's Step Back): Emma led Cooper back. **The player did not step backward** |
| `asked_owner` | "Ask Emma to hold Cooper" was used |
| `ended_early` | the player ended the encounter before any contact |
| `pushed_past_discomfort` | the pressure limit was reached |
| `recovered` | after being overwhelmed, the player gave room, asked Emma, or ended |
| `greeted` | the dogs actually met |
| `walked_away` | the player left beyond `leave_radius` (9 cells) |

**For day-flow and npc-m3: tags are neutral facts, not scores.** `declined_politely`, `watched_from_distance`,
`ended_early`, `stepped_back` and `asked_owner` are reasonable decisions and should read that way in the
reflection and in Emma's remembered lines. A boundary is never a concern (03 §5). Only `pushed_past_discomfort`
(with `OVERWHELMED`) is genuine puppy distress, and `recovered` says the player fixed it.
**`stepped_back` means giving space.** The action moves Emma and Cooper, not the player, so a reflection must
say "you gave them more room" (or "you asked for more space"), and must never claim the player physically stepped
backward. Suggested reflection text from the tags, for example "You gave Biscuit time to watch, noticed when it
got uneasy, and gave them more room" = `observed_first` + `noticed_discomfort` + `stepped_back`.

### S3/S4: the `npc_actor.gd` additions (listed contract change, additive)

```
take_control() -> bool         release_control()           is_controlled() -> bool
control_step(dir) -> bool      control_face(dir)
set_talk_override(c: Callable) clear_talk_override()       has_talk_override() -> bool
play_dialogue(dialogue_id, speaker, lines, fallback_id = "", source = null)
                                  # the facade the actor installs as its Interactable's `ui`
                                  # only while an override is set; forwards to the real UI otherwise
```

The full contract is in the file header. In short:

- `take_control()` is false (with a warning) when the NPC is not configured or not placed. While controlled,
  `tick(dt)` feeds the routine `interacting = true` and **discards** every action it returns, so she moves only
  through `control_step()` and `control_face()`. A blocked `control_step` only turns her (D-020) and returns false.
- `release_control()` clears the flag and calls `routine.start_cooldown()` when the routine has it (npc-m2 adds it),
  so she does not greet the player at once. The next tick feeds `interacting = false` and the routine goes back to
  its route, re-planning from where she stands.
- Controlled steps run at her mover's `step_time` (npc-m2: `step_time_s`, 0.30 for Emma).
- The talk override is cleared on completion, cancellation, scene change (teardown), and when the actor leaves the
  tree. With no override set, nothing about the actor's Interactable wiring differs from npc-m1. Leaving the tree
  does not release control: the encounter owns that.
- The Interactable's own busy flag stays set while the override runs, so a second E is ignored (see known limit (b)).

### `EncounterDirector` and `EncounterController`

`scripts/encounter/encounter_director.gd` (Node, child of Main named `EncounterDirector`, D-052):

- Injectable (all optional, set before the first swap): `router`, `ui`, `db`, `talk_db`, `npc_director`,
  `puppy`, `state`. Defaults: the `SceneRouter` / `UI` / `GameState` autoloads, `EncounterDB.load_default()`, and
  Main's `get_npc_director()` / `get_puppy()`.
- `is_active() -> bool` (a controller exists and is live), `get_controller()`, `build_for_current_world() -> bool`,
  `get_db()`, `get_router()`, `get_errors()`, signal `encounter_completed(encounter_id, outcome, tags)`.
- On its router's `scene_changed` (acted on only while that router is transitioning) it builds the encounter for
  the neighborhood, unless `emma_cooper` is already completed. If Emma is not there yet it retries once on the next
  frame. It spawns Cooper (`TempCooper`), creates the controller as its own child (outside the world), and forwards
  `completed`. It rebuilds the controller after a cancelled conversation and after a failed swap (see "Rollback").
- It owns **Q** (`observe`) and **Space** (`actions`) in `_unhandled_input`; it reads nothing in `_input`.
  Q needs a controller, no input lock, and the controller's `is_observing_allowed()` (Emma and Cooper within
  `observe_range`, 8 cells). Space needs a controller and no input lock, and `request_menu()` returning true.

`scripts/encounter/encounter_controller.gd` (Node, child of the director, outside the world):

- `setup(args: Dictionary) -> bool`. Required: `world`, `emma` (NpcActor), `cooper` and `puppy` (DogControllers),
  `player` (the router's player node). Optional: `router`, `ui`, `db`, `talk_db`, `state`. It returns false with a
  `push_error` and wires nothing when something is missing or invalid, or when it was already set up.
- `is_active()` (from the conversation to teardown), `is_busy()`, `get_session()`, `get_zone()`,
  `observe_lines() -> Array[String]` (Q; sends `observed` to the session), `request_menu() -> bool` (Space; only
  while observing or greeting and not busy; **fire-and-forget**, see follow-up (g)), `teardown(reason)`
  (idempotent).
- Signals: `completed(encounter_id, outcome, tags)` and `teardown_done(reason)`.
- Teardown reasons: `completed`, `cancelled`, `scene_changed`, `world_detached`, `world_freed`,
  `controller_freed`. One `teardown(reason)` releases the input lock `encounter`, Emma's talk override and control,
  Cooper's and the puppy's holds, the no-swap guard and the camera helper, and disconnects everything it connected.
- The input lock reason `encounter` is held from staging to the end. The player/puppy swap (D-024) is off from
  staging to the end (D-053).
- The Q lines are built by `scripts/encounter/encounter_observe.gd` (a static, pure `observe(db, view)`), from the
  cue table in `encounter.json` and what the dogs show at that moment. `DogController.describe()` is never used.

### S5: the temporary Cooper, and CooperKeeper (SUPERSEDED by npc-m3, see "npc-m3 changes to this lane" at the end)

`scripts/encounter/temp_cooper_spawner.gd` (`spawn(world, emma, db)`, `find(world)`), marked TEMPORARY. An
NPC-mode `DogController` named `Cooper` under the world's `Actors`, spawned once per world beside Emma after the
NpcDirector spawns her, bound as her follower. `scripts/encounter/cooper_keeper.gd` (`static attach(dog, emma)`,
`get_errors()`) is a child node that `spawn` attaches to Cooper. It puts him back on the grid after a failed scene
swap (see "Rollback"). **npc-m3 deletes both files (S6)** as a listed change to encounter paths, and gives Cooper an
`npc` data record. When it does:

- Keep him a bound follower of Emma outside the encounter. During it the encounter `hold()`s and `release()`s him
  (`release()` rebinds to Emma, whose mover `hold()` remembered).
- Keep the keeper's job: after a rolled-back swap he must be re-registered on the grid beside Emma as her bound
  follower, in the one frame after the world re-enters the tree. The director's rebuild waits for that.

### S8: where it happens

Conversation where Emma stands. For "watch" and "greet" a short staging walk (at most 8 steps) to the nearest
cell with room, from the actual positions (mid-leg included), no teleport. If there is no room, the player is
offered to watch from where they are, or to say goodbye. Rules in design §4.1. `area:encounter` is not used and
Emma's route is untouched.

### Q and Space

The encounter owns Q (`observe`) and Space (`actions`) in `EncounterDirector._unhandled_input`, only while a
controller exists (Q also before the conversation, while Emma and Cooper are near). Q emits
`Events.observe_requested` and shows a toast. **puppy-m2:** Q on your own puppy outside an encounter is yours.
Don't consume Q in `_input`, and ignore it when `EncounterDirector.is_active()` is true, so the two don't both
answer. Observation text describes only what the graybox draws (design §5.8).

## Contract changes (as built)

Everything outside `scripts/encounter/`, `data/encounters/`, `scenes/debug/`, `tests/encounter/` and
`docs/lanes/encounter.md`. Each is listed in the PR.

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `scripts/npc/npc_actor.gd` | The S3/S4 methods above (about 130 lines, additive). Three small edits in existing code: `tick()` feeds `interacting = _controlled or busy` and returns after the routine's timers while controlled, `_exit_tree()` calls `clear_talk_override()`, and `_apply_ui()` points the Interactable at the actor while an override is set. Tests: `tests/encounter/test_npc_control.gd`, `test_npc_talk_override.gd`. | Take control of Emma, and let the encounter take the talk. | npc: npc-m2 (PR #7) edits `configure()` (one line, speed) in the same file. The second to merge keeps both sides. |
| `scripts/core/main.gd` | `_install_encounters()` (idempotent) adds an `EncounterDirector` child named `EncounterDirector`, bound to Main's router. `get_encounter_director()` (null before `_ready`). Called in `_ready()` right after `_install_npcs()`, before the first `go_to`. | Installs the encounter without a fifth autoload (D-004, D-052). | **opening-flow must keep this order** when it replaces `_ready()`: `WindowFit.fit` → `_install_dialogue()` → `_install_npcs()` → `_install_encounters()` → first `go_to`. |
| `tests/core/test_main_boot.gd` | One new test (`test_main_installs_the_encounter_director_while_it_lives`) and one line in the existing walkthrough that injects the fresh UI into the director. | Same as npc-m1's edit. | integrator (owns the test). |
| `tests/npc/test_npc_db.gd` | One assertion line: Emma's `notice_bubble`. | Follows the `emma.json` change. | npc. |
| `data/npcs/emma.json` | `notice_bubble` → "Aww, is that your puppy? He's adorable!" (spec 02 §8). One string. | The intro speech bubble is the spec's line. | npc: npc-m2 also edits this file (`_note` and `step_time_s`). Integration keeps **both**: their speed and my greeting text. |
| `docs/workflow/lanes.md` | §10: the API rows for the director, controller, actor additions, tags flag, TempCooper and CooperKeeper, and the Main row. §11: S1-S9 marked settled (T1). | Lanes §6 step 4. | integrator. |

No `project.godot` edit, no new autoload, no `class_name`, no change to `scripts/core/` other than `main.gd`, no
change to `Events` or `GameState`.

## Rollback (a failed router swap)

What happens. A `SceneRouter.go_to` that fails after the swap frees the new world and re-adds the old one. The
router re-places only the player, persistent actors and NPC actors. Emma re-registers herself on the grid (D-038),
but Cooper is a plain `DogController`, so he comes back **off the grid**. Mid-encounter, the controller holds
Cooper and the puppy and holds an input lock, so it has to give those back as well.

The repair, all inside the lane's paths (D-059):

1. **The controller cancels itself.** Emma's `tree_exiting` fires when her world leaves the tree. The controller
   tears down with reason `scene_changed` while the router is transitioning (`world_detached` otherwise), records
   nothing, and releases the input lock, Emma's talk override and control, the holds, the no-swap guard and the
   camera helper.
2. **CooperKeeper re-registers Cooper.** The keeper (a child of Cooper) waits one frame after the world re-enters
   the tree, releases any hold, and when he is still off the grid places him on the nearest free cell beside Emma
   with `setup_follow(Emma's mover, ...)`, so he is her bound follower again.
3. **The director rebuilds.** It waits (at most 5 s) for the swap to end. When the router's world is the same world,
   Emma is in the tree and placed, and Cooper is back on the grid, it replaces the controller, so E on Emma starts the
   encounter again. A swap that succeeded changed the world (the old one is freed), so nothing is rebuilt there:
   `scene_changed` builds the encounter for the new neighborhood. If the encounter is already completed, nothing is
   rebuilt.

Tests: `tests/encounter/test_rollback.gd` forces a rollback with a world that refuses the player
(`rollback_scenes.json`) while observing, while greeting, and with a checkpoint menu open. They check that nothing
is recorded, no stat changes, no signal fires, Emma is back on her routine and not stuck, Cooper is back on the grid
and not held, the puppy follows the player, the lock and swap partner are restored, the camera is back on the player
at zoom 1, and the encounter can start again. Recording that Cooper stayed off the grid is a failure there.

**npc-m3:** when Cooper moves into Emma's npc record, npc-m3 inherits the keeper's job (item 2) and deletes
`cooper_keeper.gd` with the spawner. The director's rebuild (item 3) must still find Cooper on the grid.

## Notes for other lanes

- **npc-m2 (PR #7, in flight).** Compatible with its design, read from `git show feat/npc-m2:docs/lanes/npc.md`.
  The encounter imports no `NpcMemory` and writes no `GameState.npcs`. npc-m2's `step_time_s` (0.30) is what the
  staging walk and Give them more room use, so nothing to change. `start_cooldown()` is optional for me (called
  when present). Shared files: `npc_actor.gd` and `emma.json` (see "Integration notes").
- **npc-m3.** Map outcome → tone yourself. Suggestion: `POSITIVE_GREETING` positive, `CALM_OBSERVATION` and
  `DECLINED` calm, `SUCCESSFUL_INTERVENTION` calm, `OVERWHELMED` stressful with concern `puppy_overwhelmed`
  (resolved by `recovered` or by a later calm meeting, per npc-m2's rule). `event_id` = `emma_cooper`. The tags are
  valid `NpcMemory` tags as they are. Emma never asks the puppy's name in this encounter, so there is no
  `learned_puppy_name` tag from me. You delete `temp_cooper_spawner.gd` and `cooper_keeper.gd` and take over the
  keeper's job (see "Rollback"). Read the signal from the director or the tags flag.
- **day-flow.** Read `GameState.encounters["emma_cooper"]` and the tags flag. Treat choosing space respectfully (see
  the tag note above). **`stepped_back` means the player gave them more room.** The reflection must not claim they
  stepped backward.
- **opening-flow.** Keep the install order `WindowFit.fit` → `_install_dialogue()` → `_install_npcs()` →
  `_install_encounters()` → first `go_to`.
- **puppy-m2.** `DogController.describe()` text mentions ears and a wagging tail that no graybox art shows, so the
  encounter does not use it. If puppy-m2 changes `describe()`, nothing here breaks. The encounter holds and
  releases both dogs and clears the player's `swap_partner` for the whole encounter, then restores it. Q on your own
  puppy outside an encounter is yours: ignore it while `EncounterDirector.is_active()` is true, and don't consume it
  in `_input`.
- **world.** No marker request. `area:encounter` is unused by design.

## Integration notes (for the merge)

- **npc-m2 (PR #7) and `npc_actor.gd`.** npc-m2 edits `configure()` (one line, the per-NPC speed). My additions are
  new methods plus the three small edits listed in "Contract changes". Whoever merges second resolves any conflict
  by **keeping both sides**.
- **npc-m2 and `data/npcs/emma.json`.** npc-m2 edits the `_note` and adds `step_time_s`. I change `notice_bubble`.
  Keep both: their speed, my greeting text. Also keep my one-line edit to `tests/npc/test_npc_db.gd` (the bubble
  string), or take npc-m2's version of that file and re-apply that one assertion.
- **Decision and assumption ids.** This branch holds D-047..D-059 and A-022..A-025. They were renumbered on 2026-11-17
  (when `origin/main` was merged) to sit after `main`'s D-043 (art direction, spec 05) and npc-m2's open PR #7
  (D-044..D-046, A-019..A-021, checked in `git show feat/npc-m2:docs/DECISIONS.md`), so the two PRs can merge in either
  order without a clash. If a third lane takes these ids first, whoever merges second renumbers its rows and every comment
  or doc that cites them (in `scripts/encounter/`, `tests/encounter/`, `data/encounters/`, `docs/`). OQ-D14..OQ-D16 and
  OQ-G17..OQ-G20 are new ids on this branch, and npc-m2 adds none (it edits OQ-G9 and OQ-D2 only).
- **opening-flow** must keep the install order in "Contract changes".
- **`docs/lanes/encounter.md` (this file) and the other docs** reach `main` with the branch. DEV_STATUS, DECISIONS and
  OPEN_QUESTIONS rows were `planned (encounter-emma-cooper)` and were flipped to `active` at the merge (2026-12-03).
- **The `CLAUDE.md` command alarm** (120 s) is the planning chat's file: see follow-up (h).

## Known limits and follow-ups

None of these is a blocker for the encounter as built. Each is recorded here so that nothing is a surprise.

- **(a) Staging can choose a spot where dog contact is physically impossible.** `Stage.find` requires a monotone
  path of non-solid cells between Cooper's start and the puppy, but not that the dogs can end up next to each other.
  A fence between the dogs can pass, and the scripted contact then ends at distance 2. Maybe add a stage rule
  (OQ-D14).
- **(b) REPAIRED after owner playtest 1 (2026-11-18): a controller freed or torn down mid-conversation.** It used
  to leave Emma's Interactable busy forever, so E did nothing (the owner reached it with F8 while a conversation
  was open). Now `EncounterController.teardown` aborts the opening conversation (`EncounterTalk.abort` closes the
  menu and lines on the UI and releases its lock) and `NpcActor.play_dialogue` stops waiting when the override is
  cleared or replaced (signal `talk_override_ended`). Tests: `tests/encounter/test_talk_after_encounter.gd`,
  `test_cleanup.gd::test_freeing_the_controller_mid_conversation_leaves_emma_talkable`,
  `test_npc_talk_override.gd` (clear and replace mid-talk). Normal completion followed by E was already fine
  (tested through the real `try_interact` path, after a decline and after a positive greeting).
- **(c) The recovery menu label** for asking Emma is the data label "Ask Emma to hold Cooper" (the same label as in
  the Space menu), not a wording of its own. It is a label in `encounter.json` (`menus`).
- **(d) The opening conversation menu has 5 options and the UI binds number keys 1-4.** The 5th ("A gradual greeting
  sounds good") needs the arrow keys and Enter. Consider a sub-menu (OQ-D15).
- **(e) Q for a tier-2 puppy while only watching shows no puppy line.** In OBSERVING a `react` shows the emote and
  no retreat step (the step happens at a greeting checkpoint), and the only tier-2 row in the cue table
  (`puppy_tier2`) needs the `retreat` move, so it does not match what is drawn. Q then gives Cooper's line and the
  distance only.
- **(f) Cooper's moves.** The surge never enters the close zone. All Cooper moves go through `_cooper_step` and
  `_route_cells` (`approach()` cannot route around Emma). A new scripted Cooper move must use them to keep the
  lead.
- **(g) `request_menu()` is fire-and-forget.** The Space menu opens in the background and its result is not
  awaited. The return value only says whether it opened.
- **(h) The full suite takes about 89 s against the 120 s alarm** in `CLAUDE.md`. The planning chat may want to
  raise the alarm or split the suite (OQ-D16).
- **(i) Lightly tested paths.** The CooperKeeper "no free cell near Emma" error path, and the artificial case of a
  checkpoint menu open during a forced rollback.
- **(j) Test scene.** It puts its key list on canvas layer 60, and a restart (F8) while a dialogue is open leaves
  that dialogue open.
- **(k) Unused tuning key.** `staging.retreat_steps` (2) in `tuning.json` is validated by the loader but not read.
  The tier-2 retreat is one step in the controller. Either read it or remove it.

## First playtest checklist (owner, after Slice A)

The 06 §3 questions: do players understand what they are trying to accomplish; notice and interpret the dogs'
behavior; understand how their actions change the situation; feel a reason to try another approach? Plus
**clarity** of the cues, **pace** (staging, checkpoints, total time) and whether the **choices feel meaningful**.
All numbers to adjust are in `data/encounters/emma_cooper/tuning.json`. The test scene
(`scenes/debug/encounter_test.tscn`) reloads it with F9. The step-by-step manual checklist is
[`docs/features/encounter-emma-cooper/visual-check.md`](../features/encounter-emma-cooper/visual-check.md).

## Assumptions

D-047..D-059 and A-022..A-025 in `docs/DECISIONS.md` (`active` since PR #9). Gameplay questions for
the design team: OQ-G17..OQ-G20 in `docs/OPEN_QUESTIONS.md`. Development questions from this lane: OQ-D14..OQ-D16.

## npc-m3 changes to this lane (listed contract change, 2026-12-08)

npc-m3 (S6, S7) changed these encounter paths. Plan alignment: mvp-plan @ 275bf29.

- **Deleted:** `scripts/encounter/temp_cooper_spawner.gd`, `scripts/encounter/cooper_keeper.gd` and their `.uid` files, and
  `tests/encounter/test_temp_cooper.gd` (ported to `tests/npc/test_npc_companion.gd`). Cooper is now Emma's permanent companion
  (`data/npcs/emma.json` `companion`), spawned by the NpcDirector through `scripts/npc/npc_companion.gd`. The keeper's
  rollback repair is `scripts/npc/companion_keeper.gd`, with the same behaviour and tests (`tests/encounter/test_rollback.gd`
  still pins it).
- **`scripts/encounter/encounter_director.gd`:** no longer spawns Cooper. `_build` takes him from Emma's actor
  (`get_companion()`); with no companion it reports one error ("Emma has no companion (Cooper); no encounter in this world")
  and builds nothing. `_rebuild_after_swap` waits for the same companion. A completed encounter builds nothing and leaves
  Cooper alone (he is Emma's), and a setup failure never frees him. The `dog` section of `encounter.json` is kept and
  `tests/npc/test_npc_db_companion.gd` pins it equal to Emma's `companion`.
- **Tests migrated** (assertions kept, spawner calls swapped): `encounter_fixture.gd`, `test_director.gd`, `test_rollback.gd`,
  `test_cleanup.gd`, `test_encounter_test_scene.gd`. `test_director.gd` now asserts Cooper stays after completion (including
  after a real swap and re-entry). `test_completion.gd` compares `GameState` without `npcs` after a repeat talk (the NPC wiring
  records `met` there), and four files' `NORMAL_LINE` follows Emma's new fallback line.
- **Unchanged:** the controller, the talk override, S1, S2, S3, S4, S9, the 13 tags, D-074 (a completed encounter silences the
  invitation bubble; npc-m3 sets a separate short "Hi again!" through `set_notice_bubble`, one frame after the scene change).
- **What npc-m3 reads from you:** `encounter_completed(id, outcome, tags)`, `get_db().get_encounter_id()` / `get_npc_id()`,
  `GameState.get_encounter`, and the flag `encounter.emma_cooper.tags`. It writes none of your data.
