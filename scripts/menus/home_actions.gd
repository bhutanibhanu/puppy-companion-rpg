## HomeActions (home-actions T4, design 3 and 11): the executor of the home "ask, act, result" sequences. A Node, ONE per game, a child of
## Main in BOTH modes (QUICK and MENU), because the ask dialogues are shared by every mode.
##
## Ask: an existing dialogue (data) whose chosen option records the transient request `home.request` = a sequence id (HomeSequences) and
## ends with one acknowledgement line. Act: a tick-driven HomeSequence on real collision-respecting steps (HomeDriver). Commit and result:
## one synchronous block, then the completed-result text. Rewards, stat numbers and published `home.*` facts are applied by the result
## dialogue's first node, so only on completion. See docs/features/home-actions/design.md.
##
## Lock: `home_action` is PRE-ARMED at `dialogue_started` of an ask id (so the dialogue lock and ours overlap and no listener order can open a
## gap) and popped exactly once: at `dialogue_ended` when no request was made, otherwise at the end of cleanup. It is only popped while held.
##
## Phase machine (with a run id): IDLE, ACTING, COMMITTING, COMMITTED, CLEANUP. A callback of an older run, a second commit and a re-entrant
## entry are inert. A run captures the session counter, the GameState puppy and flags objects, the dog and the lease; `GameState.new_game()`
## replaces those, so a run of an old game is dead (no write, no pop of a lock it no longer holds). Lock presence is NOT ownership.
##
## Commit block (`_commit`, no yield): phase COMMITTING first; preconditions (same run, alive, director not running, UI idle, the result
## dialogue exists); then the effectful first result node is started un-awaited and its effects are PROVED by read-back (the done flag and the
## facts); a failed commit rolls back only what this run changed (its flags and its actual stat deltas, on the captured objects), dismisses the
## result text and ends BLOCKED. The leash sequence's block is the injected `leash_committer` (OpeningFlow.commit_leash_clip, or LeashCommit).
##
## Cleanup (every exit): props by outcome (HomeProps.settle), the lease released only if still valid (a borrowed opening hold is never
## released), the lock popped once. Reasons: scene change, reset, a foreign hold, a lost lock, the cap, BLOCKED, the freed dog, leaving the tree.
##
## `fixture_instant` (default false) is an explicit TEST switch: every step answers DONE at once. Production never sets it.
## Reference it as `const HomeActions := preload("res://scripts/menus/home_actions.gd")` (D-017).
extends Node

const HomeSequence := preload("res://scripts/menus/home_sequence.gd")
const HomeSequences := preload("res://scripts/menus/home_sequences.gd")
const HomeProps := preload("res://scripts/menus/home_props.gd")
const HomeDriver := preload("res://scripts/menus/home_driver.gd")
const LeashCommit := preload("res://scripts/menus/leash_commit.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")

const LOCK_ACTION: String = "home_action"
const REQUEST_FLAG: String = "home.request"
const LEASH_SEQUENCE: String = "leash"
const HOUSE_SCENE: String = "house"
const BLOCKED_TOAST: String = "Not right now."
## The `fixture_instant` switch ticks at least this many seconds per frame (a few frames end any sequence).
const FIXTURE_DT: float = 0.5
## Frames a finished sequence waits for the director and the UI to be idle before it gives up (BLOCKED).
const COMMIT_WAIT_FRAMES: int = 60

const IDLE: int = 0
const ACTING: int = 1
const COMMITTING: int = 2
const COMMITTED: int = 3
const CLEANUP: int = 4

## A run ended: the sequence id and one of "committed", "blocked", "cancelled", "dead" (a run of an old game).
signal run_finished(sequence_id: String, outcome: String)

