## T8: placeholder tiles (ids, colors, solidity, runtime TileSet), AsciiMap parsing/validation/
## markers, the two shipped graybox maps (shape, required markers, reachability), and the world
## scenes (WorldGrid solidity matches the map cell by cell).
## Every node a test creates is freed before it returns (scenes: queue_free + one frame).
extends "res://tests/test_case.gd"

const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const HOUSE_PATH: String = "res://data/maps/house.json"
const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"
const BAD_MAP_PATH: String = "res://tests/fixtures/maps/invalid_map.json"
const PNG_PATH: String = "res://assets/tiles/placeholder_tiles.png"

## The T8 criterion's tile list and solid set.
const HOUSE_TILES: Array[String] = ["floor", "wall", "rug", "furniture"]
const OUTSIDE_TILES: Array[String] = ["grass", "sidewalk", "road", "house_wall", "tree", "fence"]
const CRITERION_SOLID: Array[String] = ["wall", "furniture", "house_wall", "tree", "fence"]
const WALKABLE: Array[String] = ["floor", "rug", "door", "grass", "sidewalk", "road", "path", "porch"]
## World M1 T1 (D-034): per-prop tiles and new decor tiles, with their area and solidity.
const WORLD_M1_SOLID: Dictionary = {
	"food_bowl": "house", "toy_basket": "house", "pet_bed": "house", "leash_hook": "house",
	"sign": "outside", "counter": "house", "table": "house", "couch": "house",
	"houseplant": "house", "window": "house", "water": "outside",
}
const WORLD_M1_WALKABLE: Dictionary = {"doormat": "house", "crosswalk": "outside"}

const HOUSE_REQUIRED: Array[String] = ["spawn:start", "spawn:from_outside", "door:front",
	"object:food_bowl", "object:toy_basket", "object:bed", "object:leash"]
const NEIGHBORHOOD_REQUIRED: Array[String] = ["spawn:from_house", "door:player_house",
	"object:sign", "area:encounter"]
## Spawn -> the door it pairs with (arriving through / leaving by).
## World M1 T2: the cozy home. Tiles the house must use, what may sit on its edge, the cells other
## tests pin (test_main_boot walkthrough, test_interactable, test_dog_controller), and each prop's
## own tile id (D-034).
const HOUSE_M1_TILES: Array[String] = ["floor", "wall", "rug", "door", "counter", "table", "couch",
	"houseplant", "window", "doormat"]
const HOUSE_EDGE_TILES: Array[String] = ["wall", "window", "door", "leash_hook"]
const HOUSE_PINNED: Dictionary = {"spawn:start": Vector2i(5, 5), "object:food_bowl": Vector2i(10, 1),
	"door:front": Vector2i(6, 9), "spawn:from_outside": Vector2i(6, 8)}
const HOUSE_PROP_TILES: Dictionary = {"object:food_bowl": "food_bowl", "object:toy_basket": "toy_basket",
	"object:bed": "pet_bed", "object:leash": "leash_hook"}
const HOUSE_SPAWN_DOORS: Dictionary = {"spawn:start": "door:front", "spawn:from_outside": "door:front"}
const NEIGHBORHOOD_SPAWN_DOORS: Dictionary = {"spawn:from_house": "door:player_house"}

## A small inline map: a 5x4 room with a door, two spawns sharing one char, and an object.
const SMALL_MAP: Dictionary = {
	"legend": {
		"#": {"tile": "wall"},
		".": {"tile": "floor"},
		"s": {"tile": "floor", "marker": "spawn:a"},
		"b": {"tile": "object", "marker": "object:bowl"},
		"D": {"tile": "door", "marker": "door:front"},
		"~": {"tile": "rug", "marker": "area:rug"},
		"r": {"tile": "rug", "marker": "area:rug"},
	},
	"rows": [
		"#####",
		"#s~b#",
		"#r.s#",
		"##D##",
	],
}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _maps() -> Dictionary:
	return {HOUSE_PATH: AsciiMap.load_file(HOUSE_PATH), NEIGHBORHOOD_PATH: AsciiMap.load_file(NEIGHBORHOOD_PATH)}


