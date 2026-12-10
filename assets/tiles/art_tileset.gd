## The art tile set (art-pass-1 PR 2, T7; DECISIONS D-061): a textured replacement for the graybox
## colour blocks of scripts/world/placeholder_tileset.gd, keyed by the SAME 29 logical tile ids and
## carrying the SAME `solid` custom data. world's placeholder script stays unchanged: it is still the
## id table, and the reference for solidity.
##
## What it builds: a TileSet with 16x16 tiles and a bool custom data layer `solid` (the layer
## WorldGrid reads, D-020). One atlas source per baked sheet in assets/tiles/ (source id = index in
## SHEET_KEYS), each with the Kenney sheets' 1 px separation (pitch 17, so no tile bleeds into its
## neighbour), plus one runtime source (PROPS_SOURCE_ID) that places the draft props on 16x16 cells.
##
## Pieces: a piece is one drawable tile: {id: the logical tile id it serves, sheet, coords}. A piece's
## `solid` is always its logical id's `solid` in the placeholder table, so every variant of an id has
## the id's solidity (TileVariants relies on it). The piece named like a logical id is that id's BASE
## piece (the one an unresolved cell draws). TileVariants (tile_variants.gd) adds the other pieces.
##
## Needs the import step (docs/lanes/art.md): build() returns null, with ONE push_error naming the
## files and the procedure, when a sheet is not imported. Callers keep the placeholder tiles then.
## Reference it as `const ArtTileset := preload("res://assets/tiles/art_tileset.gd")` (D-017).
## Static only: never instantiated.
extends RefCounted

const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const TILE_SIZE: int = WorldGrid.TILE_SIZE
## The Kenney sheets pack 16 px tiles with a 1 px gap.
const SEPARATION: Vector2i = Vector2i(1, 1)
const PITCH: int = TILE_SIZE + 1
const PROCEDURE_DOC: String = "docs/lanes/art.md"

## Sheet key -> file. The source id of a sheet is its index in SHEET_KEYS. Grades are baked into the
## files (CREDITS.md): "home" is the building/interior grade, "outdoor" the sage nature grade, "road"
## the lightened road, "roof_1..3" the three roof colours.
const SHEET_KEYS: Array[String] = ["home", "outdoor", "roof_1", "roof_2", "roof_3", "indoor", "city", "road"]
const SHEET_PATHS: Dictionary = {
	"home": "res://assets/tiles/roguelike_home.png",
	"outdoor": "res://assets/tiles/roguelike_outdoor.png",
	"roof_1": "res://assets/tiles/roguelike_roof_1.png",
	"roof_2": "res://assets/tiles/roguelike_roof_2.png",
	"roof_3": "res://assets/tiles/roguelike_roof_3.png",
	"indoor": "res://assets/tiles/roguelike_indoor.png",
	"city": "res://assets/tiles/roguelike_city.png",
	"road": "res://assets/tiles/roguelike_city_road.png",
}
## Columns of the Roguelike sheet, for the proposal's tile indexes (index = row * 57 + col).
const ROGUELIKE_COLS: int = 57

