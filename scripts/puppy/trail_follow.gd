## Generic leader/follower trail-follow (foundation T10, DECISIONS D-024; spec 01 §2D, spec 03
## §14). Binds a leader GridMover and a follower GridMover: the follower walks the leader's trail,
## the cells the leader left, in order. The same object drives any pair: a companion behind the
## character it follows, or an NPC dog on a leash behind its owner. It knows nothing about who
## the leader is: no input, no input locks, no global state.
##
## Rules:
##  - Trail: each leader step's `from` cell is captured from `step_started` and added to the
##    trail when that step completes (`step_finished`). If the leader steps back onto a trail
##    cell, the loop is cut and the follower goes straight there. The follower takes the oldest
##    trail cell when the leader completes a step and again when the follower completes its own
##    step, so a busy or slower follower keeps the whole trail and catches up once the leader
##    stops (the leash covers extreme lag).
##  - Never into the leader: the follower never steps into the leader's current cell (its step
##    target while the leader is mid-step). It only moves with GridMover.try_step, so it obeys
##    WorldGrid occupancy: a trail cell held by someone else makes it turn to face the cell and
##    wait, and it retries on the next leader or follower step. It never pushes (D-020).
##  - Leash: when the follower is more than `leash_max` cells from the leader's anchor (the cell
##    the leader stands on; while mid-step, the cell it is leaving), it snaps with
##    GridMover.place() to a free cell around the anchor (choose_nearby) and the trail is cleared.
##    A lost trail (its oldest cell is not next to the follower, e.g. after something placed the
##    follower elsewhere) snaps the same way.
##  - Bridge (opt-in, `bridge_lost_trail`, default false): when the trail is lost but the follower
##    is within the leash, bridge_path() looks for a short walk from the follower to a cell next
##    to the trail's oldest cell (a deterministic BFS of at most `leash_max + 1` cells, never
##    through the leader's current cell, a cell blocked for the follower, or a cell beyond the
##    leash from the leader's anchor). Its cells are put at the front of the trail, in order,
##    and the follower walks them with normal steps instead of snapping (e.g. a dog that sniffed
##    a tile off its spot, or was released a few cells away, while the leader walks away from or
##    toward it). The leader may keep walking meanwhile: its cells are added behind, and the
##    path's last cell is next to the oldest trail cell, so consecutive trail cells stay
##    adjacent. No such path: it snaps as above. Beyond the leash it snaps first, as always.
##    Off, the lost-trail rule is unchanged. (bridge_cell() is the two-step special case, kept
##    for callers: it equals the path's first cell there.)
##  - Swap: bind() makes the follower its leader's GridMover.swap_partner, so the leader can step
##    into the follower's cell and the two trade places (see grid_mover.gd), and a leader is never
##    trapped by its own follower. A follower step this object did not start (a swap) clears the
##    trail.
##  - Placement: place_near_leader() puts the follower on the leader's grid next to it (first
##    placement, after a scene change). It and the leash snap skip `excluded_cells` (doors).
## Distance is Manhattan: movers step in four directions, so it counts the steps the follower
## needs. Chebyshev would call a diagonal cell adjacent although it is two steps away.
## Deterministic, no RNG, no physics. Decisions are pure static functions, tested without timing.
## Keep a reference to this object: signal connections don't keep it alive.
## Reference it as `const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")` (D-017).
extends RefCounted

const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## Used when no other leash length is set. Provisional (A-002).
const DEFAULT_LEASH_MAX: int = 3
## Ring-2 fallback order for choose_nearby(): the four diagonals, after the straight cells.
const DIAGONALS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]

## Max Manhattan distance from the leader's anchor before the follower snaps back. Per instance.
## Keep it at 2 or more: a follower walking behind a moving leader is 2 cells from its anchor
## for a moment each step (it takes a cell only after the leader completed the step leaving it).
var leash_max: int = DEFAULT_LEASH_MAX
## Cells the leash snap and place_near_leader() never pick (doors). The trail itself may cross them.
var excluded_cells: Array[Vector2i] = []
## Opt-in: walk back to a lost trail along bridge_path() instead of snapping (see the header).
## Default false: a lost trail snaps.
var bridge_lost_trail: bool = false

var _leader: GridMover = null
var _follower: GridMover = null
var _trail: Array[Vector2i] = []  # cells the leader left, oldest first, not yet taken
var _in_flight: Array[Dictionary] = []  # leader steps started, not finished: {from, to, gen}
var _generation: int = 0  # bumped when the trail is invalidated; stale in-flight steps don't add
var _leader_from: Vector2i = NO_CELL  # `from` of the leader's latest step
var _stepping: bool = false  # true while this object starts a follower step


# --- Pure decisions ----------------------------------------------------------------------------