func _required(path: String) -> Array[String]:
	return HOUSE_REQUIRED if path == HOUSE_PATH else NEIGHBORHOOD_REQUIRED


func _spawn_doors(path: String) -> Dictionary:
	return HOUSE_SPAWN_DOORS if path == HOUSE_PATH else NEIGHBORHOOD_SPAWN_DOORS


## Walkable cells reachable from `start` by orthogonal steps (start included if walkable).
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


func _walkable_neighbors(map: AsciiMap, cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for next in WorldGrid.neighbors4(cell):
		if map.is_walkable(next):
			out.append(next)
	return out


func _all_cells(map: AsciiMap) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var size: Vector2i = map.get_size()
	for y in size.y:
		for x in size.x:
			out.append(Vector2i(x, y))
	return out


func _has_error(errors: PackedStringArray, parts: Array[String]) -> bool:
	for e in errors:
		var all: bool = true
		for p in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array[String]) -> void:
	assert_true(_has_error(errors, parts), "an error mentions %s; errors: %s" % [parts, errors])


# --- Placeholder tiles -------------------------------------------------------------------------

func test_tile_table_has_criterion_tiles_and_solid_set() -> void:
	var ids: Array[String] = PlaceholderTileset.tile_ids()
	for id in HOUSE_TILES + OUTSIDE_TILES:
		assert_has(ids, id, "tile \"%s\" exists" % id)
	for id in CRITERION_SOLID:
		assert_true(PlaceholderTileset.is_solid(id), "%s is solid" % id)
	for id in WALKABLE:
		assert_has(ids, id)
		assert_false(PlaceholderTileset.is_solid(id), "%s is walkable" % id)
	assert_true(PlaceholderTileset.is_solid("object"), "interactable objects are solid (face them)")
	assert_false(PlaceholderTileset.is_solid("no_such_tile"))
	var seen: Dictionary = {}
	for tile in PlaceholderTileset.TILES:
		assert_false(seen.has(tile["id"]), "tile id \"%s\" is unique" % tile["id"])
		seen[tile["id"]] = true
		assert_has(["house", "outside", "shared"], tile["area"], "%s has an area" % tile["id"])
	for id in HOUSE_TILES:
		assert_eq(PlaceholderTileset.TILES[ids.find(id)]["area"], "house", id)
	for id in OUTSIDE_TILES:
		assert_eq(PlaceholderTileset.TILES[ids.find(id)]["area"], "outside", id)


func test_tile_table_has_world_m1_prop_and_decor_tiles() -> void:
	var ids: Array[String] = PlaceholderTileset.tile_ids()
	for id in WORLD_M1_SOLID:
		assert_has(ids, id, "tile \"%s\" exists" % id)
		assert_true(PlaceholderTileset.is_solid(id), "%s is solid" % id)
		assert_eq(PlaceholderTileset.TILES[ids.find(id)]["area"], WORLD_M1_SOLID[id], "%s area" % id)
	for id in WORLD_M1_WALKABLE:
		assert_has(ids, id, "tile \"%s\" exists" % id)
		assert_false(PlaceholderTileset.is_solid(id), "%s is walkable" % id)
		assert_eq(PlaceholderTileset.TILES[ids.find(id)]["area"], WORLD_M1_WALKABLE[id], "%s area" % id)
	assert_has(ids, "object", "the shared object tile stays (fixtures use it)")
	assert_eq(ids.size(), 29, "16 foundation tiles + 13 world-m1 tiles")


func test_tile_colors_are_distinct() -> void:
	var seen: Dictionary = {}
	for id in PlaceholderTileset.tile_ids():
		var color: Color = PlaceholderTileset.color_of(id)
		var key: String = color.to_html(false)
		assert_false(seen.has(key), "%s color %s is not shared with %s" % [id, key, seen.get(key, "")])
		seen[key] = id
	assert_eq(PlaceholderTileset.color_of("floor"), Color.html("#d9a66c"))
	assert_eq(PlaceholderTileset.color_of("no_such_tile"), Color.MAGENTA)


