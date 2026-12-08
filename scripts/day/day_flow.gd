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
##   router             the SceneRouter (needs `is_transitioning()`); the SceneRouter autoload when null.
##   ui                 the UI facade (say, choose, advance, handle_action, is_choice_open, is_dialogue_open,
##                      get_dialogue_id); the UI autoload when null.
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
##   data               a DayData (`get_prompt()`); DayData.load_default() when null.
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
## End-of-walk prompt (T9). On scene_changed("house") with Outing.should_prompt true (the walk started, not
## finished) DayFlow starts a prompt wait. It is tick-driven from `_process` (unpaused seconds): it waits
## until `router.is_transitioning()` is false AND no input lock is held (`state.is_input_locked()` when the
## injected state has it, else the GameState autoload, which is where UI and the pause menu push theirs), then
## says the question as one held line (an un-awaited `ui.say("", question, PROMPT_DIALOGUE_ID)`, the
## dialogue-director pattern) and opens `ui.choose([yes, not_yet], true)`. UI.choose returns the 0-BASED
## index of the picked option (0 = Yes, 1 = Not yet) and -1 on cancel (Esc, allowed here). The choice holds
## the UI lock "choice" and the held line "dialogue", so the pause menu cannot open; DayFlow pushes no lock of
## its own, and on `reset()` or tree exit mid-prompt it cancels the choice and dismisses the line, so those
## UI-owned locks are popped by the UI exactly once and the coroutine resumes while the node is alive.
##   Yes       sets the state CONFIRMED (no further prompt until `clear_finish_pending()`), dismisses the
##             question line and emits `finish_confirmed`. Nothing else: T10 hooks the signal.
##   Not yet / Esc   nothing changes (no flag, no phase, no leash) and the next house entry asks again.
## A wait that cannot start within PROMPT_WAIT_SECONDS unpaused seconds warns and is abandoned, and the next
## house entry asks again. A second house entry while a wait or the prompt is active does not stack another.
## Leaving the house (a non-house scene_changed) abandons a wait that has not opened yet.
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
const DayData := preload("res://scripts/day/day_data.gd")

## The end-of-walk prompt states.
enum PromptState { IDLE, WAITING, OPEN, CONFIRMED }

## Unpaused seconds a prompt wait may last before the entry is abandoned.
const PROMPT_WAIT_SECONDS: float = 5.0
## The dialogue id of the question line.
const PROMPT_DIALOGUE_ID: String = "day_finish_prompt"
## UI.choose returns 0-based indices: Yes is 0, Not yet is 1, a cancel is -1.
const CHOICE_YES: int = 0

## Emitted once, when the first exit is recorded.
signal walk_started
## Emitted when the question and its choices appear.
signal finish_prompted
## Emitted when the player answers "Yes". T10 hooks it; DayFlow does nothing else on it.
signal finish_confirmed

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
var _prompt_state: int = PromptState.IDLE
## `_session_seconds` when the current prompt wait began.
var _prompt_wait_start: float = 0.0
## The open prompt's held line ({"done": bool}) and the UI it was opened on, for a close from outside.
var _prompt_line: Dictionary = {}
var _prompt_ui: Object = null


func _enter_tree() -> void:
	_connect_events()
	_connect_director()


func _exit_tree() -> void:
	_disconnect_events()
	_disconnect_director()
	_serial += 1  # a coroutine that resumes after the tree exit does nothing
	_close_prompt_ui()
	if _prompt_state != PromptState.CONFIRMED:
		_prompt_state = PromptState.IDLE


func _process(delta: float) -> void:
	# The one clock. A paused tree never calls this, so waits driven from it cannot advance.
	_session_seconds += delta
	if _prompt_state == PromptState.WAITING:
		_tick_prompt_wait()


## Starts a fresh session: bumps the serial so a coroutine captured earlier does nothing, and clears the
## per-session state. Flags and the world phase live in GameState and are not touched here.
func reset() -> void:
	_serial += 1
	_session_seconds = 0.0
	_close_prompt_ui()
	_prompt_state = PromptState.IDLE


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
		if _prompt_state == PromptState.WAITING:
			_prompt_state = PromptState.IDLE  # left the house before the question opened
	refresh_phase()
	if Outing.should_prompt(scene_id, _state()):
		_start_prompt_wait()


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


