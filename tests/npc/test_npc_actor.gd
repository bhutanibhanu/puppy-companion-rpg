## npc-m1 T5: NpcActor + npc.tscn. Scene shape, configure (color, Interactable ids / speaker /
## lines, ui), reserved_cells, place_on validation, watch, manual ticking and determinism, the
## walk-through (every waypoint, one cell per position change), a blocker (wait, re-plan, the
## blocker never moves), talks that stop the NPC for the whole dialogue (mid-route mid-step, and
## during the cooldown after a notice) and resume, the proximity notice (stop, face, one bubble,
## no input lock), and the Interactable's cells following the moving NPC.
## World: tests/fixtures/npc/fixture_world.tscn on contract_map.json (waypoint:a (1,1),
## waypoint:c (8,1), waypoint:se (8,5), waypoint:sw (1,5), door:test (6,3), spawn:test (7,4)),
## so every waypoint names a marker (the marker contract has no cell fallback). The player is a
## bare Node2D + GridMover actor (never reads input). Every NPC has auto_tick = false; the test
## ticks it by DT and waits (with a time budget) for each GridMover step to finish before the
## next tick, so routine time is deterministic. A FRESH ui.gd (SpyUI, which counts bubble calls)
## is injected into every NPC, so its Interactable never uses the UI autoload. Tests that open a
## dialogue save and restore GameState. Everything created is freed.
extends "res://tests/test_case.gd"

const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")

const NO_CELL: Vector2i = WorldGrid.NO_CELL
const STEP: float = 0.02
const DT: float = 0.25
const WAIT_MS: int = 2000
const MAX_TICKS: int = 300
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
## contract_map.json cells.
const A: Vector2i = Vector2i(1, 1)  # waypoint:a
const C: Vector2i = Vector2i(8, 1)  # waypoint:c
const SE: Vector2i = Vector2i(8, 5)  # waypoint:se
const SW: Vector2i = Vector2i(1, 5)  # waypoint:sw
const WALL: Vector2i = Vector2i(2, 2)
const DOOR: Vector2i = Vector2i(6, 3)
const SPAWN: Vector2i = Vector2i(7, 4)
const LINES: Array[String] = ["Line one.", "Line two."]
const BUBBLE: String = "Hi!"


## A fresh UI facade that records every bubble() call.
class SpyUI extends "res://scripts/core/ui.gd":
	var bubbles: Array = []

	func bubble(node: Node2D, text: String, secs: float = 2.0) -> void:
		bubbles.append([node, text])
		super(node, text, secs)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> SpyUI:
	var ui: SpyUI = SpyUI.new()
	ui.name = "TestNpcUI"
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


## The test NPC's normalized def (through NpcDB, like real data). `routine` overrides keys.
func _def(routine: Dictionary = {}) -> Dictionary:
	var settings: Dictionary = {"notice_radius": 1, "notice_max_s": 2.0, "cooldown_s": 3.0,
			"resume_delay_s": 0.25, "blocked_retry_s": 0.25, "blocked_retries": 2}
	settings.merge(routine, true)
	var data: Dictionary = {
		"id": "tester", "name": "Tess", "scene": "npc_fixture", "color": "#336699",
		"dialogue_id": "npc.tester", "lines": LINES, "notice_bubble": BUBBLE,
		"route": [
			{"marker": "waypoint:a", "wait_s": 0.5, "activity": "stand", "face": "down"},
			{"marker": "waypoint:c", "wait_s": 0.5, "activity": "look_around"},
			{"marker": "waypoint:se"},
			{"marker": "waypoint:sw", "wait_s": 0.25},
		],
		"routine": settings,
	}
	var db: NpcDB = NpcDB.from_data(data, "<test_npc_actor>")
	assert_eq(db.get_errors(), PackedStringArray(), "the test def loads")
	return db.get_def("tester")


## An NPC (manual ticks, fast steps, `ui` injected) configured with `def`'s route resolved on
## `world`, under its Actors, placed on `cell`.
func _npc(world: Node, ui: Node, def: Dictionary, cell: Vector2i = A, start_index: int = 0,
		facing: Vector2i = D, fast_steps: bool = true) -> NpcActor:
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	npc.ui = ui
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "route resolves")
	npc.configure(def, route["waypoints"], NpcActor.reserved_cells(world), start_index)
	if fast_steps:  # after configure(), which applies the def's own pace (T9)
		npc.get_mover().step_time = STEP
	world.get_node("Actors").add_child(npc)
	assert_true(npc.place_on(world.call("get_grid"), cell, facing), "npc placed on %s" % [cell])
	return npc


