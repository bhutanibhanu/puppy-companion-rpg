## T6: WorldGrid cell math, solidity sources, bounds, occupancy, and distance helpers.
## Actors are plain RefCounted objects unless a test needs a Node (freed in the test).
extends "res://tests/test_case.gd"

const WorldGrid := preload("res://scripts/core/world_grid.gd")

## 10 x 8 cells, (0,0)..(9,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 10, 8)


func _grid(solid: Array[Vector2i] = []) -> WorldGrid:
	return WorldGrid.from_cells(BOUNDS, solid)


# --- Cell math ---------------------------------------------------------------------------------

func test_tile_size_is_16() -> void:
	assert_eq(WorldGrid.TILE_SIZE, 16)


func test_cell_to_world_is_cell_center() -> void:
	assert_eq(WorldGrid.cell_to_world(Vector2i(0, 0)), Vector2(8, 8))
	assert_eq(WorldGrid.cell_to_world(Vector2i(2, 3)), Vector2(40, 56))
	assert_eq(WorldGrid.cell_to_world(Vector2i(-1, -2)), Vector2(-8, -24))


func test_world_to_cell_edges_and_negatives() -> void:
	assert_eq(WorldGrid.world_to_cell(Vector2(0, 0)), Vector2i(0, 0), "top-left corner")
	assert_eq(WorldGrid.world_to_cell(Vector2(15.99, 15.99)), Vector2i(0, 0), "just inside")
	assert_eq(WorldGrid.world_to_cell(Vector2(16, 16)), Vector2i(1, 1), "next cell's edge")
	assert_eq(WorldGrid.world_to_cell(Vector2(-1, -1)), Vector2i(-1, -1), "floor, not truncate")
	assert_eq(WorldGrid.world_to_cell(Vector2(-16, -16)), Vector2i(-1, -1))
	assert_eq(WorldGrid.world_to_cell(Vector2(-16.01, 0)), Vector2i(-2, 0))
	assert_eq(WorldGrid.world_to_cell(Vector2(31.5, -0.5)), Vector2i(1, -1))


func test_cell_world_round_trip() -> void:
	for x in range(-3, 4):
		for y in range(-3, 4):
			var cell := Vector2i(x, y)
			assert_eq(WorldGrid.world_to_cell(WorldGrid.cell_to_world(cell)), cell, str(cell))


func test_neighbors4_fixed_order() -> void:
	assert_eq(WorldGrid.neighbors4(Vector2i(3, 3)),
			[Vector2i(3, 2), Vector2i(3, 4), Vector2i(2, 3), Vector2i(4, 3)] as Array[Vector2i])


func test_distance_helpers() -> void:
	var a := Vector2i(1, 1)
	assert_eq(WorldGrid.manhattan(a, a), 0)
	assert_eq(WorldGrid.chebyshev(a, a), 0)
	assert_eq(WorldGrid.manhattan(a, Vector2i(4, -3)), 7)
	assert_eq(WorldGrid.chebyshev(a, Vector2i(4, -3)), 4)
	assert_eq(WorldGrid.manhattan(Vector2i(-2, 0), Vector2i(1, 0)), 3, "straight line")
	assert_eq(WorldGrid.chebyshev(Vector2i(-2, 0), Vector2i(1, 0)), 3, "straight line")
	assert_eq(WorldGrid.manhattan(a, Vector2i(2, 2)), 2, "diagonal neighbor")
	assert_eq(WorldGrid.chebyshev(a, Vector2i(2, 2)), 1, "diagonal neighbor")
	assert_eq(WorldGrid.manhattan(Vector2i(4, -3), a), 7, "symmetric")


# --- Bounds and solidity -----------------------------------------------------------------------

func test_bounds() -> void:
	var grid := _grid()
	assert_eq(grid.get_bounds(), BOUNDS)
	assert_true(grid.in_bounds(Vector2i(0, 0)))
	assert_true(grid.in_bounds(Vector2i(9, 7)))
	assert_false(grid.in_bounds(Vector2i(10, 0)))
	assert_false(grid.in_bounds(Vector2i(0, 8)))
	assert_false(grid.in_bounds(Vector2i(-1, 0)))


func test_injected_solid_cells() -> void:
	var grid := _grid([Vector2i(2, 2), Vector2i(3, 2)] as Array[Vector2i])
	assert_true(grid.is_solid(Vector2i(2, 2)))
	assert_true(grid.is_solid(Vector2i(3, 2)))
	assert_false(grid.is_solid(Vector2i(4, 2)))
	grid.set_solid_cells([Vector2i(4, 2)] as Array[Vector2i])
	assert_false(grid.is_solid(Vector2i(2, 2)), "set_solid_cells replaces the set")
	assert_true(grid.is_solid(Vector2i(4, 2)))


