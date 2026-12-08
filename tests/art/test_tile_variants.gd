## The tile variant resolver (art-pass-1 T8, D-061): it changes how cells LOOK and nothing logical.
## Both shipped maps: same solid cells, bounds, markers and interaction cells with the art as without
## it; every variant carries its id's solidity; the drawn piece agrees with the grid cell by cell;
## roofs never cover a walkable cell; the result is deterministic. Needs the import step
## (docs/lanes/art.md); the missing-import message is reported once by test_sheet_formats.gd.
extends "res://tests/test_case.gd"

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const HOUSE_PATH: String = "res://data/maps/house.json"
const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"
const MAPS: Array[String] = [HOUSE_PATH, NEIGHBORHOOD_PATH]

var _source_images: Dictionary = {}
var _props_image: Image = null


func _imported() -> bool:
	return ArtTileset.is_available()


func _load(path: String) -> AsciiMap:
	var map: AsciiMap = AsciiMap.load_file(path)
	assert_true(map.is_valid(), path)
	return map


## A free layer filled the way WorldMap does it, before and after the resolver.
func _placeholder_layer(map: AsciiMap) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.tile_set = PlaceholderTileset.build()
	map.apply_to(layer)
	return layer


func _solid_cells(layer: TileMapLayer, rect: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var data: TileData = layer.get_cell_tile_data(Vector2i(x, y))
			if data != null and data.get_custom_data(WorldGrid.SOLID_LAYER) == true:
				out.append(Vector2i(x, y))
	return out


func test_solid_cells_bounds_and_markers_equal_the_placeholder_set_on_both_maps() -> void:
	if not _imported():
		return
	for path in MAPS:
		var map: AsciiMap = _load(path)
		var rect: Rect2i = map.get_rect()
		var layer: TileMapLayer = _placeholder_layer(map)
		var markers_before: Dictionary = map.get_markers()
		var grid_before: WorldGrid = WorldGrid.from_tile_layer(layer, rect)
		var solid_before: Array[Vector2i] = _solid_cells(layer, rect)
		assert_true(TileVariants.apply(layer, map), "apply() adds the art: " + path)
		var grid_after: WorldGrid = WorldGrid.from_tile_layer(layer, rect)
		assert_eq(grid_after.get_bounds(), grid_before.get_bounds(), "bounds " + path)
		assert_eq(_solid_cells(layer, rect), solid_before, "solid cells of the logical layer " + path)
		assert_true(solid_before.size() > 0, "the map has solid cells " + path)
		for y in rect.size.y:
			for x in rect.size.x:
				var cell := Vector2i(x, y)
				assert_eq(grid_after.is_solid(cell), grid_before.is_solid(cell), "%s %s" % [path, cell])
		assert_eq(map.get_markers(), markers_before, "markers " + path)
		# The logical layer still holds the placeholder atlas coordinates of the map's ids.
		for cell: Vector2i in [Vector2i(0, 0), Vector2i(rect.size.x - 1, rect.size.y - 1)]:
			assert_eq(PlaceholderTileset.tile_id_at(layer.get_cell_atlas_coords(cell)), map.get_tile_id(cell), "%s %s" % [path, cell])
		layer.free()


func test_the_art_layer_has_exactly_the_logical_layers_solid_cells() -> void:
	if not _imported():
		return
	for path in MAPS:
		var map: AsciiMap = _load(path)
		var rect: Rect2i = map.get_rect()
		var layer: TileMapLayer = _placeholder_layer(map)
		TileVariants.apply(layer, map)
		var art := layer.get_node_or_null(TileVariants.ART_NAME) as TileMapLayer
		assert_true(art != null, "Art layer " + path)
		if art == null:
			layer.free()
			continue
		assert_eq(_solid_cells(art, rect), _solid_cells(layer, rect), "art solid cells = logical solid cells: " + path)
		# One art cell for every mapped cell, over the same coordinates.
		assert_eq(art.get_used_rect(), layer.get_used_rect(), "same used rect " + path)
		var ground := layer.get_node_or_null(TileVariants.GROUND_NAME) as TileMapLayer
		assert_true(ground != null and ground.show_behind_parent, "Ground layer draws behind " + path)
		assert_eq(layer.self_modulate.a, 0.0, "the logical layer is not drawn")
		layer.free()


func test_every_variant_carries_the_solidity_of_its_logical_id() -> void:
	for path in MAPS:
		var map: AsciiMap = _load(path)
		var resolved: Dictionary = TileVariants.resolve_map(map)
		for cell: Vector2i in resolved:
			var id: String = map.get_tile_id(cell)
			var main: String = resolved[cell]["main"]
			assert_true(ArtTileset.has_piece(main), "%s %s: unknown piece %s" % [path, cell, main])
			assert_eq(ArtTileset.id_of(main), id, "%s %s: %s serves another id" % [path, cell, main])
			assert_eq(ArtTileset.is_solid(main), PlaceholderTileset.is_solid(id), "%s %s: solidity of %s" % [path, cell, main])
	for piece: String in ArtTileset.pieces():
		assert_eq(ArtTileset.is_solid(piece), PlaceholderTileset.is_solid(ArtTileset.id_of(piece)), piece)


func test_the_drawn_piece_agrees_with_the_grid_cell_by_cell() -> void:
	for path in MAPS:
		var map: AsciiMap = _load(path)
		var resolved: Dictionary = TileVariants.resolve_map(map)
		var rect: Rect2i = map.get_rect()
		assert_eq(resolved.size(), rect.size.x * rect.size.y, "every cell is resolved " + path)
		var mismatches: Array[String] = []
		for cell: Vector2i in resolved:
			var id: String = map.get_tile_id(cell)
			var main: String = resolved[cell]["main"]
			var ground: String = resolved[cell]["ground"]
			# No solid cell is drawn as open floor, and no walkable cell as a wall.
			if ArtTileset.is_solid(main) != not map.is_walkable(cell):
				mismatches.append("%s: %s is %s but the grid says %s" % [cell, main, "solid" if ArtTileset.is_solid(main) else "open", "blocked" if not map.is_walkable(cell) else "walkable"])
			# A ground piece is a picture under the cell. Under a walkable cell it is never a wall, except
			# the wall a door is set into (the door piece covers the middle of it).
			if not ground.is_empty() and map.is_walkable(cell) and ArtTileset.is_solid(ground) and id != "door":
				mismatches.append("%s: walkable %s has the solid ground %s" % [cell, id, ground])
		assert_eq(mismatches, [] as Array[String], "drawn pieces agree with the grid: " + path)


func test_roofs_cover_only_solid_house_wall_cells_and_nothing_overhangs() -> void:
	assert_eq(TileVariants.ABOVE_PIECES, [] as Array[String], "no piece extends past its cell yet")
	for piece in TileVariants.ABOVE_PIECES:
		assert_false(ArtTileset.is_solid(piece), "an overhanging piece is never solid: " + piece)
	for path in MAPS:
		var map: AsciiMap = _load(path)
		var resolved: Dictionary = TileVariants.resolve_map(map)
		var roofs: int = 0
		for cell: Vector2i in resolved:
			var main: String = resolved[cell]["main"]
			if main.begins_with("roof"):
				roofs += 1
				assert_eq(map.get_tile_id(cell), "house_wall", "%s %s: a roof only on a house_wall cell" % [path, cell])
				assert_false(map.is_walkable(cell), "%s %s: a roof is never over a walkable cell" % [path, cell])
		# Every house_wall cell with a house cell (house_wall or the front door) below it is a roof cell.
		var expected: int = 0
		for cell: Vector2i in resolved:
			if map.get_tile_id(cell) == "house_wall" and map.get_tile_id(cell + Vector2i.DOWN) in ["house_wall", "door"]:
				expected += 1
		assert_eq(roofs, expected, "roof cell count " + path)
		if path == NEIGHBORHOOD_PATH:
			assert_true(roofs > 0, "the neighbourhood has roofs")
		else:
			assert_eq(roofs, 0, "the house interior has no roof")


func test_resolved_pieces_draw_over_an_opaque_ground() -> void:
	if not _imported():
		return
	for path in MAPS:
		var map: AsciiMap = _load(path)
		var resolved: Dictionary = TileVariants.resolve_map(map)
		for cell: Vector2i in resolved:
			var main: String = resolved[cell]["main"]
			var ground: String = resolved[cell]["ground"]
			if not ground.is_empty():
				assert_eq(_alpha_state(ground), "opaque", "%s %s: ground %s must be fully opaque" % [path, cell, ground])
			if ground.is_empty():
				assert_eq(_alpha_state(main), "opaque", "%s %s: %s has transparent pixels and no ground piece under it" % [path, cell, main])
			elif ArtTileset.is_invisible(main):
				assert_eq(_alpha_state(main), "empty", "%s %s: %s is meant to draw nothing (R1: ground shows through)" % [path, cell, main])
			else:
				assert_true(_alpha_state(main) != "empty", "%s %s: %s draws nothing" % [path, cell, main])


func test_resolver_is_deterministic() -> void:
	for path in MAPS:
		var first: Dictionary = TileVariants.resolve_map(_load(path))
		var second: Dictionary = TileVariants.resolve_map(_load(path))
		assert_eq(first.size(), second.size())
		assert_true(first == second, "the same map resolves to the same pieces: " + path)
	if _imported():
		var map: AsciiMap = _load(HOUSE_PATH)
		var a: TileMapLayer = _placeholder_layer(map)
		var b: TileMapLayer = _placeholder_layer(map)
		TileVariants.apply(a, map)
		TileVariants.apply(b, map)
		TileVariants.apply(b, map)  # applying twice rebuilds, never stacks
		var art_a := a.get_node(TileVariants.ART_NAME) as TileMapLayer
		var art_b := b.get_node(TileVariants.ART_NAME) as TileMapLayer
		assert_eq(b.get_child_count(), 2, "still exactly Ground and Art")
		for cell in map.get_rect().size.x * map.get_rect().size.y:
			var c := Vector2i(cell % map.get_size().x, cell / map.get_size().x)
			assert_eq(art_a.get_cell_atlas_coords(c), art_b.get_cell_atlas_coords(c), str(c))
			assert_eq(art_a.get_cell_source_id(c), art_b.get_cell_source_id(c), str(c))
		a.free()
		b.free()


func test_spot_checks_of_the_chosen_pieces() -> void:
	var house: AsciiMap = _load(HOUSE_PATH)
	var h: Dictionary = TileVariants.resolve_map(house)
	assert_eq(h[Vector2i(2, 3)]["main"], "rug_tl")
	assert_eq(h[Vector2i(7, 6)]["main"], "rug_br")
	assert_eq(h[Vector2i(4, 4)]["main"], "rug", "the rug's inside")
	assert_eq(h[Vector2i(2, 4)]["main"], "rug_l", "the coffee table inside the rug does not cut the left edge")
	assert_eq(h[Vector2i(3, 4)]["ground"], "rug", "the coffee table stands on the rug")
	assert_eq(h[Vector2i(3, 4)]["main"], "coffee_top")
	assert_eq(h[Vector2i(3, 5)]["main"], "coffee_bottom")
	assert_eq([h[Vector2i(11, 6)]["main"], h[Vector2i(12, 6)]["main"], h[Vector2i(11, 7)]["main"], h[Vector2i(12, 7)]["main"]],
			["table", "table_tr", "table_bl", "table_br"], "the dining table")
	assert_eq([h[Vector2i(5, 8)]["main"], h[Vector2i(6, 8)]["main"], h[Vector2i(7, 8)]["main"]],
			["doormat_l", "doormat", "doormat_r"], "the three doormat cells")
	assert_eq(h[Vector2i(6, 9)]["main"], "door")
	assert_eq(h[Vector2i(6, 9)]["ground"], "wall", "the front door is set in the wall")
	assert_eq(h[Vector2i(7, 9)]["main"], "leash_hook")
	assert_eq(h[Vector2i(7, 9)]["ground"], "wall", "the leash hangs on the wall")
	assert_eq(h[Vector2i(10, 1)]["ground"], "floor", "the food bowl stands on the floor")
	assert_eq(h[Vector2i(0, 5)]["main"], "wall_side")
	assert_eq(h[Vector2i(5, 0)]["main"], "wall")
	assert_eq(h[Vector2i(2, 0)]["ground"], "wall", "a window is set in the wall")
	assert_eq([h[Vector2i(11, 1)]["main"], h[Vector2i(12, 1)]["main"], h[Vector2i(12, 2)]["main"], h[Vector2i(12, 3)]["main"]],
			["counter", "counter_corner", "counter_mid", "counter_end_v"], "the kitchen counter L")
	assert_eq(h[Vector2i(1, 1)]["main"], "houseplant")
	assert_eq(h[Vector2i(12, 8)]["main"], "houseplant_b")
	var hood: AsciiMap = _load(NEIGHBORHOOD_PATH)
	var n: Dictionary = TileVariants.resolve_map(hood)
	assert_eq(n[Vector2i(5, 5)]["main"], "door", "the player's front door")
	assert_eq(n[Vector2i(5, 5)]["ground"], "house_wall")
	assert_eq(n[Vector2i(3, 2)]["main"], ArtTileset.roof_piece(0, 0, 0), "top left of the first roof")
	assert_eq(n[Vector2i(14, 2)]["main"], ArtTileset.roof_piece(1, 0, 0), "the second house has the next roof colour")
	assert_eq(n[Vector2i(26, 4)]["main"], ArtTileset.roof_piece(2, 2, 0), "eave row of the third house")
	assert_eq(n[Vector2i(37, 3)]["main"], ArtTileset.roof_piece(3, 1, 0), "middle row of the fourth house")
	assert_eq(n[Vector2i(4, 5)]["main"], "house_window")
	assert_eq(n[Vector2i(3, 5)]["main"], "house_face_l")
	assert_eq(n[Vector2i(9, 9)]["main"], "sidewalk_curb_s", "the north sidewalk has its curb to the road")
	assert_eq(n[Vector2i(9, 12)]["main"], "sidewalk_curb_n", "the south sidewalk has its curb to the road")
	assert_eq(n[Vector2i(9, 18)]["main"], "water_tl")
	assert_eq(n[Vector2i(10, 19)]["main"], "water")
	assert_eq(n[Vector2i(14, 15)]["main"], "bench")
	assert_eq(n[Vector2i(15, 15)]["main"], "bench_r")
	assert_eq(n[Vector2i(1, 13)]["main"], "fence_post_l", "the park's north west corner")
	assert_eq(n[Vector2i(22, 13)]["main"], "fence_post_r", "the park's north east corner")


func test_applying_to_a_world_scene_keeps_the_logical_layer_and_grid() -> void:
	if not _imported():
		return
	for packed: PackedScene in [HouseScene, NeighborhoodScene]:
		var world: Node2D = packed.instantiate()
		var layer: TileMapLayer = world.call("get_tile_layer")
		var grid: WorldGrid = world.call("get_grid")
		var map: AsciiMap = world.call("get_map")
		assert_true(layer.get_node_or_null(TileVariants.ART_NAME) != null, "the scene got the Art layer")
		assert_true(layer.get_node_or_null(TileVariants.GROUND_NAME) != null, "the scene got the Ground layer")
		assert_true(world.get_node_or_null(TileVariants.ART_NAME) == null and world.get_node_or_null(TileVariants.GROUND_NAME) == null, "no new node directly under the world root")
		for y in map.get_size().y:
			for x in map.get_size().x:
				var cell := Vector2i(x, y)
				assert_eq(PlaceholderTileset.tile_id_at(layer.get_cell_atlas_coords(cell)), map.get_tile_id(cell), str(cell))
				assert_eq(grid.is_solid(cell), PlaceholderTileset.is_solid(map.get_tile_id(cell)), str(cell))
		world.free()


# --- Pixel helpers -----------------------------------------------------------------------------

## "opaque" (every pixel alpha 1), "empty" (every pixel alpha 0) or "partial" for a piece's 16x16 tile.
func _alpha_state(piece: String) -> String:
	var p: Dictionary = ArtTileset.pieces()[piece]
	var sheet: String = p["sheet"]
	var image: Image
	if sheet == ArtTileset.PROPS_KEY:
		if _props_image == null:
			_props_image = ArtTileset.make_props_image()
		image = _props_image
	else:
		image = _source_image(ArtTileset.SHEET_PATHS[sheet])
	if image == null:
		return "unreadable"
	var rect: Rect2i = ArtTileset.sheet_rect(sheet, p["coords"])
	var clear: int = 0
	var solid: int = 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var a: float = image.get_pixel(x, y).a
			if a <= 0.0:
				clear += 1
			elif a >= 1.0:
				solid += 1
	if clear == 0 and solid == rect.size.x * rect.size.y:
		return "opaque"
	if solid == 0 and clear == rect.size.x * rect.size.y:
		return "empty"
	return "partial"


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
