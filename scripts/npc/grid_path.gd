## Grid path planner for NPC routines (npc-m1 T1, design §2). A pure, deterministic
## 4-direction breadth-first search over a WorldGrid's static solidity. Static functions only:
## no state, no scene tree, no RNG.
##
## Rules:
##  - find_path(grid, from, to, avoid) returns a shortest path from `from` to `to`. The path
##    excludes `from` and ends at `to`. Each cell is 4-adjacent to the one before it (the first
##    cell is adjacent to `from`).
##  - Walkable cells: in bounds (grid.in_bounds), not solid (grid.is_solid), and not in `avoid`.
##    `to` itself may be in `avoid`, so a caller can avoid door and spawn cells in general and
##    still target one. `from` is only checked for bounds, never for solidity or `avoid`: it is
##    where the walker already stands.
##  - Actors are ignored: occupancy (grid.is_blocked, get_occupant) is never read. Planning is
##    static. The runtime handles occupied cells when it steps (it waits, retries, and re-plans
##    with the blocking cell added to `avoid`).
##  - Returns [] when there is no path, when from == to, when `to` is out of bounds or solid, or
##    when `from` is out of bounds.
##  - Tie-break (several shortest paths): BFS with a FIFO queue that expands each cell's
##    neighbors in WorldGrid.neighbors4 order (up, down, left, right). A cell's parent is the
##    first cell that discovers it and is never replaced, and the path is read back from `to`
##    through the parents. So the same grid, endpoints and avoid set always give the same path.
##    Example, open grid: (0,0) -> (2,2) is (0,1), (0,2), (1,2), (2,2).
##  - Bounded: each in-bounds cell is queued at most once, so the cost is O(bounds area).
## Reference it as `const GridPath := preload("res://scripts/npc/grid_path.gd")` (D-017).
extends RefCounted

const WorldGrid := preload("res://scripts/core/world_grid.gd")


## A shortest 4-direction path from `from` to `to` (excluding `from`, ending at `to`) through
## walkable cells, or [] if there is none. See the header for the rules and the tie-break.
static func find_path(grid: WorldGrid, from: Vector2i, to: Vector2i,
		avoid: Array[Vector2i] = []) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if grid == null or from == to or not grid.in_bounds(from) or not is_walkable(grid, to, avoid, to):
		return path
	var avoid_set: Dictionary[Vector2i, bool] = {}
	for cell in avoid:
		avoid_set[cell] = true
	var parent: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for next in WorldGrid.neighbors4(cell):
			if parent.has(next):
				continue
			# `to` was checked walkable above (its avoid entry is waived).
			if next != to and (not grid.in_bounds(next) or grid.is_solid(next) or avoid_set.has(next)):
				continue
			parent[next] = cell
			if next == to:
				var at: Vector2i = to
				while at != from:
					path.append(at)
					at = parent[at]
				path.reverse()
				return path
			queue.append(next)
	return path


## True if a path may enter `cell`: in bounds, not solid, and not in `avoid` unless it is
## `target`. Ignores actors.
static func is_walkable(grid: WorldGrid, cell: Vector2i, avoid: Array[Vector2i] = [],
		target: Vector2i = WorldGrid.NO_CELL) -> bool:
	if grid == null or not grid.in_bounds(cell) or grid.is_solid(cell):
		return false
	return cell == target or not avoid.has(cell)
