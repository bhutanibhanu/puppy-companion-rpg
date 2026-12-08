## R1 (world-m2's request to the tile resolver, docs/lanes/art.md): a cell that carries an `object:discovery_*` marker draws
## the ground of its surroundings instead of the generic `object` piece (a round table), while it stays the logical id
## `object`, stays blocked, and keeps its marker. Checked on the fixture patch and on the real neighborhood: all five
## discovery cells draw grass and nothing else; no collision or marker differs from the logical layer.
## Needs the import step (docs/lanes/art.md).
extends "res://tests/test_case.gd"

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const FIXTURE: String = "res://tests/fixtures/art/object_world.json"
const NEIGHBORHOOD: String = "res://data/maps/neighborhood.json"
const DISCOVERY_MARKERS: Array[String] = [
	"object:discovery_hedgehog", "object:discovery_cat", "object:discovery_duckling", "object:discovery_frog", "object:discovery_bunny",
]


func _imported() -> bool:
	return ArtTileset.is_available()


func _load(path: String) -> AsciiMap:
	var map: AsciiMap = AsciiMap.load_file(path)
	assert_true(map.is_valid(), path)
	return map


func test_a_discovery_cell_draws_hidden_object_over_grass_and_stays_object() -> void:
	var map: AsciiMap = _load(FIXTURE)
	var cell: Vector2i = map.get_marker_cell("object:discovery_test")
	assert_eq(map.get_tile_id(cell), "object", "the logical id is still object")
	var entry: Dictionary = TileVariants.resolve_cell(map, cell)
	assert_eq(entry["main"], "object_hidden", "no table on it")
	assert_eq(entry["ground"], "grass", "the ground of its surroundings")
	assert_eq(ArtTileset.id_of("object_hidden"), "object", "the piece still serves the id object")
	assert_true(ArtTileset.is_solid("object_hidden"), "and is solid like it")
	assert_true(ArtTileset.is_invisible("object_hidden"))


func test_an_ordinary_object_cell_keeps_the_generic_object_piece() -> void:
	var map: AsciiMap = _load(FIXTURE)
	var cell: Vector2i = map.get_marker_cell("object:thing")
	assert_eq(map.get_tile_id(cell), "object")
	assert_eq(TileVariants.resolve_cell(map, cell)["main"], "object", "only discovery markers change the picture")
	var plain: Dictionary = TileVariants.resolve_cell(map, cell)
	assert_eq(plain["ground"], "grass")


func test_all_five_neighborhood_discovery_cells_draw_ground_and_the_rest_of_the_map_is_unchanged() -> void:
	var map: AsciiMap = _load(NEIGHBORHOOD)
	var cells: Array[Vector2i] = []
	for marker in DISCOVERY_MARKERS:
		assert_true(map.has_marker(marker), marker)
		cells.append_array(map.get_marker_cells(marker))
	assert_eq(cells.size(), 5, "five discovery cells")
	var resolved: Dictionary = TileVariants.resolve_map(map)
	for cell in cells:
		assert_eq(map.get_tile_id(cell), "object", "logical id at %s" % cell)
		assert_eq(resolved[cell]["main"], "object_hidden", "no table at %s" % cell)
		assert_eq(resolved[cell]["ground"], "grass", "grass at %s" % cell)
	# No other cell of the map uses the hidden piece, and every other `object` cell would keep its table.
	for cell: Vector2i in resolved:
		if not (cell in cells):
			assert_true(resolved[cell]["main"] != "object_hidden", "only discovery cells are hidden: %s" % cell)


func test_collision_markers_and_logical_ids_are_untouched_on_the_real_scene() -> void:
	if not _imported():
		return
	var world: Node2D = NeighborhoodScene.instantiate()
	var layer: TileMapLayer = world.call("get_tile_layer")
	var grid: WorldGrid = world.call("get_grid")
	var map: AsciiMap = world.call("get_map")
	var art: TileMapLayer = layer.get_node(TileVariants.ART_NAME) as TileMapLayer
	var ground: TileMapLayer = layer.get_node(TileVariants.GROUND_NAME) as TileMapLayer
	for marker in DISCOVERY_MARKERS:
		for cell in map.get_marker_cells(marker):
			assert_eq(PlaceholderTileset.tile_id_at(layer.get_cell_atlas_coords(cell)), "object", "logical layer %s" % cell)
			assert_true(grid.is_solid(cell), "still blocked %s" % cell)
			assert_eq(map.get_tile_id(cell), "object")
			var art_ref: Dictionary = ArtTileset.tile_ref("object_hidden")
			assert_eq(art.get_cell_source_id(cell), art_ref["source"], "art layer shows the hidden piece at %s" % cell)
			assert_eq(art.get_cell_atlas_coords(cell), art_ref["coords"])
			var ground_ref: Dictionary = ArtTileset.tile_ref("grass")
			assert_eq(ground.get_cell_atlas_coords(cell), ground_ref["coords"], "grass under %s" % cell)
			assert_eq(ground.get_cell_source_id(cell), ground_ref["source"])
	# The markers themselves are still on the map, with one cell each.
	for marker in DISCOVERY_MARKERS:
		assert_eq(map.get_marker_cells(marker).size(), 1, marker)
	assert_true(map.has_marker("object:park_sign"), "the park sign marker is untouched")
	world.free()


func test_the_hidden_piece_is_transparent_in_the_atlas() -> void:
	if not _imported():
		return
	var image: Image = ArtTileset.make_props_image()
	assert_true(image != null)
	var p: Dictionary = ArtTileset.pieces()["object_hidden"]
	var rect: Rect2i = ArtTileset.sheet_rect(p["sheet"], p["coords"])
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			assert_eq(image.get_pixel(x, y).a, 0.0, "pixel %d,%d is clear" % [x, y])
	assert_eq(ArtTileset.INVISIBLE_PIECES, ["object_hidden"] as Array[String], "the one deliberately invisible piece")
