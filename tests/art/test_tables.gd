## The two tables have a visible top (art-completion T6, OQ-D23). Both were plain tan Kenney blocks; they are now
## project-owned pictures in the draft props' palette: the dining table (32x32, the 2x2 `table` cells) and the coffee table
## (16x32, the two `table` cells on the rug). The art only draws: ids, cells, markers and solidity stay (test_props.gd).
## Needs the import step (docs/lanes/art.md).
extends "res://tests/test_case.gd"

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DINING_FILE: String = "res://assets/props/prop_table_dining.png"
const COFFEE_FILE: String = "res://assets/props/prop_table_coffee.png"
const DINING_CELLS: Array[Vector2i] = [Vector2i(11, 6), Vector2i(12, 6), Vector2i(11, 7), Vector2i(12, 7)]
const COFFEE_CELLS: Array[Vector2i] = [Vector2i(3, 4), Vector2i(3, 5)]
const DINING_PIECES: Array[String] = ["table", "table_tr", "table_bl", "table_br"]
const COFFEE_PIECES: Array[String] = ["coffee_top", "coffee_bottom"]


func _image(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		failures.append("not readable: " + path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _colours(img: Image) -> Dictionary:
	var out: Dictionary = {}
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.5:
				out[c.to_html(false)] = int(out.get(c.to_html(false), 0)) + 1
	return out


func _cell_image(piece: String, atlas: Image) -> Image:
	var p: Dictionary = ArtTileset.pieces()[piece]
	return atlas.get_region(ArtTileset.sheet_rect(p["sheet"], p["coords"]))


func test_the_table_files_are_32x32_and_16x32_and_non_empty() -> void:
	var dining: Image = _image(DINING_FILE)
	var coffee: Image = _image(COFFEE_FILE)
	if dining == null or coffee == null:
		return
	assert_eq(dining.get_size(), Vector2i(32, 32), "the dining table")
	assert_eq(coffee.get_size(), Vector2i(16, 32), "the coffee table")
	assert_true(_colours(dining).size() >= 6, "the dining table has a top, a runner, a rim and legs (%d colours)" % _colours(dining).size())
	assert_true(_colours(coffee).size() >= 6, "the coffee table has a top, things on it, a rim and legs (%d colours)" % _colours(coffee).size())


func test_every_table_piece_lives_in_the_props_atlas_and_is_a_slice_of_its_file() -> void:
	if not ArtTileset.is_available():
		return
	var atlas: Image = ArtTileset.make_props_image()
	var dining: Image = _image(DINING_FILE)
	var coffee: Image = _image(COFFEE_FILE)
	if atlas == null or dining == null or coffee == null:
		return
	var origin: Array = [Vector2i(0, 0), Vector2i(16, 0), Vector2i(0, 16), Vector2i(16, 16)]
	for i in DINING_PIECES.size():
		var piece: String = DINING_PIECES[i]
		var p: Dictionary = ArtTileset.pieces()[piece]
		assert_eq(p["sheet"], ArtTileset.PROPS_KEY, piece + " is drawn from the props atlas")
		assert_eq(p["id"], "table", piece + " is still the logical id table")
		var slice: Image = dining.get_region(Rect2i(origin[i], Vector2i(16, 16)))
		assert_true(_slices_equal(slice, _cell_image(piece, atlas)), "%s is the %s quarter of the dining table file" % [piece, origin[i]])
	for i in COFFEE_PIECES.size():
		var piece: String = COFFEE_PIECES[i]
		var p: Dictionary = ArtTileset.pieces()[piece]
		assert_eq(p["sheet"], ArtTileset.PROPS_KEY, piece + " is drawn from the props atlas")
		assert_eq(p["id"], "table", piece + " is still the logical id table")
		var slice: Image = coffee.get_region(Rect2i(Vector2i(0, i * 16), Vector2i(16, 16)))
		assert_true(_slices_equal(slice, _cell_image(piece, atlas)), "%s is half %d of the coffee table file" % [piece, i])


func _slices_equal(a: Image, b: Image) -> bool:
	for y in a.get_height():
		for x in a.get_width():
			var pa: Color = a.get_pixel(x, y)
			var pb: Color = b.get_pixel(x, y)
			if absf(pa.a - pb.a) > 0.01 or (pa.a > 0.0 and not pa.is_equal_approx(pb)):
				return false
	return true


func test_the_top_is_visibly_different_from_the_floor_and_the_rug_under_it() -> void:
	if not ArtTileset.is_available():
		return
	var atlas: Image = ArtTileset.make_props_image()
	var dining: Image = _image(DINING_FILE)
	var coffee: Image = _image(COFFEE_FILE)
	if atlas == null or dining == null or coffee == null:
		return
	# The surface colour (the most common opaque one outside the rim) must not be the floor's or the rug's picture colour.
	var dining_top: Color = _top_colour(dining)
	var coffee_top: Color = _top_colour(coffee)
	for ground in ["floor", "rug"]:
		var ground_colours: Dictionary = _colours(_ground_cell(ground))
		assert_false(ground_colours.has(dining_top.to_html(false)), "the dining table top is not a %s colour" % ground)
		assert_false(ground_colours.has(coffee_top.to_html(false)), "the coffee table top is not a %s colour" % ground)


func _ground_cell(ground: String) -> Image:
	var p: Dictionary = ArtTileset.pieces()[ground]
	var sheet: Image = _image(ArtTileset.SHEET_PATHS[p["sheet"]])
	return sheet.get_region(ArtTileset.sheet_rect(p["sheet"], p["coords"]))


func _top_colour(img: Image) -> Color:
	var counts: Dictionary = _colours(img)
	var best: String = ""
	for k: String in counts:
		if best.is_empty() or int(counts[k]) > int(counts[best]):
			best = k
	return Color.html(best)


func test_on_the_real_house_the_tables_keep_ids_cells_and_solidity() -> void:
	if not ArtTileset.is_available():
		return
	var map: AsciiMap = AsciiMap.load_file("res://data/maps/house.json")
	assert_true(map != null, "the house map loads")
	if map == null:
		return
	var table_cells: Array[Vector2i] = []
	for y in map.get_size().y:
		for x in map.get_size().x:
			if map.get_tile_id(Vector2i(x, y)) == "table":
				table_cells.append(Vector2i(x, y))
	var expected: Array[Vector2i] = []
	expected.append_array(COFFEE_CELLS)
	expected.append_array(DINING_CELLS)
	expected.sort()
	table_cells.sort()
	assert_eq(table_cells, expected, "the map's table cells are exactly the coffee table's two and the dining table's four")
	assert_true(PlaceholderTileset.is_solid("table"), "tables are solid")
	var resolved: Dictionary = TileVariants.resolve_map(map)
	assert_eq([resolved[DINING_CELLS[0]]["main"], resolved[DINING_CELLS[1]]["main"], resolved[DINING_CELLS[2]]["main"], resolved[DINING_CELLS[3]]["main"]], DINING_PIECES, "the dining table's four pieces")
	assert_eq([resolved[COFFEE_CELLS[0]]["main"], resolved[COFFEE_CELLS[1]]["main"]], COFFEE_PIECES, "the coffee table's two pieces")
	assert_eq(resolved[COFFEE_CELLS[0]]["ground"], "rug", "the coffee table stands on the rug")
	for piece in DINING_PIECES + COFFEE_PIECES:
		assert_true(ArtTileset.is_solid(piece), piece + " is solid")
