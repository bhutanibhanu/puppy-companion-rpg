## T10: generic leader/follower trail-follow (pure decisions + in-tree following), the
## leader<->follower swap, the leash snap, spawn-adjacent placement, and the opt-in lost-trail
## bridge (puppy-m1 T1) and its path (F1). The puppy itself (color, leash from balance, surviving scene swaps
## through a fresh SceneRouter) is tested with the dog in tests/puppy/test_dog_controller.gd.
## Leaders are bare GridMovers driven by try_step. In-tree tests use tiny step times and wait
## with a time budget (_wait_until), so broken following fails instead of hanging the runner.
## Each test frees what it created.
extends "res://tests/test_case.gd"

const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## 12 x 8 cells, (0,0)..(11,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in list:
		out.append(c)
	return out


## A bare actor (Node2D + GridMover child), set up on `grid` at `cell` unless `cell` is NO_CELL.
func _actor(grid: WorldGrid, cell: Vector2i, facing: Vector2i = D, step_time: float = STEP,
		in_tree: bool = true) -> Node2D:
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = step_time
	actor.add_child(mover)
	if in_tree:
		_tree().root.add_child(actor)
	if cell != NO_CELL:
		assert_true(mover.setup(grid, cell, facing), "setup at %s" % [cell])
	return actor


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


## Waits (frames) until `cond` is true or WAIT_MS passes; runs `each_frame` every frame.
func _wait_until(cond: Callable, each_frame: Callable = Callable()) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		if each_frame.is_valid():
			each_frame.call()
	return cond.call()


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Records a problem whenever the two actors share a cell or the grid disagrees with a mover.
## Hooked to both movers' signals; call the returned Callable every frame as well.
func _watch(grid: WorldGrid, a: Node2D, b: Node2D, problems: Array[String]) -> Callable:
	var check := func() -> void:
		if not is_instance_valid(a) or not is_instance_valid(b):
			return
		var ca: Vector2i = _mover(a).cell
		var cb: Vector2i = _mover(b).cell
		if ca == cb:
			problems.append("both on %s" % [ca])
		if _mover(a).get_grid() == grid and grid.get_occupant(ca) != a:
			problems.append("grid lost %s at %s" % [a.name, ca])
		if _mover(b).get_grid() == grid and grid.get_occupant(cb) != b:
			problems.append("grid lost %s at %s" % [b.name, cb])
	for actor: Node2D in [a, b]:
		_mover(actor).step_started.connect(func(_f: Vector2i, _t: Vector2i) -> void: check.call())
		_mover(actor).step_finished.connect(func(_c: Vector2i) -> void: check.call())
	return check


## Chains `dirs` on the leader like a controller holding keys: the next step starts inside the
## leader's step_finished. Connect BEFORE binding the follower to get the controller's order.
## Returns the remaining queue (shared).
func _drive(leader: GridMover, dirs: Array[Vector2i]) -> Array[Vector2i]:
	var queue: Array[Vector2i] = dirs.duplicate()
	leader.step_finished.connect(func(_cell: Vector2i) -> void:
		if not queue.is_empty():
			leader.try_step(queue.pop_front()))
	return queue


## Records the `to` of every follower step and the `from` of every leader step.
func _record(leader: GridMover, follower: GridMover, left: Array[Vector2i], taken: Array[Vector2i]) -> void:
	leader.step_started.connect(func(from: Vector2i, _to: Vector2i) -> void: left.append(from))
	follower.step_started.connect(func(_from: Vector2i, to: Vector2i) -> void: taken.append(to))


func _settled(leader: GridMover, follower: GridMover, follow: TrailFollow, queue: Array = []) -> bool:
	return queue.is_empty() and not leader.is_moving() and not follower.is_moving() \
			and follow.get_trail().is_empty()


# --- Pure decisions ----------------------------------------------------------------------------

func test_record_step_appends_the_cell_the_leader_left() -> void:
	var trail: Array[Vector2i] = TrailFollow.record_step([] as Array[Vector2i], Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0))
	assert_eq(trail, _cells([Vector2i(1, 0)]))
	trail = TrailFollow.record_step(trail, Vector2i(0, 0), Vector2i(2, 0), Vector2i(2, 1))
	assert_eq(trail, _cells([Vector2i(1, 0), Vector2i(2, 0)]), "oldest first, turns included")


func test_record_step_cuts_the_loop_when_the_leader_steps_back_onto_its_trail() -> void:
	# follower (0,0) -> (1,0) -> (2,0) -> (2,1) -> leader (1,1)
	var trail: Array[Vector2i] = _cells([Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1)])
	assert_eq(TrailFollow.record_step(trail, Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)),
			[] as Array[Vector2i], "back onto the oldest trail cell: nothing left between them")
	assert_eq(TrailFollow.record_step(trail, Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 1)),
			_cells([Vector2i(1, 0), Vector2i(2, 0)]), "back onto a later cell: the loop is cut")


func test_record_step_onto_the_follower_cell_empties_the_trail() -> void:
	var trail: Array[Vector2i] = _cells([Vector2i(4, 4)])
	assert_eq(TrailFollow.record_step(trail, Vector2i(3, 3), Vector2i(3, 4), Vector2i(3, 3)), [] as Array[Vector2i])
	# A swap: the leader went (5,1) -> (4,1) and the follower (4,1) -> (5,1). `from` is the
	# follower's new cell, so it is dropped.
	assert_eq(TrailFollow.record_step([] as Array[Vector2i], Vector2i(5, 1), Vector2i(5, 1), Vector2i(4, 1)),
			[] as Array[Vector2i])


func test_clean_trail_drops_cells_up_to_the_follower() -> void:
	var trail: Array[Vector2i] = _cells([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)])
	assert_eq(TrailFollow.clean_trail(trail, Vector2i(2, 0)), _cells([Vector2i(3, 0)]))
	assert_eq(TrailFollow.clean_trail(trail, Vector2i(9, 9)), trail, "follower not on it: unchanged")
	assert_eq(TrailFollow.clean_trail(trail, Vector2i(3, 0)), [] as Array[Vector2i])


