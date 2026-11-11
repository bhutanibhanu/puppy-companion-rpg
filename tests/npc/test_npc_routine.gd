## npc-m1 T3: NpcRoutine part 1, the pure routine FSM: route walking, waits and ambient
## activities, blocked retry / re-plan / skip, unreachable waypoints, no step while moving,
## determinism. A FakeMover stands in for GridMover on a WorldGrid.from_cells grid: it applies a
## step at once (or keeps "moving" for step_ticks ticks), refuses steps into solid, out-of-bounds
## or "occupied" cells (it only turns, like GridMover), and reports step_result. No nodes, timers
## or awaits.
extends "res://tests/test_case.gd"

const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const IDLE: int = NpcRoutine.State.IDLE
const MOVING: int = NpcRoutine.State.MOVING_TO_WAYPOINT
const AMBIENT: int = NpcRoutine.State.AMBIENT_ACTIVITY
const RETRY: Dictionary = {"blocked_retry_s": 0.5, "blocked_retries": 4}
const OPEN: Rect2i = Rect2i(0, 0, 10, 8)
## 7 x 3: three lanes y = 0..2.
const LANES: Rect2i = Rect2i(0, 0, 7, 3)
const DT: float = 0.25


## A stand-in for GridMover driven by the routine's actions.
class FakeMover:
	var grid: WorldGrid
	var cell: Vector2i
	var facing: Vector2i = Vector2i.DOWN
	var occupied: Array[Vector2i] = []
	## Ticks a started step keeps reporting moving (0 = the step is done by the next tick).
	var step_ticks: int = 0
	var moving_left: int = 0
	## Every cell entered, in order (the start cell first).
	var visited: Array[Vector2i] = []
	## The target cell of every step action, in order, started or not.
	var attempts: Array[Vector2i] = []
	## Contract violations seen (bad action shapes, a step while moving, ...).
	var bad: Array[String] = []

	func _init(g: WorldGrid, start: Vector2i) -> void:
		grid = g
		cell = start
		visited.append(start)

	func ctx() -> Dictionary:
		return {"cell": cell, "moving": moving_left > 0, "facing": facing}

	func apply(actions: Array[Dictionary], routine: RefCounted) -> void:
		if actions.size() > 1:
			bad.append("more than one action in a tick: %s" % [actions])
		for action: Dictionary in actions:
			if action.size() != 1 or not (action.has("step") or action.has("face")):
				bad.append("unknown action %s" % [action])
				continue
			var dir: Variant = action.values()[0]
			if not dir is Vector2i or not dir in WorldGrid.DIRECTIONS_4:
				bad.append("not a unit direction: %s" % [action])
				continue
			if action.has("face"):
				facing = dir
				continue
			if moving_left > 0:
				bad.append("step while moving: %s" % [action])
			var target: Vector2i = cell + dir
			attempts.append(target)
			facing = dir
			if not grid.in_bounds(target) or grid.is_solid(target) or target in occupied:
				routine.step_result(false)
				continue
			cell = target
			visited.append(target)
			moving_left = step_ticks
			routine.step_result(true)

	func advance() -> void:
		if moving_left > 0:
			moving_left -= 1


func _wp(cell: Vector2i, wait_s: float = 0.0, activity: String = "idle", face: String = "") -> Dictionary:
	return {"cell": cell, "wait_s": wait_s, "activity": activity, "face": face}


func _routine(waypoints: Array[Dictionary], grid: WorldGrid, routine: Dictionary = RETRY,
		avoid: Array[Vector2i] = [], start_index: int = 0) -> NpcRoutine:
	var r: NpcRoutine = NpcRoutine.new()
	assert_true(r.setup(waypoints, routine, grid, avoid, start_index), "setup ok")
	return r


## Runs `ticks` ticks of `dt`. Each log entry: tick i, the ctx it saw, the actions, and the
## state / index / phase after the tick.
func _run(r: NpcRoutine, m: FakeMover, ticks: int, dt: float = DT) -> Array[Dictionary]:
	var log: Array[Dictionary] = []
	for i in ticks:
		var ctx: Dictionary = m.ctx()
		var actions: Array[Dictionary] = r.tick(dt, ctx)
		log.append({"i": i, "cell": ctx["cell"], "moving": ctx["moving"], "actions": actions.duplicate(true),
				"state": r.get_state(), "index": r.get_waypoint_index(), "phase": r.get_phase()})
		m.apply(actions, r)
		m.advance()
	return log


