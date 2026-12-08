## T9: SceneRouter registry (lookup + validation), spawn resolution from map markers, the
## go_to transition (swap, spawn, facing, grid ownership, scene_changed, input lock, fade),
## error paths, step and interact doors, re-entry, and FollowCamera math + engine limits.
## T15: a spawn on a solid cell is refused before anything changes, a failed player setup is not
## reported as success, and non-string registry fields are reported instead of thrown on.
## T16: a post-entry setup failure restores the old world, actors, doors and camera.
## Transition tests use a FRESH router instance (never the SceneRouter autoload) added under the
## tree root with a tiny fade_time, its own world parent and an injected player with a tiny
## step_time. Every wait has a time budget (_wait_until), so a broken router fails instead of
## hanging the runner. Each test frees what it created and pops any lock it pushed.
extends "res://tests/test_case.gd"

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const FollowCamera := preload("res://scripts/core/follow_camera.gd")
const Door := preload("res://scripts/world/door.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

const REGISTRY_PATH: String = "res://data/scenes.json"
const BAD_REGISTRY_PATH: String = "res://tests/fixtures/scenes/invalid_scenes.json"
const INTERACT_REGISTRY_PATH: String = "res://tests/fixtures/scenes/interact_door_scenes.json"
const SOLID_SPAWN_REGISTRY_PATH: String = "res://tests/fixtures/scenes/solid_spawn_scenes.json"
const OCCUPIED_SPAWN_REGISTRY_PATH: String = "res://tests/fixtures/scenes/ready_occupied_spawn_scenes.json"
const NON_STRING_REGISTRY_PATH: String = "res://tests/fixtures/scenes/non_string_fields_scenes.json"
const SOLID_SPAWN_MAP: String = "res://tests/fixtures/maps/solid_spawn_map.json"
const RefusingPlacedPlayer := preload("res://tests/fixtures/actors/setup_refusing_placed_player.gd")
const HOUSE_MAP: String = "res://data/maps/house.json"
const NEIGHBORHOOD_MAP: String = "res://data/maps/neighborhood.json"
const FADE: float = 0.01
const STEP: float = 0.02
const WAIT_MS: int = 3000
const VIEW: Vector2 = Vector2(480, 270)
const HOUSE_PX: Rect2 = Rect2(0, 0, 224, 160)
## The house in data/scenes.json carries the PD-1 framing trial (art-pass-1 T19): zoom 2 and a frame margin of
## [16, 32, 16, 16] px, so its camera rect is the room grown by the margin and the view is half the base size.
const HOUSE_FRAMED_PX: Rect2 = Rect2(-16, -32, 256, 208)
const HOUSE_ZOOM: int = 2
const NEIGHBORHOOD_PX: Rect2 = Rect2(0, 0, 640, 384)  # a 40x24 map for the pure camera-math cases
## The real data/maps/neighborhood.json in pixels (48x28 since world-m1).
const NEIGHBORHOOD_MAP_PX: Rect2 = Rect2(0, 0, 768, 448)
const TEST_LOCK: String = "test_scene_router"

var _host: Node2D = null


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A fresh router in the tree with its own world parent and an injected fast player.
func _router(registry: String = REGISTRY_PATH) -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry(registry)
	_host = Node2D.new()
	_host.name = "TestWorldHost"
	_tree().root.add_child(_host)
	router.set_world_parent(_host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	return router


func _cleanup(router: Node) -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	router.queue_free()
	await _tree().process_frame


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Runs router.go_to with a time budget. Returns its result (false on timeout, plus a failure).
func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	var finished: bool = await _wait_until(func() -> bool: return state["done"])
	assert_true(finished, "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


func _mover(router: SceneRouterScript) -> GridMover:
	return router.get_player().get_node("GridMover") as GridMover


func _doors(world: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in world.get_children():
		if child.get_script() == Door:
			out.append(child)
	return out


func _has_error(errors: PackedStringArray, parts: Array[String]) -> bool:
	for e: String in errors:
		var all: bool = true
		for p: String in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array[String]) -> void:
	assert_true(_has_error(errors, parts), "an error mentions %s; got %s" % [parts, errors])


func _marker(map_path: String, name: String) -> Vector2i:
	return AsciiMap.load_file(map_path).get_marker_cell(name)


# --- Registry ---

func test_shipped_registry_is_valid_and_looks_up() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_true(router.load_registry(REGISTRY_PATH), "shipped registry has no problems")
	assert_eq(router.get_errors(), PackedStringArray())
	var ids: PackedStringArray = router.get_scene_ids()
	ids.sort()
	assert_eq(ids, PackedStringArray(["house", "neighborhood"]))
	assert_true(router.has_scene("house"))
	assert_false(router.has_scene("attic"))
	assert_eq(router.get_scene_path("house"), "res://scenes/world/house.tscn")
	assert_eq(router.get_scene_path("neighborhood"), "res://scenes/world/neighborhood.tscn")
	assert_eq(router.get_scene_path("attic"), "")
	assert_true(router.has_spawn("house", "start"))
	assert_false(router.has_spawn("house", "from_house"), "spawns are per scene")
	assert_eq(router.get_spawn_facing("house", "start"), Vector2i.DOWN)
	assert_eq(router.get_spawn_facing("house", "from_outside"), Vector2i.UP)
	assert_eq(router.get_spawn_facing("neighborhood", "from_house"), Vector2i.DOWN)
	assert_eq(router.get_spawn_facing("house", "chimney"), Vector2i.ZERO)
	assert_eq(router.get_doors("house"), [{"marker": "door:front", "to_scene": "neighborhood",
			"to_spawn": "from_house", "trigger": "step"}] as Array[Dictionary])
	assert_eq(router.get_doors("neighborhood"), [{"marker": "door:player_house", "to_scene": "house",
			"to_spawn": "from_outside", "trigger": "step"}] as Array[Dictionary])
	assert_eq(router.get_doors("attic"), [] as Array[Dictionary])
	router.free()


func test_interact_fixture_registry_is_valid() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_true(router.load_registry(INTERACT_REGISTRY_PATH), "fixture is valid")
	assert_eq(router.get_doors("house")[0]["trigger"], "interact")
	router.free()


func test_bad_registry_fixture_reports_each_problem() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_false(router.load_registry(BAD_REGISTRY_PATH), "bad registry reports problems")  # logs errors by design
	var errors: PackedStringArray = router.get_errors()
	_assert_error(errors, ["\"house\"", "from_outside", "sideways"])
	_assert_error(errors, ["\"house\"", "attic_hatch", "spawn:attic_hatch", "marker"])
	_assert_error(errors, ["\"house\"", "door:nowhere", "marker not in the map"])
	_assert_error(errors, ["\"house\"", "to_scene \"attic\""])
	_assert_error(errors, ["\"house\"", "to_spawn \"from_roof\""])
	_assert_error(errors, ["\"house\"", "trigger \"teleport\""])
	_assert_error(errors, ["\"ghost\"", "ghost.tscn", "does not exist"])
	_assert_error(errors, ["\"not_a_world\"", "not a world scene"])
	assert_eq(errors.size(), 8, "exactly the planted problems: %s" % [errors])
	assert_false(_has_error(errors, ["scene \"neighborhood\""]), "the valid entry reports nothing")
	assert_false(_has_error(errors, ["spawn \"start\""]), "the valid spawn reports nothing")
	router.free()


func test_missing_or_malformed_registry_is_reported() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_false(router.load_registry("res://tests/fixtures/scenes/does_not_exist.json"))
	_assert_error(router.get_errors(), ["does_not_exist.json", "file not found"])
	assert_false(router.load_registry("res://tests/fixtures/maps/invalid_map.json"), "no scenes object")
	_assert_error(router.get_errors(), ["invalid_map.json", "\"scenes\""])
	assert_eq(router.get_scene_ids(), PackedStringArray(), "nothing registered")
	router.free()


func test_non_string_fields_are_reported_without_crashing() -> void:
	# A SCRIPT ERROR here (e.g. String(2)) would fail this test in the runner.
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_false(router.load_registry(NON_STRING_REGISTRY_PATH), "type problems reported")  # logs errors by design
	var errors: PackedStringArray = router.get_errors()
	_assert_error(errors, ["non_string_fields_scenes.json", "\"house\"", "from_outside", "\"facing\"", "array"])
	_assert_error(errors, ["non_string_fields_scenes.json", "\"house\"", "door 0", "\"trigger\"", "null"])
	_assert_error(errors, ["non_string_fields_scenes.json", "\"neighborhood\"", "from_house", "\"facing\"", "number"])
	_assert_error(errors, ["non_string_fields_scenes.json", "\"neighborhood\"", "door 0", "\"marker\"", "number"])
	_assert_error(errors, ["non_string_fields_scenes.json", "\"neighborhood\"", "door 0", "\"to_scene\"", "bool"])
	# Every scene is still validated after the type errors (bad fields count as empty).
	_assert_error(errors, ["\"house\"", "from_outside", "facing \"\" is not one of"])
	_assert_error(errors, ["\"house\"", "door 0", "trigger \"\" is not one of"])
	_assert_error(errors, ["\"neighborhood\"", "door 0", "missing \"marker\""])
	_assert_error(errors, ["\"ghost\"", "ghost.tscn", "does not exist"])
	assert_false(_has_error(errors, ["scene \"porch\""]), "the valid scene reports nothing")
	assert_false(_has_error(errors, ["spawn \"start\""]), "the valid house spawn reports nothing")
	# Nothing half-loaded: every entry is registered and the valid parts are usable.
	var ids: PackedStringArray = router.get_scene_ids()
	ids.sort()
	assert_eq(ids, PackedStringArray(["ghost", "house", "neighborhood", "porch"]))
	assert_eq(router.get_spawn_facing("porch", "from_house"), Vector2i.DOWN)
	assert_eq(router.get_doors("porch"), [{"marker": "door:player_house", "to_scene": "house",
			"to_spawn": "start", "trigger": "step"}] as Array[Dictionary])
	assert_eq(router.get_spawn_facing("house", "start"), Vector2i.DOWN)
	assert_true(router.has_spawn("house", "from_outside"), "the bad spawn stays registered")
	assert_eq(router.get_spawn_facing("house", "from_outside"), Vector2i.ZERO, "with no usable facing")
	assert_eq(router.get_spawn_facing("neighborhood", "from_house"), Vector2i.ZERO)
	assert_eq(router.get_doors("neighborhood")[0]["marker"], "", "a non-string field reads as empty")
	assert_eq(router.resolve_spawn("porch", "from_house").get("cell"),
			_marker(NEIGHBORHOOD_MAP, "spawn:from_house"), "a valid scene still resolves")
	router.free()


# --- Spawn resolution ---

func test_every_registered_spawn_resolves_from_its_map_marker() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.load_registry(REGISTRY_PATH)
	var maps: Dictionary = {"house": HOUSE_MAP, "neighborhood": NEIGHBORHOOD_MAP}
	var count: int = 0
	for scene_id: String in router.get_scene_ids():
		var map: AsciiMap = AsciiMap.load_file(maps[scene_id])
		var door_cells: Array[Vector2i] = []
		for door: Dictionary in router.get_doors(scene_id):
			door_cells.append_array(map.get_marker_cells(door["marker"]))
		for spawn_id: String in router.get_spawn_ids(scene_id):
			var spawn: Dictionary = router.resolve_spawn(scene_id, spawn_id)
			assert_eq(spawn.get("cell"), map.get_marker_cell("spawn:" + spawn_id), "%s/%s cell" % [scene_id, spawn_id])
			assert_eq(spawn.get("facing"), router.get_spawn_facing(scene_id, spawn_id), "%s/%s facing" % [scene_id, spawn_id])
			assert_false(spawn.get("cell") in door_cells, "%s/%s is not on a door" % [scene_id, spawn_id])
			count += 1
	assert_eq(count, 3, "house start + from_outside, neighborhood from_house")
	assert_eq(router.get_errors(), PackedStringArray())
	router.free()


func test_arrival_spawns_face_away_from_the_door_beside_them() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.load_registry(REGISTRY_PATH)
	var inside: Dictionary = router.resolve_spawn("house", "from_outside")
	assert_eq(inside["facing"], Vector2i.UP)
	assert_eq(_marker(HOUSE_MAP, "door:front"), inside["cell"] + Vector2i.DOWN, "house door directly below")
	var outside: Dictionary = router.resolve_spawn("neighborhood", "from_house")
	assert_eq(outside["facing"], Vector2i.DOWN)
	assert_eq(_marker(NEIGHBORHOOD_MAP, "door:player_house"), outside["cell"] + Vector2i.UP, "door directly above")
	router.free()


func test_resolve_spawn_unknown_ids_error() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.load_registry(REGISTRY_PATH)
	assert_eq(router.resolve_spawn("attic", "start"), {})
	assert_eq(router.resolve_spawn("house", "chimney"), {})
	_assert_error(router.get_errors(), ["unknown scene_id \"attic\""])
	_assert_error(router.get_errors(), ["unknown spawn_id \"chimney\""])
	router.free()


# --- Transitions ---

func test_full_transition_swaps_world_places_player_and_locks_input() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"), "first go_to")
	var player: Node2D = router.get_player()
	var old_world: Node = router.get_world()
	var old_grid: WorldGrid = old_world.call("get_grid")
	assert_eq(router.get_current_scene_id(), "house")
	assert_eq(old_world.get_parent(), _host, "worlds go under the world parent")
	assert_eq(player.get_parent(), old_world.get_node("Actors"))
	assert_eq(_mover(router).cell, _marker(HOUSE_MAP, "spawn:start"))
	assert_eq(_mover(router).facing, Vector2i.DOWN)
	assert_false(GameState.is_input_locked(), "unlocked after the first transition")

	var seen: Array = []
	var locks: Array[bool] = []
	var on_changed := func(id: String) -> void:
		seen.append({"id": id, "locked": GameState.is_input_locked(), "alpha": router.get_fade_alpha(),
				"cell": _mover(router).cell, "world": router.get_world()})
	var on_lock := func(locked: bool) -> void: locks.append(locked)
	Events.scene_changed.connect(on_changed)
	Events.input_lock_changed.connect(on_lock)
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to("neighborhood", "from_house")
		state["done"] = true
	run.call()
	assert_true(router.is_transitioning(), "transition running")
	assert_true(GameState.is_input_locked(), "input locked as soon as go_to starts")
	assert_has(GameState.get_input_lock_reasons(), "scene_transition")
	assert_true(await _wait_until(func() -> bool: return state["done"]), "transition finished in time")
	Events.scene_changed.disconnect(on_changed)
	Events.input_lock_changed.disconnect(on_lock)

	assert_true(state["ok"], "go_to returned true")
	var world: Node = router.get_world()
	var spawn: Vector2i = _marker(NEIGHBORHOOD_MAP, "spawn:from_house")
	assert_true(world != old_world, "world swapped")
	assert_eq(world.get("scene_id"), "neighborhood")
	assert_eq(router.get_current_scene_id(), "neighborhood")
	assert_eq(world.get_parent(), _host)
	assert_eq(player.get_parent(), world.get_node("Actors"), "player moved to the new Actors")
	assert_eq(_mover(router).cell, spawn, "player on the spawn cell")
	assert_eq(_mover(router).facing, Vector2i.DOWN, "stored facing")
	assert_eq(player.position, WorldGrid.cell_to_world(spawn), "snapped to the cell")
	var grid: WorldGrid = world.call("get_grid")
	assert_true(_mover(router).get_grid() == grid, "mover uses the new grid")
	assert_eq(grid.get_occupant(spawn), player, "registered in the new grid")
	assert_false(old_grid.has_actor(player), "released from the old grid")
	assert_eq(seen.size(), 1, "scene_changed emitted once")
	if seen.size() == 1:
		assert_eq(seen[0]["id"], "neighborhood")
		assert_true(seen[0]["locked"], "scene_changed fires while still locked")
		assert_eq(seen[0]["alpha"], 1.0, "scene_changed fires before the fade-in (screen black)")
		assert_eq(seen[0]["cell"], spawn, "player already placed when scene_changed fires")
		assert_true(seen[0]["world"] == world, "new world current when scene_changed fires")
	assert_eq(locks, [true, false] as Array[bool], "lock on then off, once each")
	assert_false(GameState.is_input_locked())
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0, "faded back in")
	await _tree().process_frame
	assert_false(is_instance_valid(old_world), "old world freed")
	assert_true(is_instance_valid(player), "player survived the swap")
	var doors: Array[Node] = _doors(world)
	assert_eq(doors.size(), 1, "one door in the neighborhood")
	if doors.size() == 1:
		assert_eq(doors[0].get("cells"), [_marker(NEIGHBORHOOD_MAP, "door:player_house")] as Array[Vector2i])
		assert_eq(doors[0].get("router"), router, "door holds its router")
	await _cleanup(router)


func test_first_transition_skips_fade_out_and_starts_black() -> void:
	var router: SceneRouterScript = _router()
	var alphas: Array[float] = []
	var on_changed := func(_id: String) -> void: alphas.append(router.get_fade_alpha())
	Events.scene_changed.connect(on_changed)
	var state: Dictionary = {"done": false}
	var run := func() -> void:
		await router.go_to("house", "start")
		state["done"] = true
	run.call()
	# No fade-out: the swap happened synchronously, before the first await.
	assert_eq(router.get_current_scene_id(), "house", "swapped without a fade-out")
	assert_eq(router.get_fade_alpha(), 1.0, "overlay snapped to black")
	assert_true(await _wait_until(func() -> bool: return state["done"]), "finished in time")
	Events.scene_changed.disconnect(on_changed)
	assert_eq(alphas, [1.0] as Array[float])
	assert_eq(router.get_fade_alpha(), 0.0)
	var fade: CanvasLayer = router.get_node("Fade") as CanvasLayer
	assert_eq(fade.layer, SceneRouterScript.FADE_LAYER)
	var rect: ColorRect = fade.get_node("Overlay") as ColorRect
	assert_eq(rect.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(rect.anchor_right, 1.0, "full rect")
	assert_eq(rect.anchor_bottom, 1.0, "full rect")
	await _cleanup(router)


func test_unknown_scene_or_spawn_errors_and_changes_nothing() -> void:
	var router: SceneRouterScript = _router()
	# Before any world exists.
	assert_false(await _go(router, "attic", "start"), "unknown scene refused")
	assert_eq(router.get_world(), null, "no world loaded")
	assert_false(router.get_player().is_inside_tree(), "player not placed")
	assert_true(await _go(router, "house", "start"))
	var world: Node = router.get_world()
	var cell: Vector2i = _mover(router).cell
	var errors_before: int = router.get_errors().size()
	var events: Array = []
	var on_changed := func(id: String) -> void: events.append(id)
	var on_lock := func(locked: bool) -> void: events.append(locked)
	Events.scene_changed.connect(on_changed)
	Events.input_lock_changed.connect(on_lock)
	assert_false(await _go(router, "attic", "start"), "unknown scene_id")
	assert_false(await _go(router, "house", "chimney"), "unknown spawn_id")
	assert_false(await _go(router, "neighborhood", "start"), "spawn of another scene")
	Events.scene_changed.disconnect(on_changed)
	Events.input_lock_changed.disconnect(on_lock)
	var errors: PackedStringArray = router.get_errors()
	assert_eq(errors.size(), errors_before + 3, "each failure recorded")
	_assert_error(errors, ["unknown scene_id \"attic\""])
	_assert_error(errors, ["unknown spawn_id \"chimney\"", "\"house\""])
	_assert_error(errors, ["unknown spawn_id \"start\"", "\"neighborhood\""])
	assert_eq(events, [], "no scene_changed, no lock change")
	assert_true(router.get_world() == world, "world unchanged")
	assert_eq(router.get_current_scene_id(), "house")
	assert_eq(_mover(router).cell, cell, "player unchanged")
	assert_eq(router.get_player().get_parent(), world.get_node("Actors"))
	assert_false(GameState.is_input_locked(), "no lock")
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0, "no fade")
	assert_eq(_host.get_child_count(), 1, "no stray world instance")
	await _cleanup(router)


func test_reentry_is_refused_during_a_transition() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to("neighborhood", "from_house")
		state["done"] = true
	run.call()
	assert_true(router.is_transitioning())
	var second: bool = await router.go_to("house", "from_outside")
	assert_false(second, "second go_to refused")
	assert_true(await _wait_until(func() -> bool: return state["done"]), "first finished in time")
	assert_true(state["ok"])
	assert_eq(router.get_current_scene_id(), "neighborhood", "the first transition won")
	assert_false(GameState.is_input_locked())
	await _cleanup(router)


func test_spawn_on_a_solid_cell_is_refused_before_any_change() -> void:
	var router: SceneRouterScript = _router(SOLID_SPAWN_REGISTRY_PATH)
	assert_eq(router.get_errors(), PackedStringArray(), "fixture registry is valid (solidity is go_to's check)")
	assert_true(await _go(router, "house", "start"))
	var world: Node = router.get_world()
	var player: Node2D = router.get_player()
	var cell: Vector2i = _mover(router).cell
	var actor: Node2D = _bare_actor("Companion")
	world.get_node("Actors").add_child(actor)
	router.add_persistent_actor(actor)
	var events: Array = []
	var on_changed := func(id: String) -> void: events.append(id)
	var on_lock := func(locked: bool) -> void: events.append(locked)
	Events.scene_changed.connect(on_changed)
	Events.input_lock_changed.connect(on_lock)
	assert_false(await _go(router, "solid_room", "on_wall"), "spawn on a wall refused")
	Events.scene_changed.disconnect(on_changed)
	Events.input_lock_changed.disconnect(on_lock)
	var wall: Vector2i = _marker(SOLID_SPAWN_MAP, "spawn:on_wall")
	_assert_error(router.get_errors(), ["solid_room", "on_wall", str(wall), "solid"])
	assert_eq(events, [], "no scene_changed, no lock change")
	assert_true(router.get_world() == world, "old world still current")
	assert_true(world.is_inside_tree(), "old world still in the tree")
	assert_eq(world.get_parent(), _host)
	assert_eq(router.get_current_scene_id(), "house")
	assert_eq(player.get_parent(), world.get_node("Actors"), "player still in the old world")
	assert_eq(_mover(router).cell, cell, "player cell unchanged")
	assert_eq((world.call("get_grid") as WorldGrid).get_occupant(cell), player, "still on the old grid")
	assert_eq(actor.get_parent(), world.get_node("Actors"), "persistent actor untouched")
	assert_false(GameState.is_input_locked(), "no lock held")
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0, "no fade")
	assert_eq(_host.get_child_count(), 1, "the new world was not added")
	# The scene itself is fine: its walkable spawn works.
	assert_true(await _go(router, "solid_room", "open"), "walkable spawn in the same scene")
	assert_eq(_mover(router).cell, _marker(SOLID_SPAWN_MAP, "spawn:open"))
	router.remove_persistent_actor(actor)
	await _cleanup(router)


func test_failed_player_setup_restores_previous_world() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry(REGISTRY_PATH)
	_host = Node2D.new()
	_host.name = "TestWorldHost"
	_tree().root.add_child(_host)
	router.set_world_parent(_host)
	var player: Node2D = PlayerScene.instantiate()
	player.set_script(RefusingPlacedPlayer)
	router.set_player(player)
	assert_true(await _go(router, "house", "start"), "setup accepted: success")
	var old_world: Node = router.get_world()
	var old_grid: WorldGrid = old_world.call("get_grid")
	var old_cell: Vector2i = _mover(router).cell
	assert_true(_mover(router).place(old_cell, Vector2i.RIGHT))
	var old_door: Node = _doors(old_world)[0]
	var camera: FollowCamera = router.get_camera()
	player.set("refuse", true)
	var changes: Array[String] = []
	var on_changed := func(id: String) -> void: changes.append(id)
	Events.scene_changed.connect(on_changed)
	var ok: bool = await _go(router, "neighborhood", "from_house")
	Events.scene_changed.disconnect(on_changed)
	assert_false(ok, "setup refused: go_to reports failure")
	assert_eq(player.get("setup_calls"), 2, "setup was attempted")
	_assert_error(router.get_errors(), ["neighborhood", "player setup failed"])
	assert_eq(changes, [] as Array[String], "no scene_changed on rollback")
	assert_true(router.get_world() == old_world)
	assert_eq(router.get_current_scene_id(), "house")
	assert_eq(old_world.get_parent(), _host)
	assert_true(old_world.is_inside_tree())
	assert_eq(_mover(router).get_grid(), old_grid)
	assert_eq(_mover(router).cell, old_cell)
	assert_eq(_mover(router).facing, Vector2i.RIGHT)
	assert_eq(old_grid.get_occupant(old_cell), player)
	assert_eq(old_door.get_parent(), old_world)
	assert_true(old_door.is_in_group(Door.DOOR_GROUP))
	assert_eq(camera.get_target(), player)
	assert_eq(camera.map_rect, HOUSE_FRAMED_PX, "the old (framed) house's camera rect is restored")
	assert_eq(camera.zoom, Vector2(HOUSE_ZOOM, HOUSE_ZOOM), "and its zoom")
	assert_eq(_host.get_child_count(), 1, "failed new world freed")
	assert_false(GameState.is_input_locked(), "scene_transition lock released")
	assert_false(GameState.get_input_lock_reasons().has("scene_transition"))
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0, "fade ended")
	await _cleanup(router)