func test_trail_target_takes_the_oldest_adjacent_cell_never_the_leader() -> void:
	var trail: Array[Vector2i] = _cells([Vector2i(2, 0), Vector2i(3, 0)])
	assert_eq(TrailFollow.trail_target(trail, Vector2i(1, 0), Vector2i(4, 0)), Vector2i(2, 0), "oldest cell")
	assert_eq(TrailFollow.trail_target(trail, Vector2i(1, 0), Vector2i(2, 0)), NO_CELL,
			"the oldest trail cell is the leader's current cell: stay")
	assert_eq(TrailFollow.trail_target([] as Array[Vector2i], Vector2i(1, 0), Vector2i(2, 0)), NO_CELL, "no trail")
	assert_eq(TrailFollow.trail_target(trail, Vector2i(0, 5), Vector2i(4, 0)), NO_CELL, "not adjacent")
	assert_true(TrailFollow.is_trail_lost(trail, Vector2i(0, 5)), "a trail that doesn't start next to the follower is lost")
	assert_false(TrailFollow.is_trail_lost(trail, Vector2i(1, 0)))
	assert_false(TrailFollow.is_trail_lost([] as Array[Vector2i], Vector2i(0, 5)), "an empty trail isn't lost")


func test_leash_distance_is_manhattan() -> void:
	assert_eq(TrailFollow.distance(Vector2i(0, 0), Vector2i(1, 1)), 2, "a diagonal cell is two steps away")
	assert_false(TrailFollow.is_adjacent(Vector2i(0, 0), Vector2i(1, 1)))
	assert_false(TrailFollow.needs_snap(Vector2i(0, 0), Vector2i(1, 2), 3), "3 cells: within a leash of 3")
	assert_true(TrailFollow.needs_snap(Vector2i(0, 0), Vector2i(2, 2), 3), "4 cells: beyond a leash of 3")


func test_adjacent_order_prefers_behind_then_sides_then_front() -> void:
	var c := Vector2i(5, 5)
	assert_eq(TrailFollow.adjacent_order(c, R), _cells([Vector2i(4, 5), Vector2i(5, 4), Vector2i(5, 6), Vector2i(6, 5)]))
	assert_eq(TrailFollow.adjacent_order(c, D), _cells([Vector2i(5, 4), Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 6)]))
	assert_eq(TrailFollow.adjacent_order(c, Vector2i.ZERO), WorldGrid.neighbors4(c), "no facing: neighbors4 order")


func test_choose_adjacent_order_blocking_and_exclusions() -> void:
	var leader_cell := Vector2i(5, 5)
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var follower := Node2D.new()
	var other := Node2D.new()
	var none: Array[Vector2i] = []
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, R, none, follower), Vector2i(4, 5), "behind")
	grid.set_solid_cells(_cells([Vector2i(4, 5)]))
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, R, none, follower), Vector2i(5, 4), "behind solid: first side (up)")
	grid.occupy(other, Vector2i(5, 4))
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, R, none, follower), Vector2i(5, 6), "up occupied: the other side")
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, R, _cells([Vector2i(5, 6)]), follower), Vector2i(6, 5),
			"excluded (a door): in front")
	grid.occupy(follower, Vector2i(5, 6))
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, R, none, follower), Vector2i(5, 6), "the follower's own cell is free for it")
	grid.set_solid_cells(_cells([Vector2i(4, 5), Vector2i(6, 5)]))
	var stranger := Node2D.new()
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, R, _cells([Vector2i(5, 6)]), stranger), NO_CELL, "nothing free")
	# Never the leader's cell, even when every neighbor is out.
	var leader := Node2D.new()
	grid.occupy(leader, leader_cell)
	for facing: Vector2i in WorldGrid.DIRECTIONS_4:
		assert_true(TrailFollow.choose_nearby(grid, leader_cell, facing, none, leader) != leader_cell, "never the leader's cell")
	# Out of bounds behind: corner leader.
	var corner: WorldGrid = WorldGrid.from_cells(BOUNDS)
	assert_eq(TrailFollow.choose_adjacent(corner, Vector2i(0, 0), R, none, follower), Vector2i(0, 1), "out of bounds skipped")
	_free([follower, other, leader, stranger])


func test_choose_nearby_falls_back_to_two_steps_away() -> void:
	var leader_cell := Vector2i(5, 5)
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, WorldGrid.neighbors4(leader_cell))
	var follower := Node2D.new()
	assert_eq(TrailFollow.choose_adjacent(grid, leader_cell, D, [] as Array[Vector2i], follower), NO_CELL)
	assert_eq(TrailFollow.choose_nearby(grid, leader_cell, D, [] as Array[Vector2i], follower), Vector2i(5, 3),
			"two cells behind first")
	assert_eq(TrailFollow.choose_nearby(grid, leader_cell, D, _cells([Vector2i(5, 3), Vector2i(3, 5), Vector2i(7, 5), Vector2i(5, 7)]), follower),
			Vector2i(4, 4), "then the diagonals (up-left first)")
	follower.free()


func test_bridge_cell_reconnects_a_trail_two_steps_away() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var follower := Node2D.new()
	var other := Node2D.new()
	var leader_cell := Vector2i(6, 3)
	# Follower (4,2), trail head (5,3): candidates in neighbors4 order are (4,3) then (5,2).
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(5, 3), leader_cell, follower), Vector2i(4, 3),
			"first free candidate in neighbors4 order (down before right)")
	grid.occupy(other, Vector2i(4, 3))
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(5, 3), leader_cell, follower), Vector2i(5, 2),
			"first candidate occupied: the other one")
	grid.set_solid_cells(_cells([Vector2i(5, 2)]))
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(5, 3), leader_cell, follower), NO_CELL,
			"both candidates blocked: none")
	grid.set_solid_cells([] as Array[Vector2i])
	grid.vacate(other)
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(5, 3), Vector2i(4, 3), follower), Vector2i(5, 2),
			"the leader's cell is skipped even when the grid shows it free")
	grid.occupy(follower, Vector2i(4, 3))
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(5, 3), leader_cell, follower), Vector2i(4, 3),
			"blocked only for others: the follower's own occupancy doesn't block it")
	grid.vacate(follower)
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(6, 2), leader_cell, follower), Vector2i(5, 2),
			"straight line two away: the single cell between")
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(6, 3), Vector2i(9, 9), follower), NO_CELL,
			"three steps away: no single bridge")
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(4, 3), leader_cell, follower), NO_CELL,
			"head adjacent: nothing to bridge")
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(4, 2), Vector2i(4, 2), leader_cell, follower), NO_CELL,
			"head on the follower: nothing to bridge")
	assert_eq(TrailFollow.bridge_cell(grid, Vector2i(0, 0), Vector2i(1, 1), Vector2i(9, 9), follower), Vector2i(0, 1),
			"out-of-bounds neighbors are never candidates")
	_free([follower, other])


