## World M2 T2: ParkRegion.interior and ParkRegion.contains. Hand-built rooms (WorldGrid.from_cells)
## cover a 1-wide gate, a 2-wide gate, a closed room and the bad starts (wall, out of bounds, in the
## gates). The real neighborhood case builds its grid from AsciiMap the way test_walk_map.gd does
## (bounds = map rect, solid cells = map.is_solid) and starts at waypoint:park_entrance with the two
## area:park_arrival cells as gates.
extends "res://tests/test_case.gd"

const ParkRegion := preload("res://scripts/world/park_region.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"

## A 9x7 field. The room's walls are the ring x 1..7, y 1..5, so its interior is x 2..6, y 2..4
## (15 cells). Everything outside the ring is open ground, so a leak is visible.
const BOUNDS := Rect2i(0, 0, 9, 7)
const ROOM_START := Vector2i(4, 3)


## The ring of wall cells, minus the cells in `openings`.
func _ring(openings: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(1, 6):
		for x in range(1, 8):
			var on_ring: bool = x == 1 or x == 7 or y == 1 or y == 5
			if on_ring and not Vector2i(x, y) in openings:
				out.append(Vector2i(x, y))
	return out


func _room_interior() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(2, 5):
		for x in range(2, 7):
			out.append(Vector2i(x, y))
	return out


func _room(openings: Array[Vector2i]) -> WorldGrid:
	return WorldGrid.from_cells(BOUNDS, _ring(openings))


func _is_row_major(cells: Array[Vector2i]) -> bool:
	for i in range(1, cells.size()):
		var a: Vector2i = cells[i - 1]
		var b: Vector2i = cells[i]
		if a.y > b.y or (a.y == b.y and a.x >= b.x):
			return false
	return true


func test_one_wide_gate_room_interior_excludes_outside_and_gate() -> void:
	var gates: Array[Vector2i] = [Vector2i(4, 5)]
	var grid: WorldGrid = _room(gates)
	var got: Array[Vector2i] = ParkRegion.interior(grid, ROOM_START, gates)
	assert_eq(got, _room_interior(), "the 5x3 room, no gate cell, nothing outside")
	assert_has(got, ROOM_START, "start itself is included")
	assert_false(Vector2i(4, 5) in got, "the gate cell is not interior")
	assert_false(Vector2i(4, 6) in got, "the cell outside the gate is not interior")
	assert_false(Vector2i(0, 0) in got, "the outer corner is not interior")


func test_two_wide_gate_room_interior_excludes_outside_and_gates() -> void:
	var gates: Array[Vector2i] = [Vector2i(3, 5), Vector2i(4, 5)]
	var grid: WorldGrid = _room(gates)
	var got: Array[Vector2i] = ParkRegion.interior(grid, ROOM_START, gates)
	assert_eq(got, _room_interior(), "the same 5x3 room")
	for gate in gates:
		assert_false(gate in got, "gate %s is not interior" % [gate])
	assert_false(Vector2i(3, 6) in got, "outside the gate is not interior")
	assert_false(Vector2i(4, 6) in got, "outside the gate is not interior")


func test_without_the_gate_cells_as_walls_the_flood_leaks_outside() -> void:
	for gates: Array[Vector2i] in [[Vector2i(4, 5)] as Array[Vector2i], [Vector2i(3, 5), Vector2i(4, 5)] as Array[Vector2i]]:
		var grid: WorldGrid = _room(gates)
		var none: Array[Vector2i] = []
		var leaked: Array[Vector2i] = ParkRegion.interior(grid, ROOM_START, none)
		assert_true(leaked.size() > _room_interior().size(), "no gates passed: %s leaks (%d cells)" % [gates, leaked.size()])
		assert_has(leaked, Vector2i(4, 6), "the leak reaches the cell outside the gate")
		assert_has(leaked, Vector2i(0, 0), "the leak reaches the far corner")
		assert_has(leaked, gates[0], "the open gate cell is walkable when not a wall")


func test_closed_room_needs_no_gate() -> void:
	var grid: WorldGrid = _room([])
	var none: Array[Vector2i] = []
	assert_eq(ParkRegion.interior(grid, ROOM_START, none), _room_interior(), "a closed room is just its interior")


func test_single_cell_room_is_just_start() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 3, 3), [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)])
	var none: Array[Vector2i] = []
	assert_eq(ParkRegion.interior(grid, Vector2i(1, 1), none), [Vector2i(1, 1)] as Array[Vector2i], "only start")


func test_result_is_sorted_row_major_and_deterministic() -> void:
	var gates: Array[Vector2i] = [Vector2i(3, 5), Vector2i(4, 5)]
	var grid: WorldGrid = _room(gates)
	var first: Array[Vector2i] = ParkRegion.interior(grid, ROOM_START, gates)
	assert_true(_is_row_major(first), "sorted by y then x")
	# A different start inside the room gives the same array (order does not depend on discovery).
	assert_eq(ParkRegion.interior(grid, Vector2i(6, 4), gates), first, "same room, same array from another start")
	assert_eq(ParkRegion.interior(grid, ROOM_START, gates), first, "a second run gives the same array")
	# Sorted even when the leak makes a big irregular blob.
	var none: Array[Vector2i] = []
	assert_true(_is_row_major(ParkRegion.interior(grid, ROOM_START, none)), "the leaked fill is sorted too")


