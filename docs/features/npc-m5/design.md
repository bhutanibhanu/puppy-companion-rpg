# npc-m5: distinct NPC routes and conversation priority (polish pass lane 2)

Plan alignment: mvp-plan @ 88919da · serves AC-8, AC-10, AC-11 (presentable, believable neighbors; no regression of AC-7/AC-8/AC-10) · beats 2 (neighbors on the walk) and 3 (Emma and Cooper) · pending: none (PD items untouched). Owner authority: spec 11 (`docs/specs/11-owner-polish-pass-2026-12-08.md`, lane 2), coordination approval R8 (`reply-coord-R8-polish-lanes-1200.json`, conditions 1, 2, 4, 8), request `req-R8-polish-lanes.md` (L2).

Sources read: CLAUDE.md; spec 11; specs 06-10; mvp-plan §11; `docs/workflow/lanes.md` (ownership, §4 contracts, §6 protocol, §11 interface); `docs/GAME_DESIGN.md` incl. §17; `docs/lanes/npc.md`, `docs/lanes/world.md` (waypoint contract); the polish code map (read-only, re-checked below); owner evidence (see §1).

## 1. Problem (verified against the code on main 9ffe1c5)

Owner playtest (spec 11): "Emma and Mrs. Wilson gathered near me and competed for attention." Facts, each re-checked in the code:

| Fact | Where |
|---|---|
| Both routes end at the one cell `waypoint:sidewalk_park` (12,12). Emma: bench, loop corner 1, corner 4, entrance, sidewalk_park. Mrs. Wilson: porch plants (14,7) then sidewalk_park, crossing the west crosswalk. | `data/npcs/emma.json:13-19`, `mrs_wilson.json:13-16` |
| Emma never uses loop corners 2 and 3; Mrs. Wilson has only two stops; nobody covers the east half of the street. | same |
| A greeting is suppressed only while THAT NPC is talked to or encounter-controlled (`interacting` in the ctx). Nothing reads `UI.is_dialogue_open`, an input lock, or another NPC's talk. | `npc_actor.gd:387-403`, `npc_routine.gd` tick (3) |
| Mrs. Wilson is never controlled during the Emma encounter, so she can greet in the middle of it. | `encounter_controller.gd:454` takes only Emma |
| `Stage.find` ignores every NPC cell except the four actors it is given (Emma, player, puppy, Cooper): a Mrs. Wilson standing on the path is a blocked step, one retry round, one re-plan (the blocked cell avoided), then ABORT to the "no room" menu. | `stage.gd:59-101`, `encounter_controller.gd:701-720` |
| There is no queue: `UI.bubble` replaces an actor's bubble, so there is no literal "burst". The reported behavior is competing greetings, plus a suppressed greeting that stays armed and fires later when the player has not made a new approach. | `ui.gd:438-460` |

Owner evidence (`/Users/ray/dev/puppy-companion-evidence/`, read-only) is used for the captures' framing; the lane does not edit it.

## 2. Goal and non-goals

**Goal.** Emma and Mrs. Wilson each walk a believable, distinct, moving route with distinct stopping places and coverage. Ambient greeting bubbles never compete with, or interrupt, another conversation or the encounter, and a suppressed greeting never becomes a stale backlog.

**Non-goals (reserved or other lanes).** No new NPC, dialogue, art, stats, rewards, memory fields or save fields. No change to the encounter's rules, outcomes, Cooper, discoveries, camera, input or `scripts/core/`. No stationary or frozen NPC, no teleport or push of any actor (Mrs. Wilson included).

## 3. Design

### 3.1 Distinct routes (data + four additive markers)

Geometry (`data/maps/neighborhood.json`, 48x28): houses rows 2-5, front yards rows 6-8, **north sidewalk row 9**, road rows 10-11 (crosswalks x10-11 and x30-31), **south sidewalk row 12**, the park (x1-22, rows 13-26, gate x10-11) south-west, the encounter meadow (x28-45, rows 15-24) south-east. The player starts at (5,6) and heads to the park through the west crosswalk.

The split: **Mrs. Wilson owns the north side of the road, Emma owns the south side.** The player walks past Mrs. Wilson on the way out, and meets Emma at the park, so the two no longer meet the player at the same moment. Neither route crosses the road (see §6 for the one open question).

| NPC | Route (stops in order, loops back) | Coverage |
|---|---|---|
| Emma (south) | `park_bench` (14,16) sit 4 s -> `path_loop_2` (19,16) -> `path_loop_3` (19,23) -> `path_loop_4` (4,23) -> `path_loop_1` (4,16) -> `park_entrance` (10,14) look around 1.5 s -> `sidewalk_park` (12,12) stand 3 s -> **`sidewalk_east` (25,12)** look around 3 s -> back to the bench through the gate | the whole park loop (corners 2 and 3 are new for her), the gate, the south sidewalk west and east |
| Mrs. Wilson (north) | `porch_plants` (14,7) stand 6 s facing the plants -> **`north_sidewalk` (22,9)** look around 3 s -> **`flower_beds` (27,8)** stand 4 s facing up -> **`east_yard` (40,8)** stand 4 s facing up -> back west along row 8 to the porch | the front yards and the north sidewalk, west porch to the far east yard |

