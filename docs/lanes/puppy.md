# Puppy lane notes

Running notes for the puppy lane (`scripts/puppy/`, `scenes/actors/dog/`, `data/puppy/`,
`tests/puppy/`). Append, don't rewrite (lanes.md §7). Decisions live in `docs/DECISIONS.md`;
this file points at them.

## Contract changes

### puppy-m1: TrailFollow `bridge_lost_trail` (additive, opt-in)

- **File:** `scripts/puppy/trail_follow.gd` (shared seam, lanes.md §10).
- **API added:**
  - `var bridge_lost_trail: bool = false`
  - `static func bridge_cell(grid: WorldGrid, follower_cell: Vector2i, head: Vector2i,
    leader_cell: Vector2i, follower: Object) -> Vector2i` (NO_CELL if none). Candidates are
    `WorldGrid.neighbors4(follower_cell)` in order, kept if next to `head`, not `leader_cell`,
    and not `grid.is_blocked(cell, follower)`. NO_CELL when `head` is not exactly two steps
    from the follower.
  - `update()`: when the flag is on, the trail is lost, the follower is within `leash_max` and
    `bridge_cell()` finds a cell, that cell goes to the front of the trail and the follower
    steps there (no `place()`). Otherwise it snaps exactly as before.
- **Why:** an idle sniff steps the dog one tile off its spot beside the leader. If the leader
  then walks off, the trail head is two steps away and the old rule teleports the dog. With the
  flag on, the dog walks back instead (design.md item 8, owner clarification 1).
- **Lanes affected:** npc: none unless it opts in (default false keeps today's behavior for
  leashed NPC dogs). No existing name or meaning changed; existing TrailFollow tests unchanged.
- **Tests:** `tests/puppy/test_trail_follow.gd` (`test_bridge_*`).

## Assumptions

## Notes for other lanes

- **npc:** TrailFollow gained an opt-in `bridge_lost_trail` (see Contract changes). Leave it
  off for a leashed dog that never wanders; turn it on if your dog idles off its spot.
