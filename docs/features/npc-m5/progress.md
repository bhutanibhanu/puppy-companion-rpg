# Progress: npc-m5

_Plan written 2026-12-08 from design.md · 8 tasks · milestone mode after the coordination reviewer's plan answer: build runs
uninterrupted to the PR, which is opened and not merged (the coordinator merges). Model/effort: claude-sonnet-5-5, high._

Run before each commit (CLAUDE.md Commands): the bounded suite groups, every Godot run through the heavy lease
(`bash /Users/ray/dev/puppy-companion-coordination/heavy-lease.sh npc-m5:<what> -- perl -e 'alarm 120; exec @ARGV' <Godot> ...`), and the
boot smoke when scenes, boot or data that boot reads change. Focused `tests/npc/<file>` runs while implementing; the full name-verified
groups before each commit that touches shared behavior (T3, T4, T6) and at /ship. Guard-check (`guard-check.sh`) before each task.
One commit per task, one progress line per task. Merge `origin/main` at each phase boundary and re-run the checks.

## Task list
- [ ] T1 — `NpcConversationGate`: the pure conversation gate and its unit tests
- [ ] T2 — Routine: greeting verdicts (`greeting`, `quiet`), `wants_greeting`, `end_notice`; pure FSM tests
- [ ] T3 — Actor and director wiring (the gate in the real tick), integration tests with two NPCs and real keys
- [ ] T4 — Four additive markers, the two new routes, and every test the route change touches
- [ ] T5 — Route-separation data tests and the long two-NPC simulation
- [ ] T6 — Encounter coexistence: staging avoids other NPC cells; another actor moving into a staging path
- [ ] T7 — Evidence: scripted movie-mode captures and a position log with both routines active
- [ ] T8 — Docs and sync (lane notes, world table, lanes.md, technical-design, DECISIONS, OPEN_QUESTIONS, DEV_STATUS), full checks

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Tasks

### T1 — `NpcConversationGate`
- **Goal:** the single place that answers "may an ambient greeting start now?" (design §3.2), pure and injectable.
- **Depends on:** none
- **Files:** new `scripts/npc/npc_conversation_gate.gd` (+ `.uid`), new `tests/npc/test_npc_conversation_gate.gd`
- **Acceptance (all by unit test, no autoload touched; `ui_reader`, `locks_reader` and the NPC list are injected Callables/objects):**
  - `is_conversation_active()` is true for each of: dialogue open, `choice` / `dialogue` / `encounter` lock reasons, a busy NPC, a
    controlled NPC, an external `hold(owner)`; false for `scene_transition`, `returning` and no source. `hold`/`release` is a set
    (a double hold is one, one release frees it, releasing an unheld owner warns and changes nothing).
  - Phases: `BLOCKED` while active, then `GRACE` for `grace_s`, then `OPEN`; a conversation starting during `GRACE` restarts it;
    `SPACING` for `spacing_s` after `greeted(id)`; `reset()` returns to `OPEN` and clears holds.
  - Verdicts: `BLOCKED` and `GRACE` give every NPC `HOLD` (BLOCKED also `quiet`); `OPEN` gives `ALLOW` to the nearest eligible NPC only
    (a tie goes to the lower id; ineligible NPCs are ignored) and `HOLD` to the rest; after `greeted(id)` every other eligible NPC
    gets `FORFEIT` for the `SPACING` phase; an unknown id gets `ALLOW` only when the gate is OPEN and it is the only candidate
    (never an exception). Same inputs give the same outputs (deterministic).
  - Bad construction values (negative or non-finite times) fall back to the defaults with a warning, never a crash.

