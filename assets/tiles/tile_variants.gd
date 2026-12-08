## The tile variant resolver (art-pass-1 PR 2, T8; DECISIONS D-061; the one art call in
## scripts/world/world_map.gd). The maps name one logical tile id per cell; the art needs more than
## one picture per id (rug and pond edges, roofs, fence posts, counters, tables). This script chooses,
## for every cell, WHICH art piece (assets/tiles/art_tileset.gd) draws it, from the cell's neighbours.
##
## What it never changes: logical ids, solidity, markers, grid coordinates and interaction positions.
##  - It only reads the AsciiMap (ids by cell) and returns piece names. apply() writes nothing but the
##    two art layers it adds, and makes (does not alter) the logical layer transparent.
##  - The logical layer `Tiles` KEEPS the placeholder TileSet and the placeholder atlas coordinates
##    that AsciiMap.apply_to wrote: its tile ids and its `solid` data are exactly what they were, so
##    WorldGrid.from_tile_layer and every world test see the same layer as before (a world test reads
##    the atlas coordinates of `Tiles` against the placeholder table). The art is drawn by two child
##    layers of `Tiles`; `Tiles` itself is made transparent (self_modulate alpha 0, which does not
##    touch its children), so the placeholder colours never show.
##  - The piece chosen for a cell always serves THAT cell's logical id, and every piece carries its
##    id's `solid` (ArtTileset), so the art layer's solid cells equal the logical layer's (tested).
##  - Deterministic: the same map gives the same pieces. No RNG, no state; "alternating" pieces use
##    the cell's coordinates.
##
## Two art layers, both children of `Tiles` and sharing the art TileSet: `Art` holds the MAIN piece of
## each cell (drawn over `Tiles`, under the actors, which are a later sibling). Many pieces are drawn
## over a floor or grass (a table, a tree, a fence, the eave of a roof), so their picture has
## transparent pixels; the piece under them is the cell's GROUND piece, on `Ground`
## (show_behind_parent). The ground is a picture only. The world scene gets no new node of its own.
##
## Overhang: every piece here is exactly one 16x16 cell, and roofs sit on solid house_wall cells only
## (the roof block is its own 3 rows above its wall row), so nothing draws over a walkable cell. A
## piece that did extend past its cell (tall furniture, the window top in the T19 frame row) would
## have to be listed in ABOVE_PIECES and drawn above the actors; the list is empty today and a test
## keeps it in step.
## Reference it as `const TileVariants := preload("res://assets/tiles/tile_variants.gd")` (D-017).
## Static only: never instantiated.
extends RefCounted

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")

## Names of the two art child layers of the logical layer.
const GROUND_NAME: String = "Ground"
const ART_NAME: String = "Art"
## Pieces that draw outside their own cell and so belong on a layer above the actors. None yet.
const ABOVE_PIECES: Array[String] = []
## Ids whose surroundings are outdoors (a cell next to one of them has grass, not a wood floor, under it).
const OUTSIDE_IDS: Array[String] = ["grass", "path", "sidewalk", "road", "crosswalk", "porch", "tree", "fence",
		"bench", "plants", "water", "sign", "house_wall"]
## Ids that are part of a house block (roof, wall row, door).
const HOUSE_IDS: Array[String] = ["house_wall", "door"]
const WALL_IDS: Array[String] = ["wall", "window", "door"]
const ROAD_IDS: Array[String] = ["road", "crosswalk"]
## Markers of the discovery animals (world-m2, docs/lanes/art.md R1): their cells draw ground, not the `object` table.
const DISCOVERY_MARKER_PREFIX: String = "object:discovery_"
## A block's colour repeats after this many houses (home, roof_1, roof_2, roof_3).
const ROOF_COLOURS: int = 4


## Adds the art over the logical layer `layer` (already filled by AsciiMap.apply_to with the placeholder
## tiles): each cell's main piece on the child layer `Art`, each ground piece on `Ground`, then makes
## `layer` itself transparent. `layer`'s TileSet and cells are not touched. Returns false and leaves
## everything as it was when the art is not imported (the placeholder tiles then show; ArtTileset.build()
## names the missing files once). Call it before WorldGrid.from_tile_layer. Calling it again rebuilds
## the two art layers.
static func apply(layer: TileMapLayer, map: AsciiMap) -> bool:
	var tile_set: TileSet = ArtTileset.build()
	if tile_set == null:
		return false
	var resolved: Dictionary = resolve_map(map)
	var ground: TileMapLayer = _art_layer(layer, GROUND_NAME, true)
	var art: TileMapLayer = _art_layer(layer, ART_NAME, false)
	for target: TileMapLayer in [ground, art]:
		target.tile_set = tile_set
		target.clear()
	for cell: Vector2i in resolved:
		var entry: Dictionary = resolved[cell]
		_set_piece(art, cell, entry["main"])
		if not (entry["ground"] as String).is_empty():
			_set_piece(ground, cell, entry["ground"])
	layer.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	return true


