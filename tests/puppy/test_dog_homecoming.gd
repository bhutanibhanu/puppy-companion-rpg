## puppy-m2 T13: DogController.play_homecoming(), the bed cell and get_rest_toward() (design.md §4.7, AC-9).
## Fixtures: a small FakeWorld node (get_grid / get_marker_cells / get_marker_cell, like WorldMap) over a
## WorldGrid with the bed tile solid; a leader GridMover; a dog with an injected PuppyState and auto_tick =
## false, driven with tick(dt). The only awaits are bounded frame waits for a step's tween (_settle). Two
## tests use a fresh SceneRouter and the real house (the real object:bed marker, and a scene change mid-walk).
## The dog is a child of the FakeWorld, which is how Interactable.world_of() finds the world.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const NO_CELL: Vector2i = WorldGrid.NO_CELL
const STEP: float = 0.02
const R: Vector2i = Vector2i.RIGHT
const D: Vector2i = Vector2i.DOWN
const U: Vector2i = Vector2i.UP
const DOG_CELL: Vector2i = Vector2i(4, 3)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
## The bed. Its four neighbours: UP (1,5) and RIGHT (2,6) are both 5 steps from DOG_CELL, so UP wins the tie.
const BED: Vector2i = Vector2i(1, 6)
const BED_REST: Vector2i = Vector2i(1, 5)
const TEMPERAMENTS: Array[String] = ["curious", "playful", "cautious"]
const NAME: String = "Biscuit"


## A stand-in for WorldMap: exactly the methods Interactable.world_of() looks for, plus get_marker_cell.
class FakeWorld extends Node2D:
	var grid: Object = null
	var markers: Dictionary = {}

	func get_grid() -> Object:
		return grid

	func get_marker_cells(marker: String) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for c: Variant in markers.get(marker, []):
			out.append(c)
		return out

	func get_marker_cell(marker: String) -> Vector2i:
		var cells: Array[Vector2i] = get_marker_cells(marker)
		return cells[0] if not cells.is_empty() else Vector2i(-2147483648, -2147483648)


class FakeDoor extends Node:
	var cells: Array[Vector2i] = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Options (all optional): stress, energy, temperament, bed (NO_CELL = no marker), dog, leader, solids,
## step_time. Returns {world, grid, leader, mover, dog, stats, poses (every pose_changed), nodes}.
func _setup(opts: Dictionary = {}) -> Dictionary:
	var bed: Vector2i = opts.get("bed", BED)
	var solids: Array[Vector2i] = []
	if bed != NO_CELL:
		solids.append(bed)
	for c: Variant in opts.get("solids", []):
		solids.append(c)
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, solids)
	var world := FakeWorld.new()
	world.grid = grid
	if bed != NO_CELL:
		world.markers["object:bed"] = [bed]
	_tree().root.add_child(world)
	var leader := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	leader.add_child(mover)
	world.add_child(leader)
	assert_true(mover.setup(grid, opts.get("leader", LEADER_CELL), R), "leader set up")
	var stats: PuppyState = PuppyState.from_balance()
	stats.temperament_id = opts.get("temperament", "curious")
	stats.set_stat("stress", opts.get("stress", 0.0))
	stats.set_stat("energy", opts.get("energy", 100.0))
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.get_mover().step_time = opts.get("step_time", STEP)
	world.add_child(dog)
	assert_true(dog.setup_follow(mover, grid, opts.get("dog", DOG_CELL), R), "dog set up")
	dog.dog_name = NAME
	var poses: Array[String] = []
	dog.pose_changed.connect(func(pose: String) -> void: poses.append(pose))
	return {"world": world, "grid": grid, "leader": leader, "mover": mover, "dog": dog, "stats": stats,
			"poses": poses, "nodes": [world]}


func _free_all(ctx: Dictionary) -> void:
	for n: Variant in ctx["nodes"]:
		if is_instance_valid(n):
			(n as Node).free()


## Waits (a frame budget) until the dog's own step has finished.
func _settle(dog: DogController) -> void:
	var frames: int = 0
	while is_instance_valid(dog) and dog.get_mover().is_moving() and frames < 60:
		await _tree().process_frame
		frames += 1
	if is_instance_valid(dog):
		assert_false(dog.get_mover().is_moving(), "the step finished within its frame budget")


