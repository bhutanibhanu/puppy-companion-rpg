## Shared REAL-controller fixture for the encounter integration tests (encounter-emma-cooper T11;
## used by T11 to T20). A plain script, NOT a test (the runner only loads tests/**/test_*.gd).
## Reference it as `const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")`.
##
## It builds what test_main_boot.gd builds, never a mock: a Main with a FRESH SceneRouter (tiny fade
## and step times) and a FRESH UI instance injected, the real PlayerController from the router,
## the real puppy DogController from Main.get_puppy(), the real neighborhood world, Emma spawned
## by Main's NpcDirector (data/npcs/emma.json) and Cooper, her companion, spawned by the same director (npc-m3, S6).
## The SceneRouter and UI autoloads stay idle. `build` is a coroutine: `var f: Dictionary =
## await EncounterFixture.build(self)`; end the test with `await EncounterFixture.dispose(f)`.
##
## build(test_case, options = {}) -> Dictionary
##   options (all optional):
##     emma_cell     Vector2i  default (14, 16) = waypoint:park_bench, where she spawns.
##     player_cell   Vector2i  default (13, 16), west of Emma, facing her.
##     puppy_cell    Vector2i  default (12, 16), behind the player, bound as its follower.
##     cooper_cell   Vector2i  default: where the NpcDirector put him, (14, 17), south of Emma (beside her again when `emma_cell` moved her).
##     step_time     float     default 0.02: every mover's step time (player, puppy, Emma, Cooper).
##     dogs_tick     bool      default false: the puppy and Cooper do NOT tick their own brain
##                             (no idle sniff wandering; reactions don't run out). true = the
##                             real boot's auto_tick.
##     keep_main_director bool default false: keep Main's own EncounterDirector (on the fresh UI), so the
##                             neighborhood swap builds the encounter through the real boot path.
##     emma_ticks    bool      default false: Emma's routine is PARKED (auto_tick off), so she
##                             never wanders off or bubbles during a test. The encounter
##                             controller does not need her routine; set true, or call
##                             emma.tick(dt), where a test needs her back on her route.
##   Result Dictionary: {ok, main, router, ui, world, grid, player, player_mover, puppy, emma,
##   cooper, saved_state}. ok is false (and the fields built so far are returned, a test fails
##   with assert_true) when the world could not be built; dispose() still cleans up. The player,
##   puppy, Emma and Cooper are placed with GridMover.place (a snap), settled, and the puppy's
##   trail is reset. Cooper is a bound follower of Emma (her companion), not held.
##
## dispose(fixture): a coroutine. Frees Main (the world, player, puppy, Emma, Cooper), the router
## and the UI, waits a frame, and restores GameState exactly (new_game() + from_dict(saved), which
## also clears every input lock a failed test left behind). The UI and SceneRouter autoloads are
## never touched. Free any controller or extra node a test added before calling it.
##
## Helpers (all budgeted, never wait forever): go_to(test_case, router, scene_id, spawn_id, budget_s = 5.0)
## -> bool (router.go_to that FAILS the test on a stall; use it for EVERY router.go_to in these tests);
## run_budgeted(test_case, work: Callable, budget_s, label, on_timeout = Callable()) -> bool; wait_frames(test_case, n); wait_until(test_case,
## cond, budget_s = 3.0) -> bool; settle(fixture, budget_s = 3.0) -> bool (no mover moving);
## press_e(fixture) (Events.interaction_requested for Emma's Interactable, like E);
## step_player(fixture, dir, budget_s = 1.0) -> bool (a real step through the player's controller,
## true when it started, waits until it finished); drive_ui(test_case, ui, picks, done: Callable,
## budget_s = 6.0) -> Array (dismisses every line, answers every menu with the next text of
## `picks` matched against the options on screen; returns the picks that were not used).
extends RefCounted

