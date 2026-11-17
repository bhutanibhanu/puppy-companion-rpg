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
##   resolve            _complete(cmd) (T15): in one synchronous block, EncounterRules.complete
##                      (record_encounter, then only on true the flag TAGS_FLAG and the outcome's
##                      stat deltas), then emit `completed(id, outcome, tags)`, then play
##                      "emma_cooper.closing.<outcome>", then teardown("completed"). When the
##                      encounter was already completed: nothing changes, no signal, no closing
##                      line, just teardown("completed"). The state is the injected `state`.
##   teardown           teardown(reason) (a reason of REASONS; "cancelled" from the session).
##   stage              _stage(mode) (T12, see "Staging" below).
##   movement_free      pops the "encounter" lock when this controller holds it (no beat is running).
##   show_menu          phase "NO_STAGE" (T12): plays "emma_cooper.no_room" through EncounterTalk (it
##                      has its own menu, no ui.choose) and answers the session with
##                      {action, id: watch_here | goodbye, has_room_behind: false}. Other phases
##                      are T13/T14: push_warning, nothing else.
##   checkpoint, react, zone_changed, give_room, ask_owner, contact, overwhelmed
##                      not implemented yet (T13, T14): push_warning, nothing else.
##
## Staging (T12, design §3 step 3, §4.1, §5.3, §5.4). The command {stage, mode} runs _stage(mode), a
## coroutine; a second stage while one runs is ignored with a warning. It waits (settle_timeout_s)
## for Emma to stand still, then builds the ACTUAL cells {emma, player, puppy, cooper} and the merged
## tuning (the db "staging" section plus the top-level leave_radius), doors = DogController.door_cells
## and avoid = NpcActor.reserved_cells, and calls Stage.find. The no-swap guard turns on here and stays
## on to the end. {} (no stage): nothing moves, session {no_stage}, which opens the NO_STAGE menu.
## Otherwise: the "encounter" lock is pushed and the puppy held (_after_rebind) BEFORE Emma's short
## line "emma_cooper.staging" plays (so the puppy cannot wander while the line is read), then Emma
## walks the path with control_step, one cell at a time, awaiting her mover's step_finished with a
## budget of 3 x step_time + 0.5 s (never a fixed sleep, never a teleport). A blocked step is retried
## after timings.retry_s up to timings.step_retry_max times; then Stage.find runs ONCE more from where
## she stands (the blocked cell is added to `avoid`) and the new path is walked. If that also gives {}
## or fails: ABORT. Cooper stays a bound follower while she walks. On arrival Cooper is held and walked to his
## cooper_start cell by cell: a BFS route (_route_cells, because approach(cell) only lowers the distance
## and cannot go around Emma) and one approach(next cell) per step, each awaited on his step_finished, at most
## timings.cooper_start_steps steps within timings.settle_timeout_s; then manhattan(puppy, Cooper) must
## be >= staging.observe_min, else ABORT. On success: puppy.release(), the lock popped, session
## {staged}. ABORT: Cooper and the puppy are released, the lock popped, nothing recorded
## (_stage_result is {}), session {no_stage} (the no_room menu). Emma stays controlled, the no-swap
## stays on. get_stage_result() is the Stage.find record in force ({emma_cell, axis, back_cells,
## cooper_start, retreat_path, path}) for T13/T14, {} when none. _has_room_behind() is true when the
## cell straight behind Emma's CURRENT cell along the stored axis is free. Reusable helpers:
## _wait_step(mover, budget_s), _walk_cells(mover, stepper, cells, retries) and _sleep(seconds).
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
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Stage := preload("res://scripts/encounter/stage.gd")

## The input-lock reason (D-018). Exactly what is pushed is popped.
const LOCK_REASON: String = "encounter"
## Runs before the player's own _process (default priority 0), so the guard clears the swap
## partner before the player polls movement.
const NO_SWAP_PRIORITY: int = -100
const CONVERSATION_ID: String = "emma_cooper.conversation"
const CLOSING_PREFIX: String = "emma_cooper.closing."
## Completion (T15, S2/S9). The id is taken from the db when it has one.
const ENCOUNTER_ID: String = "emma_cooper"
const TAGS_FLAG: String = "encounter.emma_cooper.tags"
const REASONS: Array[String] = ["completed", "cancelled", "scene_changed", "world_detached",
		"world_freed", "controller_freed"]
## Commands handled by T12 to T14 (see the header).
const LATER_COMMANDS: Array[String] = ["checkpoint", "react", "zone_changed", "give_room",
		"ask_owner", "contact", "overwhelmed"]