func test_ready_occupant_on_spawn_rolls_back_usable_world() -> void:
	var router: SceneRouterScript = _router(OCCUPIED_SPAWN_REGISTRY_PATH)
	assert_eq(router.get_errors(), PackedStringArray(), "fixture registry valid")
	assert_true(await _go(router, "house", "start"))
	var old_world: Node = router.get_world()
	var old_grid: WorldGrid = old_world.call("get_grid")
	var player: Node2D = router.get_player()
	var old_cell: Vector2i = _mover(router).cell
	var actor: Node2D = _bare_actor("Companion")
	old_world.get_node("Actors").add_child(actor)
	var actor_mover: GridMover = actor.get_node("GridMover") as GridMover
	var actor_cell: Vector2i = Vector2i(2, 2)
	assert_true(actor_mover.setup(old_grid, actor_cell, Vector2i.LEFT))
	router.add_persistent_actor(actor)
	var old_door: Node = _doors(old_world)[0]
	var camera: FollowCamera = router.get_camera()
	var old_limits: Rect2i = Rect2i(Vector2i(camera.limit_left, camera.limit_top),
			Vector2i(camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top))
	var changes: Array[String] = []
	var on_changed := func(id: String) -> void: changes.append(id)
	Events.scene_changed.connect(on_changed)
	var ok: bool = await _go(router, "occupied_room", "start")
	Events.scene_changed.disconnect(on_changed)
	assert_false(ok, "spawn claimed on ready refuses player setup")
	_assert_error(router.get_errors(), ["occupied_room", "player setup failed"])
	assert_eq(changes, [] as Array[String])
	assert_true(router.get_world() == old_world)
	assert_eq(router.get_current_scene_id(), "house")
	assert_eq(old_world.get_parent(), _host)
	assert_true(old_world.is_inside_tree())
	assert_eq(_host.get_child_count(), 1, "failed new world freed")
	assert_eq(player.get_parent(), old_world.get_node("Actors"))
	assert_eq(_mover(router).get_grid(), old_grid)
	assert_eq(_mover(router).cell, old_cell)
	assert_eq(_mover(router).facing, Vector2i.DOWN)
	assert_eq(old_grid.get_occupant(old_cell), player)
	assert_eq(actor.get_parent(), old_world.get_node("Actors"))
	assert_eq(actor_mover.get_grid(), old_grid)
	assert_eq(actor_mover.cell, actor_cell)
	assert_eq(actor_mover.facing, Vector2i.LEFT)
	assert_eq(old_grid.get_occupant(actor_cell), actor)
	assert_eq(old_door.get_parent(), old_world)
	assert_true(old_door.is_in_group(Door.DOOR_GROUP))
	assert_eq(camera.get_target(), player)
	assert_eq(camera.map_rect, HOUSE_PX)
	assert_eq(Rect2i(Vector2i(camera.limit_left, camera.limit_top),
			Vector2i(camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top)), old_limits)
	assert_false(GameState.is_input_locked())
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0)
	assert_true(_mover(router).try_step(Vector2i.RIGHT), "player can step after rollback")
	assert_true(await _wait_until(func() -> bool: return not _mover(router).is_moving()))
	assert_eq(_mover(router).cell, old_cell + Vector2i.RIGHT)
	assert_eq(old_grid.get_occupant(old_cell + Vector2i.RIGHT), player)
	await _cleanup(router)