## Manhattan distance (see the header for why).
static func distance(a: Vector2i, b: Vector2i) -> int:
	return WorldGrid.manhattan(a, b)


static func is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return distance(a, b) == 1


## The trail after the leader completed a step `from` -> `to`, with the follower on
## `follower_cell`. Stepping onto a trail cell cuts the trail before it (the loop is skipped);
## stepping onto the follower's cell (a swap) empties it; otherwise `from` is appended.
static func record_step(trail: Array[Vector2i], follower_cell: Vector2i, from: Vector2i,
		to: Vector2i) -> Array[Vector2i]:
	var index: int = trail.find(to)
	if index >= 0:
		return trail.slice(0, index)
	if to == follower_cell:
		return [] as Array[Vector2i]
	var out: Array[Vector2i] = trail.duplicate()
	out.append(from)
	return clean_trail(out, follower_cell)


## The trail without every cell up to and including the follower's own cell (the follower is
## already past them, e.g. after a swap put it on the trail).
static func clean_trail(trail: Array[Vector2i], follower_cell: Vector2i) -> Array[Vector2i]:
	var index: int = trail.rfind(follower_cell)
	return trail.slice(index + 1) if index >= 0 else trail.duplicate()


## The cell the follower steps into next, or NO_CELL to stay: the oldest trail cell, only if it
## is next to the follower and is not the leader's current cell.
static func trail_target(trail: Array[Vector2i], follower_cell: Vector2i,
		leader_cell: Vector2i) -> Vector2i:
	if trail.is_empty():
		return NO_CELL
	var head: Vector2i = trail[0]
	if head == leader_cell or not is_adjacent(head, follower_cell):
		return NO_CELL
	return head


## True when the trail can't be walked from `follower_cell`: its oldest cell isn't adjacent.
static func is_trail_lost(trail: Array[Vector2i], follower_cell: Vector2i) -> bool:
	return not trail.is_empty() and not is_adjacent(trail[0], follower_cell)


## The cell that reconnects a lost trail: the first of WorldGrid.neighbors4(`follower_cell`)
## that is next to `head` (the trail's oldest cell), is not `leader_cell`, and is not blocked for
## `follower` (grid.is_blocked(cell, follower)). NO_CELL when there is none, including when
## `head` is not exactly two steps from `follower_cell` (no single cell can bridge it).
static func bridge_cell(grid: WorldGrid, follower_cell: Vector2i, head: Vector2i,
		leader_cell: Vector2i, follower: Object) -> Vector2i:
	if distance(follower_cell, head) != 2:
		return NO_CELL
	for cell: Vector2i in WorldGrid.neighbors4(follower_cell):
		if is_adjacent(cell, head) and cell != leader_cell and not grid.is_blocked(cell, follower):
			return cell
	return NO_CELL


## The cells a follower on `follower_cell` walks, in order, to reconnect a lost trail whose
## oldest cell is `head`: a breadth-first search from `follower_cell` over WorldGrid.neighbors4
## order (the first parent found wins, so it is deterministic), through cells that are not
## `leader_cell`, not `head`, and not blocked for `follower` (grid.is_blocked(cell, follower)).
## It ends at the first cell found next to `head`, excludes `follower_cell` and `head` (head is
## already the trail's next cell), and has at most `max_steps` cells; only cells within
## `max_steps` of `follower_cell` are explored. With `leash` >= 0 it also skips cells more than
## `leash` from `anchor` (update() passes the leader's anchor and leash_max, so the walk never
## takes a step the leash would snap right after). [] when `follower_cell` is already next to
## (or on) `head`, or no such path exists. When `head` is two steps away and bridge_cell() finds
## a cell, the path is exactly [that cell] (with no leash, or when that cell is within it).
static func bridge_path(grid: WorldGrid, follower_cell: Vector2i, head: Vector2i,
		leader_cell: Vector2i, follower: Object, max_steps: int, anchor: Vector2i = NO_CELL,
		leash: int = -1) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var gap: int = distance(follower_cell, head)
	if grid == null or gap <= 1 or gap - 1 > max_steps:
		return path
	var parent: Dictionary = {follower_cell: follower_cell}
	var frontier: Array[Vector2i] = [follower_cell]
	var depth: int = 0
	while not frontier.is_empty() and depth < max_steps:
		depth += 1
		var next: Array[Vector2i] = []
		for from: Vector2i in frontier:
			for cell: Vector2i in WorldGrid.neighbors4(from):
				if parent.has(cell) or cell == leader_cell or cell == head or grid.is_blocked(cell, follower):
					continue
				if leash >= 0 and distance(cell, anchor) > leash:
					continue
				parent[cell] = from
				if is_adjacent(cell, head):
					var at: Vector2i = cell
					while at != follower_cell:
						path.push_front(at)
						at = parent[at]
					return path
				next.append(cell)
		frontier = next
	return path


