## npc-m1 T7: the NpcDirector spawner. Covers entering a scene (one NPC at its route start,
## watching the player, in the world's Actors), leaving it (freed with the old world, the old
## grid vacated, dropped from get_npcs()), entering again repeatedly, duplicate scene_changed /
## spawn_for / a second director (still one), a first route cell that's taken (the next free
## waypoint and its start_index) or all of them (nothing, an error), door / spawn / solid cells
## never used (cell routes on the marker-less graybox_map.json, G1), a foreign router's swap
## ignored, a failed transition rolled back through the director (no new NPC, the old one back
## on a's grid, T6), and the REAL neighborhood entered and
## re-entered (Emma at (8, 14), no errors). F2: NpcDB load errors forwarded into get_errors()
## once (an injected db with one bad file, the lazy default), and a route with a walled-off
## waypoint (one reachability error, still spawned).
## Fixtures: tests/fixtures/npc/director_scenes.json (scenes a, other, claimed) and the NPC data
## dir tests/fixtures/npc/director/ (walker in scene a; stray in an unentered scene); F2 adds
## tests/fixtures/npc/director_db_errors/ and tests/fixtures/npc/maps/walled_map.json. Every test
## uses FRESH SceneRouter(s) (tiny fade, own world parent, own player) and a fresh ui.gd set on
## the director (so every NPC's Interactable uses it); the real-world test also injects it into
## every world Interactable, so the UI autoload stays idle. GameState is restored, everything
## created is freed, and every await has a time budget.
extends "res://tests/test_case.gd"

const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

const REGISTRY: String = "res://tests/fixtures/npc/director_scenes.json"
const NPC_DIR: String = "res://tests/fixtures/npc/director/"
## F2: one valid NPC (fine) and one bad file (broken.json, no name).
const DB_ERRORS_DIR: String = "res://tests/fixtures/npc/director_db_errors/"
## F2: waypoint:c (7, 4) walled off from waypoint:a (1, 1) and waypoint:b (4, 1).
const WALLED_MAP: String = "res://tests/fixtures/npc/maps/walled_map.json"
## G1: no waypoint:* markers, so routes use cells. Same wall (2, 2), door:test (6, 3) and
## spawn:test (7, 4) cells as contract_map.json.
const GRAYBOX_MAP: String = "res://tests/fixtures/npc/maps/graybox_map.json"
const WALLED_A: Vector2i = Vector2i(1, 1)
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 5000
const NO_CELL: Vector2i = WorldGrid.NO_CELL
## contract_map.json cells.
const A: Vector2i = Vector2i(1, 1)  # waypoint:a (face right)
const B: Vector2i = Vector2i(4, 1)  # waypoint:b (no face)
const C: Vector2i = Vector2i(8, 1)  # waypoint:c (face up)
const WALL: Vector2i = Vector2i(2, 2)
const DOOR: Vector2i = Vector2i(6, 3)
const SPAWN: Vector2i = Vector2i(7, 4)  # spawn:test, the player's cell in scene a
## The real neighborhood (data/maps/neighborhood.json, data/npcs/emma.json).
const HOOD_FROM_HOUSE: Vector2i = Vector2i(5, 6)
const EMMA_BENCH: Vector2i = Vector2i(14, 16)  # waypoint:park_bench (world-m1)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestNpcDirectorUI"
	_tree().root.add_child(ui)
	return ui


func _fixture_db() -> NpcDB:
	var db: NpcDB = NpcDB.load_dir(NPC_DIR)
	assert_eq(db.get_errors(), PackedStringArray(), "the fixture NPC dir loads")
	assert_eq(db.list_ids(), PackedStringArray(["stray", "walker"]))
	return db