## Injectables, set before add_child (Main, tests). null = the autoload / nothing.
var router: Node = null
var ui: Node = null
var dog: Node = null
## The dialogue director (is_running, get_db). null = no director check and no DB (tests).
var director: Node = null
## What `has(id)` answers for the result dialogue; null = the director's DB.
var db: Object = null
var sequences_path: String = HomeSequences.DATA_PATH
## Test switch: every step answers DONE at once (no walking). Default false: production uses the real driver.
var fixture_instant: bool = false
## An explicit TEST switch too (default 1.0, production never sets it): multiplies the sequence clock (the waits, `HomeProps.tick` for the prop glide and nudges, and the driver's facing timing; the cap is scaled with it, so it stays the same real time).
## The real driver still moves the actors on real grid steps, so a test can run the production sequences without sitting through their waits. Above 1.0 it is an accelerated integration
## test, not a normal-pace outing.
var tick_scale: float = 1.0
## A Callable(ctx: Dictionary) -> driver object, replacing the real driver (tests). Invalid = HomeDriver.
var driver_factory: Callable = Callable()
## The leash commit block, Callable() -> bool. Invalid = LeashCommit.commit_clip. Main binds OpeningFlow.commit_leash_clip in MENU.
var leash_committer: Callable = Callable()
## The opening (MENU), or null: get_borrow_generation() and restore_waiting_pose(generation). See bind_opening.
var opening: Node = null

var _seqs: HomeSequences = HomeSequences.new()
var _phase: int = IDLE
var _run_id: int = 0
var _session: int = 0
var _armed_ask: String = ""
var _lock_owned: bool = false
## The game (its flags object, replaced by every `new_game()`) the pre-armed lock was pushed in: lock presence is not ownership, so a lock named `home_action` of another
## game is never popped by this acquisition (round 3).
var _lock_flags: Dictionary = {}
## The id of the result dialogue THIS run opened and has not seen end (round 4): stale result UI is closed by id, never a dialogue of another game.
var _result_shown: String = ""
var _ctx: Dictionary = {}
var _seq: HomeSequence = null
var _driver: Object = null
var _props: HomeProps = null
var _commit_waits: int = 0
var _started_count: int = 0
var _last_outcome: String = ""
var _last_driver_kind: String = ""


func _init() -> void:
	name = "HomeActions"


func _enter_tree() -> void:
	if not Events.dialogue_started.is_connected(_on_dialogue_started):
		Events.dialogue_started.connect(_on_dialogue_started)
	if not Events.dialogue_ended.is_connected(_on_dialogue_ended):
		Events.dialogue_ended.connect(_on_dialogue_ended)
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


func _ready() -> void:
	set_process(false)
	_seqs.load_file(sequences_path)


func _exit_tree() -> void:
	if Events.dialogue_started.is_connected(_on_dialogue_started):
		Events.dialogue_started.disconnect(_on_dialogue_started)
	if Events.dialogue_ended.is_connected(_on_dialogue_ended):
		Events.dialogue_ended.disconnect(_on_dialogue_ended)
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	_session += 1
	_armed_ask = ""
	if _phase != IDLE:
		_cleanup("cancelled")
	_release_lock()


# --- Public --------------------------------------------------------------------------------------

func get_phase() -> int:
	return _phase


func get_run_id() -> int:
	return _run_id


func is_running() -> bool:
	return _phase != IDLE


func get_session() -> int:
	return _session


func get_sequences() -> HomeSequences:
	return _seqs


## How many runs actually started a sequence (tests: a production path must have run the real driver).
func get_started_count() -> int:
	return _started_count


func get_last_outcome() -> String:
	return _last_outcome


## "real", "fixture" or "injected": which driver the last run used ("" before any run).
func get_last_driver_kind() -> String:
	return _last_driver_kind


## The sequence id of the current run, or "".
func get_current_sequence() -> String:
	return str(_ctx.get("seq_id", ""))


## Binds the MENU opening (Main, after `_install_opening()`): its leash commit and its hold generation. Null unbinds.
func bind_opening(flow: Node) -> void:
	opening = flow
	leash_committer = Callable(flow, "commit_leash_clip") if flow != null and flow.has_method("commit_leash_clip") else Callable()


## Rebinds the (new) puppy after a return to the title (Main._reset_for_return): a clean start, no stale state of the old game.
func rebind_puppy(new_dog: Node) -> void:
	reset()
	dog = new_dog


## A clean start for a new session: the run (if any) is cleaned up as dead, an armed ask is forgotten, and every stale callback is inert.
func reset() -> void:
	_session += 1
	_armed_ask = ""
	if _phase != IDLE:
		_cleanup("dead")
	_release_lock()


# --- Ask: the pre-armed lock ---------------------------------------------------------------------

