## npc-m1 T1: GridPath.find_path — shortest 4-direction BFS over static solidity, deterministic
## tie-break, avoid cells (target exempt), no path, invalid endpoints, actors ignored.
extends "res://tests/test_case.gd"

const GridPath := preload("res://scripts/npc/grid_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

## 10 x 8 cells, (0,0)..(9,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 10, 8)


func _grid(solid: Array[Vector2i] = []) -> WorldGrid:
	return WorldGrid.from_cells(BOUNDS, solid)


## Column x = 3 solid from y = 0 to y = 5, leaving the gap at y = 6 and 7.
func _wall() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(0, 6):
		cells.append(Vector2i(3, y))
	return cells


## Checks the shape rules: ends at `to`, excludes `from`, every step 4-adjacent, and every cell
## in bounds, not solid, and not in `avoid` (except `to`).
func _assert_valid_path(grid: WorldGrid, path: Array[Vector2i], from: Vector2i, to: Vector2i,
		avoid: Array[Vector2i] = []) -> void:
	assert_false(path.is_empty(), "path exists")
	if path.is_empty():
		return
	assert_eq(path[path.size() - 1], to, "ends at to")
	assert_false(from in path, "excludes from")
	var prev: Vector2i = from
	for cell in path:
		assert_eq(WorldGrid.manhattan(prev, cell), 1, "step %s -> %s is 4-adjacent" % [prev, cell])
		assert_true(grid.in_bounds(cell), "%s in bounds" % [cell])
		assert_false(grid.is_solid(cell), "%s not solid" % [cell])
		if cell != to:
			assert_false(cell in avoid, "%s not avoided" % [cell])
		prev = cell


# --- Paths -------------------------------------------------------------------------------------

func test_straight_path() -> void:
	var grid := _grid()
	var path := GridPath.find_path(grid, Vector2i(1, 3), Vector2i(5, 3))
	assert_eq(path, [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)] as Array[Vector2i])
	assert_eq(GridPath.find_path(grid, Vector2i(5, 3), Vector2i(5, 1)),
			[Vector2i(5, 2), Vector2i(5, 1)] as Array[Vector2i], "vertical")


func test_adjacent_target_is_one_step() -> void:
	assert_eq(GridPath.find_path(_grid(), Vector2i(4, 4), Vector2i(4, 5)),
			[Vector2i(4, 5)] as Array[Vector2i])


func test_detour_around_wall() -> void:
	var grid := _grid(_wall())
	var from := Vector2i(1, 1)
	var to := Vector2i(5, 1)
	var path := GridPath.find_path(grid, from, to)
	_assert_valid_path(grid, path, from, to)
	# 4 across, 5 down to the gap at y = 6, 5 back up: 14 steps, through the gap.
	assert_eq(path.size(), 14, "shortest detour")
	assert_has(path, Vector2i(3, 6), "goes through the gap")


func test_tie_break_is_deterministic() -> void:
	var grid := _grid()
	var first := GridPath.find_path(grid, Vector2i(0, 0), Vector2i(2, 2))
	# BFS expands up, down, left, right; the first discoverer of each cell is its parent.
	assert_eq(first, [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)] as Array[Vector2i])
	assert_eq(GridPath.find_path(grid, Vector2i(0, 0), Vector2i(2, 2)), first, "same path again")
	assert_eq(GridPath.find_path(_grid(), Vector2i(0, 0), Vector2i(2, 2)), first, "same on a fresh grid")


func test_avoid_cells_force_a_detour() -> void:
	var grid := _grid()
	var from := Vector2i(1, 3)
	var to := Vector2i(5, 3)
	var avoid: Array[Vector2i] = [Vector2i(3, 3)]
	var path := GridPath.find_path(grid, from, to, avoid)
	_assert_valid_path(grid, path, from, to, avoid)
	assert_eq(path.size(), 6, "one step around the avoided cell and back")
	# An avoided cell plans exactly like a solid one.
	assert_eq(path, GridPath.find_path(_grid(avoid), from, to), "avoid == solid for planning")
	assert_false(grid.is_solid(Vector2i(3, 3)), "avoid does not change the grid")


func test_avoided_target_is_still_reachable() -> void:
	var grid := _grid()
	var avoid: Array[Vector2i] = [Vector2i(5, 3), Vector2i(7, 7)]
	assert_eq(GridPath.find_path(grid, Vector2i(1, 3), Vector2i(5, 3), avoid),
			[Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)] as Array[Vector2i])
	# Passing through an avoided cell is still refused when it isn't the target.
	var through := GridPath.find_path(grid, Vector2i(1, 3), Vector2i(6, 3), avoid)
	_assert_valid_path(grid, through, Vector2i(1, 3), Vector2i(6, 3), avoid)
	assert_false(Vector2i(5, 3) in through, "avoided cell not crossed")


