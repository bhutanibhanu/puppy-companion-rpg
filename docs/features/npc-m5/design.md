# npc-m5: distinct NPC routes and conversation priority (polish pass lane 2)

Plan alignment: mvp-plan @ 88919da · serves AC-8, AC-10, AC-11 (presentable, believable neighbors; no regression of AC-7/AC-8/AC-10) · beats 2 (neighbors on the walk) and 3 (Emma and Cooper) · pending: none (PD items untouched). Owner authority: spec 11 (`docs/specs/11-owner-polish-pass-2026-12-08.md`, lane 2), coordination approval R8 (`reply-coord-R8-polish-lanes-1200.json`, conditions 1, 2, 4, 8) and the plan review R9a (`reply-coord-R9a-plan-npc-m5-1235.json`, REVISE: this is the amended plan; section 8 maps each condition to where it is addressed).

Sources read: CLAUDE.md; spec 11; specs 06-10; mvp-plan §11; `docs/workflow/lanes.md` (ownership, §4 contracts, §6 protocol, §11 interface); `docs/GAME_DESIGN.md` incl. §17; `docs/lanes/npc.md`, `docs/lanes/world.md` (waypoint contract); the polish code map (read-only, re-checked below); owner evidence under `/Users/ray/dev/puppy-companion-evidence/` (read-only; used for capture framing).

## 1. Problem (verified against the code on main 9ffe1c5)

Owner playtest (spec 11): "Emma and Mrs. Wilson gathered near me and competed for attention." Facts, each re-checked in the code:

| Fact | Where |
|---|---|
| Both routes end at the one cell `waypoint:sidewalk_park` (12,12). Emma: bench, loop corner 1, corner 4, entrance, sidewalk_park. Mrs. Wilson: porch plants (14,7) then sidewalk_park, crossing the west crosswalk. | `data/npcs/emma.json:13-19`, `mrs_wilson.json:13-16` |
| Emma never uses loop corners 2 and 3; Mrs. Wilson has two stops; nobody covers the east half of the street. | same |
| A greeting is suppressed only while THAT NPC is talked to or encounter-controlled (`interacting` in the ctx). Nothing reads `UI.is_dialogue_open`, `UI.is_choice_open`, an input lock, or another NPC's talk. | `npc_actor.gd:387-403`, `npc_routine.gd` tick (3) |
| Each `NpcActor` ticks on its own `_process`; the `NpcDirector` has no ordered, central actor tick. | `npc_actor.gd:240`, `npc_director.gd` |
| Mrs. Wilson is never controlled during the Emma encounter, so she can greet in the middle of it. | `encounter_controller.gd:454` takes only Emma |
| `Stage.find` ignores every NPC cell except the four actors it is given: a Mrs. Wilson on the path is a blocked step, one retry round, one re-plan (blocked cell avoided), then ABORT to the "no room" menu. | `stage.gd:59-101`, `encounter_controller.gd:701-720` |
| No queue: `UI.bubble` replaces an actor's bubble, so there is no literal "burst". The reported behavior is competing greetings, plus a suppressed greeting that stays armed and fires later without a new approach. | `ui.gd:438-460` |

## 2. Goal and non-goals

**Goal.** Emma and Mrs. Wilson each walk a believable, distinct, moving route with distinct stopping places and coverage, and Mrs. Wilson is still naturally met on the normal house-to-park walk. Ambient greeting bubbles never compete with, or interrupt, another conversation or the encounter, and a suppressed greeting never becomes a stale backlog.

**Non-goals (reserved or other lanes).** No new NPC, dialogue, art, stats, rewards, memory fields or save fields. No change to the encounter's rules, outcomes, Cooper, discoveries, camera, input or `scripts/core/`; no new core API. No stationary or frozen NPC, no teleport or push of any actor (Mrs. Wilson included).

## 3. Design

### 3.1 Distinct routes (data + four additive markers)

Geometry (`data/maps/neighborhood.json`, 48x28): houses rows 2-5, front yards rows 6-8, **north sidewalk row 9**, road rows 10-11 (crosswalks x10-11 and x30-31), **south sidewalk row 12**, the park (x1-22, rows 13-26, gate x10-11) south-west, the encounter meadow (x28-45, rows 15-24) south-east. The player starts at (5,6) (door (5,5)) and the normal walk to the park is down the path to the sidewalk (5,9), east along row 9 to the **west crosswalk (x10-11)**, down to the south sidewalk, and through the gate (10,13); the return walk is the reverse. Discovery cells: hedgehog (3,8), cat (11,8) (access from (10,8), (12,8), (11,9)); signs at (7,7) and (9,8) (the park sign is read from (9,9)).

