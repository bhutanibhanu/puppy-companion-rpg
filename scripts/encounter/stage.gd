## Staging search for the Emma and Cooper encounter (encounter-emma-cooper T5; design §4.1, §5.4).
## Finds where Emma can walk so the two dogs start at least observe_min + staging_margin cells
## apart, both have room, and the player can back away. Pure and deterministic: static functions
## only, no state, no scene tree, no RNG, no occupancy reads from the grid (the caller passes the
## actor cells). A RefCounted, not an autoload (D-004).
## Reference it as `const Stage := preload("res://scripts/encounter/stage.gd")` (D-017).
##
## find(grid, actors, tuning, doors = [], avoid = []) -> Dictionary
##   grid    the world's WorldGrid. Only static solidity and bounds are read.
##   actors  {"emma", "player", "puppy", "cooper": Vector2i}, the ACTUAL cells. If Emma is
##           mid-step the caller passes her step target, and the caller MUST wait until she
##           stands still before it relies on the result (design §4.1).
##   tuning  ONE merged Dictionary the caller builds from tuning.json: the "staging" section
##           (walk_max, observe_min, staging_margin, lead_reach, back_room) plus the top-level
##           leave_radius. All six keys are required ints. A missing or non-int key logs an
##           error and gives {}.
##   doors   door:* cells. `avoid`: extra cells nobody may stand on or walk through (the caller
##           passes door and spawn cells, as GridPath does). Both default to none.
## Returns {} when there is no stage (also for a null grid, a missing actor key, an out of
## bounds Emma or a bad tuning), otherwise:
##   emma_cell     Vector2i  where Emma stands for the encounter (E)
##   path          Array[Vector2i]  the cells Emma walks, excluding her current cell, each one
##                 4-adjacent to the one before, ending on E. Empty if she is already on E.
##   cooper_start  Vector2i  Cooper's start cell (C), 4-adjacent to E
##   axis          Vector2i  unit direction from the player side toward Emma (dominant axis of
##                 E - player, a tie goes horizontal)
##   back_cells    Array[Vector2i]  the back_room free cells straight behind E, nearest first
##   retreat_path  Array[Vector2i]  the player's safe retreat, excluding the player's cell
##
## Candidates: BFS from Emma's cell over cells that are in bounds, not solid, not in `avoid`
## and not the player's or the puppy's cell, at most walk_max steps, neighbors in
## WorldGrid.neighbors4 order. Cooper's cell is no obstacle for the walk (he trails Emma) but is
## never a candidate. Emma's own cell is the depth 0 candidate. A cell is "free" when it is in
## bounds, not solid, not in `avoid` and not the player's or the puppy's cell.
## A candidate E is accepted when ALL of these hold; the first accepted E in BFS order wins:
##  1. Distance. A free cell C, 4-adjacent to E (neighbors4 order), has
##     manhattan(C, puppy) >= observe_min + staging_margin. C is Cooper's start. (If the first
##     such C fails rules 2 or 4, the next is tried.) C is never one of the back cells.
##  2. Room for both dogs. A monotone path from C to the puppy's cell exists over non-solid
##     in-bounds cells (every step lowers the Manhattan distance to the puppy, actors ignored),
##     AND some free cell other than E within lead_reach (Manhattan) of E is closer to the
##     puppy than C, so Cooper has somewhere to go.
##  3. Room behind Emma. back_room free cells in a row at E + axis * 1, 2, ... (not C).
##  4. A safe retreat. A BFS from the player's cell over free cells, never through the puppy's
##     cell, E or C, reaches a cell at least 2 steps away whose distance to E is at least
##     manhattan(player, E) + 2. The shortest such path (BFS order) is returned.
##  5. Away from doors. Every door has manhattan(door, E) > leave_radius.
extends RefCounted

