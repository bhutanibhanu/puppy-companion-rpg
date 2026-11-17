# Lane notes: encounter

Running notes for the encounter lane (`scripts/encounter/`, `data/encounters/`,
`scenes/debug/encounter_test.tscn`, `tests/encounter/`). Append, don't rewrite (lanes.md §7). Decisions
live in `docs/DECISIONS.md`; this file points at them.

Design: [`docs/features/encounter-emma-cooper/design.md`](../features/encounter-emma-cooper/design.md).
Plan: [`progress.md`](../features/encounter-emma-cooper/progress.md).

_This file is written on `feat/encounter-emma-cooper` and reaches `main` when the lane merges. Another
lane's chat can read it now with `git show feat/encounter-emma-cooper:docs/lanes/encounter.md`._

## encounter-emma-cooper: published interface (design approved 2026-11-16)

Names below are final once the owner approves `progress.md`. After that, a change is a contract change
(lanes.md §6), listed here and in the other lane's notes. If the build must change a name, this section is
amended in the same commit and the change is called out in the PR.

### S1: ids

- Encounter id: **`emma_cooper`**.
- Outcome ids (a fixed list, case as written):
  `POSITIVE_GREETING`, `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION`, `OVERWHELMED`, `DECLINED`.
- `DECLINED` is a valid, polite completion with **no stat penalty** (owner decision 4). Choosing space is a
  reasonable decision.

### S2/S9: completion, and how to read it

- The completion record is the core call `GameState.record_encounter("emma_cooper", outcome)`
  (`get_encounter`, `is_encounter_completed`), unchanged. The encounter never writes `GameState.npcs`.
- **Tags** are the flag **`encounter.emma_cooper.tags`**: an Array of Strings (each matching
  `^[a-z][a-z0-9_]*$`, in the vocabulary order below, no duplicates). Read it with
  `GameState.get_flag("encounter.emma_cooper.tags", [])`. It is saved with the flags, so you can read it later
  without having seen any signal.
- **A completed record always has the flag.** Write order is one synchronous block: `record_encounter` first (if
  it returns false nothing else happens), then the flag, then the stat changes, then the signal.
- **Signal:** `EncounterDirector.encounter_completed(encounter_id: String, outcome: String, tags: PackedStringArray)`.
  Emitted **once**, after the record, the tags and the stat changes are all in place. Get the director with
  `Main.get_encounter_director()` (null before `_ready`). A repeat completion changes nothing and emits nothing.
  There is no new `Events` signal (owner decision 2).