## Ticks the dog (one tick per free moment, waiting out each step) until the walk is over. Returns the
## cells the dog stood on after each tick that moved it.
func _walk(dog: DogController, max_ticks: int = 40) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i: int in max_ticks:
		if not dog._home_busy:
			break
		var before: Vector2i = dog.get_mover().cell
		dog.tick(0.05)
		if dog.get_mover().cell != before:
			cells.append(dog.get_mover().cell)
		await _settle(dog)
	assert_false(dog._home_busy, "the walk ended within its tick budget")
	return cells


## The dog's grid bookkeeping agrees with the mover: registered, on its cell, and on no other.
func _assert_one_cell(ctx: Dictionary, what: String) -> void:
	var dog: DogController = ctx["dog"]
	var grid: WorldGrid = ctx["grid"]
	assert_true(grid.has_actor(dog), "%s: on the grid" % what)
	assert_eq(grid.get_occupant(dog.get_mover().cell), dog, "%s: occupies its cell" % what)
	var count: int = 0
	for x: int in BOUNDS.size.x:
		for y: int in BOUNDS.size.y:
			if grid.get_occupant(Vector2i(x, y)) == dog:
				count += 1
	assert_eq(count, 1, "%s: exactly one cell" % what)


# --- the table (AC-9) ----------------------------------------------------------------------------------

func test_stress_row_lies_down_beside_the_player_with_no_emote() -> void:
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup({"stress": 50.0, "energy": 100.0, "temperament": temperament})
		var dog: DogController = ctx["dog"]
		var stats_before: Dictionary = (ctx["stats"] as PuppyState).to_dict()
		assert_eq(dog.play_homecoming(), "lie_down", temperament)
		assert_eq(dog.get_pose(), "lie_down", "%s: already beside the player, so posed at once" % temperament)
		assert_eq(ctx["poses"], ["lie_down"] as Array[String], "%s: pose_changed fired once" % temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: did not move" % temperament)
		assert_eq(dog.get_emote_text(), "", "%s: no emote" % temperament)
		assert_eq(dog.brain.get_emote_kind(), "", temperament)
		assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "%s: not at the bed" % temperament)
		assert_true(dog.is_held(), temperament)
		assert_eq(dog._hold_owner, "homecoming", temperament)
		assert_eq((ctx["stats"] as PuppyState).to_dict(), stats_before, "%s: no stat moved" % temperament)
		_free_all(ctx)


func test_energy_row_lies_down_at_the_bed_with_sleepy() -> void:
	var ctx: Dictionary = _setup({"energy": 30.0})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down", "the pose comes back at once")
	assert_eq(dog.get_pose(), "stand", "still walking: not posed yet")
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "not at the bed yet")
	assert_true(dog._home_busy)
	var cells: Array[Vector2i] = await _walk(dog)
	assert_eq(dog.get_mover().cell, BED_REST, "rests on the free cell beside the bed")
	assert_eq(cells.size(), 5, "five steps")
	assert_eq(dog.get_pose(), "lie_down")
	assert_eq(ctx["poses"], ["lie_down"] as Array[String], "pose_changed fired once, on arrival")
	assert_eq(dog.brain.get_emote_kind(), "sleepy")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("sleepy"))
	assert_eq(dog.get_rest_toward(), D, "the bed is below the resting cell")
	assert_eq(dog.get_mover().facing, D, "turned toward the bed")
	assert_true(dog.is_held())
	_assert_one_cell(ctx, "at the bed")
	_free_all(ctx)


func test_row_three_sits_beside_the_player_with_the_temperament_emote() -> void:
	var expected: Dictionary = {"curious": "curious", "playful": "happy", "cautious": "happy"}
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup({"temperament": temperament})
		var dog: DogController = ctx["dog"]
		assert_eq(dog.play_homecoming(), "sit", temperament)
		assert_eq(dog.get_pose(), "sit", temperament)
		assert_eq(ctx["poses"], ["sit"] as Array[String], temperament)
		assert_eq(dog.brain.get_emote_kind(), expected[temperament], "%s: emote" % temperament)
		assert_eq(dog.get_emote_text(), dog.data.get_emote(expected[temperament]), temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: beside the player already" % temperament)
		assert_eq(dog.get_rest_toward(), Vector2i.ZERO, temperament)
		_free_all(ctx)


func test_tie_breaks_stress_beats_tired_and_tired_beats_curious() -> void:
	var ctx: Dictionary = _setup({"stress": 80.0, "energy": 10.0})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down")
	assert_false(dog._home_busy, "stress wins: beside the player, no walk to the bed")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.brain.get_emote_kind(), "", "no sleepy: the stress row has no emote")
	_free_all(ctx)
	ctx = _setup({"energy": 20.0, "temperament": "curious"})
	dog = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down", "tired beats curious")
	assert_true(dog._home_busy, "to the bed")
	assert_eq(dog._home_bed, BED)
	_free_all(ctx)


