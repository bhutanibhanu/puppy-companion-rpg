## encounter-emma-cooper T7: NpcActor control (take_control, control_step, control_face,
## release_control; design §7, S3). On a real NpcActor with auto_tick = false on the npc-m1
## fixture world (tests/fixtures/npc/fixture_world.tscn: waypoint:a (1,1), waypoint:c (8,1),
## waypoint:se (8,5), waypoint:sw (1,5); (1,0) and (2,2) are walls). A fresh ui.gd is injected
## into every NPC, so no UI autoload is used. Every await has a time budget; everything created
## is freed.
extends "res://tests/test_case.gd"

const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

const STEP: float = 0.02
const DT: float = 0.25
const WAIT_MS: int = 2000
const MAX_TICKS: int = 200
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
const A: Vector2i = Vector2i(1, 1)  # waypoint:a


## A routine that records start_cooldown() calls (the real one may not have the method yet).
class CooldownRoutine extends "res://scripts/npc/npc_routine.gd":
	var cooldown_calls: int = 0

	func start_cooldown() -> void:
		cooldown_calls += 1


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestNpcControlUI"
	_tree().root.add_child(ui)
	return ui


func _world() -> Node2D:
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	return world


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func _def() -> Dictionary:
	var data: Dictionary = {
		"id": "tester", "name": "Tess", "scene": "npc_fixture", "color": "#336699",
		"dialogue_id": "npc.tester", "lines": ["Hi."], "notice_bubble": "Hi!",
		"route": [
			{"marker": "waypoint:a", "wait_s": 0.5, "activity": "stand", "face": "down"},
			{"marker": "waypoint:c", "wait_s": 0.5},
		],
		"routine": {"notice_radius": 1, "notice_max_s": 2.0, "cooldown_s": 3.0,
				"resume_delay_s": 0.25, "blocked_retry_s": 0.25, "blocked_retries": 2},
	}
	var db: NpcDB = NpcDB.from_data(data, "<test_npc_control>")
	assert_eq(db.get_errors(), PackedStringArray(), "the test def loads")
	return db.get_def("tester")


## A configured NPC under the world's Actors. Placed on `cell` when `place` is true.
func _npc(world: Node, ui: Node, cell: Vector2i = A, place: bool = true) -> NpcActor:
	var def: Dictionary = _def()
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	npc.get_mover().step_time = STEP
	npc.ui = ui
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "route resolves")
	npc.configure(def, route["waypoints"], NpcActor.reserved_cells(world), 0)
	world.get_node("Actors").add_child(npc)
	if place:
		assert_true(npc.place_on(world.call("get_grid"), cell, D), "npc placed on %s" % [cell])
	return npc


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _settle(npc: NpcActor) -> void:
	var mover: GridMover = npc.get_mover()
	assert_true(await _wait_until(func() -> bool: return not mover.is_moving()), "step finished in time")


## Ticks once and waits for a step it started.
func _tick(npc: NpcActor) -> void:
	npc.tick(DT)
	await _settle(npc)


## Ticks until `cond` holds, at most MAX_TICKS. Returns it.
func _tick_until(npc: NpcActor, cond: Callable) -> bool:
	for i: int in MAX_TICKS:
		if cond.call():
			return true
		await _tick(npc)
	return cond.call()


## Ticks the NPC until it is dwelling on waypoint a (the routine has begun).
func _arrive(npc: NpcActor) -> void:
	assert_true(await _tick_until(npc, func() -> bool:
			return npc.get_routine().get_phase() == NpcRoutine.Phase.DWELL), "dwelling on a")


# --- take_control ------------------------------------------------------------------------------

func test_take_control_true_when_placed_and_configured() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_false(npc.is_controlled(), "not controlled by default")
	assert_true(npc.take_control())
	assert_true(npc.is_controlled())
	_free([npc, world, ui])


func test_take_control_false_when_not_placed() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, A, false)
	assert_true(npc.is_configured())
	assert_false(npc.is_placed())
	assert_false(npc.take_control(), "configured but not placed")
	assert_false(npc.is_controlled())
	_free([npc, world, ui])


func test_take_control_false_when_not_configured() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	world.get_node("Actors").add_child(npc)
	assert_false(npc.is_configured())
	assert_false(npc.take_control(), "not configured")
	assert_false(npc.is_controlled())
	_free([npc, world, ui])


