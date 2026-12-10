## The NPC routine FSM (npc-m1 T3 + T4; design.md §3 and owner clarifications 1-2, owner
## clarifications on plan approval 1 and 3; spec 03 §6). A pure, deterministic RefCounted: no
## node, no timers, no autoloads, no UI, no RNG. Time passes only through tick(dt, ctx). It
## decides; the NPC actor carries the decisions out on its GridMover and owns all movement,
## facing and bubbles. It never moves the NPC itself and never starts a dialogue.
## Reference it as `const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")` (D-017).
##
## setup(waypoints, routine, grid, avoid = [], start_index = 0, notice_bubble = "") -> bool
##   waypoints     resolved route (NpcDB.resolve_route()["waypoints"]): each a Dictionary with
##                 "cell": Vector2i (required), and optional "wait_s" (default 0.0), "activity"
##                 (default "idle") and "face" (default "", one of FACE_DIRS' keys).
##   routine       an NpcDB routine block. Missing keys take NpcDB.ROUTINE_DEFAULTS; unknown keys
##                 are ignored.
##   grid          the world's WorldGrid (static solidity for planning; occupancy is never read).
##   avoid         cells no path may cross (the world's door:* / spawn:* cells), target exempt.
##   start_index   the waypoint the routine walks to first.
##   notice_bubble the def's notice_bubble text. "" = NOTICING still happens, with no bubble.
## Validates everything before changing anything (D-027): no grid, no waypoints, a waypoint
## without a Vector2i "cell", or a start_index out of range push_errors and returns false, and
## the routine keeps its previous setup (a never set up routine's tick() returns []). A
## successful setup starts fresh: START phase, greeting armed, no cooldown.
##
## tick(dt, ctx) -> Array[Dictionary]. ctx keys (all optional):
##   "cell": Vector2i         the mover's cell (mid-step it is the step's target). Missing: the
##                            routine and the player checks do nothing (the cooldown still runs).
##   "moving": bool           the mover is mid-step (default false).
##   "facing": Vector2i       the mover's facing. When given, it decides whether a face toward
##                            the player is needed; otherwise the direction of the last step or
##                            face this routine emitted is used.
##   "player_cell": Vector2i  the player's cell (default NO_CELL = no player).
##   "interacting": bool      the NPC's Interactable is busy: a dialogue is running (default
##                            false).
## Returned actions (a fresh array, usually empty): at most ONE step-or-face action per tick,
## plus at most one bubble, which only comes on the tick NOTICING begins (after its face):
##   {"step": Vector2i}   try GridMover.try_step(dir) with this unit direction, then report its
##                        return value with step_result(started) before the next tick.
##   {"face": Vector2i}   turn to this unit direction (no grid movement).
##   {"bubble": String}   show this non-blocking speech bubble (UI.bubble). Never a dialogue.
## Nothing else, ever: no place, teleport, swap, push, input lock or dialogue / talk action.
## step_result(started): answers the last "step" action. true = the step started (resets the
##   consecutive failure count). false = blocked (the mover only turned). Ignored when no step
##   is outstanding.
##
## States (spec 03 §6 names), reported by get_state():
##   IDLE, MOVING_TO_WAYPOINT, AMBIENT_ACTIVITY: the routine states, derived from the Phase.
##   NOTICING_PLAYER, INTERACTING, RETURNING_TO_ROUTINE: the player-aware states. They suspend
##       the routine: its Phase, waypoint index and dwell / stuck timers are kept and don't run.
## COOLDOWN is deliberately not a state (design §3 table): it is a flag, is_on_cooldown(). While
## it runs, the routine walks normally and get_state() reports the routine state. Only noticing
## (and so the bubble) is suppressed. It never affects INTERACTING. It starts at the greeting
## bubble (the moment NOTICING begins); a closed conversation starts a fresh one (design §8).
## The routine's own progress is a Phase (get_phase()):
##   START -> IDLE        set up, not ticked yet. The first tick begins the leg to the start
##                        waypoint (arrives at once if already there).
##   WALK  -> MOVING_TO_WAYPOINT
##   DWELL -> AMBIENT_ACTIVITY when the waypoint's activity != "idle", else IDLE
##   STUCK -> IDLE        no path to the current waypoint; waiting to skip it.
##
## One tick, in order: (1) the cooldown counts down by dt (always, also while moving or
## interacting); (2) the greeting re-arms if due; (3) "interacting" is handled; (4) the current
## state's handler runs.
##
## Player-aware rules (owner clarifications 1-2; plan clarification 3):
##  - Near: player_cell is set and Manhattan(player_cell, cell) <= notice_radius.
##  - Greeting: armed at setup. Disarmed when NOTICING begins (the bubble is emitted then) and
##    when INTERACTING begins (a talk uses up the approach too). It re-arms on the first tick, in
##    any state except INTERACTING (so also NOTICING_PLAYER), on which the cooldown has run out
##    AND the player isn't near (left the radius, or no player). The NOTICING case matters for one
##    huge tick that runs the cooldown out while the player is away: the notice ends in that same
##    tick, and the player's return on the next tick still gets its greeting. A player who stays
##    near never gets a second bubble (a notice that outlasts the cooldown, notice_max_s >
##    cooldown_s, doesn't re-arm while the player is near).
##  - Cooldown (cooldown_s, PD-5 option (a)): it starts at the greeting bubble, i.e. when NOTICING
##    begins (also when the notice has no bubble text). Ending a notice does NOT start or restart
##    it: the time left from the bubble keeps running. A conversation starts a FRESH full
##    cooldown when it closes (reset to the full value, even if an earlier one is still
##    running), whether or not a notice came before the talk. start_cooldown() does both.
##  - NOTICING_PLAYER: entered from a routine state when the player is near, not on cooldown,
##    the greeting is armed and not interacting. While ctx.moving it waits for the step to end
##    (nothing is emitted while moving), then enters. On entry: face toward the player (unless
##    already facing that way), then {"bubble": notice_bubble} (unless it's ""). While noticing:
##    no steps, routine timers paused, a face only when the direction toward the player changes.
##    The cooldown starts on entry (start_cooldown()). It ends when the player isn't near, or
##    once notice_max_s has passed (counted from the tick after entry): -> RETURNING_TO_ROUTINE,
##    and the cooldown keeps running from the bubble (it is not restarted). It never locks
##    input and never starts a dialogue (owner clarification 1).
##  - INTERACTING: whenever ctx.interacting is true, from ANY state (a routine state, NOTICING,
##    RETURNING), whatever the cooldown or greeting. No steps and no routine timers. A step in
##    flight is finished by the mover, and nothing is emitted while ctx.moving. Otherwise it
##    faces the player whenever player_cell is known and it isn't already facing them. When
##    interacting turns false: -> RETURNING_TO_ROUTINE, and a fresh full cooldown starts
##    (start_cooldown()), so it walks off instead of re-noticing the player it just talked to.
##    That tick emits nothing.
##  - RETURNING_TO_ROUTINE: waits resume_delay_s (counted from the tick after it began; paused
##    while moving), then continues where the routine left off, at the same waypoint index:
##      DWELL and still on the waypoint cell: the dwell continues with its remaining wait, and
##        the dwell facing is restored (the waypoint's face, or the current look_around turn).
##      anything else (WALK, START, STUCK, or moved off the waypoint): a fresh leg to the current
##        waypoint (_begin_leg): re-planned from ctx.cell, failure and re-plan counts and leg
##        avoid cells reset, arriving at once if already there.
##  - face_toward(from, to): the dominant axis of to - from; on a tie (|dx| == |dy|) the
##    horizontal axis wins. ZERO when from == to (no face is emitted then).
##
## Routine rules (T3):
##  - While ctx.moving is true: no routine action, and no routine timer runs (a step always
##    finishes before the routine decides anything).
##  - Leg: walking to the current waypoint. Beginning a leg resets the leg state (failure count,
##    re-plan count, leg avoid cells). If ctx.cell is the target the NPC arrives at once;
##    otherwise it plans with GridPath.find_path(grid, cell, target, avoid + leg avoid).
##  - WALK, each tick (not moving): arrived when ctx.cell == target. Otherwise the planned path
##    is trimmed up to and including ctx.cell, and if the next path cell is not 4-adjacent to
##    ctx.cell (displaced, or the path ran out) it re-plans from ctx.cell (this does not count
##    as a blocked re-plan). Then it emits one step toward the next path cell.
##  - Arrival: DWELL for the waypoint's wait_s, counted from the tick after arrival (wait_s 0
##    advances on the next tick). sit / stand / idle with a non-empty "face" emit one face action
##    on the arrival tick. look_around emits LOOK_AROUND_SEQUENCE[0] on arrival, then turn k at
##    dwell time >= k * wait_s / 4 (the wait split evenly), so the whole sequence shows for any
##    wait_s > 0; at most one turn per tick, a large dt jumps to the latest turn. When the wait
##    has elapsed it advances the index (wrapping) and begins the next leg in the same tick.
##  - Blocked (owner clarification 1; design §3 Collisions; A-016 tuned after the T9 visual
##    check): step_result(false) counts one consecutive failure and remembers the blocking cell
##    (the cell the step targeted). Each failure waits blocked_retry_s, then:
##      failures < blocked_retries: retry the same step.
##      failures == blocked_retries, fewer than blocked_replans re-plans this leg: add the
##        blocking cell to the leg's avoid cells and re-plan, avoiding EVERY blocking cell seen
##        on this leg plus the setup avoid cells. The avoid set only grows during a leg, so a
##        re-plan never routes back through an earlier blocker (no back-and-forth). Failures
##        reset to 0, the re-plan count goes up by one, and it steps along the new path. If the
##        leg's avoid set leaves no path, skip the waypoint.
##      failures == blocked_retries, blocked_replans re-plans already used this leg: skip.
##    So each round of blocked_retries failed attempts in a row earns one re-plan, up to blocked_replans
##    per leg. A successful step resets the failure count, not the leg's re-plan count, so the
##    work per leg is bounded (at most (blocked_replans + 1) * blocked_retries blocked steps),
##    and runtime occupancy is respected without pushing, overlapping or teleporting. A blocking
##    cell that is the target itself is still targeted by the re-plan (GridPath waives avoid for
##    the target), so a taken waypoint ends in a skip once the budget is used.
##  - Skip: advance the index (wrapping) and begin the next leg in the same tick.
##  - Unreachable (no path when a leg begins or re-plans after displacement): STUCK (IDLE) with
##    no action for blocked_retry_s, then skip. When no waypoint is reachable it stays IDLE and
##    tries the next waypoint every blocked_retry_s, cycling the index, never stepping. A tick
##    does at most one skip and at most two path plans, so it never loops.
##  - Deterministic: the same setup and the same sequence of tick/step_result calls always give
##    the same actions and states. EPSILON absorbs float drift in timer comparisons.
## start_cooldown() -> void: sets the cooldown to a fresh full cooldown_s (even when one is
## running) and disarms the greeting. Safe to call at any time. Entering NOTICING and closing a
## conversation call it; it is also published for the encounter lane's S3 resume, so Emma
## doesn't greet at once after an encounter. The greeting re-arms only when the cooldown has run
## out AND the player is outside notice_radius.
## Queries: get_state(), get_phase(), state_name(s), get_waypoint_index(), get_waypoint_count(),
## get_current_target(), get_current_waypoint(), get_planned_path() (a copy; named so it never
## reads like Node.get_path()), get_failure_count(), get_replan_count(), has_replanned()
## (get_replan_count() > 0), get_leg_avoid(),
## is_waiting_to_retry(), get_wait_left(), get_routine(), is_on_cooldown(),
## get_cooldown_left(), is_greeting_armed(), get_notice_bubble(), static face_toward(from, to).
##
## Greeting authorization (npc-m5 T1, D-191; additive, nothing above changes without it). tick() accepts one more
## optional ctx key, "greeting_authorizer": a Callable() -> int returning an NpcRoutine.Greet value. It is called at most
## once per tick, at the one instant the routine would otherwise enter NOTICING (armed, off cooldown, player near, not
## moving, not interacting, in a routine state), and nowhere else:
##   Greet.GRANT    enter NOTICING exactly as before (the cooldown starts, the face and the bubble are emitted).
##   Greet.HOLD     nothing is consumed: no state change, no cooldown, still armed, the NPC keeps walking and asks again
##                  on its next tick.
##   Greet.FORFEIT  this approach's greeting is discarded: disarmed, no cooldown, no bubble. The usual re-arm rule applies
##                  (the cooldown is 0, so it re-arms on the first tick on which the player is not near).
## No "greeting_authorizer" key: every tick behaves exactly as before (the greeting is granted). A key that is present but
## is not a valid Callable, or whose result is not a Greet value, is a HOLD, never a silent grant (a gate-backed request that
## cannot be answered must not greet).
## wants_greeting(cell, player) -> bool: true exactly when the routine would ask now: armed, off cooldown, near, and in
## IDLE / MOVING_TO_WAYPOINT / AMBIENT_ACTIVITY (ignores ctx.moving: the caller adds that).
## is_player_near(cell, player) -> bool: the notice-radius test the routine itself uses.
## end_notice() -> void: NOTICING -> RETURNING_TO_ROUTINE (the cooldown that started at the bubble keeps running); any
## other state: nothing. Used to hush a greeting when a conversation starts elsewhere.
## revoke_greeting() -> bool: undoes the NOTICING that THIS tick's GRANT began (state, arming and cooldown restored as they
## were before it), true when it did. Only valid between that tick and the next one; later it does nothing and returns false.
## The actor calls it when a conversation began before the bubble could be shown (a re-entrant signal callback).
##
## set_notice_bubble(text) -> void (art-pass-1 follow-up, additive): replaces the notice bubble text for
## the running routine; "" keeps NOTICING (she still turns to the player) but shows no bubble. Nothing
## else changes: the cooldown, the arming and the states are as before. The encounter lane uses it so
## a finished meeting is not greeted again with the encounter's own opening line.
extends RefCounted

