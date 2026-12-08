## day-flow T15: SceneRouter.reset_session(while_black) (design §10). The router half of the return to
## the title: a never-used router again, with the player and the persistent actors alive.
## Fresh router instances (never the autoload) with a tiny fade_time, their own world parent and an
## injected fast player. Every wait has a time budget. Each test frees what it created, restores the
## input action it pressed and pops any lock it pushed.
extends "res://tests/test_case.gd"

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const Door := preload("res://scripts/world/door.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const FollowCamera := preload("res://scripts/core/follow_camera.gd")

const REGISTRY_PATH: String = "res://data/scenes.json"
const HOUSE_MAP: String = "res://data/maps/house.json"
const FADE: float = 0.01
const STEP: float = 0.02
const WAIT_MS: int = 3000

var _host: Node2D = null


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _router() -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry(REGISTRY_PATH)
	_host = Node2D.new()
	_host.name = "TestWorldHost"
	_tree().root.add_child(_host)
	router.set_world_parent(_host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	return router


func _cleanup(router: Node) -> void:
	Input.action_release("move_left")
	if is_instance_valid(_host):
		_host.queue_free()
	router.queue_free()
	await _tree().process_frame


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to finished in time")
	return state["ok"]


## Runs reset_session with a time budget; returns its result (false on a timeout, plus a failure).
func _reset(router: SceneRouterScript, while_black: Callable = Callable()) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.reset_session(while_black)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "reset_session finished in time")
	return state["ok"]


func _mover(router: SceneRouterScript) -> GridMover:
	return router.get_player().get_node("GridMover") as GridMover


func _bare_actor(actor_name: String) -> Node2D:
	var actor := Node2D.new()
	actor.name = actor_name
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	actor.add_child(mover)
	return actor


func _doors(world: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in world.get_children():
		if child.get_script() == Door:
			out.append(child)
	return out


func _marker(name: String) -> Vector2i:
	return AsciiMap.load_file(HOUSE_MAP).get_marker_cell(name)


# --- The reset with a world loaded ---

func test_reset_with_a_world_frees_the_world_and_keeps_the_player_and_actors() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var world: Node = router.get_world()
	var doors: Array[Node] = _doors(world)
	assert_eq(doors.size(), 1, "the house has its door")
	var player: Node2D = router.get_player()
	var camera: FollowCamera = router.get_camera()
	assert_eq(camera.zoom, Vector2(2, 2), "the shipped house frames at zoom 2")
	assert_true(camera.map_rect.has_area(), "the camera has a map rect before the reset")
	var actor: Node2D = _bare_actor("Companion")
	world.get_node("Actors").add_child(actor)
	router.add_persistent_actor(actor)
	var actors_before: Array[Node] = router.get_persistent_actors()
	var old_grid: Object = world.call("get_grid")

	var probe: Dictionary = {"calls": 0, "alpha": -1.0, "world": null, "player_in_tree": true,
			"transitioning": false, "scene_id": "x", "zoom": Vector2.ZERO, "rect": Rect2(1, 1, 1, 1)}
	var while_black := func() -> void:
		probe["calls"] += 1
		probe["alpha"] = router.get_fade_alpha()
		probe["world"] = router.get_world()
		probe["player_in_tree"] = player.is_inside_tree()
		probe["transitioning"] = router.is_transitioning()
		probe["scene_id"] = router.get_current_scene_id()
		probe["zoom"] = camera.zoom
		probe["rect"] = camera.map_rect
	assert_true(await _reset(router, while_black), "reset_session returned true")

	assert_eq(probe["calls"], 1, "while_black ran exactly once")
	assert_eq(probe["alpha"], 1.0, "while_black ran with the screen fully black")
	assert_true(probe["world"] == null, "the world was already gone when while_black ran")
	assert_false(probe["player_in_tree"], "the player was already out of the world")
	assert_true(probe["transitioning"], "is_transitioning() is true during the reset")
	assert_eq(probe["scene_id"], "", "the scene id was already cleared")
	assert_eq(probe["zoom"], Vector2.ONE, "the camera was already at zoom 1")
	assert_false((probe["rect"] as Rect2).has_area(), "and had no map rect")

	assert_false(is_instance_valid(world), "the world is freed")
	for door: Node in doors:
		assert_false(is_instance_valid(door), "each door is freed")
	assert_eq(_host.get_child_count(), 0, "nothing left under the world parent (no orphan doors)")
	assert_true(router.get_world() == null)
	assert_eq(router.get_current_scene_id(), "")
	assert_eq(camera.zoom, Vector2.ONE)
	assert_false(camera.map_rect.has_area(), "no map rect")
	assert_eq(camera.limit_left, -10000000, "default limits")
	assert_eq(camera.limit_bottom, 10000000, "default limits")
	assert_true(is_instance_valid(player), "the player survives")
	assert_true(player.get_parent() == null, "the player is out of every world")
	assert_true(camera.get_parent() == player, "the camera is still the player's child")
	assert_true(is_instance_valid(actor), "the persistent actor survives")
	assert_true(actor.get_parent() == null, "and is out of the freed world")
	assert_eq(router.get_persistent_actors(), actors_before, "the persistent actors list is unchanged")
	assert_true(_mover(router).get_grid() == null, "the player left the grid")
	assert_false(old_grid.call("has_actor", player), "the old grid no longer holds the player")
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0, "faded back")
	assert_false(GameState.is_input_locked(), "the lock was popped")
	actor.free()
	await _cleanup(router)


func test_reset_without_a_world_works_and_runs_while_black() -> void:
	var router: SceneRouterScript = _router()
	var probe: Dictionary = {"calls": 0, "alpha": -1.0}
	var while_black := func() -> void:
		probe["calls"] += 1
		probe["alpha"] = router.get_fade_alpha()
	assert_true(await _reset(router, while_black), "a router that never loaded a world resets")
	assert_eq(probe["calls"], 1)
	assert_eq(probe["alpha"], 1.0)
	assert_eq(router.get_current_scene_id(), "")
	assert_true(router.get_world() == null)
	assert_eq(router.get_fade_alpha(), 0.0)
	assert_false(router.is_transitioning())
	assert_false(GameState.is_input_locked())
	assert_true(await _reset(router), "an invalid Callable is simply skipped")
	await _cleanup(router)


func test_reset_never_emits_scene_changed_and_never_touches_game_state() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var saved: Dictionary = GameState.to_dict()
	var locks_before: PackedStringArray = GameState.get_input_lock_reasons()
	var changes: Array[String] = []
	var on_changed := func(id: String) -> void: changes.append(id)
	var lock_log: Array[bool] = []
	var on_lock := func(locked: bool) -> void: lock_log.append(locked)
	var seen_locks: Array = []
	var while_black := func() -> void: seen_locks.append(GameState.get_input_lock_reasons())
	Events.scene_changed.connect(on_changed)
	Events.input_lock_changed.connect(on_lock)
	var ok: bool = await _reset(router, while_black)
	Events.scene_changed.disconnect(on_changed)
	Events.input_lock_changed.disconnect(on_lock)
	assert_true(ok)
	assert_eq(changes, [] as Array[String], "a reset is not a scene change")
	assert_eq(GameState.to_dict(), saved, "GameState untouched")
	assert_eq(GameState.get_input_lock_reasons(), locks_before, "the transition lock was popped")
	assert_eq(seen_locks, [PackedStringArray([SceneRouterScript.LOCK_REASON])], "held only its own lock while black")
	assert_eq(lock_log, [true, false] as Array[bool], "the lock turned on and off once each")
	await _cleanup(router)


# --- Refusals ---

func test_reset_during_a_transition_is_refused_and_the_transition_completes() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to("neighborhood", "from_house")
		state["done"] = true
	run.call()
	assert_true(router.is_transitioning())
	var calls: Array[int] = [0]
	var while_black := func() -> void: calls[0] += 1
	assert_false(await router.reset_session(while_black), "refused during a go_to")
	assert_eq(calls[0], 0, "while_black not called")
	assert_true(router.is_transitioning(), "the go_to's flag is untouched")
	assert_has(GameState.get_input_lock_reasons(), SceneRouterScript.LOCK_REASON)
	assert_true(await _wait_until(func() -> bool: return state["done"]))
	assert_true(state["ok"], "the go_to still completes normally")
	assert_eq(router.get_current_scene_id(), "neighborhood")
	assert_true(router.get_world() != null)
	assert_false(GameState.is_input_locked(), "the go_to popped its lock once")
	assert_eq(router.get_fade_alpha(), 0.0)
	await _cleanup(router)


func test_a_second_reset_during_a_reset_is_refused() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var first: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		first["ok"] = await router.reset_session()
		first["done"] = true
	run.call()
	assert_true(router.is_transitioning(), "is_transitioning() is true during the reset")
	assert_false(await router.reset_session(), "refused")
	assert_false(await router.go_to("house", "start"), "go_to is refused during a reset")
	assert_true(await _wait_until(func() -> bool: return first["done"]))
	assert_true(first["ok"], "the first reset completes")
	assert_true(router.get_world() == null, "and the refused go_to did not load a world")
	assert_false(GameState.is_input_locked())
	await _cleanup(router)


func test_reset_outside_the_tree_is_refused_and_changes_nothing() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var world: Node = router.get_world()
	# Take the router out of the tree (its world parent stays), as a router that was never added.
	_tree().root.remove_child(router)
	var calls: Array[int] = [0]
	var while_black := func() -> void: calls[0] += 1
	assert_false(await router.reset_session(while_black), "refused outside the tree")  # logs an error by design
	assert_eq(calls[0], 0)
	assert_true(router.get_world() == world, "the world is untouched")
	assert_true(is_instance_valid(world) and world.is_inside_tree())
	assert_eq(router.get_current_scene_id(), "house")
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0, "no fade")
	assert_false(GameState.is_input_locked())
	_tree().root.add_child(router)
	await _cleanup(router)


