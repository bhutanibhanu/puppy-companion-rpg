## The art tile set (art-pass-1 T7, D-061): same 29 logical ids and the same `solid` data as the
## placeholder table, 16x16 tiles on the sheets' 1 px separation, every atlas rectangle inside its
## sheet and none of them empty. Needs the import step (docs/lanes/art.md); the missing-import
## message is reported once by tests/art/test_sheet_formats.gd, so these tests stand down quietly.
extends "res://tests/test_case.gd"

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

## Sheet key -> Godot's atlas grid (columns, rows) at pitch 17.
const GRIDS: Dictionary = {
	"home": Vector2i(57, 31), "outdoor": Vector2i(57, 31), "roof_1": Vector2i(57, 31),
	"roof_2": Vector2i(57, 31), "roof_3": Vector2i(57, 31), "indoor": Vector2i(26, 18),
	"city": Vector2i(37, 28), "road": Vector2i(37, 28),
}

var _source_images: Dictionary = {}


func _imported() -> bool:
	return ArtTileset.is_available()


func test_logical_ids_equal_the_placeholder_table() -> void:
	var base_ids: Array[String] = []
	for piece: String in ArtTileset.pieces():
		if ArtTileset.id_of(piece) == piece:
			base_ids.append(piece)
	var table: Array[String] = PlaceholderTileset.tile_ids()
	assert_eq(table.size(), 29, "the placeholder table has 29 ids")
	assert_eq(ArtTileset.logical_ids(), table)
	for id in table:
		assert_true(id in base_ids, "no base piece for id " + id)
	for id in base_ids:
		assert_true(id in table, "base piece %s is not a logical id in the placeholder table" % id)
	assert_eq(base_ids.size(), table.size())


func test_every_piece_serves_a_known_id_and_has_its_solidity() -> void:
	for piece: String in ArtTileset.pieces():
		var id: String = ArtTileset.id_of(piece)
		assert_true(PlaceholderTileset.has_tile(id), "%s serves unknown id %s" % [piece, id])
		assert_eq(ArtTileset.is_solid(piece), PlaceholderTileset.is_solid(id), piece)
	for id in PlaceholderTileset.tile_ids():
		assert_eq(ArtTileset.is_solid(ArtTileset.base_piece(id)), PlaceholderTileset.is_solid(id), id)


func test_no_atlas_tile_is_shared_by_pieces_of_different_solidity() -> void:
	assert_eq(ArtTileset.solidity_conflicts(), [] as Array[String])


func test_build_returns_a_tileset_with_the_solid_layer_and_16px_tiles() -> void:
	if not _imported():
		return
	var tile_set: TileSet = ArtTileset.build()
	assert_true(tile_set != null, "build() returns a TileSet")
	if tile_set == null:
		return
	assert_eq(tile_set.tile_size, Vector2i(16, 16))
	var layer: int = tile_set.get_custom_data_layer_by_name(WorldGrid.SOLID_LAYER)
	assert_true(layer >= 0, "has the custom data layer 'solid'")
	assert_eq(tile_set.get_custom_data_layer_type(layer), TYPE_BOOL)
	assert_eq(tile_set.get_source_count(), ArtTileset.SHEET_KEYS.size() + 1)


func test_sheet_sources_use_the_one_pixel_separation_against_the_real_sheet() -> void:
	if not _imported():
		return
	var tile_set: TileSet = ArtTileset.build()
	if tile_set == null:
		return
	for key in ArtTileset.SHEET_KEYS:
		var source := tile_set.get_source(ArtTileset.source_id_of(key)) as TileSetAtlasSource
		assert_true(source != null, "source for " + key)
		if source == null:
			continue
		assert_eq(source.separation, Vector2i(1, 1), key)
		assert_eq(source.texture_region_size, Vector2i(16, 16), key)
		assert_eq(source.texture.resource_path, ArtTileset.SHEET_PATHS[key], key)
		# The atlas grid Godot derives from the real texture, separation and tile size.
		assert_eq(source.get_atlas_grid_size(), GRIDS[key], "atlas grid of " + key)
	var props := tile_set.get_source(ArtTileset.PROPS_SOURCE_ID) as TileSetAtlasSource
	assert_eq(props.separation, Vector2i.ZERO)
	assert_eq(props.get_atlas_grid_size(), Vector2i(ArtTileset.PROPS_CELLS.size(), 1))


