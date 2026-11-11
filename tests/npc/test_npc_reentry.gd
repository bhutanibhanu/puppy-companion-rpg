## npc-m1 T6: re-entry re-placement (OQ-D13, D-038). An NPC whose world leaves the tree is off
## the grid (GridMover releases); when it comes back it re-registers SYNCHRONOUSLY at its last
## cell when that is free (QA fix F1), or DEFERRED at the nearest free cell when it is taken,
## keeping its routine. Covers detach / reattach (also mid-step; both on the grid with zero frames
## awaited), a taken cell (deferred, exact deterministic cell), no free cell (error, stays off),
## first entry and another world (no re-registration), a real fresh-SceneRouter rollback
## (fixture registry tests/fixtures/npc/reentry_scenes.json, scene b claims its spawn on _ready;
## the NPC is on the grid the moment go_to returns false), the pure nearest_free_cell search,
## and vacate on free (also a pending deferred re-entry dropped).
## NPCs have auto_tick = false and fast steps; the test ticks by DT and waits (budgeted) for each
## step. A FRESH ui.gd is injected into every NPC (its Interactable). The router test uses a
## fresh SceneRouter with a tiny fade and its own world parent, and restores GameState.
## Everything created is freed.
extends "res://tests/test_case.gd"

const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

const REGISTRY: String = "res://tests/fixtures/npc/reentry_scenes.json"
const NO_CELL: Vector2i = WorldGrid.NO_CELL
const STEP: float = 0.02
const FADE: float = 0.01
const DT: float = 0.25
const WAIT_MS: int = 3000
const MAX_TICKS: int = 300
const D: Vector2i = Vector2i.DOWN
const R: Vector2i = Vector2i.RIGHT
## contract_map.json cells.
const A: Vector2i = Vector2i(1, 1)  # waypoint:a
const C: Vector2i = Vector2i(8, 1)  # waypoint:c
const SE: Vector2i = Vector2i(8, 5)  # waypoint:se
const SW: Vector2i = Vector2i(1, 5)  # waypoint:sw
const DOOR: Vector2i = Vector2i(6, 3)
const SPAWN: Vector2i = Vector2i(7, 4)  # spawn:test, the router's spawn in scene a
## After two ticks from A toward C the NPC stands here.
const MID: Vector2i = Vector2i(3, 1)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestNpcReentryUI"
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
		"id": "tester", "name": "Tess", "scene": "a", "color": "#336699",
		"lines": ["Hello."], "notice_bubble": "Hi!",
		"route": [
			{"marker": "waypoint:a", "wait_s": 0.5, "activity": "stand", "face": "down"},
			{"marker": "waypoint:c", "wait_s": 0.5},
			{"marker": "waypoint:se"},
			{"marker": "waypoint:sw"},
		],
		"routine": {"notice_radius": 1, "blocked_retry_s": 0.25, "blocked_retries": 2},
	}
	var db: NpcDB = NpcDB.from_data(data, "<test_npc_reentry>")
	assert_eq(db.get_errors(), PackedStringArray(), "the test def loads")
	return db.get_def("tester")


## A configured NPC (manual ticks, fast steps, `ui` injected), not yet in the tree or placed.
func _new_npc(world: Node, ui: Node, start_index: int = 1) -> NpcActor:
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	npc.get_mover().step_time = STEP
	npc.ui = ui
	var def: Dictionary = _def()
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "route resolves")
	npc.configure(def, route["waypoints"], NpcActor.reserved_cells(world), start_index)
	return npc


## A configured NPC under `world`'s Actors, placed on `cell`.
func _npc(world: Node, ui: Node, cell: Vector2i = A, start_index: int = 1) -> NpcActor:
	var npc: NpcActor = _new_npc(world, ui, start_index)
	world.get_node("Actors").add_child(npc)
	assert_true(npc.place_on(world.call("get_grid"), cell), "npc placed on %s" % [cell])
	return npc