func test_atlas_coords_mapping_is_explicit_and_invertible() -> void:
	assert_eq(PlaceholderTileset.atlas_coords("floor"), Vector2i(0, 0), "first tile")
	assert_eq(PlaceholderTileset.atlas_coords("no_such_tile"), PlaceholderTileset.NO_COORDS)
	var ids: Array[String] = PlaceholderTileset.tile_ids()
	for i in ids.size():
		assert_eq(PlaceholderTileset.atlas_coords(ids[i]), Vector2i(i, 0), "%s is at column %d" % [ids[i], i])
		assert_eq(PlaceholderTileset.tile_id_at(Vector2i(i, 0)), ids[i])
	assert_eq(PlaceholderTileset.tile_id_at(Vector2i(ids.size(), 0)), "")
	assert_eq(PlaceholderTileset.tile_id_at(Vector2i(0, 1)), "")
	assert_eq(PlaceholderTileset.tile_id_at(Vector2i(-1, 0)), "")


func test_atlas_image_paints_each_tile_its_color() -> void:
	var image: Image = PlaceholderTileset.make_atlas_image()
	var count: int = PlaceholderTileset.TILES.size()
	assert_eq(image.get_size(), Vector2i(16 * count, 16), "one row of 16px tiles")
	for id in PlaceholderTileset.tile_ids():
		var origin: Vector2i = PlaceholderTileset.atlas_coords(id) * 16
		var color: Color = PlaceholderTileset.color_of(id)
		assert_true(image.get_pixelv(origin + Vector2i(8, 8)).is_equal_approx(color), "%s center" % id)
		var edge: Color = image.get_pixelv(origin)
		if PlaceholderTileset.is_solid(id):
			assert_false(edge.is_equal_approx(color), "%s (solid) has a darker border" % id)
		else:
			assert_true(edge.is_equal_approx(color), "%s (walkable) has no border" % id)


func test_built_tileset_has_bool_solid_custom_data() -> void:
	var tile_set: TileSet = PlaceholderTileset.build()
	assert_eq(tile_set.tile_size, Vector2i(16, 16))
	var index: int = tile_set.get_custom_data_layer_by_name("solid")
	assert_true(index >= 0, "has a \"solid\" custom data layer")
	assert_eq(tile_set.get_custom_data_layer_type(index), TYPE_BOOL)
	assert_true(tile_set.has_source(PlaceholderTileset.SOURCE_ID))
	var source: TileSetAtlasSource = tile_set.get_source(PlaceholderTileset.SOURCE_ID) as TileSetAtlasSource
	assert_true(source != null, "atlas source")
	assert_eq(source.get_tiles_count(), PlaceholderTileset.TILES.size())
	assert_eq(source.texture.get_size(), Vector2(16 * PlaceholderTileset.TILES.size(), 16))
	for id in PlaceholderTileset.tile_ids():
		var coords: Vector2i = PlaceholderTileset.atlas_coords(id)
		assert_true(source.has_tile(coords), "%s tile exists" % id)
		assert_eq(source.get_tile_data(coords, 0).get_custom_data("solid"), PlaceholderTileset.is_solid(id), id)


func test_committed_png_matches_the_table() -> void:
	# The PNG is only a reference for the art lane. Read raw bytes (no import needed); if this
	# fails, re-run tools/make_placeholder_tiles.gd.
	assert_true(FileAccess.file_exists(PNG_PATH), "reference PNG committed")
	var png := Image.new()
	assert_eq(png.load_png_from_buffer(FileAccess.get_file_as_bytes(PNG_PATH)), OK, "PNG decodes")
	png.convert(Image.FORMAT_RGBA8)
	var expected: Image = PlaceholderTileset.make_atlas_image()
	assert_eq(png.get_size(), expected.get_size(), "PNG size")
	assert_true(png.get_data() == expected.get_data(), "PNG pixels match make_atlas_image()")


# --- AsciiMap: legend, tiles, markers ----------------------------------------------------------