const Self := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")

## Spec 03 §6 state names. The first three are routine states, the last three player-aware.
enum State { IDLE, MOVING_TO_WAYPOINT, AMBIENT_ACTIVITY, NOTICING_PLAYER, INTERACTING, RETURNING_TO_ROUTINE }
## The routine's own progress (see the header).
enum Phase { START, WALK, DWELL, STUCK }
## The answer to a greeting request (the ctx "greeting_authorizer", see the header).
enum Greet { GRANT, HOLD, FORFEIT }

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## ctx key of the greeting authorizer (a Callable() -> Greet).
const KEY_AUTHORIZER: String = "greeting_authorizer"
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
var _notice_bubble: String = ""

var _state: State = State.IDLE
var _phase: Phase = Phase.START
var _index: int = 0
var _path: Array[Vector2i] = []
## Direction of the last step or face this routine emitted (ZERO = none yet).
var _last_dir: Vector2i = Vector2i.ZERO

# DWELL
var _wait_left: float = 0.0
var _dwell_elapsed: float = 0.0
var _look_step: int = -1

# STUCK
var _stuck_left: float = 0.0

# The current leg (walking to the current waypoint). Reset by _reset_leg().
var _leg_avoid: Array[Vector2i] = []
var _fail_count: int = 0
var _replans: int = 0  # blocked re-plans used on this leg
var _retrying: bool = false
var _retry_left: float = 0.0
var _blocked_cell: Vector2i = NO_CELL
var _pending_cell: Vector2i = NO_CELL  # target of the outstanding step action