## A bare actor (Node2D + GridMover) under `parent`, set up on `grid` at `cell`.
func _actor(parent: Node, grid: WorldGrid, cell: Vector2i, actor_name: String = "Actor") -> Node2D:
	var actor := Node2D.new()
	actor.name = actor_name
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	actor.add_child(mover)
	parent.add_child(actor)
	assert_true(mover.setup(grid, cell), "%s set up at %s" % [actor_name, cell])
	return actor


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Ticks `npc` once by DT and waits (budgeted) for a step it started.
func _tick(npc: NpcActor) -> void:
	npc.tick(DT)
	var mover: GridMover = npc.get_mover()
	if mover.is_moving():
		assert_true(await _wait_until(func() -> bool: return not mover.is_moving()), "npc step finished in time")


## Ticks until `cond` holds, at most MAX_TICKS; `each` runs after every tick. Returns `cond`.
func _tick_until(npc: NpcActor, cond: Callable, each: Callable = Callable()) -> bool:
	for i: int in MAX_TICKS:
		if cond.call():
			return true
		var before: Vector2i = npc.get_mover().cell
		await _tick(npc)
		assert_true(WorldGrid.manhattan(before, npc.get_mover().cell) <= 1, "one cell per tick")
		if each.is_valid():
			each.call()
	return cond.call()


## Runs router.go_to with a time budget. Returns its result (false on timeout, plus a failure).
## `probe` (optional) runs in the same synchronous continuation, right after go_to returns and
## before any further frame or deferred-call flush; its return value goes to `probed["value"]`.
func _go(router: SceneRouterScript, scene_id: String, spawn_id: String,
		probe: Callable = Callable(), probed: Dictionary = {}) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		if probe.is_valid():
			probed["value"] = probe.call()
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]),
			"go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


# --- nearest_free_cell (pure) ------------------------------------------------------------------

func test_nearest_free_cell_is_deterministic_and_skips_walls_actors_and_avoid() -> void:
	var world: Node2D = FixtureWorld.instantiate()
	var grid: WorldGrid = world.call("get_grid")
	var me := Node.new()
	var other := Node.new()
	var third := Node.new()
	assert_eq(NpcActor.nearest_free_cell(grid, MID), MID, "a free cell is its own answer")
	assert_true(grid.occupy(other, MID))
	# Up from (3, 1) is the wall row; down (3, 2) comes next in neighbors4 order.
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [], me), Vector2i(3, 2))
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [Vector2i(3, 2)], me), Vector2i(2, 1),
			"an avoided cell is skipped: left is next")
	assert_true(grid.occupy(third, Vector2i(3, 2)))
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [Vector2i(2, 1)], me), Vector2i(4, 1),
			"occupied and avoided neighbours are skipped: right")
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [], other), MID, "its own cell is free for its occupant")
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [Vector2i(2, 1), Vector2i(4, 1)], me, 1), NO_CELL,
			"nothing within max_steps")
	# Two steps out, BFS order: level 1 is (3, 2), (2, 1), (4, 1); (3, 2)'s first new free
	# neighbour is (3, 3), below it.
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [Vector2i(2, 1), Vector2i(4, 1)], me, 2), Vector2i(3, 3),
			"two steps out: the first found in BFS order")
	assert_eq(NpcActor.nearest_free_cell(null, MID), NO_CELL)
	assert_eq(NpcActor.nearest_free_cell(grid, Vector2i(-1, -1)), NO_CELL, "out of bounds")
	# Two identical searches agree.
	assert_eq(NpcActor.nearest_free_cell(grid, MID, [], me), NpcActor.nearest_free_cell(grid, MID, [], me))
	_free([world, me, other, third])


# --- Detach / reattach -------------------------------------------------------------------------

