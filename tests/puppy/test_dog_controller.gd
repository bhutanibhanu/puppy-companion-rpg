## puppy-m1 T4: DogController + dog.tscn. The placeholder puppy's tests ported to the dog (scene
## shape, fur color, leash from balance, setup_follow, scene changes through a fresh SceneRouter),
## plus idle execution per temperament on a small WorldGrid with a bare leader GridMover.
## Time is deterministic: every dog has auto_tick = false and the test calls tick(dt). Only
## GridMover / hop tweens need real frames, and every wait has a time budget (_wait_until).
## Each test frees what it created and restores GameState if it changed it.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## 12 x 8 cells, (0,0)..(11,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000
## Brain tick size for _run (exact in binary, so the 2 s / 3 s / 4 s intervals land exactly).
const DT: float = 0.25
const EPS: float = 0.000001
const HOUSE_MAP: String = "res://data/maps/house.json"
const NEIGHBORHOOD_MAP: String = "res://data/maps/neighborhood.json"
const BALANCE_PATH: String = "res://data/balance/puppy.json"
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
## Every test's leader stands here facing right, its dog on DOG_CELL.
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A bare actor (Node2D + GridMover child) in the tree, set up on `grid` at `cell`.
func _actor(grid: WorldGrid, cell: Vector2i, facing: Vector2i = D) -> Node2D:
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	actor.add_child(mover)
	_tree().root.add_child(actor)
	assert_true(mover.setup(grid, cell, facing), "setup at %s" % [cell])
	return actor


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


## A dog in the tree with manual ticking and fast steps. Not following anyone yet.
func _new_dog() -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	_tree().root.add_child(dog)
	return dog


## The standard setup: leader on LEADER_CELL facing right, a dog of `temperament` on DOG_CELL
## (facing `dog_facing`) following it. Returns [leader, dog].
func _pair(grid: WorldGrid, temperament: String, dog_facing: Vector2i = R) -> Array:
	var leader: Node2D = _actor(grid, LEADER_CELL, R)
	leader.name = "Leader"
	var dog: DogController = _new_dog()
	assert_true(dog.setup_follow(_mover(leader), grid, DOG_CELL, dog_facing), "dog set up beside the leader")
	dog.apply_temperament(temperament)
	return [leader, dog]


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


## Waits (frames) until `cond` is true or WAIT_MS passes; runs `each_frame` every frame.
func _wait_until(cond: Callable, each_frame: Callable = Callable()) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		if each_frame.is_valid():
			each_frame.call()
	return cond.call()


## Ticks `dog` for `seconds` of brain time in DT slices. A step the dog starts is awaited (with
## a budget) before the next slice, so a sniff always lands before its sniff_back.
func _run(dog: DogController, seconds: float) -> void:
	var left: float = seconds
	while left > EPS:
		var d: float = minf(DT, left)
		dog.tick(d)
		left -= d
		if dog.get_mover().is_moving():
			assert_true(await _wait_until(func() -> bool: return not dog.get_mover().is_moving()),
					"dog step finished in time")


## Records every dog step as [from, to].
func _record_steps(mover: GridMover, steps: Array) -> void:
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void: steps.append([from, to]))


## Problems with a list of [from, to] steps: a step that isn't one cell, or doesn't start where
## the previous ended (a teleport between steps).
func _step_problems(steps: Array, start: Vector2i) -> Array[String]:
	var out: Array[String] = []
	var at: Vector2i = start
	for s: Array in steps:
		if s[0] != at:
			out.append("jumped from %s to %s" % [at, s[0]])
		if not TrailFollow.is_adjacent(s[0], s[1]):
			out.append("step %s -> %s is not one cell" % [s[0], s[1]])
		at = s[1]
	return out


func _idle_delay(dog: DogController) -> float:
	return dog.data.get_timing("idle_delay_s")


