## encounter-emma-cooper T9: the TEMPORARY Cooper spawner (scripts/encounter/temp_cooper_spawner.gd,
## design S5). A real NpcActor Emma and a real DogController on the npc-m1 fixture world
## (tests/fixtures/npc/fixture_world.tscn: a 10 x 7 map, floor rows 1-5, door:test (6,3) and
## spawn:test (7,4) are reserved cells). Emma and Cooper use auto_tick = false, so the test calls
## tick(dt) and waits for steps with a time budget. A fresh ui.gd is injected into Emma, so no UI
## autoload is used. push_error lines from the error-path tests are expected. Everything created
## is freed; GameState is only compared, never changed.
extends "res://tests/test_case.gd"

const TempCooper := preload("res://scripts/encounter/temp_cooper_spawner.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

const STEP: float = 0.02
const DT: float = 0.25
const WAIT_MS: int = 2000
## Emma's start: a floor cell in row 4 with free cells on all four sides.
const EMMA_CELL: Vector2i = Vector2i(2, 4)
const R: Vector2i = Vector2i.RIGHT
const D: Vector2i = Vector2i.DOWN


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestTempCooperUI"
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


func _grid(world: Node) -> WorldGrid:
	return world.call("get_grid")


## A real Emma under Actors, placed on `cell` facing `facing`.
func _emma(world: Node, ui: Node, cell: Vector2i = EMMA_CELL, facing: Vector2i = R) -> NpcActor:
	var data: Dictionary = {
		"id": "emma", "name": "Emma", "scene": "npc_fixture", "color": "#cc6688",
		"dialogue_id": "npc.emma", "lines": ["Hi."], "notice_bubble": "Hi!",
		"route": [
			{"marker": "waypoint:a", "wait_s": 0.5},
			{"marker": "waypoint:c", "wait_s": 0.5},
		],
	}
	var db: NpcDB = NpcDB.from_data(data, "<test_temp_cooper>")
	assert_eq(db.get_errors(), PackedStringArray(), "the test def loads")
	var def: Dictionary = db.get_def("emma")
	var emma: NpcActor = NpcScene.instantiate()
	emma.auto_tick = false
	emma.get_mover().step_time = STEP
	emma.ui = ui
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "route resolves")
	emma.configure(def, route["waypoints"], NpcActor.reserved_cells(world), 0)
	world.get_node("Actors").add_child(emma)
	assert_true(emma.place_on(_grid(world), cell, facing), "Emma placed on %s" % [cell])
	return emma


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _cooper_count(world: Node) -> int:
	var count: int = 0
	for child: Node in world.get_node("Actors").get_children():
		if child is DogController:
			count += 1
	return count


func test_spawn_makes_a_configured_npc_dog_beside_emma() -> void:
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var db: EncounterDB = EncounterDB.load_default()
	var dog_data: Dictionary = db.get_dog()
	assert_eq(TempCooper.find(world), null, "no Cooper before the spawn")

	var cooper: Node = TempCooper.spawn(world, emma, db)

	assert_true(cooper is DogController, "spawn returns a DogController")
	var dog: DogController = cooper as DogController
	if dog != null:
		assert_true(dog.npc_mode, "NPC mode")
		assert_eq(dog.dog_name, "Cooper", "named Cooper")
		assert_eq(String(dog.name), "Cooper", "node named Cooper")
		assert_eq(dog.get_parent(), world.get_node("Actors"), "under Actors")
		assert_eq(dog.get_body().color, Color.html(str(dog_data["color"])), "the encounter's color")
		assert_eq(str(dog_data["temperament"]), "playful", "the data says playful")
		assert_eq(dog.brain.get_idle_action(), "hop", "playful flavor applied (hops when idle)")
		var grid: WorldGrid = _grid(world)
		assert_true(grid.has_actor(dog), "on the grid")
		var cell: Vector2i = grid.get_cell(dog)
		assert_eq(WorldGrid.manhattan(cell, EMMA_CELL), 1, "adjacent to Emma")
		assert_false(cell in NpcActor.reserved_cells(world), "not a door or spawn cell")
		assert_eq(dog.get_mover().facing, emma.get_mover().facing, "faces Emma's way")
		assert_eq(dog.follow.get_leader(), emma.get_mover(), "bound to Emma's mover")
		assert_false(dog.is_held(), "not held")
		# Emma's 16x32 placeholder hides the cell above her: Cooper is drawn above the y-sorted actors
		assert_true(dog.z_index > emma.z_index, "Cooper is drawn above Emma, so her body never hides him")
	assert_eq(TempCooper.find(world), cooper, "find returns him after the spawn")
	_free([world, ui])


func test_second_spawn_returns_the_same_cooper() -> void:
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var first: Node = TempCooper.spawn(world, emma)
	var second: Node = TempCooper.spawn(world, emma)
	assert_true(first != null, "first spawn worked")
	assert_eq(second, first, "the same node")
	assert_eq(_cooper_count(world), 1, "exactly one dog under Actors")
	_free([world, ui])