func test_detach_and_reattach_puts_it_back_at_its_last_cell_and_the_routine_continues() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var npc: NpcActor = _npc(world, ui, A, 1)
	await _tick(npc)
	await _tick(npc)
	assert_eq(npc.get_mover().cell, MID, "walked two cells toward C")
	var facing: Vector2i = npc.get_mover().facing
	var state: int = npc.get_state()
	_tree().root.remove_child(world)
	assert_false(npc.is_placed(), "detached: off the grid")
	assert_false(grid.has_actor(npc))
	assert_eq(npc.get_last_cell(), MID)
	assert_eq(npc.get_last_facing(), facing)
	assert_eq(npc.get_grid(), grid, "the grid is remembered")
	npc.tick(DT)
	assert_false(npc.is_placed(), "tick does nothing off the grid")
	_tree().root.add_child(world)
	# Its last cell is free: back on the grid inside add_child, zero frames awaited.
	assert_false(npc.is_reentry_pending(), "the synchronous path: nothing deferred")
	assert_true(npc.is_placed(), "synchronously on entering the tree")
	assert_true(grid.has_actor(npc))
	assert_eq(grid.get_cell(npc), MID, "at its last cell")
	assert_eq(npc.get_mover().get_grid(), grid)
	assert_eq(npc.get_mover().cell, MID)
	assert_eq(npc.get_mover().facing, facing, "same facing")
	assert_eq(npc.position, WorldGrid.cell_to_world(MID))
	assert_eq(npc.get_state(), state, "the routine was kept")
	assert_eq(npc.get_routine().get_waypoint_index(), 1)
	assert_eq(npc.get_interactable().get_cells(), [MID] as Array[Vector2i])
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C), "continues to C")
	assert_eq(npc.get_reentry_errors(), PackedStringArray())
	_free([world, ui])


func test_detach_mid_step_comes_back_on_the_step_target() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var npc: NpcActor = _npc(world, ui, A, 1)
	npc.tick(DT)  # starts A -> (2, 1)
	assert_true(npc.get_mover().is_moving())
	_tree().root.remove_child(world)
	assert_false(npc.get_mover().is_moving(), "the step tween was cancelled")
	assert_eq(npc.get_last_cell(), Vector2i(2, 1), "the last cell is the step's target")
	_tree().root.add_child(world)
	# The target is free: synchronous, zero frames awaited.
	assert_false(npc.is_reentry_pending(), "the synchronous path: nothing deferred")
	assert_true(npc.is_placed(), "back on the grid inside add_child")
	assert_eq(grid.get_cell(npc), Vector2i(2, 1), "on the cell the step had reserved")
	assert_eq(npc.position, WorldGrid.cell_to_world(Vector2i(2, 1)), "snapped onto it")
	assert_false(npc.get_mover().is_moving(), "a snap, not a step")
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C), "continues to C")
	_free([world, ui])


func test_reattach_with_its_cell_taken_uses_the_nearest_free_cell() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var npc: NpcActor = _npc(world, ui, A, 1)
	await _tick(npc)
	await _tick(npc)
	assert_eq(npc.get_mover().cell, MID)
	_tree().root.remove_child(world)
	var taker: Node2D = _actor(_tree().root, grid, MID, "Taker")  # claims the cell meanwhile
	_tree().root.add_child(world)
	# Its last cell is taken: the deferred path, nothing on the grid until the call runs.
	assert_true(npc.is_reentry_pending(), "re-registration is deferred")
	assert_false(npc.is_placed(), "not synchronously on entering the tree")
	assert_false(grid.has_actor(npc))
	assert_true(await _wait_until(func() -> bool: return npc.is_placed()), "back on the grid in time")
	assert_false(npc.is_reentry_pending())
	# neighbors4 from (3, 1): up (3, 0) is wall, down (3, 2) is free.
	assert_eq(grid.get_cell(npc), Vector2i(3, 2), "the deterministic nearest free cell")
	assert_eq(npc.get_last_cell(), Vector2i(3, 2))
	assert_eq(grid.get_cell(taker), MID, "the taker keeps its cell")
	var shared: Array[String] = []
	var check := func() -> void:
		if grid.get_cell(npc) == grid.get_cell(taker) or grid.get_occupant(MID) != taker:
			shared.append(str(npc.get_mover().cell))
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C, check),
			"re-plans from the new cell and reaches C")
	assert_eq(shared, [] as Array[String], "never shares a cell, never moves the taker")
	_free([world, taker, ui])


