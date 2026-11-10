## T7: GridMover step decision and stepping, DirectionInput axis resolution, and the player
## controller (lock check, chaining, Events.player_moved, the player scene).
## Tests that need real tweens add nodes under the tree root with a tiny step_time and wait with
## a time budget (_wait_until), so a broken mover fails instead of hanging the runner. Every
## node a test adds is freed at the end, and input locks/actions are released synchronously.
extends "res://tests/test_case.gd"

const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const DirectionInput := preload("res://scripts/core/direction_input.gd")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")

## 10 x 8 cells, (0,0)..(9,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 10, 8)
const STEP: float = 0.02
const WAIT_MS: int = 2000
const LOCK_REASON: String = "test_grid_mover"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _grid(solid: Array[Vector2i] = []) -> WorldGrid:
	return WorldGrid.from_cells(BOUNDS, solid)


## A bare actor with a GridMover child, in the tree, set up on `grid` at `cell`.
func _actor(grid: WorldGrid, cell: Vector2i, facing: Vector2i = Vector2i.DOWN) -> Node2D:
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	actor.add_child(mover)
	_tree().root.add_child(actor)
	assert_true(mover.setup(grid, cell, facing), "setup at %s" % [cell])
	return actor


func _player(grid: WorldGrid, cell: Vector2i) -> PlayerController:
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	_tree().root.add_child(player)
	assert_true(player.setup(grid, cell), "player setup")
	return player


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _free(node: Node) -> void:
	node.queue_free()
	await _tree().process_frame


func _release_move_actions() -> void:
	for action: StringName in PlayerController.MOVE_ACTIONS:
		Input.action_release(action)


# --- Pure step decision ------------------------------------------------------------------------

func test_decide_step_free_blocked_busy_invalid() -> void:
	var grid := _grid([Vector2i(3, 2)] as Array[Vector2i])
	var me := RefCounted.new()
	var other := RefCounted.new()
	assert_true(grid.occupy(me, Vector2i(2, 2)))
	assert_true(grid.occupy(other, Vector2i(2, 1)))
	var from := Vector2i(2, 2)
	assert_eq(GridMover.decide_step(grid, me, from, Vector2i.DOWN), GridMover.Step.MOVE, "free")
	assert_eq(GridMover.decide_step(grid, me, from, Vector2i.LEFT), GridMover.Step.MOVE, "free")
	assert_eq(GridMover.decide_step(grid, me, from, Vector2i.RIGHT), GridMover.Step.FACE_ONLY, "solid")
	assert_eq(GridMover.decide_step(grid, me, from, Vector2i.UP), GridMover.Step.FACE_ONLY, "occupied")
	assert_eq(GridMover.decide_step(grid, me, Vector2i(0, 0), Vector2i.LEFT), GridMover.Step.FACE_ONLY,
			"out of bounds")
	assert_eq(GridMover.decide_step(grid, me, from, Vector2i.DOWN, true), GridMover.Step.BUSY, "moving")
	for bad: Vector2i in [Vector2i.ZERO, Vector2i(1, 1), Vector2i(2, 0), Vector2i(0, -3)]:
		assert_eq(GridMover.decide_step(grid, me, from, bad), GridMover.Step.INVALID, str(bad))
		assert_eq(GridMover.decide_step(grid, me, from, bad, true), GridMover.Step.INVALID, "invalid wins")


# --- Axis resolution ---------------------------------------------------------------------------

func test_direction_input_most_recent_held_wins() -> void:
	var d: DirectionInput = DirectionInput.new()
	assert_eq(d.current(), Vector2i.ZERO, "nothing held")
	d.press(Vector2i.RIGHT)
	assert_eq(d.current(), Vector2i.RIGHT)
	d.press(Vector2i.DOWN)
	assert_eq(d.current(), Vector2i.DOWN, "diagonal resolves to the newer press")
	d.press(Vector2i.RIGHT)
	assert_eq(d.current(), Vector2i.DOWN, "a held key repeating is not a new press")
	d.release(Vector2i.DOWN)
	assert_eq(d.current(), Vector2i.RIGHT, "falls back to the still-held key")
	d.press(Vector2i.LEFT)
	assert_eq(d.current(), Vector2i.LEFT, "opposite keys: newer wins")
	d.release(Vector2i.RIGHT)
	assert_eq(d.current(), Vector2i.LEFT, "releasing the older key changes nothing")
	d.press(Vector2i(1, 1))
	d.press(Vector2i.ZERO)
	assert_eq(d.current(), Vector2i.LEFT, "non-unit directions ignored")
	d.set_held(Vector2i.UP, true)
	assert_eq(d.current(), Vector2i.UP)
	d.set_held(Vector2i.UP, false)
	assert_eq(d.current(), Vector2i.LEFT)
	d.release(Vector2i.DOWN)
	d.clear()
	assert_eq(d.current(), Vector2i.ZERO, "cleared")