The split is by side of the road: **Mrs. Wilson owns the north side (rows <= 9), Emma the south side (rows >= 12, so row 12 counts as Emma's).** Neither route crosses the road (OQ-D125).

| NPC | Stops, in route order (the last leads back to the first) | Coverage |
|---|---|---|
| Mrs. Wilson (north) | `porch_plants` (14,7) stand 6 s facing the plants (she spawns here, as today) -> **`front_yard` (10,7)** look around 6 s -> **`north_sidewalk` (22,9)** look around 3 s -> **`flower_beds` (27,8)** stand 4 s facing up -> back west | front yards and north sidewalk from beside the player's own crosswalk to x 27 |
| Emma (south) | `park_bench` (14,16) sit 4 s -> `path_loop_2` (19,16) -> `path_loop_3` (19,23) -> `path_loop_4` (4,23) -> `path_loop_1` (4,16) -> `park_entrance` (10,14) look around 1.5 s -> `sidewalk_park` (12,12) stand 3 s -> **`sidewalk_east` (25,12)** look around 3 s -> back through the gate to the bench | the whole park loop (corners 2 and 3 are new for her), the gate, the south sidewalk from the gate east |

**As built (T5 tuning, D-190).** The table above is the plan. The shipped `data/npcs/mrs_wilson.json` keeps the same four cells but the route is ten entries: `porch_plants` (stand 3 s facing up) and `front_yard` (look around 3 s) four times, then `north_sidewalk` (look around 2 s), then `flower_beds` (stand 3 s facing up). The meeting scenarios in section 4.1 needed her to be at the west end more often and for shorter stays, so the order and dwells were tuned in data (the thresholds were not lowered). Same markers, no new ones. The owner feel check (OQ-G62) covers whether the repeated pottering reads naturally.

**Natural encounterability (R9a condition 3).** Mrs. Wilson must not be only reachable by hunting the far east. Her route is therefore weighted to the west: the porch (14,7) is 5 cells from the crosswalk's north end and she spawns there, and `front_yard` (10,7) is two cells straight up from the crosswalk's west column (10,9): a player who crosses at x10 is inside notice range (2) while she is there, and one who crosses at x11 sees her three cells away (a two-step approach). Both are inside the camera view of the whole outbound and return walk. She still moves through four distinct places (as built about 48 s or more per lap: 29 s of dwells plus at least 18.6 s of walking, most of it spent at or between the two west stops), so she is neither parked nor teleported. `front_yard` is the **replacement for a far-east stop**: the planned fourth east stop (`east_yard`) is dropped. The cell (10,7) is not on or next to a door, spawn, `object:*` cell, the cat's access cells or (9,9); the tree at (11,7) and the cat at (11,8) make her leg to the porch go over row 6 (checked by the route tests). T5 proves this with bounded scenarios, not with a guarantee for every player timing (section 4.1).

**Separation.** The four new markers (`front_yard` (10,7), `north_sidewalk` (22,9), `flower_beds` (27,8), `sidewalk_east` (25,12)) are on existing walkable tiles, one cell each, kept on their original tile id (no tile, solidity, door, spawn, discovery or `area:encounter` change). They are the only edit to `data/maps/neighborhood.json` (a world-lane file, listed in §5 and lanes.md §6). No stop is shared; the minimum Manhattan distance between any Emma stop and any Wilson stop is 6, so a player cannot stand within notice range of both stops at once. The routes meet only through the player's own walking.

Pace and routine numbers stay as they are (`step_time_s` 0.30, notice radius 2, cooldown 8 s): the owner confirmed the notice distance, and the cooldown is PD-5 option (a).

### 3.2 The conversation gate (published interface, used by L4)

New `scripts/npc/npc_conversation_gate.gd` (`NpcConversationGate`, RefCounted, deterministic, no RNG), owned by the `NpcDirector` (`NpcDirector.get_conversation_gate()`). It decides one thing: **may this NPC's ambient greeting bubble begin right now?** The decision is a synchronous **claim at the point where the greeting would be emitted**; there are no cached permits, so nothing can expire, go stale or survive another NPC's greeting.

**Routine (`npc_routine.gd`, additive).** `tick` accepts the optional ctx key `greeting_authorizer`, a `Callable() -> int` returning an `NpcRoutine.Greet` value (`GRANT`, `HOLD`, `FORFEIT`; the constants live in the routine, so the gate imports the routine and the routine never imports the gate). At the one place where the routine would enter NOTICING (armed, off cooldown, player near, not moving, a routine state) it calls the authorizer **once, at that instant**:
- `GRANT`: enters NOTICING, starts the cooldown, faces the player and emits the bubble (as today). Cooldown and NOTICING begin only here.
- `HOLD`: nothing is consumed (no cooldown, still armed, state unchanged); it asks again on its next tick.
- `FORFEIT`: this approach's greeting is discarded (disarmed, no cooldown, no bubble); the existing re-arm rule applies (the cooldown is 0, so it re-arms once the player has left its radius).
No key (or a callable that is not valid or returns anything else): every tick behaves exactly as in npc-m4 (`GRANT`). New queries/actions: `wants_greeting(cell, player)` (armed, off cooldown, near, a routine state) and `is_player_near(cell, player)`; `end_notice()` ends a notice into RETURNING (the cooldown from the bubble keeps running; INTERACTING is never touched).

**Actor (`npc_actor.gd`, additive).** A `gate` property (null = the old behavior). `tick` builds the authorizer `func() -> int: return gate.claim(npc_id)` and passes it in the ctx. The actor emits a returned bubble in the same synchronous loop that follows `routine.tick` (face, then bubble; no await), so no code runs between the claim and the emission. New: `greeting_snapshot()` -> `{id, near, dist, candidate}` read live from the mover and the watched player (`candidate` = placed, not controlled, Interactable not busy, mover not mid-step and `routine.wants_greeting(...)`; this mirrors the routine's own condition, pinned by a consistency test), and `hush()`.

**What the gate checks, live, at every claim** (nothing is read from a cache; every source is the real current state):
1. `ui.is_dialogue_open()` **and** `ui.is_choice_open()` on the facade the director hands it (`NpcDirector.ui`, else the `UI` autoload).
2. A held input-lock reason in `{"dialogue", "choice", "encounter"}` (`GameState.get_input_lock_reasons()`). `scene_transition`, `returning` and pause are not conversations.
3. Any live NPC with `Interactable.is_busy()` or `NpcActor.is_controlled()` (the whole Emma encounter, from `take_control` to `release_control`).
4. An external hold: `hold(owner)` / `release(owner)`, a set of owner strings (D-018 style: a double hold is one, one release frees it, releasing an unheld owner warns and changes nothing).

**`claim(npc_id) -> int`, exact algorithm** (all inside one call, one synchronous step):
1. `refresh()`: evaluate 1-4 now; if a conversation is active, `grace_left = grace_s` (a conversation that restarts during GRACE restarts it); take a **coherent snapshot of every live NPC at this instant** (`greeting_snapshot()` for each, read from the movers now, not from whichever actor ticked first); drop `spent` entries of NPCs that are not near; while `spacing_left > 0`, mark every near NPC except the last greeter as `spent`.
2. Active, or `grace_left > 0`: return `HOLD`. (A held greeting consumes nothing.)
3. The requester is `spent` (its approach was discarded), or `spacing_left > 0`: return `FORFEIT` and mark it `spent`.
4. The winner is the nearest candidate in the snapshot (the requester is always counted as a candidate; ties by NPC id). Requester != winner: return `HOLD` (the winner takes it on its own tick this frame or the next; nothing is stored).
5. Requester == winner: `spacing_left = spacing_s`, remember it as the greeter, mark **every other NPC that is near the player in any state** (moving, ineligible, noticing or on cooldown; not only the current candidates) as `spent` so it cannot greet later from this same approach, and return `GRANT`.

`tick(dt)` is called once per frame by the director: it runs `refresh()` and the timers (`grace_left` runs down only while no conversation is active; `spacing_left` always runs down). It is never the source of a grant. `spent` is cleared as soon as an NPC is observed not near (director frame or any claim), which is exactly when the routine can re-arm, so a fresh approach (leave the radius, come back) always gets a greeting; `reset()` clears holds, timers and `spent` (called on every scene change).

**Hush (an already-visible bubble).** When a conversation begins (the gate's `refresh()` sees the edge; the director also calls `refresh()` synchronously on `Events.dialogue_started`, `Events.input_lock_changed(true)` and on `hold()`), every NPC that is **not** busy or controlled calls `hush()`: it ends its notice (`end_notice()`) and removes its own greeting bubble. **Ownership/identity:** the actor records the Control `UI.get_bubble(self)` returned right after it emitted a greeting; `hush()` removes it only if `UI.get_bubble(self)` is still that same instance. A newer bubble on the same actor (replaced via `UI.bubble`) is a different instance and is never touched; a bubble that already timed out is gone and nothing is removed. The speaker's own bubble, dialogue, the E cue, puppy/Cooper reaction bubbles (they never go through the NPC routine) and the encounter's lines are never gated.

**Phases** (`get_phase()`, derived live): `BLOCKED` (active), `GRACE`, `SPACING`, `OPEN`. Defaults: `grace_s` 1.5, `spacing_s` 3.0, **provisional implementation assumptions awaiting observation** (A-125), not owner-tested; bad constructor values (negative, non-finite) fall back with a warning.

**Result.** No bubble starts during a conversation (checked at the emission instant, in either actor order); after one ends there is a 1.5 s grace, then at most one greeting (the nearest), and no other NPC near the player at that moment greets from the same approach; a new approach always works.

**Director (additive).** Creates the gate (with `ui`, a provider of its live NPCs and `GameState`'s lock reader), ticks it, hands it to each spawned actor, calls `gate.reset()` on every scene change, connects and disconnects the three signals above, frees nothing.

### 3.3 Encounter coexistence (`scripts/encounter/`, listed edit)

Mrs. Wilson keeps roaming during the encounter (no freeze), never greets (the gate sees `Emma.is_controlled()`), and is never pushed, swapped or teleported. `EncounterController._find_stage` adds the cells of every **other live NPC actor in the current world** (valid, in the tree, placed on this world's grid; not Emma, not Cooper) to Stage.find's `avoid`. A walker who steps onto the path after the plan is made is handled by the existing polite retry, one re-plan avoiding the blocked cell, and the existing ABORT to the no-room menu; no new behavior there, no forced movement of the bystander. **Staging availability at Emma's stops** is part of the lane (T6): Emma now stops at places the old route never used (loop corners 2 and 3, `sidewalk_east`), and a stop where staging has no room would send the player to the "no room" menu, so each Emma stop is swept with `Stage.find`, the three new ones also through the real controller, and a stop that fails is moved (data) before the lane ships.

## 4. Acceptance (each item is checked by a named test or evidence item in `progress.md`)

1. **Routes.** No shared stop cell; Emma-to-Wilson stop distance >= 6; every consecutive pair (with the wrap) reachable; every stop is off doors, spawns, `object:*` cells and their 4-neighbors, the cat's access cells and (9,9), and outside `area:encounter`; Emma's stops all have y >= 12 and Wilson's all y <= 9. A long sim (>= 5 simulated minutes, real NpcActors and GridMovers) shows each NPC visits every stop, never stands on one cell longer than its longest dwell plus a bounded block-retry, moves more than 35 % of the time, and the two are never within 2 cells of each other. **Encounterability scenarios (R9a 3):** the default house-to-park walk (door (5,5) -> (5,9) -> east on row 9 -> the west crosswalk -> gate (10,13)) and the return walk (gate -> north -> row 9 -> (5,9) -> the door), each started at representative preparation and discovery delays (outbound crossing at t = 3, 20, 45, 75 s after scene entry; return at t = 120, 240, 360, 480 s into the routine); for each the report lists where and when she is on screen (camera 30x17 cells), inside notice range, or within a 5-cell approach of the player's path, and the test requires that at least 3 of the 4 outbound timings and 3 of the 4 return timings give her within the 5-cell approach at some moment and that every 60 s window of the first ten minutes contains a finite revisit opportunity (she is within 5 cells of the crosswalk corridor at least once). Stop order, dwells and coordinates are tuned from this report; no guarantee for every conceivable player timing.
2. **Gate.** No NPC greeting bubble begins while a conversation is active (dialogue open, **choice open**, a conversation or encounter lock, another NPC busy or controlled, an external hold), **checked at the emission instant**; a held greeting leaves the cooldown and arming untouched; after the grace window at most one NPC greets (the nearest); no other NPC near the player at that moment greets later from the same approach.
3. **Not gated.** The speaker's own dialogue and bubbles, E interaction cues, puppy/Cooper feedback, the encounter's lines.
4. **Encounter.** Staging avoids another actor on the planned path; another real actor stepping into the path after planning is retried/re-planned politely and never pushed or teleported; every Emma stop (including the three new ones) has staging available for plausible approaches (T6); existing encounter tests pass unmodified.
5. **Re-entry and repeats.** Repeated approaches, talks, the D-046 cooldown cases, Esc, and house <-> neighborhood re-entry work with both NPCs near (real boot path, real keys).
6. **Evidence.** Movie-mode captures and a position log with both routines active, approaches and conversations with the other NPC nearby, frames checked with `frame_check.gd`; a normal MENU-game outing is NOT claimed (final acceptance is the coordinator's); scripted runs are labelled scripted.

## 5. Contract changes and listed edits outside the npc lane (lanes.md §6)

None in `scripts/core/` and no new core API. Additive and listed (nothing else is pre-authorized):
- **world lane files:** `data/maps/neighborhood.json` (four marker legend entries and the four cells' row chars, nothing else), `docs/lanes/world.md` (waypoint table and the "exactly 8 names" sentence, now 12), `tests/world/test_waypoints.gd` (the name list 8 -> 12 and the placement rows for the new markers; the guarantees it already asserts are kept and now also run on the new cells).
- **Existing tests that may change, only for these named intentional contracts:** `tests/npc/test_mrs_wilson_def.gd` (her route markers and cells: lines pinning `[porch_plants, sidewalk_park]`), `tests/npc/test_mrs_wilson_integration.gd` (the `SIDEWALK` constant and the "second stop is the sidewalk" assertions near lines 422-427 now point at her new stops), and the Emma route assertions in `tests/npc/` if one pins her five stops (found by running the npc group before the data lands). Substantive behavior checks (talks, rewards, reachability, re-entry) are kept. Any other failing test = stop and ask.
- **encounter lane:** `scripts/encounter/encounter_controller.gd` (`_find_stage` only, plus one header sentence); new `tests/encounter/test_staging_other_npc.gd`.
- **integrator-listed (bounded-group configuration):** the new encounter test goes into group 3 of `GROUPS_LIST` in `docs/workflow/export-check.sh` and the same group-3 text in the CLAUDE.md Commands row (they must stay equal); `export-check.sh --check-groups-only` passes. New tests under `tests/npc/` need no list change (the directory is in group 1); if a measured group exceeds the 120 s alarm budget the groups and the documented command are rebalanced together and listed.
- Sync docs: D-190..D-193, A-125..A-129, OQ-D125, OQ-G62 (no other ids), `docs/technical-design.md` and `docs/workflow/lanes.md` rows, `docs/DEV_STATUS.md`.

## 6. Decisions to record and open points (ids reserved to this lane)

- D-190 routes (north/south split, four markers, west-weighted Mrs. Wilson); D-191 the gate (synchronous claim, no cached permits); D-192 approach semantics (HOLD consumes nothing; FORFEIT only for discarded competing approaches; one greeting after the grace window); D-193 staging avoids other NPC cells and Emma's stops are checked for staging room.
- A-125 grace 1.5 s and spacing 3 s are **provisional implementation assumptions awaiting observation** (not owner-playtested); A-126 the lane does not change step time, notice radius or cooldown; A-127 no road crossing; A-128 a held greeting never consumes the cooldown; A-129 the gate counts any dialogue or choice (not only NPC talks).
- OQ-D125: should Mrs. Wilson occasionally cross to the south side (the request allowed "at most an occasional crossing to a stop that is not Emma's")? Built: no crossing. OQ-G62: owner feel check of the grace/spacing numbers and the new coverage.

## 7. Risks

- A new marker could break a world test (chokepoint, adjacency, spawn reachability): the markers and tests land in T4 together, and the route tests (T5) run first on the data.
- The gate reads the real `UI` facade and the lock reasons: all sources are injectable, tests never use the autoloads' state except `GameState` locks (restored after each test).
- Hush needs the bubble identity (`UI.get_bubble`); a UI double without `get_bubble` makes hush a no-op, never an error.
- A staging stop with no room is a data fix (move the stop), not an encounter change.
- The capture evidence needs the heavy lease and a non-headless window; if frames stay empty after two tries the lane reports it.

## 8. R9a conditions: where each is addressed

| R9a item | Addressed in |
|---|---|
| 1 stale verdict, synchronous claim, begin NOTICING/cooldown only on success, re-evaluate next frame, approach tracking (moving/eligible-later), HOLD vs FORFEIT, coherent snapshot | §3.2 (routine authorizer, `claim()` steps 1-5, `spent`, snapshot), D-191/D-192 |
| 2 regressions in real wiring (ALLOW then conversation/choice/hold; both orders; moving-then-stops; non-speaker bubble), rendered-frame boundary, `is_dialogue_open` AND `is_choice_open`, bubble identity, published L4 interface | §3.2 checks and Hush, §4.2-4.3, progress T3 (named tests), `docs/lanes/npc.md` |
| 3 route accessibility, west segment, scenarios, revisit test, markers, solidity/doors/discovery access | §3.1 (`front_yard` (10,7), west-weighted route), §4.1 scenarios, progress T4-T5 |
| 4 T6 staging at the new Emma stops, a real actor moving into the path, bounded-group config as a listed integrator change | §3.3, §4.4, §5, progress T6 |
| docs: A-125 wording; Emma criterion y >= 12; acyclic T1/T2; explicit lists, no "any other test" | §6 A-125, §3.1/§4.1, progress order (routine T1, gate T2), §5 |
