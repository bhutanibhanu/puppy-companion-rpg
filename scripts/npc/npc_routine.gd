## The NPC routine FSM (npc-m1 T3; design.md §3, owner clarifications on plan approval 1; spec 03
## §6). A pure, deterministic RefCounted: no node, no timers, no autoloads, no RNG. Time passes
## only through tick(dt, ctx). It decides; the NPC actor carries the decisions out on its
## GridMover and owns all movement and facing. It never moves the NPC itself.
## Reference it as `const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")` (D-017).
##
## setup(waypoints, routine, grid, avoid = [], start_index = 0) -> bool
##   waypoints    resolved route (NpcDB.resolve_route()["waypoints"]): each a Dictionary with
##                "cell": Vector2i (required), and optional "wait_s" (default 0.0), "activity"
##                (default "idle") and "face" (default "", one of FACE_DIRS' keys).
##   routine      an NpcDB routine block. Missing keys take NpcDB.ROUTINE_DEFAULTS; unknown keys
##                are ignored. T3 reads blocked_retry_s and blocked_retries.
##   grid         the world's WorldGrid (static solidity for planning; occupancy is never read).
##   avoid        cells no path may cross (the world's door:* / spawn:* cells), target exempt.
##   start_index  the waypoint the routine walks to first.
## Validates everything before changing anything (D-027): no grid, no waypoints, a waypoint
## without a Vector2i "cell", or a start_index out of range push_errors and returns false, and
## the routine keeps its previous setup (a never set up routine's tick() returns []).
##
## tick(dt, ctx) -> Array[Dictionary]. ctx keys:
##   "cell": Vector2i   the mover's cell (mid-step it is the step's target). Missing: no action.
##   "moving": bool     the mover is mid-step (missing = false).
##   "facing": Vector2i the mover's facing (optional; not read in T3).
##   Reserved for T4 (read with .get defaults, so T3 callers may omit them): "player_cell",
##   "interacting".
## Returned actions (a fresh array, at most ONE action per tick, usually empty):
##   {"step": Vector2i}  try GridMover.try_step(dir) with this unit direction, then report its
##                       return value with step_result(started) before the next tick.
##   {"face": Vector2i}  turn to this unit direction (no grid movement).
##   (T4 adds {"bubble": String}.) Nothing else, ever: no place, teleport, swap or push.
## step_result(started): answers the last "step" action. true = the step started (resets the
##   consecutive failure count). false = blocked (the mover only turned). Ignored when no step
##   is outstanding.
##
## States (spec 03 §6 names): IDLE, MOVING_TO_WAYPOINT, AMBIENT_ACTIVITY, NOTICING_PLAYER,
## INTERACTING, RETURNING_TO_ROUTINE. T3 uses only the first three; the last three are declared
## for T4 and are never entered here. COOLDOWN is deliberately not a state (design §3 table): in
## T4 it is a flag (is_on_cooldown()) that suppresses noticing while the routine keeps walking.
## The routine's own progress is a Phase (get_phase()) that get_state() is derived from, so T4
## can suspend the routine in a player-aware state and resume the same phase/waypoint later.
##   START -> IDLE        set up, not ticked yet. The first tick begins the leg to the start
##                        waypoint (arrives at once if already there).
##   WALK  -> MOVING_TO_WAYPOINT
##   DWELL -> AMBIENT_ACTIVITY when the waypoint's activity != "idle", else IDLE
##   STUCK -> IDLE        no path to the current waypoint; waiting to skip it.
##
## Rules:
##  - While ctx.moving is true: nothing happens. No action, and no timer runs (a step always
##    finishes before the routine decides anything).
##  - Leg: walking to the current waypoint. Beginning a leg resets the leg state (failure count,
##    re-plan flag, leg avoid cells). If ctx.cell is the target the NPC arrives at once;
##    otherwise it plans with GridPath.find_path(grid, cell, target, avoid + leg avoid).
##  - WALK, each tick (not moving): arrived when ctx.cell == target. Otherwise the planned path
##    is trimmed up to and including ctx.cell, and if the next path cell is not 4-adjacent to
##    ctx.cell (displaced, or the path ran out) it re-plans from ctx.cell (this does not use up
##    the blocked re-plan). Then it emits one step toward the next path cell.
##  - Arrival: DWELL for the waypoint's wait_s, counted from the tick after arrival (wait_s 0
##    advances on the next tick). sit / stand / idle with a non-empty "face" emit one face action
##    on the arrival tick. look_around emits LOOK_AROUND_SEQUENCE[0] on arrival, then turn k at
##    dwell time >= k * wait_s / 4 (the wait split evenly), so the whole sequence shows for any
##    wait_s > 0; at most one turn per tick, a large dt jumps to the latest turn. When the wait
##    has elapsed it advances the index (wrapping) and begins the next leg in the same tick.
##  - Blocked (owner clarification 1; design §3 Collisions): step_result(false) counts one
##    consecutive failure and remembers the blocking cell (the cell the step targeted). Each
##    failure waits blocked_retry_s, then:
##      failures < blocked_retries: retry the same step.
##      failures == blocked_retries, not yet re-planned this leg: re-plan ONCE for this leg with
##        the blocking cell added to the leg's avoid cells (failures reset to 0) and step along
##        the new path. If the re-plan finds no path, skip the waypoint.
##      failures == blocked_retries, already re-planned this leg: skip the waypoint.
##    The re-plan is once per leg: a successful step resets the failure count, not the re-plan
##    flag. So the work per leg is bounded, and runtime occupancy is respected without pushing,
##    overlapping or teleporting. A blocking cell that is the target itself is still targeted by
##    the re-plan (GridPath waives avoid for the target), so a taken waypoint ends in a skip.
##  - Skip: advance the index (wrapping) and begin the next leg in the same tick.
##  - Unreachable (no path when a leg begins or re-plans after displacement): STUCK (IDLE) with
##    no action for blocked_retry_s, then skip. When no waypoint is reachable it stays IDLE and
##    tries the next waypoint every blocked_retry_s, cycling the index, never stepping. A tick
##    does at most one skip and at most two path plans, so it never loops.
##  - Deterministic: the same setup and the same sequence of tick/step_result calls always give
##    the same actions and states. EPSILON absorbs float drift in timer comparisons.
## Queries: get_state(), get_phase(), state_name(s), get_waypoint_index(), get_waypoint_count(),
## get_current_target(), get_current_waypoint(), get_planned_path() (a copy; named so it never
## reads like Node.get_path()), get_failure_count(), has_replanned(), get_leg_avoid(),
## is_waiting_to_retry(), get_wait_left(), get_routine().
extends RefCounted

