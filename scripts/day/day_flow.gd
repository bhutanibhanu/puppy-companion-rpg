## DayFlow (day-flow T8): the node that notices the first exit, saves the stats snapshot once and keeps
## the world phase right through WorldPhase (design §3, §4, §6, §7). T9 to T11 extend this same file
## with the end-of-walk prompt, the confirmed sequence and the card hand-off. A Node, no class_name (D-017);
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
##   player_getter (T10)   Callable returning the player node (needs `get_mover()`, or a `cell`): the router's
##                      `get_player()` when invalid. Used only to verify the homecoming `home`.
##   memory, npc_db (T10)  NpcMemory-like (`get_record`) and NpcDB-like (`has`) for the reflection sources. When
##                      null they default lazily to NpcMemory.new(state, events) (only when the state really holds
##                      `npcs`) and NpcDB.load_default(); a missing source reads as "no NPC" and never raises.
##   show_card (T10)       Callable(title: String, lines: Array[String]); the card hand-off (T11/T12 wire the real
##                      card). The signal `end_card_requested(title, lines)` is emitted right after it as well. When it
##                      returns a valid Node (Main's returns its EndCard) DayFlow keeps it, so `reset()` and a tree exit
##                      can take the card down (T17); a Callable that returns nothing is fine, nothing is kept.
##                      reflection-m2: right after show_card returns a card that has `set_pages` (the same frame), DayFlow
##                      gives it the pages (ReflectionRules.build_pages); a card without it, or a refusal, leaves the
##                      four-line summary on screen. `end_card_pages_requested(title, pages)` follows `end_card_requested`.
##   playtime_log_path (T10)  where the one playtime line is appended (PlaytimeClock.append_to), "user://playtime.log".
##                      A write failure is reported by the clock (push_error) and never breaks the sequence.
##   finish_sequence_enabled (T10)  false = "Yes" only emits finish_confirmed (the T9 prompt tests). Default true.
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
## The confirmed sequence (T10, design §3, §5, §7, §8). DayFlow connects its own `finish_confirmed` once, in
## _enter_tree (never doubled, never disconnected: it is its own signal), so the sequence starts synchronously inside
## the choose coroutine, in the frame the prompt's UI locks are popped. Once, in this order:
##   1 push the lock `day_finish`        2 `day1.walk_finished` true       3 the phase RETURN_HOME (the walk-finished
##   flag makes Outing.milestone_phase RETURN_HOME, and it goes through refresh_phase, the one WorldPhase call site)
##   4 Leash.detach(state)               5 pose = dog.play_homecoming()    6 wait for the puppy to settle
##   7 the verified `home`               8 one narration line (ui.say, id `day_homecoming`)
##   9 ReflectionSources.collect         10 ReflectionRules.build          11 record the playtime (flag, print, log)
##   12 show_card + `end_card_requested` 13 pop `day_finish`               14 `walk_finished`.
## The playtime clock is stopped (and its wall span closed) at the confirmation, before step 1; it is started by
## `on_game_started(true)` (Main, T12) or, failing that, at the first exit, and ticks from `_process` only while the
## tree is unpaused.
## Settle (step 6): `pose` is non-empty, `dog.get_pose() == pose` and `dog.get_mover().is_moving()` is false, polled each
## `_process` tick, capped at HOMECOMING_WAIT_SECONDS unpaused seconds. A freed or missing dog ends the wait at once.
## Verified `home` (step 7): `bed` only for a settled `lie_down` with a non-zero `get_rest_toward()`, `beside` only for a
## settled `lie_down` with no rest direction within 2 cells (manhattan) of the player, `sit` only for a settled `sit`
## within 2 cells of the player, else `none` (an empty return, a timeout, a freed dog, an unknown player cell, anything).
## Narration (step 8): the line is said un-awaited as a held line (the T9 pattern; through `play_dialogue` with the player as
## `source` when the UI has it, so the box goes to the top over the 2x house) and DayFlow waits until the player
## dismisses it, capped at NARRATION_WAIT_SECONDS unpaused seconds; at the cap it dismisses the line itself, so a stuck
## dialogue can never hang the sequence. Card hand-off (steps 12 and 13): the card takes its own lock `day_end` inside
## `show_card`, so `day_finish` is popped right after `show_card` and the signal returned: no gap.
## Locks: `day_finish` is pushed once and popped exactly once on every path (done, `reset()`, tree exit, a stale serial).
## A reset or tree exit mid-sequence stops it; the flags already written stay (a half-run sequence never replays).
## Read-only: no puppy stat, no NPC memory and no encounter record is written here.
##
## `reset()` (T17, the return to the title): bumps the serial, zeroes the session clock, closes the prompt and the
## narration UI, aborts a running sequence (its lock `day_finish` is popped once), replaces the playtime clock, forgets
## the NPC memory it built itself (an injected one is kept), sets the prompt IDLE, and takes the end card down. The card
## is closed through `EndCard.close()` (its lock popped once, guarded) and freed with queue_free, so a reset that arrives
## from inside the card's own callback never frees the card under its feet; the reference is dropped at once.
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
const Leash := preload("res://scripts/puppy/leash.gd")
const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const PlaytimeClock := preload("res://scripts/day/playtime_clock.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")

