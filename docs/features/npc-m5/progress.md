# Progress: npc-m5

_Plan written 2026-12-08 from design.md, **amended after plan review R9a (REVISE)** · 8 tasks · milestone mode after the coordination
reviewer's answer to this amended plan: build runs uninterrupted to the PR, which is opened and not merged (the coordinator merges).
Model/effort: claude-sonnet-5-5, high._

Run before each commit (CLAUDE.md Commands): the bounded suite groups, every Godot run through the heavy lease
(`bash /Users/ray/dev/puppy-companion-coordination/heavy-lease.sh npc-m5:<what> -- perl -e 'alarm 120; exec @ARGV' <Godot> ...`), and the
boot smoke when scenes, boot or data that boot reads change. Focused `tests/npc/<file>` runs while implementing; the full groups with
**exact method-name verification** (each group's PASS count equals the discovered `func test_` count, as `export-check.sh` compares)
before each commit that touches shared behavior (T3, T4, T6) and at /ship. Guard-check (`guard-check.sh`) before each task. One commit per
task, one progress line per task. Merge `origin/main` at each phase boundary and re-run the checks.

## Task list
- [x] T1 (this commit) — Routine: the `greeting_authorizer`, `Greet` verdicts, `wants_greeting`, `is_player_near`, `end_notice` (pure FSM, no gate yet)
- [x] T2 (this commit) — `NpcConversationGate`: live checks, synchronous `claim`, `spent` approaches, hush support (imports the routine's constants)
- [x] T3 (this commit) — Actor and director wiring, and the real-wiring regressions of R9a condition 2
- [x] T4 (this commit) — Four additive markers, the two new routes, and the named test edits
- [x] T5 (this commit) — Route-separation data tests, the long two-NPC simulation and the encounterability scenarios
- [x] T6 (this commit) — Encounter coexistence: staging avoids other NPC cells; staging availability at every Emma stop; a real actor moving into a stage path
- [x] T7 (this commit) — Evidence: scripted movie-mode captures and a position log with both routines active
- [x] T8 — Docs and sync (lane notes, world table, lanes.md, technical-design, DECISIONS, OPEN_QUESTIONS, DEV_STATUS, group list), full checks
- [x] F1 (QA round 1 fix) — a conversation started inside the greeting tick (a `facing_changed` listener) undoes the grant instead of consuming the cooldown; `confirm` refuses during grace; design §3.1 "As built" note for Mrs. Wilson's route

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

Dependency order is acyclic: T1 (routine, no deps) -> T2 (gate imports the routine's `Greet` constants) -> T3 (wires both) ->
T4 -> T5; T6 needs T3 and T4 (Emma's new stops); T7 needs T3-T6; T8 last.

## Tasks

### T1 — Routine authorizer
- **Goal:** the FSM asks permission at the exact point where it would greet, and consumes nothing unless it is granted (design §3.2 "Routine").
- **Depends on:** none
- **Files:** `scripts/npc/npc_routine.gd` (header documented), new `tests/npc/test_npc_routine_gate.gd`
- **Acceptance:** with no `greeting_authorizer` key (or an invalid/foreign-returning one) every existing `tests/npc/test_npc_routine.gd`,
  `test_npc_cooldown.gd` and `test_npc_actor.gd` test passes unchanged. The authorizer is called at most once per tick and only at the
  instant NOTICING would begin (never while moving, interacting, on cooldown, unarmed or far). `GRANT`: NOTICING, cooldown from the bubble,
  face + one bubble (today's behavior). `HOLD`: no state change, no bubble, `is_on_cooldown()` false, `is_greeting_armed()` true, asks
  again next tick; a later `GRANT` greets once. `FORFEIT`: disarmed, no cooldown, no bubble; re-arms only after the player leaves the
  radius and the cooldown is 0, then greets on return (the D-046 table unchanged). `end_notice()` in NOTICING -> RETURNING (cooldown keeps
  running, no restart); in INTERACTING or a routine state it changes nothing. `wants_greeting(cell, player)` is true exactly when armed,
  off cooldown, near, in IDLE/MOVING/AMBIENT. Waypoints, steps, dwell and the blocked-retry/re-plan behavior are identical for every
  verdict (it keeps moving).

### T2 — `NpcConversationGate`
- **Goal:** the live, synchronous arbiter of design §3.2 (`claim`, `refresh`, `tick`, `hold`/`release`/`reset`), pure and injectable.
- **Depends on:** T1 (it returns `NpcRoutine.Greet` values; the routine does not import the gate)
- **Files:** new `scripts/npc/npc_conversation_gate.gd` (+ `.uid`), new `tests/npc/test_npc_conversation_gate.gd`, a small fake NPC/UI helper
  under `tests/npc/` (not a test file)
- **Acceptance (unit tests, injected `ui`, NPC provider and lock reader, no autoload state):**
  - Active sources, each alone: `is_dialogue_open`, **`is_choice_open`**, lock reasons `dialogue` / `choice` / `encounter`, a busy NPC, a
    controlled NPC, an external hold; `scene_transition` / `returning` / no source are not active. `hold`/`release` is a set (double hold =
    one, one release frees it, an unheld release warns and changes nothing).
  - `claim` is live: a source that turns on between two claims changes the very next claim; a claim never returns a value computed earlier
    (a test flips a source between `tick` and `claim`). `HOLD` while active or in GRACE (a conversation that restarts during GRACE restarts it);
    `HOLD` consumes nothing in the gate either (no spacing, no `spent`).
  - Single greeter: with two NPCs near and eligible, claims in either order return exactly one `GRANT` (the nearest by the snapshot at the
    claim instant, ties by id); the other gets `HOLD` before the grant and `FORFEIT` after it, and stays `spent` while it remains near.
  - Approach tracking: an NPC that was near but mid-step / ineligible at the grant is `spent` and gets `FORFEIT` when it later claims; one
    that becomes near during SPACING is `spent` and gets `FORFEIT` even when it first claims just after SPACING; `spent` clears when the NPC
    is observed not near, and then a fresh claim can `GRANT`.
  - Timers: GRACE after a conversation, SPACING after a grant, only `tick` advances them, `reset()` clears holds, timers and `spent`.
  - Bad constructor values (negative or non-finite times) fall back to the defaults with a warning; deterministic (same inputs, same outputs).

### T3 — Actor and director wiring, real-wiring regressions
- **Goal:** the gate runs in the real game and is published (design §3.2 "Actor", "Hush", "Director").
- **Depends on:** T1, T2
- **Files:** `scripts/npc/npc_actor.gd` (header), `scripts/npc/npc_director.gd` (header), new `tests/npc/spy_ui.gd` (a UI subclass that records
  each `bubble` call with its frame, a helper), new `tests/npc/test_npc_gate_wiring.gd`, new `tests/npc/test_npc_gate_integration.gd`
- **Acceptance:** `NpcActor.gate` null = today's behavior (all existing npc tests unchanged). In the REAL wiring (EncounterFixture: real Main,
  real NpcDirector and gate, real map, fresh UI injected into the director and Interactables; where needed keys through
  `Input.parse_input_event`), observing the spy UI's bubble log by rendered frame, not only verdict state:
  1. *Allow, then a conversation starts before the actor ticks:* the gate's `tick` runs, then a dialogue opens, a choice menu opens (separately),
     the `encounter` lock is pushed, and an external `hold` starts (each separately) before the actor's own tick: no bubble, no cooldown,
     still armed; the greeting happens only after the source ends and the grace window.
  2. *Two previously eligible actors tick in both orders* (A then B, B then A): at most one bubble in the frame and in the next 3 s, the nearest;
     the other is `spent` and gets none while the player stays.
  3. *One actor was moving/ineligible during the first grant, then stops within the same approach:* no delayed competing bubble; after the player
     leaves its radius and returns it greets once.
  4. *A non-speaker's visible greeting bubble when another talk starts:* removed in the same frame as `dialogue_started` (zero frames where a
     non-speaker's bubble and an open dialogue coexist); the speaker's own bubble untouched; a newer unrelated bubble the actor was given
     afterwards (a different instance) is not removed; an already timed-out bubble causes no error.
  5. *Not gated:* the speaker's own dialogue, the E cue, a puppy/Cooper reaction bubble, the encounter's lines.
  6. Repeated approaches, Esc mid-talk, a second talk, the D-046 cooldown cases, a house round trip (re-entry spawns fresh actors, the
     director resets the gate: no stale grace, hold or `spent`), the dialogue director's ui put back, no input lock left, the gate reachable
     from `get_conversation_gate()`, the director disconnects its three signals on exit and frees nothing.
  The bounded groups pass (name-verified).
- **As built (T3):** no `spy_ui.gd` helper: the actor-level file uses a SpyUI subclass (as test_npc_actor.gd does) and the real-Main file polls
  `ui.get_bubble` through ticks and frames. Added `tests/day/test_gate_session_reset.gd` (real return to the title and a second New Game through
  the real screens, group 5) for R9a2 condition 4. One existing test needed a harness edit: `tests/encounter/test_post_encounter_notice.gd::_run`
  compresses Emma's clock 4x with manual ticks, so it now ticks the director's gate by the same amount (without it the gate's real-time 1.5 s
  grace outlasts the compressed 3 s window; no product behavior changed). Esc mid-talk is not a separate case: the pause menu is neither a dialogue,
  a choice nor a conversation lock, and the gate has no pause rule. Semantics found while testing: an approach made during a conversation is NOT
  marked spent (spent only marks NPCs that were near during the post-grant spacing); after the conversation and the grace window a player who
  stays near an armed NPC is greeted once (no backlog: one greeter), a player who left gets nothing late.

### T4 — Markers and routes
- **Goal:** the distinct, west-weighted routes of design §3.1.
- **Depends on:** T3 (the gate lands before the routes change what the player sees)
- **Files (explicit, nothing else pre-authorized):** `data/maps/neighborhood.json` (four legend entries and those four cells' row chars only),
  `data/npcs/emma.json`, `data/npcs/mrs_wilson.json`, `tests/world/test_waypoints.gd` (8 -> 12 names, table rows for the new markers),
  `docs/lanes/world.md` (waypoint table and the count sentence), `tests/npc/test_mrs_wilson_def.gd` and `tests/npc/test_mrs_wilson_integration.gd`
  (only the assertions that pin her old two-stop route: markers, the cell list, the second-stop checks), and an Emma-route assertion in
  `tests/npc/` only if one pins her five old stops
- **Acceptance:** the markers `front_yard` (10,7), `north_sidewalk` (22,9), `flower_beds` (27,8), `sidewalk_east` (25,12) are one cell each on their old
  tile, walkable, off doors/spawns and not adjacent to them, outside `area:encounter`, not chokepoints, reachable from `spawn:from_house`
  (the existing `test_waypoints` guarantees now run on them); every other cell's tile id, solidity, door, spawn and discovery marker is
  unchanged (a test compares the whole map against the tile data on `main`, which is committed in the test as an exact diff of the four cells);
  both defs load with no error; both routes resolve on the real map; the cat (11,8), (10,8), (12,8), (11,9), (9,9) and the signs stay accessible; every
  existing world and npc test passes except the named assertions, which keep their substantive checks (reachability, the talk, reward and re-entry).
  Any other failing test: stop and ask.
- **As built (T4):** besides the listed edits, two count literals in world-lane tests were authorized by the coordinator (test_walk_map.gd:147 8 -> 12,
  test_walk_route.gd:160 5 -> 8; recorded in docs/lanes/npc.md), `tests/npc/test_npc_db.gd` Emma's route pins were updated (the plan's "Emma-route assertion in
  tests/npc"), and new `tests/npc/test_npc_m5_map_diff.gd` + `tests/fixtures/npc/neighborhood_before_npc_m5.json` (the map as on main) prove the map differs only by the four markers.

### T5 — Separation tests, long simulation, encounterability scenarios
- **Goal:** prove distinct coverage, continuous movement, and that she is naturally met (design §4.1).
- **Depends on:** T4
- **Files:** new `tests/npc/test_npc_route_separation.gd`, `tests/npc/test_npc_route_sim.gd`, `tests/npc/test_npc_route_meeting.gd`
- **Acceptance (data):** no stop shared; Emma-to-Wilson stop distance >= 6; every consecutive pair (with the wrap) reachable on the static grid
  with doors/spawns avoided; no stop on a door/spawn/`object:*` cell or one of their 4-neighbors, the cat's access cells or (9,9); none in
  `area:encounter`; Emma's stops all y >= 12, Wilson's all y <= 9; her `porch_plants` -> `front_yard` and `front_yard` -> `north_sidewalk` legs
  contain no cell on a discovery cell or its access cells for longer than one step.
  **(sim)** both run >= 5 simulated minutes (real NpcActors/GridMovers, fixed dt, player parked far away): each reaches every stop, the longest
  time on one cell is within the longest dwell plus the block-retry bound, each moves more than 35 % of the time, the pair never ends a tick
  within 2 cells of each other, and a (t, cell) log per NPC is written to a scratch file for the evidence. It also runs once with a second actor
  on her route to prove polite blocked/retry/replan (a blocked step only turns; no NPC cell changes except by a started step; nothing teleports).
  **(meeting scenarios, bounded)** a scripted player (real step times) on the default house-to-park walk at crossing times 3, 20, 45, 75 s and
  the return walk at 120, 240, 360, 480 s: the test records where/when she is on screen (30x17 cells around the player), in notice range, or
  within 5 cells of the player's path, writes the table to scratch for `evidence.md`, and requires >= 3 of 4 outbound and >= 3 of 4 return
  timings with a within-5-cells moment, and a finite revisit opportunity (within 5 cells of the crosswalk corridor) in every 60 s window of the
  first ten minutes. If this fails, stop orders, dwells or coordinates are tuned (and any replacement/additional marker identified in
  `docs/lanes/npc.md` and the PR) until it passes; no guarantee is claimed for every player timing.
- **As built (T5):** added helper `tests/npc/route_sim.gd` (one shared clock, fixed dt 0.05 s, GridMover step tweens advanced with `Tween.custom_step`
  by the same dt: no frames, 600 simulated seconds in about a second; labelled SIMULATION). Results: Emma moves 71 % of the time, Mrs. Wilson 48 %,
  longest stays 4.4 s and 3.4 s, closest the pair ever ended a tick 3 cells, no teleport, two polite-blocker runs pass. Meeting scenarios found the first
  Wilson route too far east (outbound 3/4 but return 1/4); the route was tuned in data (porch/front yard four times, then the east walk; no marker change)
  to outbound 3/4, return 4/4, revisit 10/10 (thresholds not lowered; recorded in docs/lanes/npc.md; OQ-G62). One live key-driven approach and talk runs with
  her real routine active. Wilson's route now has 10 entries on 4 distinct cells; the T4 tests that pinned 4 entries were updated accordingly.

### T6 — Encounter coexistence and staging availability
- **Goal:** other actors do not block staging; Emma's new stops all have staging room; nobody is pushed (design §3.3).
- **Depends on:** T3, T4
- **Files:** `scripts/encounter/encounter_controller.gd` (`_find_stage` only, one header sentence), new `tests/encounter/test_staging_other_npc.gd`;
  **listed integrator change:** that file added to group 3 in `GROUPS_LIST` (`docs/workflow/export-check.sh`) and in the CLAUDE.md Commands row,
  kept equal; `export-check.sh --check-groups-only` passes
- **Acceptance:** `_find_stage` adds the cells of every other live NPC actor of the current world (valid, in the tree, on this grid; not Emma, not
  Cooper) to `avoid`; nothing else about staging changes and every existing `tests/encounter/` test passes unmodified.
  1. *Avoidance:* a second real NPC on the first cell of the unmodified stage path: staging walks a different path and succeeds.
  2. *Moving in after the plan:* a real actor (a real NpcActor with its own mover, scripted to step onto the planned path after the walk
     started): the walk retries politely and either completes by the existing re-plan or aborts through the existing no-room menu; the
     controller never changes the bystander's cell (no push, no teleport); the bystander's greeting is held for the whole encounter
     (gate BLOCKED while Emma is controlled), its routine keeps ticking after release, and afterwards it greets at most once.
  3. *Availability at every Emma stop:* `Stage.find` with the tuning from `data/encounters/emma_cooper/tuning.json`, for each of Emma's stops (bench,
     loops 1-4, entrance, `sidewalk_park`, `sidewalk_east`) and each plausible player approach (the player 2-3 cells away on a walkable side, the puppy
     one cell behind, Cooper at his default cell beside her), returns a stage; the three new stops (loop 2, loop 3, `sidewalk_east`) are also
     run through the REAL controller (fixture `emma_cell` option) to the "staged" session phase. A stop with no room for a plausible approach is
     moved in the data (T4 files) before the lane ships, and the finding is recorded in `docs/lanes/npc.md`.
  The encounter groups pass (name-verified).
- **As built (T6):** `_find_stage` adds the cells of other live NPC actors through a new private `_other_npc_cells` (Actors children with `get_npc_id`, not Emma/Cooper, on the grid). The new
  test file is in group 3 (`export-check.sh` GROUPS_LIST and the CLAUDE.md row, equal, `--check-groups-only` passes). Availability: 79 plausible approaches over Emma's 8 stops all have a stage
  (no stop needed moving); the three new stops stage through the real controller; a real bystander stepping onto the path mid-walk is never pushed and the gate stays BLOCKED throughout.

### T7 — Evidence
- **Goal:** the capture/log evidence of R8 condition 4 (design §4.6).
- **Depends on:** T3-T6
- **Files:** a lane-owned probe under `docs/features/npc-m5/evidence/` (copied from `docs/workflow/capture_probe.gd`), `evidence.md` there,
  frames kept outside the repo (scratch, paths recorded)
- **Acceptance:** read `docs/workflow/seeing-the-game.md` first; capture without `--headless` through the lease, a new folder per attempt, first 20
  frames ignored, `frame_check.gd` run and its result quoted, real frames inspected. Scripted (labelled as such) keys through the production UI
  with BOTH routines active and the other NPC nearby: (1) approaching and talking to Mrs. Wilson with Emma's route running; (2) the same toward
  Emma; (3) the encounter with Mrs. Wilson roaming; (4) both NPCs' positions logged over several minutes plus the meeting-scenario table of T5.
  Evidence states what was seen and what was not (no human-playthrough claim). Two failed tries: stop and report.

### T8 — Docs, sync, final checks
- **Goal:** the lane is documented and every check passes (CLAUDE.md "Sync docs", "Before /ship").
- **Depends on:** T1-T7
- **Files:** `docs/lanes/npc.md` (the published gate interface plus what shipped), `docs/lanes/world.md`, `docs/workflow/lanes.md` row,
  `docs/technical-design.md` row, `docs/DECISIONS.md` (D-190..D-193 `planned`, A-125..A-129), `docs/OPEN_QUESTIONS.md` (OQ-D125, OQ-G62),
  `docs/DEV_STATUS.md`, `docs/features/npc-m5/state.json`; `docs/GAME_DESIGN.md` untouched (no new gameplay confirmed)
- **Acceptance:** `export-check.sh --check-groups-only` passes; every bounded group `N passed, 0 failed` with N equal to the discovered `func test_`
  count and each group inside the 120 s alarm (if one is not, the groups and the documented command are rebalanced together and listed);
  boot smoke 0 `ERROR` lines; the edits outside the npc lane are exactly those in design §5; then both QA reviewers per CLAUDE.md.

## R9a2 binding conditions (plan approved 2026-12-08 at bf0ea73; `reply-coord-R9a2-plan-npc-m5-1440.json`)

1. **Claim.** Dialogue OR choice open blocks; locks, any busy/controlled NPC and external holds are read live; no cached ALLOW; nearest uses all
   current valid candidates; a grant immediately spends other nearby approaches (moving/ineligible included). No gate = today's standalone behavior,
   but a gate-backed request from an unknown, freed, off-grid or ineligible actor NEVER silently grants. The "no await = nothing runs between claim and
   emission" statement is too broad (signals run callbacks synchronously): the no-greeting-during-dialogue invariant must hold if the face/notice
   callbacks cause a re-entrant conversation or hold before `UI.bubble` (same actor/gate implementation, focused checks, no new core API, no scheduler).
   The actor-order, between-tick, delayed-eligibility and bubble-identity regressions stay.
2. **Routes.** The four markers, the west-weighted route and the no-crossing split are approved. The >= 3/4 outbound/return scenarios, the 5-cell short
   approach and the 60 s revisit are PROVISIONAL probes: measure and report the actual results, never lower to pass, never park/teleport her. A short
   approach must be a walkable path to an adjacent, faced interaction cell (not Manhattan through an obstacle). At least one actual key-driven
   approach/talk with routines active. Viewport claims use the real camera bounds, or the fixed-cell estimate is labelled as such. Report material
   route redesign and changed coordinates in the PR.
3. **Staging.** Keep path avoidance and the Emma-stop sweep, real-controller coverage of the new stops and a moving bystander, with valid same-world/grid
   actors and physically valid player/puppy/Cooper placements. A genuinely blocked approach keeps the polite no-room result; no weakening of movement,
   collision or outcomes. Map changes limited to the declared markers; list tuned coordinates and named contract-test changes.
4. **Lifecycle and tests.** Identity-owned hush and the L4 hold/release contract stay. Verify repeated conversations, scene re-entry, director teardown
   and return-to-title/second New Game leave no stale holds, `spent` entries or grace state (existing lifecycle observations or owner cleanup, no new
   core API). Long simulations advance mover/tween and routine clocks consistently, stay under the 120 s cap, and are labelled simulations (not five
   minutes of natural play). Shared lease, exact method-identity verification, the new encounter file in the synchronized group list, suite before every
   commit. Normal captures keep both moving routines and production UI plus the declared fixture coverage.