func test_legend_maps_chars_to_tiles_and_solidity() -> void:
	var map: AsciiMap = AsciiMap.from_data(SMALL_MAP, "small")
	assert_eq(map.get_errors(), PackedStringArray(), "valid")
	assert_true(map.is_valid())
	assert_eq(map.get_size(), Vector2i(5, 4))
	assert_eq(map.get_rect(), Rect2i(0, 0, 5, 4))
	assert_eq(map.get_char(Vector2i(0, 0)), "#")
	assert_eq(map.get_tile_id(Vector2i(0, 0)), "wall")
	assert_eq(map.get_tile_id(Vector2i(1, 1)), "floor", "a marker char sits on a real tile")
	assert_eq(map.get_tile_id(Vector2i(3, 1)), "object")
	assert_eq(map.get_tile_id(Vector2i(2, 3)), "door")
	assert_true(map.is_solid(Vector2i(0, 0)), "wall")
	assert_true(map.is_solid(Vector2i(3, 1)), "object")
	assert_false(map.is_solid(Vector2i(2, 2)), "floor")
	assert_true(map.is_walkable(Vector2i(2, 3)), "door")
	assert_true(map.is_walkable(Vector2i(2, 1)), "rug")
	assert_false(map.is_walkable(Vector2i(0, 0)))
	for outside in [Vector2i(-1, 0), Vector2i(5, 0), Vector2i(0, 4)] as Array[Vector2i]:
		assert_eq(map.get_char(outside), "", str(outside))
		assert_eq(map.get_tile_id(outside), "", str(outside))
		assert_false(map.is_walkable(outside), str(outside))
		assert_false(map.is_solid(outside), "outside is not a tile (WorldGrid bounds block it)")
	assert_eq(map.get_legend()["s"], {"tile": "floor", "marker": "spawn:a"})
	assert_eq(map.get_legend()["#"], {"tile": "wall"})
	assert_eq(map.get_rows(), PackedStringArray(SMALL_MAP["rows"]))


func test_marker_extraction_by_char_and_by_name() -> void:
	var map: AsciiMap = AsciiMap.from_data(SMALL_MAP, "small")
	assert_eq(map.get_cells_by_char("s"), [Vector2i(1, 1), Vector2i(3, 2)] as Array[Vector2i], "row-major")
	assert_eq(map.get_cells_by_char("D"), [Vector2i(2, 3)] as Array[Vector2i])
	assert_eq(map.get_cells_by_char("#").size(), 13)
	assert_eq(map.get_cells_by_char("?"), [] as Array[Vector2i])
	assert_eq(map.get_marker_cells("spawn:a"), [Vector2i(1, 1), Vector2i(3, 2)] as Array[Vector2i])
	assert_eq(map.get_marker_cells("area:rug"), [Vector2i(2, 1), Vector2i(1, 2)] as Array[Vector2i],
			"two chars share a marker, row-major")
	assert_eq(map.get_marker_cell("door:front"), Vector2i(2, 3))
	assert_eq(map.get_marker_cell("spawn:a"), Vector2i(1, 1), "first in row-major order")
	assert_eq(map.get_marker_cells("spawn:nope"), [] as Array[Vector2i])
	assert_eq(map.get_marker_cell("spawn:nope"), AsciiMap.NO_CELL, "missing marker (warns)")
	assert_true(map.has_marker("object:bowl"))
	assert_false(map.has_marker("object:nope"))
	var markers: Dictionary = map.get_markers()
	assert_eq(markers.keys().size(), 4)
	assert_eq(markers["object:bowl"], [Vector2i(3, 1)] as Array[Vector2i])
	markers["object:bowl"].append(Vector2i(0, 0))
	map.get_marker_cells("spawn:a").clear()
	assert_eq(map.get_marker_cells("object:bowl").size(), 1, "get_markers returns a copy")
	assert_eq(map.get_marker_cells("spawn:a").size(), 2, "get_marker_cells returns a copy")


func test_apply_to_fills_layer_with_placeholder_atlas_coords() -> void:
	var map: AsciiMap = AsciiMap.from_data(SMALL_MAP, "small")
	var layer := TileMapLayer.new()
	layer.set_cell(Vector2i(20, 20), 0, Vector2i(0, 0))  # stale cell: apply_to clears it
	map.apply_to(layer)
	assert_true(layer.tile_set != null, "a layer without a TileSet gets the placeholder one")
	assert_eq(layer.get_used_rect(), map.get_rect(), "exactly the map cells")
	for cell in _all_cells(map):
		assert_eq(layer.get_cell_source_id(cell), PlaceholderTileset.SOURCE_ID, str(cell))
		assert_eq(layer.get_cell_atlas_coords(cell), PlaceholderTileset.atlas_coords(map.get_tile_id(cell)), str(cell))
	var grid: WorldGrid = WorldGrid.from_tile_layer(layer, map.get_rect())
	assert_true(grid.is_solid(Vector2i(0, 0)), "wall")
	assert_true(grid.is_solid(Vector2i(3, 1)), "object")
	assert_false(grid.is_blocked(Vector2i(2, 3)), "door")
	layer.free()