# --- No path -----------------------------------------------------------------------------------

func test_walled_off_target_returns_empty() -> void:
	var boxed: Array[Vector2i] = [Vector2i(5, 2), Vector2i(5, 4), Vector2i(4, 3), Vector2i(6, 3)]
	assert_eq(GridPath.find_path(_grid(boxed), Vector2i(1, 3), Vector2i(5, 3)), [] as Array[Vector2i])
	var column: Array[Vector2i] = []
	for y in range(BOUNDS.position.y, BOUNDS.end.y):
		column.append(Vector2i(3, y))
	assert_eq(GridPath.find_path(_grid(column), Vector2i(1, 3), Vector2i(5, 3)), [] as Array[Vector2i],
			"full wall splits the grid")


func test_avoid_can_cut_off_the_target() -> void:
	var avoid: Array[Vector2i] = [Vector2i(5, 2), Vector2i(5, 4), Vector2i(4, 3), Vector2i(6, 3)]
	assert_eq(GridPath.find_path(_grid(), Vector2i(1, 3), Vector2i(5, 3), avoid), [] as Array[Vector2i])


func test_from_equals_to_returns_empty() -> void:
	assert_eq(GridPath.find_path(_grid(), Vector2i(4, 4), Vector2i(4, 4)), [] as Array[Vector2i])


func test_out_of_bounds_endpoints_return_empty() -> void:
	var grid := _grid()
	assert_eq(GridPath.find_path(grid, Vector2i(1, 3), Vector2i(10, 3)), [] as Array[Vector2i], "to out")
	assert_eq(GridPath.find_path(grid, Vector2i(1, 3), Vector2i(-1, 3)), [] as Array[Vector2i], "to negative")
	assert_eq(GridPath.find_path(grid, Vector2i(-1, 3), Vector2i(1, 3)), [] as Array[Vector2i], "from out")
	assert_eq(GridPath.find_path(grid, Vector2i(0, 8), Vector2i(0, 7)), [] as Array[Vector2i],
			"from out, next to a valid to")


func test_solid_target_returns_empty() -> void:
	var grid := _grid([Vector2i(5, 3)] as Array[Vector2i])
	assert_eq(GridPath.find_path(grid, Vector2i(1, 3), Vector2i(5, 3)), [] as Array[Vector2i])
	assert_eq(GridPath.find_path(grid, Vector2i(5, 2), Vector2i(5, 3)), [] as Array[Vector2i], "adjacent")


# --- Actors ------------------------------------------------------------------------------------

func test_occupied_cells_do_not_block_planning() -> void:
	var grid := _grid()
	var middle := Node2D.new()
	var at_target := Node2D.new()
	assert_true(grid.occupy(middle, Vector2i(3, 3)), "occupy the middle cell")
	assert_true(grid.occupy(at_target, Vector2i(5, 3)), "occupy the target")
	assert_true(grid.is_blocked(Vector2i(3, 3)), "the cell is blocked at runtime")
	assert_eq(GridPath.find_path(grid, Vector2i(1, 3), Vector2i(5, 3)),
			[Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)] as Array[Vector2i],
			"planning ignores occupancy")
	assert_eq(grid.get_occupant(Vector2i(3, 3)), middle, "planning changes no occupancy")
	grid.vacate(middle)
	grid.vacate(at_target)
	middle.free()
	at_target.free()


# --- is_walkable -------------------------------------------------------------------------------

func test_is_walkable() -> void:
	var grid := _grid([Vector2i(2, 2)] as Array[Vector2i])
	var avoid: Array[Vector2i] = [Vector2i(4, 4)]
	assert_true(GridPath.is_walkable(grid, Vector2i(1, 1)))
	assert_false(GridPath.is_walkable(grid, Vector2i(2, 2)), "solid")
	assert_false(GridPath.is_walkable(grid, Vector2i(10, 0)), "out of bounds")
	assert_false(GridPath.is_walkable(grid, Vector2i(4, 4), avoid), "avoided")
	assert_true(GridPath.is_walkable(grid, Vector2i(4, 4), avoid, Vector2i(4, 4)), "avoided target")
	assert_false(GridPath.is_walkable(grid, Vector2i(2, 2), avoid, Vector2i(2, 2)), "solid target")
