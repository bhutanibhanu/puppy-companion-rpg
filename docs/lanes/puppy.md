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

### puppy-m1: Main boots the dog controller (listed core change, no behavior change)

- **File:** `scripts/core/main.gd` (core contract, lanes.md §4).
- **Exact change:** `PUPPY_SCENE_PATH` `"res://scenes/actors/dog/placeholder_puppy.tscn"` →
  `"res://scenes/actors/dog/dog.tscn"`; `const PlaceholderPuppy := preload(".../placeholder_puppy.gd")`
  → `const DogController := preload("res://scripts/puppy/dog_controller.gd")`; the type hints
  follow (`var _puppy: DogController`, `get_puppy() -> DogController`, the `instantiate() as
  DogController` cast); header step 4 now names the DogController (D-024, D-031). The calls are
  unchanged: `refresh_color(db)`, `attach_to_player(r)`, `_overlay.puppy = _puppy`.
- **Why:** the dog controller (puppy-m1 T4-T6) replaces the foundation's placeholder puppy and
  keeps its API (design.md item 9). `scripts/puppy/placeholder_puppy.gd` and
  `scenes/actors/dog/placeholder_puppy.tscn` are deleted; their tests live on as the dog's in
  `tests/puppy/test_dog_controller.gd`.
- **Lanes affected:** opening (owns `main.gd` `_ready()` next): the two puppy calls it inherits
  are the same names and arguments, now on a DogController (which also reads the puppy's name
  and temperament in `refresh_color()`). Anyone holding `get_puppy()` gets a DogController; its
  `get_mover()`, `follow`, `attach_to_player()`, `detach_from_player()`, `setup_follow()`,
  `follow_player()`, `refresh_color()`, `door_cells()` and `Body` / `GridMover` nodes match the
  placeholder's.
- **Tests:** `tests/core/test_main_boot.gd`, below.

### puppy-m1: `tests/core/test_main_boot.gd` follows the switch (integrator-owned test)

- **File:** `tests/core/test_main_boot.gd` (core test, integrator-owned).
- **Change:** preloads `DogController` (and `PuppyBrain`) instead of `PlaceholderPuppy`; every
  existing check kept. Added boot checks: Main instanced `dog.tscn`, the puppy is a
  DogController with `auto_tick` on (the real boot, no manual ticking), and `refresh_color(db)`
  set its name and the curious flavor. Each walk step still asserts the exact "puppy took the
  cell the player left". Only the two checks after a pause (the wall bump, and a new check after
  the dialogue) also accept a puppy whose brain went IDLE and sniffed one tile off its spot
  (curious idle flavor: needs 0.5 s + 2.0 s still, more after a reaction). A probe run showed
  the brain never reaches IDLE in the ~1.3 s walkthrough, so this only guards slow machines.
- **Why:** the boot test drove the placeholder by type; the dog has idle behavior the
  placeholder lacked.

## Assumptions

## Notes for other lanes

- **npc:** TrailFollow gained an opt-in `bridge_lost_trail` (see Contract changes). Leave it
  off for a leashed dog that never wanders; turn it on if your dog idles off its spot.