# --- End-of-walk prompt -------------------------------------------------------------------------

## True while a prompt wait or the open prompt is active.
func is_prompt_active() -> bool:
	return _prompt_state == PromptState.WAITING or _prompt_state == PromptState.OPEN


## True after "Yes", until `clear_finish_pending()` (T10 calls it when it is done with the confirmation).
func is_finish_pending() -> bool:
	return _prompt_state == PromptState.CONFIRMED


func clear_finish_pending() -> void:
	if _prompt_state == PromptState.CONFIRMED:
		_prompt_state = PromptState.IDLE


func _start_prompt_wait() -> void:
	if _prompt_state != PromptState.IDLE:
		return  # a wait or prompt is active, or a confirmation is pending: never stack
	_prompt_state = PromptState.WAITING
	_prompt_wait_start = _session_seconds


func _tick_prompt_wait() -> void:
	if not _prompt_blocked():
		_run_prompt()
		return
	if _session_seconds - _prompt_wait_start >= PROMPT_WAIT_SECONDS:
		_prompt_state = PromptState.IDLE
		push_warning("DayFlow: the end-of-walk prompt could not start within %.0f s (a lock or a scene swap stayed up); it is asked again on the next house entry" % PROMPT_WAIT_SECONDS)


## True while a scene swap runs or any input lock is held.
func _prompt_blocked() -> bool:
	var r: Object = _router()
	if r != null and r.has_method("is_transitioning") and r.call("is_transitioning") == true:
		return true
	var s: Object = _state()
	var locks: Object = s if s.has_method("is_input_locked") else GameState
	return locks.call("is_input_locked") == true


## Shows the question and the choice, then acts on the answer. A coroutine: callers do not await it.
func _run_prompt() -> void:
	var serial: int = _serial
	var u: Object = _ui()
	var texts: Dictionary = _data().get_prompt()
	var line: Dictionary = {"done": false}
	_prompt_state = PromptState.OPEN
	_prompt_ui = u
	_prompt_line = line
	var say_held := func() -> void:
		await u.call("say", "", texts["question"], PROMPT_DIALOGUE_ID)
		line["done"] = true
	say_held.call()
	finish_prompted.emit()
	var options := PackedStringArray([texts["yes"], texts["not_yet"]])
	var index: int = await u.call("choose", options, true)
	if not _is_current(serial):
		return
	_prompt_ui = null
	_prompt_line = {}
	_dismiss_line(u, line)
	if index == CHOICE_YES:
		_prompt_state = PromptState.CONFIRMED
		finish_confirmed.emit()
	else:
		_prompt_state = PromptState.IDLE


## Closes an open prompt from outside (reset, tree exit): cancels the choice and dismisses the line, so the
## UI pops its own locks. Call it after the serial was bumped: the resumed coroutine then does nothing.
func _close_prompt_ui() -> void:
	var u: Object = _prompt_ui
	var line: Dictionary = _prompt_line
	_prompt_ui = null
	_prompt_line = {}
	if u == null or not is_instance_valid(u):
		return
	if u.call("is_choice_open") == true:
		u.call("handle_action", &"cancel")
	_dismiss_line(u, line)


static func _dismiss_line(u: Object, line: Dictionary) -> void:
	if line.is_empty() or line.get("done", true) == true or not is_instance_valid(u):
		return
	if u.call("is_dialogue_open") == true and u.call("get_dialogue_id") == PROMPT_DIALOGUE_ID:
		u.call("advance")


# --- Lazy collaborators -------------------------------------------------------------------------

func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


func _router() -> Object:
	return router if router != null and is_instance_valid(router) else SceneRouter


func _ui() -> Object:
	return ui if ui != null and is_instance_valid(ui) else UI


func _data() -> Object:
	if data == null or not is_instance_valid(data):
		data = DayData.load_default()
	return data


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