## A bare actor (Node2D + GridMover) under the world's Actors, set up on its grid.
func _actor(world: Node, cell: Vector2i, facing: Vector2i = D, actor_name: String = "Actor") -> Node2D:
	var actor := Node2D.new()
	actor.name = actor_name
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	actor.add_child(mover)
	world.get_node("Actors").add_child(actor)
	assert_true(mover.setup(world.call("get_grid"), cell, facing), "%s set up at %s" % [actor_name, cell])
	return actor


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


## Waits (frames) until `cond` is true or WAIT_MS passes; runs `each_frame` every frame.
func _wait_until(cond: Callable, each_frame: Callable = Callable()) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		if each_frame.is_valid():
			each_frame.call()
	return cond.call()


func _sample(npc: NpcActor, samples: Array) -> void:
	samples.append([npc.get_mover().cell, npc.position])


## Ticks `npc` once by DT and, when that started a step, waits (budget) for it to finish.
## Records [cell, position] after the tick and on every frame of the step.
func _tick(npc: NpcActor, samples: Array = []) -> void:
	npc.tick(DT)
	_sample(npc, samples)
	var mover: GridMover = npc.get_mover()
	if mover.is_moving():
		assert_true(await _wait_until(func() -> bool: return not mover.is_moving(),
				func() -> void: _sample(npc, samples)), "npc step finished in time")
		_sample(npc, samples)


## Ticks until `cond` holds (checked after each settled tick), at most MAX_TICKS. Returns it.
func _tick_until(npc: NpcActor, cond: Callable, samples: Array = []) -> bool:
	for i: int in MAX_TICKS:
		if cond.call():
			return true
		await _tick(npc, samples)
	return cond.call()


## Problems in [cell, position] samples: a cell change of more than one cell (Manhattan), or a
## position jump of more than one cell's pixels between consecutive samples.
func _jump_problems(samples: Array) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(1, samples.size()):
		var a: Array = samples[i - 1]
		var b: Array = samples[i]
		if WorldGrid.manhattan(a[0], b[0]) > 1:
			out.append("cell %s -> %s" % [a[0], b[0]])
		if (a[1] as Vector2).distance_to(b[1]) > float(WorldGrid.TILE_SIZE) + 0.01:
			out.append("position %s -> %s" % [a[1], b[1]])
	return out


func _state_name(npc: NpcActor) -> String:
	return NpcRoutine.state_name(npc.get_state())


## The player's E press, as player_controller does it: the Interactable on the faced cell, sent
## through Events.interaction_requested. Returns the target (null if nothing is there).
func _press_e(world: Node, player: Node2D) -> Node:
	var mover: GridMover = _mover(player)
	var target: Node = Interactable.find_at(world, mover.cell + mover.facing)
	if target != null:
		Events.interaction_requested.emit(target)
	return target


## Dismisses every open line of `ui` (budgeted), then waits until `it` is no longer busy.
func _finish_dialogue(ui: UIScript, it: Interactable) -> void:
	for i: int in 10:
		if not ui.is_dialogue_open():
			break
		ui.advance()
	assert_true(await _wait_until(func() -> bool: return not it.is_busy() and not ui.is_dialogue_open()),
			"dialogue closed and the Interactable is idle")


func _restore_game_state(saved: Dictionary) -> void:
	GameState.new_game()
	GameState.from_dict(saved)


# --- Scene and configure -----------------------------------------------------------------------