## The runtime props source: one 16x16 cell per entry of PROPS_CELLS, in order, no separation.
const PROPS_KEY: String = "props"
const PROPS_SOURCE_ID: int = 8
## Cell name -> [prop file, mode]. "bottom": the prop is centred on the cell with its lowest row one
## pixel above the cell's bottom edge (as the package preview places it); "slice:N": the Nth 16 px
## slice of a prop that is a whole number of cells wide (the 3-cell doormat); "vslice:N": the Nth 16 px slice of a
## prop that is a whole number of cells tall (the 2-cell sofa); "cell:X,Y": the 16 px cell at column X, row Y of a prop that
## is several cells wide and tall (the 2x2 dining table); "empty": a cell left fully transparent.
const PROPS_CELLS: Array = [
	["food_bowl", "res://assets/props/prop_draft_bowl_empty.png", "bottom"],
	["pet_bed", "res://assets/props/prop_draft_dog_bed.png", "bottom"],
	["toy_basket", "res://assets/props/prop_draft_toy_basket.png", "bottom"],
	["leash_hook", "res://assets/props/prop_draft_leash_hook.png", "bottom"],
	["doormat_l", "res://assets/props/prop_draft_doormat.png", "slice:0"],
	["doormat_m", "res://assets/props/prop_draft_doormat.png", "slice:1"],
	["doormat_r", "res://assets/props/prop_draft_doormat.png", "slice:2"],
	# A solid `object` cell that draws nothing (R1): the ground layer shows through where a discovery animal stands.
	["object_hidden", "", "empty"],
	# The sofa (T18): one 16x32 prop against the left wall, drawn by its two cells (the map's two `couch` cells, top and bottom).
	["couch", "res://assets/props/prop_draft_sofa_left.png", "vslice:0"],
	["couch_bottom", "res://assets/props/prop_draft_sofa_left.png", "vslice:1"],
	# The tables (art-completion T6, OQ-D23): a visible top, drawn for this project in the draft props' palette. The dining
	# table is one 32x32 picture drawn by its four cells; the coffee table one 16x32 picture drawn by its two.
	["table", "res://assets/props/prop_table_dining.png", "cell:0,0"],
	["table_tr", "res://assets/props/prop_table_dining.png", "cell:1,0"],
	["table_bl", "res://assets/props/prop_table_dining.png", "cell:0,1"],
	["table_br", "res://assets/props/prop_table_dining.png", "cell:1,1"],
	["coffee_top", "res://assets/props/prop_table_coffee.png", "vslice:0"],
	["coffee_bottom", "res://assets/props/prop_table_coffee.png", "vslice:1"],
	# home-actions T3: the two runtime states of the care props, drawn from existing draft PNGs. Appended last so every
	# earlier cell keeps its index. They serve the SAME logical ids as the cells they replace (same `solid`).
	["food_bowl_full", "res://assets/props/prop_draft_bowl_full.png", "bottom"],
	["leash_hook_empty", "res://assets/props/prop_draft_hook_empty.png", "bottom"],
]
## Pieces that are fully transparent on purpose. They carry their id's `solid` flag but draw no pixel.
const INVISIBLE_PIECES: Array[String] = ["object_hidden"]

static var _pieces: Dictionary = {}


## Sheet key -> its texture path, plus the props cells' files: everything build() loads.
static func required_files() -> Array[String]:
	var out: Array[String] = []
	for key in SHEET_KEYS:
		out.append(SHEET_PATHS[key])
	for cell: Array in PROPS_CELLS:
		if not (cell[1] as String).is_empty() and not (cell[1] as String) in out:
			out.append(cell[1])
	return out


## The logical ids this set draws, in the placeholder table's order. One base piece each.
static func logical_ids() -> Array[String]:
	return PlaceholderTileset.tile_ids()


## All pieces: name -> {"id": logical id, "sheet": sheet key, "coords": atlas coords}. A fresh
## copy, so callers can't change the table.
static func pieces() -> Dictionary:
	if _pieces.is_empty():
		_pieces = _make_pieces()
	return _pieces.duplicate(true)


static func has_piece(piece: String) -> bool:
	if _pieces.is_empty():
		_pieces = _make_pieces()
	return _pieces.has(piece)


## The piece an unresolved cell of logical id `id` draws.
static func base_piece(id: String) -> String:
	return id


## The logical id a piece serves ("" for an unknown piece).
static func id_of(piece: String) -> String:
	if not has_piece(piece):
		return ""
	return _pieces[piece]["id"]


## True for a piece that draws no pixel on purpose (INVISIBLE_PIECES).
static func is_invisible(piece: String) -> bool:
	return piece in INVISIBLE_PIECES