const Self := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")

## Spec 03 §6 state names. The last three are entered only by T4 (player-aware states).
enum State { IDLE, MOVING_TO_WAYPOINT, AMBIENT_ACTIVITY, NOTICING_PLAYER, INTERACTING, RETURNING_TO_ROUTINE }
## The routine's own progress (see the header).
enum Phase { START, WALK, DWELL, STUCK }

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## Float slack for timer comparisons, so e.g. 1.0 - 10 * 0.1 counts as expired.
const EPSILON: float = 0.000001
const ACTIVITY_IDLE: String = "idle"
const ACTIVITY_LOOK_AROUND: String = "look_around"
## look_around turns: left, up, right, down, one quarter of wait_s apart (see the header).
const LOOK_AROUND_SEQUENCE: Array[Vector2i] = [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]
## Waypoint "face" names (NpcDB.FACINGS) to directions.
const FACE_DIRS: Dictionary = {
	"up": Vector2i.UP,
	"down": Vector2i.DOWN,
	"left": Vector2i.LEFT,
	"right": Vector2i.RIGHT,
}

var _waypoints: Array[Dictionary] = []
var _routine: Dictionary = {}
var _grid: WorldGrid = null
var _avoid: Array[Vector2i] = []

var _state: State = State.IDLE
var _phase: Phase = Phase.START
var _index: int = 0
var _path: Array[Vector2i] = []

# DWELL
var _wait_left: float = 0.0
var _dwell_elapsed: float = 0.0
var _look_step: int = -1

# STUCK
var _stuck_left: float = 0.0

# The current leg (walking to the current waypoint). Reset by _reset_leg().
var _leg_avoid: Array[Vector2i] = []
var _fail_count: int = 0
var _replanned: bool = false
var _retrying: bool = false
var _retry_left: float = 0.0
var _blocked_cell: Vector2i = NO_CELL
var _pending_cell: Vector2i = NO_CELL  # target of the outstanding step action


