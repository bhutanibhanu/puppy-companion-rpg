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
## The default blocked tuning (A-016): retry every 0.5 s, re-plan after 2 failed attempts in a row
## (the first one plus one retry), up to 2 re-plans per leg.
const RETRY: Dictionary = {"blocked_retry_s": 0.5, "blocked_retries": 2, "blocked_replans": 2}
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
	## The player's cell fed to the routine (NO_CELL = none). It also blocks steps.
	var player: Vector2i = WorldGrid.NO_CELL
	## Fed to the routine as ctx.interacting.
	var interacting: bool = false
	## Ticks applied so far (advance() counts them).
	var now: int = 0
	## Every bubble action as [tick, text].
	var bubbles: Array = []
	## Every action key seen.
	var keys_seen: Dictionary = {}

	func _init(g: WorldGrid, start: Vector2i) -> void:
		grid = g
		cell = start
		visited.append(start)

	func ctx() -> Dictionary:
		return {"cell": cell, "moving": moving_left > 0, "facing": facing, "player_cell": player,
				"interacting": interacting}

	func apply(actions: Array[Dictionary], routine: RefCounted) -> void:
		var moves: int = 0
		var bubble_count: int = 0
		for action: Dictionary in actions:
			for key: Variant in action:
				keys_seen[key] = true
			if action.size() == 1 and action.has("bubble"):
				bubble_count += 1
				if not action["bubble"] is String or (action["bubble"] as String).is_empty():
					bad.append("bad bubble %s" % [action])
				if interacting or moving_left > 0:
					bad.append("bubble while interacting or moving: %s" % [action])
				bubbles.append([now, action["bubble"]])
				continue
			moves += 1
			if action.size() != 1 or not (action.has("step") or action.has("face")):
				bad.append("unknown action %s" % [action])
				continue
			if action.has("step") and interacting:
				bad.append("step while interacting: %s" % [action])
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
			if not grid.in_bounds(target) or grid.is_solid(target) or target in occupied or target == player:
				routine.step_result(false)
				continue
			cell = target
			visited.append(target)
			moving_left = step_ticks
			routine.step_result(true)
		if moves > 1 or bubble_count > 1:
			bad.append("too many actions in a tick: %s" % [actions])

	func advance() -> void:
		now += 1
		if moving_left > 0:
			moving_left -= 1


func _wp(cell: Vector2i, wait_s: float = 0.0, activity: String = "idle", face: String = "") -> Dictionary:
	return {"cell": cell, "wait_s": wait_s, "activity": activity, "face": face}


func _routine(waypoints: Array[Dictionary], grid: WorldGrid, routine: Dictionary = RETRY,
		avoid: Array[Vector2i] = [], start_index: int = 0, bubble: String = "") -> NpcRoutine:
	var r: NpcRoutine = NpcRoutine.new()
	assert_true(r.setup(waypoints, routine, grid, avoid, start_index, bubble), "setup ok")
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
	assert_eq(r.get_routine()["blocked_retries"], 2)
	assert_eq(r.get_routine()["blocked_replans"], 2)
	assert_eq(r.get_routine()["blocked_retry_s"], 0.5)
	assert_eq(r.get_routine(), NpcRoutine.NpcDB.ROUTINE_DEFAULTS)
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
	assert_false(r.has_replanned(), "a displacement re-plan isn't a blocked re-plan")
	assert_eq(r.get_replan_count(), 0)


# --- Blocked steps -----------------------------------------------------------------------------

## LANES grid, route (6,1) then (0,0), start (0,1). The whole x = 3 column is occupied (a wall
## of actors), so the first path is blocked at (3,1), the first re-planned path (via (2,0)) at
## (3,0), and the second (avoiding both, via (2,2)) at (3,2). With both re-plans used she skips.
func _blocked_scenario() -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(LANES)
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 0))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [Vector2i(3, 1), Vector2i(3, 0), Vector2i(3, 2)] as Array[Vector2i]
	return [r, m]


