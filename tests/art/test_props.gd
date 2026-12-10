## The home props and the sofa (art-pass-1 T18): each care prop draws on its existing logical id and cell with the
## same solidity and marker as before, the sofa is 16x32 and its blocked cells are exactly the map's `couch` cells,
## and its two atlas cells are the two halves of the sofa file. The art only draws; ids, solidity, markers and
## grid never change. Needs the import step (docs/lanes/art.md) for the scene tests.
extends "res://tests/test_case.gd"

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const HouseScene := preload("res://scenes/world/house.tscn")

const HOUSE_PATH: String = "res://data/maps/house.json"
const SOFA_FILE: String = "res://assets/props/prop_draft_sofa_left.png"
## logical id -> [prop file, max size] of the draft care props.
const CARE_PROPS: Dictionary = {
	"food_bowl": ["res://assets/props/prop_draft_bowl_empty.png", Vector2i(12, 6)],
	"pet_bed": ["res://assets/props/prop_draft_dog_bed.png", Vector2i(14, 8)],
	"toy_basket": ["res://assets/props/prop_draft_toy_basket.png", Vector2i(14, 9)],
	"leash_hook": ["res://assets/props/prop_draft_leash_hook.png", Vector2i(10, 11)],
}
## Marker -> cell, pinned from data/maps/house.json (the interaction cells the care actions use).
const MARKER_CELLS: Dictionary = {
	"object:food_bowl": Vector2i(10, 1),
	"object:toy_basket": Vector2i(2, 8),
	"object:bed": Vector2i(1, 8),
	"object:leash": Vector2i(7, 9),
}
const COUCH_CELLS: Array[Vector2i] = [Vector2i(1, 4), Vector2i(1, 5)]


func _imported() -> bool:
	return ArtTileset.is_available()


