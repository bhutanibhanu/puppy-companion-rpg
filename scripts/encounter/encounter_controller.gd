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
##                      {action, id: watch_here | goodbye, has_room_behind: false}. Phases
##                      "OBSERVING" and "GREETING" (T13) and "RECOVERY" (T14): _show_menu (see
##                      "Observing and greeting" and "Actions"). The RECOVERY menu never offers Give
##                      them more room when Emma has no free cell behind her by then.
##   react, zone_changed, checkpoint
##                      T13, see "Observing and greeting".
##   give_room, ask_owner, contact, overwhelmed
##                      T14, see "Actions".
##
## Observing and greeting (T13, design §3 steps 4-5, §5.5, §5.6, §6.1, §6.2). After "staged" the
## session is OBSERVING or GREETING and a per-frame watcher (_watch_tick, from _process, after the
## no-swap guard) runs while the controller is not busy and not staging. Each frame it measures
## the zone, EncounterRules.zone_of(manhattan(puppy, Cooper)), and sends the session {zone, zone,
## stats: the five stats of the puppy's PuppyState, has_room_behind}; the session fires only when
## the zone changed, so one event per entry and again on re-entry. `_busy` is true while a scripted
## beat or a menu runs: the watcher, the repeated cues and the leave rule are off then.
##   react       (OBSERVING, no pause) puppy.react(the tier's emote kind) and Cooper's emote for his
##               state (the db's cooper_states emote), nothing else.
##   zone_changed nothing visible.
##   checkpoint  movement pauses: the "encounter" lock is pushed and _busy set. Beat 1, the puppy:
##               puppy.react(kind); at tier 2 (move "retreat") the puppy is held, takes ONE
##               retreat step away from Cooper (awaited), is released. Beat 2, Cooper, only
##               while EXCITED or PULLING: cooper.react("excited") and a surge of at most
##               timings.cooper_surge_steps steps (_surge_route: the cell inside his lead that is
##               nearest to the puppy, never closer than the zone allows, so the surge never walks
##               him into the close zone or into contact). Then _show_menu(actions): the labels from
##               db.get_menus(), `ui.choose(labels, false)`, and the index is mapped back to an id
##               and answered with {action, id, has_room_behind}.
## Cooper's lead is a HARD invariant: every scripted Cooper step goes through _cooper_step(next,
## kind), which refuses a destination farther than staging.lead_reach (Manhattan) from Emma's
## current cell, a step that is not one adjacent cell, or a Cooper who is not held. Routes are
## planned over free cells (_route_cells) and each step is one approach(next cell) call, awaited.
## Cues: every timings.react_repeat_s, while not busy and in OBSERVING or GREETING, the puppy's tier
## cue (once the tier was read and the zone is not "observation") and Cooper's "excited" while he is
## EXCITED or PULLING are issued again, so an emote reads as a state, not a flash.
## Leave rule: while the session is OBSERVING, GREETING or CONTEXT_DECISION and the controller is not
## busy, manhattan(player, Emma) > leave_radius sends {walked_away}; Emma's "emma_cooper.walked_away"
## line is shown as a non-blocking bubble above her and the resolve is executed. _complete skips the
## modal closing dialogue in that case (the player is far away).
## Public: request_menu() -> bool (Space: only OBSERVING or GREETING, not busy; the menu opens in
## the background and the return value says whether it did), observe_lines() -> Array[String] (Q:
## sends {observed} first, builds the view from what the dogs show now and returns
## EncounterObserve.observe; no stat, no lock, no event), is_observing_allowed(range_cells = -1) ->
## bool (the controller is live and Emma and Cooper are within observe_range of the player),
## get_zone() -> String ("" when unknown), is_busy() -> bool.
##
## Actions (T14, design §6.2). Each runs as a busy beat with the "encounter" lock held (pushed here when
## the beat was started from the Space menu, which pushes none; popped by the session's movement_free).
##   give_room   _give_room(): Emma EXPLAINS first ("emma_cooper.give_room" through EncounterTalk), then
##               _lead_back(staging.step_back_cells): Emma steps straight away from the puppy (the dominant
##               axis from the puppy to her, taken at each step, not the axis stored at staging;
##               control_step), as many steps as the room allows (each cell must be free, so
##               she stops early when it is not), and Cooper goes with her to the same heel position
##               beside her. Emma stays controlled and Cooper held afterwards, so the separation is
##               LASTING: nothing the puppy does undoes it, and only walking toward them again closes it.
##               The stored stage (emma_cell, back_cells) follows her, so _has_room_behind() is about
##               her new cell.
##   ask_owner   _ask_owner(): Emma's line "emma_cooper.ask_owner"; Cooper stands still (held) and his
##               emote is let run out (bounded), so the SETTLED cue "no emote, still" is true.
##   overwhelmed _overwhelmed(): Emma's line "emma_cooper.overwhelmed", the same _lead_back movement
##               (automatic; the session does not count it as giving room), then the puppy shows
##               "uneasy", is held, takes ONE step away from Cooper and is released. The next command is
##               show_menu RECOVERY; its answer (give_room, ask_owner or end) records `recovered` in the
##               session.
##   contact     _contact(): the puppy is held; Cooper steps toward it inside his lead (the cell of his
##               lead nearest to the puppy, routed); then the puppy approaches one step at a time until
##               the dogs are adjacent (Manhattan <= 1), no step is possible or 3 steps were taken;
##               Cooper shows "excited", the puppy its tier-0 emote, Emma says "emma_cooper.contact"
##               and a short bounded pause follows. The dogs touch ONLY here, never by walking or
##               collision. _contact() returns true only when that really happened; then nobody is
##               released here: the `resolve` that follows ends in teardown, which releases held dogs.
##               When it returns false (a step failed after the dry run said possible), _execute drops
##               the queued `resolve`, sends the session {type:"contact_failed"} (it reverts the
##               resolution to GREETING) and carries out its movement_free; the puppy this beat held is
##               released. Nothing is recorded and `completed` is not emitted.
## INTERLEAVING RULE (the lead invariant while Emma moves). Cooper is never farther than
## staging.lead_reach from Emma, at any frame. In _lead_back, BEFORE each Emma step the controller
## computes her new cell; if Cooper would be farther than the lead from it, Cooper steps first (one
## adjacent cell inside the lead of her old cell that ends inside the lead of her new one, preferring a
## cell that is not closer to the puppy than he was when the beat began). Then Emma steps (awaited), then
## Cooper walks (_route_cells over cells inside the lead of her new cell, one _cooper_step each) to his
## heel cell: her new cell plus the offset between them when the beat began, or, when that cell is not
## free or not inside the lead, the nearest free cell inside the lead that is not closer to the puppy than
## before (a wall can leave only a closer one: then the least closer, never farther from Emma than the
## lead). Emma never moves two cells before Cooper catches up. Every Cooper step still goes through
## _cooper_step, which enforces the lead. Emma stops early, without moving, when Cooper cannot keep up.
##
## Staging (T12, design §3 step 3, §4.1, §5.3, §5.4). The command {stage, mode} runs _stage(mode), a
## coroutine; a second stage while one runs is ignored with a warning. It waits (settle_timeout_s)
## for Emma to stand still, then builds the ACTUAL cells {emma, player, puppy, cooper} and the merged
## tuning (the db "staging" section plus the top-level leave_radius), doors = DogController.door_cells
## and avoid = NpcActor.reserved_cells plus (npc-m5, D-193) the cell of every other live NPC actor in the world (not Emma, not Cooper),
## and calls Stage.find. The no-swap guard turns on here and stays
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
## cell straight away from the puppy's CURRENT position (_away_dir) next to Emma's CURRENT cell is free. Reusable helpers:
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
## helper is released (_release_camera, T19); every connection the controller made is
## disconnected; teardown_done(reason) is emitted. Triggers: the caller (completion,
## cancellation); Events.scene_changed while the router is transitioning ("scene_changed");
## Emma's tree_exiting ("scene_changed" while the router is transitioning, "world_freed" when Emma
## or her world is queued for deletion, else "world_detached": a failed swap or a detached world;
## T20 adds the Cooper repair); the controller leaving the tree or being freed
## ("controller_freed"). Cooper or the puppy becoming invalid never crashes it.
##
## Camera (T19, design §5.9). The controller owns one CameraFocus helper (scripts/world/camera_focus.gd),
## added in setup() as a CHILD OF THE CONTROLLER (which sits under the director), so it lives outside
## the world and is freed with the controller. Its router is the controller's router. The zoom is
## ALWAYS 1: this code never passes another zoom and never touches camera.zoom (OQ-D7 stays future).
## _update_camera() runs from _watch_tick at most every CAMERA_CHECK_S (0.25 s), also while the
## controller is busy or the player is locked, and only while the session is OBSERVING, GREETING or
## CONTEXT_DECISION. points = the player, puppy, Emma and Cooper as Node2D targets (tracked live);
## view = the router camera's get_view_size() (view_size_override, when non-zero, wins: a test hook);
## margin = tuning camera.fit_margin_px (32 when the tuning has none). When
## CameraFraming.fits(points, view, 1, margin) is true the camera stays on the player (a focused
## helper is released and focus is never called); when false it calls helper.focus(targets, 1),
## which keeps tracking the four actors every frame, and a later check that fits again releases it.
## In any other state (AVAILABLE, CONVERSATION, SETUP, RESOLUTION, COMPLETE) the controller makes
## no camera call except releasing a focus that is still held (resolution). The camera is never
## left framed after teardown, whatever the reason: _release_camera() (helper.release(), idempotent)
## runs in teardown() and the helper itself also releases on a scene change and when it leaves the
## tree. It adds no shake: the camera is only re-aimed at the bounding center of the actors.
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
const EncounterObserve := preload("res://scripts/encounter/encounter_observe.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const CameraFocus := preload("res://scripts/world/camera_focus.gd")
const CameraFraming := preload("res://scripts/world/camera_framing.gd")

## The input-lock reason (D-018). Exactly what is pushed is popped.
const LOCK_REASON: String = "encounter"
## The backing behind a dog's emote while the encounter runs (see _style_emotes).
const EMOTE_BG: Color = Color(0.06, 0.06, 0.1, 0.88)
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
const GIVE_ROOM_ID: String = "emma_cooper.give_room"
const ASK_OWNER_ID: String = "emma_cooper.ask_owner"
const OVERWHELMED_ID: String = "emma_cooper.overwhelmed"
const CONTACT_ID: String = "emma_cooper.contact"
## Longest wait for an emote to run out, and the pause after the contact line (seconds).
const EMOTE_CLEAR_BUDGET_S: float = 2.5
const CONTACT_PAUSE_S: float = 0.5
const CONTACT_PUPPY_STEPS: int = 3
const WALKED_AWAY_ID: String = "emma_cooper.walked_away"
const CAMERA_CHECK_S: float = 0.25
const CAMERA_MARGIN_FALLBACK_PX: int = 32
const MENU_PHASES: Array[String] = ["OBSERVING", "GREETING", "RECOVERY"]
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
var _temperament: String = ""
var _busy: bool = false  # a scripted beat or a menu runs (T13)
var _talk_holder: Dictionary = {}  # the running encounter talk, whichever (EncounterTalk.abort closes it on teardown)
var _menu_holder: Dictionary = {}  # {"pending": bool}: a checkpoint menu this controller opened is on screen
var _zone: String = ""  # the zone the watcher saw last
var _repeat_left: float = 0.0
var _puppy_move: String = "none"  # the last scripted move of each dog (Q reads them)
var _cooper_move: String = ""
var _cooper_move_state: String = ""  # the session's Cooper state when _cooper_move was made
var _camera_focus: Node = null  # the CameraFocus helper, a child of this controller (T19)
var _camera_timer: float = 0.0  # seconds until the next fit check; 0 = check on the next frame
## TEST SEAM (only tests set it): called once at the start of _contact(), right after the dry run said
## the contact is possible and before any dog moves. A test uses it to make a planned step fail.
var _contact_test_hook: Callable = Callable()

## Test hook: when non-zero, the fit check uses this view size instead of the camera's.
var view_size_override: Vector2 = Vector2.ZERO


func _init() -> void:
	process_priority = NO_SWAP_PRIORITY


func _ready() -> void:
	set_process(_no_swap)  # per-frame work only while the no-swap guard is on


func _process(delta: float) -> void:
	if _torn_down:
		return
	if _no_swap:
		_clear_swap()  # first: before anything else this frame
	_watch_tick(delta)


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
	_temperament = temperament
	_session = session
	_is_setup = true
	_style_emotes(true)
	_emma.set_talk_override(_on_talk)
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)
	if not _emma.tree_exiting.is_connected(_on_emma_exiting):
		_emma.tree_exiting.connect(_on_emma_exiting)
	_connected = true
	_camera_focus = CameraFocus.new()
	_camera_focus.name = "CameraFocus"
	_camera_focus.router = _router  # null = the SceneRouter autoload
	add_child(_camera_focus)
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
	var trail: Array[String] = await EncounterTalk.play(_ui_node(), _talk_db, CONVERSATION_ID, _state, _talk_holder)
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
			_busy = false
			_repeat_left = _timing("react_repeat_s", 1.0)
		elif type == "show_menu":
			var phase: String = str(cmd.get("phase", ""))
			if phase == "NO_STAGE":
				await _show_no_room()
			elif phase in MENU_PHASES:
				await _show_menu(cmd.get("actions", []), phase)
			else:
				push_warning("EncounterController: unknown menu phase '%s'" % phase)
		elif type == "react":
			_do_react(cmd)
		elif type == "zone_changed":
			_zone = str(cmd.get("zone", _zone))
		elif type == "checkpoint":
			await _do_checkpoint(cmd)
		elif type == "give_room":
			await _give_room()
		elif type == "ask_owner":
			await _ask_owner()
		elif type == "overwhelmed":
			await _overwhelmed()
		elif type == "contact":
			var contact_ok: bool = await _contact()
			if _torn_down:
				return
			if not contact_ok:
				# The planned steps failed although the dry run said possible. The session already
				# resolved for a contact, so the queued `resolve` MUST NOT run: revert it instead and
				# carry out what it returns (movement_free). No record, no tag, no stats, no `completed`.
				await _execute(_session.handle({"type": "contact_failed"}))
				return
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
	silence_notice(_emma)  # she has met the player now: the notice bubble must not replay the invitation
	if ok:
		completed.emit(id, outcome, tags)
	# --- end of the block ---
	var history: Variant = cmd.get("history", {})
	var walked_away: bool = history is Dictionary and history.get("walked_away", false) == true
	if ok and not walked_away:  # a player who walked away is too far for a modal line
		await EncounterTalk.play(_ui_node(), _talk_db, CLOSING_PREFIX + outcome, _state, _talk_holder)
		if _torn_down:
			return
	_session.handle({"type": "completed"})
	teardown("completed")


