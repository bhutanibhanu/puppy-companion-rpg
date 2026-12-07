## puppy-m2 T13: the pure BFS helper scripts/puppy/dog_path.gd. A WorldGrid fixture, no node, no frames.
extends "res://tests/test_case.gd"

const DogPath := preload("res://scripts/puppy/dog_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 8, 6)


func _cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Variant in list:
		out.append(c)
	return out


func _grid(solids: Array = []) -> WorldGrid:
	return WorldGrid.from_cells(BOUNDS, _cells(solids))


func test_a_straight_path_includes_the_start_and_the_goal() -> void:
	var path := DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(4, 1)]), null)
	assert_eq(path.size(), 4, "three steps plus the start")
	assert_eq(path[0], Vector2i(1, 1))
	assert_eq(path[3], Vector2i(4, 1))
	for i: int in range(1, path.size()):
		assert_eq(WorldGrid.manhattan(path[i - 1], path[i]), 1, "step %d is orthogonal" % i)


func test_already_on_a_goal_is_a_one_cell_path() -> void:
	var path := DogPath.shortest_path(_grid(), Vector2i(2, 2), _cells([Vector2i(2, 2), Vector2i(5, 5)]), null)
	assert_eq(path, _cells([Vector2i(2, 2)]))


func test_no_goals_and_a_null_grid_give_no_path() -> void:
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([]), null).size(), 0)
	assert_eq(DogPath.shortest_path(null, Vector2i(1, 1), _cells([Vector2i(2, 1)]), null).size(), 0)


func test_the_nearest_goal_wins_and_ties_go_to_the_earlier_goal() -> void:
	var near := Vector2i(3, 2)
	var far := Vector2i(6, 2)
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 2), _cells([far, near]), null).back(), near, "nearer wins")
	# (2,1) and (2,3) are both 2 steps from (1,2): the earlier goal in the list wins.
	var a := Vector2i(2, 1)
	var b := Vector2i(2, 3)
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 2), _cells([a, b]), null).back(), a, "a first")
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 2), _cells([b, a]), null).back(), b, "b first")


func test_it_is_deterministic_and_expands_in_directions_4_order() -> void:
	# From (1,1) to (3,3) there are several equally short routes; the same one comes back every time.
	var first := DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(3, 3)]), null)
	for i: int in 5:
		assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(3, 3)]), null), first)
	assert_eq(first.size(), 5)


func test_solid_cells_and_walls_are_walked_around() -> void:
	# A wall at x=3 with a gap at y=4.
	var solids: Array = [Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2), Vector2i(3, 3)]
	var path := DogPath.shortest_path(_grid(solids), Vector2i(1, 1), _cells([Vector2i(5, 1)]), null)
	assert_true(path.size() > 5, "longer than the straight line")
	assert_has(path, Vector2i(3, 4), "through the gap")
	for cell: Vector2i in path:
		assert_false(cell in _cells(solids), "never a solid cell")


func test_an_occupied_cell_blocks_for_others_but_not_for_the_actor() -> void:
	var grid := _grid()
	var me := Node.new()
	var other := Node.new()
	grid.occupy(me, Vector2i(1, 1))
	grid.occupy(other, Vector2i(2, 1))
	var path := DogPath.shortest_path(grid, Vector2i(1, 1), _cells([Vector2i(3, 1)]), me)
	assert_false(Vector2i(2, 1) in path, "walks around the other actor")
	assert_eq(path.size(), 5)
	# Without the actor, its own start cell is not even tested; a goal held by someone else is unreachable.
	assert_eq(DogPath.shortest_path(grid, Vector2i(1, 1), _cells([Vector2i(2, 1)]), me).size(), 0, "a held goal")
	me.free()
	other.free()


func test_avoided_cells_are_never_entered_and_an_avoided_goal_is_unreachable() -> void:
	var path := DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(3, 1)]), null, _cells([Vector2i(2, 1)]))
	assert_false(Vector2i(2, 1) in path)
	assert_eq(path.size(), 5)
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(3, 1)]), null, _cells([Vector2i(3, 1)])).size(), 0)


func test_boxed_in_and_blocked_goals_give_no_path() -> void:
	var boxed: Array = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]
	assert_eq(DogPath.shortest_path(_grid(boxed), Vector2i(1, 1), _cells([Vector2i(5, 5)]), null).size(), 0, "boxed in")
	assert_eq(DogPath.shortest_path(_grid([Vector2i(5, 5)]), Vector2i(1, 1), _cells([Vector2i(5, 5)]), null).size(), 0, "solid goal")
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(9, 9)]), null).size(), 0, "out of bounds goal")


func test_max_steps_limits_the_search() -> void:
	var goal := _cells([Vector2i(6, 1)])
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), goal, null, [], 5).size(), 6, "exactly 5 steps is found")
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), goal, null, [], 4).size(), 0, "4 steps is not enough")
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), goal, null, [], -1).size(), 6, "negative: no limit")
	assert_eq(DogPath.shortest_path(_grid(), Vector2i(1, 1), _cells([Vector2i(1, 1)]), null, [], 0).size(), 1, "0 steps: already there")