### T2 — Routine greeting verdicts
- **Goal:** the FSM honors the gate without changing its behavior when no gate is used (design §3.2 "Routine").
- **Depends on:** T1 (the verdict constants live in the routine; the gate imports them)
- **Files:** `scripts/npc/npc_routine.gd` (header documented), new `tests/npc/test_npc_routine_gate.gd`
- **Acceptance:** with no `greeting`/`quiet` keys every existing `tests/npc/test_npc_routine.gd`, `test_npc_cooldown.gd` and
  `test_npc_actor.gd` test passes unchanged. `HOLD` while eligible: no NOTICING, no bubble, `is_on_cooldown()` stays false and
  `is_greeting_armed()` stays true; the next tick with `ALLOW` greets (bubble once). `FORFEIT`: disarmed, no cooldown, no bubble; the
  NPC re-arms only after the player leaves the radius (and then greets on return) - the D-046 table is unchanged. `quiet` while
  NOTICING ends the notice into RETURNING (the cooldown from the bubble keeps running, no restart); `quiet` in INTERACTING changes
  nothing (the speaker's own talk is not gated). `wants_greeting(cell, player)` is true exactly when armed, off cooldown, near, and
  in a routine state. Routine waypoints/steps/dwell/blocked-retry behavior is identical for every verdict (it keeps moving).

### T3 — Actor and director wiring, real-path integration
- **Goal:** the gate runs in the real game and is published (design §3.2 "Actor", "Director").
- **Depends on:** T1, T2
- **Files:** `scripts/npc/npc_actor.gd` (header), `scripts/npc/npc_director.gd` (header), new `tests/npc/test_npc_gate_wiring.gd`,
  new `tests/npc/test_npc_gate_integration.gd`
- **Acceptance:** `NpcActor.gate` null = today's behavior (all existing npc tests pass unchanged). With the real director on the real map
  (EncounterFixture, fresh router and UI, keys through `Input.parse_input_event`): (a) the player talks to NPC A while NPC B stands
  within 2 cells and is armed: no bubble on B during the talk, B's cooldown stays 0 and it is still armed; after the talk and the grace
  window B greets at most once (and A, whose own talk used its approach, does not); (b) two NPCs both near, no talk: exactly one
  bubble (the nearest), the other forfeits and does not greet later while the player stays; leaving and re-entering gives a fresh
  greeting; (c) a notice bubble already showing on B is removed when A's talk begins; (d) Esc mid-talk, a second talk, repeated
  approaches, the D-046 cooldown cases, and a house round trip all behave as before with both NPCs spawned (re-entry spawns a fresh
  gate state); (e) no verdict is more than one frame stale; (f) the director frees nothing, disconnects on exit, and the gate
  is reachable from `get_conversation_gate()` for L4. The four npc-adjacent groups pass.

### T4 — Markers and routes
- **Goal:** the distinct routes of design §3.1.
- **Depends on:** none (data), but lands after T3 so the gate is in before the routes change what the player sees.
- **Files:** `data/maps/neighborhood.json` (four legend entries only), `data/npcs/emma.json`, `data/npcs/mrs_wilson.json`,
  `tests/world/test_waypoints.gd` (8 -> 12 names, the table check), `docs/lanes/world.md` (table), `tests/npc/test_mrs_wilson_def.gd`,
  `tests/npc/test_mrs_wilson_integration.gd` (constants and the "reachable while she stands at either waypoint" cases),
  any other test the run names (the D-162 "no map change" assertions)
- **Acceptance:** the four markers (`sidewalk_east` (25,12), `north_sidewalk` (22,9), `flower_beds` (27,8), `east_yard` (40,8)) are one
  cell each on their old tile, walkable, off doors/spawns and not adjacent to them, outside `area:encounter`, not chokepoints, reachable
  from `spawn:from_house`; the map's solidity, doors, spawns and discovery cells are byte-for-byte unchanged apart from the legend/row
  chars of those four cells (a test compares the tile ids of every other cell with `main`); both defs load with no error; both routes
  resolve on the real map; every existing world and npc test passes (tests changed only where they pinned the old route or the count 8).
  If a test outside `tests/npc/`, `tests/world/test_waypoints.gd` breaks, stop and ask.

### T5 — Separation tests and the long simulation
- **Goal:** prove the routes are distinct and keep moving, on the real map and real actors (design §4.1).
- **Depends on:** T4
- **Files:** new `tests/npc/test_npc_route_separation.gd`, new `tests/npc/test_npc_route_sim.gd`
- **Acceptance (data):** no stop cell shared; every Emma-to-Wilson stop distance >= 6; every consecutive pair (with the wrap) reachable
  on the static grid with doors/spawns avoided; no stop on a door/spawn/discovery cell or on a cell that is the only access to a
  discovery cell; no stop in `area:encounter`; Emma's stops are all south of row 12, Wilson's all north of row 10 (the split).
  **(sim)** both NPCs run >= 5 simulated minutes (real NpcActors/GridMovers, deterministic dt, the player parked far away): each reaches
  every one of its stops, the longest time on one cell is within the longest dwell plus the block-retry bound, each moves for more than
  35 % of the time, the pair never ends a tick within 2 cells of each other, and a log of (t, cell) per NPC is written to the test's
  scratch output for the evidence file. The sim also runs once with the player walking Mrs. Wilson's route to prove the polite
  blocked/retry/replan (a blocked step turns, never pushes or teleports; no NPC cell changes except by a started step).

### T6 — Encounter coexistence
- **Goal:** Mrs. Wilson (or any other actor) does not block staging, and is never pushed away (design §3.3).
- **Depends on:** T3
- **Files:** `scripts/encounter/encounter_controller.gd` (`_find_stage` only, header sentence), new
  `tests/encounter/test_staging_other_npc.gd` (added to its group; `export-check.sh --check-groups-only` passes)
- **Acceptance:** with a second NPC placed on the first cell of the unmodified stage path, staging walks a different path and succeeds;
  with one that steps into the path after the plan is made (a scripted mover), the walk retries politely and either completes by the
  existing re-plan or aborts through the existing no-room menu - and the other actor's cell is never changed by the controller
  (no push, no teleport); the other NPC's greeting is held for the whole encounter (gate `BLOCKED` while Emma is controlled) and
  its routine keeps ticking after release; after completion it greets at most once. Every existing `tests/encounter/` test passes
  unmodified.

### T7 — Evidence
- **Goal:** the capture/log evidence of R8 condition 4 (design §4.6).
- **Depends on:** T3, T4, T6
- **Files:** a lane-owned probe under `docs/features/npc-m5/evidence/` (copied from `docs/workflow/capture_probe.gd`), `evidence.md`
  there, frames kept outside the repo (scratch, paths recorded)
- **Acceptance:** read `docs/workflow/seeing-the-game.md` first; capture without `--headless`, a new folder per attempt, first 20 frames
  ignored, `frame_check.gd` run and its result quoted; real frames inspected. Scripted (labelled as such) keys through the production
  UI and routine on, with BOTH routines active and the other NPC nearby: (1) approaching and talking to Mrs. Wilson with Emma's route
  running; (2) the same toward Emma; (3) the encounter with Mrs. Wilson roaming; (4) both NPCs' positions logged over several minutes
  (distinct coverage, both moving). Evidence states what was seen and what was not (no claim of a human playthrough). Two failed
  tries means stop and report.

### T8 — Docs, sync, final checks
- **Goal:** the lane is documented and every check passes (CLAUDE.md "Sync docs", "Before /ship").
- **Depends on:** T1-T7
- **Files:** `docs/lanes/npc.md` (the published gate interface is already there; add what shipped), `docs/lanes/world.md`,
  `docs/workflow/lanes.md` row, `docs/technical-design.md` row, `docs/DECISIONS.md` (D-190..D-193 `planned`, A-125..A-129),
  `docs/OPEN_QUESTIONS.md` (OQ-D125, OQ-G62), `docs/DEV_STATUS.md`, `docs/GAME_DESIGN.md` untouched (no new gameplay confirmed),
  `docs/features/npc-m5/state.json`
- **Acceptance:** `--check-groups-only` passes; every bounded group `N passed, 0 failed` with N equal to the discovered `func test_`
  count; boot smoke 0 `ERROR` lines; the listed edits outside the npc lane are exactly those in design §5; both QA reviewers per
  CLAUDE.md after this.