func _states(log: Array[Dictionary]) -> Array[int]:
	var out: Array[int] = []
	for e: Dictionary in log:
		out.append(e["state"])
	return out


func _actions(log: Array[Dictionary]) -> Array:
	var out: Array = []
	for e: Dictionary in log:
		out.append(e["actions"])
	return out


func _count(cells: Array[Vector2i], cell: Vector2i) -> int:
	return cells.count(cell)


func _assert_single_cell_moves(m: FakeMover) -> void:
	for i in range(1, m.visited.size()):
		assert_eq(WorldGrid.manhattan(m.visited[i - 1], m.visited[i]), 1,
				"move %s -> %s is one cell" % [m.visited[i - 1], m.visited[i]])


## Positions in `log` (tick numbers, when the log starts at tick 0) whose step action targeted
## `target` (the cell before the tick plus the step).
func _ticks_of_step_into(log: Array[Dictionary], target: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for i in log.size():
		for action: Dictionary in log[i]["actions"]:
			if action.has("step") and log[i]["cell"] + action["step"] == target:
				out.append(i)
	return out


# --- Setup -------------------------------------------------------------------------------------

func test_setup_rejects_invalid_input_and_stays_inert() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = NpcRoutine.new()
	var none: Array[Dictionary] = []
	assert_false(r.setup(none, RETRY, grid), "no waypoints")
	var no_cell: Array[Dictionary] = [_wp(Vector2i(1, 1)), {"wait_s": 1.0}]
	assert_false(r.setup(no_cell, RETRY, grid), "a waypoint without a cell")
	var ok: Array[Dictionary] = [_wp(Vector2i(1, 1)), _wp(Vector2i(3, 1))]
	assert_false(r.setup(ok, RETRY, null), "no grid")
	assert_false(r.setup(ok, RETRY, grid, [], 2), "start index out of range")
	assert_eq(r.tick(DT, {"cell": Vector2i(0, 0), "moving": false}), [] as Array[Dictionary], "inert")
	assert_eq(r.get_current_target(), NpcRoutine.NO_CELL)
	assert_eq(r.get_state(), IDLE)


func test_setup_fills_routine_defaults() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(1, 1)), _wp(Vector2i(3, 1))] as Array[Dictionary], grid, {})
	assert_eq(r.get_routine()["blocked_retries"], 4)
	assert_eq(r.get_routine()["blocked_retry_s"], 0.5)
	assert_eq(r.get_state(), IDLE)
	assert_eq(r.get_phase(), NpcRoutine.Phase.START)
	assert_eq(r.get_waypoint_index(), 0)


# --- Movement and waits ------------------------------------------------------------------------

func test_idle_away_from_the_waypoint_emits_one_step_and_reports_moving() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(3, 1)), _wp(Vector2i(1, 1))] as Array[Dictionary], grid)
	var actions: Array[Dictionary] = r.tick(DT, {"cell": Vector2i(1, 1), "moving": false, "facing": Vector2i.DOWN})
	assert_eq(actions, [{"step": Vector2i.RIGHT}] as Array[Dictionary])
	assert_eq(r.get_state(), MOVING)
	assert_eq(r.get_current_target(), Vector2i(3, 1))
	assert_eq(r.get_planned_path(), [Vector2i(2, 1), Vector2i(3, 1)] as Array[Vector2i])


func test_full_loop_over_a_three_waypoint_route_wraps_to_index_zero() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var a := Vector2i(1, 1)
	var b := Vector2i(4, 1)
	var c := Vector2i(4, 3)
	var route: Array[Dictionary] = [_wp(a, 0.5), _wp(b, 0.5, "sit", "down"), _wp(c, 1.0, "look_around")]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, a)
	var log: Array[Dictionary] = _run(r, m, 40)
	assert_eq(_states(log.slice(0, 10)) as Array[int],
			[IDLE, IDLE, MOVING, MOVING, MOVING, AMBIENT, AMBIENT, MOVING, MOVING, AMBIENT] as Array[int],
			"first ten ticks")
	# Arrivals: the first tick, and every tick that leaves MOVING.
	var arrivals: Array = []
	for i in log.size():
		var e: Dictionary = log[i]
		if e["state"] != MOVING and (i == 0 or log[i - 1]["state"] == MOVING):
			arrivals.append([e["index"], e["cell"]])
	assert_true(arrivals.size() >= 4, "at least four arrivals in 40 ticks")
	assert_eq(arrivals.slice(0, 4), [[0, a], [1, b], [2, c], [0, a]], "visits 0, 1, 2 and wraps to 0")
	_assert_single_cell_moves(m)
	assert_eq(m.bad, [] as Array[String])