func test_reattach_with_no_free_cell_reports_and_stays_off_the_grid() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var npc: NpcActor = _npc(world, ui, A, 1)
	_tree().root.remove_child(world)
	var fillers: Array = []
	var bounds: Rect2i = grid.get_bounds()
	for y: int in range(bounds.position.y, bounds.end.y):
		for x: int in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if not grid.is_blocked(cell):
				var filler := Node.new()
				assert_true(grid.occupy(filler, cell))
				fillers.append(filler)
	_tree().root.add_child(world)
	assert_true(await _wait_until(func() -> bool: return not npc.is_reentry_pending()), "re-entry ran")
	await _frames(2)
	assert_false(npc.is_placed(), "stays off the grid")
	assert_false(grid.has_actor(npc))
	assert_eq(npc.get_reentry_errors().size(), 1, "one error")
	if npc.get_reentry_errors().size() == 1:
		assert_has(npc.get_reentry_errors()[0], "tester")
	var pos: Vector2 = npc.position
	npc.tick(DT)
	assert_false(npc.is_placed(), "tick does nothing")
	assert_eq(npc.position, pos)
	for filler: Variant in fillers:
		grid.vacate(filler)
		(filler as Node).free()
	_free([world, ui])


func test_first_entry_and_another_world_do_not_re_register() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var other: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	# A fresh NPC entering the tree for the first time: nothing to restore.
	var fresh: NpcActor = _new_npc(world, ui)
	world.get_node("Actors").add_child(fresh)
	assert_false(fresh.is_reentry_pending(), "never placed: no re-entry")
	await _frames(3)
	assert_false(fresh.is_placed())
	# Placed before entering the tree: stays where place_on put it.
	var early: NpcActor = _new_npc(world, ui)
	assert_true(early.place_on(grid, SW))
	world.get_node("Actors").add_child(early)
	await _frames(3)
	assert_eq(grid.get_cell(early), SW, "placed before entry: unchanged")
	# Moved into another world: not its world, so it stays off both grids.
	var mover_npc: NpcActor = _npc(world, ui, A, 1)
	world.get_node("Actors").remove_child(mover_npc)
	other.get_node("Actors").add_child(mover_npc)
	await _frames(3)
	assert_false(mover_npc.is_placed(), "another world: no re-registration")
	assert_false(grid.has_actor(mover_npc))
	assert_false((other.call("get_grid") as WorldGrid).has_actor(mover_npc))
	assert_eq(mover_npc.get_reentry_errors(), PackedStringArray(), "not an error either")
	_free([world, other, ui])


# --- Real router rollback ----------------------------------------------------------------------