func test_blocked_retry_replan_then_skip() -> void:
	var s: Array = _blocked_scenario()
	var r: NpcRoutine = s[0]
	var m: FakeMover = s[1]
	var log: Array[Dictionary] = _run(r, m, 5)
	# t0, t1 step on; t2, t4 hit (3,1), each failure waiting 0.5 s (2 ticks).
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 1)), [2, 4] as Array[int])
	assert_eq(r.get_failure_count(), 2)
	assert_true(r.is_waiting_to_retry())
	assert_false(r.has_replanned())
	assert_eq(r.get_state(), MOVING, "still en route while waiting")
	log.append_array(_run(r, m, 1))  # t5: waiting
	assert_eq(log[5]["actions"], [] as Array[Dictionary])
	log.append_array(_run(r, m, 1))  # t6: re-plan 1, avoiding (3,1)
	assert_eq(log[6]["actions"], [{"step": Vector2i.UP}] as Array[Dictionary])
	assert_eq(r.get_replan_count(), 1)
	assert_true(r.has_replanned())
	assert_eq(r.get_leg_avoid(), [Vector2i(3, 1)] as Array[Vector2i])
	assert_eq(r.get_failure_count(), 0, "the successful step reset the failures")
	log.append_array(_run(r, m, 5))  # t7..t11
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 0)), [7, 9] as Array[int])
	assert_eq(log[10]["actions"], [] as Array[Dictionary])
	# t11: re-plan 2, avoiding both blockers seen on this leg: down and round via (3,2).
	assert_eq(log[11]["actions"], [{"step": Vector2i.DOWN}] as Array[Dictionary])
	assert_eq(r.get_replan_count(), 2)
	assert_eq(r.get_leg_avoid(), [Vector2i(3, 1), Vector2i(3, 0)] as Array[Vector2i])
	assert_eq(r.get_planned_path(), [Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2),
			Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1)] as Array[Vector2i])
	log.append_array(_run(r, m, 6))  # t12..t17
	assert_eq(log[12]["actions"], [{"step": Vector2i.DOWN}] as Array[Dictionary])
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 2)), [13, 15] as Array[int])
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 1)), [2, 4] as Array[int], "no return to (3,1)")
	assert_eq(log[16]["actions"], [] as Array[Dictionary])
	# t17: both re-plans used and the retries failed again: skip to waypoint 1.
	assert_eq(log[17]["actions"], [{"step": Vector2i.UP}] as Array[Dictionary])
	assert_eq(log[17]["index"], 1)
	assert_eq(r.get_replan_count(), 0, "a new leg")
	assert_false(r.has_replanned())
	assert_eq(r.get_leg_avoid(), [] as Array[Vector2i])
	log.append_array(_run(r, m, 4))  # t18..t20 step, t21 arrive at (0,0)
	assert_eq(m.cell, Vector2i(0, 0))
	assert_eq(log[21]["state"], IDLE)
	assert_eq(log[21]["index"], 1)
	assert_eq(m.attempts, [
		Vector2i(1, 1), Vector2i(2, 1),
		Vector2i(3, 1), Vector2i(3, 1),
		Vector2i(2, 0),
		Vector2i(3, 0), Vector2i(3, 0),
		Vector2i(2, 1), Vector2i(2, 2),
		Vector2i(3, 2), Vector2i(3, 2),
		Vector2i(2, 1), Vector2i(2, 0), Vector2i(1, 0), Vector2i(0, 0),
	] as Array[Vector2i])
	for cell: Vector2i in m.occupied:
		assert_false(cell in m.visited, "never entered blocking cell %s" % [cell])
	_assert_single_cell_moves(m)
	assert_eq(m.bad, [] as Array[String])


## The T9 visual-check case: re-plan 1 goes around a first blocker (the player at (3,1), who
## stays), then a second blocker (the puppy) stops on the new path at (4,1). Re-plan 2 goes
## around it and she reaches the waypoint without skipping.
func test_second_blocker_on_the_new_path_is_walked_around() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(LANES)
	var target := Vector2i(6, 1)
	var first := Vector2i(3, 1)
	var second := Vector2i(4, 1)
	var r: NpcRoutine = _routine([_wp(target), _wp(Vector2i(0, 0))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [first] as Array[Vector2i]
	var log: Array[Dictionary] = _run(r, m, 7)  # t0..t6
	assert_eq(_ticks_of_step_into(log, first), [2, 4] as Array[int])
	assert_eq(r.get_replan_count(), 1, "t6: re-plan 1")
	assert_eq(r.get_planned_path(), [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), second,
			Vector2i(5, 1), target] as Array[Vector2i])
	m.occupied.append(second)  # the puppy stops on the new path
	log.append_array(_run(r, m, 2))  # t7, t8 step on along y = 0
	assert_eq(m.cell, Vector2i(4, 0))
	assert_eq(r.get_replan_count(), 1, "successful steps keep the leg's re-plan count")
	assert_eq(r.get_failure_count(), 0)
	log.append_array(_run(r, m, 5))  # t9..t13
	assert_eq(_ticks_of_step_into(log, second), [9, 11] as Array[int])
	# t13: re-plan 2, avoiding the player and the puppy.
	assert_eq(log[13]["actions"], [{"step": Vector2i.RIGHT}] as Array[Dictionary])
	assert_eq(r.get_replan_count(), 2)
	assert_eq(r.get_leg_avoid(), [first, second] as Array[Vector2i])
	assert_eq(r.get_planned_path(), [Vector2i(5, 0), Vector2i(5, 1), target] as Array[Vector2i])
	log.append_array(_run(r, m, 3))  # t14, t15 step, t16 arrive
	assert_eq(m.cell, target)
	assert_eq(log[16]["state"], IDLE, "arrived (wait 0)")
	for e: Dictionary in log:
		assert_eq(e["index"], 0, "tick %d: never skipped" % e["i"])
	assert_eq(m.attempts, [
		Vector2i(1, 1), Vector2i(2, 1), first, first,
		Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), second, second,
		Vector2i(5, 0), Vector2i(5, 1), target,
	] as Array[Vector2i])
	assert_false(first in m.visited, "never entered the first blocker's cell")
	assert_false(second in m.visited, "never entered the second blocker's cell")
	_assert_single_cell_moves(m)
	assert_eq(m.bad, [] as Array[String])