## The end-of-walk prompt states.
enum PromptState { IDLE, WAITING, OPEN, CONFIRMED }

## Unpaused seconds a prompt wait may last before the entry is abandoned.
const PROMPT_WAIT_SECONDS: float = 5.0
## The dialogue id of the question line.
const PROMPT_DIALOGUE_ID: String = "day_finish_prompt"
## UI.choose returns 0-based indices: Yes is 0, Not yet is 1, a cancel is -1.
const CHOICE_YES: int = 0
## The lock held for the whole confirmed sequence.
const LOCK_FINISH: String = "day_finish"
## The dialogue id of the homecoming narration line.
const NARRATION_DIALOGUE_ID: String = "day_homecoming"
## Unpaused seconds the puppy may take to settle after play_homecoming() before the home reads `none`.
const HOMECOMING_WAIT_SECONDS: float = 6.0
## Unpaused seconds the narration line may stay up before DayFlow dismisses it itself.
const NARRATION_WAIT_SECONDS: float = 20.0
## How close (manhattan cells) a settled puppy must be to the player for `beside` and `sit`.
const NEAR_PLAYER_CELLS: int = 2
const DEFAULT_PLAYTIME_LOG: String = "user://playtime.log"

## Emitted once, when the first exit is recorded.
signal walk_started
## Emitted when the question and its choices appear.
signal finish_prompted
## Emitted when the player answers "Yes". T10 hooks it; DayFlow does nothing else on it.
signal finish_confirmed
## Emitted with the card's title and the four lines when the sequence hands them to the card (after `show_card`).
signal end_card_requested(title: String, lines: Array[String])
## Emitted right after `end_card_requested` with the same title and the card's PAGES ([{id, title, lines}], reflection-m2): the
## consequence-based ending read from the recorded events. The four-line `end_card_requested` stays the bounded legacy summary.
signal end_card_pages_requested(title: String, pages: Array[Dictionary])
## Emitted once, at the very end of the confirmed sequence (the `day_finish` lock is already popped).
signal walk_finished
## Internal: one tick of `_process` while the sequence runs (the tick-driven wait).
signal _finish_ticked

var router: Object = null
var ui: Object = null
var state: Object = null
var world_phase: Object = null
var puppy_getter: Callable = Callable()
var dog: Node = null
var data: Object = null
var events: Object = null
var player_getter: Callable = Callable()
var memory: Object = null
var npc_db: Object = null
var show_card: Callable = Callable()
var playtime_log_path: String = DEFAULT_PLAYTIME_LOG
var finish_sequence_enabled: bool = true
## Setting it connects `encounter_completed` once; an old director is disconnected first.
var encounter_director: Object = null:
	set(value):
		_disconnect_director()
		encounter_director = value
		if is_inside_tree():
			_connect_director()

## The session serial (see the header). Bumped by reset().
var _serial: int = 0
## Set by dialogue_ended: the next tick checks the phase once more. A discovery writes its flag AFTER its dialogue has ended
## (Discovery.interact), so the check made inside dialogue_ended cannot see it.
var _phase_recheck: bool = false
## Unpaused seconds of this session, advanced only by `_process`.
var _session_seconds: float = 0.0
var _connected_events: Object = null
var _prompt_state: int = PromptState.IDLE
## `_session_seconds` when the current prompt wait began.
var _prompt_wait_start: float = 0.0
## The open prompt's held line ({"done": bool}) and the UI it was opened on, for a close from outside.
var _prompt_line: Dictionary = {}
var _prompt_ui: Object = null
## The playtime clock and whether it ticks.
var _clock: PlaytimeClock = PlaytimeClock.new()
var _clock_running: bool = false
## The confirmed sequence: running, the lock it holds (and on which object), and the narration line.
var _finish_running: bool = false
var _finish_lock_held: bool = false
var _finish_lock_owner: Object = null
var _narration_line: Dictionary = {}
var _narration_ui: Object = null
## The end card show_card returned (a Node), so reset() can free it; null when none or not a Node.
var _card: Node = null
## True when `memory` was built here (reset() drops only that one).
var _memory_owned: bool = false


