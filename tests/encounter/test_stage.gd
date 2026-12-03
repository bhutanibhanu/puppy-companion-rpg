## encounter-emma-cooper T5: Stage.find (design §4.1). The real neighborhood map: every Emma route
## waypoint, and the cells between them along the path loop, has a stage with the player beside
## her and the puppy near the player. Each rule is rejected in isolation on small hand-built grids
## (a control run passes, one change makes it {}), a pinched sidewalk gives {}, the result is
## deterministic and its path is walkable cell by cell.
extends "res://tests/test_case.gd"

const Stage := preload("res://scripts/encounter/stage.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")

const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"
const EMMA_WAYPOINTS: Array[String] = ["waypoint:park_bench", "waypoint:path_loop_1",
		"waypoint:path_loop_4", "waypoint:park_entrance", "waypoint:sidewalk_park"]


# --- Helpers ---

## The shipped staging numbers merged with leave_radius, the way the controller builds them.
func _tuning(overrides: Dictionary = {}) -> Dictionary:
	var db: EncounterDB = EncounterDB.load_default()
	var t: Dictionary = db.get_tuning("staging")
	t["leave_radius"] = db.get_tuning("leave_radius")
	for key in t.keys():
		if str(key).begins_with("_"):
			t.erase(key)
	for key in overrides:
		t[key] = overrides[key]
	return t


func _open(width: int, height: int, solid: Array[Vector2i] = []) -> WorldGrid:
	return WorldGrid.from_cells(Rect2i(0, 0, width, height), solid)


func _actors(emma: Vector2i, player: Vector2i, puppy: Vector2i, cooper: Vector2i) -> Dictionary:
	return {"emma": emma, "player": player, "puppy": puppy, "cooper": cooper}


## A row of players at x 9, puppy behind at 8, Emma at 10, Cooper trailing at 11, in `grid`.
func _row_actors() -> Dictionary:
	return _actors(Vector2i(10, 4), Vector2i(9, 4), Vector2i(8, 4), Vector2i(11, 4))


func _real() -> Dictionary:
	var map: AsciiMap = AsciiMap.load_file(NEIGHBORHOOD_PATH)
	assert_true(map.is_valid(), "the neighborhood map loads")
	var solid: Array[Vector2i] = []
	var size: Vector2i = map.get_size()
	for y in size.y:
		for x in size.x:
			if map.is_solid(Vector2i(x, y)):
				solid.append(Vector2i(x, y))
	var doors: Array[Vector2i] = []
	for marker: String in map.get_markers():
		if marker.begins_with("door:"):
			doors.append_array(map.get_marker_cells(marker))
	return {"map": map, "grid": WorldGrid.from_cells(map.get_rect(), solid), "doors": doors}