## No back-and-forth: the first blocker (3,1) stays put, and after re-plan 1 a second one stops
## at (3,0) on the new path. Re-plan 2 avoids both, so it goes round below via (3,2) and never
## back through (3,1). She arrives without skipping.
func test_replan_never_routes_back_through_an_earlier_blocker() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(LANES)
	var target := Vector2i(6, 1)
	var first := Vector2i(3, 1)
	var second := Vector2i(3, 0)
	var r: NpcRoutine = _routine([_wp(target), _wp(Vector2i(0, 0))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [first] as Array[Vector2i]
	var log: Array[Dictionary] = _run(r, m, 7)  # t0..t6, re-plan 1 at t6
	assert_eq(r.get_replan_count(), 1)
	assert_eq(m.cell, Vector2i(2, 0))
	m.occupied.append(second)  # the first blocker stays, a second one appears
	log.append_array(_run(r, m, 5))  # t7..t11
	assert_eq(_ticks_of_step_into(log, second), [7, 9] as Array[int])
	assert_eq(r.get_replan_count(), 2, "t11: re-plan 2")
	assert_eq(r.get_leg_avoid(), [first, second] as Array[Vector2i])
	var replanned: Array[Vector2i] = r.get_planned_path()
	assert_eq(replanned, [Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2),
			Vector2i(4, 1), Vector2i(5, 1), target] as Array[Vector2i])
	assert_false(first in replanned, "re-plan 2 avoids the first blocker's cell")
	assert_false(second in replanned)
	log.append_array(_run(r, m, 7))  # t12..t17 walk round, t18 arrive
	assert_eq(m.cell, target)
	assert_eq(log[18]["state"], IDLE, "arrived (wait 0)")
	for e: Dictionary in log:
		assert_eq(e["index"], 0, "tick %d: never skipped" % e["i"])
	assert_eq(_ticks_of_step_into(log, first), [2, 4] as Array[int], "never tried (3,1) again")
	assert_eq(_count(m.attempts, first), 2)
	assert_false(first in m.visited)
	assert_false(second in m.visited)
	_assert_single_cell_moves(m)
	assert_eq(m.bad, [] as Array[String])


## Runs a leg to (6,1) on OPEN from (0,1), first blocked at (3,1), where blockers keep
## appearing: after every re-plan a new one stops on the cell after her next step, and every
## blocker stays. Returns [routine, mover, ticks of each re-plan, ticks of each blocked step,
## per-tick waypoint index].
func _chased_leg(routine: Dictionary, ticks: int) -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 7))] as Array[Dictionary], grid, routine)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [Vector2i(3, 1)] as Array[Vector2i]
	var replan_ticks: Array[int] = []
	var blocked_ticks: Array[int] = []
	var indices: Array[int] = []
	var seen: int = 0
	for i in ticks:
		var tried: int = m.attempts.size()
		var entered: int = m.visited.size()
		_run(r, m, 1)
		if m.attempts.size() > tried and m.visited.size() == entered:
			blocked_ticks.append(i)
		if r.get_replan_count() > seen:
			replan_ticks.append(i)
			var path: Array[Vector2i] = r.get_planned_path()
			assert_true(path.size() >= 3, "tick %d: room to block the path" % i)
			m.occupied.append(path[1])  # the cell after the one she just entered
		seen = r.get_replan_count()
		indices.append(r.get_waypoint_index())
	return [r, m, replan_ticks, blocked_ticks, indices]