func _on_dialogue_started(id: String) -> void:
	_drop_if_dead()
	if _phase != IDLE or _seqs.ids_for_ask(id).is_empty():
		return
	_armed_ask = id
	if GameState.get_input_lock_reasons().has(LOCK_ACTION):
		return  # held by someone else: not this acquisition's, never popped here
	GameState.push_input_lock(LOCK_ACTION)
	_lock_owned = true
	_lock_flags = GameState.flags


func _on_dialogue_ended(id: String) -> void:
	if _phase == COMMITTED and id == str(_ctx.get("result", "")):
		_cleanup("committed")
		return
	_drop_if_dead()
	if _phase != IDLE or id != _armed_ask or _armed_ask.is_empty():
		return
	_armed_ask = ""
	var request: Variant = GameState.get_flag(REQUEST_FLAG, null)
	GameState.flags.erase(REQUEST_FLAG)  # transient: a request is read once
	if not _lock_owned or GameState.puppy == null:
		_release_lock()  # new_game() ran while the ask was open (it cleared our lock and the puppy): the old game's request is not a run of the new one
		return
	var rec: Dictionary = _seqs.get_sequence(request) if request is String else {}
	if rec.is_empty() or str(rec.get("ask", "")) != id:
		_release_lock()
		return
	_start_run(request)


# --- Act -----------------------------------------------------------------------------------------

func _start_run(seq_id: String) -> void:
	var rec: Dictionary = _seqs.get_sequence(seq_id)
	_run_id += 1
	_phase = ACTING
	var puppy_state: PuppyState = GameState.puppy
	var variant: Dictionary = _seqs.variant_for(seq_id, puppy_state.temperament_id)
	_ctx = {
		"seq_id": seq_id, "run": _run_id, "session": _session, "result": str(rec["result"]), "rec": rec, "variant": variant,
		"puppy_state": puppy_state, "flags": GameState.flags, "dog": dog, "token": 0, "borrowed": false, "borrow_gen": -1,
		"scene": _scene_id(),
	}
	var done: Variant = GameState.get_flag(str(rec["done_flag"]), false)
	if typeof(done) == TYPE_BOOL and done:
		_end_blocked(false)  # already done: nothing to run (the ask's own done variant says so)
		return
	if not is_instance_valid(dog) or not dog.is_inside_tree() or not is_instance_valid(_world()) or _scene_id() != HOUSE_SCENE:
		_end_blocked(true)
		return
	if not _take_lease():
		_end_blocked(true)
		return
	_props = HomeProps.new()
	_props.bind(_world())
	_ctx["snapshot"] = _props.snapshot()
	_driver = _make_driver()
	_seq = HomeSequence.new(variant.get("steps", []), _driver, _seqs.get_cap_s() * maxf(tick_scale, 1.0))  # the cap stays in real seconds when a test speeds the clock up
	_started_count += 1
	_commit_waits = 0
	set_process(true)


## The puppy's hold for this run: a borrowed lease on the opening's own hold (only at the generation the opening recorded), else an owned
## lease on a free puppy. Any other hold (an encounter's, a foreign one) means the run does not start.
func _take_lease() -> bool:
	var token: int = 0
	var gen: int = -1
	if opening != null and is_instance_valid(opening) and opening.has_method("get_borrow_generation"):
		gen = int(opening.call("get_borrow_generation"))
	if gen >= 0:
		token = int(dog.call("acquire_hold_lease", gen))
		_ctx["borrowed"] = token != 0
		_ctx["borrow_gen"] = gen
	elif not bool(dog.call("is_held")):
		token = int(dog.call("acquire_hold_lease"))
	_ctx["token"] = token
	if token != 0 and _ctx["borrowed"] and bool(dog.call("get_action_pose") != ""):
		dog.call("set_action_pose", "stand", token)  # the opening's waiting pose (sit): the puppy gets up for the run; the opening restores it after
	return token != 0


func _make_driver() -> Object:
	if fixture_instant:
		_last_driver_kind = "fixture"
		return FixtureDriver.new()
	if driver_factory.is_valid():
		_last_driver_kind = "injected"
		return driver_factory.call(_ctx) as Object
	_last_driver_kind = "real"
	var driver := HomeDriver.new()
	driver.dog = dog
	driver.player = _player()
	driver.world = _world()
	driver.props = _props
	driver.ui = _ui()
	driver.token = int(_ctx["token"])
	return driver


