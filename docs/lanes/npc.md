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

**Integration requirement:** NPC waypoints resolve marker-first, with graybox-cell fallbacks in
`data/npcs/emma.json` (A-015). After world-m1 merges:
1. Check that the markers resolve to the intended cells.
2. Drop the fallbacks in npc-m2.

The spawner also refuses waypoints on `door:*` / `spawn:*` cells and avoids them when pathing.

### Contract changes

- **`scripts/core/main.gd`: Main installs the NPC director (D-034, approved by the owner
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
