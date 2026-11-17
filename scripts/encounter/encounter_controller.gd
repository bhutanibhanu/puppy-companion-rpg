## The Emma and Cooper encounter controller (encounter-emma-cooper T11; design §5.2 to §5.4, §5.7).
## A Node that binds ONE EncounterSession (the pure state machine, T6) to the live Emma, Cooper,
## puppy and player, and carries out the commands the session returns. It owns no rules: every
## decision comes from the session, every number from the encounter data. It is NOT part of any
## world (the director, T17, adds it under Main), so it survives a scene swap long enough to tear
## itself down. Reference it as
## `const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")` (D-017).
##
## setup(args: Dictionary) -> bool
##   world (Node), emma (NpcActor), cooper (DogController), puppy (DogController) and player (the
##   router's player node, anything with get_mover()) are required and must be valid. Optional:
##   router (a SceneRouter instance, null = the SceneRouter autoload), ui (a ui.gd instance, null =
##   the UI autoload), db (an EncounterDB, null = EncounterDB.load_default()), talk_db (a
##   DialogueDB, null = EncounterTalk.load_default_db()), state (a game_state.gd instance, null =
##   the GameState autoload; it supplies the puppy's temperament and the dialogue tokens. Input
##   locks always go to the GameState autoload, because that is what the player controller and the
##   UI read). Returns false with a push_error, and wires nothing, when an argument is missing or
##   invalid, the data lacks the tuning the session needs, or setup was already called. On success
##   it creates the session (tuning merged from the db: zones, tiers, pressure and the puppy tiers;
##   the tag vocabulary and consequences from the db; the puppy's temperament id), sets Emma's talk
##   override to _on_talk, and connects Events.scene_changed and Emma's tree_exiting.
##
## Queries: get_session() (the EncounterSession, null before setup), is_active() (true from the
## start of the conversation until teardown), is_torn_down(), get_teardown_reason() ("" until
## torn down), get_phase_name() (the session state's name, "" before setup), holds_lock() (this
## controller pushed the "encounter" input lock and has not popped it), is_no_swap().
## Signal teardown_done(reason) is emitted once, at the end of teardown().
##
## Conversation (the part T11 owns). Emma's talk override _on_talk runs when the player presses E
## on her while the session is AVAILABLE and the controller is not torn down (any other time it
## does nothing). It tells the session {talk_started}, takes control of Emma, turns her toward the
## player (the dominant axis, DogController.facing_toward) after waiting, within the data's
## settle_timeout_s, for a step she was in the middle of, and plays the dialogue
## "emma_cooper.conversation" through EncounterTalk on the injected ui. Then it reads the trail:
## "ask_experience" or "ask_excited" present -> {asked, which: experience | excited}; the LAST id
## decide_decline, decide_watch or decide_greet -> {decision, choice: decline | watch | greet}. A
## trail with no decision (the ui was freed, the talk was interrupted) is a cancellation:
## teardown("cancelled"), nothing recorded. The commands the session returns go to _execute().
##
## _execute(commands) carries them out in order (a coroutine, it stops when torn down):
##   run_talk           nothing (the talk is already running).
##   resolve            _complete(cmd). In T11 this is a PLACEHOLDER SEAM: it plays
##                      "emma_cooper.closing.<outcome>" and ends the encounter without writing
##                      anything. T15 replaces its body with the record, tags, stats and signal.
##   teardown           teardown(reason) (a reason of REASONS; "cancelled" from the session).
##   stage, movement_free, show_menu, checkpoint, react, zone_changed, give_room, ask_owner,
##   contact, overwhelmed   not implemented yet (T12 to T14): push_warning, nothing else.
##
## Input lock: _push_lock() / _pop_lock() use the reason "encounter" on the GameState autoload.
## The controller pushes it only when it was not held and pops only what it pushed (a lock someone
## else holds under that reason, or another reason, is never touched, and a lost lock is never
## popped, so no warning). T12 pushes it at SETUP.
##
## No-swap guard (design §5.4). set_no_swap(enabled) (T12 turns it on at SETUP; it stays on to the
## end). While enabled the player mover's swap_partner is forced to null: at once, after every
## rebind the controller causes (T12 to T14 call _after_rebind() after hold, release and
## setup_follow, because TrailFollow.bind sets swap_partner again), and EVERY FRAME from _process,
## which runs at process_priority NO_SWAP_PRIORITY (-100), before the player's own _process that
## polls movement. The player mover is resolved again from the player node each time (never
## cached), because a scene change gives it a new grid. Turning it off restores
## swap_partner = the puppy's mover when the puppy is bound to the player mover, else null.
##
## teardown(reason) (reasons: completed, cancelled, scene_changed, world_detached, world_freed,
## controller_freed). Idempotent: a second call does nothing and warns about nothing. In order:
## when the session is neither resolved nor COMPLETE it is told {cancel}; the "encounter" lock is
## popped when held; Emma's talk override is cleared and her control released (a freed actor is
## skipped); Cooper and the puppy are released when held; the swap partner is restored; the camera
## helper is released (_release_camera, nothing yet, T19); every connection the controller made is
## disconnected; teardown_done(reason) is emitted. Triggers: the caller (completion,
## cancellation); Events.scene_changed while the router is transitioning ("scene_changed");
## Emma's tree_exiting ("scene_changed" while the router is transitioning, "world_freed" when Emma
## or her world is queued for deletion, else "world_detached": a failed swap or a detached world;
## T20 adds the Cooper repair); the controller leaving the tree or being freed
## ("controller_freed"). Cooper or the puppy becoming invalid never crashes it.
extends Node