## `solid` of a piece: its logical id's solidity in the placeholder table. False for an unknown piece.
static func is_solid(piece: String) -> bool:
	return PlaceholderTileset.is_solid(id_of(piece))


## Atlas source id of a sheet key (or PROPS_KEY). -1 for an unknown key.
static func source_id_of(sheet: String) -> int:
	if sheet == PROPS_KEY:
		return PROPS_SOURCE_ID
	return SHEET_KEYS.find(sheet)


## Where `piece` lives: {"source": atlas source id, "coords": atlas coords}. Empty for an unknown piece.
static func tile_ref(piece: String) -> Dictionary:
	if not has_piece(piece):
		return {}
	var p: Dictionary = _pieces[piece]
	return {"source": source_id_of(p["sheet"]), "coords": p["coords"]}


## Pixel rectangle of an atlas tile inside its sheet (pitch 17 for the Kenney sheets, 16 for props).
static func sheet_rect(sheet: String, coords: Vector2i) -> Rect2i:
	var pitch: int = TILE_SIZE if sheet == PROPS_KEY else PITCH
	return Rect2i(coords * pitch, Vector2i(TILE_SIZE, TILE_SIZE))


## Pieces whose atlas tile is shared with a piece of different solidity. Must be empty: one atlas
## tile carries one `solid` value. Entries are "<tile>: <piece>, <piece>".
static func solidity_conflicts() -> Array[String]:
	var by_tile: Dictionary = {}
	for piece: String in pieces():
		var ref: Dictionary = tile_ref(piece)
		var key: String = "%d:%s" % [ref["source"], ref["coords"]]
		if not by_tile.has(key):
			by_tile[key] = []
		by_tile[key].append(piece)
	var out: Array[String] = []
	for key: String in by_tile:
		var names: Array = by_tile[key]
		var first: bool = is_solid(names[0])
		for n: String in names:
			if is_solid(n) != first:
				out.append("%s: %s" % [key, ", ".join(names)])
				break
	return out


## True when every file build() loads is imported (or exported). False in a clone that has not run the
## import step.
static func is_available() -> bool:
	return missing_files().is_empty()


## The required files that cannot be loaded yet.
static func missing_files() -> Array[String]:
	var out: Array[String] = []
	for path in required_files():
		if not _is_loadable(path):
			out.append(path)
	return out


## The one message a caller shows for a missing import.
static func missing_message(missing: Array) -> String:
	return "art tiles not imported yet: %s. Run `godot --headless --path . --import` once in this checkout (see %s)." % [
		", ".join(missing), PROCEDURE_DOC]


## The TileSet built by the first build() call.
static var _cached: TileSet = null


## The art TileSet: TILE_SIZE tiles, the bool custom data layer `solid`, one atlas source per baked sheet
## (separation 1, region 16) and the props source, and one tile for every piece with its `solid`.
## Null (one push_error) when art is not imported. Built once per process and then shared by every
## world's `Art` and `Ground` layers (nothing writes to it after it is built). Building it for each world
## cost about 10 ms per scene build, which tipped the npc lane's wall-clock step test (T9 measurement).
static func build() -> TileSet:
	if _cached != null:
		return _cached
	var missing: Array[String] = missing_files()
	if not missing.is_empty():
		push_error(missing_message(missing))
		return null
	var props_texture: ImageTexture = _make_props_texture()
	if props_texture == null:
		return null
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_custom_data_layer()
	tile_set.set_custom_data_layer_name(0, WorldGrid.SOLID_LAYER)
	tile_set.set_custom_data_layer_type(0, TYPE_BOOL)
	for key in SHEET_KEYS:
		var source := TileSetAtlasSource.new()
		source.texture = load(SHEET_PATHS[key]) as Texture2D
		source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
		source.separation = SEPARATION
		tile_set.add_source(source, SHEET_KEYS.find(key))
	var props := TileSetAtlasSource.new()
	props.texture = props_texture
	props.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_source(props, PROPS_SOURCE_ID)
	for piece: String in pieces():
		var ref: Dictionary = tile_ref(piece)
		var atlas := tile_set.get_source(ref["source"]) as TileSetAtlasSource
		var coords: Vector2i = ref["coords"]
		if not atlas.has_tile(coords):
			atlas.create_tile(coords)
		atlas.get_tile_data(coords, 0).set_custom_data(WorldGrid.SOLID_LAYER, is_solid(piece))
	_cached = tile_set
	return tile_set