func test_first_setup_failure_leaves_no_world() -> void:
	var router: SceneRouterScript = _router(OCCUPIED_SPAWN_REGISTRY_PATH)
	var player: Node2D = router.get_player()
	var changes: Array[String] = []
	var on_changed := func(id: String) -> void: changes.append(id)
	Events.scene_changed.connect(on_changed)
	assert_false(await _go(router, "occupied_room", "start"))
	Events.scene_changed.disconnect(on_changed)
	assert_true(router.get_world() == null)
	assert_eq(router.get_current_scene_id(), "")
	assert_eq(_host.get_child_count(), 0, "failed world freed")
	assert_true(player.get_parent() == null)
	assert_false(player.is_inside_tree())
	assert_eq(changes, [] as Array[String])
	assert_false(GameState.is_input_locked())
	assert_false(router.is_transitioning())
	assert_eq(router.get_fade_alpha(), 0.0)
	await _cleanup(router)


# --- Doors ---

func test_step_door_round_trip_house_neighborhood_house() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "from_outside"))
	var changes: Array[String] = []
	var on_changed := func(id: String) -> void: changes.append(id)
	Events.scene_changed.connect(on_changed)

	assert_true(_mover(router).try_step(Vector2i.DOWN), "step onto the front door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "neighborhood" and not router.is_transitioning()),
		"door led outside")
	assert_eq(_mover(router).cell, _marker(NEIGHBORHOOD_MAP, "spawn:from_house"))
	assert_eq(_mover(router).facing, Vector2i.DOWN)
	await _frames(5)
	assert_eq(changes, ["neighborhood"] as Array[String], "arriving next to the door doesn't re-trigger it")

	assert_true(_mover(router).try_step(Vector2i.UP), "step onto the player's house door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "house" and not router.is_transitioning()),
		"door led back inside")
	assert_eq(_mover(router).cell, _marker(HOUSE_MAP, "spawn:from_outside"))
	assert_eq(_mover(router).facing, Vector2i.UP)
	await _frames(5)
	Events.scene_changed.disconnect(on_changed)
	assert_eq(changes, ["neighborhood", "house"] as Array[String], "exactly one transition per door")
	assert_false(GameState.is_input_locked())
	await _cleanup(router)