const Self := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterTalk := preload("res://scripts/encounter/encounter_talk.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

## The input-lock reason (D-018). Exactly what is pushed is popped.
const LOCK_REASON: String = "encounter"
## Runs before the player's own _process (default priority 0), so the guard clears the swap
## partner before the player polls movement.
const NO_SWAP_PRIORITY: int = -100
const CONVERSATION_ID: String = "emma_cooper.conversation"
const CLOSING_PREFIX: String = "emma_cooper.closing."
const REASONS: Array[String] = ["completed", "cancelled", "scene_changed", "world_detached",
		"world_freed", "controller_freed"]
## Commands handled by T12 to T14 (see the header).
const LATER_COMMANDS: Array[String] = ["stage", "movement_free", "show_menu", "checkpoint", "react",
		"zone_changed", "give_room", "ask_owner", "contact", "overwhelmed"]
const DECISIONS: Dictionary = {
	"decide_decline": "decline", "decide_watch": "watch", "decide_greet": "greet",
}

## Emitted once, at the end of teardown().
signal teardown_done(reason: String)

var _world: Node = null
var _emma: NpcActor = null
var _cooper: DogController = null
var _puppy: DogController = null
var _player: Node = null
var _router: Node = null
var _ui: Node = null
var _db: EncounterDB = null
var _talk_db: DialogueDB = null
var _state: Object = null
var _session: EncounterSession = null
var _is_setup: bool = false
var _conversation_started: bool = false
var _torn_down: bool = false
var _teardown_reason: String = ""
var _lock_held: bool = false
var _no_swap: bool = false
var _connected: bool = false


func _init() -> void:
	process_priority = NO_SWAP_PRIORITY


func _ready() -> void:
	set_process(_no_swap)  # per-frame work only while the no-swap guard is on


func _process(_delta: float) -> void:
	if _no_swap and not _torn_down:
		_clear_swap()


func _exit_tree() -> void:
	teardown("controller_freed")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		teardown("controller_freed")


# --- Setup -------------------------------------------------------------------------------------

## Wires one session to the live actors (see the header).
func setup(args: Dictionary) -> bool:
	if _is_setup:
		push_warning("EncounterController.setup: already set up")
		return false
	var emma: NpcActor = _live(args, "emma") as NpcActor
	var cooper: DogController = _live(args, "cooper") as DogController
	var puppy: DogController = _live(args, "puppy") as DogController
	var player: Node = _live(args, "player") as Node
	if _live(args, "world") == null:
		return _fail("setup needs a valid world")
	if emma == null:
		return _fail("setup needs a valid Emma (NpcActor)")
	if cooper == null:
		return _fail("setup needs a valid Cooper (DogController)")
	if puppy == null:
		return _fail("setup needs a valid puppy (DogController)")
	if player == null or not player.has_method("get_mover"):
		return _fail("setup needs a valid player node with get_mover()")
	var db: EncounterDB = args.get("db") as EncounterDB
	if db == null:
		db = EncounterDB.load_default()
	for section: String in ["zones", "tiers", "pressure", "consequences"]:
		if not db.has_tuning(section):
			return _fail("the encounter tuning has no valid \"%s\" section" % section)
	var state: Object = args.get("state") as Object
	if state == null:
		state = GameState
	var puppy_state: Variant = state.get("puppy")
	var temperament: String = ""
	if puppy_state != null:
		temperament = str(puppy_state.get("temperament_id"))
	var tuning: Dictionary = {
		"zones": db.get_tuning("zones"),
		"tiers": db.get_tuning("tiers"),
		"pressure": db.get_tuning("pressure"),
		"puppy_tiers": db.get_puppy_tiers(),
	}
	var session: EncounterSession = EncounterSession.new()
	if not session.setup(tuning, db.get_tags(), db.get_tuning("consequences"), temperament):
		return _fail("the session rejected the tuning")
	_world = _live(args, "world")
	_emma = emma
	_cooper = cooper
	_puppy = puppy
	_player = player
	_router = _live(args, "router")
	_ui = _live(args, "ui")
	_db = db
	_talk_db = args.get("talk_db") as DialogueDB
	if _talk_db == null:
		_talk_db = EncounterTalk.load_default_db()
	_state = state
	_session = session
	_is_setup = true
	_emma.set_talk_override(_on_talk)
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)
	if not _emma.tree_exiting.is_connected(_on_emma_exiting):
		_emma.tree_exiting.connect(_on_emma_exiting)
	_connected = true
	return true