func _process(delta: float) -> void:
	if _phase == ACTING:
		_tick(maxf(delta, FIXTURE_DT) if fixture_instant else delta * tick_scale)


func _tick(delta: float) -> void:
	if not _alive():
		_cleanup("dead" if not _session_alive() else "cancelled")
		return
	var state: int = _seq.tick(delta)
	if _props != null:
		_props.tick(delta)
	match state:
		HomeSequence.DONE:
			if not _commit_ready():
				_commit_waits += 1
				if _commit_waits > COMMIT_WAIT_FRAMES:
					_end_blocked(true)
				return  # the conversation that asked is still finishing: commit on a later tick
			_commit()
		HomeSequence.BLOCKED:
			_end_blocked(true)
		HomeSequence.CANCELLED:
			_cleanup("cancelled")


# --- Commit --------------------------------------------------------------------------------------

## The commit block. Synchronous, no yield. See the header.
func _commit() -> void:
	if _phase != ACTING:
		return  # a duplicate or stale commit
	_phase = COMMITTING  # first: synchronous re-entry cannot start a second commit
	var run: int = _run_id
	if not _alive() or not _commit_preconditions():
		_end_blocked(true)
		return
	var rec: Dictionary = _ctx["rec"]
	var ok: bool = _commit_leash() if _ctx["seq_id"] == LEASH_SEQUENCE else _commit_effects()
	if run != _run_id or _phase != COMMITTING:
		return  # a re-entrant boundary ended or replaced this run
	if not ok:
		_end_blocked(true)
		return
	if not _session_alive():
		_dismiss_result_by_id(_result_shown)  # the old game's result text (if this run opened it) must not stay open over the new game
		_cleanup("dead")  # new_game() ran during the effects: nothing of this run belongs to the new game
		return
	_ctx["done_flag"] = str(rec["done_flag"])
	_phase = COMMITTED
	if not bool(_ui().call("is_dialogue_open")):
		_cleanup("committed")  # the result text already ended inside the call


## The director is not running and the UI shows no dialogue and is not choosing.
func _commit_ready() -> bool:
	if is_instance_valid(director) and bool(director.call("is_running")):
		return false
	var u: Node = _ui()
	return is_instance_valid(u) and not bool(u.call("is_dialogue_open")) and not bool(u.call("is_choice_open"))


func _commit_preconditions() -> bool:
	if not _commit_ready():
		return false
	var result: String = str(_ctx["result"])
	var database: Object = db
	if database == null and is_instance_valid(director):
		database = director.call("get_db")
	if database != null and not bool(database.call("has", result)):
		return false
	var done: Variant = GameState.get_flag(str(_ctx["rec"]["done_flag"]), false)
	return not (typeof(done) == TYPE_BOOL and done)


## Data-effect sequences (round 3): the completion effects (done flag, stat deltas, published facts: `HomeSequences.effects_for`) are applied HERE, one at a time,
## through `DialogueRules`, and the run's game is checked BEFORE each one. A `new_game()` fired from inside an effect (the old puppy's `stat_changed`, say) therefore
## receives none of the remaining effects, no rollback write and no result text; only after every effect landed and was read back is the (text-only) result dialogue
## played. Round 4: when the run is ended from inside an effect while its game is still the current one (a scene change, a `reset()` that kept the game objects), what
## the run already applied is rolled back on the captured objects, so the game is as before the commit and the action can be retried. Returns false (everything this run
## changed rolled back) when the proof fails or the run was interrupted, true otherwise (a dead game is ended by the caller, writing nothing more).
func _commit_effects() -> bool:
	var rec: Dictionary = _ctx["rec"]
	var variant: Dictionary = _ctx["variant"]
	var puppy_state: PuppyState = _ctx["puppy_state"]
	var flags: Dictionary = _ctx["flags"]
	var session: int = int(_ctx["session"])
	var effects: Array = _seqs.effects_for(str(_ctx["seq_id"]), variant)
	var keys: Array[String] = [str(rec["done_flag"])]
	for fact: Variant in (variant.get("facts", {}) as Dictionary):
		keys.append(str(fact))
	var before_flags: Dictionary = {}
	for key: String in keys:
		before_flags[key] = flags.get(key, null)
	var before_stats: Dictionary = {}
	for stat: String in PuppyState.STATS:
		before_stats[stat] = puppy_state.get_stat(stat)
	var rules := DialogueRules.new()
	var run: int = _run_id
	for effect: Variant in effects:
		if run != _run_id or session != _session or _phase != COMMITTING or not _same_game(puppy_state, flags):
			break
		rules.apply(effect, GameState)
	if not _same_game(puppy_state, flags):
		return true  # the game was replaced under an effect: none of the rest belongs to the new game, nothing is rolled back into it
	if run != _run_id or session != _session or _phase != COMMITTING:
		_rollback(puppy_state, flags, keys, before_flags, before_stats)  # the run was ended from inside an effect, in its own game: no partial commit stays
		return false
	var proved: bool = _is_true(flags.get(str(rec["done_flag"]), null))
	for fact: Variant in (variant.get("facts", {}) as Dictionary):
		proved = proved and flags.get(str(fact), null) == (variant["facts"] as Dictionary)[fact]
	if proved:
		_play_result()
		return true
	_rollback(puppy_state, flags, keys, before_flags, before_stats)
	return false