func test_scene_shape_matches_the_player_footprint() -> void:
	var npc: NpcActor = NpcScene.instantiate()
	var player: Node2D = PlayerScene.instantiate()
	assert_eq(npc.name, &"Npc")
	assert_eq(npc.get_script(), NpcActor)
	assert_true(npc.auto_tick, "auto_tick defaults to true")
	assert_eq(npc.get_mover().get_script(), GridMover)
	assert_eq(npc.get_mover().step_time, 0.15, "default step time")
	assert_eq(npc.get_interactable().get_script(), Interactable)
	assert_true(npc.get_interactable().follow_owner_cell, "Interactable follows the NPC's cell")
	assert_true(npc.get_node("FacingIndicator") is ColorRect)
	var body: ColorRect = npc.get_body()
	var player_body: ColorRect = player.get_node("Body") as ColorRect
	assert_eq(body.position, player_body.position, "Body offset as the player's")
	assert_eq(body.size, player_body.size, "Body footprint as the player's (16x32)")
	assert_eq(body.size, Vector2(16, 32))
	assert_eq(body.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(npc.get_npc_id(), "", "unconfigured")
	assert_false(npc.is_configured())
	assert_false(npc.is_placed())
	npc.free()
	player.free()


func test_configure_sets_color_interactable_ids_lines_and_ui() -> void:
	var ui: SpyUI = _ui()
	var other_ui: SpyUI = _ui()
	var def: Dictionary = _def()
	var npc: NpcActor = NpcScene.instantiate()
	npc.ui = ui
	npc.configure(def, [] as Array[Dictionary])  # before entering the tree
	var it: Interactable = npc.get_interactable()
	assert_true(npc.is_configured())
	assert_eq(npc.get_npc_id(), "tester")
	assert_eq(npc.get_body().color, Color.html("#336699"), "body color from def.color")
	assert_eq(it.interaction_id, "npc.tester")
	assert_eq(it.dialogue_id, "npc.tester")
	assert_eq(it.speaker, "Tess")
	assert_eq(it.lines, PackedStringArray(LINES))
	assert_eq(it.ui, ui, "configure passes ui to the Interactable")
	npc.ui = other_ui
	assert_eq(it.ui, other_ui, "setting ui later also reaches the Interactable")
	# After entering the tree: configure again with another def.
	var world: Node2D = _world()
	world.get_node("Actors").add_child(npc)
	var def2: Dictionary = def.duplicate(true)
	def2["id"] = "other"
	def2["name"] = "Otto"
	def2["color"] = "#102030"
	def2["dialogue_id"] = ""
	def2["lines"] = ["Only line."] as Array[String]
	npc.configure(def2, [] as Array[Dictionary])
	assert_eq(npc.get_npc_id(), "other")
	assert_eq(npc.get_body().color, Color.html("#102030"))
	assert_eq(it.interaction_id, "npc.other")
	assert_eq(it.dialogue_id, "")
	assert_eq(it.speaker, "Otto")
	assert_eq(it.lines, PackedStringArray(["Only line."]))
	assert_eq(it.ui, other_ui)
	# A def without a valid color falls back to NpcDB.DEFAULT_COLOR.
	npc.configure({"id": "grey", "color": "not a color"}, [] as Array[Dictionary])
	assert_eq(npc.get_body().color, Color.html(NpcDB.DEFAULT_COLOR))
	assert_eq(it.interaction_id, "npc.grey")
	_free([world, ui, other_ui])


func test_reserved_cells_are_the_door_and_spawn_cells() -> void:
	var world: Node2D = FixtureWorld.instantiate()  # getters build the map without the tree
	assert_eq(NpcActor.reserved_cells(world), [DOOR, SPAWN] as Array[Vector2i])
	assert_eq(NpcActor.reserved_cells(null), [] as Array[Vector2i])
	var plain := Node.new()
	assert_eq(NpcActor.reserved_cells(plain), [] as Array[Vector2i], "no get_markers(): none")
	_free([world, plain])


func test_place_on_validates_and_changes_nothing_on_failure() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var blocker: Node2D = _actor(world, Vector2i(3, 3), D, "Blocker")
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	npc.ui = ui
	world.get_node("Actors").add_child(npc)
	var start_pos: Vector2 = npc.position
	assert_false(npc.place_on(grid, A), "not configured")
	var def: Dictionary = _def()
	var route: Dictionary = NpcDB.resolve_route(def, world)
	npc.configure(def, route["waypoints"], NpcActor.reserved_cells(world))
	assert_false(npc.place_on(null, A), "no grid")
	assert_false(npc.place_on(grid, WALL), "solid cell")
	assert_false(npc.place_on(grid, Vector2i(3, 3)), "occupied cell")
	assert_false(npc.place_on(grid, Vector2i(-1, 0)), "out of bounds")
	assert_false(npc.place_on(grid, A, Vector2i(1, 1)), "not a unit facing")
	assert_false(npc.is_placed(), "never registered")
	assert_false(grid.has_actor(npc))
	assert_eq(npc.position, start_pos, "nothing visible changed")
	assert_eq(npc.get_routine().get_waypoint_count(), 0, "routine not set up")
	assert_eq(_mover(blocker).cell, Vector2i(3, 3), "the occupant stays")
	assert_true(npc.place_on(grid, A, L))
	assert_true(npc.is_placed())
	assert_eq(grid.get_cell(npc), A)
	assert_eq(npc.position, WorldGrid.cell_to_world(A))
	assert_eq(npc.get_mover().facing, L)
	assert_eq(npc.get_routine().get_waypoint_count(), 4, "routine set up with the route")
	assert_eq(npc.get_routine().get_notice_bubble(), BUBBLE)
	assert_eq(npc.get_routine().get_routine()["notice_radius"], 1, "def.routine in use")
	assert_eq(npc.get_interactable().get_cells(), [A] as Array[Vector2i])
	assert_eq(npc.get_node("FacingIndicator").position + Vector2(2, 2), NpcActor.indicator_center(L),
			"indicator follows the facing")
	_free([world, ui])


# --- Ticking -----------------------------------------------------------------------------------

func test_auto_tick_false_waits_for_tick_and_auto_tick_true_runs_itself() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, _def(), A, 1)  # walks toward C at once
	for i: int in 5:
		await _tree().process_frame
	assert_eq(npc.get_mover().cell, A, "auto_tick off: no movement without tick()")
	assert_false(npc.get_mover().is_moving())
	assert_eq(_state_name(npc), "IDLE", "not ticked yet")
	npc.tick(DT)
	assert_eq(npc.get_mover().cell, Vector2i(2, 1), "one tick: one step toward C")
	assert_true(npc.get_mover().is_moving())
	assert_eq(_state_name(npc), "MOVING_TO_WAYPOINT")
	# auto_tick on: _process drives it.
	var auto: NpcActor = NpcScene.instantiate()
	auto.get_mover().step_time = STEP
	auto.ui = ui
	var def: Dictionary = _def()
	auto.configure(def, NpcDB.resolve_route(def, world)["waypoints"], NpcActor.reserved_cells(world), 3)
	world.get_node("Actors").add_child(auto)
	assert_true(auto.place_on(world.call("get_grid"), SE))
	assert_true(await _wait_until(func() -> bool: return auto.get_mover().cell != SE),
			"auto_tick moves it on its own")
	_free([world, ui])