## cell -> {"main": piece, "ground": piece or ""} for every cell that has a tile.
static func resolve_map(map: AsciiMap) -> Dictionary:
	var out: Dictionary = {}
	var size: Vector2i = map.get_size()
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			if not map.get_tile_id(cell).is_empty():
				out[cell] = resolve_cell(map, cell)
	return out


## {"main": piece, "ground": piece or ""} for one cell. The main piece always serves the cell's id.
static func resolve_cell(map: AsciiMap, cell: Vector2i) -> Dictionary:
	var id: String = map.get_tile_id(cell)
	var entry: Dictionary = {"main": ArtTileset.base_piece(id), "ground": ""}
	match id:
		"wall":
			entry["main"] = _wall_piece(map, cell)
		"window":
			entry["ground"] = _wall_piece(map, cell)
		"rug":
			entry["main"] = _rug_piece(map, cell)
			entry["ground"] = "floor"
		"doormat":
			entry["main"] = _run_piece(map, cell, "doormat", "doormat_l", "doormat", "doormat_r")
			entry["ground"] = "floor"
		"furniture":
			entry["main"] = "furniture_r" if _is(map, cell + Vector2i.LEFT, "furniture") else "furniture"
			entry["ground"] = _interior_ground(map, cell)
		"counter":
			entry["main"] = _counter_piece(map, cell)
			entry["ground"] = _interior_ground(map, cell)
		"table":
			entry["main"] = _table_piece(map, cell)
			entry["ground"] = _interior_ground(map, cell)
		"couch":
			entry["main"] = "couch_bottom" if _is(map, cell + Vector2i.UP, "couch") else "couch"
			entry["ground"] = _interior_ground(map, cell)
		"houseplant":
			entry["main"] = "houseplant" if _is_any(map, cell + Vector2i.LEFT, WALL_IDS) else "houseplant_b"
			entry["ground"] = _interior_ground(map, cell)
		"food_bowl", "toy_basket", "pet_bed":
			entry["ground"] = _interior_ground(map, cell)
		"leash_hook":
			# Hung on the wall: the wall is the picture under it when it sits in a wall run.
			var in_wall: bool = _is_any(map, cell + Vector2i.LEFT, WALL_IDS) or _is_any(map, cell + Vector2i.RIGHT, WALL_IDS)
			entry["ground"] = _wall_piece(map, cell) if in_wall else "floor"
		"door":
			entry["ground"] = _door_ground(map, cell)
		"object":
			entry["ground"] = _context_ground(map, cell)
			if _is_discovery_cell(map, cell):
				# R1 (world-m2 request): the animal stands on the ground of its surroundings, not on a table. The cell stays
				# the logical id `object` (blocked, same marker): its main piece is the invisible, solid `object_hidden`.
				entry["main"] = "object_hidden"
		"sidewalk":
			if _is_any(map, cell + Vector2i.DOWN, ROAD_IDS):
				entry["main"] = "sidewalk_curb_s"
			elif _is_any(map, cell + Vector2i.UP, ROAD_IDS):
				entry["main"] = "sidewalk_curb_n"
		"house_wall":
			entry = _house_cell(map, cell)
		"fence":
			entry["main"] = _fence_piece(map, cell)
			entry["ground"] = "grass"
		"bench":
			entry["main"] = _run_piece(map, cell, "bench", "bench", "bench", "bench_r")
			entry["ground"] = "grass"
		"tree", "plants", "sign":
			entry["ground"] = "grass"
		"water":
			entry["main"] = _water_piece(map, cell)
	return _checked(entry, id)


# --- Pieces by neighbours ----------------------------------------------------------------------

## House wall: the base piece along a wall run, the side piece on a wall that has no wall beside it.
static func _wall_piece(map: AsciiMap, cell: Vector2i) -> String:
	var horizontal: bool = _is_any(map, cell + Vector2i.LEFT, WALL_IDS) or _is_any(map, cell + Vector2i.RIGHT, WALL_IDS)
	return "wall" if horizontal else "wall_side"