func test_controller_polls_actions_most_recent_wins() -> void:
	var player: PlayerController = PlayerScene.instantiate()  # not in the tree: _process never runs
	Input.action_press(&"move_right")
	player.poll_input()
	Input.action_press(&"move_down")
	player.poll_input()
	var both: Vector2i = player.directions.current()
	Input.action_release(&"move_down")
	player.poll_input()
	var after_release: Vector2i = player.directions.current()
	_release_move_actions()
	player.poll_input()
	assert_eq(both, Vector2i.DOWN, "right then down held -> down")
	assert_eq(after_release, Vector2i.RIGHT, "down released -> right")
	assert_eq(player.directions.current(), Vector2i.ZERO, "all released")
	player.free()


func test_controller_should_step() -> void:
	assert_true(PlayerController.should_step(Vector2i.UP, false, false))
	assert_false(PlayerController.should_step(Vector2i.ZERO, false, false), "nothing held")
	assert_false(PlayerController.should_step(Vector2i.UP, true, false), "locked")
	assert_false(PlayerController.should_step(Vector2i.UP, false, true), "moving")


# --- GridMover stepping ------------------------------------------------------------------------

func test_step_reserves_target_before_tween_then_finishes() -> void:
	var grid := _grid()
	var actor := _actor(grid, Vector2i(2, 2))
	var mover := _mover(actor)
	var started: Array = []
	var finished: Array = []
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void: started.append([from, to]))
	mover.step_finished.connect(func(cell: Vector2i) -> void: finished.append(cell))
	assert_eq(actor.position, WorldGrid.cell_to_world(Vector2i(2, 2)), "setup snaps the parent")

	assert_true(mover.try_step(Vector2i.RIGHT), "free target")
	# Right after try_step: reserved in the grid, old cell free, tween not done.
	assert_eq(grid.get_cell(actor), Vector2i(3, 2), "target reserved immediately")
	assert_eq(grid.get_occupant(Vector2i(2, 2)), null, "old cell freed immediately")
	assert_eq(mover.cell, Vector2i(3, 2))
	assert_eq(mover.facing, Vector2i.RIGHT)
	assert_true(mover.is_moving())
	assert_eq(actor.position, WorldGrid.cell_to_world(Vector2i(2, 2)), "not moved yet")
	assert_eq(started, [[Vector2i(2, 2), Vector2i(3, 2)]], "step_started(from, to)")
	assert_eq(finished, [], "not finished yet")
	assert_false(mover.try_step(Vector2i.UP), "busy while moving")
	assert_eq(mover.facing, Vector2i.RIGHT, "busy does not turn")

	assert_true(await _wait_until(func() -> bool: return not finished.is_empty()), "step finished in time")
	assert_eq(finished, [Vector2i(3, 2)], "step_finished(target)")
	assert_false(mover.is_moving())
	assert_eq(actor.position, WorldGrid.cell_to_world(Vector2i(3, 2)), "tweened onto the target")
	await _free(actor)


func test_blocked_step_only_turns_and_never_pushes() -> void:
	var grid := _grid([Vector2i(3, 2)] as Array[Vector2i])
	var actor := _actor(grid, Vector2i(2, 2))
	var other := _actor(grid, Vector2i(2, 1))
	var mover := _mover(actor)
	var turns: Array = []
	var started: Array = []
	mover.facing_changed.connect(func(dir: Vector2i) -> void: turns.append(dir))
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void: started.append(to))
	var pos: Vector2 = actor.position
	var other_pos: Vector2 = other.position

	assert_false(mover.try_step(Vector2i.UP), "occupied by another actor")
	assert_eq(mover.facing, Vector2i.UP, "turned to face it")
	assert_false(mover.try_step(Vector2i.UP), "still blocked")
	assert_false(mover.try_step(Vector2i.RIGHT), "solid")
	assert_eq(turns, [Vector2i.UP, Vector2i.RIGHT], "facing_changed only on change")
	assert_eq(started, [], "no step started")
	assert_false(mover.is_moving())
	assert_eq(mover.cell, Vector2i(2, 2))
	assert_eq(actor.position, pos, "no movement")
	assert_eq(grid.get_cell(actor), Vector2i(2, 2), "own occupancy unchanged")
	assert_eq(grid.get_occupant(Vector2i(2, 1)), other, "occupant not displaced")
	assert_eq(_mover(other).cell, Vector2i(2, 1))
	assert_eq(other.position, other_pos, "occupant not pushed")
	await _free(actor)
	await _free(other)


