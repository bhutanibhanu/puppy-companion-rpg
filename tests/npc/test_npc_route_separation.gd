## npc-m5 T5 (D-190), the DATA acceptance of the two routes on the real neighborhood map (no actors, no time): Emma owns the south side (every stop at
## row >= 12), Mrs. Wilson the north side (every stop at row <= 9); no shared stop; every Emma stop is at least 6 cells from every Wilson stop
## (Manhattan); every consecutive pair of stops, wrap included, has a static path with doors and spawns avoided; no stop is on or beside a door,
## spawn or `object:*` cell, on a discovery access cell or (9,9) (the park sign's), or inside area:encounter; and the legs porch_plants -> front_yard
## and front_yard -> north_sidewalk touch a discovery or sign access cell for at most one step. Neither route crosses the road (rows 10-11).
extends "res://tests/test_case.gd"

const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const MAP_PATH: String = "res://data/maps/neighborhood.json"
const MIN_STOP_DISTANCE: int = 6
const ROAD_ROWS: Array[int] = [10, 11]


func _stops(world: Node, npc_id: String) -> Array[Vector2i]:
	var def: Dictionary = NpcDB.load_default().get_def(npc_id)
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "%s's route resolves" % npc_id)
	var out: Array[Vector2i] = []
	for wp: Dictionary in route["waypoints"]:
		out.append(wp["cell"])
	return out


## Every `object:*` cell, and the walkable cells beside the discovery props and the signs ("access cells").
func _object_cells(map: AsciiMap) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for name: String in map.get_markers():
		if name.begins_with("object:"):
			out.append_array(map.get_marker_cells(name))
	return out


func _access_cells(map: AsciiMap) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _object_cells(map):
		for n: Vector2i in WorldGrid.neighbors4(cell):
			if map.is_walkable(n) and not n in out:
				out.append(n)
	return out


func test_south_and_north_halves_and_no_shared_stop() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	var emma: Array[Vector2i] = _stops(world, "emma")
	var wilson: Array[Vector2i] = _stops(world, "mrs_wilson")
	assert_eq(emma.size(), 8, "Emma has 8 stops")
	assert_eq(wilson.size(), 10, "Mrs. Wilson has 10 route entries (porch and front yard four times, then the sidewalk and the flower beds)")
	var distinct: Array[Vector2i] = []
	for cell: Vector2i in wilson:
		if not cell in distinct:
			distinct.append(cell)
	assert_eq(distinct.size(), 4, "on 4 distinct cells")
	for cell: Vector2i in emma:
		assert_true(cell.y >= 12, "Emma's stop %s is on the south side (row >= 12)" % [cell])
		assert_false(cell.y in ROAD_ROWS, "%s is not on the road" % [cell])
		assert_false(cell in wilson, "%s is not shared with Mrs. Wilson" % [cell])
	for cell: Vector2i in wilson:
		assert_true(cell.y <= 9, "Mrs. Wilson's stop %s is on the north side (row <= 9)" % [cell])
	world.free()


func test_every_emma_stop_is_at_least_six_cells_from_every_wilson_stop() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	var emma: Array[Vector2i] = _stops(world, "emma")
	var wilson: Array[Vector2i] = _stops(world, "mrs_wilson")
	var closest: int = 1 << 30
	for a: Vector2i in emma:
		for b: Vector2i in wilson:
			closest = mini(closest, WorldGrid.manhattan(a, b))
			assert_true(WorldGrid.manhattan(a, b) >= MIN_STOP_DISTANCE, "Emma %s and Mrs. Wilson %s are >= %d apart (are %d)" % [a, b, MIN_STOP_DISTANCE, WorldGrid.manhattan(a, b)])
	print("[route_separation] closest Emma-Wilson stop distance: %d" % closest)
	world.free()