## Ticks a settled dog into IDLE (asserted).
func _to_idle(dog: DogController) -> void:
	dog.tick(_idle_delay(dog))
	assert_eq(dog.get_state(), PuppyBrain.State.IDLE, "IDLE after idle_delay_s")


func _flavor(temperament: String) -> Dictionary:
	return ContentDB.load_default().get_temperament(temperament).get("flavor", {})


# --- Ported from the placeholder puppy ----------------------------------------------------------

func test_dog_scene_shape_and_fur_color() -> void:
	var saved: Dictionary = GameState.to_dict()
	var dog: DogController = DogScene.instantiate()
	_tree().root.add_child(dog)
	assert_eq(dog.name, &"Dog")
	assert_true(dog.get_mover() is GridMover)
	var body: ColorRect = dog.get_node("Body") as ColorRect
	assert_eq(body.position, Vector2(-8, -8), "fills the cell around the origin")
	assert_eq(body.size, Vector2(16, 16))
	assert_eq(body.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(dog.get_node("FacingIndicator") is ColorRect)
	var emote: Label = dog.get_node("Emote") as Label
	assert_true(emote != null, "Emote label")
	assert_false(emote.visible, "hidden while no emote runs")
	assert_eq(emote.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(emote.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_true(emote.position.y + emote.size.y <= body.position.y, "above the body")
	assert_eq(emote.position.x + emote.size.x * 0.5, 0.0, "centered horizontally")
	assert_eq(dog.get_emote_text(), "")
	assert_true(dog.auto_tick, "ticks itself by default")
	assert_true(dog.follow.bridge_lost_trail, "walks back to a lost trail instead of snapping")

	var db: ContentDB = ContentDB.load_default()
	var fur: Dictionary = db.get_fur("retriever", "retriever_golden")
	assert_eq(DogController.fur_color(db, "retriever", "retriever_golden"), Color.html(fur["color"]))
	assert_eq(DogController.fur_color(db, "", ""), DogController.PLACEHOLDER_COLOR, "no puppy chosen yet")
	assert_eq(DogController.fur_color(null, "retriever", "retriever_golden"), DogController.PLACEHOLDER_COLOR)

	GameState.puppy.breed_id = "corgi"
	GameState.puppy.fur_id = "corgi_red"
	GameState.puppy.name = "Biscuit"
	GameState.puppy.temperament_id = "playful"
	assert_eq(dog.refresh_color(), Color.html(db.get_fur("corgi", "corgi_red")["color"]))
	assert_eq(body.color, Color.html(db.get_fur("corgi", "corgi_red")["color"]), "body recolored")
	assert_eq(dog.dog_name, "Biscuit", "name re-read")
	assert_eq(dog.brain.get_idle_action(), "hop", "temperament re-read")
	GameState.puppy.temperament_id = "curious"
	dog.refresh_color(db)
	assert_eq(dog.brain.get_idle_action(), "sniff", "with an injected ContentDB too")
	GameState.puppy.breed_id = ""
	GameState.puppy.fur_id = ""
	GameState.puppy.name = ""
	GameState.puppy.temperament_id = ""
	assert_eq(dog.refresh_color(), DogController.PLACEHOLDER_COLOR, "placeholder before new_game")
	assert_eq(dog.dog_name, "")
	assert_eq(dog.brain.get_idle_action(), BehaviorData.FALLBACK_IDLE_ACTION, "no temperament: fallback")
	GameState.new_game()
	GameState.from_dict(saved)

	assert_false(dog.setup_follow(null), "no leader: refused, no crash")  # warns by design
	assert_false(dog.follow_player(), "not attached: nothing to follow")
	dog.tick(1.0)  # no leader: nothing happens, no crash
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	dog.free()


func test_dog_leash_comes_from_the_provisional_balance_file() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BALANCE_PATH))
	assert_true(parsed is Dictionary)
	if not parsed is Dictionary:
		return
	assert_eq(parsed.get("_provisional"), true, "still marked provisional")
	var leash: Variant = parsed.get("follow", {}).get("leash_max")
	assert_true(leash is float or leash is int, "follow.leash_max is a number")
	assert_true(leash >= 2, "at least 2 (see trail_follow.gd)")
	assert_eq(DogController.read_leash_max(BALANCE_PATH), int(leash))
	var dog: DogController = DogScene.instantiate()
	assert_eq(dog.follow.leash_max, int(leash), "per instance, from the file")
	dog.free()
	assert_eq(DogController.read_leash_max("res://tests/fixtures/does_not_exist.json"), TrailFollow.DEFAULT_LEASH_MAX)


func test_dog_follows_a_bare_leader_with_setup_follow() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, Vector2i(5, 5), U)
	var dog: DogController = _new_dog()
	assert_true(dog.setup_follow(_mover(leader)), "placed next to the leader")
	assert_eq(dog.get_mover().cell, Vector2i(5, 6), "behind it")
	assert_true(_mover(leader).try_step(U))
	assert_true(await _wait_until(func() -> bool:
		return not _mover(leader).is_moving() and not dog.get_mover().is_moving() and dog.follow.get_trail().is_empty()))
	assert_eq(dog.get_mover().cell, Vector2i(5, 5), "followed")
	assert_eq(dog.get_mover().facing, U)
	var indicator: Control = dog.get_node("FacingIndicator") as Control
	assert_true(indicator.position.y < -2.0, "facing indicator moved to the top")
	dog.free()
	leader.free()


