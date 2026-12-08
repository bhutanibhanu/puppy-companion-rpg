## HomeGates (opening-flow T15, D-085): the front-door gate of the opening (A-008, spec 04 §3, AC-3).
## A Node, a child of OpeningFlow, so it exists only in MENU mode (the QUICK quick-start has no gate).
##
## How it works without touching `data/scenes.json` or `door.gd`: the house's `door:front` is a `step`
## door that fires on `Events.player_moved(cell)`. This node connects to the same signal BEFORE any Door
## exists (it is installed at boot, the doors are made by the router's first go_to), so it runs first.
## When the player finishes a step onto the front door and something is missing (HomeProgress: the
## meeting, the food, the leash), it synchronously pushes the input lock `opening_gate`, so:
##   - the Door's own `can_fire()` sees a lock and does not leave;
##   - a held movement key cannot chain into another step (PlayerController checks the lock after emitting).
## Then it plays ONE hint (the meeting's own hint first, else `house.front_door.hint`, whose variants
## name food, leash or both), steps the player back one cell (GridMover.try_step ignores locks) and pops
## the lock.
##
## Holding the key toward the door: one hint per approach. After a hint the gate is DISARMED. While
## disarmed a step onto the door is still blocked and stepped back, silently (no second hint). It re-arms
## when the player finishes a step onto a cell other than the step-back cell, or when no movement key is
## held AND the player has settled off the door (a bump still in flight when the key is released is the
## same approach). A step onto the door while one is already being handled is ignored, so two hints never overlap.
##
## The lock is popped on every path: the step back finished, refused (the cell above is blocked, then the
## player is placed there if possible, else left), the dialogue returning without a result, a scene change
## during the hint, and leaving the tree.
##
## `reset()` (day-flow T16, additive): a clean start for a new game after a return to the title. It bumps the serial
## (a hint or step-back that resumes later does nothing, as after a scene change), releases the lock if one is held
## (popped once, only if pushed), clears the block and the step-back cell and re-arms. It emits no signal.
## Reference it as `const HomeGates := preload("res://scripts/menus/home_gates.gd")` (D-017).
extends Node

const HomeProgress := preload("res://scripts/menus/home_progress.gd")

const LOCK_GATE: String = "opening_gate"
const HOUSE_SCENE: String = "house"
const DOOR_MARKER: String = "door:front"
const HINT_MEET: String = "opening.front_door.meet_first"
const HINT_ITEMS: String = "house.front_door.hint"
const MOVE_ACTIONS: Array[StringName] = [&"move_up", &"move_down", &"move_left", &"move_right"]
const NO_CELL: Vector2i = Vector2i(-9999, -9999)
## Frames the step back waits for the puppy to get out of the way (a swap needs it settled).
const STEP_BACK_TRIES: int = 30

## A hint dialogue is about to play (its id), for tests and the capture.
signal hint_started(dialogue_id: String)
## The player was blocked at the door (with or without a hint).
signal blocked(missing: Array)

var router: Node = null
var ui: Node = null

var _armed: bool = true
var _active: bool = false
var _serial: int = 0
var _back_cell: Vector2i = NO_CELL


func _enter_tree() -> void:
	if not Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.connect(_on_player_moved)
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	if Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.disconnect(_on_player_moved)
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	_serial += 1  # a resumed coroutine does nothing, as after a scene change
	_release()


func _process(_delta: float) -> void:
	if _armed or _active:
		return
	for action: StringName in MOVE_ACTIONS:
		if Input.is_action_pressed(action):
			return
	# No key is held, but the player may still be finishing the bump that was already under way (a step
	# onto the door in flight): that is the same approach, so wait until they are idle and off the door.
	var player: Node = _router().call("get_player") if _router() != null else null
	if player != null and is_instance_valid(player) and player.has_method("get_mover"):
		var mover: Object = player.call("get_mover")
		if bool(mover.call("is_moving")) or mover.get("cell") in _front_door_cells():
			return
	_armed = true  # no movement key is held and the player has settled: the next approach gets its hint