func test_bridge_path_walks_straight_and_respects_max_steps() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var follower := Node2D.new()
	var far := Vector2i(9, 9)
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(2, 3), Vector2i(5, 3), far, follower, 4),
			_cells([Vector2i(3, 3), Vector2i(4, 3)]), "straight: the cells up to the one next to the head, head excluded")
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(2, 3), Vector2i(5, 3), far, follower, 2),
			_cells([Vector2i(3, 3), Vector2i(4, 3)]), "exactly max_steps cells is allowed")
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(2, 3), Vector2i(5, 3), far, follower, 1),
			[] as Array[Vector2i], "longer than max_steps: none")
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(2, 3), Vector2i(3, 3), far, follower, 4),
			[] as Array[Vector2i], "head adjacent: nothing to bridge")
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(2, 3), Vector2i(2, 3), far, follower, 4),
			[] as Array[Vector2i], "head on the follower: nothing to bridge")
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(0, 0), Vector2i(5, 5), far, follower, 4),
			[] as Array[Vector2i], "too far for max_steps: none")
	follower.free()


func test_bridge_path_goes_around_walls_the_leader_and_other_actors() -> void:
	var follower := Node2D.new()
	var other := Node2D.new()
	var far := Vector2i(9, 9)
	var from := Vector2i(2, 3)
	var head := Vector2i(4, 3)
	var over: Array[Vector2i] = _cells([Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)])
	var under: Array[Vector2i] = _cells([Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)])
	var walled: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(3, 3)]))
	assert_eq(TrailFollow.bridge_cell(walled, from, head, far, follower), NO_CELL, "no single bridge cell here")
	assert_eq(TrailFollow.bridge_path(walled, from, head, far, follower, 4), over,
			"around the wall, over it first (neighbors4 order: up before down)")
	assert_eq(TrailFollow.bridge_path(walled, from, head, far, follower, 2), [] as Array[Vector2i],
			"the way around is 3 cells: none within 2")
	var walled_over: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(3, 3), Vector2i(3, 2)]))
	assert_eq(TrailFollow.bridge_path(walled_over, from, head, far, follower, 4), under, "over blocked: under")
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	assert_eq(TrailFollow.bridge_path(grid, from, head, Vector2i(3, 3), follower, 4), over,
			"the leader's cell is never on the path, even when the grid shows it free")
	assert_true(grid.occupy(other, Vector2i(3, 2)))
	assert_eq(TrailFollow.bridge_path(grid, from, head, Vector2i(3, 3), follower, 4), under,
			"a cell held by another actor is avoided")
	grid.vacate(other)
	assert_true(grid.occupy(follower, Vector2i(3, 2)))
	assert_eq(TrailFollow.bridge_path(grid, from, head, Vector2i(3, 3), follower, 4), over,
			"the follower's own occupancy doesn't block it")
	grid.vacate(follower)
	_free([follower, other])


func test_bridge_path_none_when_boxed_in() -> void:
	var follower := Node2D.new()
	var far := Vector2i(9, 9)
	var boxed: WorldGrid = WorldGrid.from_cells(BOUNDS, WorldGrid.neighbors4(Vector2i(2, 3)))
	assert_eq(TrailFollow.bridge_path(boxed, Vector2i(2, 3), Vector2i(4, 3), far, follower, 10),
			[] as Array[Vector2i], "every neighbor of the follower blocked: none")
	var sealed: WorldGrid = WorldGrid.from_cells(BOUNDS, WorldGrid.neighbors4(Vector2i(8, 3)))
	assert_eq(TrailFollow.bridge_path(sealed, Vector2i(6, 3), Vector2i(8, 3), far, follower, 10),
			[] as Array[Vector2i], "every neighbor of the head blocked: none")
	assert_eq(TrailFollow.bridge_path(null, Vector2i(2, 3), Vector2i(4, 3), far, follower, 4),
			[] as Array[Vector2i], "no grid: none")
	follower.free()


func test_bridge_path_stays_within_the_leash_when_given_one() -> void:
	var follower := Node2D.new()
	# A wall between the follower (3,3) and the head (5,3), the leader one step past the head.
	var walled: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(4, 3)]))
	var leader_cell := Vector2i(6, 3)
	assert_eq(TrailFollow.bridge_path(walled, Vector2i(3, 3), Vector2i(5, 3), leader_cell, follower, 4),
			_cells([Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2)]), "no leash: around the wall")
	assert_eq(TrailFollow.bridge_path(walled, Vector2i(3, 3), Vector2i(5, 3), leader_cell, follower, 4,
			leader_cell, 3), [] as Array[Vector2i], "every way around leaves the leash (3) at once: none")
	# The leader walked one step toward a follower: the way around it stays within the leash.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var toward := Vector2i(4, 3)
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(3, 3), Vector2i(5, 3), toward, follower, 4, toward, 3),
			_cells([Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2)]), "two cells off: around the leader")
	assert_eq(TrailFollow.bridge_path(grid, Vector2i(2, 3), Vector2i(5, 3), toward, follower, 4, toward, 3),
			_cells([Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2)]), "three cells off: around the leader")
	follower.free()