## args[key] when it is a live Node, else null (a freed instance never reaches a typed variable).
func _live(args: Dictionary, key: String) -> Node:
	var value: Variant = args.get(key)
	if value is Object and is_instance_valid(value) and value is Node:
		return value as Node
	return null


func _fail(message: String) -> bool:
	push_error("EncounterController.setup: " + message)
	return false


# --- Queries -----------------------------------------------------------------------------------

func get_session() -> EncounterSession:
	return _session


## True from the start of the conversation until teardown.
func is_active() -> bool:
	return _conversation_started and not _torn_down


func is_torn_down() -> bool:
	return _torn_down


func get_teardown_reason() -> String:
	return _teardown_reason


func get_phase_name() -> String:
	return EncounterSession.state_name(_session.get_state()) if _session != null else ""


## True while this controller holds the "encounter" input lock it pushed.
func holds_lock() -> bool:
	return _lock_held


func is_no_swap() -> bool:
	return _no_swap


# --- Conversation ------------------------------------------------------------------------------

## Emma's talk override (E on her). A coroutine (see the header).
func _on_talk() -> void:
	if _torn_down or _session == null or _session.get_state() != EncounterSession.AVAILABLE:
		return
	_conversation_started = true
	var started: Array[Dictionary] = _session.handle({"type": "talk_started"})
	if not _emma.take_control():
		teardown("cancelled")
		return
	await _wait_still(_emma.get_mover())
	if _torn_down:
		return
	_face_player()
	await _execute(started)
	if _torn_down:
		return
	var trail: Array[String] = await EncounterTalk.play(_ui_node(), _talk_db, CONVERSATION_ID, _state)
	if _torn_down:
		return
	var decision: String = ""
	if not trail.is_empty():
		decision = str(DECISIONS.get(trail[trail.size() - 1], ""))
	if decision.is_empty():
		teardown("cancelled")  # interrupted: nothing is recorded
		return
	if trail.has("ask_experience"):
		_session.handle({"type": "asked", "which": "experience"})
	if trail.has("ask_excited"):
		_session.handle({"type": "asked", "which": "excited"})
	await _execute(_session.handle({"type": "decision", "choice": decision}))


## Carries out the session's commands in order (see the header). A coroutine.
func _execute(commands: Array[Dictionary]) -> void:
	for cmd: Dictionary in commands:
		if _torn_down:
			return
		var type: String = str(cmd.get("type", ""))
		if type == "run_talk":
			continue
		elif type == "resolve":
			await _complete(cmd)
		elif type == "teardown":
			var reason: String = str(cmd.get("reason", "cancelled"))
			teardown(reason if reason in REASONS else "cancelled")
		elif type in LATER_COMMANDS:
			push_warning("EncounterController: command '%s' is not implemented yet (T12-T14)" % type)
		else:
			push_warning("EncounterController: unknown command '%s'" % type)


## PLACEHOLDER SEAM (T11). T15 replaces this body with the completion block (record the outcome,
## write the tags flag, apply the stats, emit the signal, once and consistently). For now it only
## plays Emma's closing line for the outcome and ends the encounter, recording nothing.
func _complete(cmd: Dictionary) -> void:
	await EncounterTalk.play(_ui_node(), _talk_db, CLOSING_PREFIX + str(cmd.get("outcome", "")), _state)
	if _torn_down:
		return
	_session.handle({"type": "completed"})
	teardown("completed")


## Turns Emma toward the player along the dominant axis.
func _face_player() -> void:
	var mover: GridMover = _player_mover()
	if mover == null or not is_instance_valid(_emma):
		return
	var dir: Vector2i = DogController.facing_toward(_emma.get_mover().cell, mover.cell)
	if dir != Vector2i.ZERO:
		_emma.control_face(dir)