## The props atlas as an image: PROPS_CELLS.size() cells of 16x16 in a row, cell i at x = i * 16.
## Null (push_error) when a prop file cannot be read.
static func make_props_image() -> Image:
	var image: Image = Image.create(TILE_SIZE * PROPS_CELLS.size(), TILE_SIZE, false, Image.FORMAT_RGBA8)
	for i in PROPS_CELLS.size():
		var cell: Array = PROPS_CELLS[i]
		if cell[2] == "empty":
			continue  # stays fully transparent
		var tex := load(cell[1]) as Texture2D
		var src: Image = tex.get_image() if tex != null else null
		if src == null or src.is_empty():
			push_error("ArtTileset: cannot read prop %s for cell %s" % [cell[1], cell[0]])
			return null
		src.convert(Image.FORMAT_RGBA8)
		var mode: String = cell[2]
		if mode.begins_with("vslice:"):
			var v: int = int(mode.get_slice(":", 1))
			image.blit_rect(src, Rect2i(0, v * TILE_SIZE, TILE_SIZE, TILE_SIZE), Vector2i(i * TILE_SIZE, 0))
		elif mode.begins_with("cell:"):
			var xy: PackedStringArray = mode.get_slice(":", 1).split(",")
			image.blit_rect(src, Rect2i(int(xy[0]) * TILE_SIZE, int(xy[1]) * TILE_SIZE, TILE_SIZE, TILE_SIZE), Vector2i(i * TILE_SIZE, 0))
		elif mode.begins_with("slice:"):
			var n: int = int(mode.get_slice(":", 1))
			image.blit_rect(src, Rect2i(n * TILE_SIZE, 0, TILE_SIZE, TILE_SIZE), Vector2i(i * TILE_SIZE, 0))
		else:
			var at := Vector2i(i * TILE_SIZE + (TILE_SIZE - src.get_width()) / 2,
					TILE_SIZE - src.get_height() - 1)
			image.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), at)
	return image


static func _make_props_texture() -> ImageTexture:
	var image: Image = make_props_image()
	return ImageTexture.create_from_image(image) if image != null else null


## Is `path` loadable? In a checkout the `.import` file names the imported file, which exists only after
## the import step; in an exported build there is no `.import` and the resource remap answers.
static func _is_loadable(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path + ".import") != OK:
		return ResourceLoader.exists(path)
	var dest: Variant = cfg.get_value("remap", "path", "")
	return dest is String and not (dest as String).is_empty() and FileAccess.file_exists(dest as String)


static func _rl(index: int) -> Vector2i:
	return Vector2i(index % ROGUELIKE_COLS, index / ROGUELIKE_COLS)


static func _add(out: Dictionary, piece: String, id: String, sheet: String, coords: Vector2i) -> void:
	out[piece] = {"id": id, "sheet": sheet, "coords": coords}


