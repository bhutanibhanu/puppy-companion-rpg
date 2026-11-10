## Pokémon-style four-direction cell movement for one actor (DECISIONS D-002, D-012, D-021).
## A `Node` component: add it as a child of the actor (a `Node2D`) and it moves its parent.
## The actor root is assumed to be a direct child of the world scene, so its `position` is in
## world-root-local space, the same space as `WorldGrid.cell_to_world()`.
##
## Code-drivable: `try_step(dir)` is the whole movement API. The mover never reads input and
## never checks `GameState.is_input_locked()`, so NPC movers keep walking while the player's
## input is locked (dialogue panels, transitions). Keyboard reading and the lock check live in
## `player_controller.gd`.
##
## A step: the target is reserved in the WorldGrid first (`move_occupant`, which frees the old
## cell at once, so a follower can take it), then the parent is tweened to the target over
## `step_time`, then `step_finished(target)` fires. A blocked target only turns the mover to
## face it. It never pushes or displaces the occupant (spec 03 §6: NPCs pause/retry, never push).
##
## Grid occupancy is keyed by the actor (the parent), not by this component, so other systems
## can ask the grid where an actor is. The grid is injected with `setup()`. Leaving the tree
## calls `release()`, which vacates the grid (D-020: actors vacate before they are freed), so a
## mover that re-enters the tree needs `setup()` again.
##
## Swap (foundation T10, D-024): a mover may name ONE `swap_partner` (a trail follower sets its
## own mover as its leader's partner). When this mover steps into the cell its partner holds, and
## the partner is idle on the same grid, the two trade cells in one WorldGrid operation
## (`swap_occupants`) and both tween at once, so a leader is never trapped by its own follower in
## a corridor. Every other occupant still blocks (face only, never displaced), the partner never
## swaps into this mover by itself, and a partner that is mid-step blocks like anyone else.
## Reference it as `const GridMover := preload("res://scripts/core/grid_mover.gd")` (D-017).
extends Node

const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Self := preload("res://scripts/core/grid_mover.gd")

## Outcome of `decide_step()`.
enum Step {
	MOVE,       ## the target is free: reserve it and tween there
	FACE_ONLY,  ## the target is blocked: turn to face it, nothing else changes
	BUSY,       ## a step is in progress: nothing changes, not even facing
	INVALID,    ## not one of the four unit directions: nothing changes
}

## A step started: `to` is already reserved in the grid and `from` is already free.
signal step_started(from: Vector2i, to: Vector2i)
## The tween reached `cell`. The mover is idle again, so a listener may call try_step() at once.
signal step_finished(cell: Vector2i)
## Facing turned to `dir` (only emitted when it actually changes).
signal facing_changed(dir: Vector2i)

## Seconds per one-cell step.
@export var step_time: float = 0.15

## The cell the actor occupies (the step target while moving). Read-only: use setup/place/try_step.
var cell: Vector2i = Vector2i.ZERO
## One of WorldGrid.DIRECTIONS_4. Read-only: use setup/place/try_step.
var facing: Vector2i = Vector2i.DOWN
## The one mover this mover may trade cells with when it steps into the partner's cell (see the
## header). null = none (the default). Set by trail_follow.gd for a leader and its follower.
var swap_partner: Self = null

var _grid: WorldGrid = null
var _actor: Node2D = null
var _moving: bool = false
var _tween: Tween = null


## The pure step decision, with no side effects (testable without a tree or timing).
## `actor` is the mover's actor, passed to is_blocked() so its own cell never blocks it.
static func decide_step(grid: WorldGrid, actor: Object, from: Vector2i, dir: Vector2i,
		moving: bool = false) -> Step:
	if not is_direction(dir):
		return Step.INVALID
	if moving:
		return Step.BUSY
	if grid.is_blocked(from + dir, actor):
		return Step.FACE_ONLY
	return Step.MOVE


## True for exactly the four unit directions (up, down, left, right).
static func is_direction(dir: Vector2i) -> bool:
	return dir in WorldGrid.DIRECTIONS_4


## Puts the actor on `grid` at `start_cell` facing `start_facing` and snaps the parent there.
## Leaves any previous grid first and cancels an in-progress step. Returns false (with a
## warning) if the parent isn't a Node2D, the facing is invalid, or the cell is blocked. After a
## failure the mover has no grid.
func setup(grid: WorldGrid, start_cell: Vector2i, start_facing: Vector2i = Vector2i.DOWN) -> bool:
	release()
	var actor: Node2D = get_parent() as Node2D
	if grid == null or actor == null or not is_direction(start_facing):
		push_warning("GridMover.setup: needs a grid, a Node2D parent and a unit facing")
		return false
	if not grid.occupy(actor, start_cell):
		push_warning("GridMover.setup: cell %s is blocked" % [start_cell])
		return false
	_grid = grid
	_actor = actor
	cell = start_cell
	_actor.position = WorldGrid.cell_to_world(cell)
	_set_facing(start_facing)
	return true