func test_the_same_puppy_either_side_of_each_line() -> void:
	var ctx: Dictionary = _setup({"stress": 49.0})
	assert_eq((ctx["dog"] as DogController).play_homecoming(), "sit", "stress 49")
	_free_all(ctx)
	ctx = _setup({"stress": 50.0})
	assert_eq((ctx["dog"] as DogController).play_homecoming(), "lie_down", "stress 50")
	_free_all(ctx)
	ctx = _setup({"energy": 31.0})
	assert_eq((ctx["dog"] as DogController).play_homecoming(), "sit", "energy 31")
	_free_all(ctx)
	ctx = _setup({"energy": 30.0})
	assert_eq((ctx["dog"] as DogController).play_homecoming(), "lie_down", "energy 30")
	_free_all(ctx)


# --- the walk ----------------------------------------------------------------------------------------

func test_the_walk_takes_one_step_per_free_moment_and_never_enters_the_bed() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	var mover: GridMover = dog.get_mover()
	dog.play_homecoming()
	assert_eq(mover.cell, DOG_CELL, "nothing moves until the dog ticks")
	assert_eq(dog._home_path.size(), 5, "the stored path")
	dog.tick(0.01)
	assert_true(mover.is_moving(), "one step started")
	assert_eq(dog._home_path.size(), 4)
	dog.tick(0.01)
	dog.tick(0.01)
	assert_eq(dog._home_path.size(), 4, "no second step while the first is under way")
	assert_eq(dog.describe(), dog.data.describe("held_approach", NAME), "describes the walk")
	await _settle(dog)
	var visited: Array[Vector2i] = [DOG_CELL, mover.cell]
	visited.append_array(await _walk(dog))
	assert_eq(visited.size(), 6, "start plus five steps")
	for i: int in range(1, visited.size()):
		assert_eq(WorldGrid.manhattan(visited[i - 1], visited[i]), 1, "step %d is one cell" % i)
	assert_false(BED in visited, "the bed tile is never entered")
	assert_false(LEADER_CELL in visited, "nor the player's cell")
	assert_eq(visited.back(), BED_REST)
	_assert_one_cell(ctx, "after the walk")
	_free_all(ctx)


func test_the_occupancy_stays_consistent_on_every_step_of_the_walk() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	for i: int in 12:
		dog.tick(0.05)
		_assert_one_cell(ctx, "tick %d" % i)
		await _settle(dog)
	assert_false(dog._home_busy)
	_assert_one_cell(ctx, "done")
	_free_all(ctx)


func test_a_door_neighbour_is_not_a_resting_cell() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var door := FakeDoor.new()
	door.cells = [BED_REST] as Array[Vector2i]
	door.add_to_group(&"doors")
	(ctx["world"] as Node).add_child(door)
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	await _walk(dog)
	assert_eq(dog.get_mover().cell, Vector2i(2, 6), "the next best neighbour")
	assert_eq(dog.get_rest_toward(), Vector2i.LEFT, "the bed is to the left")
	_free_all(ctx)


func test_the_players_cell_is_not_a_resting_cell() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0, "leader": BED_REST})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	await _walk(dog)
	assert_eq(dog.get_mover().cell, Vector2i(2, 6), "the leader stands on the best neighbour")
	assert_eq(dog.get_rest_toward(), Vector2i.LEFT)
	_free_all(ctx)


func test_beside_the_player_walks_to_the_nearest_free_cell_beside_them() -> void:
	var ctx: Dictionary = _setup({"stress": 90.0, "dog": Vector2i(1, 3)})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down")
	assert_true(dog._home_busy)
	var cells: Array[Vector2i] = await _walk(dog)
	assert_eq(cells.size(), 3)
	assert_eq(dog.get_mover().cell, Vector2i(4, 3), "the nearest cell beside the player")
	assert_eq(dog.get_pose(), "lie_down")
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "not at the bed")
	_assert_one_cell(ctx, "beside the player")
	_free_all(ctx)