func _enter_tree() -> void:
	_connect_events()
	_connect_director()
	_connect_once(Signal(self, &"finish_confirmed"), _on_finish_confirmed)


func _exit_tree() -> void:
	_disconnect_events()
	_disconnect_director()
	_serial += 1  # a coroutine that resumes after the tree exit does nothing
	_close_prompt_ui()
	_abort_finish()
	_release_card()
	if _prompt_state != PromptState.CONFIRMED:
		_prompt_state = PromptState.IDLE


func _process(delta: float) -> void:
	# The one clock. A paused tree never calls this, so waits driven from it cannot advance.
	_session_seconds += delta
	if _clock_running:
		_clock.tick(delta)
	if _phase_recheck:
		_phase_recheck = false
		refresh_phase()
	if _prompt_state == PromptState.WAITING:
		_tick_prompt_wait()
	if _finish_running:
		_finish_ticked.emit()


## Starts a fresh session: bumps the serial so a coroutine captured earlier does nothing, and clears the
## per-session state. Flags and the world phase live in GameState and are not touched here.
func reset() -> void:
	_serial += 1
	_phase_recheck = false
	_session_seconds = 0.0
	_close_prompt_ui()
	_abort_finish()
	_release_card()
	_clock = PlaytimeClock.new()
	_clock_running = false
	_prompt_state = PromptState.IDLE
	if _memory_owned:
		memory = null  # built here over the old game's state: a new game builds its own
		_memory_owned = false


func get_session_serial() -> int:
	return _serial


func get_session_seconds() -> float:
	return _session_seconds


## The playtime clock (read it; `reset()` replaces it).
func get_clock() -> PlaytimeClock:
	return _clock


## True while the confirmed sequence runs.
func is_finish_running() -> bool:
	return _finish_running


## Main connects `game_started(ok)` here (T12): the playtime clock starts when the player can act.
func on_game_started(ok: bool = true) -> void:
	if ok:
		_start_clock()


func _start_clock() -> void:
	if _clock_running or _finish_running:
		return
	_clock_running = true
	_clock.start_wall()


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
	_phase_recheck = true


func _on_encounter_completed(_id: String, _outcome: String, _tags: PackedStringArray) -> void:
	refresh_phase()


## Sets walk_started and the snapshot, once. Does nothing when the walk already started.
func _record_first_exit() -> void:
	var s: Object = _state()
	if s.call("get_flag", Outing.WALK_STARTED_FLAG, false) == true:
		return
	s.call("set_flag", Outing.WALK_STARTED_FLAG, true)
	_start_clock()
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


static func _dismiss_line(u: Object, line: Dictionary, dialogue_id: String = PROMPT_DIALOGUE_ID) -> void:
	if line.is_empty() or line.get("done", true) == true or not is_instance_valid(u):
		return
	if u.call("is_dialogue_open") == true and u.call("get_dialogue_id") == dialogue_id:
		u.call("advance")

# --- The confirmed sequence (T10) ---------------------------------------------------------------

func _on_finish_confirmed() -> void:
	if not finish_sequence_enabled or _finish_running:
		return
	_run_finish()