func _router(host: Node2D) -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry()
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	return router


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


func _door_cells(map_path: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var markers: Dictionary = AsciiMap.load_file(map_path).get_markers()
	for marker: String in markers:
		if marker.begins_with("door:"):
			out.append_array(markers[marker])
	return out


func _assert_beside_player(router: SceneRouterScript, dog: DogController, map_path: String, expected: Vector2i) -> void:
	var world: Node = router.get_world()
	var grid: WorldGrid = world.call("get_grid")
	var player_cell: Vector2i = (router.get_player() as PlayerController).get_mover().cell
	var cell: Vector2i = dog.get_mover().cell
	assert_eq(dog.get_parent(), world.get_node("Actors"), "dog in the new world's Actors")
	assert_true(dog.get_mover().get_grid() == grid, "dog on the new grid")
	assert_eq(grid.get_occupant(cell), dog, "registered in the new grid")
	assert_true(TrailFollow.is_adjacent(cell, player_cell), "next to the player's spawn %s (dog %s)" % [player_cell, cell])
	assert_false(cell in _door_cells(map_path), "not on a door")
	assert_eq(cell, expected)
	assert_eq(dog.position, WorldGrid.cell_to_world(cell), "snapped to its cell")


func _dog_settled(player: PlayerController, dog: DogController) -> bool:
	return not player.get_mover().is_moving() and not dog.get_mover().is_moving() and dog.follow.get_trail().is_empty()


func test_dog_survives_scene_changes_and_keeps_following() -> void:
	var host := Node2D.new()
	host.name = "DogTestWorldHost"
	var router: SceneRouterScript = _router(host)
	var player: PlayerController = router.get_player() as PlayerController
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false  # follow wiring only: no idle steps while the test pauses
	dog.get_mover().step_time = STEP
	assert_false(dog.attach_to_player(router), "no world yet: joins on the first swap")
	assert_eq(router.get_persistent_actors(), [dog] as Array[Node])

	assert_true(await _go(router, "house", "start"))
	# start faces down: behind is up.
	_assert_beside_player(router, dog, HOUSE_MAP, Vector2i(5, 4))

	var old_world: Node = router.get_world()
	var old_grid: WorldGrid = old_world.call("get_grid")
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_true(is_instance_valid(dog), "dog survived the swap")
	assert_false(old_grid.has_actor(dog), "released from the old grid")
	# from_house faces down with the door behind: first free side (left).
	_assert_beside_player(router, dog, NEIGHBORHOOD_MAP, Vector2i(4, 6))
	assert_true(dog.follow.excluded_cells.size() > 0, "door cells excluded")
	await _tree().process_frame
	assert_false(is_instance_valid(old_world), "old world freed, dog not with it")
	assert_true(is_instance_valid(dog))

	# Still follows: down, then back up past the dog (swap) and through the door.
	assert_true(player.try_move(D), "player steps down")
	assert_true(await _wait_until(func() -> bool: return _dog_settled(player, dog)))
	assert_eq(dog.get_mover().cell, Vector2i(5, 6), "dog took the cell the player left")
	assert_true(player.try_move(U), "player walks back into the dog: swap")
	assert_eq(dog.get_mover().cell, Vector2i(5, 7), "dog swapped to the player's old cell")
	assert_true(await _wait_until(func() -> bool: return not player.get_mover().is_moving() and not dog.get_mover().is_moving()))
	assert_true(player.try_move(U), "onto the house door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "house" and not router.is_transitioning()), "door led inside")
	# from_outside faces up with the door behind: first free side (left).
	_assert_beside_player(router, dog, HOUSE_MAP, Vector2i(5, 8))
	assert_false(GameState.is_input_locked(), "router released its lock")

	dog.detach_from_player()
	assert_eq(router.get_persistent_actors(), [] as Array[Node])
	host.queue_free()
	router.queue_free()
	await _tree().process_frame
	assert_false(is_instance_valid(dog), "freed with its world once detached")


# --- Idle execution -----------------------------------------------------------------------------

func test_facing_toward_uses_the_step_or_the_dominant_axis() -> void:
	assert_eq(DogController.facing_toward(Vector2i(4, 3), Vector2i(5, 3)), R, "adjacent: the step direction")
	assert_eq(DogController.facing_toward(Vector2i(4, 3), Vector2i(4, 2)), U)
	assert_eq(DogController.facing_toward(Vector2i(0, 0), Vector2i(2, -1)), R, "dominant horizontal")
	assert_eq(DogController.facing_toward(Vector2i(0, 0), Vector2i(1, -2)), U, "dominant vertical")
	assert_eq(DogController.facing_toward(Vector2i(0, 0), Vector2i(-2, 2)), L, "tie: horizontal")
	assert_eq(DogController.facing_toward(Vector2i(0, 0), Vector2i(1, 1)), R, "diagonal tie: horizontal")
	assert_eq(DogController.facing_toward(Vector2i(3, 3), Vector2i(3, 3)), Vector2i.ZERO, "same cell: none")


func test_dog_idles_once_the_leader_stops_for_every_temperament() -> void:
	for temperament: String in TEMPERAMENTS:
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, temperament)
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		var states: Array[int] = []
		assert_true(_mover(leader).try_step(R), "%s: leader walks" % temperament)
		dog.tick(1.0 / 60.0)
		states.append(dog.get_state())
		assert_true(await _wait_until(func() -> bool:
			return not _mover(leader).is_moving() and not dog.get_mover().is_moving() and dog.follow.get_trail().is_empty(),
			func() -> void:
				dog.tick(1.0 / 60.0)
				states.append(dog.get_state())), "%s: leader and dog settle" % temperament)
		assert_eq(states[0], PuppyBrain.State.FOLLOW, "%s: following while the leader walks" % temperament)
		assert_false(PuppyBrain.State.IDLE in states, "%s: never idle while moving" % temperament)
		assert_eq(dog.get_mover().cell, LEADER_CELL, "%s: followed onto the cell the leader left" % temperament)
		dog.tick(_idle_delay(dog) * 0.5)
		assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW, "%s: not idle before idle_delay_s" % temperament)
		dog.tick(_idle_delay(dog) * 0.5)
		assert_eq(dog.get_state(), PuppyBrain.State.IDLE, "%s: IDLE after idle_delay_s still" % temperament)
		_free([dog, leader])