## A fresh router (tiny fade, own world parent, own player with fast steps) in the tree.
## Returns {router, host, player}. `registry` "" = the default data/scenes.json.
func _router(registry: String = REGISTRY, label: String = "A") -> Dictionary:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "TestNpcDirectorRouter" + label
	router.fade_time = FADE
	_tree().root.add_child(router)
	if registry.is_empty():
		assert_true(router.load_registry(), "default registry loads")
	else:
		assert_true(router.load_registry(registry), "fixture registry loads")
	assert_eq(router.get_errors(), PackedStringArray())
	var host := Node2D.new()
	host.name = "TestNpcDirectorHost" + label
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: Node2D = PlayerScene.instantiate()
	player.call("get_mover").step_time = STEP
	router.set_player(player)
	return {"router": router, "host": host, "player": player}


## A director in the tree bound to `router`, with `ui` and `db` injected (db null = default).
func _director(router: Node, ui: Node, db: NpcDB, label: String = "") -> NpcDirector:
	var director: NpcDirector = NpcDirector.new()
	director.name = "TestNpcDirector" + label
	director.router = router
	director.ui = ui
	director.db = db
	_tree().root.add_child(director)
	return director


## Frees what a router test made (worlds, NPCs and the player go with the host).
func _teardown(setups: Array, others: Array) -> void:
	for s: Dictionary in setups:
		(s["host"] as Node).queue_free()
		(s["router"] as Node).queue_free()
	for n: Variant in others:
		if is_instance_valid(n):
			(n as Node).queue_free()
	await _frames(2)


## Runs router.go_to with a time budget. Returns its result (false on timeout, plus a failure).
func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]),
			"go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


## The live NpcActor children of `world`'s Actors with `npc_id`.
func _npcs_in(world: Node, npc_id: String) -> Array:
	var out: Array = []
	if world == null or not is_instance_valid(world):
		return out
	for child: Node in world.get_node("Actors").get_children():
		if child.get_script() == NpcActor and not child.is_queued_for_deletion() \
				and child.call("get_npc_id") == npc_id:
			out.append(child)
	return out


## Asserts exactly one walker in `world`, on `cell` with `start_index`, watching `player`.
func _assert_one_walker(director: NpcDirector, world: Node, player: Node, ui: Node,
		cell: Vector2i, start_index: int, facing: Vector2i, label: String) -> NpcActor:
	var found: Array = _npcs_in(world, "walker")
	assert_eq(found.size(), 1, "%s: exactly one walker in the world's Actors" % label)
	assert_eq(director.get_npcs().size(), 1, "%s: the director has one live NPC" % label)
	if found.size() != 1:
		return null
	var npc: NpcActor = found[0]
	assert_true(director.get_npc("walker") == npc, "%s: get_npc finds it" % label)
	var grid: WorldGrid = world.call("get_grid")
	assert_true(npc.is_placed(), "%s: placed" % label)
	assert_eq(npc.get_mover().get_grid(), grid, "%s: on the world's grid" % label)
	assert_eq(grid.get_cell(npc), cell, "%s: on %s" % [label, cell])
	assert_eq(npc.get_mover().facing, facing, "%s: facing" % label)
	assert_eq(npc.get_start_index(), start_index, "%s: start_index" % label)
	assert_true(npc.ui == ui, "%s: the director's ui" % label)
	assert_true(npc.get_interactable().ui == ui, "%s: its Interactable uses the director's ui" % label)
	if player != null:
		assert_true(npc.get_watched() == player.call("get_mover"), "%s: watching the player" % label)
		assert_eq(npc.get_player_cell(), (player.call("get_mover") as GridMover).cell,
				"%s: sees the player's cell" % label)
	return npc


## An actor with a GridMover (a bare one, or the player scene) on `grid` at `cell`.
func _occupant(parent: Node, grid: WorldGrid, cell: Vector2i, use_player: bool = false) -> Node2D:
	var actor: Node2D
	var mover: GridMover
	if use_player:
		actor = PlayerScene.instantiate()
		parent.add_child(actor)
		mover = actor.call("get_mover")
	else:
		actor = Node2D.new()
		actor.name = "Occupant"
		mover = GridMover.new()
		mover.name = "GridMover"
		actor.add_child(mover)
		parent.add_child(actor)
	assert_true(mover.setup(grid, cell), "occupant set up at %s" % [cell])
	return actor


