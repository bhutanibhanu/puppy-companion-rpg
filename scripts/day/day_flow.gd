## DayFlow (day-flow T8): the node that notices the first exit, saves the stats snapshot once and keeps
## the world phase right through WorldPhase (design §3, §4, §6, §7). T9 to T11 extend this same file
## with the end-of-walk prompt, the confirmed sequence and the card. A Node, no class_name (D-017);
## the Main lane installs it as a child (T12). Reference it as
## `const DayFlow := preload("res://scripts/day/day_flow.gd")`.
##
## Injectables, every one optional and read lazily (set them before the node enters the tree):
##   events             an object with the signals scene_changed(String), dialogue_started(String) and
##                      dialogue_ended(String): the Events autoload when null (tests inject a fresh
##                      `preload("res://scripts/core/events.gd").new()`; connections are made once in
##                      _enter_tree and dropped in _exit_tree, so a re-entry never doubles them).
##   router             the SceneRouter (needs `is_transitioning()`); used from T9 on, stored here.
##   ui                 the UI facade; used from T9 on, stored here.
##   state              GameState-like: get_flag, set_flag, is_encounter_completed, `flags` and
##                      `world_phase`. The GameState autoload when null.
##   world_phase        the npc lane's WorldPhase. DayFlow only ever calls `set_phase(phase)`. Built
##                      from the resolved state and events when null.
##   encounter_director anything with the signal encounter_completed(id, outcome, tags). Setting it
##                      connects the signal (and drops the old connection); it is dropped in _exit_tree
##                      and reconnected on re-entry.
##   puppy_getter       Callable returning the puppy node (Main.get_puppy) or null. DayFlow never caches
##                      the dog: it asks each time. Falls back to `dog`, then to nothing.
##   dog                a fixed puppy node (tests); used only when `puppy_getter` is not valid.
##   data               a DayData (used from T9 on, stored here).
##
## First exit. On the first scene_changed to any scene other than Outing.HOUSE_SCENE_ID, while
## `day1.walk_started` is not yet true, DayFlow sets `day1.walk_started` true and writes
## `day1.outing_snapshot` once, from the puppy's PuppyState (`dog.state`) through Outing.take_snapshot.
## The flag is the "first" marker, so a second exit (or a loaded save that already started) changes
## neither. With no usable puppy (no dog, a freed one, or one without a state) the flag is still
## recorded, the snapshot is NOT written, a warning is pushed, and nothing crashes. Rules that need
## deltas then do not match (`has_snapshot` false, design §5), and the snapshot is never retried later.
##
## Phase tracking. On dialogue_started, dialogue_ended, scene_changed and encounter_completed (after the
## first-exit step), DayFlow computes Outing.milestone_phase(state) and calls WorldPhase.set_phase only
## when Outing.advances(state.world_phase, target) is true: one world_phase_changed per change, never
## lowered, and an encounter finishing first goes straight to LATER_WALK. `refresh_phase()` is the same
## check, public. scripts/day/ never assigns `world_phase` (a source scan test enforces it).
##
## Pause-safety and sessions. Nothing here uses get_tree().create_timer or a bare process_frame await.
## Timed waits (T9 on) are tick-driven from `_process`, which a paused tree stops; `_session_seconds`
## is that clock (it advances only in `_process`, and `reset()` zeroes it). `_serial` is the session
## serial: `reset()` bumps it, so a coroutine written as
##     var serial: int = _serial
##     await something()
##     if not _is_current(serial):
##         return
## does nothing after a reset (the same trick HomeGates uses).
extends Node

const Outing := preload("res://scripts/day/outing.gd")
const WorldPhase := preload("res://scripts/npc/world_phase.gd")

## Emitted once, when the first exit is recorded.
signal walk_started

var router: Object = null
var ui: Object = null
var state: Object = null
var world_phase: Object = null
var puppy_getter: Callable = Callable()
var dog: Node = null
var data: Object = null
var events: Object = null
## Setting it connects `encounter_completed` once; an old director is disconnected first.
var encounter_director: Object = null:
	set(value):
		_disconnect_director()
		encounter_director = value
		if is_inside_tree():
			_connect_director()

## The session serial (see the header). Bumped by reset().
var _serial: int = 0
## Unpaused seconds of this session, advanced only by `_process`.
var _session_seconds: float = 0.0
var _connected_events: Object = null


func _enter_tree() -> void:
	_connect_events()
	_connect_director()


func _exit_tree() -> void:
	_disconnect_events()
	_disconnect_director()
	_serial += 1  # a coroutine that resumes after the tree exit does nothing