func test_same_ticks_give_the_same_run() -> void:
	var runs: Array = []
	for r: int in 2:
		var ui: SpyUI = _ui()
		var world: Node2D = _world()
		var npc: NpcActor = _npc(world, ui, _def(), A, 0)
		var trace: Array = []
		for i: int in 60:
			await _tick(npc)
			trace.append([npc.get_mover().cell, npc.get_mover().facing, npc.get_state(),
					npc.get_routine().get_waypoint_index()])
		runs.append(trace)
		_free([world, ui])
	assert_eq(runs[0], runs[1], "deterministic")


func test_walks_the_whole_route_one_cell_at_a_time() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var npc: NpcActor = _npc(world, ui, _def(), A, 0)
	var samples: Array = []
	_sample(npc, samples)
	var arrivals: Array[Vector2i] = []  # distinct consecutive dwell cells
	var mismatches: Array[String] = []
	var reserved_hits: Array[Vector2i] = []
	var expected: Array[Vector2i] = [A, C, SE, SW, A]
	for i: int in MAX_TICKS:
		await _tick(npc, samples)
		var mover: GridMover = npc.get_mover()
		var here: Array[Vector2i] = [mover.cell]
		if npc.get_interactable().get_cells() != here or grid.get_cell(npc) != mover.cell:
			mismatches.append("tick %d at %s" % [i, mover.cell])
		if mover.cell in [DOOR, SPAWN]:
			reserved_hits.append(mover.cell)
		if npc.get_routine().get_phase() == NpcRoutine.Phase.DWELL \
				and (arrivals.is_empty() or arrivals.back() != mover.cell):
			arrivals.append(mover.cell)
		if arrivals.size() >= expected.size():
			break
	assert_eq(arrivals, expected, "visits every waypoint in order and loops back")
	assert_eq(_jump_problems(samples), [] as Array[String], "every change is one cell, no teleport")
	assert_eq(mismatches, [] as Array[String], "Interactable and grid follow the mover")
	assert_eq(reserved_hits, [] as Array[Vector2i], "never on a door or spawn cell")
	assert_true(samples.size() > 40, "tween frames were sampled too")
	assert_eq(ui.bubbles.size(), 0, "no player, no bubble")
	_free([world, ui])


