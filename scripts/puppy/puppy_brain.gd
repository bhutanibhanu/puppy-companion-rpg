## The puppy behavior FSM (puppy-m1 T3; design.md "Brain", owner clarifications 1-4). A pure,
## deterministic RefCounted: no node, no timers, no GameState, no RNG. Time passes only through
## `tick(dt, ctx)`. It decides; a controller (DogController) carries the decisions out and owns
## all movement, facing, hop tweens and emote labels.
## Reference it as `const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")` (D-017).
##
## States. A base state (FOLLOW, IDLE or HELD) plus a REACT overlay:
##  - get_base_state(): FOLLOW / IDLE / HELD. get_state(): REACT while a reaction runs, else the
##    base state. `state_changed(old_state, new_state)` fires whenever get_state() changes.
##  - FOLLOW: trail-follow does the moving. Entered at once (still timer reset) whenever a tick's
##    ctx has `leader_moving` true or `settled` false, from any non-held state. While settled and
##    the leader is still, still time accumulates; at >= `idle_delay_s` (BehaviorData timing) the
##    base becomes IDLE with a fresh idle stretch (idle timer 0, cycle count 0, activity none).
##  - IDLE: while a reaction runs, every idle timer pauses and no action is emitted. Otherwise:
##    the idle emote (if any) counts down; if a sniff_back is pending, `sniff_s` is counted and
##    then one "sniff_back" is emitted; else the idle timer runs and every `get_interval()`
##    seconds one idle action is emitted for get_idle_action() (sniff -> "sniff_out",
##    stay_close -> "face_leader", hop -> "hop"). Every second action of an idle stretch (cycles
##    2, 4, ...) also starts an idle emote of get_reaction_emote() for `react_s`. The idle emote
##    is not REACT: get_state() stays IDLE, it only shows through get_emote_kind(). Leaving IDLE
##    cancels the idle emote, a pending sniff_back, an unanswered sniff_out and the idle activity
##    (see describe_key() below).
##  - HELD: externally driven (hooks). tick() emits nothing and never changes the base state; no
##    timer or reaction expiry leaves HELD (owner clarification 2). Only release() does (-> FOLLOW,
##    timers reset). hold() cancels a pending sniff_back and any idle emote.
##  - REACT overlay (owner clarification 3): react(kind) with a valid emote kind runs a reaction
##    for `react_s` in any base state, HELD included, without touching the base state. A new
##    reaction replaces a running one. The reaction counts down at the start of each tick; when it
##    ends, get_state() is the base state as re-evaluated meanwhile (FOLLOW if the leader moved,
##    still HELD if held). Following never pauses for a reaction; only idle actions do.
##
## tick(dt, ctx) -> Array[Dictionary]: ctx keys (missing = false):
##   "leader_moving": bool  the leader is mid-step (or just stepped).
##   "settled": bool        the dog is idle on the grid, its trail is empty and the leader is
##                          still. The controller must keep reporting settled while the dog
##                          carries out the brain's own sniff_out / sniff_back steps, or the
##                          brain drops back to FOLLOW mid-sniff.
## Returned actions (a fresh array, usually empty, at most one action per tick):
##   {"type": "sniff_out", "index": int}  try a 1-tile step to choose_sniff_cell(..., index) and
##       report back with sniff_result(moved). `index` is a per-brain counter (0, 1, 2, ...), never
##       reset, so successive sniffs try different directions.
##   {"type": "sniff_back"}   `sniff_s` after sniff_result(true): step back to the rest cell (if it
##       was taken meanwhile, stay; trail-follow picks the dog up on the next leader step).
##   {"type": "face_leader"}  stay_close: turn to face the leader, no grid movement.
##   {"type": "hop"}          hop: a visual hop, no grid movement.
##   {"type": "lie_down"}     tired only (see Conditions): lie down in place, no grid movement.
## sniff_result(moved): answers the last sniff_out (ignored if none is outstanding). moved: a
##   sniff_back becomes pending. Not moved: the stationary variant (sniffing in place), no
##   sniff_back.
##
## end_activity(activity) -> bool: the controller reports that a visible idle activity is over
##   (owner clarification 3, QA round 1 F2). Ends it only when `activity` is the current one;
##   returns true if it ended. The controller calls end_activity("sniff") once the sniff_back step
##   finished, or at once when that step can't be taken (no rest cell, not adjacent, taken, the
##   step refused), and end_activity("hop") when the hop tween ends (or can't run). A sniff can't
##   be ended while its sniff_out is unanswered or its sniff_back is still pending (ignored, false).
##
## Conditions (puppy-m2 T4, design.md 4.2, 4.3): set_conditions(stressed, tired) stores two flags
## the controller feeds from PuppyNeeds each tick. Setting them changes no state and emits no
## action. They matter in IDLE only; FOLLOW and HELD ignore them (HELD: no action, no state change).
## With both false everything above is unchanged.
##  - stressed: the idle action is "face_leader" (stay_close) whatever the flavor's own, and the
##    idle emote of every second action is "uneasy" instead of the flavor's reaction emote. An
##    action or emote already started is not cancelled; the temperament's own return from the next
##    cycle once it clears.
##  - tired: while tired, in IDLE, with no sniff mid-flight (sniff_out unanswered, sniff_back
##    pending, or the "sniff" activity not yet ended: a sniff finishes first) and no reaction
##    running, idle time counts up; at >= lie down delay (set_lie_down_after(), default
##    DEFAULT_LIE_DOWN_AFTER_S, the needs.json energy.lie_down_after_s) one {"type": "lie_down"}
##    is emitted, the activity becomes "lie_down" and a "sleepy" idle emote shows for `react_s`.
##    The count restarts when the stretch starts and while the puppy is not tired. Once lying, no
##    further idle action is emitted (the activity persists, even if tired clears) until the stretch
##    ends: the leader moves (the disturbance rule returns the base to FOLLOW, which resets the
##    activity). A rested puppy never lies down. When both flags are on, lie_down wins.
##
## describe_key() (a BehaviorData.DESCRIBE_KEYS key) matches what is visible: "react_<kind>"
## while a reaction runs; HELD -> "held" / "held_approach" / "held_retreat" per
## set_held_action(); FOLLOW -> "follow"; IDLE -> the idle activity in progress, else "idle":
##   - none yet, or the last one is over: "idle".
##   - sniff (moved): "idle_sniff" from the sniff_out (also while its result is outstanding)
##     through the sniff_back, until end_activity("sniff").
##   - sniff that couldn't move (sniff_result(false)): "idle_sniff_in_place" for `sniff_s`, timed
##     by the brain itself, then "idle".
##   - hop: "idle_hop" until end_activity("hop"). Safety net: the brain also ends it after
##     HOP_MAX_S of idle time (far longer than the controller's 0.2 s tween), so a lost tween end
##     never leaves the describe text stuck on hopping.
##   - face_leader: "idle_stay_close", a standing posture, for the rest of the idle stretch (until
##     the next idle action or leaving IDLE).
##   - lie_down: "idle_lie_down" for the rest of the idle stretch (until leaving IDLE).
##   The brain's activity timers (in-place sniff, hop safety net) are idle timers: they pause while
##   a reaction runs. A reaction over an activity shows the reaction; after it, describe_key()
##   shows whatever the activity status is then. A new idle action replaces the activity; leaving
##   IDLE ends it.
##
## choose_sniff_cell() is the pure, deterministic sniff target rule (owner clarification 1):
## WorldGrid.DIRECTIONS_4 starting at index % 4, cycling; the first neighbor that is not the
## leader's cell, not excluded (doors), not blocked for the dog (solid, occupied, out of bounds)
## and within Manhattan 2 of the leader (TrailFollow's bridge can always walk it back while the
## rest cell is free). NO_CELL when none: the controller then reports sniff_result(false).
## choose_investigate_cell() applies the same rules to a discovery's one step (see its comment).
##
## Extensibility (owner clarification 4): tick() matches on the base state and calls one handler
## per state (_tick_follow, _tick_idle, _tick_held). A later milestone can add base states (e.g.
## ROAM, FLEE for off-leash behavior) as new enum values plus handlers without reworking these.
## No such state exists here.
##
## Flavor (data/puppy/temperaments.json `flavor`): idle_action and reaction_emote through the
## BehaviorData flavor helpers (fallbacks stay_close / curious), idle_look_around_interval_s
## (a number > 0, else FALLBACK_INTERVAL_S). All presentational, never success (spec 01 §2C).
extends RefCounted