func test_cooper_follows_a_six_step_walk() -> void:
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var dog: DogController = TempCooper.spawn(world, emma) as DogController
	assert_true(dog != null, "spawned")
	if dog == null:
		_free([world, ui])
		return
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	var grid: WorldGrid = _grid(world)
	assert_true(emma.take_control(), "Emma under control")
	var visited: Array[Vector2i] = []
	for i: int in 6:
		assert_true(emma.control_step(R), "Emma step %d starts" % i)
		var emma_mover: GridMover = emma.get_mover()
		assert_true(await _wait_until(func() -> bool: return not emma_mover.is_moving()), "Emma step %d ends" % i)
		visited.append(emma_mover.cell)
		dog.tick(DT)
		var dog_mover: GridMover = dog.get_mover()
		assert_true(await _wait_until(func() -> bool: return not dog_mover.is_moving()), "Cooper step %d ends" % i)
	for i: int in 4:  # let Cooper catch up with the end of the trail
		dog.tick(DT)
		var dog_mover: GridMover = dog.get_mover()
		await _wait_until(func() -> bool: return not dog_mover.is_moving())
	var emma_end: Vector2i = emma.get_mover().cell
	assert_eq(emma_end, EMMA_CELL + R * 6, "Emma walked six cells")
	assert_true(grid.has_actor(dog), "Cooper is still on the grid")
	var cell: Vector2i = grid.get_cell(dog)
	assert_true(cell != EMMA_CELL, "Cooper left his start cell")
	assert_true(WorldGrid.manhattan(cell, emma_end) <= 2, "Cooper is next to Emma at the end: %s" % [cell])
	assert_true(cell in visited or cell in [EMMA_CELL, EMMA_CELL + Vector2i.UP + R],
			"Cooper stands on Emma's trail: %s" % [cell])
	emma.release_control()
	_free([world, ui])


func test_cooper_vacates_the_grid_before_he_is_freed() -> void:
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var dog: DogController = TempCooper.spawn(world, emma) as DogController
	assert_true(dog != null, "spawned")
	if dog == null:
		_free([world, ui])
		return
	var grid: WorldGrid = _grid(world)
	var cell: Vector2i = grid.get_cell(dog)
	assert_true(grid.has_actor(dog), "on the grid before")
	assert_eq(grid.get_occupant(cell), dog, "occupies his cell")
	dog.queue_free()
	await _tree().process_frame
	await _tree().process_frame
	assert_eq(grid.get_occupant(cell), null, "his cell is free after the dog is freed")
	assert_eq(TempCooper.find(world), null, "find no longer sees him")
	assert_eq(_cooper_count(world), 0, "nothing left under Actors")
	# A new spawn is possible again.
	var again: Node = TempCooper.spawn(world, emma)
	assert_true(again != null, "a later spawn works")
	_free([world, ui])


func test_freeing_the_world_frees_cooper_and_vacates() -> void:
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var dog: DogController = TempCooper.spawn(world, emma) as DogController
	assert_true(dog != null, "spawned")
	if dog == null:
		_free([world, ui])
		return
	var grid: WorldGrid = _grid(world)
	var cell: Vector2i = grid.get_cell(dog)
	world.queue_free()
	await _tree().process_frame
	await _tree().process_frame
	assert_false(is_instance_valid(dog), "Cooper is freed with the world")
	assert_eq(grid.get_occupant(cell), null, "he vacated the grid")
	_free([ui])


func test_spawn_never_touches_game_state() -> void:
	var saved: Dictionary = GameState.to_dict()
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var cooper: Node = TempCooper.spawn(world, emma)
	assert_true(cooper != null, "spawned")
	TempCooper.spawn(world, emma)
	assert_eq(GameState.to_dict(), saved, "GameState is unchanged by spawn")
	_free([world, ui])
	assert_eq(GameState.to_dict(), saved, "and after the world is freed")


func test_no_free_cell_errors_and_spawns_nothing() -> void:
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui)
	var grid: WorldGrid = _grid(world)
	# Three neighbors held by occupants, the fourth solid.
	var blockers: Array[Node] = []
	var neighbors: Array[Vector2i] = WorldGrid.neighbors4(EMMA_CELL)
	for i: int in 3:
		var blocker: Node = Node.new()
		blockers.append(blocker)
		assert_true(grid.occupy(blocker, neighbors[i]), "blocker on %s" % [neighbors[i]])
	var solid: Array[Vector2i] = [neighbors[3]]
	grid.set_solid_cells(solid)
	var actors_before: int = world.get_node("Actors").get_child_count()

	var cooper: Node = TempCooper.spawn(world, emma)

	assert_eq(cooper, null, "no Cooper")
	assert_eq(_cooper_count(world), 0, "no dog under Actors")
	assert_eq(world.get_node("Actors").get_child_count(), actors_before, "Actors unchanged")
	assert_eq(TempCooper.find(world), null, "find sees none")
	for blocker: Node in blockers:
		grid.vacate(blocker)
		blocker.free()
	_free([world, ui])


func test_a_reserved_cell_is_not_used() -> void:
	# Emma beside the door cell (6,3) and spawn cell (7,4): the neighbor order puts the door
	# cell (6,3)'s neighbors in reach, so Cooper must skip them.
	var world: Node2D = _world()
	var ui: UIScript = _ui()
	var emma: NpcActor = _emma(world, ui, Vector2i(6, 4), R)
	var dog: Node = TempCooper.spawn(world, emma)
	assert_true(dog != null, "spawned")
	if dog != null:
		var cell: Vector2i = _grid(world).get_cell(dog)
		assert_false(cell in NpcActor.reserved_cells(world), "not on a reserved cell: %s" % [cell])
	_free([world, ui])


func test_bad_arguments_error() -> void:
	var world: Node2D = _world()
	assert_eq(TempCooper.spawn(null, null), null, "no world")
	assert_eq(TempCooper.spawn(world, null), null, "no Emma")
	var stranger: Node = Node.new()
	assert_eq(TempCooper.spawn(world, stranger), null, "Emma must be an NpcActor")
	assert_eq(_cooper_count(world), 0, "nothing spawned")
	assert_eq(TempCooper.find(null), null, "find on null")
	stranger.free()
	_free([world])