func test_activity_waits_wait_s_then_advances() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 1.0, "stand", "left"), _wp(Vector2i(2, 1))]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	var log: Array[Dictionary] = _run(r, m, 7)
	assert_eq(_states(log) as Array[int], [AMBIENT, AMBIENT, AMBIENT, AMBIENT, MOVING, IDLE, MOVING] as Array[int])
	assert_eq(_actions(log), [
		[{"face": Vector2i.LEFT}], [], [], [],
		[{"step": Vector2i.RIGHT}],
		[],  # arrived at the wait_s 0 waypoint
		[{"step": Vector2i.LEFT}],  # wait 0: advance (wrap to 0) on the next tick
	])
	assert_eq(log[4]["index"], 1)
	assert_eq(log[6]["index"], 0, "wrapped")


func test_idle_waypoint_reports_idle_for_wait_s() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 0.5), _wp(Vector2i(1, 3))]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	var log: Array[Dictionary] = _run(r, m, 3)
	assert_eq(_states(log) as Array[int], [IDLE, IDLE, MOVING] as Array[int])
	assert_eq(_actions(log), [[], [], [{"step": Vector2i.DOWN}]])
	assert_eq(r.get_phase(), NpcRoutine.Phase.WALK)


func test_wait_left_counts_down_from_the_tick_after_arrival() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 1.0, "sit"), _wp(Vector2i(1, 3))]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	_run(r, m, 1)
	assert_eq(r.get_wait_left(), 1.0, "arrival tick does not count")
	_run(r, m, 2)
	assert_eq(r.get_wait_left(), 0.5)
	assert_eq(r.get_state(), AMBIENT)


func test_sit_and_stand_face_the_waypoint_face_once() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	for activity: String in ["sit", "stand"]:
		var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 0.75, activity, "up"), _wp(Vector2i(1, 3))]
		var r: NpcRoutine = _routine(route, grid)
		var m := FakeMover.new(grid, Vector2i(1, 1))
		var log: Array[Dictionary] = _run(r, m, 3)
		assert_eq(_actions(log), [[{"face": Vector2i.UP}], [], []], activity)
		assert_eq(m.facing, Vector2i.UP, activity)
		assert_eq(_states(log) as Array[int], [AMBIENT, AMBIENT, AMBIENT] as Array[int], activity)
	# No face given: no face action, still AMBIENT.
	var plain: NpcRoutine = _routine([_wp(Vector2i(1, 1), 0.5, "stand"), _wp(Vector2i(1, 3))] as Array[Dictionary], grid)
	assert_eq(plain.tick(DT, {"cell": Vector2i(1, 1), "moving": false}), [] as Array[Dictionary])
	assert_eq(plain.get_state(), AMBIENT)


func test_look_around_turns_through_the_fixed_sequence() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 1.0, "look_around"), _wp(Vector2i(2, 1))]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	var log: Array[Dictionary] = _run(r, m, 5)
	assert_eq(_actions(log), [
		[{"face": Vector2i.LEFT}],
		[{"face": Vector2i.UP}],
		[{"face": Vector2i.RIGHT}],
		[{"face": Vector2i.DOWN}],
		[{"step": Vector2i.RIGHT}],
	], "one turn per quarter of wait_s, then on")
	assert_eq(_states(log) as Array[int], [AMBIENT, AMBIENT, AMBIENT, AMBIENT, MOVING] as Array[int])


func test_look_around_sequence_with_small_ticks() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 1.0, "look_around"), _wp(Vector2i(2, 1))]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	var log: Array[Dictionary] = _run(r, m, 11, 0.1)
	var faces: Array[Vector2i] = []
	var face_ticks: Array[int] = []
	var first_step: int = -1
	for e: Dictionary in log:
		for action: Dictionary in e["actions"]:
			if action.has("face"):
				faces.append(action["face"])
				face_ticks.append(e["i"])
			elif first_step < 0:
				first_step = e["i"]
	assert_eq(faces, NpcRoutine.LOOK_AROUND_SEQUENCE)
	assert_eq(face_ticks, [0, 3, 5, 8] as Array[int], "turns at 0, >= 0.25, >= 0.5, >= 0.75 s")
	assert_eq(first_step, 10, "leaves after 1.0 s")


# --- While moving ------------------------------------------------------------------------------

