## puppy-m1 F1 (QA round 1, Codex blocker 1; owner clarification 2): a dog released within the
## leash walks back to its leader along TrailFollow's bridge path, whether the leader then walks
## toward it or away from it, and is never placed. Only a dog beyond the leash snaps.
## A DogController (dog.tscn, auto_tick = false and never ticked, so no idle action runs)
## follows a bare leader GridMover on a WorldGrid, as in test_dog_hooks.gd. Steps need real
## frames; every wait has a time budget (_wait_until). Each test frees what it created. GameState
## is only read (the dog's _ready), never changed.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

## 12 x 8 cells, (0,0)..(11,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
## The leader stands here facing right, its dog beside it on DOG_CELL.
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
## Far to the left: approach() steps the held dog left, away from the leader.
const FAR_LEFT: Vector2i = Vector2i(0, 3)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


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


## Leader on LEADER_CELL facing right, a dog following it from DOG_CELL. The dog is then held and
## approach()es FAR_LEFT `cells_off` times (one cell left each), then released. Returns [leader, dog].
func _released(grid: WorldGrid, cells_off: int) -> Array:
	var leader := Node2D.new()
	leader.name = "Leader"
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	leader.add_child(mover)
	_tree().root.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	_tree().root.add_child(dog)
	assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "dog set up beside the leader")
	assert_eq(dog.follow.leash_max, 3, "the provisional leash (A-002)")
	dog.hold()
	for i: int in cells_off:
		assert_true(dog.approach(FAR_LEFT), "held step %d to the left" % i)
		assert_true(await _wait_until(func() -> bool: return not dog.get_mover().is_moving()), "step done")
	var off: Vector2i = DOG_CELL + L * cells_off
	assert_eq(dog.get_mover().cell, off)
	assert_true(dog.release())
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	assert_eq(dog.get_mover().cell, off, "within the leash: it stays put until the leader moves")
	return [leader, dog]


## Records every dog step as [from, to] and returns a per-frame check that adds a problem for a
## cell change no step explains (a place()), a step that doesn't start where the last ended, or a
## step that isn't one cell.
func _walk_watch(dog_mover: GridMover, steps: Array, problems: Array[String]) -> Callable:
	var last: Array[Vector2i] = [dog_mover.cell]
	dog_mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void:
		if from != last[0]:
			problems.append("jumped from %s to %s" % [last[0], from])
		if not TrailFollow.is_adjacent(from, to):
			problems.append("step %s -> %s is not one cell" % [from, to])
		steps.append([from, to])
		last[0] = to)
	return func() -> void:
		if dog_mover.cell != last[0]:
			problems.append("placed from %s on %s" % [last[0], dog_mover.cell])
			last[0] = dog_mover.cell


## Walks the leader through `dirs` (chained on step_finished, as a held key) and waits until it
## and the dog are still with an empty trail, checking the dog every frame. Returns the dog's
## steps; asserts it walked and was never placed.
func _leader_walks(leader: Node2D, dog: DogController, dirs: Array[Vector2i]) -> Array:
	var queue: Array[Vector2i] = dirs.duplicate()
	var mover: GridMover = _mover(leader)
	var chain := func(_c: Vector2i) -> void:
		if not queue.is_empty():
			mover.try_step(queue.pop_front())
	mover.step_finished.connect(chain)
	var steps: Array = []
	var problems: Array[String] = []
	var watch: Callable = _walk_watch(dog.get_mover(), steps, problems)
	assert_true(mover.try_step(queue.pop_front()), "leader starts walking")
	assert_true(await _wait_until(func() -> bool:
		return queue.is_empty() and not mover.is_moving() and not dog.get_mover().is_moving() \
				and dog.follow.get_trail().is_empty(), watch), "settled in time")
	mover.step_finished.disconnect(chain)
	watch.call()
	assert_eq(problems, [] as Array[String], "walked one cell at a time, never placed")
	assert_false(steps.is_empty(), "it walked")
	assert_eq(dog.position, WorldGrid.cell_to_world(dog.get_mover().cell), "at rest on its cell")
	return steps


func test_released_three_away_walks_back_when_the_leader_walks_toward_it() -> void:
	# The Codex case: dog (2,3), leader (5,3) -> (4,3). It walks around the leader to the trail.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _released(grid, 2)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var steps: Array = await _leader_walks(leader, dog, [L] as Array[Vector2i])
	assert_eq(_mover(leader).cell, Vector2i(4, 3))
	assert_eq(steps, [[Vector2i(2, 3), Vector2i(2, 2)], [Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(3, 2), Vector2i(4, 2)],
			[Vector2i(4, 2), Vector2i(5, 2)], [Vector2i(5, 2), Vector2i(5, 3)]], "around the leader, onto the trail")
	assert_eq(dog.get_mover().cell, Vector2i(5, 3), "adjacent, behind the leader (it faces left)")
	_free([dog, leader])


func test_released_three_away_walks_back_when_the_leader_keeps_walking_toward_it() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _released(grid, 2)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	await _leader_walks(leader, dog, [L, L] as Array[Vector2i])
	assert_eq(_mover(leader).cell, Vector2i(3, 3))
	assert_eq(dog.get_mover().cell, Vector2i(4, 3), "adjacent, behind the leader")
	_free([dog, leader])


func test_released_two_away_walks_back_when_the_leader_walks_toward_it() -> void:
	# Dog (3,3), leader (5,3) -> (4,3): next to the dog, the trail head on its far side.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _released(grid, 1)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var steps: Array = await _leader_walks(leader, dog, [L] as Array[Vector2i])
	assert_eq(_mover(leader).cell, Vector2i(4, 3))
	assert_eq(steps, [[Vector2i(3, 3), Vector2i(3, 2)], [Vector2i(3, 2), Vector2i(4, 2)], [Vector2i(4, 2), Vector2i(5, 2)],
			[Vector2i(5, 2), Vector2i(5, 3)]], "around the leader, onto the trail")
	assert_eq(dog.get_mover().cell, Vector2i(5, 3), "adjacent, behind the leader")
	_free([dog, leader])


func test_released_two_away_walks_back_when_the_leader_walks_away() -> void:
	# Dog (3,3), leader (5,3) -> (6,3) -> (7,3).
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _released(grid, 1)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var steps: Array = await _leader_walks(leader, dog, [R, R] as Array[Vector2i])
	assert_eq(_mover(leader).cell, Vector2i(7, 3))
	assert_eq(steps, [[Vector2i(3, 3), Vector2i(4, 3)], [Vector2i(4, 3), Vector2i(5, 3)], [Vector2i(5, 3), Vector2i(6, 3)]],
			"through the bridge, then along the trail")
	assert_eq(dog.get_mover().cell, Vector2i(6, 3), "adjacent, behind the leader")
	_free([dog, leader])


func test_released_three_away_snaps_when_the_leader_walks_away_beyond_the_leash() -> void:
	# Dog (2,3), leader (5,3) -> (6,3): 4 > leash 3, so the leash snap rule applies.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = await _released(grid, 2)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var steps: Array = []
	dog.get_mover().step_started.connect(func(from: Vector2i, to: Vector2i) -> void: steps.append([from, to]))
	assert_true(_mover(leader).try_step(R))
	assert_true(await _wait_until(func() -> bool: return not _mover(leader).is_moving()), "leader step done")
	assert_eq(dog.get_mover().cell, Vector2i(5, 3), "beyond the leash: placed behind the leader")
	assert_eq(steps, [], "placed, not walked")
	_free([dog, leader])