func test_is_blocked_solid_out_of_bounds_free() -> void:
	var grid := _grid([Vector2i(2, 2)] as Array[Vector2i])
	assert_true(grid.is_blocked(Vector2i(2, 2)), "solid")
	assert_true(grid.is_blocked(Vector2i(-1, 0)), "out of bounds")
	assert_true(grid.is_blocked(Vector2i(10, 7)), "out of bounds")
	assert_false(grid.is_blocked(Vector2i(1, 1)), "free floor")


func test_is_blocked_occupied_and_ignore_actor() -> void:
	var grid := _grid()
	var a := RefCounted.new()
	var b := RefCounted.new()
	assert_true(grid.occupy(a, Vector2i(1, 1)))
	assert_true(grid.is_blocked(Vector2i(1, 1)), "occupied")
	assert_true(grid.is_blocked(Vector2i(1, 1), b), "occupied by someone other than b")
	assert_false(grid.is_blocked(Vector2i(1, 1), a), "a's own cell doesn't block a")
	var solid_grid := _grid([Vector2i(1, 1)] as Array[Vector2i])
	assert_true(solid_grid.is_blocked(Vector2i(1, 1), a), "ignore_actor never ignores solidity")


# --- Occupancy ---------------------------------------------------------------------------------

func test_occupy_and_queries() -> void:
	var grid := _grid()
	var a := RefCounted.new()
	assert_false(grid.has_actor(a))
	assert_eq(grid.get_occupant(Vector2i(1, 1)), null)
	assert_true(grid.occupy(a, Vector2i(1, 1)))
	assert_true(grid.has_actor(a))
	assert_eq(grid.get_cell(a), Vector2i(1, 1))
	assert_eq(grid.get_occupant(Vector2i(1, 1)), a)
	assert_true(grid.occupy(a, Vector2i(1, 1)), "re-occupying own cell is a no-op true")


func test_double_occupy_refused() -> void:
	var grid := _grid()
	var a := RefCounted.new()
	var b := RefCounted.new()
	assert_true(grid.occupy(a, Vector2i(1, 1)))
	assert_false(grid.occupy(b, Vector2i(1, 1)), "cell already held")
	assert_eq(grid.get_occupant(Vector2i(1, 1)), a, "first occupant kept")
	assert_false(grid.has_actor(b))


func test_occupy_refuses_solid_out_of_bounds_and_second_cell() -> void:
	var grid := _grid([Vector2i(2, 2)] as Array[Vector2i])
	var a := RefCounted.new()
	assert_false(grid.occupy(a, Vector2i(2, 2)), "solid")
	assert_false(grid.occupy(a, Vector2i(-1, 0)), "out of bounds")
	assert_false(grid.has_actor(a))
	assert_false(grid.occupy(null, Vector2i(1, 1)), "null actor")
	assert_true(grid.occupy(a, Vector2i(1, 1)))
	assert_false(grid.occupy(a, Vector2i(3, 3)), "already on another cell: use move_occupant")
	assert_eq(grid.get_cell(a), Vector2i(1, 1))
	assert_eq(grid.get_occupant(Vector2i(3, 3)), null)


func test_vacate() -> void:
	var grid := _grid()
	var a := RefCounted.new()
	assert_false(grid.vacate(a), "not registered")
	grid.occupy(a, Vector2i(1, 1))
	assert_true(grid.vacate(a))
	assert_false(grid.has_actor(a))
	assert_eq(grid.get_occupant(Vector2i(1, 1)), null)
	assert_false(grid.is_blocked(Vector2i(1, 1)))
	assert_eq(grid.get_cell(a), WorldGrid.NO_CELL)


func test_move_occupant_frees_old_cell_immediately() -> void:
	var grid := _grid()
	var leader := RefCounted.new()
	var follower := RefCounted.new()
	grid.occupy(leader, Vector2i(2, 1))
	grid.occupy(follower, Vector2i(1, 1))
	assert_true(grid.move_occupant(leader, Vector2i(3, 1)))
	assert_eq(grid.get_cell(leader), Vector2i(3, 1))
	assert_eq(grid.get_occupant(Vector2i(3, 1)), leader)
	assert_eq(grid.get_occupant(Vector2i(2, 1)), null, "old cell freed")
	assert_true(grid.move_occupant(follower, Vector2i(2, 1)), "trail: follower enters the cell just left")
	assert_eq(grid.get_occupant(Vector2i(1, 1)), null)