func test_no_step_while_moving() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(4, 1)), _wp(Vector2i(1, 1))] as Array[Dictionary], grid)
	assert_eq(r.tick(DT, {"cell": Vector2i(1, 1), "moving": true}), [] as Array[Dictionary], "moving at start")
	assert_eq(r.get_state(), IDLE)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	m.step_ticks = 2
	var log: Array[Dictionary] = _run(r, m, 30)
	var steps: int = 0
	for e: Dictionary in log:
		if e["moving"]:
			assert_eq(e["actions"], [] as Array[Dictionary], "tick %d moving" % e["i"])
		for action: Dictionary in e["actions"]:
			if action.has("step"):
				steps += 1
	assert_true(steps >= 6, "it walked both legs")
	assert_eq(m.bad, [] as Array[String])
	_assert_single_cell_moves(m)


func test_displaced_npc_replans_from_its_new_cell() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(5, 1)), _wp(Vector2i(0, 0))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	_run(r, m, 1)
	assert_eq(m.cell, Vector2i(2, 1))
	m.cell = Vector2i(2, 3)  # displaced (e.g. re-placed after a re-entry)
	var log: Array[Dictionary] = _run(r, m, 1)
	assert_eq(log[0]["actions"], [{"step": Vector2i.UP}] as Array[Dictionary])
	assert_eq(r.get_planned_path()[0], Vector2i(2, 2))
	assert_false(r.has_replanned(), "a displacement re-plan isn't the blocked re-plan")


# --- Blocked steps -----------------------------------------------------------------------------

## LANES grid, route (6,1) then (0,0), start (0,1). (3,1) and (3,0) are occupied, so the first
## path is blocked at (3,1) and the re-planned path (via (2,0), (3,0)) at (3,0).
func _blocked_scenario() -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(LANES)
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 0))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [Vector2i(3, 1), Vector2i(3, 0)] as Array[Vector2i]
	return [r, m]


func test_blocked_retry_replan_then_skip() -> void:
	var s: Array = _blocked_scenario()
	var r: NpcRoutine = s[0]
	var m: FakeMover = s[1]
	var log: Array[Dictionary] = _run(r, m, 9)
	# t0, t1 step on; t2, t4, t6, t8 hit (3,1), each failure waiting 0.5 s (2 ticks).
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 1)), [2, 4, 6, 8] as Array[int])
	assert_eq(r.get_failure_count(), 4)
	assert_true(r.is_waiting_to_retry())
	assert_false(r.has_replanned())
	assert_eq(r.get_state(), MOVING, "still en route while waiting")
	log.append_array(_run(r, m, 1))  # t9: waiting
	assert_eq(log[9]["actions"], [] as Array[Dictionary])
	log.append_array(_run(r, m, 1))  # t10: re-plan once, avoiding (3,1)
	assert_eq(log[10]["actions"], [{"step": Vector2i.UP}] as Array[Dictionary])
	assert_true(r.has_replanned())
	assert_eq(r.get_leg_avoid(), [Vector2i(3, 1)] as Array[Vector2i])
	assert_eq(r.get_failure_count(), 0, "the successful step reset the failures")
	log.append_array(_run(r, m, 9))  # t11..t19
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 0)), [11, 13, 15, 17] as Array[int])
	assert_eq(log[18]["actions"], [] as Array[Dictionary])
	# t19: the new path failed blocked_retries times too: skip to waypoint 1.
	assert_eq(log[19]["actions"], [{"step": Vector2i.LEFT}] as Array[Dictionary])
	assert_eq(log[19]["index"], 1)
	assert_false(r.has_replanned(), "a new leg")
	assert_eq(r.get_leg_avoid(), [] as Array[Vector2i])
	log.append_array(_run(r, m, 2))  # t20 step, t21 arrive at (0,0)
	assert_eq(m.cell, Vector2i(0, 0))
	assert_eq(log[21]["state"], IDLE)
	assert_eq(m.attempts, [
		Vector2i(1, 1), Vector2i(2, 1),
		Vector2i(3, 1), Vector2i(3, 1), Vector2i(3, 1), Vector2i(3, 1),
		Vector2i(2, 0),
		Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0), Vector2i(3, 0),
		Vector2i(1, 0), Vector2i(0, 0),
	] as Array[Vector2i])
	for cell: Vector2i in m.occupied:
		assert_false(cell in m.visited, "never entered blocking cell %s" % [cell])
	_assert_single_cell_moves(m)
	assert_eq(m.bad, [] as Array[String])