- The tags and the stat changes apply once per game (`record_encounter` is the guard). Repeat conversations with
  Emma change no stat.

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
| `approached_gradually` | a greeting was accepted and no Continue was chosen while the puppy showed unease |
| `noticed_discomfort` | Give them more room, Ask Emma or End chosen after unease was shown and before the limit |
| `stepped_back` | the player **gave them more room** ("Give them more room", the spec's Step Back): Emma led Cooper back. **The player did not step backward** |
| `asked_owner` | "Ask Emma to hold Cooper" was used |
| `ended_early` | the player ended the encounter before any contact |
| `pushed_past_discomfort` | the pressure limit was reached |
| `recovered` | after being overwhelmed, the player gave room, asked Emma, or ended |
| `greeted` | the dogs actually met |
| `walked_away` | the player left beyond `leave_radius` |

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
set_talk_override(c: Callable) clear_talk_override()
play_dialogue(id, speaker, lines, fallback_id, source)   # the facade the actor installs on its Interactable
                                                         # only while an override is set; forwards to the real UI otherwise
```

Behavior (full contract in the file header once built):

- While controlled the routine is fed `interacting = true` and its returned actions are discarded.
  `release_control()` returns to the normal `interacting → false` path (RETURNING, re-plan if she moved) and
  calls `routine.start_cooldown()` when the routine has it.
- Controlled steps run at her mover's `step_time` (npc-m2: `step_time_s`, 0.30 for Emma).
- The talk override is cleared on completion, cancellation, scene change, and when the encounter node is freed.
  With no override set, nothing about the actor's Interactable wiring differs from npc-m1.

### S5: the temporary Cooper

`scripts/encounter/temp_cooper_spawner.gd`, marked TEMPORARY. An NPC-mode `DogController` under the world's
`Actors`, spawned once per world beside Emma after the NpcDirector spawns her, bound as her follower. **npc-m3
deletes this file (S6)** as a listed change to encounter paths, and gives Cooper an `npc` data record. When it
does:

- Keep him a bound follower of Emma outside the encounter. During it the encounter `hold()`s and `release()`s him
  (`release()` rebinds to Emma, whose mover `hold()` remembered).
- **Router rollback:** a failed `go_to` re-places only the player, persistent actors and NPC actors. A
  `DogController` that is not an NPC actor comes back off the grid. The encounter handles it inside its own paths:
  it cancels when Emma leaves the tree, and a helper attached by the spawner re-registers Cooper beside Emma on
  re-entry. Cooper as an NPC-record companion must keep that behavior (npc-m3 inherits the helper's job).

### S8: where it happens

Conversation where Emma stands. For "watch" and "greet" a short staging walk (at most 8 steps) to the nearest
cell with room, from the actual positions (mid-leg included). If there is no room, the player is offered to watch
from where they are, or to say goodbye. Rules in design §4.1. `area:encounter` is not used and Emma's route is
untouched.

### Q and Space

The encounter owns Q (`observe`) and Space (`actions`) in `EncounterDirector._unhandled_input`, only while an
encounter is active (Q also while it is available and Emma and Cooper are near). It emits
`Events.observe_requested`. **puppy-m2:** Q on your own puppy outside an encounter is yours. Don't consume Q in
`_input`, and ignore it when `EncounterDirector.is_active()` is true, so the two don't both answer.
Observation text describes only what the graybox draws (design §5.8).

## Contract changes (planned; each is listed in the PR)

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `scripts/npc/npc_actor.gd` | The S3/S4 methods above. Additive. Tests in `tests/encounter/`. | Take control of Emma, and let the encounter take the talk. | npc: npc-m2 edits `configure()` (one line, speed) in the same file. The second to merge resolves it, **keeping both**. |
| `scripts/core/main.gd` | `_install_encounters()` (idempotent) adds an `EncounterDirector` child named `EncounterDirector`. `get_encounter_director()`. Called in `_ready()` right after `_install_npcs()`, before the first `go_to`. | Installs the encounter without a fifth autoload (D-004). | **opening-flow must keep this order** when it replaces `_ready()`: `WindowFit.fit` → `_install_dialogue()` → `_install_npcs()` → `_install_encounters()` → first `go_to`. |
| `tests/core/test_main_boot.gd` | One new test for the director. Existing checks unchanged. | Same as npc-m1's edit. | integrator (owns the test). |
| `data/npcs/emma.json` | `notice_bubble` → "Aww, is that your puppy? He's adorable!" (spec 02 §8). One string. | The intro speech bubble is the spec's line. | npc: npc-m2 also edits this file (`step_time_s`). Integration keeps **both**: their speed and my greeting text. |
| `docs/workflow/lanes.md` §10/§11 | Rows for the director, the actor additions and the final S1–S9 names. | Lanes §6 step 4. | integrator. |

## Notes for other lanes

- **npc-m2 (in flight).** Compatible with your design, which I read from
  `git show feat/npc-m2:docs/lanes/npc.md`. I don't import `NpcMemory` or write `GameState.npcs`. Your
  `step_time_s` (0.30) is what my staging walk and Give-room use, so nothing to change. `start_cooldown()` is
  optional for me (I call it when present). The only shared file is `npc_actor.gd`.
- **npc-m3.** Map outcome → tone yourself. My suggestion: `POSITIVE_GREETING` positive, `CALM_OBSERVATION` and
  `DECLINED` calm, `SUCCESSFUL_INTERVENTION` calm, `OVERWHELMED` stressful with concern `puppy_overwhelmed`
  (resolved by `recovered` or by a later calm meeting, per npc-m2's rule). `event_id` = `emma_cooper`. The tags are
  valid `NpcMemory` tags as they are. Note that Emma never asks the puppy's name in this encounter, so there is no
  `learned_puppy_name` tag from me.
- **day-flow.** Read `GameState.encounters["emma_cooper"]` and the tags flag. Treat choosing space respectfully (see
  the tag note above).
- **opening-flow.** Keep the install order above.
- **puppy-m2.** `DogController.describe()` text mentions ears and a wagging tail that no graybox art shows, so the
  encounter does not use it. If puppy-m2 changes `describe()`, nothing here breaks. The encounter holds and
  releases both dogs and clears the player's `swap_partner` for the whole encounter, then restores it.
- **world.** No marker request. `area:encounter` is unused by design.

## First playtest checklist (owner, after Slice A)

The 06 §3 questions: do players understand what they are trying to accomplish; notice and interpret the dogs'
behavior; understand how their actions change the situation; feel a reason to try another approach? Plus
**clarity** of the cues, **pace** (staging, checkpoints, total time) and whether the **choices feel meaningful**.
All numbers to adjust are in `data/encounters/emma_cooper/tuning.json`. The test scene reloads it with a key.

## Assumptions

See the decision rows E1–E12 once recorded in `docs/DECISIONS.md` (`planned (encounter-emma-cooper)`).