## The whole sequence (see the header). A coroutine: callers do not await it. Every await re-checks the serial.
func _run_finish() -> void:
	var serial: int = _serial
	var s: Object = _state()
	if s.call("get_flag", Outing.WALK_FINISHED_FLAG, false) == true:
		clear_finish_pending()  # already finished: never replay the sequence
		return
	_finish_running = true
	_clock_running = false  # the confirmation ends the counted time
	_clock.stop_wall()
	_push_finish_lock(s)
	s.call("set_flag", Outing.WALK_FINISHED_FLAG, true)
	refresh_phase()  # RETURN_HOME, through the one WorldPhase call site
	Leash.detach(s)
	var pose: String = _begin_homecoming()
	var settled: bool = await _wait_until(serial, _homecoming_done.bind(pose), HOMECOMING_WAIT_SECONDS)
	if not _is_current(serial):
		return
	var home: String = _verify_home(_puppy(), pose) if settled else "none"
	# Sources are read once the home is verified (nothing below changes them), so the narration can name the puppy.
	var sources: Dictionary = ReflectionSources.collect(s, _memory(), _npc_db(), _puppy_state(), home, _data() as DayData)
	await _narrate(serial, ReflectionRules.expand(str(_data().get_homecoming_line(home)), sources, _data() as DayData))
	if not _is_current(serial):
		return
	var lines: Array[String] = ReflectionRules.build(sources, _data() as DayData)
	var pages: Array[Dictionary] = ReflectionRules.build_pages(sources, _data() as DayData)
	_record_playtime(s, sources)
	var title: String = ReflectionRules.expand(str(_data().get_card().get("title", "")), sources, _data() as DayData)
	if show_card.is_valid():
		var made: Variant = show_card.call(title, lines)
		_card = made if made is Node and is_instance_valid(made) else null
		if _card != null and _card.has_method("set_pages"):
			_card.call("set_pages", pages)  # false leaves the summary lines readable
	end_card_requested.emit(title, lines)
	if _is_current(serial):
		end_card_pages_requested.emit(title, pages)
	if not _is_current(serial):
		return  # a handler reset the flow: the abort already popped the lock
	_release_finish_lock()  # the card holds its own lock now
	_finish_running = false
	clear_finish_pending()
	walk_finished.emit()


## Takes the end card down if it is still alive (reset, tree exit): `close()` pops its lock once and closes its layer,
## queue_free defers the free, so this is safe even from inside the card's own callback. The reference is dropped first.
func _release_card() -> void:
	var card: Node = _card
	_card = null
	if card == null or not is_instance_valid(card):
		return
	if card.has_method("close"):
		card.call("close")
	elif not card.is_queued_for_deletion():
		card.queue_free()


func _push_finish_lock(s: Object) -> void:
	var locks: Object = s if s.has_method("push_input_lock") else GameState
	_finish_lock_owner = locks
	_finish_lock_held = true
	locks.call("push_input_lock", LOCK_FINISH)


## Pops `day_finish` exactly once, on the object that took it.
func _release_finish_lock() -> void:
	if not _finish_lock_held:
		return
	_finish_lock_held = false
	var owner_obj: Object = _finish_lock_owner
	_finish_lock_owner = null
	if owner_obj != null and is_instance_valid(owner_obj):
		owner_obj.call("pop_input_lock", LOCK_FINISH)


## Stops a running sequence from outside (reset, tree exit): dismisses the narration and pops the lock. Call it
## after the serial was bumped, so the sequence's coroutine does nothing when it resumes.
func _abort_finish() -> void:
	var was_running: bool = _finish_running
	_finish_running = false
	_close_narration_ui()
	_release_finish_lock()
	if was_running:
		clear_finish_pending()


## play_homecoming() on the puppy: the pose, or "" for no puppy, no such method or a refusal.
func _begin_homecoming() -> String:
	var dog: Node = _puppy()
	if dog == null or not dog.has_method("play_homecoming"):
		return ""
	return str(dog.call("play_homecoming"))


## Ticks until `done` is true or `cap` unpaused seconds passed. True only when `done` held; a stale serial gives false.
func _wait_until(serial: int, done: Callable, cap: float) -> bool:
	var start: float = _session_seconds
	while not done.call():
		if _session_seconds - start >= cap:
			return false
		await _finish_ticked
		if not _is_current(serial):
			return false
	return true


## True when there is nothing to wait for: no pose, no puppy any more, or the puppy has settled in `pose`.
func _homecoming_done(pose: String) -> bool:
	if pose.is_empty():
		return true
	var dog: Node = _puppy()
	return dog == null or _is_settled(dog, pose)


static func _is_settled(dog: Node, pose: String) -> bool:
	if dog == null or pose.is_empty() or not dog.has_method("get_pose") or not dog.has_method("get_mover"):
		return false
	if str(dog.call("get_pose")) != pose:
		return false
	var mover: Variant = dog.call("get_mover")
	return mover is Object and is_instance_valid(mover) and mover.call("is_moving") != true


## The verified homecoming (see the header): bed, beside, sit or none.
func _verify_home(dog: Node, pose: String) -> String:
	if not _is_settled(dog, pose):
		return "none"
	if pose == "lie_down":
		var rest: Variant = dog.call("get_rest_toward") if dog.has_method("get_rest_toward") else Vector2i.ZERO
		if rest is Vector2i and rest != Vector2i.ZERO:
			return "bed"
		return "beside" if _near_player(dog) else "none"
	if pose == "sit":
		return "sit" if _near_player(dog) else "none"
	return "none"