## The base piece of every logical id. Sheet tiles follow the package proposal
## (proposals/tilemap_proposal.json): "RL n" is Roguelike index n (row * 57 + col); "(c, r)" on the
## Indoor and City sheets is column and row. Props are cells of the runtime props source.
static func _make_pieces() -> Dictionary:
	var p: Dictionary = {}
	# House.
	_add(p, "floor", "floor", "home", _rl(119))  # wood parquet
	_add(p, "rug", "rug", "home", _rl(980))  # the rug's centre (the green set is 922-924 / 979-981 / 1036-1038)
	_add(p, "doormat", "doormat", PROPS_KEY, Vector2i(5, 0))  # the middle slice of the 3-cell doormat
	_add(p, "wall", "wall", "home", _rl(868))  # wall base
	_add(p, "window", "window", "home", _rl(216))  # arched window, lower half
	_add(p, "furniture", "furniture", "home", _rl(841))  # bookshelf
	_add(p, "counter", "counter", "indoor", Vector2i(5, 12))
	_add(p, "table", "table", PROPS_KEY, Vector2i(10, 0))  # dining table, top left (T6: project-owned art)
	_add(p, "couch", "couch", PROPS_KEY, Vector2i(8, 0))  # the top cell of the 16x32 sofa (T18)
	_add(p, "houseplant", "houseplant", "indoor", Vector2i(16, 0))
	# Shared.
	_add(p, "door", "door", "home", _rl(32))
	_add(p, "object", "object", "indoor", Vector2i(7, 0))  # a small round table: generic solid fixture
	# Interactable props.
	_add(p, "food_bowl", "food_bowl", PROPS_KEY, Vector2i(0, 0))
	_add(p, "toy_basket", "toy_basket", PROPS_KEY, Vector2i(2, 0))
	_add(p, "pet_bed", "pet_bed", PROPS_KEY, Vector2i(1, 0))
	_add(p, "leash_hook", "leash_hook", PROPS_KEY, Vector2i(3, 0))
	_add(p, "object_hidden", "object", PROPS_KEY, Vector2i(7, 0))  # R1: the discovery cells, solid and invisible
	_add(p, "sign", "sign", "home", _rl(20))
	# Outside.
	_add(p, "grass", "grass", "outdoor", _rl(62))
	_add(p, "sidewalk", "sidewalk", "city", Vector2i(4, 21))
	_add(p, "road", "road", "road", Vector2i(10, 19))
	_add(p, "crosswalk", "crosswalk", "road", Vector2i(13, 22))
	_add(p, "path", "path", "outdoor", _rl(63))
	_add(p, "porch", "porch", "home", _rl(119))
	_add(p, "house_wall", "house_wall", "home", _rl(873))  # wall face
	_add(p, "tree", "tree", "outdoor", _rl(536))
	_add(p, "fence", "fence", "outdoor", _rl(1363))  # rail
	_add(p, "bench", "bench", "city", Vector2i(17, 15))
	_add(p, "plants", "plants", "outdoor", _rl(342))
	_add(p, "water", "water", "outdoor", _rl(60))  # pond centre
	_add_variants(p)
	return p


## Roof tiles per roof row (top, middle, eave) and column (left, middle, right), as Roguelike indexes
## (proposal `neighborhood.house.roof_rows`). Four sheets give four roof colours (ROOF_SHEETS).
const ROOF_ROWS: Array = [[1217, 1222, 1218], [1274, 1279, 1275], [1331, 1276, 1332]]
const ROOF_SHEETS: Array[String] = ["home", "roof_1", "roof_2", "roof_3"]


## "roof<colour>_<row>_<col>": colour 0..3 (ROOF_SHEETS), row 0..2, col 0..2.
static func roof_piece(colour: int, row: int, col: int) -> String:
	return "roof%d_%d_%d" % [colour, row, col]


