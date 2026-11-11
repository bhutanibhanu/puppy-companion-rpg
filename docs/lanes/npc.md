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