## Leaves the grid and cancels an in-progress step (the parent stays where it is). Called
## automatically on leaving the tree. Safe to call when not set up.
func release() -> void:
	_stop_tween()
	if _grid != null and is_instance_valid(_actor):
		_grid.vacate(_actor)
	_grid = null
	_actor = null


## Tries one step in `dir`. Returns true if a step started. Returns false if a step is in
## progress (facing unchanged), the target is blocked (facing turns to `dir`, nothing else
## changes), `dir` isn't a unit direction, or the mover isn't set up (both warn). One exception
## to "blocked": a target held by an idle `swap_partner` swaps (both step, returns true).
func try_step(dir: Vector2i) -> bool:
	if _grid == null:
		push_warning("GridMover.try_step: no grid; call setup() first")
		return false
	var decision: Step = decide_step(_grid, _actor, cell, dir, _moving)
	if decision == Step.INVALID:
		push_warning("GridMover.try_step: %s is not a unit direction" % [dir])
		return false
	if decision == Step.BUSY:
		return false
	_set_facing(dir)
	var from: Vector2i = cell
	var target: Vector2i = from + dir
	if decision == Step.FACE_ONLY:
		return _try_swap(from, target, dir)
	if not _grid.move_occupant(_actor, target):  # reserve before the tween (frees `from` now)
		push_warning("GridMover.try_step: %s is not on the grid" % [_actor])
		return false
	cell = target
	_begin_step(from, target)
	return true


## True if a step from this mover into `target` would swap with `swap_partner`: the partner is
## valid, idle, on the same grid, and is the occupant of `target`.
func can_swap_into(target: Vector2i) -> bool:
	if _grid == null or not is_instance_valid(swap_partner) or swap_partner == self:
		return false
	return swap_partner.get_grid() == _grid and not swap_partner.is_moving() \
			and swap_partner.cell == target and _grid.get_occupant(target) == swap_partner.get_parent()


## Moves the actor to `target` without animating (spawns, leash snaps), optionally turning to
## `new_facing` (Vector2i.ZERO keeps the current facing). Returns false if not set up, moving,
## blocked, or `new_facing` is invalid. Never displaces another occupant.
func place(target: Vector2i, new_facing: Vector2i = Vector2i.ZERO) -> bool:
	if _grid == null or _moving:
		return false
	if new_facing != Vector2i.ZERO and not is_direction(new_facing):
		push_warning("GridMover.place: %s is not a unit direction" % [new_facing])
		return false
	if not _grid.move_occupant(_actor, target):
		return false
	cell = target
	_actor.position = WorldGrid.cell_to_world(cell)
	if new_facing != Vector2i.ZERO:
		_set_facing(new_facing)
	return true


func is_moving() -> bool:
	return _moving


## The injected grid, or null when not set up.
func get_grid() -> WorldGrid:
	return _grid


func _exit_tree() -> void:
	release()


## The swap path of try_step (facing already turned to `dir`). Both cells change in the grid at
## once, then both movers start their tweens; the partner's step_started fires first.
func _try_swap(from: Vector2i, target: Vector2i, dir: Vector2i) -> bool:
	if not can_swap_into(target):
		return false
	var partner: Self = swap_partner
	if not _grid.swap_occupants(_actor, partner.get_parent()):
		return false
	cell = target
	partner.cell = from
	partner._set_facing(-dir)
	partner._begin_step(target, from)
	_begin_step(from, target)
	return true


## Starts the tween of a step whose target is already reserved and assigned to `cell`.
func _begin_step(from: Vector2i, target: Vector2i) -> void:
	_moving = true
	step_started.emit(from, target)
	var target_pos: Vector2 = WorldGrid.cell_to_world(target)
	if not is_inside_tree():
		# No tree, no tween: arrive at once.
		_actor.position = target_pos
		_finish_step(target)
		return
	_tween = create_tween()
	_tween.tween_property(_actor, "position", target_pos, maxf(step_time, 0.0))
	_tween.tween_callback(_finish_step.bind(target))


func _finish_step(target: Vector2i) -> void:
	_moving = false
	_tween = null
	step_finished.emit(target)


func _set_facing(dir: Vector2i) -> void:
	if dir == facing:
		return
	facing = dir
	facing_changed.emit(dir)


func _stop_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	_moving = false
