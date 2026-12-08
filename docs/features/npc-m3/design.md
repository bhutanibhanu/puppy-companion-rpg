# npc-m3: Emma & Cooper integration (design)

Plan alignment: mvp-plan @ 275bf29 · serves AC-8, AC-7, AC-11 · beats 3 · pending: PD-2 (item 4 only: Emma's repeat meeting reduced to one line; see §9, D2)

_**Approved by the owner 2026-12-07 with the amendments in §9a** (the recovered-outcome approach changed: §4). Lane: npc (queue #7). Branch `feat/npc-m3`. Written 2026-12-07 on `main` at `275bf29` (`origin/main`, fetched). Required reading
done: CLAUDE.md, mvp-plan (all), specs 02 (§8–§11), 03, 06–10, lanes.md (§3, §4, §6, §10, §11), GAME_DESIGN, `docs/lanes/npc.md`,
`encounter.md`, `dialogue.md`, and the code listed in §2. Scoping used the owner's brief instead of a `/grill` interview: scope,
non-goals and the stop conditions are already fixed there, so the open points are in §9 for the checkpoint._

**State of the world.** The brief says opening-flow (PR #15) is "finishing". It is already merged: `1442c36` is on `main` and
`df54d5a` is its post-merge docs commit. This branch starts from it, so Main's boot, the menus and the leash are final and I
touch none of them. Parallel branches `feat/day-flow` and `feat/audio-m1` exist as worktrees but hold no commits of their own
yet (`DECISIONS.md` on both ends at D-098).

## 1. Scope

| # | Item | Seam | Done when |
|---|---|---|---|
| 1 | **Cooper permanent** | S6 (and S5 removed) | `emma.json` has a `companion`; `NpcDirector` spawns and binds him; `NpcActor.get_companion()`; `temp_cooper_spawner.gd` and `cooper_keeper.gd` are deleted; the rollback repair still works |
| 2 | **Outcome to memory** | S7, S9 | A completed encounter writes one record into Emma's memory through npc-m2's API, once |
| 3 | **Production dialogue wiring** | S4 | The `npc` condition and `npc_event` effect are on the real DialogueRules; `met` is recorded when an ordinary conversation ends; Emma's memory-aware lines replace "Lovely day for a walk" (OQ-D27) |

**Not in scope (kept, per the brief):** the encounter's control and talk-override API (S3, S4); Emma's 0.30 s pace and notice
radius 2; the 8 s cooldown from the greeting bubble (PD-5, D-046); D-074 (a completed encounter silences the *invitation* bubble).
I do not write the world phase (day-flow, through `WorldPhase`; `LATER_WALK` on encounter completion is day-flow's, and I add no phase-based route change in this slice), the puppy's temperament, or any stat. I do not edit menus,
`main.gd`, `scripts/core/`, `project.godot`, the leash, the dialogue lane's `data/dialogue/` or `scripts/dialogue/`, or Main's
install order. Mrs. Wilson is npc-m4.

**Acceptance served.** AC-8 (a later meeting with Emma reflects the earlier one, following the plan §4 priority). AC-7 is kept:
the memory write is idempotent by encounter id, so nothing is recorded twice and nothing is farmed. AC-11 is kept: the pace,
notice radius and cooldown do not change (tests stay green).

## 2. What I found in the code (verified, not assumed)

- **Cooper today.** `TempCooper.spawn(world, emma, db)` is called only by `EncounterDirector._build`, and only while
  `emma_cooper` is not completed. It reads his body from the encounter data's `dog` section (`name`, `temperament`, `color`),
  puts him on the first free neighbour of Emma's cell, sets `z_index = 1` (so Emma's 16×32 body never hides him), and attaches a
  `CooperKeeper`. `EncounterDirector._rebuild_after_swap` waits on `TempCooper.find(world)` to be back on the grid.
  Tests reference both files in `tests/encounter/` (fixture, `test_director`, `test_rollback`, `test_cleanup`,
  `test_encounter_test_scene`, and `test_temp_cooper` entirely), and `scripts/encounter/encounter_test.gd` finds him by scanning
  `Actors` for an NPC-mode dog (no import of the spawner).
- **After a completed encounter there is no Cooper at all** today (the director builds nothing). Making him permanent changes
  that on purpose: he follows Emma on every visit to the neighborhood.
- **Emma's dialogue.** `emma.json` has `dialogue_id: "npc.emma"` and one placeholder line; no dialogue data exists for it, so
  `DialogueDirector.handle` returns false and the placeholder plays. The ids the UI emits are the same on both paths:
  `Events.dialogue_ended("npc.emma")`.
- **`npc_dialogue_rules.gd`** is registered nowhere in production. Dialogue data that uses an `npc` condition is a **load error**
  on a DB built without it.
- **That decides where Emma's lines live.** Ten test files and `DialogueDirector`'s lazy default call
  `DialogueDB.load_default()` with no rules. A file in `data/dialogue/` that uses `npc` conditions would make every one of them
  log load errors (and fail the ones that assert none). So Emma's dialogue goes in the npc lane's own folder (§5.3), not in the
  dialogue lane's.
- **`record_interaction` already sets `met`**, adds the relationship step Stranger → Acquaintance, and is idempotent by
  `event_id`. `record_met` only matters for conversations that are not an interaction.
- **Boot order.** Main installs `DialogueDirector`, then `NpcDirector`, then `EncounterDirector`, then does the first `go_to`.
  `NpcDirector` is therefore the right place to wire the dialogue DB (it can reach the director through its parent), with no
  `main.gd` edit.

## 3. Design: S6, Cooper permanent

**Data.** `data/npcs/emma.json` gains an optional `companion` object, validated by `NpcDB` like the rest (D-027):

```json
"companion": {"name": "Cooper", "temperament": "playful", "color": "#c8a064"}
```

`name` a non-empty String, `temperament` a snake_case String (a content test cross-checks it against `temperaments.json`, as
dialogue.md suggests), `color` `#rrggbb`. Anything else is a load error and the NPC is skipped whole, as today. Cooper stays the
16×16 dog placeholder (spec 05 D2). His routine is following Emma, which is the existing NPC-mode `DogController` +
`TrailFollow` binding (`setup_follow(emma_mover, grid, cell, facing)`).

**Spawn.** New `scripts/npc/npc_companion.gd` (RefCounted, static): `spawn(world, owner_npc, companion_def) -> Node` and
`find(world, dog_name) -> Node`. It is the spawner's code moved into the npc lane: the same free-cell-beside-Emma rule (neighbours4
order, never a `door:` or `spawn:` cell), `z_index = 1`, the same "one per world" guard, `free()` rather than `queue_free()` on a
failed `setup_follow` so he never stays on the grid. `NpcDirector.spawn_for` calls it right after it places Emma, for any def with
a `companion`, and tells her actor. A failed companion spawn is a director error (`get_errors()`, `push_error`); Emma still
spawns.

**Exposure.** `NpcActor` gets two additive members: `set_companion(dog)` and `get_companion() -> Node` (null when none, freed or
queued for deletion). It holds a plain reference and never owns the dog: the world frees him with Emma.

**Rollback repair, kept.** `CooperKeeper` moves to `scripts/npc/companion_keeper.gd`, unchanged in behaviour and generalised in
name: after a rolled-back scene swap, one frame after the world re-enters the tree, release any hold, and if he is still off the
grid, put him on the nearest free cell beside his owner as her bound follower. `npc_companion.spawn` attaches it. Its tests move
from `test_rollback.gd` to `tests/npc/` (the encounter group is already the slowest).

**Encounter side (a listed change to encounter paths).**
- `EncounterDirector._build` takes Cooper from `emma.get_companion()`. No companion: one `_error`, no encounter in that world.
  The "I spawned him, so I free him if setup fails" branch goes away (he is not the director's to free).
- `_rebuild_after_swap` waits for `emma.get_companion()` to be back on the grid. Same timing and same 5 s bound.
- The `TempCooper` and `CooperKeeper` preloads go; the header comments are updated.
- `build_for_current_world` for a completed encounter still builds no controller and no override; Cooper now exists regardless.
- `encounter.json` keeps its `dog` section (the loader requires it and its tests pin it). A new content test asserts it equals
  Emma's `companion`, so the two cannot drift (D6, §9).

## 4. Design: S7, outcome and tags to Emma's memory

**Mapping** (new `scripts/npc/npc_encounter_memory.gd`, RefCounted, static, deterministic, no autoload access). Input: outcome id
and the tag array from `encounter_completed` (or, in the sync path below, `GameState.get_encounter` and the tags flag). Output: the
`NpcMemory.record_interaction` dictionaries.

| Outcome | tone | concern | puppy familiarity (`emma` / `cooper`) | reading |
|---|---|---|---|---|
| `POSITIVE_GREETING` | positive | none | comfortable / comfortable | dogs met and it went well |
| `CALM_OBSERVATION` | calm | none | met / met | watched from a distance, stayed comfortable |
| `SUCCESSFUL_INTERVENTION` | calm | none | met / met | uneasy, the player acted in time |
| `DECLINED` | calm | **never** | unchanged | a boundary: no progress, no penalty, never a concern (A-025) |
| `OVERWHELMED` | stressful | `puppy_overwhelmed` (also in `resolves` when `recovered`) | met / met | genuine distress; never `comfortable` (A-020) |

- **`OVERWHELMED` + `recovered` (amended by the owner): ONE interaction per encounter.** No second, calm record: that would
  count two interactions for one encounter and a calm record resolves *every* open concern, including unrelated ones. Instead
  npc-m2's `record_interaction` gets the smallest NPC-owned extension (documented in the `npc_memory.gd` header, `npc.md`
  and D-111): an optional key **`resolves: Array[String]`** (snake_case concern ids). The named concerns are set to
  `{status: resolved, acknowledged: false}` **in the same single store** as the rest of the interaction. Rules: each named
  concern must be the interaction's own `concern` or one already open, otherwise the whole call is rejected (all-or-nothing,
  nothing written); unnamed concerns are never touched; a boundary tag is still never a concern; tone stays whatever the caller
  sends. The mapping sends `{outcome: "OVERWHELMED", tone: "stressful", concern: "puppy_overwhelmed", resolves:
  ["puppy_overwhelmed"]}` when the tags hold `recovered`, so `last_outcome` stays the actual outcome, `interactions` goes up by
  one, and Emma's first repeat line is the **recovery** line (plan §4 priority 2), once. Without `recovered` the concern stays open
  and the first repeat line is the **check-in** (priority 1). Existing calls (no `resolves`) behave exactly as before.
  Tests: the extension on its own (opened and resolved together, resolving an already-open concern, an unknown or unrelated
  concern rejected, others untouched, replay no-op, JSON round trip), then the mapping and the two dialogue variants.
- **Tags:** the encounter's 13 tags are valid memory tags as they are. I add two boundary tags from spec 03 §4 so the
  "boundary is never a concern" vocabulary is real: `greeting_declined_politely` when the tags hold `declined_politely`, and
  `requested_more_space` when they hold `stepped_back` (the player *asked for* more room; the player did not step back).
  `learned_*` tags are not written: Emma never asks the names in this encounter, so her lines never use `{puppy}` or `{player}`.
- **`event_id` = the encounter id** `emma_cooper`. A replay is a rejected no-op in npc-m2, so a re-sent signal, a re-run of the
  sync, a second visit or a state restored by `from_dict` cannot record twice (tested for every path).

**When it runs.** One entry point, `NpcEncounterMemory.sync(memory, state, npc_id, encounter_id)`: if the encounter is completed
in `state` and Emma's record does not list it in `completed`, record it from the stored outcome and the stored tags flag. It runs
(a) immediately on `EncounterDirector.encounter_completed` (so her very next line is right) and (b) on each neighborhood entry,
which heals a missed signal and a state restored by `from_dict`. Both paths call the same function, so the result is identical.
Neither reads encounter internals or writes `GameState.encounters` (S2).

## 5. Design: production dialogue wiring and Emma's lines

### 5.1 Who wires what (no `main.gd` edit)

A new Node, `scripts/npc/npc_memory_wiring.gd`, is created as a child of `NpcDirector` in its `_ready` (named `NpcMemoryWiring`).
It owns one `NpcMemory` (injectable, default `NpcMemory.new()`), and everything below. Injectables for tests: `memory`, `state`,
`dialogue_director`, `encounter_director`, `npc_db`.

0. **Safe standalone, safe to tear down.** Every outside object is looked up defensively: a standalone or test-injected
   `NpcDirector` (parent without `get_dialogue_director`, no parent, an injected or freed director) never errors and never
   overwrites a DB someone else assigned. Every connection (`Events.dialogue_ended`, `Events.scene_changed`, the encounter
   director's `encounter_completed`) is made once, is disconnected in `_exit_tree`, and is also dropped if the encounter director
   it was made on is freed; a test frees the wiring, the encounter director and Main and checks no connection is left.
1. **Rules and DB.** Build a `DialogueRules`, `NpcDialogueRules.register(rules, memory)`, build one `DialogueDB` from every
   `data/dialogue/*.json` **plus** `data/npcs/dialogue/*.json`, loaded with those rules (`load_files`, sorted). Assign it to
   `get_parent().get_parent().get_dialogue_director().db` while that is still null, i.e. before the director's own lazy default
   load (which would log load errors for Emma's dialogue). The load is eager (five small files, plus Emma's) at the moment the
   `NpcDirector` enters Main, in place of the director's lazy load. Idempotent, and a no-op when the director already has a DB.
2. **`met`.** Connect `Events.dialogue_ended(id)`. For an id that is `npc.<npc_id>` and a known NPC, call `memory.record_met`.
   This covers data dialogue and the placeholder fallback alike, and is generic for npc-m4. It does not match
   `emma_cooper.*` (the encounter's own conversation) or any `house.*` / `puppy.*` id. After the encounter it is a no-op
   (`record_interaction` already set `met`).
3. **S7.** Find `Main.get_encounter_director()` lazily on the first `scene_changed` (it exists by then), connect
   `encounter_completed` once, run `sync`.
4. **Post-encounter bubble** (D1, §9).

### 5.2 The "Hi again" bubble (D-074 kept)

D-074 stays: a completed encounter silences the invitation bubble. On top of it, once the encounter is completed the wiring sets
Emma's notice bubble to a short `repeat_notice_bubble` string from her data (`"Hi again!"`), through the existing
`NpcActor.set_notice_bubble`. Ordering: the encounter director silences her on `scene_changed` after the `NpcDirector` ran, so the
wiring applies the bubble one process frame later and a test pins that it wins. It is data, one key (`repeat_notice_bubble`, an
optional `NpcDB` String), and removing the key removes the bubble. The first-meeting invitation never replays (only the short string is ever used after completion). The cooldown, notice radius,
"one greeting per approach" and the contextual E cue are untouched.

### 5.3 Emma's dialogue (the part you review)

File: `data/npcs/dialogue/emma.json`, dialogue id `npc.emma`, `_provisional`. The npc lane owns `data/npcs/`; the folder is not
read by `NpcDB` (it lists `*.json` at the top level only; a test pins that) and not by `DialogueDB.load_default`.

Variants in data order; exactly one `variant` condition is true for her at a time, so order does not decide priority (plan §4):

| Variant | When | First lines (draft wording) |
|---|---|---|
| `concern_open` (check-in, `acknowledge puppy_overwhelmed`) | overwhelmed, not recovered | "Oh, hey. I'm so sorry about Cooper earlier. He got way too worked up." / "I'm keeping him closer from now on. We'll give your pup some room." |
| `concern_resolved` (recovery, `acknowledge`) | overwhelmed, then recovered | "There you two are! Thank you for giving Cooper room earlier." / "I keep telling him to slow down. He's trying, I promise." |
| outcome `POSITIVE_GREETING` | greeted | "There's our little friend! Cooper, look who's here!" (spec 03 §8) / "He's been wagging since you two said hello." |
| outcome `CALM_OBSERVATION` | watched | "Hi again! Thanks for letting the dogs take their time earlier." / "Cooper settled down so nicely just watching. I should try that more." |
| outcome `SUCCESSFUL_INTERVENTION` | acted in time | "Hey, you two! You noticed when it got to be too much, and you said something. Thank you." / "I'll slow him down sooner next time." |
| outcome `DECLINED` | chose space | "Hey, it's you two again! Don't worry, I'll keep Cooper over here." (spec 03 §8) / "No pressure at all. Take all the time you need." |
| outcome `OVERWHELMED` (after the check-in) | later visits | "Hi again. Cooper's calmer now, but I'm still keeping him close." |
| other outcome, or `met` | an ordinary talk, no outcome | "Oh, hi again! Nice day for a walk." |
| first meeting (the default `start`) | the encounter never built | "Oh, hello! Is that your puppy? What a sweetheart." / "This is Cooper. He's friendly, I promise. Just a little excitable!" |

**Follow-up (the "short follow-up conversation", spec 03 §12.7).** After the opener, every variant except the first-meeting and
the generic one offers one small menu, "Anything you wanted to ask?": **How's Cooper doing?** (one reply chosen by tag:
`pushed_past_discomfort`, `greeted`, `declined_politely`, `watched_from_distance`, else a default) or **Just saying hi.**
(Esc does the same), then a short goodbye. Replies are neutral facts about a happy, excitable dog; they never score the player.
The five replies are in the file. **PD-2 item 4** (cut the repeat meeting to one line) means deleting the menu node and keeping one
panel per variant: it is a data deletion, not a rewrite (D2).

Tone rules, from specs 02/03 and the encounter's tag note: no numbers, ratings or safety labels (02 §7); never blame the player;
a decline, a watch, "gave them more room" and "asked Emma to hold Cooper" read as reasonable choices; only the overwhelmed path
mentions distress, kindly, with the recovery acknowledged. No pronoun for the puppy, and no `{puppy}` / `{player}` token (no
`learned_*` tag exists, §4).

## 6. Contract and cross-lane changes (listed; one more in the PR)

| Path | Change | Why | Lanes |
|---|---|---|---|
| `scripts/encounter/temp_cooper_spawner.gd` (+ `.uid`) | **Deleted** | S6 | encounter |
| `scripts/encounter/cooper_keeper.gd` (+ `.uid`) | **Deleted** (moved to `scripts/npc/companion_keeper.gd`) | S6, keep the rollback repair | encounter |
| `scripts/encounter/encounter_director.gd` | `_build` and `_rebuild_after_swap` use `emma.get_companion()`; spawner and keeper preloads and header text removed | S6 | encounter |
| `scripts/encounter/encounter_test.gd` | Cooper found through Emma's companion instead of an `Actors` scan (only if the scan breaks; otherwise untouched) | S6 | encounter |
| `tests/encounter/` | `test_temp_cooper.gd` deleted (ported to `tests/npc/`); fixture, `test_director`, `test_rollback`, `test_cleanup`, `test_encounter_test_scene` updated | S6 | encounter |
| `scripts/npc/npc_memory.gd` (npc-owned; saved memory data) | New optional `resolves` key on `record_interaction` (§4); additive, existing calls unchanged; header, `npc.md`, tests in `tests/npc/` | Record recovery atomically with the encounter | npc, day-flow and puppy-m2 read memory only through the unchanged reads |
| `docs/workflow/lanes.md` §10, §11 (S5, S6), `docs/technical-design.md` §3, `docs/lanes/encounter.md` | API rows and the two "TEMPORARY" rows replaced, S5 marked superseded | lanes.md §6 step 4 | integrator, encounter |
| `docs/lanes/npc.md`, `DECISIONS.md`, `OPEN_QUESTIONS.md`, `DEV_STATUS.md` | this lane's rows | CLAUDE.md sync rules | — |

**Not touched:** `scripts/core/` (including `main.gd`), `project.godot`, `scripts/dialogue/`, `data/dialogue/`, `scripts/menus/`,
`scripts/puppy/` and `scripts/day/`. If the build shows a test under `tests/core/` needs a one-line change (for example if a Main
boot test asserts the dialogue director's `db` is null at boot), I will stop and list it rather than edit it in passing.

## 7. Tests

New, in `tests/npc/` (the encounter group is near the alarm; `tests/npc/` has room, and I will time it):
- `test_npc_db_companion.gd`: valid, each invalid field, skipped whole, defaults; `repeat_notice_bubble`.
- `test_npc_companion.gd`: ported from `test_temp_cooper.gd` (one per world, beside Emma, never on a door/spawn cell, bound
  follower, `free()` on failure, freed with the world and off the grid) plus `get_companion()` before and after a free.
- `test_companion_keeper.gd`: ported rollback cases (off the grid after re-entry, held, idempotent, no free cell, owner freed).
- `test_npc_encounter_memory.gd`: every outcome × the tone, concern and familiarity table; `DECLINED` never opens a concern even
  with `requested_more_space`; `OVERWHELMED` with and without `recovered` (check-in vs recovery by `select_variant`); idempotent
  by event id (signal then sync, sync twice); a JSON round trip; no write to `GameState.encounters`.
- `test_npc_memory_wiring.gd`: rules registered once and the real DB loads with **zero** errors; the DB is assigned before the
  first conversation and the director's own lazy load never runs; `met` on `npc.emma` only (not `house.*`, not the encounter
  conversation), placeholder fallback included; the bubble wins over the silence; no duplicates on scene re-entry.
- `test_emma_dialogue_content.gd`: the real file against the real rules; every variant is reachable and plays to its end; panel
  length within the dialogue box limits; no `{puppy}`/`{player}`; no numbers; the `DECLINED` path says nothing about distress.
- `test_npc_companion_integration.gd` (the AC-8 check): the real boot path (Main, real encounter director, fresh UI), **Emma's routine
  active** (not parked), and **real key events** (`move_*`, `interact`, the choice keys) through the player controller and the UI, not
  calls to the Interactable. Complete the encounter for each outcome including recovered and unrecovered overwhelmed, walk up to Emma,
  press E, and read the line the UI shows; check Cooper is still there, on the grid and following, right after completion and after
  leaving and re-entering the neighborhood (and after a forced rollback); re-enter and read the line again;
  check one record, `completed` once, no stat change from the repeat talk, and a `to_dict` / `from_dict` round trip.

Existing suites stay green: the encounter group (with its Cooper tests now on Emma's companion), `tests/npc/`, and
`tests/core/ tests/art/ tests/dialogue/ tests/world/ tests/integration/ tests/opening/`. Boot smoke: exit 0, zero `ERROR` lines.
Because this is scene and boot-adjacent behaviour (a new dog on every neighborhood entry, a new bubble), I will also capture a short
movie-mode run (Emma and Cooper walking, the E dialogue after each of a decline and an overwhelmed run) and put the frames in
`visual-check.md`.

## 8. Decisions and assumptions I will record (reversible)

Ids reconciled 2026-12-07: `main`, `feat/day-flow` and `feat/audio-m1` all end at D-098, A-041, OQ-D40, OQ-G21 and none has a design
yet, so I use **D-110 to D-119, A-050 to A-059, OQ-D50 to OQ-D59, plus OQ-G25** (the owner reserved the first three for this lane on 2026-12-07; day-flow moves its
conflicting ranges). Planned rows:

- **D-110** Cooper is Emma's `companion` data, spawned by `NpcDirector`, exposed as `NpcActor.get_companion()`; the encounter's
  spawner and keeper are removed and the keeper's job moved to the npc lane.
- **D-111** S7 mapping, the one sync entry point (idempotent by encounter id, signal plus scene-entry heal), and the `resolves` extension to `NpcMemory.record_interaction` (one interaction per encounter, recovery recorded atomically).
- **D-112** Production dialogue wiring lives in `NpcMemoryWiring` under `NpcDirector`: one DB from both dialogue folders, assigned
  eagerly before the director's lazy load; `met` from `dialogue_ended("npc.<id>")`.
- **A-050** familiarity per outcome (§4 table) is provisional, gameplay-adjacent, for the design team (spec 06 §3 layer 2).
- **A-051** `OVERWHELMED` + `recovered` is one record whose `resolves` closes `puppy_overwhelmed` at once; the actual outcome and tone are kept.
- **A-052** Emma's wording, the follow-up menu and `"Hi again!"` are dev drafts for the owner and design team (spec 01 §8).
- **A-053** the encounter's `dog` section stays and is cross-checked against `companion`.
- **OQ-G25** (design team): should a calm repeat conversation resolve an *acknowledged* open concern? Built: no. In this outing no
  later calm interaction with Emma exists, so after the check-in the concern stays open and her later lines use the outcome
  variant. The API supports resolution for a future encounter.

## 9. Decisions (settled by the owner 2026-12-07; the open list is closed)

D1 yes: the "Hi again!" bubble after completion. D2 full repeat conversation. D3 and D5 approved: the separate NPC dialogue folder
and the eager wiring, handled safely for standalone or injected directors with cleanup on teardown. D4 approved provisionally.
D6 approved: permanent Cooper, the data in two places guarded by an equality test, and rollback repair, grid occupancy, following
and encounter cleanup all preserved. The wording drafts in §5.3 are approved: nothing blames the player, nothing treats declining as
a failure. PD-2 item 4 is **not taken**.

## 9a. Amendments applied

1. Recovered outcome: one interaction per encounter, with the NPC-owned `resolves` extension (§4, D-111), not a second calm record.
2. The wiring node is safe with standalone or injected directors and disconnects everything on teardown (§5.1 item 0).
3. Idempotence is tested for duplicate signals, scene-entry sync and serialization.
4. No phase-based route changes; day-flow owns the world phase (§1).
5. Reserved ids D-110..D-119, A-050..A-059, OQ-D50..OQ-D59 (§8).
6. Verification is keyboard-driven with Emma's routine running (§7). Shared-change QA rules apply: `NpcMemory.record_interaction`
   is saved memory data and the encounter paths are another lane's, so a fix touching either gets both reviewers on the whole
   diff (CLAUDE.md QA rule). The PR is opened, not merged.

## 10. Build sketch (the plan goes in `progress.md` after you approve this)

1. `NpcDB` keys (`companion`, `repeat_notice_bubble`) and data. 1b. `NpcMemory` `resolves` extension. 2. `npc_companion.gd`, `NpcActor` exposure, `NpcDirector` spawn.
3. `companion_keeper.gd` and its tests. 4. Encounter side: director, fixture and test migration, delete the two files; the full
encounter group stays green. 5. S7 mapping and `sync`. 6. `NpcMemoryWiring`: DB, `met`, signal, bubble. 7. Emma's dialogue file
and content tests. 8. The AC-8 integration test, the movie-mode capture and `visual-check.md`. 9. Docs (lanes.md, technical-design,
lane notes, DECISIONS, OPEN_QUESTIONS, DEV_STATUS). One verified commit per task, the suite groups before each, the boot smoke
whenever scenes or boot-adjacent code change.