func test_bridge_path_first_cell_is_bridge_cell_two_steps_away() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var follower := Node2D.new()
	var other := Node2D.new()
	# [follower cell, head, leader cell, cell held by another actor or NO_CELL]
	var cases: Array = [
		[Vector2i(4, 2), Vector2i(5, 3), Vector2i(6, 3), NO_CELL],
		[Vector2i(4, 2), Vector2i(5, 3), Vector2i(6, 3), Vector2i(4, 3)],
		[Vector2i(4, 2), Vector2i(5, 3), Vector2i(4, 3), NO_CELL],
		[Vector2i(4, 2), Vector2i(6, 2), Vector2i(9, 9), NO_CELL],
		[Vector2i(5, 5), Vector2i(5, 3), Vector2i(5, 2), NO_CELL],
		[Vector2i(5, 5), Vector2i(3, 5), Vector2i(2, 5), NO_CELL],
		[Vector2i(5, 5), Vector2i(6, 4), Vector2i(7, 4), NO_CELL],
		[Vector2i(5, 5), Vector2i(4, 6), Vector2i(4, 7), Vector2i(5, 6)],
		[Vector2i(0, 0), Vector2i(1, 1), Vector2i(9, 9), NO_CELL],
	]
	for c: Array in cases:
		if c[3] != NO_CELL:
			assert_true(grid.occupy(other, c[3]))
		var single: Vector2i = TrailFollow.bridge_cell(grid, c[0], c[1], c[2], follower)
		assert_true(single != NO_CELL, "case %s has a bridge cell" % [c])
		assert_eq(TrailFollow.bridge_path(grid, c[0], c[1], c[2], follower, 4), _cells([single]),
				"case %s: the path is the bridge cell" % [c])
		assert_eq(TrailFollow.bridge_path(grid, c[0], c[1], c[2], follower, 4, c[1], 3), _cells([single]),
				"case %s: with a leash (anchored on the head) too" % [c])
		if c[3] != NO_CELL:
			grid.vacate(other)
	_free([follower, other])


func test_bridge_path_is_deterministic() -> void:
	var follower := Node2D.new()
	var walls: Array[Vector2i] = _cells([Vector2i(5, 2), Vector2i(5, 3), Vector2i(5, 4), Vector2i(3, 5)])
	var first: Array[Vector2i] = TrailFollow.bridge_path(WorldGrid.from_cells(BOUNDS, walls), Vector2i(3, 3),
			Vector2i(7, 3), Vector2i(8, 3), follower, 8)
	assert_false(first.is_empty(), "a way around exists")
	assert_true(TrailFollow.is_adjacent(first[first.size() - 1], Vector2i(7, 3)), "ends next to the head")
	var at := Vector2i(3, 3)
	for cell: Vector2i in first:
		assert_true(TrailFollow.is_adjacent(at, cell), "every step is one cell")
		at = cell
	for i: int in 5:
		assert_eq(TrailFollow.bridge_path(WorldGrid.from_cells(BOUNDS, walls), Vector2i(3, 3),
				Vector2i(7, 3), Vector2i(8, 3), follower, 8), first, "same inputs, same path (run %d)" % i)
	follower.free()


func test_trail_follow_is_generic() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/puppy/trail_follow.gd")
	assert_false(source.is_empty(), "source readable")
	for word: String in ["player", "gamestate", "input"]:
		if word == "input":
			assert_false(source.contains("Input."), "reads no input")
		else:
			assert_false(source.to_lower().contains(word), "trail_follow.gd never mentions %s" % word)


func test_bind_sets_and_unbind_clears_the_swap_partner() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(3, 3), R, STEP, false)
	var follower: Node2D = _actor(grid, Vector2i(2, 3), D, STEP, false)
	var follow: TrailFollow = TrailFollow.new()
	assert_false(follow.bind(_mover(leader), _mover(leader)), "a mover can't follow itself")
	assert_true(follow.bind(_mover(leader), _mover(follower)))
	assert_true(follow.is_bound())
	assert_true(_mover(leader).swap_partner == _mover(follower), "the follower is the leader's swap partner")
	assert_eq(_mover(follower).swap_partner, null, "the follower never swaps into its leader")
	follow.unbind()
	assert_false(follow.is_bound())
	assert_eq(_mover(leader).swap_partner, null)
	assert_false(_mover(leader).step_finished.get_connections().size() > 0, "disconnected")
	_free([leader, follower])


# --- Following in the tree ---------------------------------------------------------------------

func test_bare_leader_with_turns_is_followed_along_its_trail() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(3, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(2, 3))
	leader.name = "Leader"
	follower.name = "Follower"
	# Chained like a held key: the next step starts inside step_finished, before the follower reacts.
	var queue: Array[Vector2i] = _drive(_mover(leader), _cells([R, D, D, L, L, U]))
	var follow: TrailFollow = TrailFollow.new()
	assert_true(follow.bind(_mover(leader), _mover(follower)))
	var left: Array[Vector2i] = []
	var taken: Array[Vector2i] = []
	_record(_mover(leader), _mover(follower), left, taken)
	var problems: Array[String] = []
	var check: Callable = _watch(grid, leader, follower, problems)
	assert_true(_mover(leader).try_step(R), "first step")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow, queue), check),
			"leader done and follower caught up")
	# Leader: (3,3) R (4,3) R (5,3) D (5,4) D (5,5) L (4,5) L (3,5) U (3,4)
	assert_eq(_mover(leader).cell, Vector2i(3, 4))
	assert_eq(left, _cells([Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(5, 4), Vector2i(5, 5), Vector2i(4, 5), Vector2i(3, 5)]))
	assert_eq(taken, left, "the follower stepped into exactly the cells the leader left, in order")
	assert_eq(_mover(follower).cell, Vector2i(3, 5), "ends on the cell the leader left last, next to it")
	assert_eq(_mover(follower).facing, L, "faces its last movement direction")
	assert_eq(problems, [] as Array[String], "never on the leader's cell, grid always consistent")
	follow.unbind()
	_free([leader, follower])


func test_follower_never_enters_the_leader_cell_when_the_leader_turns_back() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(3, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(2, 3), R)
	# Right, then straight back: the cell the leader left becomes its cell again.
	var queue: Array[Vector2i] = _drive(_mover(leader), _cells([L]))
	var follow: TrailFollow = TrailFollow.new()
	follow.bind(_mover(leader), _mover(follower))
	var left: Array[Vector2i] = []
	var taken: Array[Vector2i] = []
	_record(_mover(leader), _mover(follower), left, taken)
	var problems: Array[String] = []
	var check: Callable = _watch(grid, leader, follower, problems)
	assert_true(_mover(leader).try_step(R))
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow, queue), check))
	assert_eq(_mover(leader).cell, Vector2i(3, 3), "leader back where it started")
	assert_eq(taken, [] as Array[Vector2i], "the trail cell was the leader's cell again: the follower stayed")
	assert_eq(_mover(follower).cell, Vector2i(2, 3))
	assert_eq(problems, [] as Array[String])
	follow.unbind()
	_free([leader, follower])