The four new markers are on existing walkable tiles, one cell each, kept on their original tile id (no tile, solidity, door, spawn, discovery or `area:encounter` change). They are the only edit to `data/maps/neighborhood.json` (a world-lane file, listed in §7 and lanes.md §6). No stop is shared; the minimum Manhattan distance between any Emma stop and any Wilson stop is 6, so a player cannot stand within notice range (2) of both stops. Routes may pass near each other on the road only through the player's own walking, never by design.

Pace and routine numbers stay as they are (`step_time_s` 0.30, notice radius 2, cooldown 8 s): the owner confirmed the notice distance, and the cooldown is PD-5 option (a).

Both NPCs always have somewhere to walk to (longest dwell 6 s), so neither is stationary. A sim test proves it (T5).

### 3.2 The conversation gate (published interface, used by L4)

New `scripts/npc/npc_conversation_gate.gd` (`NpcConversationGate`, RefCounted, deterministic, no RNG, owned by the `NpcDirector`; `NpcDirector.get_conversation_gate()`). It answers one question for every NPC: **may an ambient greeting bubble start now?**

**What counts as a conversation (`is_conversation_active()`), read only from existing core queries:**
1. `UI.is_dialogue_open()` on the facade the NPCs use (any dialogue: an NPC talk, the sign, a discovery, the encounter's lines, a choice menu).
2. A held input-lock reason in `{"dialogue", "choice", "encounter"}` (`GameState.get_input_lock_reasons()`). Other reasons ("scene_transition", "returning", pause) are not conversations.
3. Any live NPC whose `Interactable.is_busy()` is true or that is `is_controlled()` (the whole Emma encounter, from `take_control` to `release_control`, not only its locked moments).
4. Any external hold: `hold(owner)` / `release(owner)` (a set of owner strings, like input locks, D-018). Published for L4's outdoor choreography; cleared by `reset()` on a scene change and by the director on exit.

**Phases** (`get_phase()`): `BLOCKED` (a conversation is active), `GRACE` (it just ended, `grace_s` = 1.5 s), `SPACING` (a greeting just began, `spacing_s` = 3 s), `OPEN`. `tick(dt, npcs)` is called once per frame by the director (never by an actor, so the order of actors does not matter).

**Verdicts.** Each frame the gate hands each NPC a verdict, computed from the NPCs' `wants_greeting()` (armed, off cooldown, player within the notice radius, not mid-step, not in a talk) and their distance to the player:
- `BLOCKED`: every NPC gets `HOLD` plus `quiet` (an NPC that is not the speaker ends a notice that is already showing and removes its own bubble). A held greeting is **not consumed**: no cooldown, still armed.
- `GRACE`: `HOLD` (still not consumed).
- `OPEN`: the single nearest eligible NPC (ties: sorted NPC id) gets `ALLOW`; every other eligible NPC gets `HOLD` until that one actually greets.
- When the allowed NPC's bubble begins (`greeted(npc_id)`), the phase becomes `SPACING`, and every other NPC that is eligible during `SPACING` gets `FORFEIT`: its greeting for this approach is spent without a cooldown. It greets again only after the player leaves its radius and returns (the existing re-arm rule), so a suppressed greeting never turns into a stale backlog that fires serially.

So: at most one eligible greeting after the grace window, the nearest one; no competing bubbles; no bubble during a conversation; a fresh approach always works. What is **never** gated: the speaker's own dialogue and bubbles, the deliberate E cue, puppy/Cooper reaction bubbles (they do not go through the NPC routine), the encounter's own lines.

**Routine (additive, `npc_routine.gd`).** `tick` accepts two optional ctx keys: `greeting` (`GREET_ALLOW` default, `GREET_HOLD`, `GREET_FORFEIT`) and `quiet` (bool). With neither key the routine behaves exactly as today (every existing test passes unchanged). `wants_greeting(cell, player)` and `end_notice()` are new queries/actions; `_enter_noticing` still starts the cooldown, only on `ALLOW`.

**Actor (additive, `npc_actor.gd`).** A `gate` property (null = old behavior, so tests and any code without a director are unchanged). `tick` reads the gate's verdict for its id, passes it in the ctx, removes its own bubble on `quiet`, and calls `gate.greeted(id)` when a notice bubble is shown. Nothing else changes: the encounter control, talk override, re-entry and companion code paths are untouched.

**Director (additive).** Creates the gate, ticks it in `_process` with the live NPCs, hands it to each spawned actor, calls `gate.reset()` on every scene change (a new world has no stale grace or holds), and frees nothing.

### 3.3 Encounter coexistence (`scripts/encounter/`, listed edit)

Mrs. Wilson keeps roaming during the encounter (no freeze), never greets (the gate sees `Emma.is_controlled()`), and cannot be pushed, swapped or teleported. To stop her being on Emma's path at plan time, `EncounterController._find_stage` adds the cells of every other live NPC actor in the world (not Emma, not Cooper) to Stage.find's `avoid`. A walker who steps onto the path after the plan is made is handled by the existing polite retry, one re-plan avoiding the blocked cell, and finally the existing ABORT to the no-room menu; no new behavior there. With the new routes Mrs. Wilson stays on the north side, so this is the safety net plus the required test, not the main separation.

## 4. Acceptance (each is checked by a named test or evidence item in `progress.md`)

1. Routes: no shared stop cell; min stop distance >= 6 (Emma vs Wilson); every consecutive waypoint pair reachable; every stop is off doors, spawns, discovery cells and their access cells, and outside `area:encounter`; a long sim (>= 5 simulated minutes, real NpcActors and GridMovers) shows each NPC visits every stop, never stands still longer than its longest dwell plus a bounded block-retry, and the two NPCs are never within 2 cells of each other except while the player forces it.
2. Gate: no NPC greeting bubble begins while a conversation is active (dialogue open, choice, encounter lock, another NPC busy or controlled, or an external hold); a held greeting leaves the cooldown and arming untouched; after the grace window at most one NPC greets (the nearest); the others forfeit; no greeting fires later from a suppressed state without the player leaving and re-entering a radius.
3. Not gated: the speaker's own dialogue, E interaction cues, puppy/Cooper feedback, the encounter's lines.
4. Encounter: staging avoids another actor on the planned path; another actor stepping into the path later is retried/re-planned politely and never pushed or teleported; Cooper, staging results, discoveries and outcomes unchanged (the existing encounter tests all pass unmodified).
5. Repeated approaches, talks, cooldowns (D-046 table), Esc, and house <-> neighborhood re-entry work with both NPCs near (integration tests, real boot path, real keys).
6. Evidence: movie-mode captures and a position log with both routines active, approaches and conversations with the other NPC nearby, frames checked with `frame_check.gd`; a normal MENU-game outing is NOT claimed by this lane (final acceptance is the coordinator's), and any scripted run is labelled scripted.

## 5. Contract changes and listed edits outside the npc lane (lanes.md §6)

None in `scripts/core/`. Additive and listed:
- `data/maps/neighborhood.json` (world): four marker legend entries (`sidewalk_east`, `north_sidewalk`, `flower_beds`, `east_yard`), each on an existing walkable tile; plus `tests/world/test_waypoints.gd` and the `docs/lanes/world.md` table (the "exactly 8 names" guarantee becomes 12).
- `scripts/encounter/encounter_controller.gd` (encounter): `_find_stage` adds other NPC cells to `avoid` (no signature or behavior change otherwise); a new test in `tests/encounter/`.
- `tests/core/test_main_boot.gd` only if a count assertion changes (not expected).
- Sync docs (D-190..D-199, A-125..A-129, OQ-D125..OQ-D129, OQ-G62..OQ-G64 only), `docs/technical-design.md` and `docs/workflow/lanes.md` rows.

## 6. Decisions to record and open points (ids reserved to this lane)

- D-190 routes (north/south split, four markers); D-191 the gate; D-192 forfeit semantics (one greeting after the grace window, the rest spent); D-193 staging avoids other NPC cells.
- A-125 grace 1.5 s, spacing 3 s (provisional, play-tested by the owner); A-126 the lane does not change step time, notice radius or cooldown; A-127 no road crossing; A-128 a held greeting never consumes the cooldown; A-129 the gate counts any dialogue (not only NPC talks).
- OQ-D125: should Mrs. Wilson occasionally cross to the south sidewalk (the request allowed "at most an occasional crossing to a stop that is not Emma's")? Built: no crossing, a larger separation. OQ-G62: owner feel check of the grace and spacing numbers and of the new coverage.

## 7. Risks

- A new marker could break a world test (chokepoint, adjacency, spawn reachability): checked in T4 before the data lands.
- The gate reads `UI` and the lock reasons: it must be injectable (Callables) so tests never use the autoloads; the director passes the NPCs' `ui`.
- Greeting verdicts are decided one frame before use (the director ticks the gate; actors read the previous frame's verdict): a verdict at most one frame stale is harmless and is pinned by a test.
- The capture evidence needs the heavy lease and a non-headless window; if frames stay empty after two tries the lane reports it (never claims black frames as gameplay).