func test_a_dog_already_beside_the_player_stays() -> void:
	var ctx: Dictionary = _setup({"stress": 90.0, "dog": Vector2i(6, 4)})  # diagonal to the player: Manhattan 2
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	assert_true(dog._home_busy, "diagonal is Manhattan 2, so it walks one cell")
	await _walk(dog)
	assert_true(WorldGrid.manhattan(dog.get_mover().cell, LEADER_CELL) == 1)
	_free_all(ctx)
	ctx = _setup({"stress": 90.0, "dog": Vector2i(6, 3)})
	dog = ctx["dog"]
	dog.play_homecoming()
	assert_false(dog._home_busy, "Manhattan 1: stays")
	assert_eq(dog.get_mover().cell, Vector2i(6, 3))
	_free_all(ctx)


# --- fallbacks --------------------------------------------------------------------------------------

func test_no_bed_marker_falls_back_to_beside_the_player_and_still_poses() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0, "bed": NO_CELL})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down")
	assert_false(dog._home_busy)
	assert_eq(dog.get_pose(), "lie_down")
	assert_eq(dog.get_mover().cell, DOG_CELL, "beside the player")
	assert_eq(dog.brain.get_emote_kind(), "sleepy", "the plan's emote still shows")
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO)
	_free_all(ctx)


func test_a_bed_with_no_free_neighbour_falls_back() -> void:
	var solids: Array = [Vector2i(1, 5), Vector2i(1, 7), Vector2i(0, 6), Vector2i(2, 6)]
	var ctx: Dictionary = _setup({"energy": 10.0, "solids": solids})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down")
	assert_eq(dog._home_bed, NO_CELL, "not going to the bed")
	assert_false(dog._home_busy)
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO)
	_free_all(ctx)


func test_a_bed_walled_off_from_the_dog_falls_back() -> void:
	# A full wall across x=3 splits the room: the bed is on the far side.
	var solids: Array = []
	for y: int in BOUNDS.size.y:
		solids.append(Vector2i(3, y))
	var ctx: Dictionary = _setup({"energy": 10.0, "solids": solids})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down")
	assert_eq(dog._home_bed, NO_CELL, "no path to the bed")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	_free_all(ctx)


func test_the_bed_path_is_limited_to_max_steps() -> void:
	var limit: int = NeedsData.load_default().get_homecoming("max_steps")
	assert_eq(limit, 8, "the shipped value this test pins")
	# DOG_CELL (4,3) to a neighbour of the bed: bed (9,7) has (9,6) at 5+3 = 8 steps: accepted.
	var ctx: Dictionary = _setup({"energy": 10.0, "bed": Vector2i(9, 7)})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	assert_eq(dog._home_bed, Vector2i(9, 7), "8 steps is allowed")
	assert_eq(dog._home_path.size(), 8)
	_free_all(ctx)
	# Bed (10,7): its nearest neighbour is 9 steps away: too far, fall back to the player.
	ctx = _setup({"energy": 10.0, "bed": Vector2i(10, 7)})
	dog = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down", "still returns the pose")
	assert_eq(dog._home_bed, NO_CELL, "9 steps is too far")
	assert_false(dog._home_busy, "stays beside the player")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO)
	_free_all(ctx)


func test_a_player_with_no_free_cell_beside_them_leaves_the_dog_where_it_stands() -> void:
	var solids: Array = [Vector2i(5, 2), Vector2i(5, 4), Vector2i(6, 3)]  # the dog's own cell (4,3) stays free
	var ctx: Dictionary = _setup({"stress": 90.0, "dog": Vector2i(1, 1), "solids": solids})
	var dog: DogController = ctx["dog"]
	# (4,3) is free and reachable, so it walks there.
	dog.play_homecoming()
	await _walk(dog)
	assert_eq(dog.get_mover().cell, Vector2i(4, 3))
	_free_all(ctx)
	solids.append(Vector2i(4, 3))
	ctx = _setup({"stress": 90.0, "dog": Vector2i(1, 1), "solids": solids})
	dog = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down", "still returns the pose")
	assert_false(dog._home_busy, "no cell: poses where it stands")
	assert_eq(dog.get_mover().cell, Vector2i(1, 1))
	assert_eq(dog.get_pose(), "lie_down")
	_free_all(ctx)