func test_second_take_control_does_nothing() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	var routine: NpcRoutine = npc.get_routine()
	var state: int = npc.get_state()
	assert_true(npc.take_control(), "a second call returns true")
	assert_true(npc.is_controlled())
	assert_eq(npc.get_routine(), routine, "same routine")
	assert_eq(npc.get_state(), state, "same state")
	# One release is enough: the second take did not stack.
	npc.release_control()
	assert_false(npc.is_controlled())
	_free([npc, world, ui])


# --- Controlled ticking ------------------------------------------------------------------------

func test_controlled_routine_never_steps_or_faces_on_its_own() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	await _arrive(npc)
	npc.control_face(L)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	var cell: Vector2i = mover.cell
	var facing: Vector2i = mover.facing
	# Long enough for the dwell to end and the route to walk to waypoint c if she were free.
	for i: int in 80:
		npc.tick(DT)
		assert_false(mover.is_moving(), "never mid-step (tick %d)" % i)
	assert_eq(mover.cell, cell, "cell unchanged")
	assert_eq(mover.facing, facing, "facing unchanged")
	assert_eq(npc.get_state(), NpcRoutine.State.INTERACTING, "the routine is INTERACTING")
	_free([npc, world, ui])


func test_controlled_tick_does_not_bubble() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var player := Node2D.new()
	player.name = "Player"
	var pm: GridMover = GridMover.new()
	pm.name = "GridMover"
	player.add_child(pm)
	world.get_node("Actors").add_child(player)
	assert_true(pm.setup(world.call("get_grid"), A + R, D))
	npc.watch(pm)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	for i: int in 20:
		npc.tick(DT)
	assert_eq(npc.get_state(), NpcRoutine.State.INTERACTING)
	assert_eq(mover.facing, D, "no face toward the nearby player either")
	_free([player, npc, world, ui])


# --- control_step / control_face ---------------------------------------------------------------

func test_control_step_moves_one_cell_and_returns_true() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	assert_true(npc.control_step(R))
	assert_eq(mover.cell, A + R, "the cell is the step target at once")
	assert_eq(mover.facing, R)
	await _settle(npc)
	assert_eq(npc.position, WorldGrid.cell_to_world(A + R), "arrived")
	assert_true(npc.control_step(R))
	await _settle(npc)
	assert_eq(mover.cell, A + R + R)
	_free([npc, world, ui])


func test_blocked_control_step_only_turns_and_returns_false() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	assert_eq(mover.facing, D)
	assert_false(npc.control_step(U), "(1,0) is a wall")
	assert_eq(mover.cell, A, "did not move")
	assert_eq(mover.facing, U, "only turned")
	assert_false(mover.is_moving())
	_free([npc, world, ui])


func test_control_step_while_mid_step_returns_false() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	assert_true(npc.control_step(R))
	assert_true(mover.is_moving())
	assert_false(npc.control_step(D), "mid-step")
	assert_eq(mover.cell, A + R, "unchanged")
	assert_eq(mover.facing, R, "facing unchanged")
	await _settle(npc)
	_free([npc, world, ui])


func test_control_face_turns_in_place_and_is_ignored_mid_step() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	npc.control_face(L)
	assert_eq(mover.facing, L)
	assert_eq(mover.cell, A, "no grid move")
	assert_true(npc.control_step(R))
	npc.control_face(U)
	assert_eq(mover.facing, R, "ignored mid-step")
	await _settle(npc)
	npc.control_face(U)
	assert_eq(mover.facing, U)
	npc.control_face(Vector2i(1, 1))  # not a unit direction
	assert_eq(mover.facing, U, "a non-unit direction is ignored")
	_free([npc, world, ui])


func test_control_step_with_a_non_unit_direction_does_nothing() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	assert_false(npc.control_step(Vector2i(1, 1)))
	assert_false(npc.control_step(Vector2i.ZERO))
	assert_eq(npc.get_mover().cell, A)
	assert_eq(npc.get_mover().facing, D)
	_free([npc, world, ui])


func test_control_step_and_face_do_nothing_when_not_controlled() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var mover: GridMover = npc.get_mover()
	assert_false(npc.control_step(R))
	npc.control_face(L)
	assert_eq(mover.cell, A)
	assert_eq(mover.facing, D)
	assert_false(mover.is_moving())
	# After a release too.
	assert_true(npc.take_control())
	npc.release_control()
	assert_false(npc.control_step(R))
	npc.control_face(L)
	assert_eq(mover.cell, A)
	assert_eq(mover.facing, D)
	_free([npc, world, ui])