## Blockers keep appearing on every new path: she re-plans blocked_replans times, then skips.
func test_replans_per_leg_are_bounded() -> void:
	var s: Array = _chased_leg(RETRY, 17)  # t0..t16
	var r: NpcRoutine = s[0]
	var m: FakeMover = s[1]
	var indices: Array[int] = s[4]
	assert_eq(s[2], [6, 11] as Array[int], "a re-plan after each round of 2 failed retries")
	assert_eq(m.occupied, [Vector2i(3, 1), Vector2i(3, 0), Vector2i(2, 2)] as Array[Vector2i])
	assert_eq((s[3] as Array[int]).filter(func(t: int) -> bool: return t < 16),
			[2, 4, 7, 9, 12, 14], "(blocked_replans + 1) * blocked_retries blocked steps")
	assert_eq(indices.slice(0, 16), [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] as Array[int])
	assert_eq(indices[16], 1, "t16: both re-plans used, the retries failed again: skipped")
	assert_eq(r.get_replan_count(), 0, "a new leg")
	assert_false(Vector2i(6, 1) in m.visited)
	for blocker: Vector2i in m.occupied:
		assert_false(blocker in m.visited, "never entered %s" % [blocker])
	_assert_single_cell_moves(m)
	assert_eq(m.bad, [] as Array[String])
	# A budget of 3 earns one more re-plan in the same situation, and is just as bounded.
	var wide: Dictionary = RETRY.duplicate()
	wide["blocked_replans"] = 3
	var s3: Array = _chased_leg(wide, 22)  # t0..t21
	var m3: FakeMover = s3[1]
	var indices3: Array[int] = s3[4]
	assert_eq(s3[2], [6, 11, 16] as Array[int])
	assert_eq((s3[3] as Array[int]).filter(func(t: int) -> bool: return t < 21),
			[2, 4, 7, 9, 12, 14, 17, 19])
	assert_eq(indices3[20], 0)
	assert_eq(indices3[21], 1, "t21: skipped")
	assert_eq(m3.bad, [] as Array[String])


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
	var log: Array[Dictionary] = _run(r, m, 7)
	assert_eq(_ticks_of_step_into(log, Vector2i(3, 1)), [2, 4] as Array[int])
	assert_eq(log[5]["index"], 0)
	assert_eq(log[6]["actions"], [{"step": Vector2i.LEFT}] as Array[Dictionary], "skipped to (0,1)")
	assert_eq(log[6]["index"], 1)
	assert_eq(_count(m.attempts, Vector2i(3, 1)), 2)
	assert_false(Vector2i(3, 1) in m.visited)
	assert_eq(m.bad, [] as Array[String])


func test_blocked_then_freed_resumes_the_same_step() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(LANES)
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 1))] as Array[Dictionary], grid)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	m.occupied = [Vector2i(3, 1)] as Array[Vector2i]
	_run(r, m, 3)  # fails at t2
	assert_eq(r.get_failure_count(), 1)
	m.occupied.clear()  # the blocker walks away
	var log: Array[Dictionary] = _run(r, m, 2)  # t3 wait, t4 retry succeeds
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


# === T4: player-aware states ===================================================================

const NOTICING: int = NpcRoutine.State.NOTICING_PLAYER
const INTERACTING: int = NpcRoutine.State.INTERACTING
const RETURNING: int = NpcRoutine.State.RETURNING_TO_ROUTINE
const NO_CELL: Vector2i = NpcRoutine.NO_CELL
const BUBBLE: String = "Oh, hello!"
## dt 0.25: notice_max 8 ticks, cooldown 8 ticks, resume delay 2 ticks, retry 2 ticks.
const PLAYER_RT: Dictionary = {"blocked_retry_s": 0.5, "blocked_retries": 2, "notice_radius": 2,
		"notice_max_s": 2.0, "cooldown_s": 2.0, "resume_delay_s": 0.5}
const FAR: Vector2i = Vector2i(0, 7)


## A route along y = 1 on OPEN: (6,1) then (0,1), starting at (0,1) walking right.
func _lane_routine(bubble: String = BUBBLE) -> NpcRoutine:
	return _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 1))] as Array[Dictionary],
			WorldGrid.from_cells(OPEN), PLAYER_RT, [], 0, bubble)


## One tick with the given player inputs.
func _tick_with(r: NpcRoutine, m: FakeMover, player: Vector2i, interacting: bool = false) -> Dictionary:
	m.player = player
	m.interacting = interacting
	return _run(r, m, 1)[0]


func test_face_toward_uses_the_dominant_axis_and_ties_go_horizontal() -> void:
	assert_eq(NpcRoutine.face_toward(Vector2i(0, 0), Vector2i(2, 1)), Vector2i.RIGHT)
	assert_eq(NpcRoutine.face_toward(Vector2i(0, 0), Vector2i(1, -2)), Vector2i.UP)
	assert_eq(NpcRoutine.face_toward(Vector2i(0, 0), Vector2i(-1, 1)), Vector2i.LEFT, "tie")
	assert_eq(NpcRoutine.face_toward(Vector2i(3, 3), Vector2i(3, 3)), Vector2i.ZERO)