# --- a walk that ends early --------------------------------------------------------------------------

func test_a_blocked_step_poses_the_dog_where_it_stands() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	dog.tick(0.05)
	await _settle(dog)
	var here: Vector2i = dog.get_mover().cell
	var blocker := Node.new()
	assert_true((ctx["grid"] as WorldGrid).occupy(blocker, dog._home_path[0]), "someone steps into the way")
	dog.tick(0.05)
	assert_false(dog._home_busy, "the walk ends")
	assert_eq(dog.get_mover().cell, here, "where it stands")
	assert_eq(dog.get_pose(), "lie_down", "still poses")
	assert_eq(dog.brain.get_emote_kind(), "sleepy")
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "not at the bed")
	assert_true(dog.is_held())
	_assert_one_cell(ctx, "after the refused step")
	blocker.free()
	_free_all(ctx)


func test_the_safety_cap_ends_a_walk_that_takes_too_long() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	# max(5, 8) * 3 * 0.02 + 2 = 2.48 s.
	assert_true(absf(dog._home_cap - 2.48) < 0.0001, "the documented cap")
	dog.tick(1.0)
	assert_true(dog._home_busy, "inside the cap")
	dog.tick(2.0)
	assert_false(dog._home_busy, "over the cap")
	assert_eq(dog.get_pose(), "lie_down")
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO)
	await _settle(dog)
	_free_all(ctx)


# --- get_rest_toward ---------------------------------------------------------------------------------

func test_get_rest_toward_is_zero_until_arrived_and_after_release() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "never called")
	dog.play_homecoming()
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "walking")
	await _walk(dog)
	assert_eq(dog.get_rest_toward(), D)
	assert_true(dog.release())
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, "released")
	_free_all(ctx)


func test_get_rest_toward_points_at_the_bed_from_the_left() -> void:
	# Bed on the dog's own row: a left neighbour of the bed rests with the bed to the RIGHT.
	var bed: Vector2i = Vector2i(8, 1)
	var solids: Array = [Vector2i(8, 0), Vector2i(9, 1), Vector2i(8, 2)]  # only (7,1) stays free
	var ctx: Dictionary = _setup({"energy": 10.0, "bed": bed, "solids": solids, "dog": Vector2i(5, 1), "leader": Vector2i(2, 5)})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	await _walk(dog)
	assert_eq(dog.get_mover().cell, Vector2i(7, 1))
	assert_eq(dog.get_rest_toward(), R)
	assert_eq(dog.get_mover().facing, R)
	_free_all(ctx)


# --- calls that do nothing ---------------------------------------------------------------------------

func test_called_twice_is_idempotent() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	assert_eq(dog.play_homecoming(), "lie_down")
	dog.tick(0.05)
	await _settle(dog)
	var path_left: int = dog._home_path.size()
	var seq: int = dog._seq_id
	assert_eq(dog.play_homecoming(), "lie_down", "the second call quotes the same pose")
	assert_eq(dog._seq_id, seq, "nothing restarted")
	assert_eq(dog._home_path.size(), path_left, "the walk goes on")
	assert_eq(dog._hold_owner, "homecoming")
	await _walk(dog)
	assert_eq(dog.play_homecoming(), "lie_down", "also once posed")
	assert_eq(dog.get_mover().cell, BED_REST)
	assert_eq(ctx["poses"], ["lie_down"] as Array[String], "no extra pose_changed")
	assert_eq(dog.get_rest_toward(), D)
	assert_true(dog.release())
	assert_eq(dog.play_homecoming(), "lie_down", "after release it is a fresh call")
	_free_all(ctx)


func test_an_npc_dog_does_nothing() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.npc_mode = true
	assert_eq(dog.play_homecoming(), "")
	assert_false(dog.is_held())
	assert_eq(dog._hold_owner, "")
	assert_eq(dog.get_pose(), "stand")
	assert_eq(ctx["poses"].size(), 0)
	_free_all(ctx)