func _walkable(grid: WorldGrid, cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and not grid.is_solid(cell)


## Free neighbors of `cell` (walkable, not in `not_these`), neighbors4 order.
func _free_neighbors(grid: WorldGrid, cell: Vector2i, not_these: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for n in WorldGrid.neighbors4(cell):
		if _walkable(grid, n) and not n in not_these:
			out.append(n)
	return out


## Asserts the stage's shape: path walkable and adjacent step by step, ending on E, C beside E.
func _assert_shape(grid: WorldGrid, emma: Vector2i, stage: Dictionary, label: String) -> void:
	assert_false(stage.is_empty(), "%s: has a stage" % label)
	if stage.is_empty():
		return
	var path: Array[Vector2i] = stage["path"]
	var prev: Vector2i = emma
	for cell in path:
		assert_eq(WorldGrid.manhattan(prev, cell), 1, "%s: step %s -> %s adjacent" % [label, prev, cell])
		assert_true(_walkable(grid, cell), "%s: %s walkable" % [label, cell])
		prev = cell
	assert_eq(prev, stage["emma_cell"], "%s: path ends on E" % label)
	assert_eq(WorldGrid.manhattan(stage["emma_cell"], stage["cooper_start"]), 1, "%s: C beside E" % label)
	assert_true(path.size() <= int(_tuning()["walk_max"]), "%s: within walk_max" % label)


## Runs find with the player on each free neighbor of `emma` and the puppy on each free neighbor
## of the player (not Emma's cell), Cooper on a free neighbor of Emma. Returns the failures as
## text lines ("emma player puppy").
func _failures_around(grid: WorldGrid, doors: Array[Vector2i], emma: Vector2i, tuning: Dictionary,
		all_puppy_cells: bool = true) -> Array[String]:
	var out: Array[String] = []
	var players: Array[Vector2i] = _free_neighbors(grid, emma, [])
	for player in players:
		var behind: Vector2i = player + (player - emma)
		var puppies: Array[Vector2i] = _free_neighbors(grid, player, [emma])
		if not all_puppy_cells:
			var one: Array[Vector2i] = []
			if _walkable(grid, behind):
				one.append(behind)
			elif not puppies.is_empty():
				one.append(puppies[0])
			puppies = one
		for puppy in puppies:
			var cooper_cells: Array[Vector2i] = _free_neighbors(grid, emma, [player, puppy])
			var cooper: Vector2i = cooper_cells[0] if not cooper_cells.is_empty() else emma
			var stage: Dictionary = Stage.find(grid, _actors(emma, player, puppy, cooper), tuning, doors)
			if stage.is_empty():
				out.append("emma %s player %s puppy %s" % [emma, player, puppy])
			else:
				_assert_shape(grid, emma, stage, "emma %s player %s puppy %s" % [emma, player, puppy])
	return out


# --- (a) every Emma route waypoint on the real map ---

func test_real_map_every_emma_waypoint_has_a_stage() -> void:
	var real: Dictionary = _real()
	var grid: WorldGrid = real["grid"]
	var map: AsciiMap = real["map"]
	var tuning: Dictionary = _tuning()
	var doors: Array[Vector2i] = real["doors"]
	assert_false(doors.is_empty(), "the map has a door cell")
	for marker in EMMA_WAYPOINTS:
		assert_true(map.has_marker(marker), "%s exists" % marker)
		var cell: Vector2i = map.get_marker_cell(marker)
		var failures: Array[String] = _failures_around(grid, doors, cell, tuning)
		assert_eq(failures, [] as Array[String], "%s %s has a stage for every player and puppy cell" % [marker, cell])


# --- (b) between waypoints along the path loop ---

func _run(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var step: Vector2i = Vector2i(signi(to.x - from.x), signi(to.y - from.y))
	var cell: Vector2i = from
	out.append(cell)
	while cell != to:
		cell += step
		out.append(cell)
	return out


func test_real_map_every_cell_of_the_path_loop_runs_has_a_stage() -> void:
	var real: Dictionary = _real()
	var grid: WorldGrid = real["grid"]
	var tuning: Dictionary = _tuning()
	var doors: Array[Vector2i] = real["doors"]
	var cells: Array[Vector2i] = []
	cells.append_array(_run(Vector2i(5, 16), Vector2i(18, 16)))  # north run
	cells.append_array(_run(Vector2i(19, 16), Vector2i(19, 23)))  # east run
	cells.append_array(_run(Vector2i(18, 23), Vector2i(5, 23)))  # south run
	cells.append_array(_run(Vector2i(4, 16), Vector2i(4, 23)))  # west run
	var failures: Array[String] = []
	for cell in cells:
		assert_true(_walkable(grid, cell), "loop cell %s is walkable" % cell)
		failures.append_array(_failures_around(grid, doors, cell, tuning, false))
	assert_eq(failures, [] as Array[String], "every path-loop cell has a stage")


# --- (c) each rule rejected in isolation ---

func test_baseline_has_a_stage() -> void:
	var grid: WorldGrid = _open(30, 9)
	var stage: Dictionary = Stage.find(grid, _row_actors(), _tuning())
	assert_false(stage.is_empty(), "the open room works")
	_assert_shape(grid, Vector2i(10, 4), stage, "baseline")
	assert_eq(stage["axis"], Vector2i(1, 0), "axis from the player toward Emma")
	assert_eq((stage["back_cells"] as Array).size(), 2, "back_room cells")
	assert_true((stage["retreat_path"] as Array).size() >= 2, "retreat has at least 2 steps")
	assert_true(WorldGrid.manhattan(stage["cooper_start"], Vector2i(8, 4)) >= 6, "C is far enough from the puppy")


func test_rule1_distance_below_minimum_in_a_tiny_room() -> void:
	# 7 x 3 room, puppy in the top middle: no cell is 6 away from it.
	var tiny: WorldGrid = _open(7, 3)
	var actors: Dictionary = _actors(Vector2i(4, 1), Vector2i(3, 1), Vector2i(3, 0), Vector2i(5, 1))
	assert_eq(Stage.find(tiny, actors, _tuning()), {}, "tiny room has no stage")
	# Control: the same layout in a big room has one.
	assert_false(Stage.find(_open(20, 9), actors, _tuning()).is_empty(), "control: a big room has one")
	# And the minimum itself decides: a smaller observe_min lets the tiny room work (back_room 1).
	var easy: Dictionary = Stage.find(tiny, actors, _tuning({"observe_min": 2, "back_room": 1}))
	assert_false(easy.is_empty(), "control: a lower observe_min fits the tiny room")


func test_rule1_distance_boundary_is_observe_min_plus_margin() -> void:
	var grid: WorldGrid = _open(30, 9)
	var stage: Dictionary = Stage.find(grid, _row_actors(), _tuning())
	var puppy: Vector2i = Vector2i(8, 4)
	assert_eq(WorldGrid.manhattan(stage["cooper_start"], puppy), 6, "nearest C is exactly observe_min + margin")
	var wider: Dictionary = Stage.find(grid, _row_actors(), _tuning({"staging_margin": 3}))
	assert_true(WorldGrid.manhattan(wider["cooper_start"], puppy) >= 8, "a bigger margin pushes C out")


func test_rule1_no_free_cell_beside_e() -> void:
	# Every cell around the only possible Emma cells is solid except Emma's own: a 1-cell cell.
	var solid: Array[Vector2i] = [Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4), Vector2i(5, 6)]
	var grid: WorldGrid = _open(11, 11, solid)
	var actors: Dictionary = _actors(Vector2i(5, 5), Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2))
	assert_eq(Stage.find(grid, actors, _tuning({"back_room": 0})), {}, "Emma boxed in: no free cell beside E")
	# Control: open one side, so a neighbor exists (far puppy).
	var open_solid: Array[Vector2i] = [Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4)]
	var far_actors: Dictionary = _actors(Vector2i(5, 5), Vector2i(2, 5), Vector2i(0, 5), Vector2i(5, 6))
	assert_false(Stage.find(_open(11, 11, open_solid), far_actors, _tuning({"back_room": 0})).is_empty(),
			"control: one free side gives a stage")