# --- Enter / leave / re-enter ------------------------------------------------------------------

func test_entering_a_scene_spawns_its_npc_at_the_route_start_watching_the_player() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _ui()
	var s: Dictionary = _router()
	var router: SceneRouterScript = s["router"]
	var director: NpcDirector = _director(router, ui, _fixture_db())
	assert_true(director.get_router() == router, "the injected router")
	assert_eq(director.get_npcs(), [], "nothing before the first swap")
	assert_true(await _go(router, "a", "test"), "entered a")
	var world: Node = router.get_world()
	assert_eq((s["player"].call("get_mover") as GridMover).cell, SPAWN)
	var npc: NpcActor = _assert_one_walker(director, world, s["player"], ui, A, 0, Vector2i.RIGHT, "enter")
	if npc != null:
		assert_eq(npc.get_parent(), world.get_node("Actors"), "under the world's Actors")
		assert_eq(npc.scene_file_path, NpcDirector.NPC_SCENE_PATH, "instanced from npc.tscn")
		assert_eq(npc.get_avoid(), NpcActor.reserved_cells(world), "avoids the door / spawn cells")
		assert_eq(npc.get_waypoints().size(), 3, "the resolved route")
		assert_eq(npc.get_def()["name"], "Walker")
	assert_eq(_npcs_in(world, "stray"), [], "an NPC of another scene is not spawned")
	assert_eq(director.get_npc("stray"), null)
	assert_eq(director.get_errors(), PackedStringArray(), "no errors")
	assert_false(UI.is_built(), "the UI autoload stays idle")
	await _teardown([s], [director, ui])
	GameState.new_game()
	GameState.from_dict(saved)


func test_leaving_frees_and_vacates_and_re_entering_spawns_exactly_one_again() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _ui()
	var s: Dictionary = _router()
	var router: SceneRouterScript = s["router"]
	var player: Node2D = s["player"]
	var director: NpcDirector = _director(router, ui, _fixture_db())
	for i: int in 3:
		var label: String = "entry %d" % (i + 1)
		assert_true(await _go(router, "a", "test"), "%s: entered a" % label)
		var world: Node = router.get_world()
		var npc: NpcActor = _assert_one_walker(director, world, player, ui, A, 0, Vector2i.RIGHT, label)
		if npc == null:
			break
		var old_grid: WorldGrid = world.call("get_grid")  # kept alive by this reference
		var npc_id: int = npc.get_instance_id()  # lambdas must not capture a freed node
		var world_id: int = world.get_instance_id()
		var cell: Vector2i = npc.get_mover().cell
		assert_eq(old_grid.get_occupant(cell), npc)
		# During the swap (old world detached, queued, not yet freed) the NPC is still valid:
		# it must already be off the old grid. A freed object can't be passed to has_actor().
		var during: Dictionary = {}
		var probe := func(_scene_id: String) -> void:
			if router.is_transitioning() and is_instance_id_valid(npc_id):
				var live: Object = instance_from_id(npc_id)
				during["has_actor"] = old_grid.has_actor(live)
				during["in_tree"] = (live as Node).is_inside_tree()
		Events.scene_changed.connect(probe)
		var left: bool = await _go(router, "other", "test")
		Events.scene_changed.disconnect(probe)
		assert_true(left, "%s: left to other" % label)
		assert_eq(during, {"has_actor": false, "in_tree": false},
				"%s: during the swap the NPC is out of the tree and off the old grid" % label)
		assert_true(await _wait_until(func() -> bool: return not is_instance_id_valid(world_id)),
				"%s: the old world was freed in time" % label)
		assert_false(is_instance_id_valid(npc_id), "%s: the NPC was freed with it" % label)
		assert_eq(old_grid.get_occupant(cell), null, "%s: its last cell is empty" % label)
		assert_eq(director.get_npcs(), [], "%s: dropped from get_npcs()" % label)
		assert_eq(director.get_npc("walker"), null, "%s: get_npc is null" % label)
		assert_eq(_npcs_in(router.get_world(), "walker"), [], "%s: none in the other scene" % label)
	assert_eq(director.get_errors(), PackedStringArray(), "no errors")
	await _teardown([s], [director, ui])
	GameState.new_game()
	GameState.from_dict(saved)