func test_watch_feeds_the_players_live_cell() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var other_world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, _def(), SW, 3)
	var player: Node2D = _actor(world, Vector2i(5, 5), R, "Player")
	assert_eq(npc.get_player_cell(), NO_CELL, "not watching")
	npc.watch(_mover(player))
	assert_eq(npc.get_watched(), _mover(player))
	assert_eq(npc.get_player_cell(), Vector2i(5, 5))
	assert_true(_mover(player).try_step(U))
	assert_eq(npc.get_player_cell(), Vector2i(5, 4), "live: the step target at once")
	assert_true(await _wait_until(func() -> bool: return not _mover(player).is_moving()), "player step done")
	assert_eq(npc.get_player_cell(), Vector2i(5, 4))
	# The routine sees it: walking the player next to the NPC makes it notice.
	assert_true(_mover(player).place(Vector2i(2, 5)))
	await _tick(npc)
	assert_eq(_state_name(npc), "NOTICING_PLAYER", "the routine got the watched cell")
	# Another grid, unwatched, freed: no player.
	var stranger: Node2D = _actor(other_world, Vector2i(2, 5), R, "Stranger")
	npc.watch(_mover(stranger))
	assert_eq(npc.get_player_cell(), NO_CELL, "a mover on another world's grid is not seen")
	npc.watch(null)
	assert_eq(npc.get_player_cell(), NO_CELL)
	assert_eq(npc.get_watched(), null)
	npc.watch(_mover(player))
	player.free()
	assert_eq(npc.get_watched(), null, "a freed mover is dropped")
	assert_eq(npc.get_player_cell(), NO_CELL)
	await _tick(npc)  # no crash with a freed watched mover
	_free([world, other_world, ui])


# --- Blocking ----------------------------------------------------------------------------------

func test_a_blocker_makes_it_wait_and_replan_and_never_moves() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var grid: WorldGrid = world.call("get_grid")
	var block_cell: Vector2i = Vector2i(5, 1)  # on the straight row from A to C
	var blocker: Node2D = _actor(world, block_cell, L, "Blocker")
	var blocker_pos: Vector2 = blocker.position
	var npc: NpcActor = _npc(world, ui, _def(), A, 1)
	var samples: Array = []
	_sample(npc, samples)
	var waited_ticks: int = 0
	var replanned: bool = false
	var blocker_moves: Array[String] = []
	var on_blocker: bool = false
	for i: int in MAX_TICKS:
		var before: Vector2i = npc.get_mover().cell
		await _tick(npc, samples)
		var routine: NpcRoutine = npc.get_routine()
		if routine.is_waiting_to_retry() and npc.get_mover().cell == before:
			waited_ticks += 1
		replanned = replanned or routine.has_replanned()
		if _mover(blocker).cell != block_cell or grid.get_cell(blocker) != block_cell \
				or blocker.position != blocker_pos or _mover(blocker).is_moving():
			blocker_moves.append("tick %d" % i)
		on_blocker = on_blocker or npc.get_mover().cell == block_cell
		if npc.get_mover().cell == C:
			break
	assert_eq(npc.get_mover().cell, C, "reached C around the blocker")
	assert_true(waited_ticks >= 2, "waited in place before retrying (%d ticks)" % waited_ticks)
	assert_true(replanned, "re-planned around the blocking cell")
	assert_false(on_blocker, "never entered the blocker's cell")
	assert_eq(blocker_moves, [] as Array[String], "the blocker never moved")
	assert_eq(grid.get_occupant(block_cell), blocker)
	assert_eq(_jump_problems(samples), [] as Array[String], "no teleport around the blocker")
	_free([world, ui])