func test_every_consecutive_pair_has_a_static_path_with_doors_and_spawns_avoided() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	var grid: WorldGrid = world.call("get_grid")
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	for id: String in ["emma", "mrs_wilson"]:
		var stops: Array[Vector2i] = _stops(world, id)
		for i: int in stops.size():
			var a: Vector2i = stops[i]
			var b: Vector2i = stops[(i + 1) % stops.size()]
			var path: Array[Vector2i] = GridPath.find_path(grid, a, b, avoid)
			assert_false(path.is_empty(), "%s: %s -> %s has a path" % [id, a, b])
			for cell: Vector2i in path:
				assert_false(cell in avoid, "%s's leg %s -> %s avoids doors and spawns (%s)" % [id, a, b, cell])
	world.free()


func test_no_stop_is_on_or_beside_an_object_door_spawn_or_access_cell_or_in_the_encounter_area() -> void:
	var map: AsciiMap = AsciiMap.load_file(MAP_PATH)
	var world: Node = NeighborhoodScene.instantiate()
	var objects: Array[Vector2i] = _object_cells(map)
	var reserved: Array[Vector2i] = NpcActor.reserved_cells(world)
	var access: Array[Vector2i] = _access_cells(map)
	assert_true(Vector2i(11, 8) in objects, "the cat is one of the object cells")
	assert_true(Vector2i(9, 9) in access, "(9,9) is an access cell (the park sign's)")
	var encounter: Array[Vector2i] = map.get_marker_cells("area:encounter")
	for id: String in ["emma", "mrs_wilson"]:
		for stop: Vector2i in _stops(world, id):
			assert_false(stop in objects, "%s's stop %s is not an object cell" % [id, stop])
			assert_false(stop in reserved, "%s's stop %s is not a door or spawn" % [id, stop])
			assert_false(stop in access, "%s's stop %s is not a discovery or sign access cell" % [id, stop])
			assert_false(stop in encounter, "%s's stop %s is outside area:encounter" % [id, stop])
			for o: Vector2i in objects + reserved:
				assert_true(WorldGrid.manhattan(stop, o) > 1, "%s's stop %s is not beside %s" % [id, stop, o])
	world.free()


func test_the_front_yard_legs_do_not_linger_on_discovery_or_sign_access_cells() -> void:
	var map: AsciiMap = AsciiMap.load_file(MAP_PATH)
	var world: Node = NeighborhoodScene.instantiate()
	var grid: WorldGrid = world.call("get_grid")
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	var access: Array[Vector2i] = _access_cells(map)
	var s: Array[Vector2i] = _stops(world, "mrs_wilson")  # (porch_plants, front_yard) x 4, north_sidewalk, flower_beds
	for pair: Array in [[s[0], s[1]], [s[7], s[8]]]:  # porch_plants -> front_yard and front_yard -> north_sidewalk
		var path: Array[Vector2i] = GridPath.find_path(grid, pair[0], pair[1], avoid)
		assert_false(path.is_empty(), "leg %s -> %s has a path" % [pair[0], pair[1]])
		var run: int = 0
		var longest: int = 0
		for cell: Vector2i in path:
			run = run + 1 if cell in access else 0
			longest = maxi(longest, run)
		assert_true(longest <= 1, "leg %s -> %s: at most one consecutive step on an access cell (longest %d)" % [pair[0], pair[1], longest])
	world.free()


func test_neither_route_enters_the_road() -> void:
	var map: AsciiMap = AsciiMap.load_file(MAP_PATH)
	var world: Node = NeighborhoodScene.instantiate()
	var grid: WorldGrid = world.call("get_grid")
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	# The planner is a plain shortest path; check that no leg of either route passes through a road or crosswalk row.
	for id: String in ["emma", "mrs_wilson"]:
		var stops: Array[Vector2i] = _stops(world, id)
		for i: int in stops.size():
			var path: Array[Vector2i] = GridPath.find_path(grid, stops[i], stops[(i + 1) % stops.size()], avoid)
			for cell: Vector2i in path:
				assert_false(cell.y in ROAD_ROWS, "%s's leg %s -> %s stays off the road (%s)" % [id, stops[i], stops[(i + 1) % stops.size()], cell])
	assert_true(map.is_valid(), "the map is valid")
	world.free()