func test_curious_dog_sniffs_one_free_tile_and_walks_back() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "curious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var door: Vector2i = DOG_CELL + U  # the first candidate (index 0 = up) is a door
	dog.follow.excluded_cells = [door] as Array[Vector2i]
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	var states: Array = []
	dog.brain.state_changed.connect(func(_o: int, n: int) -> void: states.append(n))
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval() - DT)
	assert_eq(steps, [], "nothing before the interval")
	dog.tick(DT)
	assert_true(dog.get_mover().is_moving(), "the sniff step is under way")
	# Ticking during the dog's own sniff step keeps the brain settled (IDLE, not FOLLOW).
	assert_true(await _wait_until(func() -> bool: return not dog.get_mover().is_moving(),
			func() -> void: dog.tick(0.001)), "sniff step finished in time")
	var target: Vector2i = DOG_CELL + D
	assert_eq(steps, [[DOG_CELL, target]], "one tile, skipping the door, down")
	assert_eq(dog.get_mover().cell, target)
	assert_true(grid.in_bounds(target) and not grid.is_solid(target), "in bounds, not solid")
	assert_false(target in dog.follow.excluded_cells, "not a door")
	assert_false(target == _mover(leader).cell, "not the leader's cell")
	assert_eq(dog.brain.describe_key(), "idle_sniff")
	assert_eq(dog.get_state(), PuppyBrain.State.IDLE, "still idle while out sniffing")
	var sniff_text: String = dog.data.describe("idle_sniff", DogController.FALLBACK_NAME)
	var idle_text: String = dog.data.describe("idle", DogController.FALLBACK_NAME)
	assert_eq(dog.describe(), sniff_text, "describes the sniff while out")

	await _run(dog, dog.data.get_timing("sniff_s") - DT)
	assert_eq(dog.get_mover().cell, target, "still out")
	assert_eq(dog.describe(), sniff_text, "still sniffing")
	dog.tick(DT)
	assert_true(dog.get_mover().is_moving(), "the step back is under way")
	assert_eq(dog.describe(), sniff_text, "still the sniff while walking back")
	assert_true(await _wait_until(func() -> bool: return not dog.get_mover().is_moving(),
			func() -> void: dog.tick(0.001)), "step back finished in time")
	assert_eq(dog.describe(), idle_text, "back on the rest cell: the generic idle text (F2)")
	assert_eq(steps, [[DOG_CELL, target], [target, DOG_CELL]], "back to the rest cell after sniff_s")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.position, WorldGrid.cell_to_world(DOG_CELL))
	assert_eq(_step_problems(steps, DOG_CELL), [] as Array[String], "walked, never placed")
	assert_eq(states, [PuppyBrain.State.IDLE], "never dropped to FOLLOW mid-sniff")
	assert_eq(_mover(leader).cell, LEADER_CELL)
	_free([dog, leader])


