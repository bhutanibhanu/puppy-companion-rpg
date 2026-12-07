## Park region helper (world-m2 T2, design §4 Park arrival). A pure, deterministic flood fill
## that returns the park's interior cells from map data, so "the player is still in the park"
## needs no hard-coded geometry. Static functions only: no state, no scene tree, no autoload,
## no RNG.
##
## Rules:
##  - interior(grid, start, gate_cells) returns the walkable cells reachable from `start` by
##    4-direction steps (WorldGrid.neighbors4 order) when `gate_cells` are treated as walls. The
##    result includes `start` itself and is sorted row-major (y first, then x), so the same
##    inputs always give the same array.
##  - Walkable cells: in bounds (grid.in_bounds) and not solid (grid.is_solid). Actors are
##    ignored: occupancy (grid.is_blocked, get_occupant) is never read. The fill is static.
##  - Returns [] (and never crashes) when `start` is out of bounds, solid, or in `gate_cells`.
##    A null grid also returns [] and logs a push_error.
##  - contains(interior, gate_cells, cell) is true for a cell in the interior or in
##    `gate_cells`, and false elsewhere. The gate cells count as "in the park" so standing on
##    the arrival cells is not leaving it.
##  - Bounded: each in-bounds cell is queued at most once, so the cost is O(bounds area).
## Reference it as `const ParkRegion := preload("res://scripts/world/park_region.gd")` (D-017).
extends RefCounted

const WorldGrid := preload("res://scripts/core/world_grid.gd")


## The walkable cells reachable from `start` with `gate_cells` as walls, including `start`,
## sorted row-major. See the header for the rules.
static func interior(grid: WorldGrid, start: Vector2i, gate_cells: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if grid == null:
		push_error("ParkRegion.interior: grid is null")
		return out
	var walls: Dictionary[Vector2i, bool] = {}
	for cell in gate_cells:
		walls[cell] = true
	if walls.has(start) or not _walkable(grid, start):
		return out
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for next in WorldGrid.neighbors4(cell):
			if seen.has(next) or walls.has(next) or not _walkable(grid, next):
				continue
			seen[next] = true
			queue.append(next)
	out.assign(queue)
	out.sort_custom(_row_major)
	return out


## True if `cell` is in `interior` or in `gate_cells`.
static func contains(interior: Array[Vector2i], gate_cells: Array[Vector2i], cell: Vector2i) -> bool:
	return interior.has(cell) or gate_cells.has(cell)


static func _walkable(grid: WorldGrid, cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and not grid.is_solid(cell)


static func _row_major(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x if a.y == b.y else a.y < b.y