func test_rule2_no_monotone_path_to_the_puppy() -> void:
	# The puppy sits in a cup open only to the left (walls above, below and right). Emma and the
	# player are on the right, and walk_max 6 keeps the open left side out of her reach, so every
	# candidate has C on the right, where no monotone path can enter the cup.
	var puppy: Vector2i = Vector2i(10, 4)
	var cup: Array[Vector2i] = [Vector2i(10, 3), Vector2i(10, 5), Vector2i(11, 4)]
	var actors: Dictionary = _actors(Vector2i(13, 4), Vector2i(12, 4), puppy, Vector2i(14, 4))
	var tuning: Dictionary = _tuning({"walk_max": 6})
	assert_eq(Stage.find(_open(20, 9, cup), actors, tuning), {}, "no monotone path into the cup")
	assert_false(Stage.find(_open(20, 9), actors, tuning).is_empty(), "control: without the cup there is a stage")
	# Control: with a longer walk Emma reaches the open side and finds a stage there.
	assert_false(Stage.find(_open(20, 9, cup), actors, _tuning({"walk_max": 8})).is_empty(), "control: the open side works")


func test_rule2_no_cell_within_the_lead_that_is_closer() -> void:
	var grid: WorldGrid = _open(30, 9)
	assert_false(Stage.find(grid, _row_actors(), _tuning()).is_empty(), "control: lead_reach 2 works")
	assert_eq(Stage.find(grid, _row_actors(), _tuning({"lead_reach": 0})), {}, "lead_reach 0 leaves Cooper nowhere to go")