func test_bad_starts_return_empty() -> void:
	var gates: Array[Vector2i] = [Vector2i(4, 5)]
	var grid: WorldGrid = _room(gates)
	var empty: Array[Vector2i] = []
	assert_eq(ParkRegion.interior(grid, Vector2i(1, 1), gates), empty, "start on a wall")
	assert_eq(ParkRegion.interior(grid, Vector2i(-1, 3), gates), empty, "start out of bounds (negative)")
	assert_eq(ParkRegion.interior(grid, Vector2i(9, 3), gates), empty, "start out of bounds (past the edge)")
	assert_eq(ParkRegion.interior(grid, Vector2i(4, 5), gates), empty, "start in the gate cells")
	var two: Array[Vector2i] = [Vector2i(3, 5), Vector2i(4, 5)]
	assert_eq(ParkRegion.interior(_room(two), Vector2i(3, 5), two), empty, "start in a 2-wide gate")


func test_null_grid_returns_empty_without_crashing() -> void:
	var none: Array[Vector2i] = []
	assert_eq(ParkRegion.interior(null, Vector2i(1, 1), none), none, "null grid gives []")


func test_actors_do_not_change_the_interior() -> void:
	var gates: Array[Vector2i] = [Vector2i(4, 5)]
	var grid: WorldGrid = _room(gates)
	var actor: Node2D = Node2D.new()
	assert_true(grid.occupy(actor, Vector2i(3, 3)), "an actor stands in the room")
	assert_eq(ParkRegion.interior(grid, ROOM_START, gates), _room_interior(), "occupancy is ignored")
	grid.vacate(actor)
	actor.free()


func test_contains_is_true_for_interior_and_gates_only() -> void:
	var gates: Array[Vector2i] = [Vector2i(3, 5), Vector2i(4, 5)]
	var grid: WorldGrid = _room(gates)
	var inside: Array[Vector2i] = ParkRegion.interior(grid, ROOM_START, gates)
	for cell in inside:
		assert_true(ParkRegion.contains(inside, gates, cell), "interior cell %s" % [cell])
	for gate in gates:
		assert_true(ParkRegion.contains(inside, gates, gate), "gate cell %s" % [gate])
	assert_false(ParkRegion.contains(inside, gates, Vector2i(4, 6)), "outside the gate")
	assert_false(ParkRegion.contains(inside, gates, Vector2i(1, 1)), "a wall")
	assert_false(ParkRegion.contains(inside, gates, Vector2i(-1, -1)), "out of bounds")
	var none: Array[Vector2i] = []
	assert_false(ParkRegion.contains(none, none, Vector2i(2, 2)), "empty interior and gates contain nothing")


# --- The real neighborhood map -------------------------------------------------------------------

func _real_grid(map: AsciiMap) -> WorldGrid:
	var solid: Array[Vector2i] = []
	var size: Vector2i = map.get_size()
	for y in size.y:
		for x in size.x:
			if map.is_solid(Vector2i(x, y)):
				solid.append(Vector2i(x, y))
	return WorldGrid.from_cells(map.get_rect(), solid)


func test_real_map_park_interior() -> void:
	var map: AsciiMap = AsciiMap.load_file(NEIGHBORHOOD_PATH)
	assert_eq(map.get_errors(), PackedStringArray(), "the neighborhood map is valid")
	var grid: WorldGrid = _real_grid(map)
	var gates: Array[Vector2i] = map.get_marker_cells("area:park_arrival")
	assert_eq(gates, [Vector2i(10, 13), Vector2i(11, 13)] as Array[Vector2i], "the two gate cells")
	var start: Vector2i = map.get_marker_cell("waypoint:park_entrance")
	var inside: Array[Vector2i] = ParkRegion.interior(grid, start, gates)
	assert_false(inside.is_empty(), "the park has an interior")
	assert_has(inside, start, "park_entrance itself is interior")
	assert_true(_is_row_major(inside), "sorted row-major")
	assert_has(inside, map.get_marker_cell("waypoint:park_bench"), "the bench waypoint is in the park")
	for i in range(1, 5):
		var name: String = "waypoint:path_loop_%d" % i
		assert_has(inside, map.get_marker_cell(name), "%s is in the park" % name)
	assert_false(map.get_marker_cell("spawn:from_house") in inside, "spawn:from_house is outside")
	assert_false(map.get_marker_cell("waypoint:sidewalk_park") in inside, "the sidewalk waypoint is outside")
	for cell in map.get_marker_cells("area:encounter"):
		assert_false(cell in inside, "encounter cell %s is outside" % [cell])
	for gate in gates:
		assert_false(gate in inside, "gate %s is not interior" % [gate])
	# The gate cells are what keep the park closed: without them the fill reaches the sidewalk.
	var none: Array[Vector2i] = []
	var leaked: Array[Vector2i] = ParkRegion.interior(grid, start, none)
	assert_has(leaked, map.get_marker_cell("waypoint:sidewalk_park"), "without the gates the fill leaks to the sidewalk")


func test_real_map_contains() -> void:
	var map: AsciiMap = AsciiMap.load_file(NEIGHBORHOOD_PATH)
	var grid: WorldGrid = _real_grid(map)
	var gates: Array[Vector2i] = map.get_marker_cells("area:park_arrival")
	var inside: Array[Vector2i] = ParkRegion.interior(grid, map.get_marker_cell("waypoint:park_entrance"), gates)
	for cell in inside:
		assert_true(ParkRegion.contains(inside, gates, cell), "interior cell %s" % [cell])
	for gate in gates:
		assert_true(ParkRegion.contains(inside, gates, gate), "gate cell %s" % [gate])
	assert_false(ParkRegion.contains(inside, gates, map.get_marker_cell("waypoint:sidewalk_park")), "the sidewalk waypoint")
	assert_false(ParkRegion.contains(inside, gates, map.get_marker_cell("spawn:from_house")), "spawn:from_house")