func test_notice_bubble_once_then_cooldown_then_rearm() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(9, 1)), _wp(Vector2i(0, 1))] as Array[Dictionary],
			grid, PLAYER_RT, [], 0, BUBBLE)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	assert_true(r.is_greeting_armed(), "armed at setup")
	# Player at (2,3): 4 and 3 away at t0 and t1, 2 away once the NPC reaches (2,1).
	var players: Array[Vector2i] = [
		Vector2i(2, 3), Vector2i(2, 3), Vector2i(2, 3),  # t0..t2: walk, walk, notice
		Vector2i(3, 2), Vector2i(3, 2),                  # t3, t4: the player moves; face follows
		FAR, FAR, FAR,                                   # t5 leaves -> RETURNING, t7 resumes
		Vector2i(4, 2), Vector2i(4, 2), Vector2i(4, 2),  # t8, t9 near on cooldown; t10 over, disarmed
		FAR, FAR, FAR,                                   # t11 away: re-armed (cooldown ran from t2)
		Vector2i(9, 3),                                  # t14: near again at (9,1)
	]
	var log: Array[Dictionary] = []
	var cooldown: Array[bool] = []
	var armed: Array[bool] = []
	for player: Vector2i in players:
		log.append(_tick_with(r, m, player))
		cooldown.append(r.is_on_cooldown())
		armed.append(r.is_greeting_armed())
	assert_eq(_states(log) as Array[int], [MOVING, MOVING, NOTICING, NOTICING, NOTICING, RETURNING,
			RETURNING, MOVING, MOVING, MOVING, MOVING, MOVING, MOVING, MOVING, NOTICING] as Array[int])
	assert_eq(log[2]["actions"], [{"face": Vector2i.DOWN}, {"bubble": BUBBLE}] as Array[Dictionary])
	assert_eq(log[3]["actions"], [{"face": Vector2i.RIGHT}] as Array[Dictionary], "face follows the player")
	assert_eq(log[4]["actions"], [] as Array[Dictionary], "no repeated face")
	assert_eq(log[5]["actions"], [] as Array[Dictionary])
	assert_eq(log[7]["actions"], [{"step": Vector2i.RIGHT}] as Array[Dictionary], "resumed the same leg")
	for i in range(8, 11):
		assert_eq(log[i]["actions"], [{"step": Vector2i.RIGHT}] as Array[Dictionary], "t%d keeps walking" % i)
	# The cooldown starts at the bubble (t2), not when the notice ends (t5): 8 ticks, over at t10.
	# The t14 notice starts a new one.
	assert_eq(cooldown, [false, false, true, true, true, true, true, true, true, true, false, false,
			false, false, true] as Array[bool], "the cooldown runs from the bubble")
	assert_eq(armed, [true, true, false, false, false, false, false, false, false, false, false, true,
			true, true, false] as Array[bool], "still disarmed at t10 (near), re-armed at t11 (away)")
	assert_eq(log[14]["actions"], [{"face": Vector2i.DOWN}, {"bubble": BUBBLE}] as Array[Dictionary])
	assert_eq(m.bubbles, [[2, BUBBLE], [14, BUBBLE]])
	assert_eq(log[14]["index"], 0)
	assert_eq(m.bad, [] as Array[String])
	_assert_single_cell_moves(m)


func test_player_staying_near_gets_one_bubble_and_the_routine_resumes() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var r: NpcRoutine = _routine([_wp(Vector2i(1, 1)), _wp(Vector2i(8, 1))] as Array[Dictionary],
			grid, PLAYER_RT, [], 0, BUBBLE)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	var log: Array[Dictionary] = []
	for i in 120:
		log.append(_tick_with(r, m, m.cell + Vector2i.DOWN))  # the player follows, one cell below
	assert_eq(_states(log.slice(0, 12)) as Array[int], [NOTICING, NOTICING, NOTICING, NOTICING,
			NOTICING, NOTICING, NOTICING, NOTICING, RETURNING, RETURNING, IDLE, MOVING] as Array[int],
			"notice_max_s (2 s) ends it, then 0.5 s resume delay")
	assert_eq(m.bubbles, [[0, BUBBLE]], "one bubble, however long the player stays")
	for i in range(10, log.size()):
		assert_false(log[i]["state"] == NOTICING, "t%d not noticing again" % i)
	assert_true(Vector2i(8, 1) in m.visited, "walked its route meanwhile")
	assert_false(r.is_greeting_armed())
	assert_false(r.is_on_cooldown())
	assert_eq(m.bad, [] as Array[String])


func test_notice_waits_for_the_step_in_flight() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	m.step_ticks = 3
	var log: Array[Dictionary] = [_tick_with(r, m, FAR)]  # t0: step to (1,1)
	for i in 3:
		log.append(_tick_with(r, m, Vector2i(1, 3)))  # 2 below (1,1)
	assert_eq(_actions(log), [[{"step": Vector2i.RIGHT}], [], [],
			[{"face": Vector2i.DOWN}, {"bubble": BUBBLE}]])
	assert_eq(_states(log) as Array[int], [MOVING, MOVING, MOVING, NOTICING] as Array[int])
	assert_eq(m.bubbles, [[3, BUBBLE]])


func test_empty_bubble_text_still_notices_without_a_bubble() -> void:
	var r: NpcRoutine = _lane_routine("")
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	var e: Dictionary = _tick_with(r, m, Vector2i(1, 1))
	assert_eq(e["actions"], [{"face": Vector2i.RIGHT}] as Array[Dictionary])
	assert_eq(e["state"], NOTICING)
	assert_false(r.is_greeting_armed())