func test_step_door_does_not_fire_while_input_locked() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "from_outside"))
	GameState.push_input_lock(TEST_LOCK)
	assert_true(_mover(router).try_step(Vector2i.DOWN), "code-driven step ignores the lock (D-021)")
	assert_true(await _wait_until(func() -> bool: return not _mover(router).is_moving()), "step finished")
	await _frames(3)
	GameState.pop_input_lock(TEST_LOCK)
	assert_eq(router.get_current_scene_id(), "house", "locked: door didn't fire")
	assert_false(router.is_transitioning())
	await _cleanup(router)


func test_interact_door_fires_only_on_interaction_requested_for_it() -> void:
	var router: SceneRouterScript = _router(INTERACT_REGISTRY_PATH)
	assert_eq(router.get_errors(), PackedStringArray(), "fixture registry is valid")
	assert_true(await _go(router, "house", "from_outside"))
	var doors: Array[Node] = _doors(router.get_world())
	assert_eq(doors.size(), 1)
	var door: Node = doors[0]
	assert_true(door.call("is_interact_trigger"))
	assert_true(door.is_in_group(Door.DOOR_GROUP), "findable by T11")
	assert_eq(door.get("cells"), [_marker(HOUSE_MAP, "door:front")] as Array[Vector2i])

	assert_true(_mover(router).try_step(Vector2i.DOWN), "walk onto the interact door")
	assert_true(await _wait_until(func() -> bool: return not _mover(router).is_moving()), "step finished")
	await _frames(3)
	assert_eq(router.get_current_scene_id(), "house", "stepping doesn't fire an interact door")

	var other := Node.new()
	Events.interaction_requested.emit(other)
	other.free()
	await _frames(2)
	assert_eq(router.get_current_scene_id(), "house", "another target doesn't fire it")

	GameState.push_input_lock(TEST_LOCK)
	Events.interaction_requested.emit(door)
	GameState.pop_input_lock(TEST_LOCK)
	await _frames(2)
	assert_eq(router.get_current_scene_id(), "house", "doesn't fire while input is locked")
	assert_false(router.is_transitioning())

	Events.interaction_requested.emit(door)
	assert_true(router.is_transitioning(), "fires on interaction_requested(door)")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "neighborhood" and not router.is_transitioning()),
		"interact door led outside")
	assert_eq(_mover(router).cell, _marker(NEIGHBORHOOD_MAP, "spawn:from_house"))
	await _cleanup(router)