func test_boxed_in_curious_dog_sniffs_in_place() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, [DOG_CELL + U] as Array[Vector2i])  # solid above
	var blocker := Node2D.new()
	assert_true(grid.occupy(blocker, DOG_CELL + D), "someone below")
	var parts: Array = _pair(grid, "curious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	dog.follow.excluded_cells = [DOG_CELL + L] as Array[Vector2i]  # a door to the left; leader right
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval())
	assert_eq(steps, [], "no step anywhere")
	assert_eq(dog.get_mover().cell, DOG_CELL, "stays on its cell")
	assert_eq(dog.position, WorldGrid.cell_to_world(DOG_CELL))
	assert_eq(dog.get_mover().facing, WorldGrid.DIRECTIONS_4[0], "turned toward the first neighbor to sniff it")
	assert_eq(dog.brain.describe_key(), "idle_sniff_in_place")
	assert_eq(dog.get_state(), PuppyBrain.State.IDLE)
	await _run(dog, dog.data.get_timing("sniff_s"))
	assert_eq(steps, [], "no step back either")
	assert_eq(grid.get_occupant(DOG_CELL + D), blocker, "nobody displaced")
	grid.vacate(blocker)
	blocker.free()
	_free([dog, leader])


func test_sniff_back_onto_a_taken_rest_cell_ends_the_sniff_where_it_is() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "curious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval())
	var sniff: Vector2i = DOG_CELL + U
	assert_eq(dog.get_mover().cell, sniff, "out sniffing one tile up")
	assert_eq(dog.describe(), dog.data.describe("idle_sniff", DogController.FALLBACK_NAME))
	var blocker := Node2D.new()
	assert_true(grid.occupy(blocker, DOG_CELL), "someone takes the rest cell")
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	await _run(dog, dog.data.get_timing("sniff_s"))
	assert_eq(steps, [], "no step back onto a taken cell")
	assert_eq(dog.get_mover().cell, sniff, "stays where it is")
	assert_eq(dog.describe(), dog.data.describe("idle", DogController.FALLBACK_NAME), "the sniff is over")
	grid.vacate(blocker)
	blocker.free()
	_free([dog, leader])