func test_interacting_mid_route_finishes_the_step_then_faces_the_player() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	m.step_ticks = 2
	var log: Array[Dictionary] = [_tick_with(r, m, FAR)]  # t0: step to (1,1), moving at t1
	log.append(_tick_with(r, m, Vector2i(1, 2), true))   # t1: talk starts mid-step
	log.append(_tick_with(r, m, Vector2i(1, 2), true))   # t2: step done -> face
	for i in 8:
		log.append(_tick_with(r, m, Vector2i(1, 2), true))  # t3..t10
	log.append(_tick_with(r, m, Vector2i(0, 1), true))   # t11: the player walks behind
	assert_eq(log[1]["actions"], [] as Array[Dictionary], "nothing while the step finishes")
	assert_eq(log[2]["actions"], [{"face": Vector2i.DOWN}] as Array[Dictionary])
	for i in range(3, 11):
		assert_eq(log[i]["actions"], [] as Array[Dictionary], "t%d still" % i)
	assert_eq(log[11]["actions"], [{"face": Vector2i.LEFT}] as Array[Dictionary])
	for i in range(1, 12):
		assert_eq(log[i]["state"], INTERACTING, "t%d" % i)
	assert_eq(m.cell, Vector2i(1, 1), "stayed put for the whole talk")
	assert_eq(m.bubbles, [], "a talk is not a notice")
	assert_eq(m.bad, [] as Array[String])


func test_resume_after_interacting_walks_on_with_the_cooldown_on() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	_tick_with(r, m, FAR)  # t0: step to (1,1)
	var beside := Vector2i(1, 2)
	for i in 4:
		_tick_with(r, m, beside, true)  # t1..t4: talking (the talk disarms the greeting)
	assert_false(r.is_greeting_armed())
	var log: Array[Dictionary] = []
	for i in 3:
		log.append(_tick_with(r, m, beside))  # t5 talk over, t6 waiting, t7 resume
	assert_eq(_states(log) as Array[int], [RETURNING, RETURNING, MOVING] as Array[int])
	assert_eq(_actions(log), [[], [], [{"step": Vector2i.RIGHT}]])
	assert_eq(log[2]["index"], 0, "the same waypoint")
	assert_eq(r.get_current_target(), Vector2i(6, 1))
	assert_true(r.is_on_cooldown())
	# The player follows right beside her: on cooldown and disarmed, she never stops again.
	for i in 30:
		var e: Dictionary = _tick_with(r, m, m.cell + Vector2i.DOWN)
		assert_false(e["state"] == NOTICING, "t%d" % (8 + i))
	assert_eq(m.bubbles, [])
	assert_true(Vector2i(6, 1) in m.visited, "walked off to her waypoint")
	assert_eq(m.bad, [] as Array[String])


func test_interacting_mid_cooldown() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	_tick_with(r, m, Vector2i(0, 3))  # t0: notice (already facing down: bubble only)
	assert_eq(m.bubbles, [[0, BUBBLE]])
	_tick_with(r, m, FAR)  # t1: leaves -> RETURNING, cooldown
	_tick_with(r, m, FAR)  # t2
	var e: Dictionary = _tick_with(r, m, FAR)  # t3: resume, step to (1,1)
	assert_eq(e["actions"], [{"step": Vector2i.RIGHT}] as Array[Dictionary])
	assert_true(r.is_on_cooldown())
	e = _tick_with(r, m, Vector2i(1, 2), true)  # t4: talk during the cooldown
	assert_eq(e["state"], INTERACTING, "the cooldown never blocks interacting")
	assert_eq(e["actions"], [{"face": Vector2i.DOWN}] as Array[Dictionary])
	e = _tick_with(r, m, Vector2i(1, 2), true)
	assert_eq(e["actions"], [] as Array[Dictionary])
	assert_eq(m.bad, [] as Array[String])


func test_interacting_during_noticing() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	var e: Dictionary = _tick_with(r, m, Vector2i(1, 1))  # t0: notice, face right + bubble
	assert_eq(e["actions"], [{"face": Vector2i.RIGHT}, {"bubble": BUBBLE}] as Array[Dictionary])
	e = _tick_with(r, m, Vector2i(1, 1), true)  # t1: the player presses E
	assert_eq(e["state"], INTERACTING)
	assert_eq(e["actions"], [] as Array[Dictionary], "already facing the player")
	e = _tick_with(r, m, Vector2i(0, 2), true)  # t2: the player moves below
	assert_eq(e["actions"], [{"face": Vector2i.DOWN}] as Array[Dictionary])
	for i in 20:
		e = _tick_with(r, m, Vector2i(0, 2), true)
		assert_eq(e["actions"], [] as Array[Dictionary])
		assert_eq(e["state"], INTERACTING)
	e = _tick_with(r, m, Vector2i(0, 2))  # talk over
	assert_eq(e["state"], RETURNING)
	assert_true(r.is_on_cooldown())
	assert_eq(m.bubbles, [[0, BUBBLE]])
	assert_eq(m.cell, Vector2i(0, 1))
	assert_eq(m.bad, [] as Array[String])


