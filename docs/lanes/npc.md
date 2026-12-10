# npc lane notes

Running notes for the npc lane (spec 03): assumptions, contract changes, and requests to other
lanes. Append, don't rewrite (lanes.md §7).

## npc-m1 (2026-11-10)

### Marker contract with world-m1 (proposed by npc-m1; world-m1 owns names and cells)

world-m1 runs in parallel in its own worktree, so neither lane can see the other's unmerged
work. This is the minimal contract npc-m1 codes against. If world-m1 settles on different names,
only `data/npcs/*.json` changes on the npc side.

| Marker | Cells | Meaning | Used by |
|---|---|---|---|
| `waypoint:park_bench` | 1 | A walkable cell next to the bench (not the bench tile). | Emma (M1, M3), Maya (later) |
| `waypoint:park_entrance` | 1 | A walkable cell just inside the park entrance. The entrance stays at least 2 cells wide. | Emma, Daniel (later) |
| `waypoint:porch_plants` | 1 | A walkable cell in front of the porch plants. | Mrs. Wilson (M4) |
| `waypoint:path_loop_1` … `_4` | 1 each | The walking-path loop's corners, clockwise, on path tiles. | Emma, Maya, residents |
| `waypoint:sidewalk_park` | 1 | A sidewalk cell near the park entrance. | Emma |

Rules for every `waypoint:*` marker:
- Exactly one cell.
- Not solid.
- Not on, and not blocking, a `door:*` or `spawn:*` cell.
- Outside `area:encounter`.
- All of them reachable from each other by 4-direction walking.

**Integration requirement (done 2026-11-11, see "Integration with world-m1" below):** world-m1
shipped these exact markers. `data/npcs/emma.json` now uses markers only, and on a map with
`waypoint:*` markers a waypoint without a marker is an error (A-015).

The spawner also refuses waypoints on `door:*` / `spawn:*` cells and avoids them when pathing.

### Contract changes

- **`scripts/core/main.gd`: Main installs the NPC director (D-039, approved by the owner
  2026-11-10).**
  - **Added:** `_install_npcs()` (idempotent) adds an `NpcDirector` child named `NpcDirector`,
    bound to `get_router()`. `_ready()` calls it right after `_install_dialogue()`, before the
    first `go_to`.
  - **Also added:** `get_npc_director()` (null before `_ready`).
  - **Unchanged:** nothing existing changed (DialogueDirector and puppy setup as before).
  - **Why:** data-driven NPC placement (lanes.md §5) without a fifth autoload or edits to world
    scenes.
  - **Tests:**
    - New: `tests/core/test_main_boot.gd::test_main_installs_the_npc_director_while_it_lives`.
    - Changed: the boot walkthrough now injects its fresh UI into the director as well, so NPCs
      outside never touch the `UI` autoload.
  - **Lanes affected:** opening-flow must keep calling `_install_npcs()` when it replaces the
    quick-start `_ready()`.

### Assumptions

A-015 to A-018: see `docs/features/npc-m1/design.md` and `DECISIONS.md`.

### Integration with world-m1 (done 2026-11-11)