# --- After the reset ---

func test_go_to_after_a_reset_is_a_first_go_to() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var player: Node2D = router.get_player()
	var actor: Node2D = _bare_actor("Companion")
	router.get_world().get_node("Actors").add_child(actor)
	router.add_persistent_actor(actor)
	# Walk the player off the spawn facing left, with the key still held through the reset.
	Input.action_press("move_left")
	assert_true(await _wait_until(func() -> bool: return _mover(router).cell != _marker("spawn:start")),
			"the player walked")
	var held: Array[Vector2i] = [Vector2i(9, 9)]
	var while_black := func() -> void: held[0] = player.directions.current()
	assert_true(await _reset(router, while_black))
	assert_eq(held[0], Vector2i.ZERO, "the held direction was cleared (the key is still down)")
	Input.action_release("move_left")

	var snapped: Dictionary = {"alpha": -1.0}
	var sample := func() -> void:
		snapped["alpha"] = router.get_fade_alpha()
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to("house", "start")
		state["done"] = true
	run.call()
	sample.call()  # no fade-out on a first go_to: the overlay is already black when go_to yields
	assert_eq(snapped["alpha"], 1.0, "the first-go_to snap to black is back")
	assert_true(await _wait_until(func() -> bool: return state["done"]))
	assert_true(state["ok"], "go_to after a reset succeeds")
	assert_eq(router.get_current_scene_id(), "house")
	assert_eq(_mover(router).cell, _marker("spawn:start"), "the player is on the spawn")
	assert_eq(_mover(router).facing, router.get_spawn_facing("house", "start"), "with the registry facing")
	assert_eq(player.directions.current(), Vector2i.ZERO, "no stale held direction")
	assert_eq(player.get_parent(), router.get_world().get_node("Actors"))
	assert_true(player == router.get_player(), "the same player")
	assert_eq(router.get_persistent_actors(), [actor] as Array[Node], "the actor is still registered")
	assert_eq(actor.get_parent(), router.get_world().get_node("Actors"), "and joins the new world")
	assert_eq(router.get_camera().zoom, Vector2(2, 2), "the camera takes the scene's zoom again")
	assert_true(router.get_camera().map_rect.has_area())
	assert_eq(_doors(router.get_world()).size(), 1)
	assert_false(GameState.is_input_locked())
	assert_eq(router.get_fade_alpha(), 0.0)
	await _cleanup(router)