const Self := preload("res://scripts/encounter/stage.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ACTOR_KEYS: Array[String] = ["emma", "player", "puppy", "cooper"]
const TUNING_KEYS: Array[String] = ["walk_max", "observe_min", "staging_margin", "lead_reach",
		"back_room", "leave_radius"]


## The stage for the given positions, or {} if there is none. See the header for the rules.
static func find(grid: WorldGrid, actors: Dictionary, tuning: Dictionary,
		doors: Array[Vector2i] = [], avoid: Array[Vector2i] = []) -> Dictionary:
	if grid == null:
		push_error("Stage.find: grid is null")
		return {}
	for key in ACTOR_KEYS:
		if not actors.has(key) or typeof(actors[key]) != TYPE_VECTOR2I:
			push_error("Stage.find: actors needs a Vector2i for \"%s\"" % key)
			return {}
	for key in TUNING_KEYS:
		if not tuning.has(key) or typeof(tuning[key]) != TYPE_INT:
			push_error("Stage.find: tuning needs an int for \"%s\"" % key)
			return {}
	var emma: Vector2i = actors["emma"]
	if not grid.in_bounds(emma):
		return {}
	var ctx: Dictionary = {
		"grid": grid, "emma": emma, "player": actors["player"], "puppy": actors["puppy"],
		"cooper": actors["cooper"], "tuning": tuning, "doors": doors,
		"avoid": _cell_set(avoid),
	}
	var walk_max: int = tuning["walk_max"]
	var parent: Dictionary[Vector2i, Vector2i] = {emma: emma}
	var depth: Dictionary[Vector2i, int] = {emma: 0}
	var queue: Array[Vector2i] = [emma]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell != ctx["cooper"]:
			var stage: Dictionary = _try(ctx, cell)
			if not stage.is_empty():
				stage["path"] = _path(parent, emma, cell)
				return stage
		if depth[cell] >= walk_max:
			continue
		for next in WorldGrid.neighbors4(cell):
			if parent.has(next) or not _free(ctx, next):
				continue
			parent[next] = cell
			depth[next] = depth[cell] + 1
			queue.append(next)
	return {}


# --- Candidate check ---------------------------------------------------------------------------

## The stage record (without "path") if `e` passes all five rules, else {}.
static func _try(ctx: Dictionary, e: Vector2i) -> Dictionary:
	var t: Dictionary = ctx["tuning"]
	var player: Vector2i = ctx["player"]
	var puppy: Vector2i = ctx["puppy"]
	for door: Vector2i in ctx["doors"]:  # rule 5
		if WorldGrid.manhattan(door, e) <= int(t["leave_radius"]):
			return {}
	var axis: Vector2i = _axis(player, e)
	var back: Array[Vector2i] = _back_cells(ctx, e, axis, int(t["back_room"]))  # rule 3
	if back.size() < int(t["back_room"]):
		return {}
	var need: int = int(t["observe_min"]) + int(t["staging_margin"])
	for c in WorldGrid.neighbors4(e):
		if not _free(ctx, c) or c in back:
			continue
		if WorldGrid.manhattan(c, puppy) < need:  # rule 1
			continue
		if not _room_for_dogs(ctx, e, c):  # rule 2
			continue
		var retreat: Array[Vector2i] = _retreat(ctx, e, c)  # rule 4
		if retreat.is_empty():
			continue
		return {"emma_cell": e, "cooper_start": c, "axis": axis, "back_cells": back,
				"retreat_path": retreat}
	return {}


## Unit step from the player side toward `e`, along the dominant axis (a tie goes horizontal).
static func _axis(player: Vector2i, e: Vector2i) -> Vector2i:
	var d: Vector2i = e - player
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


## Up to `count` free cells straight behind `e` (e + axis * 1, 2, ...), stopping at the first
## cell that is not free.
static func _back_cells(ctx: Dictionary, e: Vector2i, axis: Vector2i, count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cell: Vector2i = e + axis
	while out.size() < count and axis != Vector2i.ZERO and _free(ctx, cell):
		out.append(cell)
		cell += axis
	return out


## Rule 2: a monotone static path from `c` to the puppy, and a free cell near `e` that is
## closer to the puppy than `c`.
static func _room_for_dogs(ctx: Dictionary, e: Vector2i, c: Vector2i) -> bool:
	var grid: WorldGrid = ctx["grid"]
	var puppy: Vector2i = ctx["puppy"]
	if not _monotone(grid, c, puppy, {}):
		return false
	var reach: int = int(ctx["tuning"]["lead_reach"])
	var c_dist: int = WorldGrid.manhattan(c, puppy)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var cell: Vector2i = e + Vector2i(dx, dy)
			if cell == e or absi(dx) + absi(dy) > reach or not _free(ctx, cell):
				continue
			if WorldGrid.manhattan(cell, puppy) < c_dist:
				return true
	return false


## True if a path of non-solid in-bounds cells leads from `from` to `to` with every step
## lowering the Manhattan distance to `to`. `to` itself counts even if marked solid.
static func _monotone(grid: WorldGrid, from: Vector2i, to: Vector2i, memo: Dictionary) -> bool:
	if from == to:
		return true
	if memo.has(from):
		return memo[from]
	var here: int = WorldGrid.manhattan(from, to)
	var ok: bool = false
	for next in WorldGrid.neighbors4(from):
		if WorldGrid.manhattan(next, to) >= here:
			continue
		if next != to and (not grid.in_bounds(next) or grid.is_solid(next)):
			continue
		if _monotone(grid, next, to, memo):
			ok = true
			break
	memo[from] = ok
	return ok


## Rule 4: the shortest path (BFS order) from the player over free cells, never through the
## puppy, E or C, to a cell at least 2 steps away and at least manhattan(player, E) + 2 from E.
## [] if there is none.
static func _retreat(ctx: Dictionary, e: Vector2i, c: Vector2i) -> Array[Vector2i]:
	var player: Vector2i = ctx["player"]
	var goal: int = WorldGrid.manhattan(player, e) + 2
	var parent: Dictionary[Vector2i, Vector2i] = {player: player}
	var depth: Dictionary[Vector2i, int] = {player: 0}
	var queue: Array[Vector2i] = [player]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if depth[cell] >= 2 and WorldGrid.manhattan(cell, e) >= goal:
			return _path(parent, player, cell)
		for next in WorldGrid.neighbors4(cell):
			if parent.has(next) or next == e or next == c or not _free(ctx, next):
				continue
			parent[next] = cell
			depth[next] = depth[cell] + 1
			queue.append(next)
	return []


# --- Helpers -----------------------------------------------------------------------------------

## In bounds, not solid, not avoided, and not the player's or the puppy's cell.
static func _free(ctx: Dictionary, cell: Vector2i) -> bool:
	var grid: WorldGrid = ctx["grid"]
	if not grid.in_bounds(cell) or grid.is_solid(cell):
		return false
	return cell != ctx["player"] and cell != ctx["puppy"] and not ctx["avoid"].has(cell)


static func _cell_set(cells: Array[Vector2i]) -> Dictionary:
	var out: Dictionary = {}
	for cell in cells:
		out[cell] = true
	return out


## The cells from `start` (excluded) to `end` (included), read back through `parent`.
static func _path(parent: Dictionary[Vector2i, Vector2i], start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var at: Vector2i = end
	while at != start:
		out.append(at)
		at = parent[at]
	out.reverse()
	return out