const Main := preload("res://scripts/core/main.gd")
const MainScene := preload("res://scenes/main/main.tscn")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DEFAULT_EMMA_CELL: Vector2i = Vector2i(14, 16)
const DEFAULT_PLAYER_CELL: Vector2i = Vector2i(13, 16)
const DEFAULT_PUPPY_CELL: Vector2i = Vector2i(12, 16)
const STEP_TIME: float = 0.02
const FADE_TIME: float = 0.01
const BUILD_BUDGET_S: float = 5.0


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func build(test_case: Object, options: Dictionary = {}) -> Dictionary:
	var f: Dictionary = {"ok": false, "saved_state": GameState.to_dict()}
	var step: float = float(options.get("step_time", STEP_TIME))
	var tree: SceneTree = _tree()

	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "EncounterFixtureRouter"
	router.fade_time = FADE_TIME
	tree.root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = step
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "EncounterFixtureUI"
	tree.root.add_child(ui)
	f["router"] = router
	f["ui"] = ui

	var main: Main = MainScene.instantiate()
	main.router = router
	tree.root.add_child(main)  # _ready: new_game, World, puppy, NpcDirector, go_to("house")
	f["main"] = main
	var puppy: DogController = main.get_puppy()
	puppy.get_mover().step_time = step
	puppy.auto_tick = bool(options.get("dogs_tick", false))
	main.get_overlay().ui = ui
	main.get_npc_director().ui = ui  # Emma talks and bubbles through the fresh UI
	# Main installs its own EncounterDirector (T18). Most tests build their own controller or
	# director from the fixture's actors, so drop Main's before the neighborhood swap. The real
	# boot (Main's director building the encounter) is covered by test_main_boot and the T20 tests.
	if options.get("keep_main_director", false) == false and main.get_encounter_director() != null:
		main.get_encounter_director().queue_free()
	elif main.get_encounter_director() != null:
		main.get_encounter_director().ui = ui  # the real boot path, on the fresh UI (T20)
	f["puppy"] = puppy
	f["player"] = player
	f["player_mover"] = player.get_mover()
	if not await wait_until(test_case, func() -> bool: return main.is_booted(), BUILD_BUDGET_S):
		test_case.call("assert_true", false, "fixture: the house boot finished")
		return f
	if not await go_to(test_case, router, "neighborhood", "from_house", BUILD_BUDGET_S):
		test_case.call("assert_true", false, "fixture: went outside")
		return f
	var world: Node = router.get_world()
	f["world"] = world
	f["grid"] = world.call("get_grid")
	for node: Node in tree.get_nodes_in_group(Interactable.GROUP):
		var npc: NpcActor = node.get_parent() as NpcActor
		if npc != null and npc.has_talk_override():
			continue  # Main's own director already built the encounter: keep Emma's override facade
		if world.is_ancestor_of(node):
			node.set("ui", ui)  # keep the UI autoload idle
	inject_park_arrival_ui(world, ui)
	var emma: NpcActor = main.get_npc_director().get_npc("emma") as NpcActor
	if emma == null:
		test_case.call("assert_true", false, "fixture: Main's NpcDirector spawned Emma outside")
		return f
	emma.auto_tick = bool(options.get("emma_ticks", false))
	emma.get_mover().step_time = step
	f["emma"] = emma
	await settle(f)  # arrival frames: nobody mid-step before we snap them around
	var emma_cell: Vector2i = options.get("emma_cell", DEFAULT_EMMA_CELL)
	var player_cell: Vector2i = options.get("player_cell", DEFAULT_PLAYER_CELL)
	var puppy_cell: Vector2i = options.get("puppy_cell", DEFAULT_PUPPY_CELL)
	if emma.get_mover().cell != emma_cell:
		test_case.call("assert_true", emma.get_mover().place(emma_cell), "fixture: Emma placed on %s" % [emma_cell])
	var cooper: DogController = emma.get_companion() as DogController
	if cooper == null:
		test_case.call("assert_true", false, "fixture: the NpcDirector spawned Cooper with Emma")
		return f
	if WorldGrid.manhattan(cooper.get_mover().cell, emma_cell) != 1:
		# Emma was snapped away from her spawn cell: stand him beside her again, as the old spawner did.
		for cell: Vector2i in WorldGrid.neighbors4(emma_cell):
			if not grid_of(f).is_blocked(cell, cooper) and not cell in NpcActor.reserved_cells(world):
				cooper.get_mover().place(cell, emma.get_mover().facing)
				break
	cooper.auto_tick = bool(options.get("dogs_tick", false))
	cooper.get_mover().step_time = step
	f["cooper"] = cooper
	if options.has("cooper_cell"):
		test_case.call("assert_true", cooper.get_mover().place(options["cooper_cell"]), "fixture: Cooper placed")
	var facing: Vector2i = DogController.facing_toward(player_cell, emma_cell)
	test_case.call("assert_true", player.get_mover().place(player_cell, facing), "fixture: player placed on %s" % [player_cell])
	test_case.call("assert_true", puppy.get_mover().place(puppy_cell), "fixture: puppy placed on %s" % [puppy_cell])
	puppy.follow.reset()
	cooper.follow.reset()
	f["ok"] = true
	return f


static func grid_of(f: Dictionary) -> WorldGrid:
	return f["grid"]


## The park-arrival moment (world-m2) plays its modal line on the `UI` autoload unless a facade is injected, and
## that builds the autoload for every test that runs after. Call it for every neighborhood world a test creates.
static func inject_park_arrival_ui(world: Node, ui: Node) -> void:
	var arrival: Node = world.get_node_or_null("ParkArrival")
	if arrival != null:
		arrival.set("ui", ui)