func test_cautious_dog_turns_to_face_the_leader_and_never_moves() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious", D)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval() - DT)
	assert_eq(dog.get_mover().facing, D, "not yet")
	await _run(dog, DT)
	assert_eq(dog.get_mover().facing, R, "faces the leader next to it")
	assert_eq(dog.brain.describe_key(), "idle_stay_close")
	var indicator: Control = dog.get_node("FacingIndicator") as Control
	assert_true(indicator.position.x > 2.0, "facing indicator moved to the right")

	# Two cells off (re-set up below-left of the leader): the dominant axis.
	assert_true(dog.setup_follow(_mover(leader), grid, Vector2i(4, 5), D))
	await _run(dog, dog.brain.get_interval())
	assert_eq(dog.get_mover().facing, U, "dominant axis toward the leader")
	assert_eq(dog.get_mover().cell, Vector2i(4, 5), "turned in place")
	assert_eq(steps, [], "no grid movement at all")
	assert_eq(_mover(leader).cell, LEADER_CELL)
	_free([dog, leader])


func test_playful_dog_hops_its_body_and_never_moves() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "playful")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var body: ColorRect = dog.get_body()
	var indicator: Control = dog.get_node("FacingIndicator") as Control
	var rest: Vector2 = body.position
	var indicator_rest: Vector2 = indicator.position
	var root_pos: Vector2 = dog.position
	var hop_text: String = dog.data.describe("idle_hop", DogController.FALLBACK_NAME)
	var idle_text: String = dog.data.describe("idle", DogController.FALLBACK_NAME)
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	var lowest: Array[float] = [rest.y]
	var indicator_lowest: Array[float] = [indicator_rest.y]
	var problems: Array[String] = []
	var watch := func() -> void:
		lowest[0] = minf(lowest[0], body.position.y)
		indicator_lowest[0] = minf(indicator_lowest[0], indicator.position.y)
		if absf((body.position.y - rest.y) - (indicator.position.y - indicator_rest.y)) > 0.001:
			problems.append("body and indicator apart: %s / %s" % [body.position, indicator.position])
		if body.position.y < rest.y and dog.describe() != hop_text:
			problems.append("raised but described as: %s" % dog.describe())
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval())
	assert_eq(dog.brain.describe_key(), "idle_hop")
	assert_eq(dog.describe(), hop_text, "hopping")
	assert_true(await _wait_until(func() -> bool: return dog.describe() == idle_text, watch),
			"the hop ended")
	assert_true(lowest[0] < rest.y - dog.data.get_timing("hop_px") * 0.5, "a visible hop (%s)" % lowest[0])
	assert_true(indicator_lowest[0] < indicator_rest.y - dog.data.get_timing("hop_px") * 0.5,
			"the facing indicator hopped too (%s)" % indicator_lowest[0])
	assert_eq(problems, [] as Array[String], "rose together, described as hopping while up")
	assert_eq(body.position, rest, "back exactly at rest")
	assert_eq(indicator.position, indicator_rest, "indicator back exactly at rest")

	# A new hop while one runs restarts it cleanly.
	lowest[0] = rest.y
	await _run(dog, dog.brain.get_interval())
	await _tree().process_frame
	await _run(dog, dog.brain.get_interval())
	assert_true(await _wait_until(func() -> bool: return lowest[0] < rest.y and body.position == rest, watch),
			"second hop back at rest")
	await _tree().create_timer(DogController.HOP_UP_S + DogController.HOP_DOWN_S + 0.05).timeout
	assert_eq(body.position, rest, "nothing left running")
	assert_eq(dog.position, root_pos, "the root never moved")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(steps, [], "no grid movement")
	_free([dog, leader])