# Player-aware (T4)
var _armed: bool = true
var _cooldown_left: float = 0.0
var _notice_elapsed: float = 0.0
var _resume_left: float = 0.0
# Undo record of the NOTICING this tick began (revoke_greeting): armed, cooldown_left, valid.
var _undo_armed: bool = false
var _undo_cooldown: float = 0.0
var _undo_valid: bool = false


## Configures the routine (see the header). Returns false, changing nothing, when invalid.
func setup(waypoints: Array[Dictionary], routine: Dictionary, grid: WorldGrid,
		avoid: Array[Vector2i] = [], start_index: int = 0, notice_bubble: String = "") -> bool:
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
	_notice_bubble = notice_bubble
	_index = start_index
	_path.clear()
	_last_dir = Vector2i.ZERO
	_wait_left = 0.0
	_dwell_elapsed = 0.0
	_look_step = -1
	_stuck_left = 0.0
	_armed = true
	_cooldown_left = 0.0
	_notice_elapsed = 0.0
	_resume_left = 0.0
	_reset_leg()
	_set_phase(Phase.START)
	return true


## Advances time by `dt` seconds. See the header for ctx and the returned actions.
func tick(dt: float, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _waypoints.is_empty():
		return out
	dt = maxf(dt, 0.0)
	_undo_valid = false
	var cell: Vector2i = _ctx_vec(ctx, "cell", NO_CELL)
	var player: Vector2i = _ctx_vec(ctx, "player_cell", NO_CELL)
	var moving: bool = ctx.get("moving", false) == true
	var facing: Vector2i = _ctx_vec(ctx, "facing", _last_dir)
	# (1) The cooldown always runs.
	if _cooldown_left > 0.0:
		_cooldown_left -= dt
		if _cooldown_left <= EPSILON:
			_cooldown_left = 0.0
	# (2) Re-arm: the cooldown is over AND the player isn't near, in any state but INTERACTING.
	# NOTICING_PLAYER is allowed: a notice ends whenever the player is away, so a huge tick that
	# runs the cooldown out must not skip the re-arm just before that notice ends.
	if not _armed and cell != NO_CELL and not is_on_cooldown() and not _is_near(cell, player) \
			and _state != State.INTERACTING:
		_armed = true
	# (3) Interacting wins over everything, in any state.
	if ctx.get("interacting", false) == true:
		if _state != State.INTERACTING:
			_state = State.INTERACTING
			_armed = false
		if not moving:
			_face_player(cell, player, facing, out)
		return out
	# (4) The current state's handler.
	match _state:
		State.INTERACTING:
			_start_returning()  # the talk just ended; emits nothing this tick
			start_cooldown()    # a closed conversation starts a fresh full cooldown
		State.NOTICING_PLAYER:
			_tick_noticing(dt, cell, player, moving, facing, out)
		State.RETURNING_TO_ROUTINE:
			_tick_returning(dt, cell, moving, out)
		_:
			if not moving and _can_notice(cell, player):
				match _authorize(ctx):
					Greet.GRANT:
						_enter_noticing(cell, player, facing, out)
					Greet.FORFEIT:
						_armed = false  # this approach is spent: no cooldown, it re-arms once the player is away
						_tick_routine(dt, cell, moving, out)
					_:
						_tick_routine(dt, cell, moving, out)  # HOLD: nothing is consumed
			else:
				_tick_routine(dt, cell, moving, out)
	return out


## Starts a FRESH full cooldown (cooldown_s, even when one is already running) and disarms the
## greeting (it re-arms once the cooldown is over and the player is outside notice_radius).
## Safe to call at any time; published for the encounter lane's S3 resume (see the header).
func start_cooldown() -> void:
	_cooldown_left = maxf(float(_routine["cooldown_s"]), 0.0)
	_armed = false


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


## The unit direction from `from` toward `to` along the dominant axis (ties: horizontal), or
## Vector2i.ZERO when the cells are equal.
static func face_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var d: Vector2i = to - from
	if d == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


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


## Blocked re-plans used on the current leg (0..blocked_replans).
func get_replan_count() -> int:
	return _replans


## True once the current leg has used at least one blocked re-plan.
func has_replanned() -> bool:
	return _replans > 0


## A copy of the current leg's extra avoid cells: every blocking cell its re-plans have added,
## in order ([] on a fresh leg).
func get_leg_avoid() -> Array[Vector2i]:
	return _leg_avoid.duplicate()


## True while waiting blocked_retry_s after a blocked step.
func is_waiting_to_retry() -> bool:
	return _retrying


## Seconds of dwell left at the current waypoint (0 outside the DWELL phase). Kept, not
## running, while a player-aware state suspends the dwell.
func get_wait_left() -> float:
	return maxf(_wait_left, 0.0) if _phase == Phase.DWELL else 0.0


## A copy of the routine block in use (defaults filled in).
func get_routine() -> Dictionary:
	return _routine.duplicate(true)


## True while the greeting cooldown runs (noticing suppressed): it starts at the greeting bubble,
## and a closed conversation starts a fresh one.
func is_on_cooldown() -> bool:
	return _cooldown_left > EPSILON


func get_cooldown_left() -> float:
	return _cooldown_left


## True when the next qualifying approach will be noticed with a bubble.
func is_greeting_armed() -> bool:
	return _armed


func get_notice_bubble() -> String:
	return _notice_bubble


func set_notice_bubble(text: String) -> void:
	_notice_bubble = text


## True exactly when the routine would ask for a greeting now (see the header).
func wants_greeting(cell: Vector2i, player: Vector2i) -> bool:
	if _waypoints.is_empty() or not _can_notice(cell, player):
		return false
	return _state == State.IDLE or _state == State.MOVING_TO_WAYPOINT or _state == State.AMBIENT_ACTIVITY


func is_player_near(cell: Vector2i, player: Vector2i) -> bool:
	return _is_near(cell, player)


## NOTICING -> RETURNING_TO_ROUTINE; anything else does nothing (see the header).
func end_notice() -> void:
	if _state == State.NOTICING_PLAYER:
		_start_returning()


## Undoes the NOTICING this tick's GRANT began (see the header).
func revoke_greeting() -> bool:
	if not _undo_valid or _state != State.NOTICING_PLAYER:
		return false
	_undo_valid = false
	_armed = _undo_armed
	_cooldown_left = _undo_cooldown
	_notice_elapsed = 0.0
	_set_phase(_phase)  # back to the routine state that goes with the phase
	return true


# --- Player-aware handlers (T4) ----------------------------------------------------------------

func _can_notice(cell: Vector2i, player: Vector2i) -> bool:
	return _armed and not is_on_cooldown() and _is_near(cell, player)


func _is_near(cell: Vector2i, player: Vector2i) -> bool:
	if cell == NO_CELL or player == NO_CELL:
		return false
	return WorldGrid.manhattan(cell, player) <= int(_routine["notice_radius"])


func _enter_noticing(cell: Vector2i, player: Vector2i, facing: Vector2i, out: Array[Dictionary]) -> void:
	_undo_armed = _armed
	_undo_cooldown = _cooldown_left
	_undo_valid = true
	_state = State.NOTICING_PLAYER
	start_cooldown()  # the cooldown starts at the greeting bubble (and disarms the greeting)
	_notice_elapsed = 0.0
	_face_player(cell, player, facing, out)
	if not _notice_bubble.is_empty():
		out.append({"bubble": _notice_bubble})


func _tick_noticing(dt: float, cell: Vector2i, player: Vector2i, moving: bool, facing: Vector2i,
		out: Array[Dictionary]) -> void:
	if moving:
		return
	_notice_elapsed += dt
	if not _is_near(cell, player) or _notice_elapsed >= float(_routine["notice_max_s"]) - EPSILON:
		_start_returning()
		return
	_face_player(cell, player, facing, out)


func _tick_returning(dt: float, cell: Vector2i, moving: bool, out: Array[Dictionary]) -> void:
	if moving or cell == NO_CELL:
		return
	_resume_left -= dt
	if _resume_left > EPSILON:
		return
	_resume_left = 0.0
	if _phase == Phase.DWELL and cell == get_current_target():
		_set_phase(Phase.DWELL)  # the remaining wait and look_around step are kept
		_emit_dwell_face(out)
	else:
		_begin_leg(cell, out)


## Leaves NOTICING or INTERACTING: RETURNING_TO_ROUTINE. The cooldown is not touched here: a
## notice's cooldown started at the bubble, and only a closed conversation starts a fresh one.
func _start_returning() -> void:
	_state = State.RETURNING_TO_ROUTINE
	_resume_left = maxf(float(_routine["resume_delay_s"]), 0.0)


## Emits a face toward the player when it is known and the NPC isn't already facing them.
func _face_player(cell: Vector2i, player: Vector2i, facing: Vector2i, out: Array[Dictionary]) -> void:
	if cell == NO_CELL or player == NO_CELL:
		return
	var dir: Vector2i = face_toward(cell, player)
	if dir == Vector2i.ZERO or dir == facing:
		return
	_emit_face(dir, out)


# --- Routine handlers (one per phase) ----------------------------------------------------------

func _tick_routine(dt: float, cell: Vector2i, moving: bool, out: Array[Dictionary]) -> void:
	if moving or cell == NO_CELL:
		return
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
			if _replans >= _max_replans():
				_skip(cell, out)
				return
			_replans += 1
			_fail_count = 0
			if not _blocked_cell in _leg_avoid:  # the leg's blockers accumulate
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
		_emit_face(LOOK_AROUND_SEQUENCE[k], out)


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
	_wait_left = _wait_s(_waypoints[_index])
	_dwell_elapsed = 0.0
	_look_step = 0 if _activity(_waypoints[_index]) == ACTIVITY_LOOK_AROUND else -1
	_set_phase(Phase.DWELL)
	_emit_dwell_face(out)


## The dwell's facing: the current look_around turn, else the waypoint's face (if any).
func _emit_dwell_face(out: Array[Dictionary]) -> void:
	var wp: Dictionary = _waypoints[_index]
	if _activity(wp) == ACTIVITY_LOOK_AROUND:
		_emit_face(LOOK_AROUND_SEQUENCE[maxi(_look_step, 0)], out)
		return
	var face: String = str(wp.get("face", ""))
	if FACE_DIRS.has(face):
		_emit_face(FACE_DIRS[face], out)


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
	_last_dir = _path[0] - cell
	out.append({"step": _last_dir})


func _emit_face(dir: Vector2i, out: Array[Dictionary]) -> void:
	_last_dir = dir
	out.append({"face": dir})


## Plans from `cell` to the current waypoint, avoiding the setup avoid cells plus this leg's.
func _plan(cell: Vector2i) -> bool:
	var avoid: Array[Vector2i] = _avoid.duplicate()
	avoid.append_array(_leg_avoid)
	_path = GridPath.find_path(_grid, cell, get_current_target(), avoid)
	return not _path.is_empty()


func _reset_leg() -> void:
	_leg_avoid.clear()
	_fail_count = 0
	_replans = 0
	_retrying = false
	_retry_left = 0.0
	_blocked_cell = NO_CELL
	_pending_cell = NO_CELL


## Sets the routine phase and the routine state that goes with it.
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

## The greeting verdict for this tick (see the header): GRANT without an authorizer key, else the callable's answer;
## an invalid callable or answer is a HOLD.
func _authorize(ctx: Dictionary) -> Greet:
	if not ctx.has(KEY_AUTHORIZER):
		return Greet.GRANT
	var authorizer: Variant = ctx[KEY_AUTHORIZER]
	if not authorizer is Callable or not (authorizer as Callable).is_valid():
		return Greet.HOLD
	var answer: Variant = (authorizer as Callable).call()
	if answer is int and answer in [Greet.GRANT, Greet.HOLD, Greet.FORFEIT]:
		return answer as Greet
	return Greet.HOLD


func _retry_s() -> float:
	return maxf(float(_routine["blocked_retry_s"]), 0.0)


func _retries() -> int:
	return maxi(int(_routine["blocked_retries"]), 1)


func _max_replans() -> int:
	return maxi(int(_routine["blocked_replans"]), 1)


static func _ctx_vec(ctx: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var value: Variant = ctx.get(key, fallback)
	return value if value is Vector2i else fallback


static func _wait_s(wp: Dictionary) -> float:
	return maxf(float(wp.get("wait_s", 0.0)), 0.0)


static func _activity(wp: Dictionary) -> String:
	return str(wp.get("activity", ACTIVITY_IDLE))