# --- No duplicates -----------------------------------------------------------------------------

func test_repeated_scene_changed_spawn_for_and_a_second_director_keep_one_instance() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _ui()
	var s: Dictionary = _router()
	var router: SceneRouterScript = s["router"]
	var db: NpcDB = _fixture_db()
	var director: NpcDirector = _director(router, ui, db, "1")
	var second: NpcDirector = _director(router, ui, db, "2")
	# A late listener runs during the same transition (after both directors) and repeats it.
	var repeats: Array = []
	var again := func(scene_id: String) -> void:
		if router.is_transitioning():
			director._on_scene_changed(scene_id)
			repeats.append(director.spawn_for(scene_id, router.get_world()))
			repeats.append(second.spawn_for(scene_id, router.get_world()))
	Events.scene_changed.connect(again)
	var ok: bool = await _go(router, "a", "test")
	Events.scene_changed.disconnect(again)
	assert_true(ok, "entered a")
	assert_eq(repeats, [[], []], "the repeats spawned nothing")
	var world: Node = router.get_world()
	assert_eq(_npcs_in(world, "walker").size(), 1, "one walker despite two directors and repeats")
	assert_eq(director.get_npcs().size() + second.get_npcs().size(), 1, "spawned by one director only")
	assert_eq(director.get_npcs().size(), 1, "the first-connected director spawned it")
	assert_eq(director.spawn_for("a", world), [], "a later spawn_for adds nothing")
	assert_eq(second.spawn_for("a", world), [])
	assert_eq(_npcs_in(world, "walker").size(), 1, "still one")
	assert_eq(director.get_errors(), PackedStringArray(), "a duplicate is skipped, not an error")
	assert_eq(second.get_errors(), PackedStringArray())
	await _teardown([s], [director, second, ui])
	GameState.new_game()
	GameState.from_dict(saved)


# --- Bad placements ----------------------------------------------------------------------------

func test_first_route_cell_taken_spawns_at_the_next_free_waypoint() -> void:
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()  # never in a world: no player watched
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	var grid: WorldGrid = world.call("get_grid")
	var director: NpcDirector = _director(router, ui, _fixture_db())
	# A player stands on waypoint:a: its cell is never used.
	var player: Node2D = _occupant(world.get_node("Actors"), grid, A, true)
	var spawned: Array = director.spawn_for("a", world)
	assert_eq(spawned.size(), 1, "spawned one")
	var npc: NpcActor = _assert_one_walker(director, world, null, ui, B, 1, Vector2i.DOWN, "A taken")
	assert_true(npc != null and spawned[0] == npc, "returned the spawned NPC")
	assert_eq(grid.get_cell(player), A, "the player keeps its cell")
	if npc != null:
		assert_eq(npc.get_watched(), null, "not the router's world: watches nothing")
	assert_eq(director.get_errors(), PackedStringArray())
	world.free()
	director.free()
	router.free()
	ui.free()