func test_an_unplaced_dog_does_nothing() -> void:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = PuppyState.from_balance()
	_tree().root.add_child(dog)
	assert_eq(dog.play_homecoming(), "")
	assert_false(dog.is_held())
	assert_eq(dog._hold_owner, "")
	assert_eq(dog.get_pose(), "stand")
	dog.free()


func test_an_active_encounter_does_nothing() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	var on: Dictionary = {"v": true}
	dog.encounter_probe = func() -> bool: return on["v"]
	assert_eq(dog.play_homecoming(), "")
	assert_false(dog.is_held())
	assert_eq(dog._hold_owner, "")
	assert_eq(dog.get_pose(), "stand")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	on["v"] = false
	assert_eq(dog.play_homecoming(), "lie_down", "the same call works once the encounter is over")
	_free_all(ctx)


func test_a_dog_someone_else_holds_does_nothing() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.hold()
	var stats_before: Dictionary = (ctx["stats"] as PuppyState).to_dict()
	assert_eq(dog.play_homecoming(), "", "refused (with a warning)")
	assert_eq(dog._hold_owner, "external", "the external hold is untouched")
	assert_true(dog.is_held())
	assert_eq(dog.get_pose(), "stand")
	assert_false(dog._home_busy)
	assert_eq((ctx["stats"] as PuppyState).to_dict(), stats_before)
	_free_all(ctx)
	# A discovery in progress is someone else's hold too.
	ctx = _setup({"energy": 10.0})
	dog = ctx["dog"]
	assert_true(dog._hold_for("discovery"))
	assert_eq(dog.play_homecoming(), "")
	assert_eq(dog._hold_owner, "discovery")
	_free_all(ctx)


func test_an_encounter_that_starts_mid_walk_gives_the_hold_back() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	var on: Dictionary = {"v": false}
	dog.encounter_probe = func() -> bool: return on["v"]
	dog.play_homecoming()
	dog.tick(0.05)
	await _settle(dog)
	on["v"] = true
	dog.tick(0.05)
	assert_false(dog.is_held(), "this lane's own hold is released")
	assert_eq(dog._hold_owner, "")
	assert_false(dog._home_busy)
	assert_eq(dog.get_pose(), "stand")
	_free_all(ctx)


# --- interruptions -----------------------------------------------------------------------------------

func _interrupt(ctx: Dictionary, kind: String) -> void:
	var dog: DogController = ctx["dog"]
	match kind:
		"hold":
			dog.hold()
		"release":
			assert_true(dog.release())
		"setup_follow":
			assert_true(dog.setup_follow(ctx["mover"] as GridMover))


func test_a_foreign_hold_release_or_rebind_mid_walk_cancels_it() -> void:
	for kind: String in ["hold", "release", "setup_follow"]:
		var ctx: Dictionary = _setup({"energy": 10.0})
		var dog: DogController = ctx["dog"]
		dog.play_homecoming()
		dog.tick(0.05)
		await _settle(dog)
		_interrupt(ctx, kind)
		assert_false(dog._home_busy, "%s: the walk is cleared" % kind)
		assert_eq(dog._home_pose, "", kind)
		assert_eq(dog._plan_pose, "", kind)
		assert_eq(dog.get_pose(), "stand", kind)
		if kind == "hold":
			assert_true(dog.is_held(), "hold: the hold is kept")
			assert_eq(dog._hold_owner, "external", "hold: transferred")
		else:
			assert_false(dog.is_held(), "%s: not held" % kind)
			assert_eq(dog._hold_owner, "", kind)
		var cell: Vector2i = dog.get_mover().cell
		for i: int in 4:
			dog.tick(0.05)
			await _settle(dog)
		assert_eq(ctx["poses"].size(), 0, "%s: never posed" % kind)
		if kind == "hold":
			assert_eq(dog.get_mover().cell, cell, "hold: nothing continues")
		assert_eq(dog.get_rest_toward(), Vector2i.ZERO, kind)
		_assert_one_cell(ctx, kind)
		_free_all(ctx)


func test_a_foreign_hold_while_posed_clears_the_pose() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	await _walk(dog)
	assert_eq(dog.get_pose(), "lie_down")
	dog.hold()
	assert_eq(dog.get_pose(), "stand")
	assert_eq(ctx["poses"], ["lie_down", "stand"] as Array[String])
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO)
	assert_true(dog.is_held(), "the hold is kept")
	_free_all(ctx)