func test_replan_without_a_path_skips_the_waypoint() -> void:
	# A one-lane corridor (y = 0 and y = 2 solid): avoiding the blocker leaves no path.
	var solid: Array[Vector2i] = []
	for x in range(0, 7):
		solid.append(Vector2i(x, 0))
		solid.append(Vector2i(x, 2))
	var grid: WorldGrid = WorldGrid.from_cells(LANES, solid)
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 1))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [Vector2i(3, 1)] as Array[Vector2i]
	var log: Array[Dictionary] = _run(r, m, 11)
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 1)), [2, 4, 6, 8] as Array[int])
	assert_eq(log[10]["actions"], [{"step": Vector2i.LEFT}] as Array[Dictionary], "skipped to (0,1)")
	assert_eq(log[10]["index"], 1)
	assert_eq(_count(m.attempts, Vector2i(3, 1)), 4)
	assert_false(Vector2i(3, 1) in m.visited)
	assert_eq(m.bad, [] as Array[String])


func test_blocked_then_freed_resumes_the_same_step() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(LANES)
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 1))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [Vector2i(3, 1)] as Array[Vector2i]
	_run(r, m, 5)  # fails at t2 and t4
	assert_eq(r.get_failure_count(), 2)
	m.occupied.clear()  # the blocker walks away
	var log: Array[Dictionary] = _run(r, m, 2)  # t5 wait, t6 retry succeeds
	assert_eq(_actions(log), [[], [{"step": Vector2i.RIGHT}]])
	assert_eq(m.cell, Vector2i(3, 1))
	assert_eq(r.get_failure_count(), 0)
	assert_false(r.has_replanned())


# --- Unreachable waypoints ---------------------------------------------------------------------

func test_unreachable_waypoint_is_skipped_after_blocked_retry_s() -> void:
	var pocket := Vector2i(8, 6)
	var walls: Array[Vector2i] = [Vector2i(7, 6), Vector2i(9, 6), Vector2i(8, 5), Vector2i(8, 7)]
	var grid: WorldGrid = WorldGrid.from_cells(OPEN, walls)
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1)), _wp(pocket), _wp(Vector2i(3, 1))]
	var r: NpcRoutine = _routine(route, grid)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	var log: Array[Dictionary] = _run(r, m, 4)
	assert_eq(_states(log) as Array[int], [IDLE, IDLE, IDLE, MOVING] as Array[int])
	assert_eq(_actions(log), [[], [], [], [{"step": Vector2i.RIGHT}]])
	var indices: Array[int] = []
	for e: Dictionary in log:
		indices.append(e["index"])
	assert_eq(indices, [0, 1, 1, 2] as Array[int], "arrive 0, stuck on 1 for 0.5 s, skip to 2")
	assert_eq(log[1]["phase"], NpcRoutine.Phase.STUCK)


func test_fully_unreachable_route_stays_idle_without_stepping() -> void:
	var start := Vector2i(1, 1)
	var walls: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]
	var grid: WorldGrid = WorldGrid.from_cells(OPEN, walls)
	var r: NpcRoutine = _routine([_wp(Vector2i(5, 5)), _wp(Vector2i(6, 6))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, start)
	var log: Array[Dictionary] = _run(r, m, 200)
	var indices: Array[int] = []
	for e: Dictionary in log:
		assert_eq(e["actions"], [] as Array[Dictionary], "tick %d" % e["i"])
		assert_eq(e["state"], IDLE, "tick %d" % e["i"])
		if e["i"] < 6:
			indices.append(e["index"])
	assert_eq(indices, [0, 0, 1, 1, 0, 0] as Array[int], "re-checks the next waypoint every 0.5 s")
	assert_eq(m.cell, start)
	assert_eq(m.attempts, [] as Array[Vector2i])
	# A huge dt still does at most one skip per tick (no loop inside a tick).
	var before: int = r.get_waypoint_index()
	assert_eq(r.tick(1000.0, m.ctx()), [] as Array[Dictionary])
	assert_eq(r.get_waypoint_index(), (before + 1) % 2)


# --- Determinism -------------------------------------------------------------------------------

func test_same_inputs_give_the_same_outputs() -> void:
	var first: Array = _blocked_scenario()
	var second: Array = _blocked_scenario()
	var log_a: Array[Dictionary] = _run(first[0], first[1], 60)
	var log_b: Array[Dictionary] = _run(second[0], second[1], 60)
	assert_eq(log_a, log_b)
	assert_eq((first[1] as FakeMover).attempts, (second[1] as FakeMover).attempts)
	assert_eq((first[1] as FakeMover).visited, (second[1] as FakeMover).visited)
	assert_true(log_a.size() == 60 and (first[1] as FakeMover).attempts.size() > 10, "non-trivial run")