# --- Camera ---

func test_camera_position_centers_small_maps() -> void:
	for target: Vector2 in [Vector2(8, 8), Vector2(112, 80), Vector2(216, 152), Vector2(-500, 900)]:
		assert_eq(FollowCamera.compute_position(target, HOUSE_PX, VIEW), Vector2(112, 80),
				"house 224x160 < 480x270 is centered for target %s" % [target])
	var offset_map: Rect2 = Rect2(100, 50, 224, 160)
	assert_eq(FollowCamera.compute_position(Vector2(0, 0), offset_map, VIEW), Vector2(212, 130), "offset map center")
	var exact: Rect2 = Rect2(Vector2.ZERO, VIEW)
	assert_eq(FollowCamera.compute_position(Vector2(10, 260), exact, VIEW), Vector2(240, 135), "map == view: fixed")


func test_camera_position_follows_and_clamps_large_maps() -> void:
	var cases: Array = [
		[Vector2(320, 192), Vector2(320, 192)],   # middle: follows exactly
		[Vector2(88, 104), Vector2(240, 135)],    # neighborhood spawn: top-left clamp
		[Vector2(8, 8), Vector2(240, 135)],       # corner
		[Vector2(632, 376), Vector2(400, 249)],   # bottom-right corner
		[Vector2(300, 376), Vector2(300, 249)],   # bottom edge, x follows
		[Vector2(632, 200), Vector2(400, 200)],   # right edge, y follows
	]
	for c: Array in cases:
		assert_eq(FollowCamera.compute_position(c[0], NEIGHBORHOOD_PX, VIEW), c[1], "neighborhood target %s" % [c[0]])
	# Mixed: wider than the view, shorter than it -> x follows, y centered.
	var strip: Rect2 = Rect2(0, 0, 640, 160)
	assert_eq(FollowCamera.compute_position(Vector2(500, 8), strip, VIEW), Vector2(400, 80))
	assert_eq(FollowCamera.compute_position(Vector2(300, 150), strip, VIEW), Vector2(300, 80))