func _image(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		failures.append("not readable: " + path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


## Pixels that differ in alpha, or in colour where visible (the colour of a fully transparent pixel does not matter).
func _visible_differences(a: Image, b: Image) -> int:
	var n: int = 0
	for y in a.get_height():
		for x in a.get_width():
			var pa: Color = a.get_pixel(x, y)
			var pb: Color = b.get_pixel(x, y)
			if absf(pa.a - pb.a) > 0.01 or (pa.a > 0.0 and (absf(pa.r - pb.r) > 0.01 or absf(pa.g - pb.g) > 0.01 or absf(pa.b - pb.b) > 0.01)):
				n += 1
	return n


func _house_map() -> AsciiMap:
	var map: AsciiMap = AsciiMap.load_file(HOUSE_PATH)
	assert_true(map.is_valid(), HOUSE_PATH)
	return map


func test_every_prop_id_has_an_art_piece_serving_it_with_the_same_solidity() -> void:
	for id in ["food_bowl", "pet_bed", "toy_basket", "leash_hook", "couch", "doormat"]:
		var piece: String = ArtTileset.base_piece(id)
		assert_true(ArtTileset.has_piece(piece), "a piece for " + id)
		assert_eq(ArtTileset.id_of(piece), id, "the base piece serves " + id)
		assert_eq(ArtTileset.is_solid(piece), PlaceholderTileset.is_solid(id), "solidity of " + id)
	assert_eq(ArtTileset.id_of("couch_bottom"), "couch", "the sofa's lower cell serves the same id")
	assert_eq(ArtTileset.is_solid("couch_bottom"), PlaceholderTileset.is_solid("couch"))
	assert_true(PlaceholderTileset.is_solid("couch"), "the sofa blocks")


func test_the_care_props_are_small_and_the_sofa_is_16_by_32() -> void:
	for id: String in CARE_PROPS:
		var img: Image = _image(CARE_PROPS[id][0])
		if img == null:
			continue
		var limit: Vector2i = CARE_PROPS[id][1]
		assert_eq(img.get_size(), limit, "size of the %s prop" % id)
		assert_true(img.get_width() <= 16 and img.get_height() <= 16, "%s fits its cell" % id)
	var sofa: Image = _image(SOFA_FILE)
	if sofa != null:
		assert_eq(sofa.get_size(), Vector2i(16, 32), "the sofa is 16x32")
		# The backrest runs along the left edge (it stands against the left wall) and the front is on the right.
		var left_filled: int = 0
		for y in 32:
			if sofa.get_pixel(0, y).a > 0.5 or sofa.get_pixel(1, y).a > 0.5:
				left_filled += 1
		assert_true(left_filled >= 28, "the backrest column is filled down the left edge (%d of 32 rows)" % left_filled)
		assert_true(sofa.get_pixel(15, 16).a > 0.5 or sofa.get_pixel(14, 16).a > 0.5, "the front edge is drawn on the right")


func test_the_sofa_cells_are_exactly_the_couch_cells_of_the_map() -> void:
	var map: AsciiMap = _house_map()
	var couch: Array[Vector2i] = []
	for y in map.get_size().y:
		for x in map.get_size().x:
			if map.get_tile_id(Vector2i(x, y)) == "couch":
				couch.append(Vector2i(x, y))
	assert_eq(couch, COUCH_CELLS, "the map's couch cells: two stacked cells at the left wall")
	for cell in COUCH_CELLS:
		assert_eq(map.get_tile_id(cell + Vector2i.LEFT), "wall", "the sofa's back is against the left wall at %s" % cell)
	var resolved: Dictionary = TileVariants.resolve_map(map)
	assert_eq(resolved[COUCH_CELLS[0]]["main"], "couch", "the top cell draws the top half")
	assert_eq(resolved[COUCH_CELLS[1]]["main"], "couch_bottom", "the lower cell draws the bottom half")
	assert_eq(resolved[COUCH_CELLS[0]]["ground"], "floor", "on the wood floor")


func test_the_two_atlas_cells_are_the_two_halves_of_the_sofa_file() -> void:
	if not _imported():
		return
	var sofa: Image = _image(SOFA_FILE)
	var atlas: Image = ArtTileset.make_props_image()
	if sofa == null or atlas == null:
		return
	for pair in [["couch", 0], ["couch_bottom", 1]]:
		var p: Dictionary = ArtTileset.pieces()[pair[0]]
		assert_eq(p["sheet"], ArtTileset.PROPS_KEY, "%s lives in the props atlas" % pair[0])
		var rect: Rect2i = ArtTileset.sheet_rect(p["sheet"], p["coords"])
		var half: Image = sofa.get_region(Rect2i(0, int(pair[1]) * 16, 16, 16))
		var cell: Image = atlas.get_region(rect)
		assert_eq(_visible_differences(half, cell), 0, "%s is half %d of the sofa file, pixel for pixel" % [pair[0], pair[1]])


func test_on_the_real_house_the_props_keep_ids_solidity_markers_and_draw_their_pieces() -> void:
	if not _imported():
		return
	var world: Node2D = HouseScene.instantiate()
	var layer: TileMapLayer = world.call("get_tile_layer")
	var grid: WorldGrid = world.call("get_grid")
	var map: AsciiMap = world.call("get_map")
	var art: TileMapLayer = layer.get_node(TileVariants.ART_NAME) as TileMapLayer
	for cell in COUCH_CELLS:
		assert_eq(PlaceholderTileset.tile_id_at(layer.get_cell_atlas_coords(cell)), "couch", "logical id at %s" % cell)
		assert_true(grid.is_solid(cell), "the sofa blocks %s" % cell)
	var solid_couch: Array[Vector2i] = []
	for y in map.get_size().y:
		for x in map.get_size().x:
			var c := Vector2i(x, y)
			if map.get_tile_id(c) == "couch" or (grid.is_solid(c) and art.get_cell_atlas_coords(c) in [ArtTileset.tile_ref("couch")["coords"], ArtTileset.tile_ref("couch_bottom")["coords"]] and art.get_cell_source_id(c) == ArtTileset.PROPS_SOURCE_ID):
				solid_couch.append(c)
	assert_eq(solid_couch, COUCH_CELLS, "the cells that draw the sofa are the blocked couch cells and no others")
	var top_ref: Dictionary = ArtTileset.tile_ref("couch")
	var bottom_ref: Dictionary = ArtTileset.tile_ref("couch_bottom")
	assert_eq(art.get_cell_atlas_coords(COUCH_CELLS[0]), top_ref["coords"])
	assert_eq(art.get_cell_atlas_coords(COUCH_CELLS[1]), bottom_ref["coords"])
	var markers: Dictionary = map.get_markers()
	for marker: String in MARKER_CELLS:
		assert_true(markers.has(marker), marker)
		assert_eq(markers[marker], [MARKER_CELLS[marker]] as Array, "marker cell of " + marker)
	var ids: Dictionary = {"object:food_bowl": "food_bowl", "object:toy_basket": "toy_basket", "object:bed": "pet_bed", "object:leash": "leash_hook"}
	for marker: String in ids:
		var cell: Vector2i = MARKER_CELLS[marker]
		assert_eq(map.get_tile_id(cell), ids[marker], "logical id at " + marker)
		var ref: Dictionary = ArtTileset.tile_ref(ids[marker])
		assert_eq(art.get_cell_atlas_coords(cell), ref["coords"], "%s draws the %s piece" % [marker, ids[marker]])
		assert_eq(art.get_cell_source_id(cell), ref["source"])
		assert_eq(grid.is_solid(cell), PlaceholderTileset.is_solid(ids[marker]), "solidity at " + marker)
	world.free()


## home-actions T3: the bowl and the hook have a second runtime state. The two cells are appended at the END of the props
## atlas (every earlier index is unchanged), serve the same logical ids as the cells they replace (so the same solidity),
## are drawn from existing draft PNGs, and the ball and bone files used by the sprites exist and are small.
func test_the_runtime_states_of_the_bowl_and_hook_are_appended_cells_of_the_same_logical_ids() -> void:
	var names: Array[String] = []
	for cell: Array in ArtTileset.PROPS_CELLS:
		names.append(cell[0])
	assert_eq(names.size(), 18)
	assert_eq(names[16], "food_bowl_full", "appended at the end")
	assert_eq(names[17], "leash_hook_empty", "appended at the end")
	assert_eq(names.slice(0, 4), ["food_bowl", "pet_bed", "toy_basket", "leash_hook"], "earlier cells keep their index")
	assert_eq(ArtTileset.PROPS_CELLS[16][1], "res://assets/props/prop_draft_bowl_full.png")
	assert_eq(ArtTileset.PROPS_CELLS[17][1], "res://assets/props/prop_draft_hook_empty.png")
	for pair: Array in [["food_bowl_full", "food_bowl", 16], ["leash_hook_empty", "leash_hook", 17]]:
		assert_true(ArtTileset.has_piece(pair[0]), pair[0])
		assert_eq(ArtTileset.id_of(pair[0]), pair[1], "%s serves %s" % [pair[0], pair[1]])
		var piece: Dictionary = ArtTileset.pieces()[pair[0]]
		assert_eq(piece["sheet"], ArtTileset.PROPS_KEY)
		assert_eq(piece["coords"], Vector2i(pair[2], 0))
		assert_eq(PlaceholderTileset.is_solid(pair[1]), true, "%s is solid" % pair[1])
	assert_eq(ArtTileset.solidity_conflicts().size(), 0, "no solidity conflict")
	for kind: String in ["ball", "bone"]:
		var path: String = "res://assets/props/prop_draft_%s.png" % kind
		assert_true(ResourceLoader.exists(path), path)