func test_every_route_cell_taken_spawns_nothing_and_reports_an_error() -> void:
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	var grid: WorldGrid = world.call("get_grid")
	var director: NpcDirector = _director(router, ui, _fixture_db())
	for cell: Vector2i in [A, B, C]:
		_occupant(world.get_node("Actors"), grid, cell)
	assert_eq(director.spawn_for("a", world), [], "nothing spawned")
	assert_eq(_npcs_in(world, "walker"), [], "no walker in the world")
	assert_eq(director.get_npcs(), [])
	var errors: PackedStringArray = director.get_errors()
	assert_eq(errors.size(), 1, "one error")
	if errors.size() == 1:
		assert_has(errors[0], "walker")
		assert_has(errors[0], "no route cell is free")
	for cell: Vector2i in [A, B, C]:
		assert_false(grid.get_occupant(cell) is NpcActor, "%s keeps its occupant" % [cell])
	world.free()
	director.free()
	router.free()
	ui.free()


func test_door_spawn_and_solid_cells_are_never_used_and_bad_input_is_reported() -> void:
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()
	var world: Node2D = FixtureWorld.instantiate()
	# The graybox fixture (no waypoint:* markers): explicit cells are only accepted there, and an
	# ASCII marker can't share a door or spawn cell.
	world.set("map_path", GRAYBOX_MAP)  # before the first getter builds it
	_tree().root.add_child(world)
	var grid: WorldGrid = world.call("get_grid")
	assert_true(grid.is_solid(WALL), "the graybox wall")
	# A route that starts on the door, a wall and the spawn cell before its valid waypoints.
	var data: Dictionary = {
		"id": "edgy", "name": "Edgy", "scene": "a",
		"route": [
			{"cell": [DOOR.x, DOOR.y]},
			{"cell": [WALL.x, WALL.y]},
			{"cell": [SPAWN.x, SPAWN.y]},
			{"cell": [C.x, C.y], "wait_s": 30.0},
			{"cell": [A.x, A.y], "wait_s": 30.0},
		],
	}
	var db: NpcDB = NpcDB.from_data(data, "<test_npc_director>")
	assert_eq(db.get_errors(), PackedStringArray(), "the edgy def loads")
	var director: NpcDirector = _director(router, ui, db)
	var spawned: Array = director.spawn_for("a", world)
	assert_eq(spawned.size(), 1)
	if spawned.size() == 1:
		var npc: NpcActor = spawned[0]
		assert_eq(grid.get_cell(npc), C, "the first usable waypoint, not the door / wall / spawn")
		assert_eq(npc.get_start_index(), 0, "index 0 of the resolved route")
		assert_eq(npc.get_waypoints().size(), 2)
		for wp: Dictionary in npc.get_waypoints():
			assert_false(wp["cell"] in [DOOR, WALL, SPAWN], "no reserved or solid cell in the route")
	assert_eq(director.get_errors(), PackedStringArray(), "resolve_route's drops are not spawn errors")
	# A route left with one usable waypoint: an error, nothing spawned.
	var thin: NpcDB = NpcDB.from_data({"id": "thin", "name": "Thin", "scene": "a",
			"route": [{"cell": [DOOR.x, DOOR.y]}, {"cell": [B.x, B.y]}]}, "<test_npc_director>")
	director.db = thin
	assert_eq(director.spawn_for("a", world), [], "an unusable route spawns nothing")
	assert_eq(director.get_errors().size(), 1)
	if director.get_errors().size() == 1:
		assert_has(director.get_errors()[0], "thin")
		assert_has(director.get_errors()[0], "route not usable")
	assert_eq(director.spawn_for("a", null), [], "no world: nothing")
	assert_eq(director.get_errors().size(), 2, "and an error")
	assert_eq(director.spawn_for("nowhere", world), [], "a scene without NPCs: nothing")
	assert_eq(director.get_errors().size(), 2, "and no error")
	world.free()
	director.free()
	router.free()
	ui.free()


# --- Foreign router ----------------------------------------------------------------------------