func test_invalid_map_fixture_reports_each_problem() -> void:
	var map: AsciiMap = AsciiMap.load_file(BAD_MAP_PATH)  # logs errors by design
	var errors: PackedStringArray = map.get_errors()
	assert_false(map.is_valid())
	_assert_error(errors, [BAD_MAP_PATH, "row 1", "3 columns", "expected 4", "rectangular"])
	_assert_error(errors, [BAD_MAP_PATH, "row 2 col 2", "\"?\"", "not in the legend"])
	_assert_error(errors, [BAD_MAP_PATH, "legend \"x\"", "unknown tile id", "lava"])
	_assert_error(errors, [BAD_MAP_PATH, "legend key \"ab\"", "one character"])
	_assert_error(errors, [BAD_MAP_PATH, "legend \"m\"", "marker"])
	assert_eq(errors.size(), 5, "one error per problem: %s" % [errors])
	assert_eq(map.get_tile_id(Vector2i(2, 2)), "", "an invalid char gets no tile")
	assert_eq(map.get_marker_cells("spawn:start"), [Vector2i(1, 1), Vector2i(1, 2)] as Array[Vector2i],
			"valid parts still load")


func test_missing_or_malformed_map_data_is_reported() -> void:
	var missing: AsciiMap = AsciiMap.load_file("res://tests/fixtures/maps/does_not_exist.json")
	_assert_error(missing.get_errors(), ["does_not_exist.json", "file not found"])
	assert_eq(missing.get_size(), Vector2i(0, 0))
	_assert_error(AsciiMap.from_data([1, 2], "list").get_errors(), ["list", "not a JSON object"])
	var no_rows: AsciiMap = AsciiMap.from_data({"legend": {".": {"tile": "floor"}}, "rows": []}, "empty")
	_assert_error(no_rows.get_errors(), ["empty", "rows"])
	var no_legend: AsciiMap = AsciiMap.from_data({"rows": ["."]}, "nolegend")
	_assert_error(no_legend.get_errors(), ["nolegend", "legend"])
	_assert_error(no_legend.get_errors(), ["nolegend", "row 0 col 0"])


# --- Shipped maps ------------------------------------------------------------------------------

func test_shipped_maps_are_valid_rectangular_and_fully_covered_by_their_legend() -> void:
	var maps: Dictionary = _maps()
	for path: String in maps:
		var map: AsciiMap = maps[path]
		assert_eq(map.get_errors(), PackedStringArray(), "%s is valid" % path)
		var rows: PackedStringArray = map.get_rows()
		assert_true(rows.size() > 0, path)
		for y in rows.size():
			assert_eq(rows[y].length(), rows[0].length(), "%s row %d width" % [path, y])
		var legend: Dictionary = map.get_legend()
		for cell in _all_cells(map):
			assert_has(legend, map.get_char(cell), "%s %s char in legend" % [path, cell])
			assert_true(PlaceholderTileset.has_tile(map.get_tile_id(cell)), "%s %s tile known" % [path, cell])
	assert_eq((maps[HOUSE_PATH] as AsciiMap).get_size(), Vector2i(14, 10), "house ~14x10")
	assert_eq((maps[NEIGHBORHOOD_PATH] as AsciiMap).get_size(), Vector2i(40, 24), "neighborhood ~40x24")


func test_required_markers_present() -> void:
	var maps: Dictionary = _maps()
	for path: String in maps:
		var map: AsciiMap = maps[path]
		for marker in _required(path):
			assert_true(map.has_marker(marker), "%s has %s" % [path, marker])
		for name: String in map.get_markers():
			assert_true(name.begins_with("spawn:") or name.begins_with("door:")
					or name.begins_with("object:") or name.begins_with("area:"), "%s marker kind: %s" % [path, name])
			if not name.begins_with("area:"):
				assert_eq(map.get_marker_cells(name).size(), 1, "%s: %s is a single cell" % [path, name])