func test_release_stands_the_dog_up_and_it_follows_again() -> void:
	var ctx: Dictionary = _setup({"stress": 90.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	assert_eq(dog.get_pose(), "lie_down")
	assert_false(dog.follow.is_bound(), "held: unbound")
	assert_true(dog.release())
	assert_eq(dog.get_pose(), "stand")
	assert_eq(ctx["poses"], ["lie_down", "stand"] as Array[String], "pose_changed fired for the stand")
	assert_false(dog.is_held())
	assert_eq(dog._hold_owner, "")
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.FOLLOW)
	assert_true(dog.follow.is_bound(), "following again")
	assert_eq(dog.follow.get_leader(), ctx["mover"])
	assert_eq((ctx["mover"] as GridMover).swap_partner, dog.get_mover(), "the swap is back")
	assert_true(dog.follow.is_follower_placed())
	_assert_one_cell(ctx, "after release")
	_free_all(ctx)


## A homecoming (`posed`: after the pose, else mid-walk) interrupted by `kind` ("detach" or "exit": removed from
## the tree outside a router transition, then re-added and re-bound). Nothing stays held, posed or walking.
func _check_gone(kind: String, posed: bool) -> void:
	var what: String = "%s, %s" % [kind, "posed" if posed else "mid-walk"]
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	if posed:
		await _walk(dog)
		assert_eq(dog.get_pose(), "lie_down", "%s: posed first" % what)
	else:
		dog.tick(0.05)
		await _settle(dog)
		assert_true(dog._home_busy, "%s: still walking" % what)
	var poses: Array = ctx["poses"]
	var before: int = poses.size()
	if kind == "detach":
		dog.detach_from_player()
	else:
		dog.get_parent().remove_child(dog)
	assert_false(dog.is_held(), "%s: not held" % what)
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.FOLLOW, what)
	assert_eq(dog._hold_owner, "", "%s: owner empty" % what)
	assert_false(dog._home_busy, what)
	assert_eq(dog._home_pose, "", what)
	assert_eq(dog._plan_pose, "", what)
	assert_eq(dog._held_leader, null, what)
	assert_eq(dog.get_pose(), "stand", what)
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO, what)
	assert_eq(poses.size(), before + (1 if posed else 0), "%s: pose_changed once for the stand-up (none mid-walk)" % what)
	var cell: Vector2i = dog.get_mover().cell
	if kind == "exit":
		(ctx["world"] as Node).add_child(dog)
		assert_true(dog.setup_follow(ctx["mover"] as GridMover, ctx["grid"] as WorldGrid, cell, R), "%s: re-set up" % what)
	(ctx["stats"] as PuppyState).set_stat("energy", 100.0)  # rested: only a stale plan could pose it now
	var count: int = poses.size()
	for i: int in 30:
		dog.tick(0.5)
		await _settle(dog)
	assert_false(dog.is_held(), "%s: still free" % what)
	assert_eq(dog.get_pose(), "stand", what)
	assert_eq(poses.size(), count, "%s: the dead plan never posed again" % what)
	assert_eq(dog.get_mover().cell, cell, "%s: the dead plan moved nothing" % what)
	_free_all(ctx)


func test_detach_and_tree_exit_end_a_homecoming_hold() -> void:
	for kind: String in ["detach", "exit"]:
		for posed: bool in [false, true]:
			await _check_gone(kind, posed)


func test_the_tree_exit_clears_the_plan() -> void:
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	dog.play_homecoming()
	dog.get_parent().remove_child(dog)
	assert_false(dog._home_busy)
	assert_eq(dog._home_pose, "")
	assert_eq(dog._hold_owner, "")
	dog.free()
	_free_all(ctx)


# --- describe ----------------------------------------------------------------------------------------

func test_describe_says_the_pose_once_the_reaction_is_over() -> void:
	for row: Array in [[{"stress": 90.0}, "pose_lie_down"], [{"temperament": "playful"}, "pose_sit"]]:
		var ctx: Dictionary = _setup(row[0])
		var dog: DogController = ctx["dog"]
		dog.play_homecoming()
		if dog.get_state() == PuppyBrain.State.REACT:
			assert_eq(dog.describe(), dog.data.describe("react_" + dog.brain.get_emote_kind(), NAME), "the reaction first")
		for i: int in 40:
			if dog.get_state() != PuppyBrain.State.REACT:
				break
			dog.tick(0.25)
		assert_false(dog.get_state() == PuppyBrain.State.REACT, "the reaction ran out")
		assert_eq(dog.describe(), dog.data.describe(row[1], NAME), row[1])
		dog.release()
		assert_true(dog.describe() != dog.data.describe(row[1], NAME), "released: no pose text")
		_free_all(ctx)