func test_router_rollback_brings_the_npc_back_on_the_old_grid() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	assert_true(router.load_registry(REGISTRY), "fixture registry loads")
	assert_eq(router.get_errors(), PackedStringArray())
	var host := Node2D.new()
	host.name = "TestNpcReentryHost"
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: Node2D = PlayerScene.instantiate()
	player.call("get_mover").step_time = STEP
	router.set_player(player)
	assert_true(await _go(router, "a", "test"), "entered scene a")
	var world_a: Node = router.get_world()
	var grid: WorldGrid = world_a.call("get_grid")
	var player_mover: GridMover = player.call("get_mover")
	assert_eq(player_mover.cell, SPAWN)
	var npc: NpcActor = _npc(world_a, ui, A, 1)
	npc.watch(player_mover)
	await _tick(npc)
	await _tick(npc)
	assert_eq(npc.get_mover().cell, MID)
	# Snapshot taken the moment go_to returns false, before any frame or deferred flush.
	var probed: Dictionary = {}
	var probe := func() -> Dictionary:
		return {
			"world_is_a": router.get_world() == world_a,
			"npc_grid_is_a": npc.get_mover().get_grid() == grid,
			"npc_on_grid": grid.has_actor(npc),
			"npc_cell": grid.get_cell(npc) if grid.has_actor(npc) else NO_CELL,
			"pending": npc.is_reentry_pending(),
			"player_cell": grid.get_cell(player) if grid.has_actor(player) else NO_CELL,
			"locked": GameState.is_input_locked(),
			"transitioning": router.is_transitioning(),
		}
	var ok: bool = await _go(router, "b", "test", probe, probed)
	assert_false(ok, "scene b's claimed spawn rolls the transition back")
	assert_true(probed.has("value"), "the probe ran right after go_to returned")
	var now: Dictionary = probed.get("value", {})
	assert_eq(now.get("world_is_a"), true, "at return: back in scene a")
	assert_eq(now.get("npc_grid_is_a"), true, "at return: the NPC is on scene a's grid")
	assert_eq(now.get("npc_on_grid"), true, "at return: registered on the grid")
	assert_eq(now.get("npc_cell"), MID, "at return: at its last cell")
	assert_eq(now.get("pending"), false, "at return: nothing deferred")
	assert_eq(now.get("player_cell"), SPAWN, "at return: the player is back on its cell")
	assert_true(now.get("npc_cell") != now.get("player_cell"), "at return: distinct cells")
	assert_eq(now.get("locked"), false, "at return: the input lock is popped")
	assert_eq(now.get("transitioning"), false, "at return: the transition is over")
	assert_true(router.get_world() == world_a, "back in scene a")
	assert_true(npc.is_placed(), "the NPC is on the grid")
	assert_eq(npc.get_mover().get_grid(), grid, "on scene a's grid")
	assert_eq(grid.get_cell(npc), MID, "at its last cell")
	assert_eq(player_mover.get_grid(), grid)
	assert_eq(player_mover.cell, SPAWN, "the player is at its old cell")
	assert_eq(grid.get_cell(player), SPAWN)
	assert_true(grid.get_cell(npc) != grid.get_cell(player), "distinct cells")
	assert_eq(npc.get_reentry_errors(), PackedStringArray())
	assert_false(GameState.is_input_locked(), "the transition lock was popped")
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C), "the routine still runs")
	host.queue_free()
	router.queue_free()
	await _tree().process_frame
	_free([ui])
	GameState.new_game()
	GameState.from_dict(saved)


# --- Freed means vacated -----------------------------------------------------------------------

func test_freeing_the_npc_vacates_its_cell() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var npc: NpcActor = _npc(world, ui, A, 1)
	await _tick(npc)
	var cell: Vector2i = npc.get_mover().cell
	assert_eq(grid.get_occupant(cell), npc)
	npc.free()
	assert_eq(grid.get_occupant(cell), null, "free(): its cell is empty")
	var queued: NpcActor = _npc(world, ui, SW, 3)
	var queued_id: int = queued.get_instance_id()  # a lambda must not capture the freed node
	queued.queue_free()
	assert_true(await _wait_until(func() -> bool: return not is_instance_id_valid(queued_id)), "queue_free ran")
	assert_eq(grid.get_occupant(SW), null, "queue_free(): its cell is empty")
	# Freed while a re-entry is still pending (its cell was taken, so it is deferred): the
	# deferred call is dropped, nothing re-registers.
	var pending: NpcActor = _npc(world, ui, SE, 2)
	_tree().root.remove_child(world)
	var blocker := Node.new()
	assert_true(grid.occupy(blocker, SE), "SE taken while detached")
	var would: Vector2i = NpcActor.nearest_free_cell(grid, SE, pending.get_avoid(), pending)
	assert_true(would != NO_CELL and would != SE, "a nearest free cell exists")
	_tree().root.add_child(world)
	assert_true(pending.is_reentry_pending())
	assert_false(pending.is_placed())
	pending.free()
	await _frames(3)
	assert_eq(grid.get_occupant(SE), blocker, "the blocker keeps SE")
	assert_eq(grid.get_occupant(would), null, "freed before re-registering: the nearest cell is still empty")
	assert_eq(grid.get_occupant(A), null)
	grid.vacate(blocker)
	_free([world, blocker, ui])