# --- Talking -----------------------------------------------------------------------------------

func test_talk_mid_route_stops_it_for_the_whole_dialogue_then_it_resumes() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, _def(), A, 1)  # radius 1, walking A -> C on row 1
	var player: Node2D = _actor(world, Vector2i(4, 2), U, "Player")
	npc.watch(_mover(player))
	var it: Interactable = npc.get_interactable()
	var samples: Array = []
	# Tick until the step into (4, 1), right above the player, has just started.
	var started: bool = false
	for i: int in MAX_TICKS:
		npc.tick(DT)
		_sample(npc, samples)
		if npc.get_mover().cell == Vector2i(4, 1) and npc.get_mover().is_moving():
			started = true
			break
		if npc.get_mover().is_moving():
			assert_true(await _wait_until(func() -> bool: return not npc.get_mover().is_moving()), "step done")
	assert_true(started, "the NPC is stepping into the faced cell")
	assert_eq(_state_name(npc), "MOVING_TO_WAYPOINT", "mid-route")
	# E mid-step: the Interactable already sits on the step target.
	assert_eq(_press_e(world, player), it, "E finds the moving NPC at its step target")
	assert_true(it.is_busy())
	assert_true(ui.is_dialogue_open(), "the fresh UI runs the talk")
	assert_false(UI.is_dialogue_open(), "the UI autoload stays idle")
	assert_eq(ui.get_current_line().get("speaker"), "Tess")
	assert_true(await _wait_until(func() -> bool: return not npc.get_mover().is_moving()), "the step in flight finishes")
	# 10 s of ticks (longer than notice_max_s and cooldown_s): it stays put, facing the player.
	var drift: Array[String] = []
	for i: int in 40:
		await _tick(npc, samples)
		if npc.get_mover().cell != Vector2i(4, 1) or npc.get_mover().is_moving() \
				or _state_name(npc) != "INTERACTING":
			drift.append("tick %d: %s %s" % [i, npc.get_mover().cell, _state_name(npc)])
	assert_eq(drift, [] as Array[String], "still for the whole dialogue")
	assert_eq(npc.get_mover().facing, D, "faces the player")
	assert_true(ui.is_dialogue_open(), "the dialogue is still open")
	assert_eq(ui.bubbles.size(), 0, "a talk is no bubble")
	await _finish_dialogue(ui, it)
	assert_false(GameState.is_input_locked(), "the UI popped its dialogue lock")
	await _tick(npc, samples)
	assert_eq(_state_name(npc), "RETURNING_TO_ROUTINE", "returning after the talk")
	assert_true(npc.get_routine().is_on_cooldown(), "cooldown after the talk")
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C, samples), "resumed to C")
	assert_eq(_jump_problems(samples), [] as Array[String])
	assert_eq(ui.bubbles.size(), 0, "no notice right after the talk")
	_free([world, ui])
	_restore_game_state(saved)


func test_talk_during_the_cooldown_after_a_notice() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, _def({"notice_radius": 2, "notice_max_s": 1.0, "cooldown_s": 6.0}), A, 1)
	var player: Node2D = _actor(world, Vector2i(4, 2), U, "Player")
	npc.watch(_mover(player))
	var it: Interactable = npc.get_interactable()
	var samples: Array = []
	assert_true(await _tick_until(npc, func() -> bool: return _state_name(npc) == "NOTICING_PLAYER", samples),
			"notices the player")
	assert_eq(npc.get_mover().cell, Vector2i(3, 1), "noticed within radius 2")
	assert_eq(ui.bubbles.size(), 1, "one bubble")
	# The player stays; notice_max_s runs out, the cooldown starts and it walks on.
	var past_player: Callable = func() -> bool:
		return npc.get_mover().cell == Vector2i(4, 1) and not npc.get_mover().is_moving()
	assert_true(await _tick_until(npc, past_player, samples), "walks on past the player")
	assert_true(npc.get_routine().is_on_cooldown(), "on cooldown")
	assert_eq(_state_name(npc), "MOVING_TO_WAYPOINT")
	assert_eq(_press_e(world, player), it, "E works during the cooldown")
	assert_true(ui.is_dialogue_open())
	var drift: Array[String] = []
	for i: int in 32:  # 8 s: past the cooldown too
		await _tick(npc, samples)
		if npc.get_mover().cell != Vector2i(4, 1) or _state_name(npc) != "INTERACTING":
			drift.append("tick %d: %s %s" % [i, npc.get_mover().cell, _state_name(npc)])
	assert_eq(drift, [] as Array[String], "still for the whole dialogue")
	assert_eq(npc.get_mover().facing, D, "faces the player")
	await _finish_dialogue(ui, it)
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C, samples), "resumed to C")
	assert_eq(ui.bubbles.size(), 1, "still only the one bubble")
	assert_eq(_jump_problems(samples), [] as Array[String])
	_free([world, ui])
	_restore_game_state(saved)