func _near_player(dog: Node) -> bool:
	var dog_cell: Variant = _cell_of(dog)
	var player_cell: Variant = _player_cell()
	if not (dog_cell is Vector2i) or not (player_cell is Vector2i):
		return false
	var a: Vector2i = dog_cell
	var b: Vector2i = player_cell
	return absi(a.x - b.x) + absi(a.y - b.y) <= NEAR_PLAYER_CELLS


func _player_cell() -> Variant:
	return _cell_of(_player_node())


## The player (`player_getter`, else the router's), or null. A test's stand-in need not be a Node.
func _player_node() -> Object:
	var found: Variant = null
	if player_getter.is_valid():
		found = player_getter.call()
	else:
		var r: Object = _router()
		if r != null and r.has_method("get_player"):
			found = r.call("get_player")
	return found if found is Object and is_instance_valid(found) else null


## The grid cell of an actor: its `get_mover().cell`, else its own `cell`; null when unknown.
static func _cell_of(actor: Variant) -> Variant:
	if not (actor is Object) or not is_instance_valid(actor):
		return null
	var holder: Variant = actor
	if (actor as Object).has_method("get_mover"):
		holder = (actor as Object).call("get_mover")
	if not (holder is Object) or not is_instance_valid(holder):
		return null
	var cell: Variant = (holder as Object).get("cell")
	return cell if cell is Vector2i else null


## Says one held line and waits until it is dismissed (capped). Never awaits the UI directly.
func _narrate(serial: int, text: String) -> void:
	if text.is_empty():
		return
	var u: Object = _ui()
	var line: Dictionary = {"done": false}
	_narration_ui = u
	_narration_line = line
	var say_held := func() -> void:
		if u.has_method("play_dialogue"):
			# With the player as `source` the UI moves the box to the top when the player stands in the lower half of
			# the view (the 2x house), so the box does not cover the puppy resting at its bed (T14, seen in a frame).
			await u.call("play_dialogue", "", "", PackedStringArray([text]), NARRATION_DIALOGUE_ID, _player_node() as Node)
		else:
			await u.call("say", "", text, NARRATION_DIALOGUE_ID)
		line["done"] = true
	say_held.call()
	await _wait_until(serial, func() -> bool: return line["done"] == true, NARRATION_WAIT_SECONDS)
	if not _is_current(serial):
		return
	_narration_ui = null
	_narration_line = {}
	_dismiss_line(u, line, NARRATION_DIALOGUE_ID)


func _close_narration_ui() -> void:
	var u: Object = _narration_ui
	var line: Dictionary = _narration_line
	_narration_ui = null
	_narration_line = {}
	if u != null and is_instance_valid(u):
		_dismiss_line(u, line, NARRATION_DIALOGUE_ID)


## Records the unpaused play seconds (flag), prints one line and appends it to the log. Durations and the
## encounter outcome id only, never a name. A write failure is the clock's push_error and changes nothing here.
func _record_playtime(s: Object, sources: Dictionary) -> void:
	s.call("set_flag", Outing.PLAY_SECONDS_FLAG, _clock.seconds())
	var encounter: Variant = sources.get("encounter", {})
	var outcome: String = ""
	if encounter is Dictionary:
		outcome = str((encounter as Dictionary).get("outcome", ""))
	if outcome.is_empty():
		outcome = "none"
	print("DayFlow playtime: ", _clock.log_line(outcome))
	if not playtime_log_path.is_empty():
		_clock.append_to(playtime_log_path, outcome)


## The NPC memory for the sources: the injected one, else NpcMemory over the state when it really holds `npcs`.
func _memory() -> Object:
	if memory != null and is_instance_valid(memory):
		return memory
	var s: Object = _state()
	if s.get("npcs") is Dictionary:
		memory = NpcMemory.new(s, _events())
		_memory_owned = true
	return memory


func _npc_db() -> Object:
	if npc_db == null or not is_instance_valid(npc_db):
		npc_db = NpcDB.load_default()
	return npc_db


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
	# The dog's injected `state` wins (tests); in the real game it is null and the dog itself reads the
	# game's puppy (DogController._puppy_state), so ask the same place: the resolved state's `puppy`.
	var candidates: Array = [node.get("state"), _state().get("puppy")]
	for candidate: Variant in candidates:
		if candidate is Object and is_instance_valid(candidate) and candidate.has_method("get_stat"):
			return candidate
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