## Configures the routine (see the header). Returns false, changing nothing, when invalid.
func setup(waypoints: Array[Dictionary], routine: Dictionary, grid: WorldGrid,
		avoid: Array[Vector2i] = [], start_index: int = 0) -> bool:
	if grid == null:
		push_error("NpcRoutine.setup: no grid")
		return false
	if waypoints.is_empty():
		push_error("NpcRoutine.setup: no waypoints")
		return false
	for i in waypoints.size():
		var cell: Variant = waypoints[i].get("cell")
		if not cell is Vector2i or cell == NO_CELL:
			push_error("NpcRoutine.setup: waypoint %d has no Vector2i \"cell\"" % i)
			return false
	if start_index < 0 or start_index >= waypoints.size():
		push_error("NpcRoutine.setup: start_index %d out of range (0..%d)" % [start_index, waypoints.size() - 1])
		return false
	_waypoints = waypoints.duplicate(true)
	_routine = NpcDB.ROUTINE_DEFAULTS.duplicate(true)
	for key: Variant in routine:
		if _routine.has(key):
			_routine[key] = routine[key]
	_grid = grid
	_avoid = avoid.duplicate()
	_index = start_index
	_path.clear()
	_wait_left = 0.0
	_dwell_elapsed = 0.0
	_look_step = -1
	_stuck_left = 0.0
	_reset_leg()
	_set_phase(Phase.START)
	return true