func _process(delta: float) -> void:
	# The one clock. A paused tree never calls this, so waits driven from it cannot advance.
	_session_seconds += delta


## Starts a fresh session: bumps the serial so a coroutine captured earlier does nothing, and clears the
## per-session state. Flags and the world phase live in GameState and are not touched here.
func reset() -> void:
	_serial += 1
	_session_seconds = 0.0


func get_session_serial() -> int:
	return _serial


func get_session_seconds() -> float:
	return _session_seconds


## True while `serial` (captured before an await) is still this session's.
func _is_current(serial: int) -> bool:
	return serial == _serial


## Moves the world phase forward to the milestone phase, if that is later than the current one.
## Returns true when the phase changed. Never lowers it.
func refresh_phase() -> bool:
	var s: Object = _state()
	var current: String = str(s.get("world_phase"))
	var target: String = Outing.milestone_phase(s)
	if not Outing.advances(current, target):
		return false
	return _world_phase().call("set_phase", target) == true


# --- Events -------------------------------------------------------------------------------------

func _on_scene_changed(scene_id: String) -> void:
	if scene_id != Outing.HOUSE_SCENE_ID:
		_record_first_exit()
	refresh_phase()


func _on_dialogue_started(_id: String) -> void:
	refresh_phase()


func _on_dialogue_ended(_id: String) -> void:
	refresh_phase()


func _on_encounter_completed(_id: String, _outcome: String, _tags: PackedStringArray) -> void:
	refresh_phase()


## Sets walk_started and the snapshot, once. Does nothing when the walk already started.
func _record_first_exit() -> void:
	var s: Object = _state()
	if s.call("get_flag", Outing.WALK_STARTED_FLAG, false) == true:
		return
	s.call("set_flag", Outing.WALK_STARTED_FLAG, true)
	var puppy_state: Object = _puppy_state()
	if puppy_state == null:
		push_warning("DayFlow: no puppy at the first exit, so %s is not written" % Outing.SNAPSHOT_FLAG)
	else:
		s.call("set_flag", Outing.SNAPSHOT_FLAG, Outing.take_snapshot(puppy_state))
	walk_started.emit()


# --- Lazy collaborators -------------------------------------------------------------------------

func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


func _events() -> Object:
	return events if events != null and is_instance_valid(events) else Events


func _world_phase() -> Object:
	if world_phase == null:
		world_phase = WorldPhase.new(_state(), _events())
	return world_phase


## The puppy node, asked for fresh each time; null when there is none or it was freed.
func _puppy() -> Node:
	var found: Variant = null
	if puppy_getter.is_valid():
		found = puppy_getter.call()
	elif dog != null:
		found = dog
	if found is Node and is_instance_valid(found):
		return found
	return null


## The puppy's PuppyState (`dog.state`), or null.
func _puppy_state() -> Object:
	var node: Node = _puppy()
	if node == null:
		return null
	var puppy_state: Variant = node.get("state")
	if puppy_state is Object and is_instance_valid(puppy_state) and puppy_state.has_method("get_stat"):
		return puppy_state
	return null


# --- Connections (once each) --------------------------------------------------------------------

func _connect_events() -> void:
	_disconnect_events()
	var e: Object = _events()
	_connected_events = e
	_connect_once(Signal(e, &"scene_changed"), _on_scene_changed)
	_connect_once(Signal(e, &"dialogue_started"), _on_dialogue_started)
	_connect_once(Signal(e, &"dialogue_ended"), _on_dialogue_ended)


func _disconnect_events() -> void:
	var e: Object = _connected_events
	_connected_events = null
	if e == null or not is_instance_valid(e):
		return
	_disconnect_one(Signal(e, &"scene_changed"), _on_scene_changed)
	_disconnect_one(Signal(e, &"dialogue_started"), _on_dialogue_started)
	_disconnect_one(Signal(e, &"dialogue_ended"), _on_dialogue_ended)


func _connect_director() -> void:
	if encounter_director != null and is_instance_valid(encounter_director):
		_connect_once(Signal(encounter_director, &"encounter_completed"), _on_encounter_completed)


func _disconnect_director() -> void:
	if encounter_director != null and is_instance_valid(encounter_director):
		_disconnect_one(Signal(encounter_director, &"encounter_completed"), _on_encounter_completed)


static func _connect_once(sig: Variant, handler: Callable) -> void:
	if sig is Signal and not (sig as Signal).is_connected(handler):
		(sig as Signal).connect(handler)


static func _disconnect_one(sig: Variant, handler: Callable) -> void:
	if sig is Signal and (sig as Signal).is_connected(handler):
		(sig as Signal).disconnect(handler)