func test_camera_limits() -> void:
	assert_eq(FollowCamera.compute_limits(HOUSE_PX, VIEW), Rect2i(-128, -55, 480, 270), "view-sized window centered on the house")
	assert_eq(FollowCamera.compute_limits(NEIGHBORHOOD_PX, VIEW), Rect2i(0, 0, 640, 384), "map edges")
	assert_eq(FollowCamera.compute_limits(Rect2(0, 0, 640, 160), VIEW), Rect2i(0, -55, 640, 270), "mixed")
	assert_eq(FollowCamera.compute_limits(Rect2(16, 32, 640, 384), VIEW), Rect2i(16, 32, 640, 384), "offset map")


func test_camera_follows_player_and_engine_matches_the_math() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var camera: FollowCamera = router.get_camera()
	var player: Node2D = router.get_player()
	assert_eq(camera.get_parent(), player, "camera rides on the player")
	assert_true(camera.is_current(), "camera is current")
	assert_false(camera.position_smoothing_enabled, "no smoothing, so swaps never pan")
	assert_eq(camera.get_view_size(), VIEW / float(HOUSE_ZOOM), "the framed house is seen at zoom 2: half the 480x270 base viewport")
	assert_eq(camera.map_rect, HOUSE_FRAMED_PX)
	await _frames(2)
	assert_eq(camera.get_screen_center_position(),
			FollowCamera.compute_position(player.global_position, HOUSE_FRAMED_PX, VIEW / float(HOUSE_ZOOM)), "the framed house follows the player inside its camera rect")

	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_eq(camera.zoom, Vector2.ONE, "outdoors the zoom is back to 1")
	assert_eq(camera.get_view_size(), VIEW, "and the view is the 480x270 base viewport")
	assert_eq(camera.get_parent(), player, "same camera after the swap")
	assert_true(camera.is_current())
	assert_eq(camera.map_rect, NEIGHBORHOOD_MAP_PX, "map rect updated on swap")
	assert_eq(camera.get_screen_center_position(),
			FollowCamera.compute_position(player.global_position, NEIGHBORHOOD_MAP_PX, VIEW), "snapped on swap")
	for cell: Vector2i in [Vector2i(20, 12), Vector2i(38, 21), Vector2i(1, 7), Vector2i(10, 9)]:
		assert_true(_mover(router).place(cell), "place at %s" % [cell])
		await _frames(2)
		assert_eq(camera.get_screen_center_position(),
				FollowCamera.compute_position(player.global_position, NEIGHBORHOOD_MAP_PX, VIEW),
				"engine center matches compute_position at %s" % [cell])
	await _cleanup(router)