func test_while_black_may_start_a_new_game_and_the_router_still_finishes_cleanly() -> void:
	# Main.return_to_title calls GameState.new_game() inside the callable; it clears every lock, the router's own
	# included, so the router must pop only what is still held (never a lock that is not held).
	var saved: Dictionary = GameState.to_dict()
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"), "game starts")
	var held_inside: Array = []
	var ok: bool = await _reset(router, func() -> void:
		GameState.new_game()
		held_inside.append(GameState.get_input_lock_reasons().duplicate()))
	assert_true(ok, "the reset finished and returned true")
	assert_eq(held_inside.size(), 1, "the callable ran once")
	assert_false(router.is_transitioning(), "the router is idle again")
	assert_eq(router.get_fade_alpha(), 0.0, "faded back in")
	assert_false(GameState.get_input_lock_reasons().has(SceneRouterScript.LOCK_REASON), "no transition lock is left")
	assert_eq(router.get_errors(), PackedStringArray(), "no router error recorded")
	await _cleanup(router)
	GameState.new_game()
	GameState.from_dict(saved)


func test_two_resets_in_a_row_and_a_second_game_keep_working() -> void:
	var router: SceneRouterScript = _router()
	for game: int in 2:
		assert_true(await _go(router, "house", "start"), "game %d starts" % game)
		assert_true(await _reset(router), "reset %d" % game)
		assert_eq(_host.get_child_count(), 0, "no world left after reset %d" % game)
	assert_eq(router.get_errors(), PackedStringArray(), "no router error recorded")
	await _cleanup(router)