## Frees everything the fixture built and restores GameState (see the header). A coroutine.
static func dispose(f: Dictionary) -> void:
	for key: String in ["main", "router", "ui"]:
		var node: Variant = f.get(key)
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	await _tree().process_frame
	GameState.new_game()  # also clears any lock a failed test left behind
	var saved: Variant = f.get("saved_state")
	if saved is Dictionary:
		GameState.from_dict(saved)


## `router.go_to(scene_id, spawn_id)` with a time budget: a transition that stalls FAILS the calling test
## (assert_true(false)) after `budget_s` seconds and returns false, instead of hanging until the suite
## alarm. Otherwise it returns the router's real bool (false is also a legal result, e.g. a forced rollback).
static func go_to(test_case: Object, router: Node, scene_id: String, spawn_id: String,
		budget_s: float = 5.0) -> bool:
	return await run_budgeted(test_case, func() -> bool: return await router.go_to(scene_id, spawn_id),
			budget_s, "router.go_to(%s, %s)" % [scene_id, spawn_id])


## Runs the coroutine `work` (a Callable returning a bool) and waits for it for at most `budget_s` seconds.
## Returns its result; on a stall it reports through `on_timeout.call(label)` (default: a failed
## assert_true on `test_case`) and returns false. A stalled `work` is abandoned, not cancelled.
static func run_budgeted(test_case: Object, work: Callable, budget_s: float, label: String,
		on_timeout: Callable = Callable()) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run: Callable = func() -> void:
		state["ok"] = await work.call()
		state["done"] = true
	run.call()
	await wait_until(test_case, func() -> bool: return state["done"], budget_s)
	if not state["done"]:
		if on_timeout.is_valid():
			on_timeout.call(label)
		elif test_case != null:
			test_case.call("assert_true", false, "%s did not finish within %.1f s" % [label, budget_s])
		return false
	return state["ok"] == true


static func wait_frames(_test_case: Object, n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Waits (frames) until `cond` is true or `budget_s` seconds pass. Returns the final value.
static func wait_until(_test_case: Object, cond: Callable, budget_s: float = 3.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## True once no actor of the fixture is mid-step.
static func settle(f: Dictionary, budget_s: float = 3.0) -> bool:
	return await wait_until(null, func() -> bool: return not _any_moving(f), budget_s)


static func _any_moving(f: Dictionary) -> bool:
	for key: String in ["player", "puppy", "emma", "cooper"]:
		var actor: Variant = f.get(key)
		if actor != null and is_instance_valid(actor):
			var mover: GridMover = (actor as Node).call("get_mover") as GridMover
			if mover != null and mover.is_moving():
				return true
	return false


## E on Emma: the same request the player controller emits for the faced Interactable.
static func press_e(f: Dictionary) -> void:
	Events.interaction_requested.emit((f["emma"] as NpcActor).get_interactable())


## A real player step (PlayerController.try_move, which honors input locks). True when a step
## started; it then waits for the step to finish.
static func step_player(f: Dictionary, dir: Vector2i, budget_s: float = 1.0) -> bool:
	var player: PlayerController = f["player"]
	var started: bool = player.try_move(dir)
	await wait_until(null, func() -> bool: return not player.get_mover().is_moving(), budget_s)
	return started


## Drives `ui` until `done.call()` is true or the budget ends: every line is dismissed with
## `interact`, every menu is answered with the next text of `picks` (matched against the options
## on screen, so the menu order doesn't matter; the cursor keys + confirm pick any index). Each
## iteration waits one process frame (the UI ignores input in the frame a line or menu opened).
## Returns the picks that were not used.
static func drive_ui(_test_case: Object, ui: UIScript, picks: Array[String], done: Callable,
		budget_s: float = 6.0) -> Array[String]:
	var queue: Array[String] = picks.duplicate()
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	while not done.call() and Time.get_ticks_msec() < deadline:
		var frame: int = Engine.get_process_frames()
		while Engine.get_process_frames() == frame and Time.get_ticks_msec() < deadline:
			await _tree().process_frame
		if done.call() or not is_instance_valid(ui):
			break
		if ui.is_choice_open():
			if queue.is_empty():
				break
			var index: int = ui.get_choice_options().find(queue[0])
			if index < 0:
				break
			queue.pop_front()
			for i: int in index:
				ui.handle_action(&"move_down")
			ui.handle_action(&"confirm")
		elif ui.is_dialogue_open():
			ui.handle_action(&"interact")
	return queue