func test_a_foreign_routers_swap_is_ignored() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _ui()
	var sa: Dictionary = _router(REGISTRY, "A")
	var sb: Dictionary = _router(REGISTRY, "B")
	var director: NpcDirector = _director(sa["router"], ui, _fixture_db())
	assert_true(await _go(sb["router"], "a", "test"), "router B entered a")
	var world_b: Node = (sb["router"] as SceneRouterScript).get_world()
	assert_eq(_npcs_in(world_b, "walker"), [], "nothing spawned in B's world")
	assert_eq(director.get_npcs(), [])
	assert_eq(director.get_errors(), PackedStringArray())
	assert_true(await _go(sa["router"], "a", "test"), "router A entered a")
	var world_a: Node = (sa["router"] as SceneRouterScript).get_world()
	_assert_one_walker(director, world_a, sa["player"], ui, A, 0, Vector2i.RIGHT, "router A")
	assert_eq(_npcs_in(world_b, "walker"), [], "still nothing in B's world")
	await _teardown([sa, sb], [director, ui])
	GameState.new_game()
	GameState.from_dict(saved)


# --- Rollback ----------------------------------------------------------------------------------

func test_a_failed_transition_spawns_nothing_and_the_npc_is_back_on_the_old_grid() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _ui()
	var s: Dictionary = _router()
	var router: SceneRouterScript = s["router"]
	var player: Node2D = s["player"]
	var director: NpcDirector = _director(router, ui, _fixture_db())
	assert_true(await _go(router, "a", "test"), "entered a")
	var world_a: Node = router.get_world()
	var grid: WorldGrid = world_a.call("get_grid")
	var npc: NpcActor = _assert_one_walker(director, world_a, player, ui, A, 0, Vector2i.RIGHT, "before")
	assert_false(await _go(router, "claimed", "test"), "claimed's taken spawn rolls back")
	assert_true(router.get_world() == world_a, "back in a")
	assert_eq(router.get_current_scene_id(), "a")
	if npc != null:
		assert_true(await _wait_until(func() -> bool: return npc.is_placed()), "the NPC is back on the grid in time")
		assert_true(_npcs_in(world_a, "walker") == [npc], "the same single NPC")
		assert_true(director.get_npcs() == [npc], "no new NPC")
		assert_eq(npc.get_mover().get_grid(), grid, "on a's grid")
		assert_eq(grid.get_cell(npc), A, "at its cell")
	var pm: GridMover = player.call("get_mover")
	assert_eq(pm.get_grid(), grid)
	assert_eq(pm.cell, SPAWN, "the player is back on its cell")
	if npc != null:
		assert_true(grid.get_cell(npc) != grid.get_cell(player), "distinct cells")
		assert_true(npc.get_watched() == pm, "still watching the player")
	assert_eq(director.get_errors(), PackedStringArray())
	assert_false(GameState.is_input_locked(), "the transition lock was popped")
	await _teardown([s], [director, ui])
	GameState.new_game()
	GameState.from_dict(saved)


# --- The real neighborhood ---------------------------------------------------------------------

## Points every Interactable under `world` at the fresh UI (test_main_boot's pattern).
func _inject_ui(world: Node, ui: Node) -> void:
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)