const DECISIONS: Dictionary = {
	"decide_decline": "decline", "decide_watch": "watch", "decide_greet": "greet",
}

## Emitted once, at the end of teardown().
signal teardown_done(reason: String)
## Emitted ONCE, only after the record, the tags flag and the stat changes are all in place (T15).
## T17's EncounterDirector forwards it as `encounter_completed`.
signal completed(encounter_id: String, outcome: String, tags: PackedStringArray)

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
var _staging: bool = false
var _stage_result: Dictionary = {}
var _last_found: Dictionary = {}  # the Stage.find record the walk ended on (T12)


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
		elif type == "stage":
			await _stage(str(cmd.get("mode", "")))
		elif type == "movement_free":
			_pop_lock()
		elif type == "show_menu":
			if str(cmd.get("phase", "")) == "NO_STAGE":
				await _show_no_room()
			else:
				push_warning("EncounterController: menu phase '%s' is not implemented yet (T13/T14)" % cmd.get("phase", ""))
		elif type in LATER_COMMANDS:
			push_warning("EncounterController: command '%s' is not implemented yet (T12-T14)" % type)
		else:
			push_warning("EncounterController: unknown command '%s'" % type)


## Completion (T15, design §6.4). `cmd` is the session's resolve command. ONE SYNCHRONOUS BLOCK, no
## await: the stat deltas, then EncounterRules.complete (record_encounter, and only when it
## returned true the tags flag and the stat changes). Only when that succeeded, `completed` is
## emitted (so every listener sees record, flag and stats in place), then Emma's closing line plays.
## When the encounter was already completed nothing changes, nothing is emitted and there is no
## closing line. Teardown during the closing line leaves the (already consistent) state alone.
func _complete(cmd: Dictionary) -> void:
	if _torn_down or _session == null:
		return
	var outcome: String = str(cmd.get("outcome", ""))
	var tags: PackedStringArray = PackedStringArray()
	for tag: Variant in cmd.get("tags", []):
		tags.append(str(tag))
	var cfg: Variant = _db.get_tuning("consequences") if _db != null and _db.has_tuning("consequences") else {}
	var deltas: Dictionary = EncounterRules.consequences(outcome, cmd.get("recovered", false) == true,
			cfg if cfg is Dictionary else {})
	var id: String = _encounter_id()
	# --- the one synchronous block (no await until it ends) ---
	var ok: bool = EncounterRules.complete(_state, id, outcome, TAGS_FLAG, Array(tags), deltas)
	if ok:
		completed.emit(id, outcome, tags)
	# --- end of the block ---
	if ok:
		await EncounterTalk.play(_ui_node(), _talk_db, CLOSING_PREFIX + outcome, _state)
		if _torn_down:
			return
	_session.handle({"type": "completed"})
	teardown("completed")


## The encounter id: the db's when it has one, else ENCOUNTER_ID.
func _encounter_id() -> String:
	var id: String = _db.get_encounter_id() if _db != null else ""
	return id if not id.is_empty() else ENCOUNTER_ID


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


# --- Staging (T12) -----------------------------------------------------------------------------

const STAGING_ID: String = "emma_cooper.staging"
const NO_ROOM_ID: String = "emma_cooper.no_room"
const NO_ROOM_ACTIONS: Array[String] = ["watch_here", "goodbye"]
const STAGE_TUNING_KEYS: Array[String] = ["walk_max", "observe_min", "staging_margin", "lead_reach",
		"back_room"]


## The Stage.find record in force ({} when there is none), see the header.
func get_stage_result() -> Dictionary:
	return _stage_result.duplicate(true)


func is_staging() -> bool:
	return _staging


## Runs the whole staging (see the header). A coroutine; one at a time.
func _stage(mode: String) -> void:
	if _staging:
		push_warning("EncounterController: a stage is already running, '%s' ignored" % mode)
		return
	_staging = true
	await _stage_run()
	_staging = false


func _stage_run() -> void:
	_stage_result = {}
	await _wait_still(_emma.get_mover())
	if _torn_down:
		return
	set_no_swap(true)  # from here to the end
	var found: Dictionary = _find_stage([])
	if found.is_empty():
		await _execute(_session.handle({"type": "no_stage"}))
		return
	_push_lock()
	_puppy.hold()
	_after_rebind()
	await EncounterTalk.play(_ui_node(), _talk_db, STAGING_ID, _state)
	if _torn_down:
		return
	var ok: bool = await _walk_emma_to_stage(found)
	if _torn_down:
		return
	if ok:
		ok = await _stage_cooper()
	if _torn_down:
		return
	if not ok:
		await _abort_staging()
		return
	_puppy.release()
	_after_rebind()
	_pop_lock()
	_stage_result = _last_found
	await _execute(_session.handle({"type": "staged"}))