## True when the follower is more than `max_cells` from the leader.
static func needs_snap(follower_cell: Vector2i, leader_cell: Vector2i, max_cells: int) -> bool:
	return distance(follower_cell, leader_cell) > max_cells


## The four cells around `leader_cell` in preference order: behind the leader (opposite
## `leader_facing`), then the two sides in WorldGrid.neighbors4 order, then in front. With no
## valid facing: neighbors4 order.
static func adjacent_order(leader_cell: Vector2i, leader_facing: Vector2i) -> Array[Vector2i]:
	if not leader_facing in WorldGrid.DIRECTIONS_4:
		return WorldGrid.neighbors4(leader_cell)
	var out: Array[Vector2i] = [leader_cell - leader_facing]
	for dir: Vector2i in WorldGrid.DIRECTIONS_4:
		if dir != leader_facing and dir != -leader_facing:
			out.append(leader_cell + dir)
	out.append(leader_cell + leader_facing)
	return out


## The first cell of adjacent_order() that is free for `follower` (its own cell counts as free)
## and not in `excluded`, or NO_CELL. Never the leader's cell.
static func choose_adjacent(grid: WorldGrid, leader_cell: Vector2i, leader_facing: Vector2i,
		excluded: Array[Vector2i], follower: Object) -> Vector2i:
	return _first_free(grid, adjacent_order(leader_cell, leader_facing), leader_cell, excluded, follower)


## choose_adjacent(), or if every adjacent cell is taken, the first free cell two steps away:
## the straight cells in adjacent_order() direction order, then the diagonals (DIAGONALS order).
## NO_CELL if none is free.
static func choose_nearby(grid: WorldGrid, leader_cell: Vector2i, leader_facing: Vector2i,
		excluded: Array[Vector2i], follower: Object) -> Vector2i:
	var cell: Vector2i = choose_adjacent(grid, leader_cell, leader_facing, excluded, follower)
	if cell != NO_CELL:
		return cell
	var ring: Array[Vector2i] = []
	for near: Vector2i in adjacent_order(leader_cell, leader_facing):
		ring.append(leader_cell + (near - leader_cell) * 2)
	for diagonal: Vector2i in DIAGONALS:
		ring.append(leader_cell + diagonal)
	return _first_free(grid, ring, leader_cell, excluded, follower)


static func _first_free(grid: WorldGrid, cells: Array[Vector2i], leader_cell: Vector2i,
		excluded: Array[Vector2i], follower: Object) -> Vector2i:
	for cell: Vector2i in cells:
		if cell != leader_cell and not cell in excluded and not grid.is_blocked(cell, follower):
			return cell
	return NO_CELL


# --- Binding -----------------------------------------------------------------------------------

## Follows `leader` with `follower` (replacing any previous pair) and makes the follower the
## leader's swap_partner. Clears the trail. Does not place the follower: it follows once it is on
## the leader's grid (see place_near_leader()). Returns false (with a warning) on a bad pair.
func bind(leader: GridMover, follower: GridMover) -> bool:
	unbind()
	if not is_instance_valid(leader) or not is_instance_valid(follower) or leader == follower:
		push_warning("TrailFollow.bind: needs two different GridMovers")
		return false
	_leader = leader
	_follower = follower
	leader.step_started.connect(_on_leader_step_started)
	leader.step_finished.connect(_on_leader_step_finished)
	follower.step_started.connect(_on_follower_step_started)
	follower.step_finished.connect(_on_follower_step_finished)
	leader.swap_partner = follower
	reset()
	return true


## Disconnects from both movers and clears the leader's swap_partner if it is this follower.
## Safe to call when unbound or after either mover was freed.
func unbind() -> void:
	if is_instance_valid(_leader):
		if _leader.step_started.is_connected(_on_leader_step_started):
			_leader.step_started.disconnect(_on_leader_step_started)
		if _leader.step_finished.is_connected(_on_leader_step_finished):
			_leader.step_finished.disconnect(_on_leader_step_finished)
		if not is_instance_valid(_leader.swap_partner) \
				or (is_instance_valid(_follower) and _leader.swap_partner == _follower):
			_leader.swap_partner = null
	if is_instance_valid(_follower):
		if _follower.step_started.is_connected(_on_follower_step_started):
			_follower.step_started.disconnect(_on_follower_step_started)
		if _follower.step_finished.is_connected(_on_follower_step_finished):
			_follower.step_finished.disconnect(_on_follower_step_finished)
	_leader = null
	_follower = null
	reset()


func is_bound() -> bool:
	return is_instance_valid(_leader) and is_instance_valid(_follower)


