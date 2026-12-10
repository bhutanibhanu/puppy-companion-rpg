## World M2 T1: the six prop markers and the park-arrival area on the real neighborhood map.
## Five discovery cells (`object:discovery_<id>`), the park sign (`object:park_sign`) and the two gate
## cells (`area:park_arrival`) are markers only: no tile id is added (placeholder `object` for the
## discoveries, `sign` for the sign). Checks the cells, tiles, solidity, and the placement rules
## (reachable neighbour, off the encounter area, off and not beside a door/spawn/waypoint, spread out).
## The grid is built from AsciiMap the way test_waypoints.gd does (is_walkable + neighbors4).
extends "res://tests/test_case.gd"

const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")

const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"
const SIGN_CELL := Vector2i(7, 7)  # the existing object:sign

## Marker name -> its one cell. (x, y), (0, 0) top-left.
const DISCOVERIES: Dictionary = {
	"object:discovery_hedgehog": Vector2i(3, 8),
	"object:discovery_cat": Vector2i(11, 8),
	"object:discovery_duckling": Vector2i(12, 18),
	"object:discovery_frog": Vector2i(7, 19),
	"object:discovery_bunny": Vector2i(17, 18),
}
const PARK_SIGN: String = "object:park_sign"
const GATE: String = "area:park_arrival"


func _map() -> AsciiMap:
	return AsciiMap.load_file(NEIGHBORHOOD_PATH)


func _all_cells(map: AsciiMap) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var size: Vector2i = map.get_size()
	for y in size.y:
		for x in size.x:
			out.append(Vector2i(x, y))
	return out


## Walkable cells reachable from `start` by orthogonal steps.
func _reachable(map: AsciiMap, start: Vector2i) -> Dictionary:
	var seen: Dictionary = {}
	if not map.is_walkable(start):
		return seen
	var queue: Array[Vector2i] = [start]
	seen[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for next in WorldGrid.neighbors4(cell):
			if not seen.has(next) and map.is_walkable(next):
				seen[next] = true
				queue.append(next)
	return seen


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


## The six prop markers: name -> cell.
func _props() -> Dictionary:
	var out: Dictionary = DISCOVERIES.duplicate()
	out[PARK_SIGN] = Vector2i(9, 8)
	return out


func test_map_loads_clean_at_the_same_size() -> void:
	var map: AsciiMap = _map()
	assert_eq(map.get_errors(), PackedStringArray(), "the neighborhood map is valid")
	assert_eq(map.get_size(), Vector2i(48, 28), "the map is still 48x28")


func test_each_prop_marker_marks_exactly_its_one_cell() -> void:
	var map: AsciiMap = _map()
	var props: Dictionary = _props()
	assert_eq(props.size(), 6, "five discoveries and the park sign")
	for name: String in props:
		assert_eq(map.get_marker_cells(name), [props[name]] as Array[Vector2i], "%s marks exactly %s" % [name, props[name]])


func test_prop_tiles_are_solid_and_no_tile_id_was_added() -> void:
	var map: AsciiMap = _map()
	for name: String in DISCOVERIES:
		var cell: Vector2i = DISCOVERIES[name]
		assert_eq(map.get_tile_id(cell), "object", "%s %s is the placeholder object tile" % [name, cell])
		assert_true(map.is_solid(cell), "%s %s is solid" % [name, cell])
		assert_false(map.is_walkable(cell), "%s %s is not walkable" % [name, cell])
	var sign_cell: Vector2i = map.get_marker_cell(PARK_SIGN)
	assert_eq(map.get_tile_id(sign_cell), "sign", "the park sign %s is the sign tile" % [sign_cell])
	assert_true(map.is_solid(sign_cell), "the park sign is solid")
	var ids: Array[String] = PlaceholderTileset.tile_ids()
	assert_eq(ids.size(), 29, "the placeholder table still has 29 tile ids")
	for ch: String in map.get_legend():
		var tile: String = (map.get_legend()[ch] as Dictionary)["tile"]
		assert_has(ids, tile, "legend '%s' uses a known tile id (%s)" % [ch, tile])


func test_park_arrival_is_exactly_the_two_gate_cells() -> void:
	var map: AsciiMap = _map()
	assert_eq(map.get_marker_cells(GATE), [Vector2i(10, 13), Vector2i(11, 13)] as Array[Vector2i],
			"area:park_arrival is the two gate cells")
	for cell in map.get_marker_cells(GATE):
		assert_eq(map.get_tile_id(cell), "path", "gate cell %s is path" % [cell])
		assert_true(map.is_walkable(cell), "gate cell %s is walkable" % [cell])


func test_each_prop_has_a_reachable_walkable_neighbour() -> void:
	var map: AsciiMap = _map()
	var reach: Dictionary = _reachable(map, map.get_marker_cell("spawn:from_house"))
	var props: Dictionary = _props()
	for name: String in props:
		var cell: Vector2i = props[name]
		var ok: bool = WorldGrid.neighbors4(cell).any(
				func(n: Vector2i) -> bool: return map.is_walkable(n) and reach.has(n))
		assert_true(ok, "%s %s has a walkable 4-neighbour reachable from spawn:from_house" % [name, cell])


func test_each_prop_is_outside_the_encounter_area() -> void:
	var map: AsciiMap = _map()
	var encounter: Array[Vector2i] = map.get_marker_cells("area:encounter")
	assert_false(encounter.is_empty(), "area:encounter exists")
	var props: Dictionary = _props()
	for name: String in props:
		assert_false(props[name] in encounter, "%s %s is outside area:encounter" % [name, props[name]])


func test_each_prop_is_off_and_not_beside_a_door_spawn_or_waypoint() -> void:
	var map: AsciiMap = _map()
	var keep_off: Dictionary = _door_cells(map)
	keep_off.merge(_prefixed_cells(map, "spawn:"))
	var waypoints: Dictionary = _prefixed_cells(map, "waypoint:")
	assert_eq(waypoints.size(), 12, "the 12 waypoints are still there")
	assert_true(keep_off.size() >= 2, "a door and a spawn to keep off: %s" % [keep_off])
	var props: Dictionary = _props()
	for name: String in props:
		var cell: Vector2i = props[name]
		assert_false(keep_off.has(cell), "%s %s is not on a door or spawn cell" % [name, cell])
		assert_false(waypoints.has(cell), "%s %s is not on a waypoint cell" % [name, cell])
		for n in WorldGrid.neighbors4(cell):
			assert_false(keep_off.has(n), "%s %s is not 4-adjacent to %s" % [name, cell, keep_off.get(n, "")])


func test_props_are_at_least_two_apart_and_from_the_existing_sign() -> void:
	var map: AsciiMap = _map()
	assert_eq(map.get_marker_cell("object:sign"), SIGN_CELL, "the existing sign is still at (7,7)")
	var props: Dictionary = _props()
	var names: Array = props.keys()
	for i in names.size():
		var a: Vector2i = props[names[i]]
		assert_true(WorldGrid.manhattan(a, SIGN_CELL) >= 2, "%s %s is at least 2 from the sign %s" % [names[i], a, SIGN_CELL])
		for j in range(i + 1, names.size()):
			var b: Vector2i = props[names[j]]
			assert_true(WorldGrid.manhattan(a, b) >= 2, "%s %s and %s %s are at least 2 apart" % [names[i], a, names[j], b])