## Stage.find from the ACTUAL cells; `extra_avoid` is added to the reserved cells.
func _find_stage(extra_avoid: Array[Vector2i]) -> Dictionary:
	var player: GridMover = _player_mover()
	var grid: Variant = null
	if is_instance_valid(_world) and _world.has_method("get_grid"):
		grid = _world.call("get_grid")
	if player == null or grid == null or not is_instance_valid(_cooper) or not is_instance_valid(_puppy):
		return {}
	var tuning: Dictionary = {}
	var staging: Variant = _db.get_tuning("staging") if _db.has_tuning("staging") else {}
	for key: String in STAGE_TUNING_KEYS:
		if staging is Dictionary and staging.has(key):
			tuning[key] = staging[key]
	if _db.has_tuning("leave_radius"):
		tuning["leave_radius"] = _db.get_tuning("leave_radius")
	for key: String in tuning.keys():
		if typeof(tuning[key]) == TYPE_FLOAT and is_equal_approx(tuning[key], roundf(tuning[key])):
			tuning[key] = int(tuning[key])
	var actors: Dictionary = {
		"emma": _emma.get_mover().cell, "player": player.cell,
		"puppy": _puppy.get_mover().cell, "cooper": _cooper.get_mover().cell,
	}
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(_world)
	for cell: Vector2i in extra_avoid:
		if not cell in avoid:
			avoid.append(cell)
	return Stage.find(grid, actors, tuning, DogController.door_cells(_world), avoid)


## Walks Emma along found.path; a blocked step is retried, then ONE re-plan (see the header). True
## when she stands on the stage cell. The record the walk ended on is left in _last_found.
func _walk_emma_to_stage(found: Dictionary) -> bool:
	var emma_mover: GridMover = _emma.get_mover()
	var retries: int = int(_timing("step_retry_max", 2.0))
	var stepper: Callable = func(dir: Vector2i) -> bool: return _emma.control_step(dir)
	_last_found = found
	if await _walk_cells(emma_mover, stepper, found["path"], retries):
		return true
	if _torn_down or not is_instance_valid(_emma):
		return false
	# The cell that stayed blocked: the first cell of the path after the one she stands on.
	var blocked: Array[Vector2i] = []
	var path: Array = found["path"]
	var at: int = path.find(emma_mover.cell)
	if at + 1 < path.size():
		blocked.append(path[at + 1])
	var again: Dictionary = _find_stage(blocked)
	if again.is_empty():
		return false
	_last_found = again
	return await _walk_cells(emma_mover, stepper, again["path"], retries)


## Walks `mover` over `cells` (each 4-adjacent to the one before) with `stepper(dir) -> bool`, one
## step at a time, waiting for each step's step_finished. A blocked step is retried after
## timings.retry_s up to `retries` times. False when a step stayed blocked, did not finish in time,
## or the controller was torn down.
func _walk_cells(mover: GridMover, stepper: Callable, cells: Array, retries: int) -> bool:
	for cell: Vector2i in cells:
		var done: bool = false
		for attempt: int in retries + 1:
			if _torn_down or not is_instance_valid(mover):
				return false
			var dir: Vector2i = cell - mover.cell
			if not GridMover.is_direction(dir):
				return false
			if stepper.call(dir):
				if not await _wait_step(mover, 3.0 * mover.step_time + 0.5):
					return false
				done = true
				break
			if attempt < retries:
				await _sleep(_timing("retry_s", 0.3))
		if not done:
			return false
	return not _torn_down


## Waits (frames) until `mover`'s running step finished (its step_finished signal), at most
## `budget_s` seconds. True when it is standing still.
func _wait_step(mover: GridMover, budget_s: float) -> bool:
	if mover == null or not is_instance_valid(mover):
		return false
	var flag: Array[bool] = [not mover.is_moving()]
	var on_done: Callable = func(_cell: Vector2i) -> void: flag[0] = true
	if not flag[0]:
		mover.step_finished.connect(on_done)
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	while tree != null and not flag[0] and not _torn_down and is_instance_valid(mover) \
			and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	if is_instance_valid(mover) and mover.step_finished.is_connected(on_done):
		mover.step_finished.disconnect(on_done)
	return flag[0]


