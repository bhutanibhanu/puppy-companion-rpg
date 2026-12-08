## World M1 T5 (DECISIONS D-035; npc-m5 D-190 added four): the 12 `waypoint:` markers the npc lane routes NPCs through
## (spec 03 §2). Loads the real neighborhood map and checks the names, the guarantees (one
## walkable cell, reachable from every spawn, outside area:encounter, off and not beside a door or
## spawn cell, not a chokepoint), each placement rule, and that the waypoint table in
## docs/lanes/world.md matches the map (so the npc contract doc can't drift).
## Every node a test creates is freed before it returns (scene: queue_free + one frame).
extends "res://tests/test_case.gd"

const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"
const LANE_NOTES_PATH: String = "res://docs/lanes/world.md"
## The waypoint table's section heading in the lane notes (the table follows it).
const LANE_TABLE_HEADING: String = "### Waypoints (npc lane contract)"
const PREFIX: String = "waypoint:"

## The names agreed with npc-m1 (owner-relayed 2026-11-10) plus the four npc-m5 added (D-190: the north and south roaming routes). Exactly these, no others.
const NAMES: Array[String] = ["waypoint:park_bench", "waypoint:park_entrance", "waypoint:porch_plants",
	"waypoint:path_loop_1", "waypoint:path_loop_2", "waypoint:path_loop_3", "waypoint:path_loop_4",
	"waypoint:sidewalk_park", "waypoint:front_yard", "waypoint:north_sidewalk", "waypoint:flower_beds",
	"waypoint:sidewalk_east"]
## The four npc-m5 markers: name -> [cell, tile it keeps]. Each is one cell on its old tile (grass or sidewalk).
const NPC_M5_MARKERS: Dictionary = {
	"waypoint:front_yard": [Vector2i(10, 7), "grass"],
	"waypoint:north_sidewalk": [Vector2i(22, 9), "sidewalk"],
	"waypoint:flower_beds": [Vector2i(27, 8), "grass"],
	"waypoint:sidewalk_east": [Vector2i(25, 12), "sidewalk"],
}
## Loop corners in clockwise order: NW, NE, SE, SW.
const LOOP: Array[String] = ["waypoint:path_loop_1", "waypoint:path_loop_2", "waypoint:path_loop_3",
	"waypoint:path_loop_4"]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _map() -> AsciiMap:
	return AsciiMap.load_file(NEIGHBORHOOD_PATH)


func _all_cells(map: AsciiMap) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var size: Vector2i = map.get_size()
	for y in size.y:
		for x in size.x:
			out.append(Vector2i(x, y))
	return out


func _walkable_count(map: AsciiMap) -> int:
	return _all_cells(map).filter(func(c: Vector2i) -> bool: return map.is_walkable(c)).size()