func test_objects_are_solid_with_a_walkable_neighbor() -> void:
	var maps: Dictionary = _maps()
	for path: String in maps:
		var map: AsciiMap = maps[path]
		for name: String in map.get_markers():
			if not name.begins_with("object:"):
				continue
			for cell in map.get_marker_cells(name):
				# Solid, whatever its tile id: the shared `object` tile or a per-prop one (D-034).
				assert_true(map.is_solid(cell), "%s %s is solid (face it to interact)" % [path, name])
				assert_false(_walkable_neighbors(map, cell).is_empty(), "%s %s has a walkable neighbor" % [path, name])


func test_spawns_and_doors_are_walkable() -> void:
	var maps: Dictionary = _maps()
	for path: String in maps:
		var map: AsciiMap = maps[path]
		for name: String in map.get_markers():
			if name.begins_with("spawn:") or name.begins_with("door:"):
				var cell: Vector2i = map.get_marker_cell(name)
				assert_true(map.is_walkable(cell), "%s %s is walkable" % [path, name])
			if name.begins_with("spawn:"):
				var cell: Vector2i = map.get_marker_cell(name)
				assert_false(_walkable_neighbors(map, cell).is_empty(),
						"%s %s has a walkable neighbor (puppy appears there)" % [path, name])
			if name.begins_with("door:"):
				assert_eq(map.get_tile_id(map.get_marker_cell(name)), "door", "%s %s is a door tile" % [path, name])
		for cell in map.get_cells_by_char("D"):
			assert_true(map.get_markers().values().any(func(cells: Array) -> bool: return cell in cells),
					"%s: every door cell is marked" % path)


func test_everything_reachable_from_each_spawn() -> void:
	var maps: Dictionary = _maps()
	for path: String in maps:
		var map: AsciiMap = maps[path]
		var walkable: int = _all_cells(map).filter(func(c: Vector2i) -> bool: return map.is_walkable(c)).size()
		var pairs: Dictionary = _spawn_doors(path)
		for spawn: String in pairs:
			var reach: Dictionary = _reachable(map, map.get_marker_cell(spawn))
			assert_has(reach, map.get_marker_cell(pairs[spawn]), "%s: %s reaches %s" % [path, spawn, pairs[spawn]])
			assert_eq(reach.size(), walkable, "%s: every walkable cell is reachable from %s" % [path, spawn])
			for name: String in map.get_markers():
				if name.begins_with("object:"):
					var neighbors: Array[Vector2i] = _walkable_neighbors(map, map.get_marker_cell(name))
					assert_true(neighbors.any(func(c: Vector2i) -> bool: return reach.has(c)),
							"%s: %s can be faced from %s" % [path, name, spawn])
		for cell in map.get_marker_cells("area:encounter"):
			assert_true(map.is_walkable(cell), "%s: encounter cell %s is walkable" % [path, cell])