func test_leaving_the_tree_mid_hop_restores_body_and_indicator() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "playful")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var body: ColorRect = dog.get_body()
	var indicator: Control = dog.get_node("FacingIndicator") as Control
	var rest: Vector2 = body.position
	var indicator_rest: Vector2 = indicator.position
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval())
	assert_eq(dog.brain.describe_key(), "idle_hop")
	assert_true(await _wait_until(func() -> bool: return body.position.y < rest.y), "mid-hop")
	assert_true(indicator.position.y < indicator_rest.y, "indicator raised too")
	_tree().root.remove_child(dog)
	assert_eq(body.position, rest, "body restored on leaving the tree")
	assert_eq(indicator.position, indicator_rest, "indicator restored on leaving the tree")
	assert_eq(dog.brain.describe_key(), "idle", "the hop is over")
	await _tree().create_timer(DogController.HOP_UP_S + DogController.HOP_DOWN_S + 0.05).timeout
	assert_eq(body.position, rest, "nothing moved it later")
	assert_eq(indicator.position, indicator_rest)
	_free([dog, leader])


## QA round 2 (Codex): a hop in progress must stop the moment the dog leaves autonomous IDLE, so
## a HELD, reacting or following dog never keeps hopping, and describe() matches what is seen.
func test_hold_react_or_leader_movement_stops_a_hop_at_once() -> void:
	for interrupt: String in ["hold", "react", "leader_moves"]:
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, "playful")
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		var body: ColorRect = dog.get_body()
		var indicator: Control = dog.get_node("FacingIndicator") as Control
		var rest: Vector2 = body.position
		var indicator_rest: Vector2 = indicator.position
		_to_idle(dog)
		await _run(dog, dog.brain.get_interval())
		assert_eq(dog.brain.describe_key(), "idle_hop", "%s: hopping" % interrupt)
		assert_true(await _wait_until(func() -> bool: return body.position.y < rest.y), "%s: mid-hop" % interrupt)
		var expected_key: String = ""
		match interrupt:
			"hold":
				dog.hold()
				expected_key = "held"
			"react":
				assert_true(dog.react("excited"), "react accepted")
				expected_key = "react_excited"
			"leader_moves":
				assert_true(_mover(leader).try_step(R), "leader steps away")
				dog.tick(0.01)  # the brain sees the leader moving: FOLLOW
				expected_key = "follow"
		assert_eq(body.position, rest, "%s: body back at rest at once" % interrupt)
		assert_eq(indicator.position, indicator_rest, "%s: indicator back at rest at once" % interrupt)
		assert_eq(dog.brain.describe_key(), expected_key, "%s: describe matches" % interrupt)
		var raised: Array[bool] = [false]
		var watch := func() -> void:
			if body.position.y < rest.y or indicator.position.y < indicator_rest.y:
				raised[0] = true
		var until: int = Time.get_ticks_msec() + int((DogController.HOP_UP_S + DogController.HOP_DOWN_S + 0.1) * 1000.0)
		await _wait_until(func() -> bool: return Time.get_ticks_msec() >= until, watch)
		assert_false(raised[0], "%s: no hop motion afterwards" % interrupt)
		_free([dog, leader])