func test_trail_cell_held_by_another_actor_waits_without_pushing_then_retries() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(3, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(2, 3), D)
	var blocker := Node2D.new()
	var follow: TrailFollow = TrailFollow.new()
	follow.bind(_mover(leader), _mover(follower))
	# Someone steps into the trail cell the moment the leader leaves it.
	_mover(leader).step_started.connect(func(from: Vector2i, _to: Vector2i) -> void:
		grid.occupy(blocker, from), CONNECT_ONE_SHOT)
	assert_true(_mover(leader).try_step(R))
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
	await _frames(2)
	assert_eq(_mover(follower).cell, Vector2i(2, 3), "blocked: stayed")
	assert_eq(_mover(follower).facing, R, "turned to face the trail cell")
	assert_eq(grid.get_occupant(Vector2i(3, 3)), blocker, "the other actor was not pushed")
	assert_eq(follow.get_trail(), _cells([Vector2i(3, 3)]), "the trail cell is kept")
	grid.vacate(blocker)
	assert_true(_mover(leader).try_step(R), "next leader step")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow)))
	assert_eq(_mover(follower).cell, Vector2i(4, 3), "retried on the next leader step and caught up")
	follow.unbind()
	blocker.free()
	_free([leader, follower])


func test_leash_snaps_next_to_the_leader_skipping_excluded_cells() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(3, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(2, 3), D)
	var blocker := Node2D.new()
	var follow: TrailFollow = TrailFollow.new()
	follow.leash_max = 2
	follow.bind(_mover(leader), _mover(follower))
	_mover(leader).step_started.connect(func(from: Vector2i, _to: Vector2i) -> void:
		grid.occupy(blocker, from), CONNECT_ONE_SHOT)  # the follower is stuck behind it
	for i: int in 2:
		assert_true(_mover(leader).try_step(R), "leader step %d" % i)
		assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
		await _frames(1)
	# Leader (5,3), follower still (2,3): 3 > leash 2, snapped behind the leader.
	assert_eq(_mover(follower).cell, Vector2i(4, 3), "snapped to the cell behind the leader")
	assert_eq(_mover(follower).facing, R, "facing the leader")
	assert_eq(grid.get_occupant(Vector2i(3, 3)), blocker, "the blocker stays")
	assert_eq(grid.get_occupant(Vector2i(4, 3)), follower)
	assert_eq(follow.get_trail(), [] as Array[Vector2i], "snap clears the trail")

	# Again, with the cell behind excluded (a door): the first side (up), then it follows on.
	var lagging: Node2D = _actor(grid, Vector2i(0, 0), D)
	follow.bind(_mover(leader), _mover(lagging))
	follow.leash_max = 2
	follow.excluded_cells = _cells([Vector2i(5, 3)])
	assert_true(_mover(leader).try_step(R), "leader to (6,3)")
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
	await _frames(1)
	assert_eq(_mover(lagging).cell, Vector2i(6, 2), "behind excluded: snapped to the side (up)")
	assert_eq(_mover(lagging).facing, D, "facing the leader")
	assert_true(_mover(leader).try_step(R), "leader to (7,3)")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(lagging), follow)))
	assert_eq(_mover(lagging).cell, Vector2i(6, 3), "then follows the trail from there")
	follow.unbind()
	grid.vacate(blocker)
	blocker.free()
	_free([leader, follower, lagging])


func test_place_near_leader_spawns_beside_it_with_blocked_neighbors() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(5, 4)]))
	var leader: Node2D = _actor(grid, Vector2i(5, 5), D, STEP, false)
	var other: Node2D = _actor(grid, Vector2i(4, 5), D, STEP, false)
	var follower: Node2D = _actor(grid, NO_CELL, D, STEP, false)
	var follow: TrailFollow = TrailFollow.new()
	follow.bind(_mover(leader), _mover(follower))
	follow.excluded_cells = _cells([Vector2i(6, 5)])  # a door
	assert_false(follow.is_follower_placed(), "not on the leader's grid yet")
	# Behind (5,4) solid, left side occupied, right side a door: in front.
	assert_true(follow.place_near_leader())
	assert_true(_mover(follower).get_grid() == grid, "set up on the leader's grid")
	assert_eq(_mover(follower).cell, Vector2i(5, 6))
	assert_eq(_mover(follower).facing, U, "facing the leader")
	assert_eq(grid.get_occupant(Vector2i(5, 6)), follower)
	assert_eq(grid.get_occupant(Vector2i(4, 5)), other, "nobody displaced")
	# Every adjacent cell taken: two cells behind.
	var front: Node2D = _actor(grid, NO_CELL, D, STEP, false)
	follow.bind(_mover(leader), _mover(front))
	follow.excluded_cells = _cells([Vector2i(6, 5)])
	assert_true(follow.place_near_leader())
	assert_eq(_mover(front).cell, Vector2i(5, 3), "ring 2 fallback, behind first")
	# Nothing free at all: a warning, the follower stays where it is.
	var boxed: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 1, 1))
	var lone: Node2D = _actor(boxed, Vector2i(0, 0), D, STEP, false)
	var stray: Node2D = _actor(grid, Vector2i(0, 0), D, STEP, false)
	follow.bind(_mover(lone), _mover(stray))
	assert_false(follow.place_near_leader(), "no free cell")  # warns by design
	assert_true(_mover(stray).get_grid() == grid, "stayed on its own grid")
	assert_eq(_mover(stray).cell, Vector2i(0, 0))
	follow.unbind()
	_free([leader, other, follower, front, lone, stray])


func test_rebinding_after_the_leader_is_set_up_on_a_new_grid() -> void:
	var old_grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var new_grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(old_grid, Vector2i(3, 3), R)
	var follower: Node2D = _actor(old_grid, Vector2i(2, 3))
	var follow: TrailFollow = TrailFollow.new()
	follow.bind(_mover(leader), _mover(follower))
	assert_true(_mover(leader).setup(new_grid, Vector2i(8, 2), L), "leader moves to another grid")
	assert_false(follow.is_follower_placed(), "follower still on the old grid")
	follow.update()  # nothing to do, nothing breaks
	assert_true(follow.bind(_mover(leader), _mover(follower)), "re-bind")
	assert_true(follow.place_near_leader())
	assert_true(_mover(follower).get_grid() == new_grid)
	assert_false(old_grid.has_actor(follower), "left the old grid")
	assert_eq(_mover(follower).cell, Vector2i(9, 2), "behind the leader (facing left)")
	assert_true(_mover(leader).try_step(D))
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow)))
	assert_eq(_mover(follower).cell, Vector2i(8, 2), "follows on the new grid")
	follow.unbind()
	_free([leader, follower])


