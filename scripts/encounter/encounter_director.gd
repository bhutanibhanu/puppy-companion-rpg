## The Emma and Cooper encounter director (encounter-emma-cooper T17; design §3, §5.1, §5.8, §7).
## A Node that Main installs as a child named `EncounterDirector` (T18). It owns the encounter for
## the current world and the two keys the lane owns, Q (`observe`) and Space (`actions`). Not an
## autoload (D-004). Reference it as
## `const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")` (D-017).
##
## Injection (all optional, set before the first scene swap):
##   router        the SceneRouter whose swaps it follows (null = the `SceneRouter` autoload).
##   ui            the UI facade for the controller's dialogue and the Q toast (null = `UI`).
##   db            an EncounterDB (null = EncounterDB.load_default(), loaded lazily by get_db()).
##   talk_db       a DialogueDB for the encounter lines (null = the controller loads the default).
##   npc_director  anything with get_npc(id) (null = the parent's get_npc_director(), when it has one).
##   puppy         the puppy DogController (null = the parent's get_puppy(), when it has one).
##   state         a game_state.gd instance for the completed check and the controller (null =
##                 the `GameState` autoload). Input locks are always read from the autoload.
##
## Signal encounter_completed(encounter_id, outcome, tags) forwards the controller's `completed`
## signal, exactly once per completion, from inside the controller's own synchronous completion
## block (the record, the tags flag and the stat deltas are already applied when it fires).
##
## Scene changes: _enter_tree connects Events.scene_changed, _exit_tree disconnects it and tears the
## controller down with reason "controller_freed". _on_scene_changed(scene_id) acts only while its
## router is transitioning (another router's swap, or the autoload's while a test router is injected,
## is ignored; see NpcDirector). It frees any old controller (it tore itself down on the swap), and
## for the neighborhood (NPC_SCENE, the scene of Emma's npc record) calls build_for_current_world().
##
## build_for_current_world() -> bool: true when a live controller exists afterwards. world = the
## router's world, Emma = npc_director.get_npc(db.get_npc_id()). Already completed
## (state.is_encounter_completed) builds NOTHING: no controller, no override, no Cooper. Emma
## missing retries ONCE on the next process frame (the world must still be the same and the director
## still in the tree), so the install order of the NpcDirector does not matter; the call itself
## returns false then. Otherwise it spawns Cooper (TempCooper, one per world; a null result is an
## error and builds nothing), creates an EncounterController as a child of THIS director (never under
## the world), calls setup, forwards its `completed` and watches its `teardown_done`. A live
## controller makes a second call a no-op (true).
## Cancellation: a controller that tears down with reason "cancelled" while the encounter is not
## completed is replaced by a new one on the next frame (Emma and the world still valid), so the
## conversation can be started again. Every other reason (completed, scene_changed, world_detached,
## world_freed, controller_freed) rebuilds nothing.
##
## Queries: get_controller() (the current controller or null), is_active() (a controller exists and
## reports active), get_router(), get_db(), get_errors() (every problem, also push_error'ed).
##
## Input (`_unhandled_input`, so it runs after the UI facade's `_input`; echoes ignored; nothing is
## read in `_input`):
##   observe (Q)    only with a controller, GameState not input-locked and the controller's
##                  is_observing_allowed(): lines = controller.observe_lines(), Events.observe_requested
##                  is emitted, ui.toast(" ".join(lines)) is shown and the event is marked handled.
##   actions (Space) only with a controller and GameState not input-locked: when
##                  controller.request_menu() returns true (OBSERVING or GREETING) the event is marked
##                  handled. request_menu is fire-and-forget, never awaited.
## Anything else does nothing and leaves the event unhandled.
extends Node