func test_rule3_not_enough_room_behind_emma() -> void:
	var grid: WorldGrid = _open(30, 9)
	assert_eq(Stage.find(grid, _row_actors(), _tuning({"back_room": 60})), {}, "more room behind than the world has")
	# Geometric: fences just behind every cell that could be E on a 1-column-wide candidate set.
	var solid: Array[Vector2i] = []
	for y in range(0, 9):
		solid.append(Vector2i(16, y))
	var walled: WorldGrid = _open(30, 9, solid)
	var stage: Dictionary = Stage.find(walled, _row_actors(), _tuning())
	if not stage.is_empty():
		assert_true(stage["emma_cell"].x <= 14 or stage["emma_cell"].x > 17 or stage["axis"] != Vector2i(1, 0),
				"never E with fewer than back_room cells before the wall")
	# E = (15,4) has only one cell (15 -> 16 is wall, so (16,4) is not free): fewer than 2.
	var near: Dictionary = {"emma": Vector2i(14, 4), "player": Vector2i(13, 4), "puppy": Vector2i(12, 4), "cooper": Vector2i(14, 5)}
	var only: Dictionary = Stage.find(walled, near, _tuning({"walk_max": 1, "observe_min": 0, "staging_margin": 0}))
	assert_true(only.is_empty() or (only["back_cells"] as Array).size() == 2, "back cells are never short")


func test_rule4_no_safe_retreat_when_boxed_in() -> void:
	# The player is in an alcove whose only exit is the puppy's cell.
	var alcove: Array[Vector2i] = [Vector2i(9, 3), Vector2i(9, 5), Vector2i(10, 4)]
	var actors: Dictionary = _actors(Vector2i(10, 3), Vector2i(9, 4), Vector2i(8, 4), Vector2i(11, 3))
	assert_eq(Stage.find(_open(30, 9, alcove), actors, _tuning()), {}, "boxed in: no retreat")
	# Control: the puppy steps aside, so the player has a way out.
	var aside: Dictionary = _actors(Vector2i(10, 3), Vector2i(9, 4), Vector2i(8, 3), Vector2i(11, 3))
	assert_false(Stage.find(_open(30, 9, alcove), aside, _tuning()).is_empty(), "control: a free exit gives a stage")


func test_rule4_retreat_path_is_free_and_ends_farther() -> void:
	var grid: WorldGrid = _open(30, 9)
	var actors: Dictionary = _row_actors()
	var stage: Dictionary = Stage.find(grid, actors, _tuning())
	var retreat: Array[Vector2i] = stage["retreat_path"]
	var prev: Vector2i = actors["player"]
	for cell in retreat:
		assert_eq(WorldGrid.manhattan(prev, cell), 1, "retreat step adjacent")
		assert_true(_walkable(grid, cell), "retreat cell free")
		assert_false(cell == actors["puppy"] or cell == stage["emma_cell"] or cell == stage["cooper_start"],
				"retreat avoids the puppy, E and C")
		prev = cell
	var gain: int = WorldGrid.manhattan(prev, stage["emma_cell"]) - WorldGrid.manhattan(actors["player"], stage["emma_cell"])
	assert_true(gain >= 2, "ends at least 2 farther from E")


func test_rule5_door_within_leave_radius() -> void:
	var grid: WorldGrid = _open(30, 9)
	var base: Dictionary = Stage.find(grid, _row_actors(), _tuning())
	var e: Vector2i = base["emma_cell"]
	var radius: int = int(_tuning()["leave_radius"])
	var far: Array[Vector2i] = [e + Vector2i(radius + 1, 0)]
	assert_eq(Stage.find(grid, _row_actors(), _tuning(), far)["emma_cell"], e, "a door at radius + 1 does not move E")
	var on_edge: Array[Vector2i] = [e + Vector2i(radius, 0)]
	var moved: Dictionary = Stage.find(grid, _row_actors(), _tuning(), on_edge)
	assert_true(moved.is_empty() or moved["emma_cell"] != e, "a door exactly at leave_radius rejects E")
	var centre: Array[Vector2i] = [Vector2i(14, 4)]
	assert_eq(Stage.find(grid, _row_actors(), _tuning({"leave_radius": 40}), centre), {}, "doors near every cell: no stage")