## The bound leader mover, or null.
func get_leader() -> GridMover:
	return _leader if is_instance_valid(_leader) else null


## The bound follower mover, or null.
func get_follower() -> GridMover:
	return _follower if is_instance_valid(_follower) else null


## The trail cells not yet taken, oldest first (a copy).
func get_trail() -> Array[Vector2i]:
	return _trail.duplicate()


## Forgets the trail and any leader step in flight (call after either mover was set up on a new
## grid, e.g. a scene change).
func reset() -> void:
	_trail.clear()
	_in_flight.clear()
	_generation += 1
	_leader_from = NO_CELL


## The leader's cell for distances: its cell, or the cell it is leaving while mid-step.
func leader_anchor() -> Vector2i:
	if not is_instance_valid(_leader):
		return NO_CELL
	if _leader.is_moving() and _leader_from != NO_CELL:
		return _leader_from
	return _leader.cell


## True when the follower stands on the leader's grid (so it can follow).
func is_follower_placed() -> bool:
	return is_bound() and _follower.get_grid() != null and _follower.get_grid() == _leader.get_grid()


# --- Following ---------------------------------------------------------------------------------

## Re-evaluates now: snaps if beyond the leash, or if the trail is lost and bridge_lost_trail is
## off or finds no bridge_path() (a found path goes to the front of the trail, in order, and is
## walked like trail cells), else steps into the oldest trail cell when it can. Runs on every
## leader and follower step_finished; safe to call any time (does nothing while the follower is
## mid-step or not on the leader's grid).
func update() -> void:
	if not is_follower_placed() or _follower.is_moving():
		return
	_trail = clean_trail(_trail, _follower.cell)
	if needs_snap(_follower.cell, leader_anchor(), leash_max):
		place_near_leader()
		return
	if is_trail_lost(_trail, _follower.cell):
		var path: Array[Vector2i] = []
		if bridge_lost_trail:
			path = bridge_path(_leader.get_grid(), _follower.cell, _trail[0], _leader.cell,
					_follower.get_parent(), leash_max + 1, leader_anchor(), leash_max)
		if path.is_empty():
			place_near_leader()
			return
		path.append_array(_trail)
		_trail = path
	var target: Vector2i = trail_target(_trail, _follower.cell, _leader.cell)
	if target == NO_CELL:
		return
	_trail.remove_at(0)
	_stepping = true
	var started: bool = _follower.try_step(target - _follower.cell)
	_stepping = false
	if not started:
		_trail.push_front(target)  # held by someone else: face it, wait, retry later


## Puts the follower on the leader's grid on choose_nearby() around the leader's anchor, facing
## the leader, without animating (GridMover.place(), or setup() if the follower is on another
## grid or none). Clears the trail. Returns false (with a warning if no cell is free) when the
## pair is unbound, the leader has no grid, the follower is mid-step on this grid, or nothing is
## free; the follower then stays where it is.
func place_near_leader() -> bool:
	if not is_bound() or _leader.get_grid() == null:
		return false
	var grid: WorldGrid = _leader.get_grid()
	var anchor: Vector2i = leader_anchor()
	var cell: Vector2i = choose_nearby(grid, anchor, _leader.facing, excluded_cells, _follower.get_parent())
	if cell == NO_CELL:
		push_warning("TrailFollow: no free cell near the leader at %s; the follower stays put" % [anchor])
		return false
	var facing: Vector2i = anchor - cell if is_adjacent(anchor, cell) else _leader.facing
	if not facing in WorldGrid.DIRECTIONS_4:
		facing = Vector2i.DOWN
	var placed: bool = _follower.place(cell, facing) if _follower.get_grid() == grid \
			else _follower.setup(grid, cell, facing)
	if placed:
		_trail.clear()
	return placed


func _on_leader_step_started(from: Vector2i, to: Vector2i) -> void:
	_leader_from = from
	_in_flight.append({"from": from, "to": to, "gen": _generation})


func _on_leader_step_finished(cell: Vector2i) -> void:
	# A listener connected before us (a controller chaining its next step) may already have
	# started the leader's next step, so match the finished step by its target.
	var step: Dictionary = {}
	while not _in_flight.is_empty():
		var entry: Dictionary = _in_flight.pop_front()
		if entry["to"] == cell:
			step = entry
			break
	if not step.is_empty() and step["gen"] == _generation and is_follower_placed():
		_trail = record_step(_trail, _follower.cell, step["from"], step["to"])
	update()


func _on_follower_step_started(_from: Vector2i, _to: Vector2i) -> void:
	if not _stepping:
		# Not our step (a swap with the leader): the old trail no longer starts at the follower.
		_trail.clear()
		_generation += 1


func _on_follower_step_finished(_cell: Vector2i) -> void:
	update()