const Self := preload("res://scripts/encounter/encounter_director.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const TempCooper := preload("res://scripts/encounter/temp_cooper_spawner.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")

## The scene Emma lives in (data/npcs/emma.json "scene"; the encounter data has no scene key).
const NPC_SCENE: String = "neighborhood"
const CANCELLED: String = "cancelled"

## Emitted once per completion: the controller's `completed`, forwarded.
signal encounter_completed(encounter_id: String, outcome: String, tags: PackedStringArray)

var router: Node = null
var ui: Node = null
var db: EncounterDB = null
var talk_db: DialogueDB = null
var npc_director: Node = null
var puppy: Node = null
var state: Object = null

var _controller: EncounterController = null
var _errors: PackedStringArray = []
var _retry_pending: bool = false


func _enter_tree() -> void:
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	if _controller != null and is_instance_valid(_controller):
		_controller.teardown("controller_freed")


# --- Queries -----------------------------------------------------------------------------------

## The router in use: the injected one, else the `SceneRouter` autoload.
func get_router() -> Node:
	return router if router != null and is_instance_valid(router) else SceneRouter


## The EncounterDB in use, loading the default on first call when none was injected.
func get_db() -> EncounterDB:
	if db == null:
		db = EncounterDB.load_default()
	return db


## The current controller, or null.
func get_controller() -> EncounterController:
	return _controller if _controller != null and is_instance_valid(_controller) else null


## True while a controller exists and its encounter is live (from the conversation to teardown).
func is_active() -> bool:
	var c: EncounterController = get_controller()
	return c != null and c.is_active()


## Every problem so far, in order.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


# --- Building ----------------------------------------------------------------------------------

func _on_scene_changed(scene_id: String) -> void:
	var r: Node = get_router()
	if not r.call("is_transitioning"):
		return  # another router's swap
	_drop_controller()
	if scene_id == NPC_SCENE:
		build_for_current_world()


## Builds the controller for the router's current world (see the header). True when a live one exists.
func build_for_current_world() -> bool:
	var existing: EncounterController = get_controller()
	if existing != null:
		if not existing.is_torn_down():
			return true
		_drop_controller()
	var encounter: EncounterDB = get_db()
	var encounter_id: String = encounter.get_encounter_id()
	if _state().call("is_encounter_completed", encounter_id):
		return false  # done: no controller, no override, no Cooper
	var r: Node = get_router()
	var world: Node = r.call("get_world")
	if world == null or not is_instance_valid(world):
		_error("no world to build the encounter in")
		return false
	var emma: Node = _find_emma(encounter.get_npc_id())
	if emma == null:
		_retry_next_frame(world)
		return false
	return _build(world, emma, encounter)


func _build(world: Node, emma: Node, encounter: EncounterDB) -> bool:
	var puppy_node: Node = _puppy()
	if puppy_node == null:
		_error("no puppy to build the encounter with")
		return false
	var cooper: Node = TempCooper.spawn(world, emma, encounter)
	if cooper == null:
		_error("Cooper could not be spawned; no encounter in this world")
		return false
	var r: Node = get_router()
	var controller: EncounterController = EncounterController.new()
	controller.name = "EncounterController"
	add_child(controller)  # under this director, never under the world
	var args: Dictionary = {
		"world": world, "emma": emma, "cooper": cooper, "puppy": puppy_node,
		"player": r.call("get_player"), "router": r, "ui": ui, "db": encounter,
		"talk_db": talk_db, "state": state,
	}
	if not controller.setup(args):
		_error("the controller setup failed")
		remove_child(controller)
		controller.free()
		return false
	controller.completed.connect(_on_controller_completed)
	controller.teardown_done.connect(_on_controller_teardown.bind(controller))
	_controller = controller
	return true


## Emma is not in the world yet: look once more on the next process frame.
func _retry_next_frame(world: Node) -> void:
	if _retry_pending or not is_inside_tree():
		return
	_retry_pending = true
	await get_tree().process_frame
	_retry_pending = false
	if not is_inside_tree() or not is_instance_valid(world) or get_router().call("get_world") != world:
		return
	if get_controller() != null:
		return
	var encounter: EncounterDB = get_db()
	if _state().call("is_encounter_completed", encounter.get_encounter_id()):
		return
	var emma: Node = _find_emma(encounter.get_npc_id())
	if emma == null:
		_error("Emma ('%s') is not in the world; no encounter" % encounter.get_npc_id())
		return
	_build(world, emma, encounter)


func _find_emma(npc_id: String) -> Node:
	var directory: Node = _npc_director()
	if directory == null or not directory.has_method("get_npc"):
		return null
	var emma: Variant = directory.call("get_npc", npc_id)
	if emma is Node and is_instance_valid(emma) and not (emma as Node).is_queued_for_deletion():
		return emma
	return null


func _npc_director() -> Node:
	if npc_director != null and is_instance_valid(npc_director):
		return npc_director
	var parent: Node = get_parent()
	if parent != null and parent.has_method("get_npc_director"):
		return parent.call("get_npc_director")
	return null


func _puppy() -> Node:
	if puppy != null and is_instance_valid(puppy):
		return puppy
	var parent: Node = get_parent()
	if parent != null and parent.has_method("get_puppy"):
		return parent.call("get_puppy")
	return null


func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


## Frees the current controller (it has torn down or is about to), without touching the world.
func _drop_controller() -> void:
	var c: EncounterController = get_controller()
	_controller = null
	if c == null:
		return
	if c.teardown_done.is_connected(_on_controller_teardown):
		c.teardown_done.disconnect(_on_controller_teardown)
	if c.get_parent() == self:
		remove_child(c)
	c.free()


# --- Controller signals ------------------------------------------------------------------------

func _on_controller_completed(encounter_id: String, outcome: String, tags: PackedStringArray) -> void:
	encounter_completed.emit(encounter_id, outcome, tags)


func _on_controller_teardown(reason: String, controller: EncounterController) -> void:
	if reason != CANCELLED or controller != _controller:
		return
	if _state().call("is_encounter_completed", get_db().get_encounter_id()):
		return
	_rebuild_after_cancel(controller)


## A cancelled conversation: next frame, replace the controller so E starts it again.
func _rebuild_after_cancel(old: EncounterController) -> void:
	if not is_inside_tree():
		return
	var world: Node = get_router().call("get_world")
	await get_tree().process_frame
	if not is_inside_tree() or old != _controller or not is_instance_valid(old) \
			or not is_instance_valid(world) or get_router().call("get_world") != world:
		return
	_drop_controller()
	build_for_current_world()


# --- Input -------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var c: EncounterController = get_controller()
	if c == null:
		return
	if event.is_action_pressed(&"observe"):
		if GameState.is_input_locked() or not c.is_observing_allowed():
			return
		var lines: Array[String] = c.observe_lines()
		Events.observe_requested.emit()
		var text: String = " ".join(lines)
		if not text.is_empty():
			_ui_node().call("toast", text)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"actions"):
		if GameState.is_input_locked():
			return
		if c.request_menu():
			get_viewport().set_input_as_handled()


func _ui_node() -> Node:
	return ui if ui != null and is_instance_valid(ui) else UI


func _error(problem: String) -> void:
	var message: String = "EncounterDirector: %s" % problem
	_errors.append(message)
	push_error(message)