# --- release_control ---------------------------------------------------------------------------

func test_release_resumes_through_returning_and_walks_on() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	await _arrive(npc)
	assert_true(npc.take_control())
	npc.tick(DT)
	assert_eq(npc.get_state(), NpcRoutine.State.INTERACTING)
	npc.release_control()
	assert_false(npc.is_controlled())
	npc.release_control()  # idempotent
	assert_false(npc.is_controlled())
	npc.tick(DT)  # interacting turns false
	assert_eq(npc.get_state(), NpcRoutine.State.RETURNING_TO_ROUTINE)
	var mover: GridMover = npc.get_mover()
	# She leaves waypoint a for c on her own again.
	assert_true(await _tick_until(npc, func() -> bool: return mover.cell != A), "walks again")
	assert_true(await _tick_until(npc, func() -> bool: return mover.cell == Vector2i(8, 1)),
			"reaches waypoint c")
	_free([npc, world, ui])


func test_release_after_being_stepped_off_her_waypoint_walks_back() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	await _arrive(npc)
	assert_true(npc.take_control())
	var mover: GridMover = npc.get_mover()
	for dir: Vector2i in [R, R, D]:
		assert_true(npc.control_step(dir))
		await _settle(npc)
		npc.tick(DT)  # the encounter keeps ticking her while it steps her
	assert_eq(npc.get_state(), NpcRoutine.State.INTERACTING)
	assert_eq(mover.cell, Vector2i(3, 2))
	npc.release_control()
	npc.tick(DT)
	assert_eq(npc.get_state(), NpcRoutine.State.RETURNING_TO_ROUTINE)
	# A fresh leg back to the waypoint she was dwelling on: each step ends nearer to it.
	var routine: NpcRoutine = npc.get_routine()
	var start_distance: int = WorldGrid.manhattan(mover.cell, A)
	var closest: Array[int] = [start_distance]  # an Array: lambdas capture ints by value
	var came_back: bool = await _tick_until(npc, func() -> bool:
			closest[0] = mini(closest[0], WorldGrid.manhattan(mover.cell, A))
			return mover.cell == A)
	assert_true(came_back, "she is back on waypoint a")
	assert_true(closest[0] < start_distance, "she walked toward the waypoint")
	assert_false(routine.has_replanned(), "no blocked re-plan was needed")
	_free([npc, world, ui])


func test_release_calls_start_cooldown_only_when_the_routine_has_it() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	# A routine with the method: set up like place_on() does, then assigned (routine is public).
	var stub: CooldownRoutine = CooldownRoutine.new()
	var def: Dictionary = _def()
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(stub.setup(route["waypoints"], def["routine"], world.call("get_grid"),
			NpcActor.reserved_cells(world), 0, "Hi!"))
	npc.routine = stub
	assert_true(npc.take_control())
	assert_eq(stub.cooldown_calls, 0, "not on take")
	npc.release_control()
	assert_eq(stub.cooldown_calls, 1, "once on release")
	npc.release_control()
	assert_eq(stub.cooldown_calls, 1, "a second release does nothing")
	# The real routine: release works whether or not it has start_cooldown yet.
	var real: NpcActor = _npc(world, ui, Vector2i(5, 5))
	assert_true(real.take_control())
	var has_it: bool = real.get_routine().has_method("start_cooldown")
	real.release_control()
	assert_false(real.is_controlled())
	if has_it:
		assert_true(real.get_routine().is_on_cooldown(), "the real start_cooldown ran")
	_free([real, npc, world, ui])


# --- Freed and tree-exited ---------------------------------------------------------------------

func test_freed_while_controlled_does_not_error() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	npc.tick(DT)
	npc.free()
	assert_false(is_instance_valid(npc))
	var grid: WorldGrid = world.call("get_grid")
	assert_eq(grid.get_occupant(A), null, "she vacated the grid")
	_free([world, ui])


func test_tree_exit_keeps_control_and_ticking_does_not_error() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control())
	var actors: Node = world.get_node("Actors")
	actors.remove_child(npc)
	assert_true(npc.is_controlled(), "leaving the tree does not release control")
	npc.tick(DT)  # off the grid: does nothing
	assert_false(npc.control_step(R), "off the grid")
	npc.control_face(L)
	actors.add_child(npc)
	assert_true(npc.is_controlled(), "still controlled after re-entering")
	npc.release_control()
	assert_false(npc.is_controlled())
	_free([npc, world, ui])