## True while a block is being handled (the lock is held).
func is_active() -> bool:
	return _active


## True when the next block will show a hint.
func is_armed() -> bool:
	return _armed


func _on_player_moved(cell: Vector2i) -> void:
	var door_cells: Array[Vector2i] = _front_door_cells()
	if door_cells.is_empty():
		return  # not in the house (or no world)
	if not cell in door_cells:
		if cell != _back_cell and not _active:
			_armed = true  # the player moved somewhere else: the next approach gets its hint
		return
	var missing: Array[String] = HomeProgress.missing()
	if missing.is_empty() or _active:
		return  # nothing missing: the door fires as normal. A block already running: no second one.
	_block(cell, missing)


## The synchronous part: take the lock before anything else can react to this step. Then the rest.
func _block(door_cell: Vector2i, missing: Array[String]) -> void:
	GameState.push_input_lock(LOCK_GATE)
	_active = true
	_serial += 1
	blocked.emit(missing)
	_run_block(_serial, door_cell, missing)


func _run_block(serial: int, door_cell: Vector2i, missing: Array[String]) -> void:
	if _armed:
		_armed = false
		var hint_id: String = HINT_MEET if HomeProgress.MEET in missing else HINT_ITEMS
		hint_started.emit(hint_id)
		# The player is the dialogue's `source`: in the 2x house the player stands in the lower half of the view, and then the
		# UI puts the box at the TOP instead of covering them (art's PD-1 anchor rule).
		await _ui().call("play_dialogue", hint_id, "", PackedStringArray(["Not quite ready to head out yet."]), hint_id, _player())
		if serial != _serial:
			return  # a scene change or the tree exit already released everything
	await _step_back(door_cell, serial)
	if serial != _serial:
		return
	_release()


## One step back inside, with the puppy given a moment to move; if that is impossible, a placement; else
## the player is left where they are (the lock is still popped by the caller).
func _step_back(door_cell: Vector2i, serial: int) -> void:
	var player: Node = _router().call("get_player")
	if player == null or not is_instance_valid(player):
		return
	var mover: Object = player.call("get_mover")
	var back: Vector2i = door_cell + Vector2i.UP
	_back_cell = back
	for i: int in STEP_BACK_TRIES:
		if serial != _serial or not is_inside_tree():
			return
		if not bool(mover.call("is_moving")):
			if bool(mover.call("try_step", Vector2i.UP)):
				var waited: int = 0
				while bool(mover.call("is_moving")) and waited < 120:
					await get_tree().process_frame
					waited += 1
				return
		await get_tree().process_frame
	mover.call("place", back)


## A clean state for a new game: see the header. Safe at any time and repeatedly; never emits `hint_started` or `blocked`.
func reset() -> void:
	_serial += 1
	_release()
	_active = false
	_back_cell = NO_CELL
	_armed = true


func _release() -> void:
	if _active:
		_active = false
		if GameState.get_input_lock_reasons().has(LOCK_GATE):
			GameState.pop_input_lock(LOCK_GATE)


## A scene change during a block cancels it (the lock is released and the resumed coroutine does nothing).
func _on_scene_changed(scene_id: String) -> void:
	if _active:
		_serial += 1
		_release()
	if scene_id != HOUSE_SCENE:
		_armed = true
		_back_cell = NO_CELL


func _front_door_cells() -> Array[Vector2i]:
	var r: Node = _router()
	if r == null or r.call("get_current_scene_id") != HOUSE_SCENE:
		return []
	var world: Node = r.call("get_world")
	if world == null:
		return []
	var cells: Array[Vector2i] = []
	cells.assign(world.call("get_marker_cells", DOOR_MARKER))
	return cells


func _player() -> Node:
	var r: Node = _router()
	return r.call("get_player") if r != null else null


func _router() -> Node:
	return router if router != null else SceneRouter


func _ui() -> Node:
	return ui if ui != null else UI