func test_proximity_stops_faces_and_bubbles_once_without_locking_input() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, _def({"notice_radius": 2, "notice_max_s": 2.0}), A, 1)
	var player: Node2D = _actor(world, Vector2i(4, 3), L, "Player")
	npc.watch(_mover(player))
	var locked_before: bool = GameState.is_input_locked()
	assert_false(locked_before, "no lock to start with")
	var lock_changes: Array[String] = []
	var samples: Array = []
	for i: int in MAX_TICKS:
		await _tick(npc, samples)
		if GameState.is_input_locked() != locked_before:
			lock_changes.append("tick %d" % i)
		if _state_name(npc) == "NOTICING_PLAYER":
			break
	assert_eq(_state_name(npc), "NOTICING_PLAYER")
	assert_eq(npc.get_mover().cell, Vector2i(4, 1), "stopped within the radius")
	assert_false(npc.get_mover().is_moving())
	assert_eq(npc.get_mover().facing, D, "faces the player")
	assert_eq(ui.bubbles, [[npc, BUBBLE]], "ui.bubble called once with the notice text")
	assert_true(ui.get_bubble(npc) != null, "the bubble shows over the NPC")
	assert_false(ui.is_dialogue_open(), "no dialogue")
	assert_false(npc.get_interactable().is_busy())
	# Stays stopped while noticing (1.5 s < notice_max_s), no second bubble.
	for i: int in 6:
		await _tick(npc, samples)
		if GameState.is_input_locked() != locked_before:
			lock_changes.append("noticing tick %d" % i)
	assert_eq(npc.get_mover().cell, Vector2i(4, 1), "stays put while noticing")
	assert_eq(_state_name(npc), "NOTICING_PLAYER")
	# Then it gives up, walks on and never bubbles again while the player stays.
	assert_true(await _tick_until(npc, func() -> bool: return npc.get_mover().cell == C, samples), "walks on to C")
	assert_eq(ui.bubbles.size(), 1, "one bubble per approach")
	assert_eq(lock_changes, [] as Array[String], "the input lock never changed")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray())
	assert_eq(_jump_problems(samples), [] as Array[String])
	_free([world, ui])


func test_interactable_cells_follow_the_moving_npc() -> void:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, _def(), A, 1)
	var it: Interactable = npc.get_interactable()
	assert_eq(it.get_cells(), [A] as Array[Vector2i])
	assert_eq(Interactable.find_at(world, A), it)
	npc.tick(DT)  # starts the step A -> (2, 1)
	var target: Vector2i = Vector2i(2, 1)
	assert_true(npc.get_mover().is_moving(), "mid-step")
	assert_eq(it.get_cells(), [target] as Array[Vector2i], "the step target mid-step")
	assert_eq(it.get_cells(), [npc.get_mover().cell] as Array[Vector2i])
	assert_eq(Interactable.find_at(world, target), it, "found at its new cell")
	assert_eq(Interactable.find_at(world, A), null, "no longer at the old cell")
	assert_true(await _wait_until(func() -> bool: return not npc.get_mover().is_moving()), "step done")
	assert_eq(it.get_cells(), [target] as Array[Vector2i])
	for i: int in 3:
		await _tick(npc)
		assert_eq(it.get_cells(), [npc.get_mover().cell] as Array[Vector2i])
	assert_eq(npc.get_mover().cell, Vector2i(5, 1))
	_free([world, ui])