## Advances time by `dt` seconds. See the header for ctx and the returned actions.
func tick(dt: float, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _waypoints.is_empty():
		return out
	dt = maxf(dt, 0.0)
	# T4: the player-aware states (INTERACTING, NOTICING_PLAYER, RETURNING_TO_ROUTINE) are
	# checked and dispatched here, before the routine, each with its own handler.
	match _state:
		State.IDLE, State.MOVING_TO_WAYPOINT, State.AMBIENT_ACTIVITY:
			_tick_routine(dt, ctx, out)
	return out


## Answers the last "step" action (see the header).
func step_result(started: bool) -> void:
	if _pending_cell == NO_CELL:
		return
	if started:
		_fail_count = 0
	else:
		_fail_count += 1
		_blocked_cell = _pending_cell
		_retrying = true
		_retry_left = _retry_s()
	_pending_cell = NO_CELL


# --- Queries -----------------------------------------------------------------------------------

func get_state() -> State:
	return _state


func get_phase() -> Phase:
	return _phase


static func state_name(s: int) -> String:
	var key: Variant = State.find_key(s)
	return str(key) if key != null else "UNKNOWN"


func get_waypoint_index() -> int:
	return _index


func get_waypoint_count() -> int:
	return _waypoints.size()


## The current waypoint's cell, or NO_CELL before a successful setup().
func get_current_target() -> Vector2i:
	if _waypoints.is_empty():
		return NO_CELL
	return _waypoints[_index]["cell"]


## A copy of the current waypoint ({} before a successful setup()).
func get_current_waypoint() -> Dictionary:
	if _waypoints.is_empty():
		return {}
	return _waypoints[_index].duplicate(true)


## A copy of the remaining planned path (cells not yet trimmed; [] when not walking).
func get_planned_path() -> Array[Vector2i]:
	return _path.duplicate()


## Consecutive blocked steps on the current leg since the last successful step or re-plan.
func get_failure_count() -> int:
	return _fail_count


## True once the current leg has used its one blocked re-plan.
func has_replanned() -> bool:
	return _replanned


## A copy of the current leg's extra avoid cells (blocking cells added by the re-plan).
func get_leg_avoid() -> Array[Vector2i]:
	return _leg_avoid.duplicate()


## True while waiting blocked_retry_s after a blocked step.
func is_waiting_to_retry() -> bool:
	return _retrying


## Seconds of dwell left at the current waypoint (0 outside DWELL).
func get_wait_left() -> float:
	return maxf(_wait_left, 0.0) if _phase == Phase.DWELL else 0.0


## A copy of the routine block in use (defaults filled in).
func get_routine() -> Dictionary:
	return _routine.duplicate(true)


# --- Routine handlers (one per phase) ----------------------------------------------------------

func _tick_routine(dt: float, ctx: Dictionary, out: Array[Dictionary]) -> void:
	if ctx.get("moving", false) == true:
		return
	var cell_value: Variant = ctx.get("cell", NO_CELL)
	if not cell_value is Vector2i or cell_value == NO_CELL:
		return
	var cell: Vector2i = cell_value
	match _phase:
		Phase.START:
			_begin_leg(cell, out)
		Phase.WALK:
			_tick_walk(dt, cell, out)
		Phase.DWELL:
			_tick_dwell(dt, cell, out)
		Phase.STUCK:
			_tick_stuck(dt, cell, out)


func _tick_walk(dt: float, cell: Vector2i, out: Array[Dictionary]) -> void:
	if cell == get_current_target():
		_arrive(out)
		return
	if _retrying:
		_retry_left -= dt
		if _retry_left > EPSILON:
			return
		_retrying = false
		_retry_left = 0.0
		if _fail_count >= _retries():
			if _replanned:
				_skip(cell, out)
				return
			_replanned = true
			_fail_count = 0
			if not _blocked_cell in _leg_avoid:
				_leg_avoid.append(_blocked_cell)
			if not _plan(cell):
				_skip(cell, out)
				return
	_emit_step(cell, out)


func _tick_dwell(dt: float, cell: Vector2i, out: Array[Dictionary]) -> void:
	_wait_left -= dt
	_dwell_elapsed += dt
	if _wait_left <= EPSILON:
		_skip(cell, out)  # the wait is over: on to the next waypoint
		return
	if _activity(_waypoints[_index]) != ACTIVITY_LOOK_AROUND:
		return
	var turns: int = LOOK_AROUND_SEQUENCE.size()
	var interval: float = _wait_s(_waypoints[_index]) / turns  # > 0: wait_left > EPSILON
	var k: int = mini(int((_dwell_elapsed + EPSILON) / interval), turns - 1)
	if k > _look_step:
		_look_step = k
		out.append({"face": LOOK_AROUND_SEQUENCE[k]})


func _tick_stuck(dt: float, cell: Vector2i, out: Array[Dictionary]) -> void:
	_stuck_left -= dt
	if _stuck_left > EPSILON:
		return
	_skip(cell, out)


# --- Transitions -------------------------------------------------------------------------------

## Starts walking to the current waypoint from `cell` (arrives at once if already there).
func _begin_leg(cell: Vector2i, out: Array[Dictionary]) -> void:
	_reset_leg()
	_path.clear()
	if cell == get_current_target():
		_arrive(out)
		return
	if not _plan(cell):
		_become_stuck()
		return
	_set_phase(Phase.WALK)
	_emit_step(cell, out)


## Advances to the next waypoint (wrapping) and begins its leg.
func _skip(cell: Vector2i, out: Array[Dictionary]) -> void:
	_index = (_index + 1) % _waypoints.size()
	_begin_leg(cell, out)


func _arrive(out: Array[Dictionary]) -> void:
	_reset_leg()
	_path.clear()
	var wp: Dictionary = _waypoints[_index]
	_wait_left = _wait_s(wp)
	_dwell_elapsed = 0.0
	_look_step = -1
	_set_phase(Phase.DWELL)
	if _activity(wp) == ACTIVITY_LOOK_AROUND:
		_look_step = 0
		out.append({"face": LOOK_AROUND_SEQUENCE[0]})
		return
	var face: String = str(wp.get("face", ""))
	if FACE_DIRS.has(face):
		out.append({"face": FACE_DIRS[face]})


func _become_stuck() -> void:
	_path.clear()
	_stuck_left = _retry_s()
	_set_phase(Phase.STUCK)


## Emits one step toward the next path cell, re-planning first when the path doesn't continue
## from `cell` (displaced, or ran out). No path -> STUCK.
func _emit_step(cell: Vector2i, out: Array[Dictionary]) -> void:
	var at: int = _path.find(cell)
	if at >= 0:
		_path = _path.slice(at + 1)
	if _path.is_empty() or WorldGrid.manhattan(cell, _path[0]) != 1:
		if not _plan(cell):
			_become_stuck()
			return
	_pending_cell = _path[0]
	out.append({"step": _path[0] - cell})


## Plans from `cell` to the current waypoint, avoiding the setup avoid cells plus this leg's.
func _plan(cell: Vector2i) -> bool:
	var avoid: Array[Vector2i] = _avoid.duplicate()
	avoid.append_array(_leg_avoid)
	_path = GridPath.find_path(_grid, cell, get_current_target(), avoid)
	return not _path.is_empty()


func _reset_leg() -> void:
	_leg_avoid.clear()
	_fail_count = 0
	_replanned = false
	_retrying = false
	_retry_left = 0.0
	_blocked_cell = NO_CELL
	_pending_cell = NO_CELL


func _set_phase(p: Phase) -> void:
	_phase = p
	match p:
		Phase.WALK:
			_state = State.MOVING_TO_WAYPOINT
		Phase.DWELL:
			var idle: bool = _activity(_waypoints[_index]) == ACTIVITY_IDLE
			_state = State.IDLE if idle else State.AMBIENT_ACTIVITY
		_:
			_state = State.IDLE


# --- Helpers -----------------------------------------------------------------------------------

func _retry_s() -> float:
	return maxf(float(_routine.get("blocked_retry_s", NpcDB.ROUTINE_DEFAULTS["blocked_retry_s"])), 0.0)


func _retries() -> int:
	return maxi(int(_routine.get("blocked_retries", NpcDB.ROUTINE_DEFAULTS["blocked_retries"])), 1)


static func _wait_s(wp: Dictionary) -> float:
	return maxf(float(wp.get("wait_s", 0.0)), 0.0)


static func _activity(wp: Dictionary) -> String:
	return str(wp.get("activity", ACTIVITY_IDLE))