func test_invalid_direction_and_missing_grid() -> void:
	var grid := _grid()
	var actor := _actor(grid, Vector2i(2, 2))
	var mover := _mover(actor)
	assert_false(mover.try_step(Vector2i(1, 1)), "diagonal refused")
	assert_false(mover.try_step(Vector2i.ZERO), "zero refused")
	assert_eq(mover.facing, Vector2i.DOWN, "invalid dir does not turn")
	assert_eq(grid.get_cell(actor), Vector2i(2, 2))

	var loose: GridMover = GridMover.new()  # no grid, no parent
	assert_false(loose.try_step(Vector2i.UP), "no grid: false, no crash")
	assert_false(loose.place(Vector2i(1, 1)), "no grid: place refused")
	loose.free()
	await _free(actor)


func test_setup_refuses_blocked_cell_and_bad_parent() -> void:
	var grid := _grid([Vector2i(1, 1)] as Array[Vector2i])
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	actor.add_child(mover)
	assert_false(mover.setup(grid, Vector2i(1, 1)), "solid start cell")
	assert_eq(mover.get_grid(), null, "no grid after a failed setup")
	assert_false(grid.has_actor(actor))
	assert_false(mover.setup(grid, Vector2i(2, 2), Vector2i(1, 1)), "bad facing")
	assert_true(mover.setup(grid, Vector2i(2, 2), Vector2i.LEFT))
	assert_eq(mover.facing, Vector2i.LEFT)
	assert_eq(actor.position, WorldGrid.cell_to_world(Vector2i(2, 2)))
	var other_grid := _grid()
	assert_true(mover.setup(other_grid, Vector2i(4, 4)), "re-setup on another grid")
	assert_false(grid.has_actor(actor), "left the old grid")
	assert_eq(other_grid.get_cell(actor), Vector2i(4, 4))
	mover.release()
	assert_false(other_grid.has_actor(actor), "release vacates")

	var orphan: GridMover = GridMover.new()  # no Node2D parent
	assert_false(orphan.setup(grid, Vector2i(3, 3)), "needs a Node2D parent")
	assert_eq(grid.get_occupant(Vector2i(3, 3)), null)
	orphan.free()
	actor.free()


func test_place_repositions_without_animation() -> void:
	var grid := _grid([Vector2i(6, 6)] as Array[Vector2i])
	var actor := _actor(grid, Vector2i(2, 2))
	var mover := _mover(actor)
	var started: Array = []
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void: started.append(to))
	assert_true(mover.place(Vector2i(5, 5), Vector2i.UP), "teleport to a free cell")
	assert_eq(mover.cell, Vector2i(5, 5))
	assert_eq(mover.facing, Vector2i.UP)
	assert_eq(grid.get_cell(actor), Vector2i(5, 5))
	assert_eq(actor.position, WorldGrid.cell_to_world(Vector2i(5, 5)), "snapped, no tween")
	assert_false(mover.is_moving())
	assert_eq(started, [], "place is not a step")
	assert_true(mover.place(Vector2i(4, 5)), "ZERO facing keeps facing")
	assert_eq(mover.facing, Vector2i.UP)
	assert_false(mover.place(Vector2i(6, 6)), "blocked")
	assert_eq(grid.get_cell(actor), Vector2i(4, 5))
	assert_true(mover.try_step(Vector2i.RIGHT))
	assert_false(mover.place(Vector2i(0, 0)), "refused while moving")
	assert_true(await _wait_until(func() -> bool: return not mover.is_moving()), "step finished in time")
	await _free(actor)


func test_leaving_tree_vacates_grid() -> void:
	var grid := _grid()
	var actor := _actor(grid, Vector2i(2, 2))
	assert_true(_mover(actor).try_step(Vector2i.DOWN))
	_tree().root.remove_child(actor)
	assert_false(grid.has_actor(actor), "_exit_tree vacates, even mid-step")
	assert_false(_mover(actor).is_moving(), "step cancelled")
	assert_false(grid.is_blocked(Vector2i(2, 3)))
	actor.free()

	var freed := _actor(grid, Vector2i(5, 5))
	await _free(freed)
	assert_eq(grid.get_occupant(Vector2i(5, 5)), null, "queue_free vacates")