# --- step_time_s (npc-m2 T9, design §7) ---

## Configures a bare scene instance with `def` (no route) and returns the mover's step_time.
func _configured_step_time(def: Dictionary) -> float:
	var npc: NpcActor = NpcScene.instantiate()
	npc.configure(def, [] as Array[Dictionary])
	var value: float = npc.get_mover().step_time
	npc.free()
	return value


func test_configure_sets_the_mover_step_time_from_the_def() -> void:
	var def: Dictionary = _def()
	assert_eq(def["step_time_s"], 0.15, "NpcDB's default when the file has none")
	assert_eq(_configured_step_time(def), 0.15, "a normalized def without the key")
	def["step_time_s"] = 0.30
	assert_eq(_configured_step_time(def), 0.30, "0.30 reaches the mover exactly")
	var bare: Dictionary = def.duplicate(true)
	bare.erase("step_time_s")  # a def NOT normalized by NpcDB
	assert_eq(_configured_step_time(bare), 0.15, "no key: 0.15")
	var int_def: Dictionary = def.duplicate(true)
	int_def["step_time_s"] = 1
	assert_eq(_configured_step_time(int_def), 1.0, "an int is a number")
	# Configuring again re-applies the pace.
	var npc: NpcActor = NpcScene.instantiate()
	npc.configure(def, [] as Array[Dictionary])
	npc.configure(bare, [] as Array[Dictionary])
	assert_eq(npc.get_mover().step_time, 0.15, "configure again with no key resets to 0.15")
	npc.free()


func test_configure_falls_back_to_the_default_for_a_bad_step_time() -> void:
	var bad_values: Array = [0.0, -0.3, -1, 0, "0.3", null, true, [0.3], {"a": 1}, NAN, INF, -INF]
	for value: Variant in bad_values:
		var def: Dictionary = _def()
		def["step_time_s"] = value
		assert_eq(_configured_step_time(def), NpcDB.DEFAULT_STEP_TIME_S,
				"a bad step_time_s (%s) falls back to the default" % [var_to_str(value)])


## Places an NPC built from `def`, takes ONE real step right and returns the elapsed seconds (-1.0
## when the step never started or finished within the budget).
func _timed_step(def: Dictionary) -> float:
	var ui: SpyUI = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui, def, A, 0, D, false)  # the def's own pace, not STEP
	var mover: GridMover = npc.get_mover()
	var done: Array = [false, 0]  # [finished, end msec]
	mover.step_finished.connect(func(_cell: Vector2i) -> void:
		done[0] = true
		done[1] = Time.get_ticks_msec())
	var start: int = Time.get_ticks_msec()
	var elapsed: float = -1.0
	if mover.try_step(R) and await _wait_until(func() -> bool: return done[0]):
		elapsed = float(int(done[1]) - start) / 1000.0
	assert_eq(mover.cell, Vector2i(2, 1), "one cell to the right")
	_free([world, ui])
	return elapsed


func test_one_real_step_takes_the_defs_step_time() -> void:
	var slow: Dictionary = _def()
	slow["step_time_s"] = 0.30
	var elapsed_slow: float = await _timed_step(slow)
	assert_true(elapsed_slow >= 0.28, "0.30 s step is not early (took %.3f s)" % elapsed_slow)
	assert_true(elapsed_slow <= 0.65, "0.30 s step is not far late (took %.3f s)" % elapsed_slow)
	var plain: Dictionary = _def()
	plain.erase("step_time_s")
	var elapsed_plain: float = await _timed_step(plain)
	assert_true(elapsed_plain >= 0.13, "0.15 s step is not early (took %.3f s)" % elapsed_plain)
	assert_true(elapsed_plain <= 0.50, "0.15 s step is not far late (took %.3f s)" % elapsed_plain)
	assert_true(elapsed_slow > elapsed_plain, "Emma-pace is slower than the default")


func test_the_shipped_emma_walks_at_0_30_with_radius_2() -> void:
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "the shipped NPC files load clean")
	var emma: Dictionary = db.get_def("emma")
	assert_eq(emma["step_time_s"], 0.30)
	assert_eq(emma["routine"]["notice_radius"], 2)
	assert_eq(_configured_step_time(emma), 0.30, "and her actor takes it")