## Waits (frames, bounded by the data's settle_timeout_s) until `mover` finished its step.
func _wait_still(mover: GridMover) -> void:
	var budget_s: float = 3.0
	if _db != null and _db.has_tuning("timings"):
		budget_s = float(_db.get_tuning("timings").get("settle_timeout_s", budget_s))
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	while tree != null and not _torn_down and is_instance_valid(mover) and mover.is_moving() \
			and Time.get_ticks_msec() < deadline:
		await tree.process_frame


func _ui_node() -> Node:
	return _ui if _ui != null and is_instance_valid(_ui) else UI


# --- Input lock --------------------------------------------------------------------------------

## Pushes the "encounter" lock unless it is already held (by this controller or anyone).
func _push_lock() -> void:
	if _lock_held or GameState.get_input_lock_reasons().has(LOCK_REASON):
		return
	GameState.push_input_lock(LOCK_REASON)
	_lock_held = true


## Pops the lock only when this controller pushed it and it is still held.
func _pop_lock() -> void:
	if not _lock_held:
		return
	_lock_held = false
	if GameState.get_input_lock_reasons().has(LOCK_REASON):
		GameState.pop_input_lock(LOCK_REASON)


# --- No-swap guard -----------------------------------------------------------------------------

## Turns the no-swap guard on or off (see the header). Ignored when turned on after teardown.
func set_no_swap(enabled: bool) -> void:
	if enabled and _torn_down:
		return
	_no_swap = enabled
	set_process(enabled)
	if enabled:
		_clear_swap()
	else:
		_restore_swap()


## Call after every hold, release or setup_follow the controller makes (TrailFollow.bind sets the
## swap partner again).
func _after_rebind() -> void:
	if _no_swap:
		_clear_swap()


func _clear_swap() -> void:
	var mover: GridMover = _player_mover()
	if mover != null:
		mover.swap_partner = null


## swap_partner = the puppy's mover while the puppy is bound to the player mover, else null.
func _restore_swap() -> void:
	var mover: GridMover = _player_mover()
	if mover == null:
		return
	var partner: GridMover = null
	if is_instance_valid(_puppy) and _puppy.follow.is_bound() and _puppy.follow.get_leader() == mover:
		partner = _puppy.get_mover()
	mover.swap_partner = partner


## The player's mover, resolved again every time (a scene change gives the player a new grid).
func _player_mover() -> GridMover:
	if _player == null or not is_instance_valid(_player) or not _player.has_method("get_mover"):
		return null
	return _player.call("get_mover") as GridMover


# --- Teardown ----------------------------------------------------------------------------------

## Ends the encounter exactly once (see the header).
func teardown(reason: String) -> void:
	if _torn_down:
		return
	_torn_down = true
	_teardown_reason = reason
	if not reason in REASONS:
		push_warning("EncounterController.teardown: unknown reason '%s'" % reason)
	if _session != null and not _session.is_resolved() \
			and _session.get_state() != EncounterSession.COMPLETE:
		_session.handle({"type": "cancel"})
	_pop_lock()
	if is_instance_valid(_emma):
		_emma.clear_talk_override()
		_emma.release_control()
	for dog: Variant in [_cooper, _puppy]:  # untyped: either may have been freed
		if is_instance_valid(dog) and (dog as DogController).is_held():
			(dog as DogController).release()
	set_no_swap(false)
	_release_camera()
	_disconnect_all()
	teardown_done.emit(reason)


## Seam for T19: release the camera focus helper. There is none yet.
func _release_camera() -> void:
	pass


func _disconnect_all() -> void:
	if not _connected:
		return
	_connected = false
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	if is_instance_valid(_emma) and _emma.tree_exiting.is_connected(_on_emma_exiting):
		_emma.tree_exiting.disconnect(_on_emma_exiting)


func _router_transitioning() -> bool:
	var router: Node = _router if _router != null and is_instance_valid(_router) else SceneRouter
	return router.call("is_transitioning")


## Only our router's swap counts (it is still transitioning when it emits).
func _on_scene_changed(_scene_id: String) -> void:
	if _router_transitioning():
		teardown("scene_changed")


## Emma is leaving the tree: her world was detached (a scene swap, a failed swap) or freed.
func _on_emma_exiting() -> void:
	if _router_transitioning():
		teardown("scene_changed")
	elif _emma.is_queued_for_deletion() or (is_instance_valid(_world) and _world.is_queued_for_deletion()):
		teardown("world_freed")
	else:
		teardown("world_detached")