func test_avoid_cells_are_never_walked_or_chosen() -> void:
	var grid: WorldGrid = _open(30, 9)
	var base: Dictionary = Stage.find(grid, _row_actors(), _tuning())
	var avoid: Array[Vector2i] = [base["emma_cell"]]
	var other: Dictionary = Stage.find(grid, _row_actors(), _tuning(), [] as Array[Vector2i], avoid)
	assert_false(other.is_empty(), "another cell works")
	assert_true(other["emma_cell"] != base["emma_cell"], "the avoided cell is not chosen")
	assert_false(base["emma_cell"] in (other["path"] as Array), "and not walked through")


# --- (d) a pinched sidewalk ---

func test_pinched_one_wide_sidewalk_has_no_stage() -> void:
	# A 1-wide strip with the puppy behind the player: no room to retreat or to stage.
	var strip: WorldGrid = _open(30, 1)
	var actors: Dictionary = _actors(Vector2i(10, 0), Vector2i(9, 0), Vector2i(8, 0), Vector2i(11, 0))
	assert_eq(Stage.find(strip, actors, _tuning()), {}, "pinched sidewalk gives no stage")


# --- (e) determinism, (f) the path ---

func test_same_inputs_give_the_same_result() -> void:
	var real: Dictionary = _real()
	var grid: WorldGrid = real["grid"]
	var map: AsciiMap = real["map"]
	var emma: Vector2i = map.get_marker_cell("waypoint:park_bench")
	var actors: Dictionary = _actors(emma, emma + Vector2i(0, 1), emma + Vector2i(0, 2), emma + Vector2i(1, 0))
	var doors: Array[Vector2i] = real["doors"]
	var one: Dictionary = Stage.find(grid, actors, _tuning(), doors)
	var two: Dictionary = Stage.find(grid, actors, _tuning(), doors)
	assert_eq(one, two, "equal results")
	assert_false(one.is_empty(), "and the park bench has a stage")


func test_path_is_walkable_and_starts_next_to_emma() -> void:
	var solid: Array[Vector2i] = [Vector2i(12, 3), Vector2i(12, 4), Vector2i(12, 5)]
	var grid: WorldGrid = _open(30, 9, solid)
	var actors: Dictionary = _actors(Vector2i(10, 4), Vector2i(9, 4), Vector2i(8, 4), Vector2i(11, 4))
	var stage: Dictionary = Stage.find(grid, actors, _tuning())
	_assert_shape(grid, Vector2i(10, 4), stage, "around a wall")
	var path: Array[Vector2i] = stage["path"]
	if not path.is_empty():
		assert_eq(WorldGrid.manhattan(path[0], Vector2i(10, 4)), 1, "first step adjacent to Emma")
		assert_false(Vector2i(10, 4) in path, "path excludes Emma's own cell")


func test_already_at_the_stage_gives_an_empty_path() -> void:
	var grid: WorldGrid = _open(30, 9)
	var first: Dictionary = Stage.find(grid, _row_actors(), _tuning())
	var e: Vector2i = first["emma_cell"]
	var player: Vector2i = e - first["axis"]
	var puppy: Vector2i = player - first["axis"]
	var again: Dictionary = Stage.find(grid, _actors(e, player, puppy, first["cooper_start"]), _tuning())
	if not again.is_empty() and again["emma_cell"] == e:
		assert_eq(again["path"], [] as Array[Vector2i], "no steps when already on E")


func test_bad_inputs_give_empty() -> void:
	var grid: WorldGrid = _open(10, 10)
	assert_eq(Stage.find(grid, _row_actors(), {}), {}, "tuning without keys")
	assert_eq(Stage.find(grid, {"emma": Vector2i.ZERO}, _tuning()), {}, "actors without keys")
	assert_eq(Stage.find(grid, _actors(Vector2i(50, 50), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3)), _tuning()),
			{}, "Emma out of bounds")