# --- nothing changes any stat -------------------------------------------------------------------------

func test_a_whole_homecoming_changes_no_stat_and_no_game_state() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ctx: Dictionary = _setup({"energy": 10.0})
	var dog: DogController = ctx["dog"]
	var stats_before: Dictionary = (ctx["stats"] as PuppyState).to_dict()
	dog.play_homecoming()
	await _walk(dog)
	for i: int in 10:
		dog.tick(0.5)
	dog.release()
	assert_eq((ctx["stats"] as PuppyState).to_dict(), stats_before, "the injected stats are identical")
	assert_eq(GameState.to_dict(), saved, "GameState is identical")
	_free_all(ctx)


# --- the real house and a scene change (a fresh SceneRouter) -------------------------------------------

func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 3000
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


## An attached dog (energy 10, curious) in the house; returns [host, router, dog, stats].
func _attached_in_house() -> Array:
	var host := Node2D.new()
	host.name = "DogHomecomingTestWorldHost"
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = 0.01
	_tree().root.add_child(router)
	router.load_registry()
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var stats: PuppyState = PuppyState.from_balance()
	stats.temperament_id = "curious"
	stats.set_stat("energy", 10.0)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.get_mover().step_time = STEP
	dog.attach_to_player(router)
	assert_true(await _go(router, "house", "start"))
	return [host, router, dog, stats]


func _cleanup(host: Node2D, router: SceneRouterScript, dog: DogController) -> void:
	dog.detach_from_player()
	host.queue_free()
	router.queue_free()
	await _tree().process_frame


func test_the_real_house_bed_has_one_free_cell_beside_it() -> void:
	var parts: Array = await _attached_in_house()
	var router: SceneRouterScript = parts[1]
	var dog: DogController = parts[2]
	var world: Node = router.get_world()
	var bed: Vector2i = world.call("get_marker_cell", "object:bed")
	var grid: WorldGrid = world.call("get_grid")
	assert_eq(dog.play_homecoming(), "lie_down")
	assert_eq(dog._home_bed, bed, "the walk goes to the real bed's resting cell")
	assert_true(dog._home_path.size() <= 8)
	for i: int in 30:
		if not dog._home_busy:
			break
		dog.tick(0.05)
		assert_true(grid.get_occupant(bed) == null, "nobody on the bed tile")
		await _wait_until(func() -> bool: return not dog.get_mover().is_moving())
	assert_false(dog._home_busy)
	assert_eq(WorldGrid.manhattan(dog.get_mover().cell, bed), 1, "beside the bed")
	assert_false(grid.is_blocked(dog.get_mover().cell, dog), "on a walkable cell")
	assert_eq(dog.get_rest_toward(), bed - dog.get_mover().cell)
	assert_eq(dog.get_pose(), "lie_down")
	await _cleanup(parts[0], router, dog)


func test_a_scene_change_mid_walk_cancels_the_homecoming() -> void:
	var parts: Array = await _attached_in_house()
	var router: SceneRouterScript = parts[1]
	var dog: DogController = parts[2]
	assert_eq(dog.play_homecoming(), "lie_down")
	dog.tick(0.05)
	await _wait_until(func() -> bool: return not dog.get_mover().is_moving())
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_false(dog.is_held(), "nothing stays held into the next world")
	assert_eq(dog._hold_owner, "")
	assert_false(dog._home_busy, "the walk is gone")
	assert_eq(dog._home_pose, "")
	assert_eq(dog.get_pose(), "stand")
	assert_eq(dog.get_rest_toward(), Vector2i.ZERO)
	assert_true(dog.follow.is_bound(), "following the player in the new world")
	var cell: Vector2i = dog.get_mover().cell
	dog.tick(0.05)
	assert_false(dog._home_busy)
	assert_false(dog.is_held())
	assert_eq(dog.get_mover().cell, cell, "no walk continues")
	await _cleanup(parts[0], router, dog)