## The captured game objects are still the current game's.
func _same_game(puppy_state: PuppyState, flags: Dictionary) -> bool:
	return GameState.puppy == puppy_state and is_same(GameState.flags, flags)


## Run-scoped rollback, on the captured objects only: the flags this run set and the actual stat deltas it applied.
func _rollback(puppy_state: PuppyState, flags: Dictionary, keys: Array[String], before_flags: Dictionary, before_stats: Dictionary) -> void:
	for key: String in keys:
		if before_flags[key] == null:
			flags.erase(key)
		else:
			flags[key] = before_flags[key]
	for stat: String in PuppyState.STATS:
		var delta: float = puppy_state.get_stat(stat) - float(before_stats[stat])
		if not is_zero_approx(delta):
			puppy_state.set_stat(stat, puppy_state.get_stat(stat) - delta)


## The leash sequence: the guarded commit first, then the text-only result.
func _commit_leash() -> bool:
	var ok: bool = bool(leash_committer.call()) if leash_committer.is_valid() else LeashCommit.commit_clip()
	if ok:
		if is_instance_valid(dog):
			dog.call("set_leash_preview", int(_ctx.get("token", 0)), false)  # the preview ends before the result text (design 3.1)
		_play_result()
	return ok


func _play_result() -> void:
	var result: String = str(_ctx["result"])
	var session: int = _session
	_result_shown = result
	var lines := PackedStringArray(["..."])
	_ui().call("play_dialogue", result, "", lines, result, _player())  # un-awaited on purpose: the coroutine suspends at its first line
	if session != _session or _phase != COMMITTING:
		_dismiss_result_by_id(result)  # a listener of the text's own start ended this run (a reset): the old text must not open over the new game


## Closes the result text `id` if it is the dialogue the UI shows now (the text this run opened, never another game's dialogue).
func _dismiss_result_by_id(id: String) -> void:
	if id.is_empty():
		return
	var u: Node = _ui()
	var guard: int = 0
	while is_instance_valid(u) and bool(u.call("is_dialogue_open")) and str(u.call("get_dialogue_id")) == id and guard < 16:
		u.call("advance")
		guard += 1
	if _result_shown == id:
		_result_shown = ""


func _end_blocked(announce: bool) -> void:
	if announce and is_instance_valid(_ui()):
		_ui().call("toast", BLOCKED_TOAST)
	_cleanup("blocked")


# --- Cleanup -------------------------------------------------------------------------------------

func _cleanup(outcome: String) -> void:
	if _phase == CLEANUP or (_phase == IDLE and _ctx.is_empty()):
		return
	_phase = CLEANUP
	set_process(false)
	var committed: bool = outcome == "committed"
	if not committed:
		_dismiss_result_by_id(_result_shown)  # a result text this run opened must not outlive it (a reset, a cancel)
	var seq_id: String = str(_ctx.get("seq_id", ""))
	if _seq != null and _seq.get_state() == HomeSequence.RUNNING:
		_seq.cancel()
	if _props != null:
		_props.settle(_ctx.get("snapshot", {}), committed, GameState if _session_alive() else null)
	var token: int = int(_ctx.get("token", 0))
	if token != 0 and is_instance_valid(dog):
		dog.call("release_hold_lease", token)  # inert when stale; a borrowed lease never releases the opening's hold
	if bool(_ctx.get("borrowed", false)) and opening != null and is_instance_valid(opening) and opening.has_method("restore_waiting_pose"):
		opening.call("restore_waiting_pose", int(_ctx.get("borrow_gen", -1)))
	_seq = null
	_driver = null
	_props = null
	_ctx = {}
	_result_shown = ""
	_release_lock()
	_phase = IDLE
	_last_outcome = outcome
	run_finished.emit(seq_id, outcome)