func test_curious_dog_walks_back_through_the_bridge_when_the_leader_leaves_mid_sniff() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "curious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval())
	var sniff: Vector2i = DOG_CELL + U
	assert_eq(dog.get_mover().cell, sniff, "out sniffing one tile up")

	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	var queue: Array[Vector2i] = [R]
	_mover(leader).step_finished.connect(func(_c: Vector2i) -> void:
		if not queue.is_empty():
			_mover(leader).try_step(queue.pop_front()))
	var states: Array[int] = []
	assert_true(_mover(leader).try_step(R), "leader walks away, two steps")
	assert_true(await _wait_until(func() -> bool:
		return queue.is_empty() and not _mover(leader).is_moving() and not dog.get_mover().is_moving() \
				and dog.follow.get_trail().is_empty(),
		func() -> void:
			dog.tick(1.0 / 60.0)
			states.append(dog.get_state())), "settled")
	assert_eq(_mover(leader).cell, LEADER_CELL + R * 2)
	assert_eq(steps, [[sniff, DOG_CELL], [DOG_CELL, LEADER_CELL], [LEADER_CELL, LEADER_CELL + R]],
			"down through the bridge, then along the trail")
	assert_eq(_step_problems(steps, sniff), [] as Array[String], "never placed")
	assert_eq(dog.get_mover().cell, LEADER_CELL + R, "ends right behind the leader")
	assert_true(PuppyBrain.State.FOLLOW in states, "followed")
	_free([dog, leader])


func test_emote_label_shows_on_every_second_idle_action() -> void:
	for temperament: String in TEMPERAMENTS:
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, temperament)
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		var label: Label = dog.get_node("Emote") as Label
		var kind: String = str(_flavor(temperament).get("reaction_emote"))
		var text: String = dog.data.get_emote(kind)
		assert_false(text.is_empty(), "%s: has an emote text" % temperament)
		_to_idle(dog)
		await _run(dog, dog.brain.get_interval())
		assert_false(label.visible, "%s: no emote on the first idle action" % temperament)
		if temperament == "curious":
			await _run(dog, dog.data.get_timing("sniff_s"))  # the sniff_back holds the idle timer
		await _run(dog, dog.brain.get_interval())
		assert_true(label.visible, "%s: emote on the second idle action" % temperament)
		assert_eq(label.text, text, "%s: the temperament's emote" % temperament)
		assert_eq(dog.get_emote_text(), text)
		await _run(dog, dog.data.get_timing("react_s") - DT)
		assert_true(label.visible, "%s: still showing just before react_s" % temperament)
		await _run(dog, DT)
		assert_false(label.visible, "%s: hidden after react_s" % temperament)
		assert_eq(dog.get_emote_text(), "")
		_free([dog, leader])


func test_unknown_or_empty_temperament_stays_close() -> void:
	for temperament: String in ["no_such_temperament", ""]:
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, temperament, D)  # unknown: ContentDB warns by design
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		var steps: Array = []
		_record_steps(dog.get_mover(), steps)
		assert_eq(dog.brain.get_idle_action(), "stay_close", "'%s': fallback idle action" % temperament)
		_to_idle(dog)
		await _run(dog, dog.brain.get_interval())
		assert_eq(dog.get_mover().facing, R, "'%s': faces the leader" % temperament)
		assert_eq(dog.brain.describe_key(), "idle_stay_close")
		assert_eq(steps, [], "'%s': no grid movement" % temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL)
		_free([dog, leader])