func test_every_piece_is_a_tile_with_the_same_solid_value_as_its_id() -> void:
	if not _imported():
		return
	var tile_set: TileSet = ArtTileset.build()
	if tile_set == null:
		return
	for id in PlaceholderTileset.tile_ids():
		var ref: Dictionary = ArtTileset.tile_ref(ArtTileset.base_piece(id))
		var source := tile_set.get_source(ref["source"]) as TileSetAtlasSource
		assert_true(source != null and source.has_tile(ref["coords"]), "tile exists for " + id)
		if source == null or not source.has_tile(ref["coords"]):
			continue
		var data: TileData = source.get_tile_data(ref["coords"], 0)
		assert_eq(data.get_custom_data(WorldGrid.SOLID_LAYER), PlaceholderTileset.is_solid(id), "solid of " + id)
	for piece: String in ArtTileset.pieces():
		var ref: Dictionary = ArtTileset.tile_ref(piece)
		var source := tile_set.get_source(ref["source"]) as TileSetAtlasSource
		assert_true(source != null and source.has_tile(ref["coords"]), "tile exists for piece " + piece)
		if source != null and source.has_tile(ref["coords"]):
			var data: TileData = source.get_tile_data(ref["coords"], 0)
			assert_eq(data.get_custom_data(WorldGrid.SOLID_LAYER), ArtTileset.is_solid(piece), "solid of piece " + piece)


func test_atlas_rectangles_lie_inside_their_sheet_and_are_not_empty() -> void:
	if not _imported():
		return
	var props_image: Image = ArtTileset.make_props_image()
	assert_true(props_image != null, "the props atlas image builds")
	for piece: String in ArtTileset.pieces():
		var p: Dictionary = ArtTileset.pieces()[piece]
		var sheet: String = p["sheet"]
		var rect: Rect2i = ArtTileset.sheet_rect(sheet, p["coords"])
		var image: Image = props_image if sheet == ArtTileset.PROPS_KEY else _source_image(ArtTileset.SHEET_PATHS[sheet])
		if image == null:
			continue
		assert_true(Rect2i(Vector2i.ZERO, image.get_size()).encloses(rect),
				"%s: rect %s is outside its sheet %s" % [piece, rect, image.get_size()])
		if Rect2i(Vector2i.ZERO, image.get_size()).encloses(rect):
			if ArtTileset.is_invisible(piece):
				assert_false(_has_visible_pixel(image, rect), "%s is meant to be invisible" % piece)
			else:
				assert_true(_has_visible_pixel(image, rect), "%s draws nothing (transparent-only tile)" % piece)


func test_the_props_atlas_places_the_draft_props_on_their_cells() -> void:
	if not _imported():
		return
	var image: Image = ArtTileset.make_props_image()
	if image == null:
		return
	assert_eq(image.get_size(), Vector2i(16 * ArtTileset.PROPS_CELLS.size(), 16))
	# The bed is 14x8: centred (x 1..14) with its lowest row at y 14 (one pixel above the cell's bottom).
	var bed: Rect2i = Rect2i(1 * 16, 0, 16, 16)
	assert_true(_has_visible_pixel(image, Rect2i(bed.position + Vector2i(1, 7), Vector2i(14, 8))), "bed body")
	assert_false(_has_visible_pixel(image, Rect2i(bed.position, Vector2i(16, 7))), "nothing above the bed")
	assert_false(_has_visible_pixel(image, Rect2i(bed.position + Vector2i(0, 15), Vector2i(16, 1))), "bottom row clear")
	# The three doormat cells together are the 48x16 doormat, slice by slice.
	var mat := _source_image("res://assets/props/prop_draft_doormat.png")
	if mat != null:
		for n in 3:
			var cell: Image = image.get_region(Rect2i((4 + n) * 16, 0, 16, 16))
			var slice: Image = mat.get_region(Rect2i(n * 16, 0, 16, 16))
			assert_eq(_visible_differences(cell, slice), 0, "doormat slice %d differs from the prop file" % n)


func test_missing_import_message_names_the_files_and_the_procedure() -> void:
	var msg: String = ArtTileset.missing_message(["res://assets/tiles/a.png", "res://assets/tiles/b.png"])
	assert_has(msg, "a.png")
	assert_has(msg, "b.png")
	assert_has(msg, ArtTileset.PROCEDURE_DOC)
	assert_has(msg, "--import")


func _source_image(path: String) -> Image:
	if not _source_images.has(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			img.convert(Image.FORMAT_RGBA8)
			_source_images[path] = img
		else:
			failures.append("source PNG not readable: " + path)
			_source_images[path] = null
	return _source_images[path]


## Pixels that differ in alpha, or in colour where visible (the colour of a fully transparent pixel is
## not drawn, and the import may rewrite it).
func _visible_differences(a: Image, b: Image) -> int:
	var count: int = 0
	for y in a.get_height():
		for x in a.get_width():
			var ca: Color = a.get_pixel(x, y)
			var cb: Color = b.get_pixel(x, y)
			if not is_equal_approx(ca.a, cb.a) or (ca.a > 0.0 and not ca.is_equal_approx(cb)):
				count += 1
	return count


func _has_visible_pixel(image: Image, rect: Rect2i) -> bool:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if image.get_pixel(x, y).a > 0.0:
				return true
	return false