## The non-base pieces TileVariants chooses between. Every one serves a logical id, so its `solid` is
## that id's (see the header). Indexes follow the package proposal.
static func _add_variants(p: Dictionary) -> void:
	# House walls and rug (green 3x3 set: 922-924 / 979-981 / 1036-1038, centre = base piece "rug").
	_add(p, "wall_side", "wall", "home", _rl(756))
	_add(p, "rug_tl", "rug", "home", _rl(922))
	_add(p, "rug_t", "rug", "home", _rl(923))
	_add(p, "rug_tr", "rug", "home", _rl(924))
	_add(p, "rug_l", "rug", "home", _rl(979))
	_add(p, "rug_r", "rug", "home", _rl(981))
	_add(p, "rug_bl", "rug", "home", _rl(1036))
	_add(p, "rug_b", "rug", "home", _rl(1037))
	_add(p, "rug_br", "rug", "home", _rl(1038))
	_add(p, "doormat_l", "doormat", PROPS_KEY, Vector2i(4, 0))
	_add(p, "doormat_r", "doormat", PROPS_KEY, Vector2i(6, 0))
	_add(p, "furniture_r", "furniture", "home", _rl(842))  # bookshelf, right cell
	# Kitchen counter run (the base piece "counter" is the left end).
	_add(p, "counter_corner", "counter", "indoor", Vector2i(8, 12))
	_add(p, "counter_mid", "counter", "indoor", Vector2i(0, 13))
	_add(p, "counter_end_v", "counter", "indoor", Vector2i(4, 12))
	# Tables: the dining table 2x2 (base "table" is its top left) and the coffee table 1x2.
	_add(p, "table_tr", "table", PROPS_KEY, Vector2i(11, 0))
	_add(p, "table_bl", "table", PROPS_KEY, Vector2i(12, 0))
	_add(p, "table_br", "table", PROPS_KEY, Vector2i(13, 0))
	_add(p, "coffee_top", "table", PROPS_KEY, Vector2i(14, 0))
	_add(p, "coffee_bottom", "table", PROPS_KEY, Vector2i(15, 0))
	_add(p, "couch_bottom", "couch", PROPS_KEY, Vector2i(9, 0))  # the bottom cell of the sofa
	_add(p, "food_bowl_full", "food_bowl", PROPS_KEY, Vector2i(16, 0))  # home-actions: the bowl with breakfast in it
	_add(p, "leash_hook_empty", "leash_hook", PROPS_KEY, Vector2i(17, 0))  # home-actions: the hook with the leash taken
	_add(p, "houseplant_b", "houseplant", "indoor", Vector2i(17, 0))
	# Street: sidewalk curb pieces, house face and window, fence and bench parts, pond edges.
	_add(p, "sidewalk_curb_s", "sidewalk", "city", Vector2i(4, 22))  # curb on the south side (road to the south)
	_add(p, "sidewalk_curb_n", "sidewalk", "city", Vector2i(4, 19))  # curb on the north side
	_add(p, "house_face_l", "house_wall", "home", _rl(872))
	_add(p, "house_face_r", "house_wall", "home", _rl(874))
	_add(p, "house_window", "house_wall", "home", _rl(40))
	_add(p, "fence_rail_b", "fence", "outdoor", _rl(1364))
	_add(p, "fence_v_a", "fence", "outdoor", _rl(1362))
	_add(p, "fence_post_l", "fence", "outdoor", _rl(1356))
	_add(p, "fence_post_r", "fence", "outdoor", _rl(1360))
	_add(p, "bench_r", "bench", "city", Vector2i(18, 15))
	_add(p, "water_tl", "water", "outdoor", _rl(2))
	_add(p, "water_t", "water", "outdoor", _rl(3))
	_add(p, "water_tr", "water", "outdoor", _rl(4))
	_add(p, "water_l", "water", "outdoor", _rl(59))
	_add(p, "water_r", "water", "outdoor", _rl(61))
	_add(p, "water_bl", "water", "outdoor", _rl(116))
	_add(p, "water_b", "water", "outdoor", _rl(117))
	_add(p, "water_br", "water", "outdoor", _rl(118))
	for colour in ROOF_SHEETS.size():
		for row in ROOF_ROWS.size():
			for col in 3:
				_add(p, roof_piece(colour, row, col), "house_wall", ROOF_SHEETS[colour], _rl(ROOF_ROWS[row][col]))