func test_dwell_time_is_preserved_across_an_interruption() -> void:
	for talk: bool in [false, true]:
		var label: String = "talk" if talk else "notice"
		var grid: WorldGrid = WorldGrid.from_cells(OPEN)
		var r: NpcRoutine = _routine([_wp(Vector2i(1, 1), 1.0, "sit", "down"), _wp(Vector2i(1, 4))] as Array[Dictionary],
				grid, PLAYER_RT, [], 0, BUBBLE)
		var m := FakeMover.new(grid, Vector2i(1, 1))
		m.player = Vector2i(8, 7)
		var log: Array[Dictionary] = _run(r, m, 3)  # t0 arrive (face down), t1, t2: 0.5 s left
		assert_eq(log[0]["actions"], [{"face": Vector2i.DOWN}] as Array[Dictionary], label)
		assert_eq(r.get_wait_left(), 0.5, label)
		var e: Dictionary = _tick_with(r, m, Vector2i(2, 1), talk)  # t3: interrupted, faces right
		assert_eq(e["state"], INTERACTING if talk else NOTICING, label)
		assert_eq(e["actions"][0], {"face": Vector2i.RIGHT}, label)
		_tick_with(r, m, Vector2i(2, 1), talk)  # t4
		assert_eq(r.get_wait_left(), 0.5, "%s: paused" % label)
		log = []
		for i in 5:
			log.append(_tick_with(r, m, Vector2i(8, 7)))  # t5 RETURNING, t6, t7 resume, t8, t9
		assert_eq(_states(log) as Array[int], [RETURNING, RETURNING, AMBIENT, AMBIENT, MOVING] as Array[int], label)
		assert_eq(_actions(log), [[], [], [{"face": Vector2i.DOWN}], [], [{"step": Vector2i.DOWN}]],
				"%s: the dwell facing is restored and the remaining 0.5 s run out" % label)
		assert_eq(log[4]["index"], 1, label)
		assert_eq(m.bad, [] as Array[String], label)


## A long run with a moving player and talks switching on and off.
func _busy_run() -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN, [Vector2i(4, 2), Vector2i(4, 3)])
	var route: Array[Dictionary] = [_wp(Vector2i(1, 1), 1.0, "look_around"), _wp(Vector2i(7, 4), 0.5, "sit", "left"),
			_wp(Vector2i(2, 6), 0.0)]
	var r: NpcRoutine = _routine(route, grid, PLAYER_RT, [], 0, BUBBLE)
	var m := FakeMover.new(grid, Vector2i(1, 1))
	m.step_ticks = 1
	var spots: Array[Vector2i] = [FAR, Vector2i(3, 1), Vector2i(6, 4), NO_CELL, Vector2i(2, 5), Vector2i(9, 0)]
	var log: Array[Dictionary] = []
	for i in 400:
		var player: Vector2i = spots[(i / 7) % spots.size()]
		if player == m.cell:
			player = FAR
		log.append(_tick_with(r, m, player, (i / 23) % 4 == 1))
	return [log, m]


func test_only_step_face_and_bubble_actions_ever_appear() -> void:
	var run: Array = _busy_run()
	var m: FakeMover = run[1]
	var keys: Array = m.keys_seen.keys()
	keys.sort()
	assert_eq(keys, ["bubble", "face", "step"], "no dialogue / talk / place action")
	assert_true(m.bubbles.size() >= 2, "noticed more than once over the run")
	assert_eq(m.bad, [] as Array[String])
	_assert_single_cell_moves(m)


func test_same_player_inputs_give_the_same_outputs() -> void:
	var a: Array = _busy_run()
	var b: Array = _busy_run()
	assert_eq(a[0], b[0])
	assert_eq((a[1] as FakeMover).visited, (b[1] as FakeMover).visited)
	assert_eq((a[1] as FakeMover).bubbles, (b[1] as FakeMover).bubbles)


# === T10: the cooldown starts at the greeting bubble, start_cooldown() ========================
# PLAYER_RT: dt 0.25, cooldown_s 2.0, notice_max_s 2.0, resume_delay_s 0.5.

func test_start_cooldown_alone_gives_a_fresh_timer_and_disarms() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	assert_false(r.is_on_cooldown())
	assert_true(r.is_greeting_armed())
	r.start_cooldown()
	assert_true(r.is_on_cooldown())
	assert_eq(r.get_cooldown_left(), 2.0)
	assert_false(r.is_greeting_armed())
	for i in 4:
		_tick_with(r, m, FAR)
	assert_eq(r.get_cooldown_left(), 1.0, "ran for 4 ticks")
	r.start_cooldown()
	assert_eq(r.get_cooldown_left(), 2.0, "calling it again resets to the full value")
	assert_false(r.is_greeting_armed())
	for i in 8:
		_tick_with(r, m, FAR)
	assert_false(r.is_on_cooldown())
	assert_true(r.is_greeting_armed(), "re-armed: cooldown over and the player is away")
	assert_eq(m.bad, [] as Array[String])