func test_slower_follower_keeps_the_whole_trail_and_catches_up() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(2, 2), R)
	var follower: Node2D = _actor(grid, Vector2i(1, 2), D, STEP * 3.0)
	var queue: Array[Vector2i] = _drive(_mover(leader), _cells([R, R, D, D, R]))
	var follow: TrailFollow = TrailFollow.new()
	follow.leash_max = 20  # no snap: the trail alone must carry it
	follow.bind(_mover(leader), _mover(follower))
	var left: Array[Vector2i] = []
	var taken: Array[Vector2i] = []
	_record(_mover(leader), _mover(follower), left, taken)
	var problems: Array[String] = []
	var check: Callable = _watch(grid, leader, follower, problems)
	var lagged: Array[bool] = [false]
	_mover(leader).step_finished.connect(func(_c: Vector2i) -> void:
		if _mover(follower).is_moving():
			lagged[0] = true)
	assert_true(_mover(leader).try_step(R))
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow, queue), check))
	assert_true(lagged[0], "the leader finished steps while the follower was still moving")
	assert_eq(left.size(), 6)
	assert_eq(taken, left, "no trail cell dropped")
	assert_true(TrailFollow.is_adjacent(_mover(follower).cell, _mover(leader).cell), "caught up next to the leader")
	assert_eq(problems, [] as Array[String])
	follow.unbind()
	_free([leader, follower])


func test_very_slow_follower_snaps_back_when_beyond_the_leash() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(1, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(0, 3), D, STEP * 12.0)
	var queue: Array[Vector2i] = _drive(_mover(leader), _cells([R, R, R, R, R]))
	var follow: TrailFollow = TrailFollow.new()
	follow.leash_max = 2
	follow.bind(_mover(leader), _mover(follower))
	var jumps: Array[int] = [0]
	var last: Array[Vector2i] = [_mover(follower).cell]
	var problems: Array[String] = []
	var check: Callable = _watch(grid, leader, follower, problems)
	var each := func() -> void:
		check.call()
		if TrailFollow.distance(last[0], _mover(follower).cell) > 1:
			jumps[0] += 1
		last[0] = _mover(follower).cell
	assert_true(_mover(leader).try_step(R))
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow, queue), each))
	assert_eq(_mover(leader).cell, Vector2i(7, 3))
	assert_true(jumps[0] >= 1, "snapped (a jump of more than one cell)")
	assert_eq(_mover(follower).cell, Vector2i(6, 3), "ends right behind the leader")
	assert_eq(problems, [] as Array[String])
	follow.unbind()
	_free([leader, follower])


# --- Bridging a lost trail (opt-in bridge_lost_trail) -------------------------------------------

## Leader still on (5,3) facing right, follower beside it on (4,3), then a step up to (4,2) that
## TrailFollow did not start (a sniff). Returns [leader, follower, follow, leader steps queue].
func _sniffed_pair(grid: WorldGrid, bridge: bool, leash: int, leader_dirs: Array[Vector2i]) -> Array:
	var leader: Node2D = _actor(grid, Vector2i(5, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(4, 3), R)
	leader.name = "Leader"
	follower.name = "Follower"
	var queue: Array[Vector2i] = _drive(_mover(leader), leader_dirs)
	var follow: TrailFollow = TrailFollow.new()
	follow.leash_max = leash
	follow.bridge_lost_trail = bridge
	assert_true(follow.bind(_mover(leader), _mover(follower)))
	assert_true(_mover(follower).try_step(U), "the sniff step")
	assert_true(await _wait_until(func() -> bool: return not _mover(follower).is_moving()))
	await _frames(1)
	assert_eq(_mover(follower).cell, Vector2i(4, 2), "sniffed one tile off its spot")
	assert_eq(follow.get_trail(), [] as Array[Vector2i], "a step TrailFollow didn't start clears the trail")
	return [leader, follower, follow, queue]


## Records every follower step as [from, to].
func _record_steps(follower: GridMover, steps: Array) -> void:
	follower.step_started.connect(func(from: Vector2i, to: Vector2i) -> void: steps.append([from, to]))


func test_bridge_default_is_off() -> void:
	assert_false(TrailFollow.new().bridge_lost_trail, "opt-in: off by default")


func test_bridge_walks_a_sniffing_follower_back_onto_the_trail() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _sniffed_pair(grid, true, TrailFollow.DEFAULT_LEASH_MAX, _cells([R]))
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	var follow: TrailFollow = parts[2]
	var queue: Array[Vector2i] = parts[3]
	var steps: Array = []
	_record_steps(_mover(follower), steps)
	var problems: Array[String] = []
	var check: Callable = _watch(grid, leader, follower, problems)
	var jumps: Array[int] = [0]
	var last: Array[Vector2i] = [_mover(follower).cell]
	var each := func() -> void:
		check.call()
		if TrailFollow.distance(last[0], _mover(follower).cell) > 1:
			jumps[0] += 1
		last[0] = _mover(follower).cell
	assert_true(_mover(leader).try_step(R), "leader walks away")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow, queue), each))
	# Leader (5,3) -> (6,3) -> (7,3). Trail (5,3), (6,3); the bridge (4,3) is next to (4,2) and (5,3).
	assert_eq(_mover(leader).cell, Vector2i(7, 3))
	assert_eq(steps, [[Vector2i(4, 2), Vector2i(4, 3)], [Vector2i(4, 3), Vector2i(5, 3)], [Vector2i(5, 3), Vector2i(6, 3)]],
			"down through the bridge cell, then along the trail, each step from where the last ended")
	assert_eq(_mover(follower).cell, Vector2i(6, 3), "ends right behind the leader")
	assert_eq(jumps[0], 0, "never placed (no jump of more than one cell)")
	assert_eq(problems, [] as Array[String])
	follow.unbind()
	_free([leader, follower])