## Turns Emma's proximity notice bubble off (art-pass-1 follow-up). The bubble is her routine's, and
## its text is the encounter's own opening line ("Aww, is that your puppy?..."), so once the encounter
## is completed it must not greet the player with it again. She still notices and turns; only the
## bubble goes. A freed or non-NPC node, or one without the method, is ignored. Static: the director
## uses it for an encounter that was completed in an earlier visit.
static func silence_notice(npc: Variant) -> void:
	# is_instance_valid first: `is` on a freed instance is a script error.
	if is_instance_valid(npc) and npc is Object and (npc as Object).has_method("set_notice_bubble"):
		(npc as Object).call("set_notice_bubble", "")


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
	await EncounterTalk.play(_ui_node(), _talk_db, STAGING_ID, _state, _talk_holder)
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
	for cell: Vector2i in _other_npc_cells(grid):  # npc-m5 (D-193): a bystander NPC's cell is not a stage cell
		if not cell in avoid:
			avoid.append(cell)
	return Stage.find(grid, actors, tuning, DogController.door_cells(_world), avoid)


## The cells of every OTHER live NPC actor of this world (not Emma, not Cooper): valid, in the tree and on `grid`. Stage.find
## otherwise ignores them, so the planned path could run through one (npc-m5, D-193).
func _other_npc_cells(grid: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var actors: Node = _world.get_node_or_null("Actors") if is_instance_valid(_world) else null
	if actors == null:
		return out
	for child: Node in actors.get_children():
		if child == _emma or child == _cooper or not is_instance_valid(child) or not child.is_inside_tree():
			continue
		if not child.has_method("get_npc_id") or not child.has_method("get_mover"):
			continue
		var mover: GridMover = child.call("get_mover") as GridMover
		if mover != null and mover.get_grid() == grid and not mover.cell in out:
			out.append(mover.cell)
	return out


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
## step to (excluding `from`). `allow` (optional, cell -> bool) must hold for every cell of the route.
## [] when there is none, or it is longer than `max_len`, or from == to.
func _route_cells(from: Vector2i, to: Vector2i, max_len: int, mover_actor: Object,
		allow: Callable = Callable()) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	var grid: WorldGrid = _emma.get_mover().get_grid() if is_instance_valid(_emma) else null
	if grid == null or from == to or grid.is_blocked(to, mover_actor):
		return none
	var filtered: bool = allow.is_valid()
	if filtered and not allow.call(to):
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
			if parent.has(next) or grid.is_blocked(next, mover_actor) \
					or (filtered and not allow.call(next)):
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
	var trail: Array[String] = await EncounterTalk.play(_ui_node(), _talk_db, NO_ROOM_ID, _state, _talk_holder)
	if _torn_down:
		return
	var id: String = trail[trail.size() - 1] if not trail.is_empty() else ""
	if not id in NO_ROOM_ACTIONS:
		teardown("cancelled")  # interrupted: nothing is recorded
		return
	await _execute(_session.handle({"type": "action", "id": id, "has_room_behind": false}))


## True when the cell straight away from the puppy's CURRENT position (see _away_dir) next to Emma's
## CURRENT cell is free (not solid, not occupied). False without a stage.
func _has_room_behind() -> bool:
	if _stage_result.is_empty() or not is_instance_valid(_emma):
		return false
	var grid: WorldGrid = _emma.get_mover().get_grid()
	var dir: Vector2i = _away_dir()
	if grid == null or dir == Vector2i.ZERO:
		return false
	return not grid.is_blocked(_emma.get_mover().cell + dir)


## The unit direction straight away from the puppy, from where they stand NOW: the dominant axis of
## (Emma's cell minus the puppy's cell), horizontal on a tie. ZERO when the actors are gone or share a cell.
func _away_dir() -> Vector2i:
	if not is_instance_valid(_emma) or not is_instance_valid(_puppy):
		return Vector2i.ZERO
	var diff: Vector2i = _emma.get_mover().cell - _puppy.get_mover().cell
	if diff == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(diff.x) >= absi(diff.y):
		return Vector2i(signi(diff.x), 0)
	return Vector2i(0, signi(diff.y))


# --- Observing and greeting (T13) --------------------------------------------------------------

## True while a scripted beat or a menu runs (the watcher is off then).
func is_busy() -> bool:
	return _busy


## The zone of the CURRENT puppy to Cooper distance ("observation", "approach", "close"), "" when it
## cannot be told (not set up, torn down, an actor gone, no zones tuning).
func get_zone() -> String:
	if not _is_setup or _torn_down or not is_instance_valid(_puppy) or not is_instance_valid(_cooper) \
			or not _db.has_tuning("zones"):
		return ""
	var distance: int = WorldGrid.manhattan(_puppy.get_mover().cell, _cooper.get_mover().cell)
	return EncounterRules.zone_of(distance, _db.get_tuning("zones"))


## Space: opens the actions menu in OBSERVING or GREETING when the controller is not busy. The menu
## runs in the background (the UI is answered by the player); true when it opened.
func request_menu() -> bool:
	if not _in_play():
		return false
	var state: int = _session.get_state()
	if state != EncounterSession.OBSERVING and state != EncounterSession.GREETING:
		return false
	var commands: Array[Dictionary] = _session.handle({"type": "menu_requested",
			"has_room_behind": _has_room_behind()})
	if commands.is_empty():
		return false
	_run_commands(commands)
	return true


## Q: the observation lines for what the dogs show now. Sends {observed} first (it only has an effect
## before the decision), changes no stat, takes no lock, emits nothing.
func observe_lines() -> Array[String]:
	var none: Array[String] = []
	if not _is_setup or _torn_down or _db == null or not is_instance_valid(_puppy) \
			or not is_instance_valid(_cooper):
		return none
	_session.handle({"type": "observed"})
	var tier: int = _session.get_tier()
	if tier < 0:  # not read yet: what the stats would give, for display only
		tier = clampi(EncounterRules.tier_of(_puppy_stats(), _db.get_tuning("tiers")), 0, 2)
	var cooper_state: String = _session.get_cooper_state()
	var view: Dictionary = {
		"zone": get_zone(),
		"puppy": {"tier": tier, "emote": _puppy.get_emote_text(), "move": _puppy_move},
		"cooper": {"state": cooper_state, "emote": _cooper.get_emote_text(),
				"move": _cooper_move_now(cooper_state)},
	}
	return EncounterObserve.observe(_db, view)


## True while the encounter is live (not torn down, not resolved) and Emma and Cooper are both within
## `range_cells` (default: the data's observe_range) Manhattan cells of the player.
func is_observing_allowed(range_cells: int = -1) -> bool:
	if not _is_setup or _torn_down or _session == null or _session.get_state() >= EncounterSession.RESOLUTION:
		return false
	var player: GridMover = _player_mover()
	if player == null or not is_instance_valid(_emma) or not is_instance_valid(_cooper):
		return false
	var limit: int = range_cells
	if limit < 0:
		limit = int(_db.get_tuning("observe_range")) if _db.has_tuning("observe_range") else 8
	return WorldGrid.manhattan(player.cell, _emma.get_mover().cell) <= limit \
			and WorldGrid.manhattan(player.cell, _cooper.get_mover().cell) <= limit


## The controller is set up, live, not staging and not busy, with its actors valid.
func _in_play() -> bool:
	return _is_setup and not _torn_down and not _staging and not _busy and _session != null \
			and is_instance_valid(_emma) and is_instance_valid(_cooper) and is_instance_valid(_puppy)


## Runs `commands` as one busy block (a coroutine, usually started without await).
func _run_commands(commands: Array[Dictionary]) -> void:
	_busy = true
	await _execute(commands)
	if not _torn_down:
		_busy = false


## One frame of the watcher (see the header).
func _watch_tick(delta: float) -> void:
	_camera_tick(delta)
	if not _in_play():
		return
	var state: int = _session.get_state()
	if state == EncounterSession.OBSERVING or state == EncounterSession.GREETING \
			or state == EncounterSession.CONTEXT_DECISION:
		if _player_left():
			_walk_away()
			return
	if state != EncounterSession.OBSERVING and state != EncounterSession.GREETING:
		return
	var zone: String = get_zone()
	if zone.is_empty():
		return
	_zone = zone
	_repeat_tick(delta)
	var commands: Array[Dictionary] = _session.handle({"type": "zone", "zone": zone,
			"stats": _puppy_stats(), "has_room_behind": _has_room_behind()})
	if not commands.is_empty():
		_run_commands(commands)


## The camera check, throttled to CAMERA_CHECK_S and off once the controller is torn down.
func _camera_tick(delta: float) -> void:
	if not _is_setup or _torn_down or _session == null:
		return
	_camera_timer -= delta
	if _camera_timer > 0.0:
		return
	_camera_timer = CAMERA_CHECK_S
	_update_camera()


## Frames the four actors at zoom 1 only when they don't fit the view (see "Camera" in the header).
func _update_camera() -> void:
	if _camera_focus == null or not is_instance_valid(_camera_focus):
		return
	var state: int = _session.get_state() if _session != null else EncounterSession.AVAILABLE
	if state != EncounterSession.OBSERVING and state != EncounterSession.GREETING \
			and state != EncounterSession.CONTEXT_DECISION:
		_release_camera()  # a no-op unless a focus is held (resolution)
		return
	var targets: Array = []
	for actor: Variant in [_player, _puppy, _emma, _cooper]:
		if is_instance_valid(actor) and actor is Node2D:
			targets.append(actor)
	if targets.size() < 4:
		return
	var view: Vector2 = _camera_view_size()
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var points: Array[Vector2] = []
	for node: Variant in targets:
		points.append((node as Node2D).global_position)
	if CameraFraming.fits(points, view, 1, _camera_margin()):
		_release_camera()  # they fit: the camera stays on the player
	else:
		_camera_focus.focus(targets, 1)  # zoom is always 1


## The view size the fit check uses: the override, else the router camera's. ZERO when no world.
func _camera_view_size() -> Vector2:
	if view_size_override != Vector2.ZERO:
		return view_size_override
	var router: Node = _router if _router != null and is_instance_valid(_router) else SceneRouter
	if router.call("get_world") == null:
		return Vector2.ZERO
	var camera: Object = router.call("get_camera")
	return camera.call("get_view_size") if camera != null else Vector2.ZERO


func _camera_margin() -> int:
	if _db != null and _db.has_tuning("camera"):
		return int(_db.get_tuning("camera").get("fit_margin_px", CAMERA_MARGIN_FALLBACK_PX))
	return CAMERA_MARGIN_FALLBACK_PX


## The puppy's five stats from its PuppyState (the injected state's puppy).
func _puppy_stats() -> Dictionary:
	var stats: Dictionary = {}
	var puppy: Variant = _state.get("puppy") if _state != null else null
	if puppy != null:
		for stat: String in PuppyState.STATS:
			stats[stat] = puppy.get_stat(stat)
	return stats


## Re-issues the cues of the states that last (see the header).
func _repeat_tick(delta: float) -> void:
	_repeat_left -= delta
	if _repeat_left > 0.0:
		return
	_repeat_left = _timing("react_repeat_s", 1.0)
	var tier: int = _session.get_tier()
	if tier >= 0 and _zone != EncounterRules.ZONE_OBSERVATION:
		_cue_puppy(str(EncounterRules.puppy_reaction(tier, _temperament, _db.get_puppy_tiers()).get("emote", "")))
	var cooper_state: String = _session.get_cooper_state()
	if cooper_state == EncounterRules.COOPER_EXCITED or cooper_state == EncounterRules.COOPER_PULLING:
		_cue_cooper(cooper_state)


func _cue_puppy(kind: String) -> void:
	if not kind.is_empty() and is_instance_valid(_puppy):
		_puppy.react(kind)


## Cooper's emote for `state` (the data's cooper_states table).
func _cue_cooper(state: String) -> void:
	var table: Dictionary = _db.get_cooper_states()
	var entry: Variant = table.get(state)
	var kind: String = str(entry.get("emote", "")) if entry is Dictionary else ""
	if not kind.is_empty() and is_instance_valid(_cooper):
		_cooper.react(kind)


## What Cooper's last scripted move was, as the cue table names it: that move while the session's
## Cooper state is still the one it was made in; else "still" when he is not mid-step (held, or idle
## and following Emma before the talk); "none" only while a step is under way.
func _cooper_move_now(cooper_state: String) -> String:
	if not _cooper_move.is_empty() and _cooper_move_state == cooper_state:
		return _cooper_move
	if is_instance_valid(_cooper) and not _cooper.get_mover().is_moving():
		return "still"
	return "none"


## The session's react command (OBSERVING, no pause): the two emotes, nothing else.
func _do_react(cmd: Dictionary) -> void:
	var reaction: Variant = cmd.get("reaction", {})
	_cue_puppy(str(reaction.get("emote", "")) if reaction is Dictionary else "")
	_cue_cooper(str(cmd.get("cooper_state", "")))
	_repeat_left = _timing("react_repeat_s", 1.0)


## The session's checkpoint command (see the header): the puppy's beat, Cooper's beat, the menu.
func _do_checkpoint(cmd: Dictionary) -> void:
	_busy = true
	_push_lock()
	var reaction: Variant = cmd.get("reaction", {})
	var react: Dictionary = reaction if reaction is Dictionary else {}
	_puppy_move = "none"
	_cue_puppy(str(react.get("emote", "")))
	if str(react.get("move", "none")) == "retreat":
		await _puppy_back_up()
		if _torn_down:
			return
	var cooper_state: String = str(cmd.get("cooper_state", ""))
	if cooper_state == EncounterRules.COOPER_EXCITED or cooper_state == EncounterRules.COOPER_PULLING:
		_cue_cooper(cooper_state)
		await _cooper_surge(str(cmd.get("zone", "")))
		if _torn_down:
			return
	_repeat_left = _timing("react_repeat_s", 1.0)
	await _show_menu(cmd.get("actions", []))


## Tier 2: the puppy is held and takes ONE step away from Cooper, then it is released.
func _puppy_back_up() -> void:
	if not is_instance_valid(_puppy) or not is_instance_valid(_cooper):
		return
	var mover: GridMover = _puppy.get_mover()
	await _wait_still(mover)
	if _torn_down or not is_instance_valid(_puppy):
		return
	var was_held: bool = _puppy.is_held()
	_puppy.hold()
	_after_rebind()
	if _puppy.retreat(_cooper.get_mover().cell):
		_puppy_move = "retreat"
		await _wait_step(mover, 3.0 * mover.step_time + 0.5)
	if _torn_down or not is_instance_valid(_puppy):
		return
	if not was_held:
		_puppy.release()
		_after_rebind()


## Cooper's surge: up to timings.cooper_surge_steps steps along _surge_route, each awaited.
func _cooper_surge(zone: String) -> void:
	var steps: int = int(_timing("cooper_surge_steps", 2.0))
	if steps <= 0 or not is_instance_valid(_cooper) or not is_instance_valid(_emma) \
			or not is_instance_valid(_puppy) or not _cooper.is_held():
		return
	var mover: GridMover = _cooper.get_mover()
	for next: Vector2i in _surge_route(zone, steps):
		if _torn_down or not _cooper_step(next, "approach"):
			return
		if not await _wait_step(mover, 3.0 * mover.step_time + 0.5):
			return


## The route (cells to step to, from Cooper's cell) to the cell INSIDE his lead that is nearest to the
## puppy, in at most `max_steps` steps and over free cells that are all inside the lead (`floor_distance`
## >= 0 replaces the zone's floor: the contact beat passes 1). The target
## and every cell on the way stay at least as far from the puppy as the zone allows (approach_min
## from an approach checkpoint, close_max otherwise, never more than the distance now), so a surge
## never walks him into the close zone or into contact. [] when no cell is closer than he stands.
func _surge_route(zone: String, max_steps: int, floor_distance: int = -1) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var lead: int = _lead_reach()
	var emma_cell: Vector2i = _emma.get_mover().cell
	var from: Vector2i = _cooper.get_mover().cell
	var puppy_cell: Vector2i = _puppy.get_mover().cell
	var now: int = WorldGrid.manhattan(from, puppy_cell)
	var zones: Dictionary = _db.get_tuning("zones")
	var floor_d: int = mini(now, int(zones["approach_min"]) if zone == EncounterRules.ZONE_APPROACH
			else int(zones["close_max"]))
	if floor_distance >= 0:
		floor_d = mini(now, floor_distance)  # contact: the closest cell the lead allows
	var allow: Callable = func(cell: Vector2i) -> bool:
		return cell != emma_cell and WorldGrid.manhattan(cell, emma_cell) <= lead \
				and WorldGrid.manhattan(cell, puppy_cell) >= floor_d
	var best_d: int = now
	for dy: int in range(-lead, lead + 1):
		for dx: int in range(-lead, lead + 1):
			if absi(dx) + absi(dy) > lead:
				continue
			var cell: Vector2i = emma_cell + Vector2i(dx, dy)
			var d: int = WorldGrid.manhattan(cell, puppy_cell)
			if cell == from or d >= now or d > best_d:
				continue
			var route: Array[Vector2i] = _route_cells(from, cell, max_steps, _cooper, allow)
			if route.is_empty() or (d == best_d and not best.is_empty() and route.size() >= best.size()):
				continue
			best = route
			best_d = d
	return best


## Emma's lead: how far (Manhattan) Cooper may be from her cell.
func _lead_reach() -> int:
	var staging: Variant = _db.get_tuning("staging") if _db.has_tuning("staging") else {}
	return int(staging.get("lead_reach", 2)) if staging is Dictionary else 2


## THE ONE PLACE Cooper moves in the encounter after staging (T13, T14): one adjacent cell by one
## approach(next) call. Refused (false, nothing happens) when `next` is farther than the lead from
## Emma's current cell, is not one adjacent cell, or Cooper is not held. `kind` is the move the Q
## cue table names for it ("approach" or "retreat").
func _cooper_step(next: Vector2i, kind: String) -> bool:
	if _torn_down or not is_instance_valid(_cooper) or not is_instance_valid(_emma) or not _cooper.is_held():
		return false
	if WorldGrid.manhattan(next, _cooper.get_mover().cell) != 1:
		return false
	if WorldGrid.manhattan(next, _emma.get_mover().cell) > _lead_reach():
		return false  # the lead is a hard invariant
	if not _cooper.approach(next):
		return false
	_cooper_move = kind
	_cooper_move_state = _session.get_cooper_state()
	return true


# --- Actions (T14) -----------------------------------------------------------------------------

## A whole-number staging value (tuning.json "staging").
func _staging_int(key: String, fallback: int) -> int:
	var staging: Variant = _db.get_tuning("staging") if _db.has_tuning("staging") else {}
	return int(staging.get(key, fallback)) if staging is Dictionary else fallback


## Starts an action beat: busy, and the "encounter" lock held (a no-op when it already is, which is the
## case at a checkpoint; the Space menu holds none).
func _begin_beat() -> void:
	_busy = true
	_push_lock()


## Give them more room (see the header): Emma explains, then leads Cooper back.
func _give_room() -> void:
	_begin_beat()
	await EncounterTalk.play(_ui_node(), _talk_db, GIVE_ROOM_ID, _state, _talk_holder)
	if _torn_down:
		return
	await _lead_back(_staging_int("step_back_cells", 2))
	if _torn_down:
		return
	_repeat_left = _timing("react_repeat_s", 1.0)


## Ask Emma to hold Cooper (see the header): her line, Cooper stands still with no emote.
func _ask_owner() -> void:
	_begin_beat()
	await EncounterTalk.play(_ui_node(), _talk_db, ASK_OWNER_ID, _state, _talk_holder)
	if _torn_down:
		return
	await _wait_emote_clear(_cooper, EMOTE_CLEAR_BUDGET_S)
	if _torn_down:
		return
	_cooper_move = ""
	_repeat_left = _timing("react_repeat_s", 1.0)


## The pressure limit was reached (see the header): Emma steps in, leads Cooper back, the puppy backs up.
func _overwhelmed() -> void:
	_begin_beat()
	await EncounterTalk.play(_ui_node(), _talk_db, OVERWHELMED_ID, _state, _talk_holder)
	if _torn_down:
		return
	await _lead_back(_staging_int("step_back_cells", 2))
	if _torn_down or not is_instance_valid(_puppy):
		return
	_cue_puppy("uneasy")
	await _puppy_back_up()  # held, ONE step away from Cooper, released
	if _torn_down or not is_instance_valid(_puppy):
		return
	_cue_puppy("uneasy")  # still showing "..." when the recovery menu opens
	_repeat_left = _timing("react_repeat_s", 1.0)


## The brief scripted greeting (see the header). The only place the dogs are brought together.
## Returns true only when the dogs ended adjacent (Manhattan <= 1) and the contact line was played;
## false when a step failed, the dogs ended apart, or the encounter was torn down. On a false return
## the contact did not happen: _execute asks the session to revert it ("contact_failed") instead of
## recording anything. A puppy this beat held (it was free before) is released again on failure.
func _contact() -> bool:
	_begin_beat()
	if not is_instance_valid(_puppy) or not is_instance_valid(_cooper) or not is_instance_valid(_emma):
		return false
	# TEST SEAM: called once, right after the dry run said possible and before any movement.
	if _contact_test_hook.is_valid():
		_contact_test_hook.call()
	var puppy_mover: GridMover = _puppy.get_mover()
	var cooper_mover: GridMover = _cooper.get_mover()
	await _wait_still(puppy_mover)
	if _torn_down:
		return false
	var puppy_was_held: bool = _puppy.is_held()
	_puppy.hold()
	_after_rebind()
	if _cooper.is_held():
		var steps: int = int(_timing("cooper_start_steps", 4.0))
		for next: Vector2i in _surge_route(EncounterRules.ZONE_CLOSE, steps, 1):
			if _torn_down or not _cooper_step(next, "approach"):
				break
			if not await _wait_step(cooper_mover, 3.0 * cooper_mover.step_time + 0.5):
				break
	if _torn_down or not is_instance_valid(_puppy) or not is_instance_valid(_cooper):
		return false
	var route: Array[Vector2i] = _puppy_contact_route(CONTACT_PUPPY_STEPS)
	for i: int in CONTACT_PUPPY_STEPS:
		if WorldGrid.manhattan(puppy_mover.cell, cooper_mover.cell) <= 1:
			break
		# The planned route when there is one (a wall can stand between the dogs), else straight at him.
		var target: Vector2i = route[i] if i < route.size() else cooper_mover.cell
		if not _puppy.approach(target):
			break
		if not await _wait_step(puppy_mover, 3.0 * puppy_mover.step_time + 0.5):
			break
		if _torn_down or not is_instance_valid(_puppy) or not is_instance_valid(_cooper):
			return false
	if WorldGrid.manhattan(puppy_mover.cell, cooper_mover.cell) > 1:
		# A planned step failed at execution time (the dry run said possible). Never play the contact
		# line unless the dogs really stand next to each other.
		push_warning("EncounterController: contact beat ended with the dogs apart; no contact line")
		if not puppy_was_held:
			_puppy.release()
			_after_rebind()
		return false
	_cooper.react("excited")
	var tier0: Dictionary = EncounterRules.puppy_reaction(0, _temperament, _db.get_puppy_tiers())
	_cue_puppy(str(tier0.get("emote", "")))
	_cooper_move = ""
	_puppy_move = "none"
	await EncounterTalk.play(_ui_node(), _talk_db, CONTACT_ID, _state, _talk_holder)
	if _torn_down:
		return false
	await _sleep(CONTACT_PAUSE_S)
	return not _torn_down


## DRY RUN of _contact()'s planning (no movement, no side effect): true when Cooper can route to a cell
## inside his lead (the same _surge_route the beat walks) and the puppy then has a walk of at most
## CONTACT_PUPPY_STEPS steps to a free cell next to his final cell (or already stands next to it).
## Sent to the session in the action event as `contact_possible`. Conservative: Cooper's start cell is
## treated as still occupied after he moved.
func _contact_possible() -> bool:
	if _torn_down or not is_instance_valid(_puppy) or not is_instance_valid(_cooper) \
			or not is_instance_valid(_emma):
		return false
	var cooper_cell: Vector2i = _cooper.get_mover().cell
	var puppy_cell: Vector2i = _puppy.get_mover().cell
	var final_cell: Vector2i = cooper_cell
	if _cooper.is_held():
		var route: Array[Vector2i] = _surge_route(EncounterRules.ZONE_CLOSE,
				int(_timing("cooper_start_steps", 4.0)), 1)
		if not route.is_empty():
			final_cell = route[route.size() - 1]
	if WorldGrid.manhattan(puppy_cell, final_cell) <= 1:
		return true
	var keep_off: Callable = func(cell: Vector2i) -> bool: return cell != final_cell
	for next: Vector2i in WorldGrid.neighbors4(final_cell):
		if not _route_cells(puppy_cell, next, CONTACT_PUPPY_STEPS, _puppy, keep_off).is_empty():
			return true
	return false


## The shortest walk (at most `max_steps` cells) for the held puppy to a free cell next to Cooper
## (Manhattan 1), as the cells to step to. [] when it already stands there or there is none.
func _puppy_contact_route(max_steps: int) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var from: Vector2i = _puppy.get_mover().cell
	var target: Vector2i = _cooper.get_mover().cell
	for next: Vector2i in WorldGrid.neighbors4(target):
		var route: Array[Vector2i] = _route_cells(from, next, max_steps, _puppy)
		if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
			best = route
	return best


## Lets `dog`'s emote run out, for at most `budget_s` seconds. A dog that does not tick itself is ticked here.
func _wait_emote_clear(dog: DogController, budget_s: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var last: int = Time.get_ticks_msec()
	while tree != null and not _torn_down and is_instance_valid(dog) and not dog.get_emote_text().is_empty() \
			and Time.get_ticks_msec() < deadline:
		await tree.process_frame
		var now: int = Time.get_ticks_msec()
		if is_instance_valid(dog) and not dog.auto_tick:
			dog.tick(float(now - last) / 1000.0)
		last = now


## Emma leads Cooper back: up to `max_steps` steps straight away from the puppy, interleaved with Cooper's
## steps so he is never farther than the lead (see the header, INTERLEAVING RULE). Returns how many cells
## Emma moved. Stops early when the cell behind her is not free or a step cannot be done.
func _lead_back(max_steps: int) -> int:
	if _stage_result.is_empty() or not is_instance_valid(_emma) or not is_instance_valid(_cooper) \
			or not is_instance_valid(_puppy) or not _cooper.is_held() or not _emma.is_controlled():
		return 0
	var emma_mover: GridMover = _emma.get_mover()
	var cooper_mover: GridMover = _cooper.get_mover()
	await _wait_still(emma_mover)
	await _wait_still(cooper_mover)
	if _torn_down:
		return 0
	var offset: Vector2i = cooper_mover.cell - emma_mover.cell  # the heel offset of this beat
	var ref_d: int = WorldGrid.manhattan(cooper_mover.cell, _puppy.get_mover().cell)
	var lead: int = _lead_reach()
	var moved: int = 0
	for i: int in max_steps:
		# The direction is taken at the moment of each step: straight away from where the puppy is NOW
		# (the player may have walked around since the staging).
		var dir: Vector2i = _away_dir()
		if _torn_down or dir == Vector2i.ZERO or not _has_room_behind():
			break
		_stage_result["axis"] = dir  # the stored stage follows the direction she goes
		var from_emma: Vector2i = emma_mover.cell
		var to_emma: Vector2i = from_emma + dir
		var guard: int = 0
		while WorldGrid.manhattan(cooper_mover.cell, to_emma) > lead and guard < 3:
			guard += 1
			if not await _cooper_pre_step(from_emma, to_emma, offset, ref_d):
				break
		if _torn_down or WorldGrid.manhattan(cooper_mover.cell, to_emma) > lead:
			break  # he could not keep up: Emma does not go
		if not _emma.control_step(dir):
			break
		if not await _wait_step(emma_mover, 3.0 * emma_mover.step_time + 0.5):
			break
		moved += 1
		_refresh_stage()
		await _cooper_to_heel(offset, ref_d)
	_cooper_move = ""  # he stands still and held now: the Q cue reads "still"
	return moved


## One Cooper step BEFORE Emma's step to `to_emma`: an adjacent free cell inside the lead of her old cell
## (the step must be legal) that ends inside the lead of her new cell, preferring one not closer to the
## puppy than `ref_d`, then the nearest to her new cell, to his heel cell, and the farthest from the
## puppy. True when he stepped and the step finished.
func _cooper_pre_step(from_emma: Vector2i, to_emma: Vector2i, offset: Vector2i, ref_d: int) -> bool:
	var grid: WorldGrid = _emma.get_mover().get_grid()
	var cooper_mover: GridMover = _cooper.get_mover()
	var puppy_cell: Vector2i = _puppy.get_mover().cell
	var lead: int = _lead_reach()
	var best: Vector2i = Vector2i.ZERO
	var best_key: Array[int] = []
	for dir: Vector2i in WorldGrid.DIRECTIONS_4:
		var cell: Vector2i = cooper_mover.cell + dir
		if grid == null or grid.is_blocked(cell, _cooper) or cell == to_emma or cell == from_emma \
				or WorldGrid.manhattan(cell, from_emma) > lead:
			continue
		var d_new: int = WorldGrid.manhattan(cell, to_emma)
		var d_puppy: int = WorldGrid.manhattan(cell, puppy_cell)
		# What he needs first: end inside the lead of her new cell. Then not closer to the puppy than
		# before (a wall may leave no other way), then the nearest to her new cell and to his heel.
		var key: Array[int] = [1 if d_new > lead else 0, maxi(0, ref_d - d_puppy), d_new,
				WorldGrid.manhattan(cell, to_emma + offset), -d_puppy]
		if best_key.is_empty() or key < best_key:
			best = cell
			best_key = key
	if best_key.is_empty() or not _cooper_step(best, "retreat"):
		return false
	return await _wait_step(cooper_mover, 3.0 * cooper_mover.step_time + 0.5)


## After Emma stepped: Cooper walks to his heel cell (see _heel_goal), one awaited _cooper_step at a time.
func _cooper_to_heel(offset: Vector2i, ref_d: int) -> void:
	var cooper_mover: GridMover = _cooper.get_mover()
	var emma_cell: Vector2i = _emma.get_mover().cell
	var lead: int = _lead_reach()
	var goal: Vector2i = _heel_goal(emma_cell, offset, ref_d)
	var allow: Callable = func(cell: Vector2i) -> bool:
		return cell != emma_cell and WorldGrid.manhattan(cell, emma_cell) <= lead
	for next: Vector2i in _route_cells(cooper_mover.cell, goal, 2 * lead + 2, _cooper, allow):
		if _torn_down or not _cooper_step(next, "retreat"):
			return
		if not await _wait_step(cooper_mover, 3.0 * cooper_mover.step_time + 0.5):
			return


## Cooper's heel cell for Emma standing on `emma_cell`: the free cell inside the lead that is not closer to
## the puppy than `ref_d` and nearest to emma_cell + offset (ties: farther from the puppy); when a wall
## leaves none that is not closer, the least closer one; else where he stands.
func _heel_goal(emma_cell: Vector2i, offset: Vector2i, ref_d: int) -> Vector2i:
	var grid: WorldGrid = _emma.get_mover().get_grid()
	var cooper_cell: Vector2i = _cooper.get_mover().cell
	var puppy_cell: Vector2i = _puppy.get_mover().cell
	var lead: int = _lead_reach()
	var ideal: Vector2i = emma_cell + offset
	var best: Vector2i = cooper_cell
	var best_key: Array[int] = []
	for dy: int in range(-lead, lead + 1):
		for dx: int in range(-lead, lead + 1):
			var cell: Vector2i = emma_cell + Vector2i(dx, dy)
			if absi(dx) + absi(dy) > lead or cell == emma_cell or grid == null \
					or grid.is_blocked(cell, _cooper):
				continue
			var d_puppy: int = WorldGrid.manhattan(cell, puppy_cell)
			var key: Array[int] = [maxi(0, ref_d - d_puppy), WorldGrid.manhattan(cell, ideal), -d_puppy]
			if best_key.is_empty() or key < best_key:
				best = cell
				best_key = key
	return best


## Emma moved: the stored stage follows her (emma_cell and the free cells straight behind her).
func _refresh_stage() -> void:
	if _stage_result.is_empty() or not is_instance_valid(_emma):
		return
	var grid: WorldGrid = _emma.get_mover().get_grid()
	var axis: Vector2i = _stage_result["axis"]
	var cell: Vector2i = _emma.get_mover().cell
	var behind: Array[Vector2i] = []
	var at: Vector2i = cell + axis
	while grid != null and axis != Vector2i.ZERO and behind.size() < _staging_int("back_room", 2) \
			and not grid.is_blocked(at):
		behind.append(at)
		at += axis
	_stage_result["emma_cell"] = cell
	_stage_result["back_cells"] = behind


## Lists the actions (ids of the db's menus) on the UI facade, maps the pick back to an id and
## answers the session with it. A pick of nothing (the ui is gone) cancels the encounter.
func _show_menu(actions: Array, phase: String = "") -> void:
	var ids: Array[String] = []
	var labels: PackedStringArray = PackedStringArray()
	var menus: Dictionary = _db.get_menus()
	for action: Variant in actions:
		var id: String = str(action)
		if phase == "RECOVERY" and id == "give_room" and not _has_room_behind():
			continue  # the overwhelm movement may have used up Emma's room
		var entry: Variant = menus.get(id)
		ids.append(id)
		labels.append(str(entry.get("label", id)) if entry is Dictionary else id)
	var ui: UIScript = _ui_node() as UIScript
	if ids.is_empty() or ui == null:
		teardown("cancelled")
		return
	_menu_holder["pending"] = true
	var index: int = await ui.choose(labels, false)
	_menu_holder["pending"] = false
	if _torn_down:
		return
	if index < 0 or index >= ids.size():
		teardown("cancelled")
		return
	await _execute(_session.handle({"type": "action", "id": ids[index],
			"has_room_behind": _has_room_behind(), "contact_possible": _contact_possible()}))


## True when the player is farther than leave_radius from Emma.
func _player_left() -> bool:
	var player: GridMover = _player_mover()
	if player == null or not _db.has_tuning("leave_radius"):
		return false
	return WorldGrid.manhattan(player.cell, _emma.get_mover().cell) > int(_db.get_tuning("leave_radius"))


## The player walked away: Emma says goodbye in a bubble and the encounter resolves (walked_away).
func _walk_away() -> void:
	_busy = true
	var commands: Array[Dictionary] = _session.handle({"type": "walked_away"})
	if commands.is_empty():
		_busy = false
		return
	var text: String = _talk_line(WALKED_AWAY_ID)
	if not text.is_empty() and is_instance_valid(_emma):
		_ui_node().call("bubble", _emma, text)
	await _execute(commands)
	if not _torn_down:
		_busy = false


## The first panel of a dialogue's first node, tokens filled in ("" when there is none).
func _talk_line(dialogue_id: String) -> String:
	var runner: DialogueRunner = DialogueRunner.new(_talk_db, _state)
	if not runner.start(dialogue_id):
		return ""
	var lines: PackedStringArray = runner.current().get("text", PackedStringArray())
	return lines[0] if not lines.is_empty() else ""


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
	# An opening conversation still on screen ends with the encounter (F8, a freed director): its
	# coroutine returns here, so Emma's Interactable is free again and no menu or lock is left behind.
	EncounterTalk.abort(_talk_holder)
	EncounterTalk.abort_menu(_ui_node(), _menu_holder)  # a checkpoint menu on screen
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
	_style_emotes(false)
	_release_camera()
	_disconnect_all()
	teardown_done.emit(reason)


## A dark backing behind the dogs' emotes while the encounter runs. The emote is a bare white glyph
## (scenes/actors/dog/dog.tscn, the puppy lane's), so a `!` over the cream fence row or a `?` over a light
## cell could not be read in owner playtest 1. Set on both dogs at setup, removed at teardown; nothing in
## the dog scene or script changes. Safe for a freed dog.
func _style_emotes(on: bool) -> void:
	for dog: Variant in [_cooper, _puppy]:
		if not is_instance_valid(dog):
			continue
		var label: Label = (dog as Node).get_node_or_null("Emote") as Label
		if label == null:
			continue
		if on:
			var box: StyleBoxFlat = StyleBoxFlat.new()
			box.bg_color = EMOTE_BG
			box.set_corner_radius_all(3)
			label.add_theme_stylebox_override("normal", box)
		else:
			label.remove_theme_stylebox_override("normal")


## Hands the camera back to the player (the helper's release, idempotent and safe when freed).
func _release_camera() -> void:
	if _camera_focus != null and is_instance_valid(_camera_focus):
		_camera_focus.release()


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