# --- The autoload ---

func test_real_autoload_is_idle_until_go_to() -> void:
	assert_eq(SceneRouter.get_script(), SceneRouterScript)
	assert_eq(SceneRouter.get_world(), null, "no world at boot")
	assert_eq(SceneRouter.get_current_scene_id(), "")
	assert_false(SceneRouter.is_transitioning())
	assert_eq(SceneRouter.get_child_count(), 0, "no world host, fade overlay or camera yet")
	assert_eq(SceneRouter.get("_player"), null, "no player yet")
	assert_eq(SceneRouter.fade_time, 0.25, "default fade time")


# --- Persistent actors (T10, D-024) ---

## A bare actor (Node2D + GridMover), not in the tree and not on a grid.
func _bare_actor(actor_name: String) -> Node2D:
	var actor := Node2D.new()
	actor.name = actor_name
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	actor.add_child(mover)
	return actor


func test_persistent_actors_travel_with_the_player_unplaced() -> void:
	var router: SceneRouterScript = _router()
	var actor: Node2D = _bare_actor("Companion")
	router.add_persistent_actor(actor)
	router.add_persistent_actor(actor)
	router.add_persistent_actor(router.get_player())  # refused with a warning: the player travels anyway
	assert_eq(router.get_persistent_actors(), [actor] as Array[Node], "registered once, player refused")
	var seen: Array = []
	var on_changed := func(_id: String) -> void:
		var world: Node = router.get_world()
		seen.append({"in_actors": actor.get_parent() == world.get_node("Actors"),
				"grid": (actor.get_node("GridMover") as GridMover).get_grid(),
				"player_placed": _mover(router).get_grid() == world.call("get_grid")})
	Events.scene_changed.connect(on_changed)
	assert_true(await _go(router, "house", "start"), "first go_to")
	var house: Node = router.get_world()
	assert_eq(actor.get_parent(), house.get_node("Actors"), "joined the first world")
	var mover: GridMover = actor.get_node("GridMover") as GridMover
	assert_true(mover.setup(house.call("get_grid"), Vector2i(2, 2)), "its owner places it")
	var house_grid: WorldGrid = house.call("get_grid")

	assert_true(await _go(router, "neighborhood", "from_house"))
	Events.scene_changed.disconnect(on_changed)
	var world: Node = router.get_world()
	assert_true(is_instance_valid(actor), "survived the swap")
	assert_eq(actor.get_parent(), world.get_node("Actors"), "moved to the new Actors")
	var actors: Array[Node] = world.get_node("Actors").get_children()
	assert_true(actors.find(actor) > actors.find(router.get_player()), "after the player")
	assert_false(house_grid.has_actor(actor), "released the old grid")
	assert_eq(mover.get_grid(), null, "not placed by the router")
	assert_eq(seen.size(), 2)
	for s: Dictionary in seen:
		assert_true(s["in_actors"], "in the new Actors when scene_changed fires")
		assert_eq(s["grid"], null, "unplaced when scene_changed fires")
		assert_true(s["player_placed"], "the player is already placed")
	await _tree().process_frame
	assert_false(is_instance_valid(house), "old world freed")
	assert_true(is_instance_valid(actor), "the actor was not freed with it")

	# Removed: it stays behind and is freed with its world.
	router.remove_persistent_actor(actor)
	assert_eq(router.get_persistent_actors(), [] as Array[Node])
	assert_true(await _go(router, "house", "from_outside"))
	await _tree().process_frame
	assert_false(is_instance_valid(actor), "left behind and freed with the old world")
	await _cleanup(router)


func test_freed_persistent_actor_is_dropped() -> void:
	var router: SceneRouterScript = _router()
	var actor: Node2D = _bare_actor("Gone")
	router.add_persistent_actor(actor)
	actor.free()
	assert_eq(router.get_persistent_actors(), [] as Array[Node], "freed actors are not listed")
	assert_true(await _go(router, "house", "start"), "a freed actor doesn't break the swap")
	await _cleanup(router)