## The 3x3 green rug. A neighbour counts as rug when it is rug, or when it is flanked by rug on two
## opposite sides (the coffee table that stands inside the rug).
static func _rug_piece(map: AsciiMap, cell: Vector2i) -> String:
	var up: bool = _rugish(map, cell + Vector2i.UP)
	var down: bool = _rugish(map, cell + Vector2i.DOWN)
	var left: bool = _rugish(map, cell + Vector2i.LEFT)
	var right: bool = _rugish(map, cell + Vector2i.RIGHT)
	var v: String = "t" if not up else ("b" if not down else "")
	var h: String = "l" if not left else ("r" if not right else "")
	return "rug" if (v + h).is_empty() else "rug_" + v + h


## The left end, middle or right end piece of a horizontal run of `id` (a 1-wide run uses `middle`).
static func _run_piece(map: AsciiMap, cell: Vector2i, id: String, left_end: String, middle: String, right_end: String) -> String:
	var west: bool = _is(map, cell + Vector2i.LEFT, id)
	var east: bool = _is(map, cell + Vector2i.RIGHT, id)
	if east and not west:
		return left_end
	if west and not east:
		return right_end
	return middle


static func _counter_piece(map: AsciiMap, cell: Vector2i) -> String:
	var n: bool = _is(map, cell + Vector2i.UP, "counter")
	var s: bool = _is(map, cell + Vector2i.DOWN, "counter")
	var w: bool = _is(map, cell + Vector2i.LEFT, "counter")
	var e: bool = _is(map, cell + Vector2i.RIGHT, "counter")
	if w and s:
		return "counter_corner"
	if n and s:
		return "counter_mid"
	if n and not s and not w and not e:
		return "counter_end_v"
	return "counter"


static func _table_piece(map: AsciiMap, cell: Vector2i) -> String:
	var n: bool = _is(map, cell + Vector2i.UP, "table")
	var s: bool = _is(map, cell + Vector2i.DOWN, "table")
	var w: bool = _is(map, cell + Vector2i.LEFT, "table")
	var e: bool = _is(map, cell + Vector2i.RIGHT, "table")
	if e and s:
		return "table"  # top left of the 2x2
	if w and s:
		return "table_tr"
	if e and n:
		return "table_bl"
	if w and n:
		return "table_br"
	if s and not w and not e:
		return "coffee_top"
	if n and not w and not e:
		return "coffee_bottom"
	return "table"


## Fence: a post where a run turns or ends, rails along it (alternating by column), uprights along a
## vertical run.
static func _fence_piece(map: AsciiMap, cell: Vector2i) -> String:
	var n: bool = _is(map, cell + Vector2i.UP, "fence")
	var s: bool = _is(map, cell + Vector2i.DOWN, "fence")
	var w: bool = _is(map, cell + Vector2i.LEFT, "fence")
	var e: bool = _is(map, cell + Vector2i.RIGHT, "fence")
	if (w or e) and (n or s):
		return "fence_post_r" if (w and not e) else "fence_post_l"
	if w or e:
		if not w:
			return "fence_post_l"
		if not e:
			return "fence_post_r"
		return "fence" if cell.x % 2 != 0 else "fence_rail_b"
	if n or s:
		return "fence_v_a"  # the proposal alternates 1362 and 1419; 1419 leaves gaps that read as open, so 1362 only
	return "fence"


## Pond: a shore piece wherever the neighbour is not water, the centre inside.
static func _water_piece(map: AsciiMap, cell: Vector2i) -> String:
	var up: bool = _is(map, cell + Vector2i.UP, "water")
	var down: bool = _is(map, cell + Vector2i.DOWN, "water")
	var left: bool = _is(map, cell + Vector2i.LEFT, "water")
	var right: bool = _is(map, cell + Vector2i.RIGHT, "water")
	var v: String = "t" if not up else ("b" if not down else "")
	var h: String = "l" if not left else ("r" if not right else "")
	return "water" if (v + h).is_empty() else "water_" + v + h


## A house block: `house_wall` cells form a block of roof rows over one wall row. The wall row is the
## cell with no house cell below it; a door below counts as house (the player's front door sits in
## the wall row). Roof colours alternate per house, counted from the left on the cell's row.
static func _house_cell(map: AsciiMap, cell: Vector2i) -> Dictionary:
	var below: int = 0
	while _is_any(map, cell + Vector2i(0, below + 1), HOUSE_IDS):
		below += 1
	var left_open: bool = not _is_any(map, cell + Vector2i.LEFT, HOUSE_IDS)
	var right_open: bool = not _is_any(map, cell + Vector2i.RIGHT, HOUSE_IDS)
	var col: int = 0 if left_open else (2 if right_open else 1)
	var x0: int = cell.x
	while _is_any(map, Vector2i(x0 - 1, cell.y), HOUSE_IDS):
		x0 -= 1
	if below == 0:
		var face: String = ["house_face_l", "house_wall", "house_face_r"][col]
		if (cell.x - x0) % 2 == 1:
			return {"main": "house_window", "ground": "house_wall"}  # the window's corners show the wall
		return {"main": face, "ground": ""}
	var row: int = 2 if below == 1 else (1 if below == 2 else 0)
	var colour: int = _house_index(map, Vector2i(x0, cell.y)) % ROOF_COLOURS
	return {"main": ArtTileset.roof_piece(colour, row, col), "ground": "house_wall" if row == 2 else "grass"}