func test_noticing_entry_starts_the_cooldown_at_once() -> void:
	for bubble: String in [BUBBLE, ""]:
		var label: String = "bubble" if bubble != "" else "no bubble text"
		var r: NpcRoutine = _lane_routine(bubble)
		var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
		_tick_with(r, m, FAR)  # t0: leg begins, no cooldown
		assert_false(r.is_on_cooldown(), label)
		var e: Dictionary = _tick_with(r, m, Vector2i(1, 2))  # t1: the player is near: notice
		assert_eq(e["state"], NOTICING, label)
		assert_true(r.is_on_cooldown(), label)
		assert_eq(r.get_cooldown_left(), 2.0, "%s: the full value right after the entry tick" % label)
		assert_false(r.is_greeting_armed(), label)
		_tick_with(r, m, Vector2i(1, 2))
		assert_eq(r.get_cooldown_left(), 1.75, "%s: counting down from the entry" % label)
		assert_eq(m.bad, [] as Array[String], label)


func test_a_notice_ending_by_leaving_does_not_restart_the_cooldown() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	_tick_with(r, m, Vector2i(0, 2))  # t0: notice, cooldown 2.0
	var near := Vector2i(0, 2)
	for i in 5:
		_tick_with(r, m, near)  # t1..t5: still noticing, 0.75 s left
	var e: Dictionary = _tick_with(r, m, FAR)  # t6: leaves -> RETURNING
	assert_eq(e["state"], RETURNING)
	assert_eq(r.get_cooldown_left(), 0.5, "2.0 - 6 * 0.25: the time left from the bubble, not a fresh value")
	_tick_with(r, m, FAR)
	_tick_with(r, m, FAR)
	assert_false(r.is_on_cooldown(), "over 2 s after the bubble")
	assert_eq(m.bad, [] as Array[String])


func test_a_notice_ending_by_the_cap_does_not_restart_the_cooldown() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(OPEN)
	var rt: Dictionary = PLAYER_RT.duplicate()
	rt["notice_max_s"] = 6.0
	rt["cooldown_s"] = 8.0
	var r: NpcRoutine = _routine([_wp(Vector2i(6, 1)), _wp(Vector2i(0, 1))] as Array[Dictionary],
			grid, rt, [], 0, BUBBLE)
	var m := FakeMover.new(grid, Vector2i(0, 1))
	var near := Vector2i(0, 2)
	_tick_with(r, m, near)  # t0: notice
	assert_eq(r.get_cooldown_left(), 8.0)
	var e: Dictionary = {}
	for i in 24:  # t1..t24: notice_max_s 6 s passes at t24
		e = _tick_with(r, m, near)
	assert_eq(e["state"], RETURNING, "the 6 s cap ended the notice")
	assert_eq(r.get_cooldown_left(), 2.0, "8 - 6: about 2 s left, not a fresh 8")
	assert_eq(m.bad, [] as Array[String])


func test_a_talk_with_no_notice_starts_a_fresh_cooldown_on_close() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	_tick_with(r, m, FAR)  # t0
	var beside := Vector2i(1, 2)
	for i in 5:
		_tick_with(r, m, beside, true)  # t1..t5: talking
	assert_false(r.is_on_cooldown(), "no cooldown while a talk with no notice runs")
	var e: Dictionary = _tick_with(r, m, beside)  # t6: the talk closes
	assert_eq(e["state"], RETURNING)
	assert_eq(r.get_cooldown_left(), 2.0, "a fresh full cooldown on close")
	assert_false(r.is_greeting_armed())
	assert_eq(m.bubbles, [])
	assert_eq(m.bad, [] as Array[String])


func test_a_talk_during_a_notice_resets_the_cooldown_to_the_full_value_on_close() -> void:
	var r: NpcRoutine = _lane_routine()
	var m := FakeMover.new(WorldGrid.from_cells(OPEN), Vector2i(0, 1))
	var near := Vector2i(0, 2)
	_tick_with(r, m, near)  # t0: notice, cooldown 2.0
	_tick_with(r, m, near)  # t1
	for i in 4:
		_tick_with(r, m, near, true)  # t2..t5: talking, the cooldown keeps running
	assert_eq(r.get_cooldown_left(), 0.75, "partly spent during the talk: 2.0 - 5 * 0.25")
	var e: Dictionary = _tick_with(r, m, near)  # t6: the talk closes
	assert_eq(e["state"], RETURNING)
	assert_eq(r.get_cooldown_left(), 2.0, "reset to the full value, not the remainder")
	assert_false(r.is_greeting_armed())
	assert_eq(m.bubbles, [[0, BUBBLE]], "one bubble only")
	assert_eq(m.bad, [] as Array[String])