func test_the_real_neighborhood_spawns_one_emma_on_every_entry() -> void:
	var saved: Dictionary = GameState.to_dict()
	var autoload_ui_built: bool = UI.is_built()
	var ui: UIScript = _ui()
	var s: Dictionary = _router("", "Real")
	var router: SceneRouterScript = s["router"]
	var player: Node2D = s["player"]
	var pm: GridMover = player.call("get_mover")
	var director: NpcDirector = _director(router, ui, null)
	assert_true(director.get_db().has("emma"), "the default NpcDB has Emma")
	assert_eq(director.get_db().get_errors(), PackedStringArray())
	assert_true(await _go(router, "house", "start"), "entered the house")
	_inject_ui(router.get_world(), ui)
	assert_eq(director.get_npcs(), [], "nobody in the house")
	for i: int in 2:
		var label: String = "neighborhood entry %d" % (i + 1)
		assert_true(await _go(router, "neighborhood", "from_house"), "%s: entered" % label)
		var hood: Node = router.get_world()
		_inject_ui(hood, ui)
		assert_eq(pm.cell, HOOD_FROM_HOUSE, "%s: the player is on spawn:from_house" % label)
		var found: Array = _npcs_in(hood, "emma")
		assert_eq(found.size(), 1, "%s: exactly one Emma" % label)
		assert_eq(director.get_npcs().size(), 2, "%s: the director has Emma and (npc-m4) Mrs. Wilson" % label)
		assert_eq(_npcs_in(hood, "mrs_wilson").size(), 1, "%s: exactly one Mrs. Wilson" % label)
		if found.size() != 1:
			break
		var emma: NpcActor = found[0]
		var grid: WorldGrid = hood.call("get_grid")
		assert_eq(grid.get_cell(emma), EMMA_BENCH, "%s: on her first waypoint (waypoint:park_bench)" % label)
		assert_eq(emma.get_start_index(), 0, "%s: start_index 0" % label)
		assert_eq(emma.get_mover().facing, Vector2i.DOWN, "%s: facing down (her face)" % label)
		assert_true(emma.get_watched() == pm, "%s: watching the player" % label)
		assert_true(emma.ui == ui, "%s: the fresh ui" % label)
		assert_true(grid.get_cell(emma) != pm.cell, "%s: not on the player's cell" % label)
		var emma_id: int = emma.get_instance_id()
		var hood_id: int = hood.get_instance_id()
		var cell: Vector2i = emma.get_mover().cell
		assert_true(await _go(router, "house", "from_outside"), "%s: back into the house" % label)
		_inject_ui(router.get_world(), ui)
		assert_true(await _wait_until(func() -> bool: return not is_instance_id_valid(hood_id)),
				"%s: the neighborhood was freed in time" % label)
		assert_false(is_instance_id_valid(emma_id), "%s: Emma was freed with it" % label)
		assert_eq(grid.get_occupant(cell), null, "%s: her cell was vacated" % label)
		assert_eq(director.get_npcs(), [], "%s: dropped from get_npcs()" % label)
	# F2: also no reachability warning (her route is 4-connected on the real map) and no
	# forwarded NpcDB load error.
	assert_eq(director.get_errors(), PackedStringArray(), "no spawn, reachability or NpcDB errors")
	await _teardown([s], [director, ui])
	GameState.new_game()
	GameState.from_dict(saved)
	assert_eq(UI.is_built(), autoload_ui_built, "UI autoload untouched")


# --- NpcDB errors forwarded (F2) ---------------------------------------------------------------

func test_injected_db_load_errors_are_forwarded_once() -> void:
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	var db: NpcDB = NpcDB.load_dir(DB_ERRORS_DIR)
	assert_eq(db.list_ids(), PackedStringArray(["fine"]), "the valid file still loads")
	var db_errors: PackedStringArray = db.get_errors()
	assert_eq(db_errors.size(), 1, "the fixture dir has one bad file")
	var director: NpcDirector = _director(router, ui, db)
	var errors: PackedStringArray = director.get_errors()
	assert_eq(errors.size(), 1, "injecting the db forwards its one load error")
	if errors.size() == 1 and db_errors.size() == 1:
		assert_eq(errors[0], "NpcDirector: NpcDB: " + db_errors[0], "prefixed as coming from the DB")
		assert_has(errors[0], "broken.json")
	# Using it (get_db, spawning, the same db set again) never forwards it a second time.
	assert_true(director.get_db() == db, "get_db returns the injected db")
	assert_eq(director.spawn_for("a", world).size(), 1, "the valid NPC spawns")
	director.db = db
	assert_eq(director.get_errors(), errors, "still the one forwarded error")
	# A different db with no errors adds nothing.
	director.db = _fixture_db()
	assert_eq(director.get_errors(), errors, "an error-free db adds nothing")
	world.free()
	director.free()
	router.free()
	ui.free()