## How many separate house runs lie to the left of the run that starts at `start` on its row.
static func _house_index(map: AsciiMap, start: Vector2i) -> int:
	var count: int = 0
	var inside: bool = false
	for x in range(0, start.x):
		var here: bool = _is_any(map, Vector2i(x, start.y), HOUSE_IDS)
		if here and not inside:
			count += 1
		inside = here
	return count


# --- Grounds ----------------------------------------------------------------------------------

## Inside the house: the rug under a piece that stands in the rug, else the wood floor.
static func _interior_ground(map: AsciiMap, cell: Vector2i) -> String:
	if not _is(map, cell, "rug") and _rugish(map, cell):
		return "rug"
	return "floor"


## A door sits in a wall: the wall under it. Otherwise the ground of its surroundings.
static func _door_ground(map: AsciiMap, cell: Vector2i) -> String:
	for dir in [Vector2i.LEFT, Vector2i.RIGHT]:
		var id: String = _id(map, cell + dir)
		if id == "house_wall":
			return "house_wall"
		if id == "wall" or id == "window":
			return _wall_piece(map, cell)
	return _context_ground(map, cell)


## True when `cell` carries an `object:discovery_*` marker (world-m2: the cell of a discovery animal).
static func _is_discovery_cell(map: AsciiMap, cell: Vector2i) -> bool:
	var markers: Dictionary = map.get_markers()
	for name: String in markers:
		if name.begins_with(DISCOVERY_MARKER_PREFIX) and cell in (markers[name] as Array):
			return true
	return false


## Grass next to anything outdoors, else the wood floor.
static func _context_ground(map: AsciiMap, cell: Vector2i) -> String:
	for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if _id(map, cell + dir) in OUTSIDE_IDS:
			return "grass"
	return "floor"


# --- Helpers ---------------------------------------------------------------------------------

static func _id(map: AsciiMap, cell: Vector2i) -> String:
	return map.get_tile_id(cell)


static func _is(map: AsciiMap, cell: Vector2i, id: String) -> bool:
	return map.get_tile_id(cell) == id


static func _is_any(map: AsciiMap, cell: Vector2i, ids: Array[String]) -> bool:
	return map.get_tile_id(cell) in ids


## Rug, or a cell with rug on two opposite sides.
static func _rugish(map: AsciiMap, cell: Vector2i) -> bool:
	if _is(map, cell, "rug"):
		return true
	var l: bool = _is(map, cell + Vector2i.LEFT, "rug")
	var r: bool = _is(map, cell + Vector2i.RIGHT, "rug")
	var u: bool = _is(map, cell + Vector2i.UP, "rug")
	var d: bool = _is(map, cell + Vector2i.DOWN, "rug")
	return (l and r) or (u and d)


## Safety net: the main piece must exist and serve the cell's id (so solidity cannot drift), and a
## ground piece must exist. A rule that breaks this falls back to the id's base piece and says so.
static func _checked(entry: Dictionary, id: String) -> Dictionary:
	var main: String = entry["main"]
	if not ArtTileset.has_piece(main) or ArtTileset.id_of(main) != id:
		push_error("TileVariants: piece '%s' does not serve tile id '%s'; using the base piece" % [main, id])
		entry["main"] = ArtTileset.base_piece(id)
	var ground: String = entry["ground"]
	if not ground.is_empty() and not ArtTileset.has_piece(ground):
		push_error("TileVariants: unknown ground piece '%s' for tile id '%s'" % [ground, id])
		entry["ground"] = ""
	return entry


static func _set_piece(layer: TileMapLayer, cell: Vector2i, piece: String) -> void:
	var ref: Dictionary = ArtTileset.tile_ref(piece)
	layer.set_cell(cell, ref["source"], ref["coords"])


## The child layer `layer_name` of `layer`, created on first use. `behind` draws it behind its parent.
static func _art_layer(layer: TileMapLayer, layer_name: String, behind: bool) -> TileMapLayer:
	var existing := layer.get_node_or_null(layer_name) as TileMapLayer
	if existing != null:
		return existing
	var child := TileMapLayer.new()
	child.name = layer_name
	child.show_behind_parent = behind
	layer.add_child(child)
	return child