func test_bridge_off_snaps_a_sniffing_follower_as_before() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _sniffed_pair(grid, false, TrailFollow.DEFAULT_LEASH_MAX, [] as Array[Vector2i])
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	var follow: TrailFollow = parts[2]
	var steps: Array = []
	_record_steps(_mover(follower), steps)
	assert_true(_mover(leader).try_step(R), "leader to (6,3)")
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
	await _frames(1)
	assert_eq(_mover(follower).cell, Vector2i(5, 3), "lost trail: placed behind the leader")
	assert_eq(steps, [], "placed, not stepped")
	assert_eq(follow.get_trail(), [] as Array[Vector2i], "the snap clears the trail")
	assert_true(_mover(leader).try_step(R), "leader to (7,3)")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow)))
	assert_eq(steps, [[Vector2i(5, 3), Vector2i(6, 3)]], "then follows the trail from there")
	follow.unbind()
	_free([leader, follower])


func test_bridge_on_still_snaps_without_a_free_bridge_or_beyond_the_leash() -> void:
	# Both bridge candidates taken: snaps.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _sniffed_pair(grid, true, TrailFollow.DEFAULT_LEASH_MAX, [] as Array[Vector2i])
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	var follow: TrailFollow = parts[2]
	var blockers: Array = [Node2D.new(), Node2D.new()]
	assert_true(grid.occupy(blockers[0], Vector2i(4, 3)))
	assert_true(grid.occupy(blockers[1], Vector2i(5, 2)))
	var steps: Array = []
	_record_steps(_mover(follower), steps)
	assert_true(_mover(leader).try_step(R), "leader to (6,3)")
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
	await _frames(1)
	assert_eq(_mover(follower).cell, Vector2i(5, 3), "no bridge: placed behind the leader")
	assert_eq(steps, [], "placed, not stepped")
	follow.unbind()
	for b: Node2D in blockers:
		grid.vacate(b)
	_free([leader, follower])
	_free(blockers)

	# Beyond the leash (2): snaps although a bridge is free.
	var grid2: WorldGrid = WorldGrid.from_cells(BOUNDS)
	parts = await _sniffed_pair(grid2, true, 2, [] as Array[Vector2i])
	leader = parts[0]
	follower = parts[1]
	follow = parts[2]
	steps = []
	_record_steps(_mover(follower), steps)
	assert_true(_mover(leader).try_step(R), "leader to (6,3): 3 from the follower")
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
	await _frames(1)
	assert_eq(_mover(follower).cell, Vector2i(5, 3), "beyond the leash: placed behind the leader")
	assert_eq(steps, [], "placed, not stepped")
	follow.unbind()
	_free([leader, follower])


## Leader still on (5,3) facing right, follower bound beside it on (4,3), then put on `cell` with
## place() (TrailFollow didn't start it), bridge on, leash `leash`. `leader_dirs` chain on the
## leader's step_finished before the follower reacts (connected before bind, like a controller).
## Returns [leader, follower, follow, leader steps queue].
func _placed_pair(grid: WorldGrid, cell: Vector2i, leader_dirs: Array[Vector2i],
		leash: int = TrailFollow.DEFAULT_LEASH_MAX) -> Array:
	var leader: Node2D = _actor(grid, Vector2i(5, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(4, 3), R)
	leader.name = "Leader"
	follower.name = "Follower"
	var queue: Array[Vector2i] = _drive(_mover(leader), leader_dirs)
	var follow: TrailFollow = TrailFollow.new()
	follow.leash_max = leash
	follow.bridge_lost_trail = true
	assert_true(follow.bind(_mover(leader), _mover(follower)))
	assert_true(_mover(follower).place(cell), "moved off to %s" % [cell])
	follow.update()  # nothing to do: no trail yet, within the leash
	assert_eq(_mover(follower).cell, cell, "still where it was put")
	return [leader, follower, follow, queue]


## Records every follower step as [from, to] and returns a per-frame check that adds a problem
## for a cell change no step explains (a place()), a step that doesn't start where the last
## ended, or a step that isn't one cell.
func _walk_watch(follower: GridMover, steps: Array, problems: Array[String]) -> Callable:
	var last: Array[Vector2i] = [follower.cell]
	follower.step_started.connect(func(from: Vector2i, to: Vector2i) -> void:
		if from != last[0]:
			problems.append("jumped from %s to %s" % [last[0], from])
		if not TrailFollow.is_adjacent(from, to):
			problems.append("step %s -> %s is not one cell" % [from, to])
		steps.append([from, to])
		last[0] = to)
	return func() -> void:
		if follower.cell != last[0]:
			problems.append("placed from %s on %s" % [last[0], follower.cell])
			last[0] = follower.cell


## Runs a _placed_pair scenario: the leader takes `first`, then `more` chained; the follower must
## walk (never placed). Returns [leader, follower, follow, steps].
func _bridge_walk(cell: Vector2i, first: Vector2i, more: Array[Vector2i]) -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _placed_pair(grid, cell, more)
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	var follow: TrailFollow = parts[2]
	var queue: Array[Vector2i] = parts[3]
	var steps: Array = []
	var problems: Array[String] = []
	var watch: Callable = _walk_watch(_mover(follower), steps, problems)
	var check: Callable = _watch(grid, leader, follower, problems)
	var each := func() -> void:
		watch.call()
		check.call()
	assert_true(_mover(leader).try_step(first), "leader starts walking")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow, queue), each),
			"settled in time")
	watch.call()
	assert_eq(problems, [] as Array[String], "walked one cell at a time, never placed, grid consistent")
	assert_eq(follower.position, WorldGrid.cell_to_world(_mover(follower).cell), "at rest on its cell")
	return [leader, follower, follow, steps]


func test_bridge_path_walks_back_when_the_leader_walks_toward_a_follower_three_away() -> void:
	# Follower (2,3), leader (5,3) -> (4,3). Trail (5,3); the way there goes around the leader.
	var parts: Array = await _bridge_walk(Vector2i(2, 3), L, [] as Array[Vector2i])
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	assert_eq(_mover(leader).cell, Vector2i(4, 3))
	assert_eq(parts[3], [[Vector2i(2, 3), Vector2i(2, 2)], [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(3, 2), Vector2i(4, 2)],
			[Vector2i(4, 2), Vector2i(5, 2)], [Vector2i(5, 2), Vector2i(5, 3)]], "around the leader, then onto the trail")
	assert_eq(_mover(follower).cell, Vector2i(5, 3), "ends on the trail, behind the leader (it faces left)")
	(parts[2] as TrailFollow).unbind()
	_free([leader, follower])