func test_code_driven_step_ignores_input_lock_but_player_does_not() -> void:
	var grid := _grid()
	var npc := _actor(grid, Vector2i(5, 5))
	var player := _player(grid, Vector2i(2, 2))
	var moved: Array = []
	var on_moved := func(cell: Vector2i) -> void: moved.append(cell)
	Events.player_moved.connect(on_moved)

	GameState.push_input_lock(LOCK_REASON)
	var locked: bool = GameState.is_input_locked()
	var player_stepped: bool = player.try_move(Vector2i.RIGHT)
	var player_cell: Vector2i = player.get_mover().cell
	var player_facing: Vector2i = player.get_mover().facing
	var npc_stepped: bool = _mover(npc).try_step(Vector2i.UP)
	GameState.pop_input_lock(LOCK_REASON)

	assert_true(locked, "lock held")
	assert_false(player_stepped, "locked: player does not step")
	assert_eq(player_cell, Vector2i(2, 2))
	assert_eq(player_facing, Vector2i.DOWN, "locked: player does not turn either")
	assert_true(npc_stepped, "bare GridMover steps while input is locked")
	assert_eq(grid.get_cell(npc), Vector2i(5, 4))
	assert_true(await _wait_until(func() -> bool: return not _mover(npc).is_moving()), "npc step finished")
	assert_eq(moved, [], "an npc step is not a player_moved")

	assert_true(player.try_move(Vector2i.RIGHT), "unlocked: player steps")
	assert_true(await _wait_until(func() -> bool: return not moved.is_empty()), "player step finished")
	assert_eq(moved, [Vector2i(3, 2)], "Events.player_moved(cell)")
	assert_eq(player.position, WorldGrid.cell_to_world(Vector2i(3, 2)))
	Events.player_moved.disconnect(on_moved)
	await _free(npc)
	await _free(player)


func test_held_direction_chains_steps_and_lock_stops_after_current_step() -> void:
	var grid := _grid()
	var player := _player(grid, Vector2i(1, 1))
	var mover := player.get_mover()
	var finish_frames: Array[int] = []
	var start_frames: Array[int] = []
	mover.step_finished.connect(func(_c: Vector2i) -> void: finish_frames.append(Engine.get_process_frames()))
	mover.step_started.connect(func(_f: Vector2i, _t: Vector2i) -> void: start_frames.append(Engine.get_process_frames()))

	Input.action_press(&"move_right")
	var chained: bool = await _wait_until(func() -> bool: return finish_frames.size() >= 2)
	# Lock mid-step: the current step finishes, no new one starts.
	var cell_when_locked: Vector2i = mover.cell
	var was_moving: bool = mover.is_moving()
	GameState.push_input_lock(LOCK_REASON)
	var stopped: bool = await _wait_until(func() -> bool: return not mover.is_moving())
	await _tree().process_frame
	await _tree().process_frame
	var cell_after_lock: Vector2i = mover.cell
	var moving_after_lock: bool = mover.is_moving()
	GameState.pop_input_lock(LOCK_REASON)
	_release_move_actions()

	assert_true(chained, "held key walks at least two steps")
	assert_eq(start_frames[1] if start_frames.size() > 1 else -1, finish_frames[0],
			"next step starts in the same frame the previous one finished")
	assert_true(was_moving, "chained steps keep the mover busy")
	assert_true(stopped, "in-progress step finished under the lock")
	assert_eq(cell_after_lock, cell_when_locked, "no new step under the lock")
	assert_false(moving_after_lock)
	assert_eq(player.position, WorldGrid.cell_to_world(cell_after_lock), "finished on the cell")
	assert_eq(mover.facing, Vector2i.RIGHT)
	await _free(player)


# --- Player scene ------------------------------------------------------------------------------

func test_player_scene_body_and_facing_indicator() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	assert_true(player is PlayerController, "root runs player_controller.gd")
	assert_eq(player.name, &"Player")
	assert_true(player.get_mover() is GridMover, "GridMover child")
	var body := player.get_node("Body") as ColorRect
	assert_eq(body.size, Vector2(16, 32), "16x32 body")
	assert_eq(body.position, Vector2(-8, -24))
	# The actor origin is the cell center, so the cell's bottom edge is at y = +8.
	assert_eq(body.position.y + body.size.y, WorldGrid.TILE_SIZE * 0.5, "feet on the cell's bottom edge")
	assert_eq(body.position.x + body.size.x * 0.5, 0.0, "centered on the cell")

	var grid := _grid()
	_tree().root.add_child(player)
	assert_true(player.setup(grid, Vector2i(4, 4)))
	assert_eq(player.position, WorldGrid.cell_to_world(Vector2i(4, 4)))
	var indicator := player.get_node("FacingIndicator") as Control
	var center := func() -> Vector2: return indicator.position + indicator.size * 0.5
	assert_eq(center.call(), PlayerController.indicator_center(Vector2i.DOWN), "starts facing down")
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT]:
		grid.set_solid_cells([Vector2i(4, 4) + dir] as Array[Vector2i])
		assert_false(player.try_move(dir), "blocked: turn only")
		assert_eq(center.call(), PlayerController.indicator_center(dir), "indicator follows %s" % [dir])
	assert_eq(PlayerController.indicator_center(Vector2i.UP), Vector2(0, -14))
	assert_eq(PlayerController.indicator_center(Vector2i.LEFT), Vector2(-6, -8))
	await _free(player)
