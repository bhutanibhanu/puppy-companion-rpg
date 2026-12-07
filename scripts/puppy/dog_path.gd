## A small pure path helper for the dog (puppy-m2 T13, design.md §4.7): a breadth-first search over
## WorldGrid cells. A RefCounted with static functions only: no node, no scene tree, no RNG, so the
## same grid and arguments always give the same path (D-014).
## Reference it as `const DogPath := preload("res://scripts/puppy/dog_path.gd")` (D-017).
##
## shortest_path(grid, from, goals, actor, avoid, max_steps) -> Array[Vector2i]
##   The shortest orthogonal path from `from` to the NEAREST cell of `goals`, as the cells walked,
##   INCLUDING `from` as the first entry (so the number of steps is size() - 1, and a path of size 1
##   means "already there"). An empty array means no path.
##   - A cell may be entered only if it is not blocked for `actor` (grid.is_blocked(cell, actor):
##     out of bounds, solid or held by another actor) and not in `avoid` (doors, the leader's cell).
##     `from` itself is never tested (the actor stands there). A goal that is blocked or avoided is
##     unreachable, unless it is `from`.
##   - Neighbours are expanded in WorldGrid.DIRECTIONS_4 order (up, down, left, right), so the path
##     between equally short routes is fixed. Among goals at the same distance the one EARLIEST in
##     `goals` wins.
##   - `max_steps` >= 0 limits the search: a goal farther than that many steps is not found.
##     A negative value means no limit (the grid's bounds still end the search).
extends RefCounted

const Self := preload("res://scripts/puppy/dog_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")


static func shortest_path(grid: WorldGrid, from: Vector2i, goals: Array[Vector2i], actor: Object,
		avoid: Array[Vector2i] = [], max_steps: int = -1) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if grid == null or goals.is_empty():
		return none
	var parent: Dictionary[Vector2i, Vector2i] = {from: from}
	var dist: Dictionary[Vector2i, int] = {from: 0}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var d: int = dist[cell]
		if max_steps >= 0 and d >= max_steps:
			continue
		for dir: Vector2i in WorldGrid.DIRECTIONS_4:
			var next: Vector2i = cell + dir
			if dist.has(next) or next in avoid or grid.is_blocked(next, actor):
				continue
			dist[next] = d + 1
			parent[next] = cell
			queue.append(next)
	var best: Vector2i = WorldGrid.NO_CELL
	var best_d: int = -1
	for goal: Vector2i in goals:
		if not dist.has(goal):
			continue
		if best_d < 0 or dist[goal] < best_d:
			best = goal
			best_d = dist[goal]
	if best_d < 0:
		return none
	var path: Array[Vector2i] = []
	var at: Vector2i = best
	while at != from:
		path.push_front(at)
		at = parent[at]
	path.push_front(from)
	return path