## Walkable cells reachable from `start` by orthogonal steps, never entering `blocked`.
func _reachable(map: AsciiMap, start: Vector2i, blocked: Dictionary = {}) -> Dictionary:
	var seen: Dictionary = {}
	if not map.is_walkable(start) or blocked.has(start):
		return seen
	var queue: Array[Vector2i] = [start]
	seen[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for next in WorldGrid.neighbors4(cell):
			if not seen.has(next) and not blocked.has(next) and map.is_walkable(next):
				seen[next] = true
				queue.append(next)
	return seen


## 4-connected blobs of cells whose tile id is `tile`.
func _blobs(map: AsciiMap, tile: String) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for cell in _all_cells(map):
		if map.get_tile_id(cell) != tile or seen.has(cell):
			continue
		var blob: Array[Vector2i] = [cell]
		seen[cell] = true
		var i: int = 0
		while i < blob.size():
			for n in WorldGrid.neighbors4(blob[i]):
				if not seen.has(n) and map.get_tile_id(n) == tile:
					seen[n] = true
					blob.append(n)
			i += 1
		out.append(blob)
	return out


func _bounds(cells: Array) -> Rect2i:
	var rect := Rect2i(cells[0], Vector2i.ONE)
	for c: Vector2i in cells:
		rect = rect.merge(Rect2i(c, Vector2i.ONE))
	return rect


func _prefixed_cells(map: AsciiMap, prefix: String) -> Dictionary:
	var out: Dictionary = {}
	for name: String in map.get_markers():
		if name.begins_with(prefix):
			for c: Vector2i in map.get_marker_cells(name):
				out[c] = name
	return out


## Door cells: every door: marker cell and every door tile.
func _door_cells(map: AsciiMap) -> Dictionary:
	var out: Dictionary = _prefixed_cells(map, "door:")
	for c in _all_cells(map):
		if map.get_tile_id(c) == "door":
			out[c] = "door tile"
	return out


## The park: the bounds of the biggest fence blob.
func _park(map: AsciiMap) -> Rect2i:
	var fences: Array = _blobs(map, "fence")
	fences.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	return _bounds(fences[0])


## The gate: the walkable cells in the park's north fence row.
func _gate(map: AsciiMap) -> Array[Vector2i]:
	var park: Rect2i = _park(map)
	var out: Array[Vector2i] = []
	for x in range(park.position.x, park.end.x):
		var cell := Vector2i(x, park.position.y)
		if map.is_walkable(cell):
			out.append(cell)
	return out


## The waypoint table rows in docs/lanes/world.md: marker name -> cell (NO_CELL if unparsable),
## plus "_header" -> the header row and "_count" -> how many waypoint rows were listed.
func _lane_table() -> Dictionary:
	var out: Dictionary = {"_header": "", "_count": 0}
	var text: String = FileAccess.get_file_as_string(LANE_NOTES_PATH)
	var in_section: bool = false
	var cell_re := RegEx.create_from_string("\\((\\d+)\\s*,\\s*(\\d+)\\)")
	for raw in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("#"):
			in_section = line == LANE_TABLE_HEADING
			continue
		if not in_section or not line.begins_with("|"):
			continue
		if (out["_header"] as String).is_empty():
			out["_header"] = line
		if not line.begins_with("| `" + PREFIX):
			continue
		var cols: PackedStringArray = line.split("|")
		var name: String = cols[1].strip_edges().trim_prefix("`").trim_suffix("`")
		var m: RegExMatch = cell_re.search(cols[2]) if cols.size() > 2 else null
		out[name] = Vector2i(int(m.get_string(1)), int(m.get_string(2))) if m != null else AsciiMap.NO_CELL
		out["_count"] = int(out["_count"]) + 1
	return out


# --- Names ---------------------------------------------------------------------------------------

func test_exactly_the_twelve_agreed_waypoints_each_one_cell() -> void:
	var map: AsciiMap = _map()
	assert_eq(map.get_errors(), PackedStringArray(), "the neighborhood map is valid")
	var found: Array[String] = []
	for name: String in map.get_markers():
		if name.begins_with(PREFIX):
			found.append(name)
	found.sort()
	var expected: Array[String] = NAMES.duplicate()
	expected.sort()
	assert_eq(found, expected, "exactly the 12 agreed waypoint names")
	for name in NAMES:
		assert_eq(map.get_marker_cells(name).size(), 1, "%s marks exactly one cell" % name)


func test_house_has_no_waypoints() -> void:
	var house: AsciiMap = AsciiMap.load_file("res://data/maps/house.json")
	for name: String in house.get_markers():
		assert_false(name.begins_with(PREFIX), "the house has no waypoint (%s)" % name)


# --- Guarantees ----------------------------------------------------------------------------------

func test_each_waypoint_is_walkable_reachable_and_off_the_encounter_area() -> void:
	var map: AsciiMap = _map()
	var encounter: Array[Vector2i] = map.get_marker_cells("area:encounter")
	assert_false(encounter.is_empty(), "area:encounter exists")
	var spawns: Dictionary = _prefixed_cells(map, "spawn:")
	assert_false(spawns.is_empty(), "the map has a spawn")
	for name in NAMES:
		var cell: Vector2i = map.get_marker_cell(name)
		assert_true(map.is_walkable(cell), "%s %s is walkable" % [name, cell])
		assert_false(cell in encounter, "%s %s is outside area:encounter" % [name, cell])
		for spawn_cell: Vector2i in spawns:
			assert_has(_reachable(map, spawn_cell), cell, "%s is reachable from %s" % [name, spawns[spawn_cell]])


func test_each_waypoint_is_off_and_not_beside_a_door_or_spawn() -> void:
	var map: AsciiMap = _map()
	var keep_off: Dictionary = _door_cells(map)
	keep_off.merge(_prefixed_cells(map, "spawn:"))
	assert_true(keep_off.size() >= 2, "a door and a spawn to keep off: %s" % [keep_off])
	for name in NAMES:
		var cell: Vector2i = map.get_marker_cell(name)
		assert_false(keep_off.has(cell), "%s %s is not on a door or spawn cell" % [name, cell])
		for n in WorldGrid.neighbors4(cell):
			assert_false(keep_off.has(n), "%s %s is not 4-adjacent to %s" % [name, cell, keep_off.get(n, "")])


func test_no_waypoint_is_a_chokepoint() -> void:
	var map: AsciiMap = _map()
	var start: Vector2i = map.get_marker_cell("spawn:from_house")
	var walkable: int = _walkable_count(map)
	assert_eq(_reachable(map, start).size(), walkable, "one connected walkable component")
	for name in NAMES:
		var cell: Vector2i = map.get_marker_cell(name)
		var reach: Dictionary = _reachable(map, start, {cell: true})
		assert_eq(reach.size(), walkable - 1,
				"with %s %s blocked, every other walkable cell is still reachable" % [name, cell])


# --- Placement -----------------------------------------------------------------------------------

func test_park_bench_is_directly_south_of_a_bench() -> void:
	var map: AsciiMap = _map()
	var cell: Vector2i = map.get_marker_cell("waypoint:park_bench")
	assert_eq(map.get_tile_id(cell + Vector2i.UP), "bench", "a bench is directly north of %s" % [cell])
	assert_true(_park(map).grow(-1).has_point(cell), "the bench waypoint is inside the park")


func test_park_entrance_is_directly_inside_the_gate() -> void:
	var map: AsciiMap = _map()
	var park: Rect2i = _park(map)
	var gate: Array[Vector2i] = _gate(map)
	assert_true(gate.size() >= 2, "the gate is at least 2 walkable cells wide: %s" % [gate])
	var cell: Vector2i = map.get_marker_cell("waypoint:park_entrance")
	var north: Vector2i = cell + Vector2i.UP
	assert_eq(north.y, park.position.y, "north of %s is the park's fence row" % [cell])
	assert_has(gate, north, "north of %s is a walkable gate cell" % [cell])
	assert_true(park.grow(-1).has_point(cell), "%s is inside the park" % [cell])


func test_porch_plants_is_south_of_plants_on_the_neighbors_porch() -> void:
	var map: AsciiMap = _map()
	var cell: Vector2i = map.get_marker_cell("waypoint:porch_plants")
	var plants: Vector2i = cell + Vector2i.UP
	assert_eq(map.get_tile_id(plants), "plants", "plants directly north of %s" % [cell])
	assert_true(WorldGrid.neighbors4(plants).any(func(n: Vector2i) -> bool: return map.get_tile_id(n) == "porch"),
			"the plants %s stand on a porch" % [plants])
	var door: Vector2i = map.get_marker_cell("door:player_house")
	var owner_house := Rect2i()
	var player_house := Rect2i()
	for blob: Array in _blobs(map, "house_wall"):
		var around: Rect2i = _bounds(blob).grow(1)
		if WorldGrid.neighbors4(door).any(func(n: Vector2i) -> bool: return n in blob):
			player_house = around
		elif around.has_point(plants):
			owner_house = around
	assert_true(player_house.has_area(), "found the player's house (the door's wall)")
	assert_true(owner_house.has_area(), "the plants %s belong to a house" % [plants])
	assert_false(player_house.has_point(plants), "the plants %s are not at the player's house" % [plants])


func test_path_loop_corners_are_a_clockwise_rectangle_of_path() -> void:
	var map: AsciiMap = _map()
	var c: Array[Vector2i] = []
	for name in LOOP:
		c.append(map.get_marker_cell(name))
	assert_eq(c[0].y, c[1].y, "1 (NW) and 2 (NE) share the north run")
	assert_eq(c[1].x, c[2].x, "2 (NE) and 3 (SE) share the east run")
	assert_eq(c[2].y, c[3].y, "3 (SE) and 4 (SW) share the south run")
	assert_eq(c[3].x, c[0].x, "4 (SW) and 1 (NW) share the west run")
	assert_true(c[0].x < c[1].x and c[0].y < c[3].y, "1 is NW, 2 NE, 3 SE, 4 SW: %s" % [c])
	assert_true(_park(map).grow(-1).encloses(Rect2i(c[0], c[2] - c[0] + Vector2i.ONE)), "the loop is inside the park")
	var off_path: Array[Vector2i] = []
	for i in 4:
		var a: Vector2i = c[i]
		var b: Vector2i = c[(i + 1) % 4]
		var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		var p: Vector2i = a
		while true:
			if map.get_tile_id(p) != "path" or not map.is_walkable(p):
				off_path.append(p)
			if p == b:
				break
			p += step
	assert_eq(off_path, [] as Array[Vector2i], "every cell on 1->2->3->4->1 is a walkable path tile")


func test_sidewalk_park_is_a_sidewalk_cell_near_the_gate() -> void:
	var map: AsciiMap = _map()
	var cell: Vector2i = map.get_marker_cell("waypoint:sidewalk_park")
	assert_eq(map.get_tile_id(cell), "sidewalk", "%s is sidewalk" % [cell])
	var gate: Array[Vector2i] = _gate(map)
	assert_true(gate.any(func(g: Vector2i) -> bool: return WorldGrid.manhattan(cell, g) <= 3),
			"%s is within 3 cells of the gate %s" % [cell, gate])
	assert_false(_park(map).has_point(cell), "%s is outside the park" % [cell])


func test_the_four_npc_m5_markers_sit_on_their_cells_and_keep_their_tiles() -> void:
	var map: AsciiMap = _map()
	for name: String in NPC_M5_MARKERS:
		var spec: Array = NPC_M5_MARKERS[name]
		var cell: Vector2i = map.get_marker_cell(name)
		assert_eq(cell, spec[0], "%s is at %s" % [name, spec[0]])
		assert_eq(map.get_tile_id(cell), spec[1], "%s keeps its old %s tile" % [name, spec[1]])
		assert_true(map.is_walkable(cell), "%s is walkable" % name)
		assert_false(cell in map.get_marker_cells("area:encounter"), "%s is outside area:encounter" % name)


# --- Scene and lane-notes contract ---------------------------------------------------------------

func test_scene_get_marker_cell_returns_the_waypoints() -> void:
	# The npc lane reads waypoints with world.get_marker_cell("waypoint:<id>") (no API change).
	var map: AsciiMap = _map()
	var scene: Node2D = NeighborhoodScene.instantiate()
	_tree().root.add_child(scene)
	for name in NAMES:
		assert_eq(scene.call("get_marker_cell", name), map.get_marker_cell(name), "scene %s" % name)
		assert_false(scene.call("get_grid").is_blocked(map.get_marker_cell(name)), "%s is open in the grid" % name)
	scene.queue_free()
	await _tree().process_frame


func test_lane_notes_waypoint_table_matches_the_map() -> void:
	assert_true(FileAccess.file_exists(LANE_NOTES_PATH), "docs/lanes/world.md exists")
	var map: AsciiMap = _map()
	var table: Dictionary = _lane_table()
	var header: String = table["_header"]
	assert_true(header.contains("Marker") and header.contains("Cell"),
			"the waypoint table has a Marker | Cell header: '%s'" % header)
	assert_eq(table["_count"], NAMES.size(), "the table lists 12 waypoint rows")
	var listed: Array[String] = []
	for key: String in table:
		if not key.begins_with("_"):
			listed.append(key)
	listed.sort()
	var expected: Array[String] = NAMES.duplicate()
	expected.sort()
	assert_eq(listed, expected, "the table lists exactly the 12 names")
	for name in NAMES:
		assert_eq(table.get(name, AsciiMap.NO_CELL), map.get_marker_cell(name), "docs/lanes/world.md cell for %s" % name)