func test_house_layout() -> void:
	var map: AsciiMap = AsciiMap.load_file(HOUSE_PATH)
	assert_eq(map.get_size(), Vector2i(14, 10), "house stays 14x10")
	var tiles: Dictionary = {}
	for cell in _all_cells(map):
		tiles[map.get_tile_id(cell)] = true
	for id in HOUSE_M1_TILES:
		assert_has(tiles, id, "house uses %s" % id)
	var size: Vector2i = map.get_size()
	for cell in _all_cells(map):
		var edge: bool = cell.x == 0 or cell.y == 0 or cell.x == size.x - 1 or cell.y == size.y - 1
		if edge:
			assert_has(HOUSE_EDGE_TILES, map.get_tile_id(cell),
					"house edge %s is wall/window/door/wall-hung prop" % [cell])
	for marker: String in HOUSE_PINNED:
		assert_eq(map.get_marker_cell(marker), HOUSE_PINNED[marker], "%s stays pinned" % marker)
	for marker: String in HOUSE_PROP_TILES:
		assert_eq(map.get_tile_id(map.get_marker_cell(marker)), HOUSE_PROP_TILES[marker], "%s uses its own tile" % marker)
	var door: Vector2i = map.get_marker_cell("door:front")
	assert_eq(door.y, size.y - 1, "front door on the bottom wall")
	assert_true(WorldGrid.manhattan(map.get_marker_cell("object:leash"), door) <= 2, "leash near the door")
	assert_eq(map.get_marker_cell("spawn:from_outside"), door + Vector2i.UP, "arrive just inside the door")
	assert_eq(map.get_tile_id(door + Vector2i.UP), "doormat", "a doormat inside the door")
	# The boot walkthrough (test_main_boot): east along row 5 to the wall, up to the bowl, then down
	# column 10 and west along row 8 to the door. Plus the cells other tests stand actors on.
	var corridor: Array[Vector2i] = []
	for x in range(5, 13):
		corridor.append(Vector2i(x, 5))
	corridor.append_array([Vector2i(12, 4), Vector2i(11, 4), Vector2i(11, 3), Vector2i(11, 2), Vector2i(10, 2)])
	for y in range(3, 9):
		corridor.append(Vector2i(10, y))
	for x in range(5, 10):
		corridor.append(Vector2i(x, 8))
	corridor.append_array([Vector2i(5, 4), Vector2i(4, 4), Vector2i(9, 4), Vector2i(6, 7), Vector2i(1, 2)])
	for cell in corridor:
		assert_true(map.is_walkable(cell), "walkthrough/pinned cell %s is walkable" % [cell])
	assert_true(map.is_solid(Vector2i(13, 5)), "the east wall the walkthrough bumps")


func test_neighborhood_layout() -> void:
	var map: AsciiMap = AsciiMap.load_file(NEIGHBORHOOD_PATH)
	var tiles: Dictionary = {}
	for cell in _all_cells(map):
		tiles[map.get_tile_id(cell)] = true
	for id in OUTSIDE_TILES + ["bench", "plants", "porch", "path"]:
		assert_has(tiles, id, "neighborhood uses %s" % id)
	# Three houses = three separate blobs of house_wall; exactly one door, set in one of them.
	var seen: Dictionary = {}
	var houses: int = 0
	for cell in _all_cells(map):
		if map.get_tile_id(cell) != "house_wall" or seen.has(cell):
			continue
		houses += 1
		var queue: Array[Vector2i] = [cell]
		seen[cell] = true
		while not queue.is_empty():
			var c: Vector2i = queue.pop_front()
			for n in WorldGrid.neighbors4(c):
				if not seen.has(n) and map.get_tile_id(n) == "house_wall":
					seen[n] = true
					queue.append(n)
	assert_eq(houses, 3, "three houses")
	assert_eq(map.get_cells_by_char("D").size(), 1, "only the player's house has a door")
	var door: Vector2i = map.get_marker_cell("door:player_house")
	assert_true(WorldGrid.neighbors4(door).any(func(c: Vector2i) -> bool: return map.get_tile_id(c) == "house_wall"),
			"the door is set in a house wall")
	assert_eq(map.get_marker_cell("spawn:from_house"), door + Vector2i.DOWN, "arrive just outside the door")
	# An east-west road spanning the map, with sidewalk rows on both sides.
	var road_rows: Array[int] = []
	for y in map.get_size().y:
		if range(map.get_size().x).all(func(x: int) -> bool: return map.get_tile_id(Vector2i(x, y)) == "road"):
			road_rows.append(y)
	assert_false(road_rows.is_empty(), "a full-width road row")
	for side_y in [road_rows.front() - 1, road_rows.back() + 1]:
		assert_eq(map.get_tile_id(Vector2i(10, side_y)), "sidewalk", "sidewalk on row %d" % side_y)
	assert_true(map.get_marker_cells("area:encounter").size() >= 100, "a sizeable open encounter area")


# --- Scenes ------------------------------------------------------------------------------------