## Pops the lock this acquisition pushed, and only while it is still that one: the same game (the flags object captured at the push) and the reason still held.
## After a `new_game()` the old acquisition's cleanup never pops a `home_action` lock of the new game.
func _release_lock() -> void:
	var owned: bool = _lock_owned and is_same(GameState.flags, _lock_flags)
	_lock_owned = false
	_lock_flags = {}
	if owned and GameState.get_input_lock_reasons().has(LOCK_ACTION):
		GameState.pop_input_lock(LOCK_ACTION)


func _on_scene_changed(scene_id: String) -> void:
	match _phase:
		ACTING, COMMITTING:
			_cleanup("cancelled")
		COMMITTED:
			_cleanup("committed")
	if scene_id == HOUSE_SCENE and _phase == IDLE:
		_show_saved_props()


## Entering the house: the hook is empty exactly while the leash is collected, the bowl is empty (the saved game's picture, HomeProps.apply_from_flags).
func _show_saved_props() -> void:
	var world: Node = _world()
	if not is_instance_valid(world):
		return
	var props := HomeProps.new()
	if props.bind(world):
		props.apply_from_flags(GameState)


# --- Liveness ------------------------------------------------------------------------------------

## This run belongs to the current game: the session counter, and the GameState puppy and flags objects it captured.
func _session_alive() -> bool:
	if _ctx.is_empty():
		return false
	return int(_ctx["session"]) == _session and GameState.puppy == _ctx["puppy_state"] and is_same(GameState.flags, _ctx["flags"])


## The run can go on: its game, the lock (lock presence is not ownership, but a lost lock means the run was reset), the same dog, a valid
## lease, the same scene.
func _alive() -> bool:
	if _ctx.is_empty() or not _session_alive():
		return false
	if not _lock_still_ours():
		return false
	var node: Variant = _ctx["dog"]
	if not is_instance_valid(node) or node != dog or not (node as Node).is_inside_tree():
		return false
	if not bool(dog.call("hold_lease_valid", int(_ctx["token"]))):
		return false
	return _scene_id() == str(_ctx["scene"])


## The lock this acquisition pushed is still held in the game it was pushed in.
func _lock_still_ours() -> bool:
	return _lock_owned and is_same(GameState.flags, _lock_flags) and GameState.get_input_lock_reasons().has(LOCK_ACTION)


## A run whose game is gone (new_game or a reset) is dropped before anything else arms.
func _drop_if_dead() -> void:
	if _phase != IDLE and not _alive():
		_cleanup("dead" if not _session_alive() else "cancelled")
	elif _phase == IDLE and _lock_owned and not _lock_still_ours():
		_lock_owned = false  # new_game() cleared our lock (and a new game may hold its own of the same name): it is not ours to pop any more
		_lock_flags = {}


# --- Helpers -------------------------------------------------------------------------------------

func _router() -> Node:
	return router if router != null else SceneRouter


func _ui() -> Node:
	return ui if ui != null else UI


func _world() -> Node:
	var r: Node = _router()
	return r.call("get_world") if r != null else null


func _player() -> Node:
	var r: Node = _router()
	return r.call("get_player") if r != null else null


func _scene_id() -> String:
	var r: Node = _router()
	return str(r.call("get_current_scene_id")) if r != null and r.has_method("get_current_scene_id") else ""


static func _is_true(value: Variant) -> bool:
	return typeof(value) == TYPE_BOOL and value == true


## The test-switch driver: every step finishes at once.
class FixtureDriver extends RefCounted:
	func start_step(_step: Dictionary) -> int:
		return 1  # HomeSequence.DONE

	func step_running(_step: Dictionary, _dt: float) -> int:
		return 1