func test_bridge_path_walks_back_when_the_leader_takes_two_steps_toward_it() -> void:
	# Follower (2,3), leader (5,3) -> (4,3) -> (3,3). At the first step the leader is already
	# heading into (3,3) and (4,3) is free: the path ends there, the trail's newest cell next.
	var parts: Array = await _bridge_walk(Vector2i(2, 3), L, _cells([L]))
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	assert_eq(_mover(leader).cell, Vector2i(3, 3))
	assert_eq(parts[3], [[Vector2i(2, 3), Vector2i(2, 2)], [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(3, 2), Vector2i(4, 2)],
			[Vector2i(4, 2), Vector2i(4, 3)]], "around the leader to the cell it left last")
	assert_eq(_mover(follower).cell, Vector2i(4, 3), "ends behind the leader")
	(parts[2] as TrailFollow).unbind()
	_free([leader, follower])


func test_bridge_path_walks_back_when_the_leader_walks_away_from_a_follower_two_away() -> void:
	# Follower (5,1) two above the leader (5,3), leader -> (6,3) -> (7,3).
	var parts: Array = await _bridge_walk(Vector2i(5, 1), R, _cells([R]))
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	assert_eq(_mover(leader).cell, Vector2i(7, 3))
	assert_eq(parts[3], [[Vector2i(5, 1), Vector2i(5, 2)], [Vector2i(5, 2), Vector2i(5, 3)], [Vector2i(5, 3), Vector2i(6, 3)]],
			"down to the trail, then along it")
	assert_eq(_mover(follower).cell, Vector2i(6, 3), "ends right behind the leader")
	(parts[2] as TrailFollow).unbind()
	_free([leader, follower])


func test_bridge_path_still_snaps_when_the_leader_walks_a_follower_beyond_the_leash() -> void:
	# Follower (2,3), three from the leader (5,3), which walks away to (6,3): 4 > leash 3.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _placed_pair(grid, Vector2i(2, 3), [] as Array[Vector2i])
	var leader: Node2D = parts[0]
	var follower: Node2D = parts[1]
	var follow: TrailFollow = parts[2]
	var steps: Array = []
	_record_steps(_mover(follower), steps)
	assert_true(_mover(leader).try_step(R), "leader to (6,3)")
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()))
	await _frames(1)
	assert_eq(_mover(follower).cell, Vector2i(5, 3), "beyond the leash: placed behind the leader")
	assert_eq(steps, [], "placed, not stepped")
	follow.unbind()
	_free([leader, follower])


# --- Swap: the leader is never trapped by its own follower --------------------------------------

func test_leader_reverses_past_its_follower_in_a_one_wide_corridor() -> void:
	var walls: Array[Vector2i] = []
	for x: int in 12:
		walls.append(Vector2i(x, 0))
		walls.append(Vector2i(x, 2))
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 3), walls)
	var leader: Node2D = _actor(grid, Vector2i(5, 1), R)
	var follower: Node2D = _actor(grid, Vector2i(4, 1), R)
	leader.name = "Leader"
	follower.name = "Follower"
	var follow: TrailFollow = TrailFollow.new()
	follow.bind(_mover(leader), _mover(follower))
	var problems: Array[String] = []
	var check: Callable = _watch(grid, leader, follower, problems)

	assert_true(_mover(leader).try_step(L), "the leader steps into its follower's cell")
	assert_eq(_mover(leader).cell, Vector2i(4, 1), "leader took the follower's cell")
	assert_eq(_mover(follower).cell, Vector2i(5, 1), "follower took the leader's cell")
	assert_eq(grid.get_occupant(Vector2i(4, 1)), leader, "grid swapped at once")
	assert_eq(grid.get_occupant(Vector2i(5, 1)), follower)
	assert_true(_mover(leader).is_moving() and _mover(follower).is_moving(), "both tween")
	assert_eq(_mover(leader).facing, L)
	assert_eq(_mover(follower).facing, R, "the follower faces where it goes")
	assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow), check))
	assert_eq(_mover(follower).cell, Vector2i(5, 1), "the follower ends on the leader's old cell")
	assert_eq(follower.position, WorldGrid.cell_to_world(Vector2i(5, 1)))
	assert_eq(leader.position, WorldGrid.cell_to_world(Vector2i(4, 1)))

	# It keeps following the other way.
	for i: int in 2:
		assert_true(_mover(leader).try_step(L), "walk on %d" % i)
		assert_true(await _wait_until(func() -> bool: return _settled(_mover(leader), _mover(follower), follow), check))
	assert_eq(_mover(leader).cell, Vector2i(2, 1))
	assert_eq(_mover(follower).cell, Vector2i(3, 1), "following again")

	# An unrelated actor in the corridor still blocks.
	var other: Node2D = _actor(grid, Vector2i(1, 1), D)
	assert_false(_mover(leader).try_step(L), "someone else: blocked")
	assert_eq(_mover(leader).cell, Vector2i(2, 1))
	assert_eq(grid.get_occupant(Vector2i(1, 1)), other, "not displaced")
	assert_eq(_mover(other).cell, Vector2i(1, 1))
	assert_eq(problems, [] as Array[String], "never two actors on one cell, grid always consistent")
	follow.unbind()
	assert_false(_mover(leader).try_step(R), "unbound: the follower blocks like anyone else")
	assert_eq(_mover(follower).cell, Vector2i(3, 1))
	_free([leader, follower, other])


func test_swap_needs_an_idle_partner() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(5, 3), R)
	var follower: Node2D = _actor(grid, Vector2i(4, 2), R)
	var follow: TrailFollow = TrailFollow.new()
	follow.bind(_mover(leader), _mover(follower))
	assert_false(_mover(leader).can_swap_into(Vector2i(4, 3)), "not the partner's cell")
	assert_false(_mover(follower).can_swap_into(Vector2i(5, 3)), "the follower has no partner")
	assert_true(_mover(follower).try_step(D), "follower heads into (4,3)")
	assert_false(_mover(leader).can_swap_into(Vector2i(4, 3)), "partner mid-step: no swap")
	assert_false(_mover(leader).try_step(L), "a moving partner blocks like anyone else")
	assert_eq(_mover(leader).cell, Vector2i(5, 3))
	assert_eq(_mover(leader).facing, L, "only turned")
	assert_true(await _wait_until(func() -> bool: return not _mover(follower).is_moving()))
	assert_true(_mover(leader).can_swap_into(Vector2i(4, 3)), "idle partner: swap allowed")
	follow.unbind()
	_free([leader, follower])