func test_the_lazily_loaded_default_db_forwards_its_errors_once() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	var director: NpcDirector = _director(router, null, null)
	var db: NpcDB = director.get_db()
	assert_true(db != null and db.has("emma"), "the default data loaded")
	var expected: PackedStringArray = []
	for message: String in db.get_errors():
		expected.append("NpcDirector: NpcDB: " + message)
	assert_eq(director.get_errors(), expected, "the default db's errors (none today), forwarded")
	director.get_db()
	assert_eq(director.get_errors(), expected, "once")
	director.free()
	router.free()


# --- Unreachable route legs (F2) ---------------------------------------------------------------

func test_a_walled_off_waypoint_is_one_error_and_the_npc_still_spawns() -> void:
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()
	var world: Node2D = FixtureWorld.instantiate()
	world.set("map_path", WALLED_MAP)  # before the first getter builds it
	_tree().root.add_child(world)
	var grid: WorldGrid = world.call("get_grid")
	assert_true(grid.is_solid(Vector2i(6, 4)), "the pocket's wall")
	var db: NpcDB = NpcDB.from_data({"id": "lost", "name": "Lost", "scene": "a",
			"route": [{"marker": "waypoint:a", "wait_s": 30.0}, {"marker": "waypoint:b"},
				{"marker": "waypoint:c"}]}, "<test_npc_director>")
	assert_eq(db.get_errors(), PackedStringArray(), "the def loads")
	var director: NpcDirector = _director(router, ui, db)
	var spawned: Array = director.spawn_for("a", world)
	assert_eq(spawned.size(), 1, "still spawned")
	if spawned.size() == 1:
		var npc: NpcActor = spawned[0]
		assert_eq(grid.get_cell(npc), WALLED_A, "at its route start")
		assert_eq(npc.get_waypoints().size(), 3, "the walled-off waypoint stays in the route")
	var errors: PackedStringArray = director.get_errors()
	assert_eq(errors.size(), 1, "one error for the NPC")
	if errors.size() == 1:
		assert_has(errors[0], "npc 'lost'")
		assert_has(errors[0], "unreachable")
		assert_has(errors[0], "waypoint 1 'waypoint:b' (4, 1) -> waypoint 2 'waypoint:c' (7, 4)")
		assert_has(errors[0], "waypoint 2 'waypoint:c' (7, 4) -> waypoint 0 'waypoint:a' (1, 1)")
		assert_false(errors[0].contains("waypoint 0 'waypoint:a' (1, 1) -> waypoint 1"),
				"the reachable pair is not listed")
		assert_has(errors[0], "spawned anyway")
	world.free()
	director.free()
	router.free()
	ui.free()


func test_a_connected_route_reports_no_reachability_error() -> void:
	var ui: UIScript = _ui()
	var router: SceneRouterScript = SceneRouterScript.new()
	var world: Node2D = FixtureWorld.instantiate()
	world.set("map_path", WALLED_MAP)
	_tree().root.add_child(world)
	# Legs a -> a (same cell: no leg), a -> b and the wrap b -> a, all in the open room.
	var db: NpcDB = NpcDB.from_data({"id": "fine", "name": "Fine", "scene": "a",
			"route": [{"marker": "waypoint:a", "wait_s": 30.0}, {"marker": "waypoint:a"},
				{"marker": "waypoint:b"}]}, "<test_npc_director>")
	assert_eq(db.get_errors(), PackedStringArray(), "the def loads")
	var director: NpcDirector = _director(router, ui, db)
	assert_eq(director.spawn_for("a", world).size(), 1, "spawned")
	assert_eq(director.get_errors(), PackedStringArray(), "no error")
	world.free()
	director.free()
	router.free()
	ui.free()
