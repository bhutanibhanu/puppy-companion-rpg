## T10: FirstSpawn never hides the puppy behind the player (OQ-D22, R5).
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const FirstSpawn := preload("res://scripts/menus/first_spawn.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const NONE: Array[Vector2i] = []


func _grid(solid: Array[Vector2i] = NONE) -> WorldGrid:
	return WorldGrid.from_cells(Rect2i(0, 0, 12, 12), solid)


func test_the_first_choice_is_three_cells_east() -> void:
	assert_eq(FirstSpawn.choose_cell(_grid(), Vector2i(5, 5), NONE, null), Vector2i(8, 5))


func test_the_order_falls_through_west_below_then_close_by() -> void:
	var player := Vector2i(5, 5)
	var solid: Array[Vector2i] = [Vector2i(8, 5)]
	assert_eq(FirstSpawn.choose_cell(_grid(solid), player, NONE, null), Vector2i(2, 5), "east blocked -> three west")
	solid.append(Vector2i(2, 5))
	assert_eq(FirstSpawn.choose_cell(_grid(solid), player, NONE, null), Vector2i(5, 7), "then two below")
	solid.append(Vector2i(5, 7))
	assert_eq(FirstSpawn.choose_cell(_grid(solid), player, NONE, null), Vector2i(6, 5), "then one east")
	solid.append(Vector2i(6, 5))
	assert_eq(FirstSpawn.choose_cell(_grid(solid), player, NONE, null), Vector2i(4, 5), "then one west")
	solid.append(Vector2i(4, 5))
	assert_eq(FirstSpawn.choose_cell(_grid(solid), player, NONE, null), Vector2i(5, 6), "then one below")


func test_never_the_player_cell_or_the_cell_above_even_when_everything_else_is_blocked() -> void:
	var player := Vector2i(5, 5)
	var all_but_hidden: Array[Vector2i] = []
	for x: int in range(0, 12):
		for y: int in range(0, 12):
			var cell := Vector2i(x, y)
			if cell != player and cell != player + Vector2i.UP:
				all_but_hidden.append(cell)
	var grid: WorldGrid = _grid(all_but_hidden)
	assert_eq(FirstSpawn.choose_cell(grid, player, NONE, null), FirstSpawn.NO_CELL,
			"only the player's cell and the one above are free: nothing is returned")
	assert_true(FirstSpawn.is_hidden_cell(player, player))
	assert_true(FirstSpawn.is_hidden_cell(player + Vector2i.UP, player))
	assert_false(FirstSpawn.is_hidden_cell(player + Vector2i.DOWN, player))
	assert_false(FirstSpawn.is_hidden_cell(player + Vector2i.LEFT, player))


func test_door_cells_and_other_actors_are_skipped() -> void:
	var player := Vector2i(5, 5)
	var grid: WorldGrid = _grid()
	var excluded: Array[Vector2i] = [Vector2i(8, 5)]
	assert_eq(FirstSpawn.choose_cell(grid, player, excluded, null), Vector2i(2, 5), "an excluded (door) cell is skipped")
	var other := Node.new()
	assert_true(grid.occupy(other, Vector2i(2, 5)))
	assert_eq(FirstSpawn.choose_cell(grid, player, excluded, null), Vector2i(5, 7), "an occupied cell is skipped")
	var me := Node.new()
	assert_true(grid.occupy(me, Vector2i(5, 7)))
	assert_eq(FirstSpawn.choose_cell(grid, player, excluded, me), Vector2i(5, 7), "the puppy's own cell counts as free for it")
	other.free()
	me.free()


func test_no_facing_can_make_it_return_a_hidden_cell() -> void:
	# The rule never reads the facing: sweep every player cell of a small grid and every blocked pattern of the near ring.
	var grid: WorldGrid = _grid()
	for x: int in range(2, 10):
		for y: int in range(2, 10):
			var player := Vector2i(x, y)
			var cell: Vector2i = FirstSpawn.choose_cell(grid, player, NONE, null)
			assert_true(cell != player and cell != player + Vector2i.UP, "player %s -> %s" % [player, cell])
			assert_true(cell.x != player.x or cell.y > player.y, "east, west or below: %s from %s" % [cell, player])


func test_the_real_house_start_gives_eight_five() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted (quick start)")
	var world: Node = env.router.get_world()
	var grid: WorldGrid = world.call("get_grid")
	var doors: Array[Vector2i] = env.puppy().door_cells(world)
	assert_eq(env.player_cell(), Vector2i(5, 5))
	assert_eq(FirstSpawn.choose_cell(grid, env.player_cell(), doors, env.puppy()), Vector2i(8, 5), "across the room, east of the player")
	await env.free_all()


## Regression guard: the puppy lane's own placement outdoors never puts the puppy under the player either.
func test_the_neighborhood_arrival_never_hides_the_puppy() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted (quick start)")
	assert_true(await env.router.go_to("neighborhood", "from_house"), "outside")
	var player_cell: Vector2i = env.player_cell()
	var puppy_cell: Vector2i = env.puppy().get_mover().cell
	assert_eq(player_cell, Vector2i(5, 6))
	assert_false(FirstSpawn.is_hidden_cell(puppy_cell, player_cell), "puppy at %s with the player at %s" % [puppy_cell, player_cell])
	await env.free_all()