func _sleep(seconds: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	while tree != null and not _torn_down and Time.get_ticks_msec() < deadline:
		await tree.process_frame


## A number from the data's timings section.
func _timing(key: String, fallback: float) -> float:
	if _db != null and _db.has_tuning("timings"):
		return float(_db.get_tuning("timings").get(key, fallback))
	return fallback


## Emma has arrived: holds Cooper, walks him to his start cell and checks the distance.
func _stage_cooper() -> bool:
	if not is_instance_valid(_cooper) or not is_instance_valid(_puppy):
		return false
	var start: Vector2i = _last_found["cooper_start"]
	var mover: GridMover = _cooper.get_mover()
	await _wait_still(mover)  # he trailed her; let his last step end
	if _torn_down:
		return false
	_cooper.hold()
	_after_rebind()
	var max_steps: int = int(_timing("cooper_start_steps", 4.0))
	var deadline: int = Time.get_ticks_msec() + int(_timing("settle_timeout_s", 3.0) * 1000.0)
	# approach(cell) only takes steps that lower the distance to `cell`, so a start cell on the far
	# side of Emma is not reachable with approach(start) alone: plan the route cell by cell
	# (_route_cells) and approach each next cell, which is 4-adjacent, so that step always works.
	var route: Array[Vector2i] = _route_cells(mover.cell, start, max_steps, _cooper)
	var steps: int = 0
	for next: Vector2i in route:
		if steps >= max_steps or Time.get_ticks_msec() >= deadline:
			break
		if _torn_down or not _cooper.approach(next):
			break
		steps += 1
		if not await _wait_step(mover, 3.0 * mover.step_time + 0.5):
			break
	if _torn_down or mover.cell != start:
		return false
	var observe_min: int = int(_db.get_tuning("staging").get("observe_min", 5))
	return WorldGrid.manhattan(_puppy.get_mover().cell, mover.cell) >= observe_min


## The shortest walk (BFS, WorldGrid.neighbors4 order) from `from` to `to` over cells that are not
## blocked for `mover_actor` (solid, out of bounds, or occupied by another actor), as the cells to
## step to (excluding `from`). [] when there is none, or it is longer than `max_len`, or from == to.
func _route_cells(from: Vector2i, to: Vector2i, max_len: int, mover_actor: Object) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	var grid: WorldGrid = _emma.get_mover().get_grid() if is_instance_valid(_emma) else null
	if grid == null or from == to or grid.is_blocked(to, mover_actor):
		return none
	var parent: Dictionary[Vector2i, Vector2i] = {from: from}
	var depth: Dictionary[Vector2i, int] = {from: 0}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell == to:
			break
		if depth[cell] >= max_len:
			continue
		for next: Vector2i in WorldGrid.neighbors4(cell):
			if parent.has(next) or grid.is_blocked(next, mover_actor):
				continue
			parent[next] = cell
			depth[next] = depth[cell] + 1
			queue.append(next)
	if not parent.has(to):
		return none
	var route: Array[Vector2i] = []
	var at: Vector2i = to
	while at != from:
		route.push_front(at)
		at = parent[at]
	return route


## Gives everything back after a failed staging and offers watch here / goodbye.
func _abort_staging() -> void:
	if is_instance_valid(_cooper) and _cooper.is_held():
		_cooper.release()
	if is_instance_valid(_puppy) and _puppy.is_held():
		_puppy.release()
	_after_rebind()
	_pop_lock()
	_stage_result = {}
	await _execute(_session.handle({"type": "no_stage"}))


## The NO_STAGE menu: Emma's no_room dialogue (its own menu); its last node id is the answer.
func _show_no_room() -> void:
	var trail: Array[String] = await EncounterTalk.play(_ui_node(), _talk_db, NO_ROOM_ID, _state)
	if _torn_down:
		return
	var id: String = trail[trail.size() - 1] if not trail.is_empty() else ""
	if not id in NO_ROOM_ACTIONS:
		teardown("cancelled")  # interrupted: nothing is recorded
		return
	await _execute(_session.handle({"type": "action", "id": id, "has_room_behind": false}))


## True when the cell straight behind Emma's CURRENT cell along the stored axis is free (not
## solid, not occupied). False without a stage.
func _has_room_behind() -> bool:
	if _stage_result.is_empty() or not is_instance_valid(_emma):
		return false
	var grid: WorldGrid = _emma.get_mover().get_grid()
	if grid == null:
		return false
	return not grid.is_blocked(_emma.get_mover().cell + (_stage_result["axis"] as Vector2i))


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