func test_move_occupant_refusals() -> void:
	var grid := _grid([Vector2i(1, 2)] as Array[Vector2i])
	var a := RefCounted.new()
	var b := RefCounted.new()
	grid.occupy(a, Vector2i(1, 1))
	grid.occupy(b, Vector2i(2, 1))
	assert_false(grid.move_occupant(a, Vector2i(2, 1)), "occupied by another: never displace")
	assert_eq(grid.get_cell(a), Vector2i(1, 1))
	assert_eq(grid.get_cell(b), Vector2i(2, 1))
	assert_false(grid.move_occupant(a, Vector2i(1, 2)), "solid")
	assert_false(grid.move_occupant(a, Vector2i(1, -1)), "out of bounds")
	assert_eq(grid.get_cell(a), Vector2i(1, 1), "unchanged after refusals")
	assert_eq(grid.get_occupant(Vector2i(1, 1)), a)
	assert_false(grid.move_occupant(RefCounted.new(), Vector2i(5, 5)), "unregistered actor")
	assert_eq(grid.get_occupant(Vector2i(5, 5)), null)
	assert_true(grid.move_occupant(a, Vector2i(1, 1)), "own cell is a no-op true")
	assert_eq(grid.get_cell(a), Vector2i(1, 1))


func test_freed_occupant_is_treated_as_gone() -> void:
	var grid := _grid()
	var node := Node.new()
	assert_true(grid.occupy(node, Vector2i(4, 4)))
	node.free()
	assert_eq(grid.get_occupant(Vector2i(4, 4)), null)
	assert_false(grid.is_blocked(Vector2i(4, 4)), "freed actor no longer blocks")
	var b := RefCounted.new()
	assert_true(grid.occupy(b, Vector2i(4, 4)), "cell can be taken again")
	assert_eq(grid.get_occupant(Vector2i(4, 4)), b)


# --- TileMapLayer solidity source --------------------------------------------------------------

## A 2-tile TileSet built in code: atlas (0,0) is floor, (1,0) is solid. Returns [layer, source_id].
func _make_layer(with_solid_layer: bool = true) -> Array:
	var texture := ImageTexture.create_from_image(Image.create(32, 16, false, Image.FORMAT_RGBA8))
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(16, 16)
	if with_solid_layer:
		tile_set.add_custom_data_layer()
		tile_set.set_custom_data_layer_name(0, "solid")
		tile_set.set_custom_data_layer_type(0, TYPE_BOOL)
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = Vector2i(16, 16)
	var source_id: int = tile_set.add_source(source)
	source.create_tile(Vector2i(0, 0))
	source.create_tile(Vector2i(1, 0))
	if with_solid_layer:
		source.get_tile_data(Vector2i(1, 0), 0).set_custom_data("solid", true)
	var layer := TileMapLayer.new()
	layer.tile_set = tile_set
	# 4 x 3 used rect from (0,0) to (3,2): a wall at (1,1), floor elsewhere, (2,1) left empty.
	for x in 4:
		for y in 3:
			if Vector2i(x, y) != Vector2i(2, 1):
				layer.set_cell(Vector2i(x, y), source_id, Vector2i(0, 0))
	layer.set_cell(Vector2i(1, 1), source_id, Vector2i(1, 0))
	return [layer, source_id]


func test_tile_layer_solidity_and_used_rect_bounds() -> void:
	var made: Array = _make_layer()
	var layer: TileMapLayer = made[0]
	var grid := WorldGrid.from_tile_layer(layer)
	assert_eq(grid.get_bounds(), Rect2i(0, 0, 4, 3), "bounds default to the used rect")
	assert_true(grid.is_solid(Vector2i(1, 1)), "solid tile")
	assert_false(grid.is_solid(Vector2i(0, 0)), "floor tile")
	assert_false(grid.is_solid(Vector2i(2, 1)), "empty cell inside bounds is not solid")
	assert_true(grid.is_blocked(Vector2i(1, 1)))
	assert_false(grid.is_blocked(Vector2i(2, 1)))
	assert_true(grid.is_blocked(Vector2i(4, 0)), "outside the used rect")
	layer.set_cell(Vector2i(0, 0), made[1], Vector2i(1, 0))
	assert_true(grid.is_solid(Vector2i(0, 0)), "tile changes are read live")
	grid.set_solid_cells([Vector2i(3, 2)] as Array[Vector2i])
	assert_true(grid.is_solid(Vector2i(3, 2)), "injected cells add to the layer")
	assert_true(grid.is_solid(Vector2i(1, 1)))
	layer.free()


func test_tile_layer_explicit_bounds() -> void:
	var layer: TileMapLayer = _make_layer()[0]
	var grid := WorldGrid.from_tile_layer(layer, Rect2i(-2, -2, 20, 20))
	assert_eq(grid.get_bounds(), Rect2i(-2, -2, 20, 20))
	assert_false(grid.is_blocked(Vector2i(-1, -1)), "explicit bounds override the used rect")
	assert_true(grid.is_blocked(Vector2i(1, 1)))
	layer.free()


func test_tile_layer_without_solid_data_has_no_solid_tiles() -> void:
	var layer: TileMapLayer = _make_layer(false)[0]
	var grid := WorldGrid.from_tile_layer(layer)  # logs an error by design
	assert_false(grid.is_solid(Vector2i(1, 1)))
	assert_eq(grid.get_bounds(), Rect2i(0, 0, 4, 3))
	layer.free()
