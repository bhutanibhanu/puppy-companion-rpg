## The player: reads the move_* actions and drives its GridMover child (DECISIONS D-012, D-021).
## Script on the root `Node2D` of `scenes/actors/player/player.tscn`. The root must be a direct
## child of the world scene (see grid_mover.gd).
##
## Input: polled every `_process` frame from `Input.is_action_pressed`, so held keys are
## re-synced each frame and a key released while something else had input (a dialogue panel)
## can't get stuck. `_process` (not `_physics_process`) because the mover's tween runs on the
## idle clock too, so polling, stepping and step completion share one clock.
## Axis resolution is DirectionInput's: the most recently pressed held direction wins.
##
## Locks: while `GameState.is_input_locked()`, no new step starts and facing doesn't turn. A step
## already in progress finishes (the mover ignores locks). Held steps chain without a pause: on
## `step_finished` the controller emits `Events.player_moved(cell)` and, if a direction is still
## held and input is unlocked, starts the next step in the same frame.
## Interact and observe are not handled here yet (T11, T12).
extends Node2D

const GridMover := preload("res://scripts/core/grid_mover.gd")
const DirectionInput := preload("res://scripts/core/direction_input.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

## Action name per direction, polled in this order (it breaks ties for keys pressed in the same frame).
const MOVE_ACTIONS: Dictionary[StringName, Vector2i] = {
	&"move_up": Vector2i.UP,
	&"move_down": Vector2i.DOWN,
	&"move_left": Vector2i.LEFT,
	&"move_right": Vector2i.RIGHT,
}
## Facing indicator center, relative to the actor origin (the cell center): the middle of the
## 16x32 body, pushed toward the facing side.
const BODY_CENTER: Vector2 = Vector2(0, -8)
const INDICATOR_OFFSET: float = 6.0

## Held-direction state, fed by poll_input().
var directions: DirectionInput = DirectionInput.new()

@onready var _indicator: Control = $FacingIndicator


func _ready() -> void:
	var mover: GridMover = get_mover()
	mover.step_finished.connect(_on_step_finished)
	mover.facing_changed.connect(_update_indicator)
	_update_indicator(mover.facing)


func _process(_delta: float) -> void:
	poll_input()
	try_move(directions.current())


## Places the player on `grid` (forwards to GridMover.setup). Called by the scene router (T9).
func setup(grid: WorldGrid, cell: Vector2i, facing: Vector2i = Vector2i.DOWN) -> bool:
	return get_mover().setup(grid, cell, facing)


func get_mover() -> GridMover:
	return get_node("GridMover") as GridMover


## Pure decision: start a step only for a held direction, with input unlocked and the mover idle.
static func should_step(held: Vector2i, locked: bool, moving: bool) -> bool:
	return held != Vector2i.ZERO and not locked and not moving


## The player's movement decision for direction `held` (Vector2i.ZERO = nothing held). Returns
## true if a step started. Tests call this directly instead of synthesizing key presses.
func try_move(held: Vector2i) -> bool:
	var mover: GridMover = get_mover()
	if not should_step(held, GameState.is_input_locked(), mover.is_moving()):
		return false
	return mover.try_step(held)


## Re-syncs `directions` with the current state of the move_* actions.
func poll_input() -> void:
	for action: StringName in MOVE_ACTIONS:
		directions.set_held(MOVE_ACTIONS[action], Input.is_action_pressed(action))


## Where the facing indicator's center goes for `dir`.
static func indicator_center(dir: Vector2i) -> Vector2:
	return BODY_CENTER + Vector2(dir) * INDICATOR_OFFSET


func _on_step_finished(cell: Vector2i) -> void:
	Events.player_moved.emit(cell)
	# A listener (a door) may have locked input; try_move checks again.
	poll_input()
	try_move(directions.current())


func _update_indicator(dir: Vector2i) -> void:
	_indicator.position = indicator_center(dir) - _indicator.size * 0.5