func test_scenes_world_grid_matches_the_map() -> void:
	var cases: Array = [[HouseScene, "house", HOUSE_PATH], [NeighborhoodScene, "neighborhood", NEIGHBORHOOD_PATH]]
	for c: Array in cases:
		var scene: Node2D = (c[0] as PackedScene).instantiate()
		_tree().root.add_child(scene)
		assert_eq(scene.get("scene_id"), c[1])
		assert_eq(scene.get("map_path"), c[2])
		assert_true(scene.get_node_or_null("Actors") is Node2D, "%s has an Actors node" % c[1])
		var layer: TileMapLayer = scene.call("get_tile_layer")
		var grid: WorldGrid = scene.call("get_grid")
		var expected: AsciiMap = AsciiMap.load_file(c[2])
		var rect: Rect2i = scene.call("get_map_rect")
		assert_eq(rect, expected.get_rect(), c[1])
		assert_eq(grid.get_bounds(), rect, "%s grid bounds = map rect" % c[1])
		assert_eq(scene.call("get_map_pixel_rect"), Rect2(Vector2.ZERO, Vector2(rect.size * 16)), c[1])
		assert_eq(scene.call("get_markers"), expected.get_markers(), "%s markers" % c[1])
		assert_eq(scene.call("get_marker_cells", "area:encounter"), expected.get_marker_cells("area:encounter"))
		var mismatches: Array[String] = []
		for cell in _all_cells(expected):
			var tile: String = expected.get_tile_id(cell)
			if grid.is_solid(cell) != PlaceholderTileset.is_solid(tile):
				mismatches.append("%s solid=%s (%s)" % [cell, grid.is_solid(cell), tile])
			if grid.is_blocked(cell) != not expected.is_walkable(cell):
				mismatches.append("%s blocked=%s (%s)" % [cell, grid.is_blocked(cell), tile])
			if PlaceholderTileset.tile_id_at(layer.get_cell_atlas_coords(cell)) != tile:
				mismatches.append("%s drawn as %s, map says %s" % [cell, layer.get_cell_atlas_coords(cell), tile])
		assert_eq(mismatches, [] as Array[String], "%s: grid matches the map cell by cell" % c[1])
		assert_true(grid.is_blocked(Vector2i(-1, 0)) and grid.is_blocked(Vector2i(0, rect.size.y)), "outside the map blocks")
		scene.queue_free()
	await _tree().process_frame


func test_scene_spot_checks_walls_block_floor_and_sidewalk_do_not() -> void:
	var house: Node2D = HouseScene.instantiate()
	var hood: Node2D = NeighborhoodScene.instantiate()
	_tree().root.add_child(house)
	_tree().root.add_child(hood)
	var hg: WorldGrid = house.call("get_grid")
	assert_true(hg.is_blocked(Vector2i(0, 0)), "house corner wall")
	assert_true(hg.is_blocked(house.call("get_marker_cell", "object:food_bowl")), "food bowl")
	assert_false(hg.is_blocked(house.call("get_marker_cell", "spawn:start")), "start spawn")
	assert_false(hg.is_blocked(house.call("get_marker_cell", "door:front")), "door")
	assert_false(hg.is_blocked(Vector2i(1, 2)), "floor")
	var ng: WorldGrid = hood.call("get_grid")
	assert_true(ng.is_blocked(Vector2i(0, 0)), "tree")
	assert_true(ng.is_blocked(Vector2i(3, 2)), "house wall")
	assert_true(ng.is_blocked(Vector2i(1, 12)), "fence")
	assert_false(ng.is_blocked(Vector2i(0, 8)), "sidewalk")
	assert_false(ng.is_blocked(Vector2i(0, 9)), "road")
	assert_false(ng.is_blocked(ng.get_bounds().get_center()), "map center")
	house.queue_free()
	hood.queue_free()
	await _tree().process_frame


func test_scene_getters_work_before_entering_the_tree() -> void:
	var scene: Node2D = HouseScene.instantiate()
	var grid: WorldGrid = scene.call("get_grid")
	assert_true(grid != null, "built on first use")
	assert_eq(grid.get_bounds(), Rect2i(0, 0, 14, 10))
	assert_true(grid.is_blocked(Vector2i(0, 0)))
	assert_eq(scene.call("get_marker_cell", "spawn:start"), AsciiMap.load_file(HOUSE_PATH).get_marker_cell("spawn:start"))
	_tree().root.add_child(scene)
	assert_true(scene.call("get_grid") == grid, "entering the tree doesn't rebuild")
	scene.queue_free()
	await _tree().process_frame