const Self := preload("res://scripts/puppy/puppy_brain.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

## Base states plus the REACT overlay (only ever reported by get_state()).
enum State { FOLLOW, IDLE, REACT, HELD }

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## Used when the flavor has no valid idle_look_around_interval_s.
const FALLBACK_INTERVAL_S: float = 3.0
## Valid set_held_action() kinds.
const HELD_ACTIONS: Array[String] = ["hold", "approach", "retreat"]
## Sniff targets stay within this Manhattan distance of the leader (bridgeable back, D-032).
const SNIFF_MAX_LEADER_DISTANCE: int = 2
## Float slack for timer comparisons, so e.g. 1.2 - 1.15 - 0.05 counts as expired.
const EPSILON: float = 0.000001
## Safety net: idle seconds after which a hop counts as over even if end_activity("hop") never
## came (the controller's tween takes 0.2 s). Presentational.
const HOP_MAX_S: float = 0.5
## Idle seconds a tired puppy waits before lying down unless set_lie_down_after() says otherwise
## (matches data/puppy/needs.json energy.lie_down_after_s; the controller passes the data's value).
const DEFAULT_LIE_DOWN_AFTER_S: float = 2.5

## Idle activities (what IDLE is showing), mapped to describe keys.
const _ACTIVITY_NONE: String = ""
const _ACTIVITY_DESCRIBE: Dictionary = {
	"": "idle",
	"sniff": "idle_sniff",
	"sniff_in_place": "idle_sniff_in_place",
	"stay_close": "idle_stay_close",
	"hop": "idle_hop",
	"lie_down": "idle_lie_down",
}
const _HELD_DESCRIBE: Dictionary = {
	"hold": "held",
	"approach": "held_approach",
	"retreat": "held_retreat",
}
const _IDLE_ACTION_TYPE: Dictionary = {
	"sniff": "sniff_out",
	"stay_close": "face_leader",
	"hop": "hop",
}

signal state_changed(old_state: int, new_state: int)

var _data: BehaviorData = null
var _idle_action: String = BehaviorData.FALLBACK_IDLE_ACTION
var _reaction_emote: String = BehaviorData.FALLBACK_REACTION_EMOTE
var _interval: float = FALLBACK_INTERVAL_S

var _base: State = State.FOLLOW
var _visible: State = State.FOLLOW
var _still_s: float = 0.0
var _idle_s: float = 0.0
var _cycle_count: int = 0
var _activity: String = _ACTIVITY_NONE
var _activity_left: float = 0.0  # > 0: the activity ends by itself after this much idle time
var _sniff_index: int = 0
var _awaiting_sniff_result: bool = false
var _sniff_back_pending: bool = false
var _sniff_back_s: float = 0.0
var _idle_emote_kind: String = ""
var _idle_emote_left: float = 0.0
var _reaction_kind: String = ""
var _reaction_left: float = 0.0
var _held_action: String = "hold"
var _stressed: bool = false
var _tired: bool = false
var _lie_down_after_s: float = DEFAULT_LIE_DOWN_AFTER_S
var _lie_s: float = 0.0  # idle seconds counted toward lying down (tired, no sniff in flight)


## Sets the temperament flavor and the behavior data (null: BehaviorData.load_default()). Keeps
## the current state; only the parameters change.
func configure(flavor: Dictionary, data: BehaviorData = null) -> void:
	_data = data if data != null else BehaviorData.load_default()
	_idle_action = BehaviorData.flavor_idle_action(flavor)
	_reaction_emote = BehaviorData.flavor_reaction_emote(flavor)
	_interval = FALLBACK_INTERVAL_S
	var interval: Variant = flavor.get("idle_look_around_interval_s")
	if (interval is float or interval is int) and float(interval) > 0.0:
		_interval = float(interval)


func get_idle_action() -> String:
	return _idle_action


## Stores the stressed / tired flags (see the header). Changes no state and emits no action.
func set_conditions(stressed: bool, tired: bool) -> void:
	_stressed = stressed
	_tired = tired


func is_stressed() -> bool:
	return _stressed


func is_tired() -> bool:
	return _tired


## Idle seconds a tired puppy waits before lying down. A number >= 0 is taken; anything else is
## ignored with a warning (returns false). The controller passes NeedsData's lie_down_after_s.
func set_lie_down_after(seconds: float) -> bool:
	if is_nan(seconds) or is_inf(seconds) or seconds < 0.0:
		push_warning("PuppyBrain: invalid lie down delay %s" % seconds)
		return false
	_lie_down_after_s = seconds
	return true


func get_lie_down_after() -> float:
	return _lie_down_after_s


func get_reaction_emote() -> String:
	return _reaction_emote


## Seconds between idle actions.
func get_interval() -> float:
	return _interval


## The behavior data in use (loads the default file on first use if configure() wasn't called).
func get_data() -> BehaviorData:
	if _data == null:
		_data = BehaviorData.load_default()
	return _data


## REACT while a reaction runs, else the base state.
func get_state() -> State:
	return State.REACT if _is_reacting() else _base


## FOLLOW, IDLE or HELD.
func get_base_state() -> State:
	return _base


static func state_name(s: int) -> String:
	var key: Variant = State.find_key(s)
	return str(key) if key != null else "UNKNOWN"


func is_held() -> bool:
	return _base == State.HELD


## Advances time by `dt` seconds. See the header for ctx and the returned actions.
func tick(dt: float, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	dt = maxf(dt, 0.0)
	if _is_reacting():
		_reaction_left -= dt
		if _reaction_left <= EPSILON:
			_end_reaction()
		_sync_visible()
	match _base:
		State.FOLLOW:
			_tick_follow(dt, ctx, out)
		State.IDLE:
			_tick_idle(dt, ctx, out)
		State.HELD:
			_tick_held(dt, ctx, out)
	_sync_visible()
	return out


## Answers the outstanding sniff_out: moved -> a sniff_back becomes pending; not moved -> the
## stationary variant. Ignored when no sniff_out is outstanding (e.g. the dog left IDLE).
func sniff_result(moved: bool) -> void:
	if not _awaiting_sniff_result or _base != State.IDLE:
		return
	_awaiting_sniff_result = false
	if moved:
		_activity = "sniff"
		_sniff_back_pending = true
		_sniff_back_s = 0.0
	else:
		_set_activity("sniff_in_place", get_data().get_timing("sniff_s"))


## Ends the current idle activity if it is `activity` ("sniff", "sniff_in_place", "stay_close",
## "hop"); describe_key() is then "idle". A sniff isn't over while its sniff_out is unanswered or
## its sniff_back is pending (ignored). Returns true if it ended. See the header.
func end_activity(activity: String) -> bool:
	if _activity == _ACTIVITY_NONE or activity != _activity:
		return false
	if activity == "sniff" and (_awaiting_sniff_result or _sniff_back_pending):
		return false
	_set_activity(_ACTIVITY_NONE)
	return true


## The current idle activity ("" when none): "sniff", "sniff_in_place", "stay_close" or "hop".
func get_activity() -> String:
	return _activity


## Starts (or replaces) a reaction of `kind` for `react_s`, in any base state. Returns false and
## changes nothing (with a warning) when `kind` isn't a BehaviorData dog emote kind.
func react(kind: String) -> bool:
	if not BehaviorData.is_dog_emote_kind(kind):
		push_warning("PuppyBrain: unknown reaction kind \"%s\"" % kind)
		return false
	_reaction_kind = kind
	_reaction_left = get_data().get_timing("react_s")
	_sync_visible()
	return true


## Enters HELD: cancels idle work (pending sniff_back, outstanding sniff, idle emote) and resets
## the held action to "hold". A running reaction keeps running.
func hold() -> void:
	_held_action = "hold"
	_set_base(State.HELD)
	_sync_visible()


## What the held dog is doing, for describe_key(): "hold", "approach" or "retreat". Ignored
## (returns false) unless HELD; an unknown kind is ignored with a warning.
func set_held_action(kind: String) -> bool:
	if not kind in HELD_ACTIONS:
		push_warning("PuppyBrain: unknown held action \"%s\"" % kind)
		return false
	if _base != State.HELD:
		return false
	_held_action = kind
	return true


## Leaves HELD for FOLLOW with fresh timers. False (nothing changes) if not held.
func release() -> bool:
	if _base != State.HELD:
		return false
	_held_action = "hold"
	_set_base(State.FOLLOW)
	_sync_visible()
	return true


## The running reaction's kind, else the running idle emote's kind, else "".
func get_emote_kind() -> String:
	if _is_reacting():
		return _reaction_kind
	if _idle_emote_left > EPSILON:
		return _idle_emote_kind
	return ""


## The BehaviorData describe key for what is visible right now (see the header).
func describe_key() -> String:
	if _is_reacting():
		return "react_" + _reaction_kind
	match _base:
		State.HELD:
			return _HELD_DESCRIBE[_held_action]
		State.IDLE:
			return _ACTIVITY_DESCRIBE[_activity]
	return "follow"


## The sniff target next to `dog_cell` for sniff number `index`, or NO_CELL (see the header).
static func choose_sniff_cell(grid: WorldGrid, dog_cell: Vector2i, leader_cell: Vector2i,
		excluded: Array[Vector2i], actor: Object, index: int) -> Vector2i:
	var count: int = WorldGrid.DIRECTIONS_4.size()
	var start: int = posmod(index, count)
	for i: int in count:
		var candidate: Vector2i = dog_cell + WorldGrid.DIRECTIONS_4[(start + i) % count]
		if not _sniff_cell_allowed(grid, candidate, leader_cell, excluded, actor):
			continue
		return candidate
	return NO_CELL


## The one investigation step toward `target_cell` (puppy-m2 T11, a discovery): among the cells
## choose_sniff_cell() allows (not the leader's cell, not an excluded door cell, not blocked for the
## dog, within SNIFF_MAX_LEADER_DISTANCE of the leader) the one that strictly reduces the Manhattan
## distance to `target_cell`; the lowest resulting distance wins, ties go to the first in
## WorldGrid.DIRECTIONS_4 order. NO_CELL when none does (also when the dog is already on the target).
## Pure and deterministic.
static func choose_investigate_cell(grid: WorldGrid, dog_cell: Vector2i, leader_cell: Vector2i,
		excluded: Array[Vector2i], actor: Object, target_cell: Vector2i) -> Vector2i:
	var best: Vector2i = NO_CELL
	var best_distance: int = WorldGrid.manhattan(dog_cell, target_cell)
	for dir: Vector2i in WorldGrid.DIRECTIONS_4:
		var candidate: Vector2i = dog_cell + dir
		if not _sniff_cell_allowed(grid, candidate, leader_cell, excluded, actor):
			continue
		var distance: int = WorldGrid.manhattan(candidate, target_cell)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best


## The rules every sniff or investigation cell must meet (see choose_sniff_cell()).
static func _sniff_cell_allowed(grid: WorldGrid, candidate: Vector2i, leader_cell: Vector2i,
		excluded: Array[Vector2i], actor: Object) -> bool:
	if candidate == leader_cell or candidate in excluded:
		return false
	if grid.is_blocked(candidate, actor):
		return false
	return WorldGrid.manhattan(candidate, leader_cell) <= SNIFF_MAX_LEADER_DISTANCE


# --- Per-state handlers (one per base state; add new states here) ------------------------------

func _tick_follow(dt: float, ctx: Dictionary, _out: Array[Dictionary]) -> void:
	if _disturbed(ctx):
		_still_s = 0.0
		return
	_still_s += dt
	if _still_s >= get_data().get_timing("idle_delay_s") - EPSILON:
		_set_base(State.IDLE)


func _tick_idle(dt: float, ctx: Dictionary, out: Array[Dictionary]) -> void:
	if _disturbed(ctx):
		_set_base(State.FOLLOW)
		return
	if _is_reacting():
		return
	if _activity_left > 0.0:
		_activity_left -= dt
		if _activity_left <= EPSILON:
			_set_activity(_ACTIVITY_NONE)
	if _idle_emote_left > 0.0:
		_idle_emote_left -= dt
		if _idle_emote_left <= EPSILON:
			_idle_emote_left = 0.0
			_idle_emote_kind = ""
	if _sniff_back_pending:
		_sniff_back_s += dt
		if _sniff_back_s >= get_data().get_timing("sniff_s") - EPSILON:
			_sniff_back_pending = false
			_sniff_back_s = 0.0
			out.append({"type": "sniff_back"})
		return
	if _activity == "lie_down":
		return  # lying until the stretch ends: no further idle action
	if not _tired:
		_lie_s = 0.0
	elif not _sniff_in_flight():
		_lie_s += dt
		if _lie_s >= _lie_down_after_s - EPSILON:
			_lie_s = 0.0
			_set_activity("lie_down")
			_idle_emote_kind = "sleepy"
			_idle_emote_left = get_data().get_timing("react_s")
			out.append({"type": "lie_down"})
			return
	_idle_s += dt
	if _idle_s < _interval - EPSILON:
		return
	_idle_s = 0.0
	_cycle_count += 1
	out.append(_idle_action_dict())
	if _cycle_count % 2 == 0:
		_idle_emote_kind = "uneasy" if _stressed else _reaction_emote
		_idle_emote_left = get_data().get_timing("react_s")


func _tick_held(_dt: float, _ctx: Dictionary, _out: Array[Dictionary]) -> void:
	pass  # HELD is externally driven: no actions, no transitions (owner clarification 2).


# --- Helpers -----------------------------------------------------------------------------------

func _disturbed(ctx: Dictionary) -> bool:
	return ctx.get("leader_moving", false) == true or ctx.get("settled", false) != true


## A sniff the brain must let finish before lying down.
func _sniff_in_flight() -> bool:
	return _awaiting_sniff_result or _sniff_back_pending or _activity == "sniff"


func _idle_action_dict() -> Dictionary:
	var idle_action: String = "stay_close" if _stressed else _idle_action
	var action: Dictionary = {"type": _IDLE_ACTION_TYPE[idle_action]}
	match idle_action:
		"sniff":
			action["index"] = _sniff_index
			_sniff_index += 1
			_awaiting_sniff_result = true
			_set_activity("sniff")
		"hop":
			_set_activity("hop", HOP_MAX_S)
		_:
			_set_activity(idle_action)
	return action


## Sets the idle activity; `duration` > 0 makes it end by itself after that much idle time.
func _set_activity(activity: String, duration: float = 0.0) -> void:
	_activity = activity
	_activity_left = maxf(duration, 0.0)


## Changes the base state and resets everything that belongs to a stretch of the old or new one.
func _set_base(s: State) -> void:
	_base = s
	_still_s = 0.0
	_idle_s = 0.0
	_lie_s = 0.0
	_cycle_count = 0
	_set_activity(_ACTIVITY_NONE)
	_awaiting_sniff_result = false
	_sniff_back_pending = false
	_sniff_back_s = 0.0
	_idle_emote_kind = ""
	_idle_emote_left = 0.0


func _is_reacting() -> bool:
	return _reaction_left > EPSILON


func _end_reaction() -> void:
	_reaction_kind = ""
	_reaction_left = 0.0


func _sync_visible() -> void:
	var now: State = get_state()
	if now == _visible:
		return
	var old: State = _visible
	_visible = now
	state_changed.emit(old, now)