world-m1 merged first (PR #4) with exactly the proposed marker names (its D-035). This branch
merged `main`:
- Renumbered its rows: Main installs the NPC director is D-039 (was D-034, then D-037 until display-fill merged), NPC re-entry
  re-registration is D-038 (was D-035).
- Dropped the graybox `cell` fallbacks from `data/npcs/emma.json` (A-015).
- Pointed the real-map tests at the marker cells: bench (14,16), loop NW (4,16), loop SW
  (4,23), park entrance (10,14), sidewalk (12,12).
- A headless route probe on the new map showed her walking the route with no jumps and no
  errors.

### Integration dependencies (as written before world-m1 merged)

- **world-m1 markers:** `data/npcs/emma.json` names the marker contract above.
  - Today it runs on the graybox fallback cells, because no `waypoint:*` markers exist on `main`.
  - Once world-m1 merges, any `waypoint:*` marker switches the map to marker-contract mode. Then
    every marker Emma names must exist, have exactly one cell, and be walkable and off `door:*` /
    `spawn:*` cells. Anything else is a clear `NpcDirector` / `NpcDB` error, and that waypoint is
    dropped. Staying out of `area:encounter` is part of the contract but isn't checked in code.
  - After world-m1 merges:
    1. Check her five markers resolve.
    2. Adjust the names in `emma.json` if world-m1 renamed any.
    3. Drop the `cell` fallbacks in npc-m2.
- **opening-flow:** keep calling `Main._install_npcs()` (D-039), after the `WindowFit.fit` call display-fill put first (D-037).
- **Integrator:** the `scripts/core/scene_router.gd` header still describes OQ-D13 as an open
  limit. It's resolved in the npc lane by D-038 with no core change. lanes.md §10 is updated;
  the core header comment is left for the integrator.

### Decisions on this branch

- **D-039:** Main installs the NPC director.
- **D-038:** NPCs re-register on their grid when they re-enter the tree (resolves OQ-D13).
- **A-015:** marker-first waypoints. Graybox `cell` fallbacks only on marker-less maps; Emma
  uses markers only since the integration.
- **A-016:** provisional routine tuning. It was retuned after the T9 visual check: blocked retry
  0.5 s × 2, up to 2 re-plans per leg avoiding every blocker seen on that leg.
- **A-017:** the route restarts on entering a scene.
- **A-018:** Emma alone, with placeholder lines.

### T9 visual check (movie mode, 2026-11-10)

Seen in the real game, with 480×270 frames:
- Emma sits at the bench, then walks the path loop, the park entrance and the sidewalk, one cell
  per step.
- Passing within 2 cells shows "Oh, hello!" once.
- E while facing her opens her placeholder line, and she holds still until it closes.
- Afterwards she pauses about 1 s beside the player, steps around, and walks on with no overlap.

The first capture found a 4 s stall: the player's idling puppy stood on her re-planned path, and
she then skipped a waypoint. The T9 follow-up fixed it (A-016).

Known placeholder limit: the 16×32 player body can hide the puppy on the tile above it. This was
already accepted for the art pass.

### Notes for npc-m2

- Memory goes in `GameState.npcs[id]` (record shape is ours). Emit `Events.npc_event_recorded`
  from a helper in `scripts/npc/`, and add the world-phase setter.
- Memory-aware dialogue uses the dialogue lane's `DialogueRules.register_condition`
  (`docs/lanes/dialogue.md`). Emma's `dialogue_id` `npc.emma` has no dialogue data yet, so her
  `lines` play as the placeholder.
- Routine progress across scene changes isn't kept (A-017). Revisit it with memory if routines
  should change after encounters (03 §12).
- OQ-D2 (a repeatable test method for first vs. repeat meetings) is ours.

### QA round 1 follow-ups

- **Fix round 1:**
  - F1: synchronous re-registration on re-entry, D-038 amended.
  - F2: the director forwards NpcDB errors and reports a route whose consecutive waypoints have
    no static path (she still spawns); a real-DogController blocker regression test.
- **Deferred:**
  - The facing-name map is duplicated in `NpcRoutine` / `NpcDirector` / `NpcDB`; merge it in
    npc-m2.
  - `NpcDB._is_int` accepts huge integral floats; add a range clamp.
  - A one-cell corridor and two NPCs head-on (npc-m3, when Cooper and other NPCs exist).
  - A partial marker-contract map test once world-m1's real map exists.
  - A large `dt` through the actor across notice, interact and return.
  - The world freed while a dialogue with an NPC runs (likely unreachable: the locks stop doors).
  - The production `ui == null` path (bubble on the `UI` autoload) isn't exercised by tests, which
    keep the autoload idle. The T9 movie-mode run exercised it for real.

### QA round 2 follow-ups (fix round 2)

- **G1:** on a marker-contract map, a waypoint with no `marker` is now an error and is dropped
  (owner plan clarification 2). Only marker-less maps use `cell`. The npc fixtures gained
  `waypoint:se` / `waypoint:sw`; tests that check door, spawn and solid cells use the graybox
  fixture map.
- **G2:** doc nits: the OQ-D13 row, A-015, the design signatures.
- **Left as is (Codex, non-blocking):** when an NPC's last cell was claimed while its world was out
  of the tree, it re-registers on the same frame's deferred flush rather than before `go_to()`
  returns. SceneRouter never claims cells that way, so only arbitrary code could trigger it.
  Revisit if a future system registers actors on a detached world.

### QA round 3 (both SHIP): deferred to npc-m2

- `NpcDirector.get_errors()` should also carry the waypoint errors `resolve_route` reports when
  the route still has 2 or more valid waypoints. Today they only reach the log via NpcDB's
  `push_error`.
- On a marker-contract map, require the `waypoint:` prefix for route markers. Today any
  single-cell marker such as `object:*` is accepted.
- Re-entry after another actor claimed the NPC's cell is deferred (see the QA round 2 note above).

## npc-m1 merged (2026-11-11)

- **Merge:** PR #5, merge commit `11e07df`, after integrating world-m1 (PR #4) and display-fill
  (PR #6). display-fill owns D-037, so the NPC install is D-039. D-038, D-039 and A-015–A-018 are
  now active.
- **Main on main:** suite 593 passed, 0 failed; boot smoke clean.
- **Done after the merge:**
  - The `scene_router.gd` header's stale OQ-D13 comment is refreshed (comment only).
  - opening-flow's lane prompt and mvp-plan now carry both startup requirements: `WindowFit.fit`
    first, and `_install_npcs()` (with `_install_dialogue()`) before the first `go_to`.
- **Still open for the owner:** a play check of the provisional timings (A-016).
- **npc-m2** is next in this lane. Start it with `/pipeline npc-m2` from the main checkout; the
  follow-ups above are its backlog.

## Owner playtest of npc-m1 on merged main (2026-11-11): backlog for npc-m2

1. **Emma walks too fast.**
   - Today she uses GridMover's default `step_time` of 0.15 s per tile, the same as the player.
   - Follow-up: an NPC-specific step time, data-driven per NPC (for example `step_time_s` in
     `data/npcs/*.json`), comparing 0.25–0.30 s per tile against 0.15 s.
   - The final speed needs another owner play check.
2. **The notice distance feels good.** Keep `notice_radius` 2; that part of A-016 is confirmed.
3. **The greeting cooldown didn't feel like 8 s.** Verify it in npc-m2, then report it in plain
   language and fix whatever doesn't match.
   - **How the code is written (`npc_routine.gd`; not yet checked in play):**
     - The 8 s cooldown starts when the notice ends, not when the bubble appears. A notice ends
       when the player leaves the 2-cell radius, or after the 6 s notice timeout.
     - A talk with E starts the cooldown when the dialogue closes. It also uses up the greeting.
     - The next greeting needs both conditions: the player has been outside the radius, and the
       cooldown has run out. A player who stays nearby never gets a second bubble.
     - So standing next to Emma gives up to 6 s of notice plus 8 s of cooldown, about 14 s from
       the bubble, before a greeting is even possible again.
     - The docs say "8 s cooldown", which reads as 8 s from the greeting. That's the likely
       mismatch.
   - **Check these cases:**
     - leaving and returning before the cooldown runs out
     - returning after it runs out
     - staying nearby
     - talking with E
   - **Then:** either change when the timer starts, or reword the docs and A-016. Ask the owner
     which feel is intended.
4. **The single placeholder line is fine for M1** (A-018).
5. **Camera shake (not an npc issue).** Outdoors in fullscreen, the screen shook while the player
   moved down near the south end of the neighborhood as Emma came out of the park gate. It's
   recorded for the separate camera-fix lane (`REMINDERS.md`).

## npc-m2: published API (design approved 2026-11-16)

_Published at design approval for the encounter and npc-m3 lanes. Full design:
`docs/features/npc-m2/design.md` (sections 3–8, 11). Names below are final once this lands; a change
after that is a contract change (lanes.md §6). Read it from another worktree with
`git show feat/npc-m2:docs/lanes/npc.md`. If the build has to change anything here, this section
is amended and the change listed._

### Owner decisions that shape it (checkpoint 1, 2026-11-16)

- **PD-5, option (a):** the greeting cooldown (8 s) starts at the **greeting bubble**. Ending the
  notice does not restart it. A conversation starts a **fresh** 8 s when it closes. One greeting
  per approach, none while the player stays nearby.
- **Boundaries:** a polite decline or a request for space never causes a concern or a relationship
  penalty by itself. One record may still hold genuine puppy distress **and** a space request.
- **Learned names** are memory tags. The real name comes from `GameState` at dialogue time, gated on
  the tag.
- **npc-m3 owns** the production dialogue wiring, Emma's first real memory-aware lines, and
  recording `met` from ordinary conversations.
- **Emma's pace:** `step_time_s` 0.30 provisional, `notice_radius` stays 2.

### Memory API (`scripts/npc/npc_memory.gd`, RefCounted)

`NpcMemory.new(state = GameState, events = Events)`. An absent `GameState.npcs[id]` means "never
met"; reads never create it.

| Call | Notes |
|---|---|
| `record_interaction(npc_id, interaction) -> bool` | **S7.** `interaction = {event_id: String, outcome: String, tone: "positive"/"calm"/"stressful", tags: Array[String] = [], concern: String = "", familiarity: Dictionary = {}}`. An omitted `concern` or `""` means **no concern**; any other value that is not a snake_case String is rejected. Unknown keys are rejected. All-or-nothing. A repeat `event_id` or invalid input returns false and writes nothing (`get_errors()` has the reason). |
| `record_met(npc_id) -> bool` | Sets met, tag `met_player`, relationship `acquaintance`. True once. |
| `acknowledge(npc_id, concern_id) -> bool` | The check-in (open concern) or recovery (resolved concern) line was delivered. |
| `raise_familiarity(npc_id, subject, level) -> bool` | `unfamiliar` < `met` < `comfortable`, raise-only. Subjects are free ids (`emma`, `cooper`). |
| `select_variant(npc_id) -> Dictionary` | Priority: `concern_open`, `concern_resolved`, `outcome` (+ `outcome`, `tone`), `met`, `first_meeting`. |
| Reads | `get_record`, `has_met`, `get_relationship`, `has_tag`, `knows_puppy_name`, `knows_player_name`, `get_last_outcome`, `get_concerns`, `get_familiarity(npc_id, subject)`, `get_errors`. |

Record shape (`GameState.npcs[id]`): `met`, `interactions`, `completed` (event ids), `relationship`
(`stranger` / `acquaintance`; `familiar` and `friendly` are reserved and never written or lowered),
`tags`, `last_outcome {id, tone}`, `concerns {id: {status: open/resolved, acknowledged}}`,
`familiarity {subject: level}`.

Rules: a `concern` needs tone `stressful`, and its id may not be a boundary tag
(`greeting_declined_politely`, `requested_more_space`). A calm or positive interaction resolves every
open concern (the recovery line is due once). `npc_event_recorded(npc_id, tag)` fires once per newly
added tag. Tags match `^[a-z][a-z0-9_]*$`.

Also published: `WorldPhase.set_phase(phase) -> bool` (`scripts/npc/world_phase.gd`; emits
`world_phase_changed` once per change), the NPC def key `step_time_s` (seconds per tile, default
0.15), and `NpcRoutine.start_cooldown()` (fresh cooldown, greeting disarmed; additive).

### For npc-m3

1. Map each `emma_cooper` outcome to a tone yourself. Only genuine distress is `stressful` plus a
   `concern` (suggested id `puppy_overwhelmed`). Declines and space requests are tags and can share
   a record with distress.
2. Pass the encounter id as `event_id` so a replay can't record twice.
3. Put `learned_puppy_name` / `learned_player_name` in `tags` when Emma really learned them, and
   gate lines that use `{puppy}` / `{player}` with the `tag` condition.
4. You own the production wiring: register the rules from `scripts/npc/npc_dialogue_rules.gd`, load
   the DB with them, assign `Main.get_dialogue_director().db` before the first conversation, and put
   `acknowledge` on the node that speaks the check-in or recovery line.
5. You own recording `met` from ordinary conversations, and any routine change driven by the world
   phase.

### For the encounter lane

1. Do not import or call `NpcMemory`, and never write `GameState.npcs` (S2). Deliver the outcome id
   and behavior tags with completion; npc-m3 maps them (S7). Any snake_case tag is stored, and
   there is no fixed vocabulary on this side.
2. S3 stays yours. npc-m2's only `npc_actor.gd` edit is one line in `configure()` (the speed).
   Emma's scripted steps run at her `step_time_s` (0.30 s per tile).
3. Optionally call `routine.start_cooldown()` in S3's resume, so Emma waits a fresh 8 s after the
   encounter before she greets again.

### Backlog kept for a later npc milestone (owner decision 6)

The four npc-m1 cleanup items above stay open: the facing-name map duplicated in `NpcRoutine` /
`NpcDirector` / `NpcDB`; the `NpcDB._is_int` range clamp; requiring the `waypoint:` prefix on
marker-contract routes; `NpcDirector.get_errors()` carrying route errors (QA round 3).

## npc-m2: what shipped (build complete 2026-11-17)

_Merged to `main` as PR #7 on 2026-12-03 (`57c8405`). Decisions D-044, D-045, D-046 are `active` in
`DECISIONS.md`; assumptions A-019, A-020, A-021 are recorded there. The published API above is
unchanged except where this section says so._

### Shipped

- **`scripts/npc/npc_memory.gd`** (`NpcMemory`): the record, reads, `record_met`,
  `record_interaction`, `acknowledge`, `raise_familiarity`, `select_variant`. Extra public helpers:
  static `default_record()`, `normalize_record(raw)`, `is_valid_id(v)`, `raise_familiarity_in(...)`,
  `apply_concern_rules(...)`, and constants (`VARIANTS`, `TONES`, `BOUNDARY_TAGS`, the learned-name
  tags).
- **`scripts/npc/world_phase.gd`** (`WorldPhase.set_phase`). A `StringName` phase is rejected, not
  converted: pass the `GameState.WORLD_PHASES` Strings.
- **`scripts/npc/npc_dialogue_rules.gd`**: `register(rules, memory)`, atomic. The `npc_event` effect
  applier returns `{npc_event: "acknowledge"|"met"|"interaction", npc, applied: bool}`.
- **`scripts/npc/npc_routine.gd`**: the cooldown change (D-046) and `start_cooldown()`.
- **`scripts/npc/npc_db.gd`**: the `step_time_s` key (`DEFAULT_STEP_TIME_S` 0.15, `MAX_STEP_TIME_S` 2.0).
- **`scripts/npc/npc_actor.gd`**: one change, in `configure()` (the mover's `step_time` from the
  def). **None of the encounter lane's S3 functions are touched.**
- **`data/npcs/emma.json`**: `step_time_s` 0.30, `notice_radius` stays 2.
- **Contract changes: none** in `scripts/core/`, `main.gd`, `project.godot` or the dialogue lane.

### Behavior notes

- `record_interaction`: `event_id` is any non-empty String (no snake_case rule). Unknown keys are
  rejected. An omitted or `""` concern means no concern.
- **Design wording changed once:** design §6's "tag-recording" dialogue effect is built as the
  `interaction` body of `npc_event` (the owner approved this at checkpoint 2). There is no
  `record_tag` call.
- **Cooldown (D-046), the numbers.** Emma's notice radius 2, notice cap 6 s, cooldown 8 s. The first
  bubble is at 0 s. Staying nearby: the cooldown ends at 8 s and she never greets again. Leave at 3
  and return at 6: nothing, and nothing when it ends at 8 either. Leave at 3 and return at 12: a
  bubble at 12. Talk from 1 to 4: a fresh 8 s from 4, ending at 12. Earliest repeat: about 8 s
  after the first bubble, by stepping away at once. These are pinned by
  `tests/npc/test_npc_cooldown.gd`.
- **Test method (OQ-D2 resolved):** `tests/npc/test_npc_memory_dialogue.gd` (fixture dialogue:
  first meeting, repeat meeting, outcomes, check-in, recovery, learned-name gate) and
  `tests/npc/test_npc_serialization.gd` (`to_dict` / `from_dict` plus a JSON trip).
- **A finding for the integrator (not an npc-m2 problem):** JSON turns every number into a float.
  `NpcMemory` re-ints its own known fields on read, but `GameState.flags` holds any Variant, so a
  future **numeric flag** would come back as a float after a JSON trip. Today's flags are bool or
  String, so nothing breaks. Keep this in mind when player-facing save returns (deferred, 07 §1).

### For other lanes

- **npc-m3:** everything in "For npc-m3" above, plus: recording `met` from ordinary conversations,
  the production dialogue wiring, Emma's real memory-aware lines, Cooper, and any routine change
  driven by the world phase are yours. npc-m3 does not write the world phase (day-flow does, through `WorldPhase`).
- **encounter:** S3 is untouched. `routine.start_cooldown()` is available to your resume (optional).
  Emma's scripted steps follow her 0.30 s pace.
- **day-flow:** `WorldPhase.set_phase` is the writer for `GameState.world_phase`.
- **puppy-m2:** read puppy familiarity with `NpcMemory.get_familiarity(npc_id, subject)`
  (`unfamiliar` / `met` / `comfortable`).

### Backlog (kept for a later npc milestone)

- The four npc-m1 cleanup items listed above (owner decision 6).
- ~~Recording `met` when an ordinary production conversation ends (npc-m3, owner decision 5).~~ Done in npc-m3 (D-112).
- Test hygiene: none outstanding.

## npc-m3: Cooper permanent, outcome to memory, production dialogue wiring (2026-12-08)

Plan alignment: mvp-plan @ 275bf29 · serves AC-8, AC-7, AC-11 · beats 3 · pending: PD-2 (item 4 only, not taken). Design:
`docs/features/npc-m3/design.md`; owner decisions D1-D6 are in its §9. Decision ids D-110..D-112, A-050..A-053; questions OQ-D27
(resolved) and OQ-G25.

### What shipped

- **S6, Cooper permanent (D-110).** `data/npcs/emma.json` has `companion` `{name, temperament, color}` (`NpcDB` validates it).
  `NpcDirector.spawn_for` calls `NpcCompanion.spawn` after Emma is placed: one NPC-mode `DogController` per world, a bound
  follower, on the first free neighbour cell that is not a door or spawn cell. `NpcActor.get_companion()` exposes him (null
  once freed). `CompanionKeeper` (child of Cooper) puts him back after a rolled-back swap. The encounter's `dog` section is kept
  and pinned equal to `companion`.
- **S7, outcome to memory (D-111).** `NpcEncounterMemory.sync` records ONE interaction per encounter from the stored outcome and
  tags, idempotent by `event_id` (the encounter id). Table: `POSITIVE_GREETING` positive, familiarity comfortable (Emma and
  Cooper); `CALM_OBSERVATION` and `SUCCESSFUL_INTERVENTION` calm, met; `DECLINED` calm, no familiarity change, never a concern;
  `OVERWHELMED` stressful with concern `puppy_overwhelmed`, met. Two boundary tags are added from the encounter's tags:
  `greeting_declined_politely` (from `declined_politely`) and `requested_more_space` (from `stepped_back`).
- **`resolves` (D-111), a documented extension of npc-m2's `record_interaction`.** Optional key `resolves: Array[String]`
  (snake_case concern ids). Each must be the interaction's own `concern` or already open, otherwise the whole call is rejected
  with nothing written. The named concerns are stored `{resolved, acknowledged: false}` in the same single store. Concerns that
  are not named are never touched. A recovered OVERWHELMED encounter is therefore one record (`interactions` +1, the actual
  outcome and tone kept) whose first repeat line is the recovery line. Calls without `resolves` behave as before.
- **Production wiring (D-112).** `NpcMemoryWiring` (child of `NpcDirector`, created in its `_ready`): registers the `npc`
  condition and `npc_event` effect, builds one `DialogueDB` from `data/dialogue/*.json` plus `data/npcs/dialogue/*.json` and
  assigns it to the dialogue director while its `db` is null (so the lazy default load never runs), records `met` on
  `Events.dialogue_ended("npc.<id>")` for NPCs the `NpcDB` knows, syncs the encounter on `encounter_completed` and on each scene
  entry, and sets `repeat_notice_bubble` ("Hi again!") one frame after a scene change once the encounter is completed. No
  `main.gd` edit. Safe with a standalone, injected or freed director, and it disconnects everything on teardown.
- **Emma's lines.** `data/npcs/dialogue/emma.json`, dialogue id `npc.emma`: first meeting, check-in, recovery, the five outcomes,
  a generic repeat line, and the follow-up menu ("Anything you wanted to ask?": How's Cooper doing? / Just saying hi., Esc the
  same) with five tag-chosen replies. Provisional wording for the design team. `data/npcs/emma.json` `lines` is only the fallback
  now ("Oh, hello there! Cooper and I are just out for a walk.").

### Behaviour notes

- A repeat talk records nothing and changes no stat. The only write is `acknowledge` on the check-in or recovery node, so each
  plays once.
- `met` is recorded for every `npc.<id>` conversation of a known NPC, including the placeholder-line path, and never for
  `house.*`, `puppy.*` or `emma_cooper.*`.
- The "Hi again!" bubble never replays the invitation. The 8 s cooldown, notice radius 2, 0.30 s pace and the contextual E cue are
  unchanged.
- No phase-based route changes: day-flow owns the world phase (LATER_WALK on completion).

### For other lanes

- **encounter:** see "npc-m3 changes to this lane" in `docs/lanes/encounter.md`.
- **day-flow:** Emma's memory now holds the encounter (`GameState.npcs["emma"]`, `completed` has `emma_cooper`); read it through
  `NpcMemory`. The world phase is still yours to write.
- **puppy:** `NpcMemory.get_familiarity("emma" | "cooper")` now changes after an encounter (see the table).
- **npc-m4 and later NPCs:** put dialogue in `data/npcs/dialogue/<id>.json` with id `npc.<id>` and the wiring records `met` and
  loads it with no further code. A real second NPC with its own outcome needs its own sync (only Emma's encounter has one).

### Open for the design team

- OQ-G25: should a calm repeat conversation resolve an acknowledged open concern? Built: no (a concern resolves only by a
  recovered encounter or a later calm or positive interaction recorded through `record_interaction`).
- The wording in `data/npcs/dialogue/emma.json` is approved by the owner (2026-12-08), with the check-in's second line changed to "I'm keeping him closer from now on. We'll give your pup some room." (no unanswered question). It stays marked `_provisional` in the file until the design team signs off.

## npc-m3 merged (PR #16, `e38cbf6`, 2026-12-08)

Merged by the overnight coordinator under the owner's merge authorization, after coordination review R2 approved it
(`/Users/ray/dev/puppy-companion-coordination/reply-coord-R2-premerge-pr16-0205.json`). The merged tree equals the tested candidate
(`cfec095`): 2311 tests passed in the four groups (each count equal to the discovered methods), boot smoke clean, fresh-clone export
check PASS. D-110 to D-112 are `active`; A-050 to A-053 stay recorded as provisional assumptions.

**Non-blocking follow-ups (test strength, not reopened):**
- `_assert_only_the_acknowledgment` compares other NPCs' keys, not their records (`tests/npc/test_npc_companion_integration.gd:214`).
- The cleanup check accepts `excited`, so it cannot tell Cooper's idle cue from a lingering reaction (`:267`).
- The leftover-emote check right after completion depends on timing (the closing line must be consumed first).
- Earlier QA notes in `docs/features/npc-m3/qa.md`: retry noise for an unrecordable encounter; debug F8 does not clear Emma's
  `completed`; `concern_open` acknowledges only `puppy_overwhelmed`.

## npc-m4: Mrs. Wilson's petting scene (2026-12-08)

Plan alignment: mvp-plan @ e38cbf6 · serves AC-10 · beats 2 · pending: none. Design: `docs/features/npc-m4/design.md`. Decision ids
D-160..D-162, A-100..A-104; questions OQ-D100, OQ-G60, OQ-G61. Scope and binding conditions: coordination request R3 and its reply.

### What shipped

- **`data/npcs/mrs_wilson.json`** (id `mrs_wilson`, dialogue id `npc.mrs_wilson`): street route porch plants (6 s, facing them) then the sidewalk
  by the park gate (4 s, look around), Emma's pace and notice numbers, her art by id (art T14). No map change (D-162).
- **`data/npcs/dialogue/mrs_wilson.json`**: the question with three choices (let her approach slowly, ask her to let the puppy sniff first,
  politely decline), Esc as "no answer yet", temperament narration lines, her replies, and one short remembered line afterwards.
  Provisional wording (`_provisional`).
- **`data/npcs/petting/mrs_wilson.json` + `scripts/npc/npc_petting.gd`** (D-160): the rule table and the dialogue effect `npc_petting`.
- **`NpcMemoryWiring`** (D-161, additive): registers the effect, makes the player's puppy `react(emote)` once on a new record, and gives
  an NPC whose petting event is completed her `repeat_notice_bubble` ("Hello again, you two!") at once and after each scene change.
- **Tests (`tests/npc/`)**: `test_mrs_wilson_def`, `test_npc_petting`, `test_npc_petting_wiring`, `test_mrs_wilson_dialogue`,
  `test_mrs_wilson_integration` (the real boot path with real keys). Visual check: `docs/features/npc-m4/visual-check.md`.
- **Listed edits outside the npc paths:** one assertion in `tests/core/test_main_boot.gd` (it counted Emma as the only NPC outside; it now
  expects Emma and Mrs. Wilson, the same kind of edit as npc-m3's `8912623`), two npc fixtures' counts in `tests/npc/`, and the sync docs.
  Nothing in `scripts/core/`, `main.gd`, `project.godot`, the puppy, encounter, dialogue or world lanes.

### Rules (all provisional, A-002; data in `data/npcs/petting/mrs_wilson.json`)

- Comfortable when **Stress < 50 and Confidence >= 40** ("approach slowly") or **>= 30** ("sniff first"). **Temperament is not an input**
  (spec 08 §2): it only picks the puppy's emote (curious `curious`, cautious `happy`, playful `excited`, anything else `happy`; uneasy is
  always `uneasy`; a decline shows none).
- The scene completes **once per new game**: stable event id **`mrs_wilson_petting`** in her record's `completed`. It does not reset on a new
  visit, a scene change or a new actor. A replay, Esc-then-retry or an interruption records and rewards nothing twice.
- A comfortable petting gives **+1 Bond and +1 Confidence once**. Nothing else gives a stat. The loader refuses more or another stat.
- Never a concern. Declining, an avoided touch and Esc are respected outcomes (spec 03 §5, §9).
- Esc at the question records nothing (she is `met`); the next talk asks again. After any recorded answer she does not ask again.

### Published for day-flow: her memory record (read through `NpcMemory` only)

`GameState.npcs["mrs_wilson"]` is absent until she has been met (absent = never met). Read with `NpcMemory.get_record("mrs_wilson")`,
`has_met`, `get_last_outcome`, `has_tag`, `get_familiarity("mrs_wilson", "mrs_wilson")`. Do not write it.

**Completed event:** `completed` contains `mrs_wilson_petting` exactly when the scene was answered (one record, `interactions` 1). `met` and
`has_met` are true once any conversation with her ended, answered or not. Meeting her without answering (Esc) leaves `completed` empty.

| `last_outcome.id` | tone | What the player did | How the puppy responded | Tags | Puppy familiarity with her |
|---|---|---|---|---|---|
| `petted_slowly` | positive | let her approach slowly | enjoyed it (comfortable) | `puppy_enjoyed_petting`, `asked_to_go_slowly` | `comfortable` |
| `petted_after_sniff` | positive | asked her to let the puppy sniff first | enjoyed it | `puppy_enjoyed_petting`, `let_puppy_sniff_first` | `comfortable` |
| `puppy_avoided_petting` | calm | chose slow or sniff first | held back, no contact (a respected boundary) | `puppy_avoided_petting` plus `asked_to_go_slowly` or `let_puppy_sniff_first` | `met` |
| `declined_politely` | calm | politely declined | none | `petting_declined_politely` | unchanged (unfamiliar) |

Always present with an answer: relationship `acquaintance`, tag `met_player` (from the wiring's `met`). No `concern`s, ever. No
`learned_puppy_name` / `learned_player_name` tag: she does not ask for names (OQ-G61). Stats: only the comfortable rows moved Bond and
Confidence by +1, once, so a reflection should not quote a number (spec 02 §12). A suggested reading: the two `positive` rows are "the puppy
enjoyed being petted", `puppy_avoided_petting` is "it preferred not to be touched and you respected that" (a good outcome), `declined_politely`
is "you politely said no" (a good outcome); "try next time" can offer the unchosen option.

### Backlog / open

- OQ-D100: a porch waypoint for the "sit on the porch" step (world lane, later). OQ-G60: the comfort numbers and the short-lived temperament
  emote (the puppy lane's recognition heart replaces it after a moment). OQ-G61: asking for and remembering the puppy's name.
- The four npc-m1 cleanup items (npc-m2 backlog) stay open.

## npc-m5: routes and the conversation gate (published at plan time, amended after plan review R9a, built 2026-12-08; for home-actions / L4)

Plan alignment: mvp-plan @ 88919da · serves AC-8, AC-10, AC-11 · polish pass lane 2 (spec 11). Design: `docs/features/npc-m5/design.md` (§3.2 is
the full algorithm). Decision ids D-190..D-193 (`planned` until the PR merges), A-125..A-129; questions OQ-D125, OQ-G62. **Status: built on `feat/npc-m5`, PR pending.** The names below are
the shipped ones; a change after merge is a contract change (lanes.md §6). No new core API.

**What it is.** `NpcConversationGate` (`scripts/npc/npc_conversation_gate.gd`, RefCounted, no autoload, no RNG), one per `NpcDirector`; reach
it with `Main.get_npc_director().get_conversation_gate()` (null before `_ready`). It decides one thing: **may this NPC's ambient greeting
bubble begin right now?** The answer is a synchronous **claim** made at the instant the greeting would be emitted; there are no cached
permits, so a conversation that starts after the gate was last ticked is still honored.

**Read-only queries (use these from other lanes):** `is_conversation_active() -> bool` (live), `get_phase() -> int` (`OPEN`, `BLOCKED`,
`GRACE`, `SPACING`; live), `get_holds() -> PackedStringArray`.

**What counts as a conversation** (all live, from existing core queries):
1. `is_dialogue_open()` **and** `is_choice_open()` on the UI facade the director holds (its `ui`, else the `UI` autoload).
2. An input-lock reason in `{"dialogue", "choice", "encounter"}` (`GameState.get_input_lock_reasons()`). `scene_transition`, `returning` and
   pause are NOT conversations.
3. A live NPC with `Interactable.is_busy()` or `NpcActor.is_controlled()` (the whole Emma encounter).
4. An external hold: `hold(owner: String)` / `release(owner: String)`, a SET of owners (D-018 style: a double hold is one, one release frees it,
   releasing an unheld owner warns and changes nothing). **L4 use:** `hold("home_actions")` for the duration of an outdoor choreography that is
   not a dialogue (a social approach, an outdoor leash sequence) so no NPC greeting starts mid-sequence, and `release` in the same place that
   pops the input lock. A hold takes effect immediately (it also hushes visible NPC greeting bubbles). `reset()` (the director calls it on
   every scene change) clears all holds, so a cancelled, interrupted or scene-changed sequence cannot leave the gate stuck.

**Behavior L4 can rely on:** while active, no NPC greeting bubble begins (checked at the emission instant, whatever order actors tick in), a
held greeting is NOT consumed (no cooldown, still armed), and an NPC bubble already showing on a non-speaker is removed (only that bubble: the
actor removes the instance it created, so a newer unrelated bubble on the same actor is never deleted). After a conversation: a 1.5 s grace
window (provisional, A-125), then at most ONE greeting, by the nearest eligible NPC, judged on a snapshot taken at that instant; every other NPC
that is near the player at that moment forfeits it for that approach (no cooldown consumed) and greets again only after the player leaves its
radius and returns, so there is no stale backlog; for 3 s after any greeting (provisional) no other NPC starts one. NPCs keep walking
throughout (no freeze). Never gated: the speaker's own dialogue and bubbles, the E cue, puppy/Cooper reaction bubbles (they do not go through
the NPC routine), the encounter's lines.

**Additive changes to existing npc contracts:** `NpcRoutine.tick` accepts the optional ctx key `greeting_authorizer` (a `Callable() -> int` of
`NpcRoutine.Greet.GRANT/HOLD/FORFEIT`, called once at the instant NOTICING would begin; no key = today's behavior); new `wants_greeting`,
`is_player_near`, `end_notice`. `NpcActor.gate` (null = old behavior), `greeting_snapshot()`, `hush()`. `NpcDirector.get_conversation_gate()`.
With none of these used, every behavior is exactly as in npc-m4.

### npc-m5: listed cross-lane changes (the only edits outside the npc lane's own paths; each one is named in the approved plan or was authorized)

- `data/maps/neighborhood.json` (world lane's file): four additive waypoint markers, four legend entries (`Y`, `N`, `L`, `e`) and four row characters,
  each on its old tile; nothing else in the map changed: `front_yard` (10,7) grass, `north_sidewalk` (22,9) sidewalk, `flower_beds` (27,8) grass,
  `sidewalk_east` (25,12) sidewalk. `docs/lanes/world.md` (waypoint table, 8 -> 12 names) and `tests/world/test_waypoints.gd` (the name list and the
  count wording 8 -> 12, plus one test that pins the four new cells and tiles) follow.
- Two count literals in world-lane tests, authorized by the coordinator (R9a: assertions change only for the named intentional route/count contracts):
  - `tests/world/test_walk_map.gd:147`, `assert_eq(waypoints.size(), 8, "the 8 waypoints are still there")` -> `assert_eq(waypoints.size(), 12, "the 12 waypoints are still there")`.
    Why: npc-m5 adds four waypoint markers (D-190). The checks around it (props off and not beside any door, spawn or waypoint) loop over all waypoints and are unchanged.
  - `tests/world/test_walk_route.gd:160`, `assert_eq(cells.size(), 5, "Emma's route has five stops")` -> `assert_eq(cells.size(), 8, "Emma's route has eight stops")`.
    Why: Emma's route now has eight stops (D-190). The per-leg same-length check around it loops over all her legs and is unchanged.
- npc-lane tests that pinned the old routes: `tests/npc/test_npc_db.gd` (Emma's route: 5 -> 8 stops, markers and cells), `tests/npc/test_mrs_wilson_def.gd` and
  `tests/npc/test_mrs_wilson_integration.gd` (her route: 2 -> 4 stops and the stop cells).
- `tests/encounter/test_post_encounter_notice.gd::_run` (encounter lane's test): also ticks the director's gate by the same dt as Emma's compressed manual clock
  (test harness only; without it the gate's real-time grace window outlasts the compressed run).

### npc-m5: route tuning found by the T5 meeting scenarios (measured, thresholds not lowered)

- First route (each of porch_plants 6 s, front_yard 6 s, north_sidewalk 3 s, flower_beds 4 s, once per lap, ~31 s): the scripted house-to-park walk (modelled
  down the front path, east on the north sidewalk, across the west crosswalk, 12 steps, 0.15 s each) found her within reach (<= 5 steps to a cell beside her) in
  3 of 4 outbound timings but only 1 of 4 return timings (the plan requires >= 3 of 4 each), because ~46 % of every lap was the east walk beyond x = 16.
- Fix (data only, no new marker, the four markers unchanged): her route now potters porch_plants <-> front_yard four times (3 s dwells, the same four cells) before the east
  walk (north_sidewalk 2 s, flower_beds 3 s). Result: outbound 3 of 4, return 4 of 4, revisit 10 of 10 windows; she moves 48 % of the time (> 35 %), longest stay 3.4 s.
  The route has 10 entries on 4 distinct cells. Labelled: this is her unperturbed timeline from a simulation; real play adds notices and talks. OQ-G62: the owner's feel check
  (is the porch/front-yard pottering too repetitive?). Her stop order is data, one line to change.

### npc-m5: what shipped

- **Gate.** `NpcConversationGate` (T2), the routine's authorizer (`Greet` GRANT/HOLD/FORFEIT, `wants_greeting`, `is_player_near`, `end_notice`, `revoke_greeting`; T1), the actor
  wiring (`claim`, live `confirm` right before `UI.bubble`, `revoke` when a re-entrant callback opened a conversation, `greeting_snapshot`, identity-owned `hush`) and the director wiring
  (ticks the gate, refreshes it on `Events.dialogue_started` and conversation locks, resets it on scene change, on `returned_to_title` and when freed; T3). Tests: 13 routine, 33 gate unit,
  12 actor wiring, 19 real-Main integration, 1 real return-to-title plus second New Game (`tests/day/test_gate_session_reset.gd`).
- **Semantics found while testing.** A player who walks up to an armed NPC *during* a conversation is not marked spent: once the conversation and the 1.5 s grace window are over, the
  nearest armed NPC greets once (and the others near the player forfeit that approach); a player who left in the meantime gets nothing late. During the 3 s after a greeting every other
  near NPC is marked spent. An approach that began while the NPC was moving or ineligible at a grant never produces a late bubble. The pause menu is not a conversation (A-129).
- **QA round 1 fixes (re-entrancy inside the greeting tick).** Both reviewers found that a conversation (dialogue, `hold`) started by a `facing_changed` listener *between* the claim and the bubble
  left the NPC's cooldown consumed (`hush` ended the notice, so `revoke_greeting` no longer applied) and, if it started and ended there, showed the bubble inside the grace window
  (`confirm` ignored it). Fixed: `NpcActor._greeting_pending` makes `hush` undo the grant (routine and gate) instead of ending a notice that never showed, and `NpcConversationGate.confirm` also
  refuses while a grace window runs. Three real-Main tests and one gate unit test pin it. Known and accepted: on a revoked greeting the NPC has already turned toward the player.
- **Routes (D-190).** Four additive markers (`front_yard`, `north_sidewalk`, `flower_beds`, `sidewalk_east`) and two new routes, split north (Mrs. Wilson, rows <= 9) and south (Emma, rows >= 12);
  no road crossing; closest stops 6 cells apart. Emma: bench, loop 2, 3, 4, 1 clockwise, entrance, `sidewalk_park`, `sidewalk_east`, back (8 stops). Mrs. Wilson: porch and front yard four
  times (3 s dwells), then north sidewalk (2 s) and flower beds (3 s), back (10 entries on 4 cells; tuned from the T5 meeting scenarios, see above). Measured (simulation, 600 s): Emma
  moves 71 % of the time, Mrs. Wilson 48 %, longest stay 4.4 s and 3.4 s, no teleport, polite blocked/retry/replan with a second actor on her stop. Live log (433 s, real game): the same
  halves, closest 4 cells. Meeting scenarios: outbound 3 of 4, return 4 of 4, every 60 s window revisited (probes, never lowered).
- **Encounter coexistence (D-193).** `EncounterController._find_stage` adds the cells of every other live NPC actor of the world (not Emma, not Cooper) to `avoid`. Stage.find has a stage for all
  8 Emma stops over 79 plausible approaches (no stop had to move), the three new stops stage through the real controller, a real bystander stepping onto the path mid-walk is never
  pushed (retry, the existing one re-plan, or the existing no-room menu), and the gate stays BLOCKED for the whole encounter.
- **Evidence.** `docs/features/npc-m5/evidence/` (scripted capture and log, labelled as such; no human playthrough).
- **For other lanes.** `NpcDirector.get_conversation_gate()`; L4 uses `hold("home_actions")` / `release("home_actions")` around outdoor choreography. Nothing else changed in a shared contract.
- **Open.** OQ-G62: the owner's feel check (is the porch/front-yard pottering too repetitive; are 1.5 s grace and 3 s spacing right: A-125). OQ-D125: may NPCs cross the road?
- **Not done.** No static-analysis pass (the Semgrep MCP server failed to connect in this session).

### npc-m5: the listed cross-lane edits, addition for T6

- `scripts/encounter/encounter_controller.gd` (encounter lane): `_find_stage` plus the private `_other_npc_cells` and one header sentence. `docs/workflow/export-check.sh` (`GROUPS_LIST` group 3)
  and the CLAUDE.md Commands row: `tests/encounter/test_staging_other_npc.gd` added to group 3, the two lists kept equal.
