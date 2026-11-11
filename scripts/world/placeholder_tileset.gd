## The graybox placeholder tiles (foundation T8, DECISIONS D-022): ONE table of tile ids, colors
## and solidity, and a builder that turns it into a TileSet at runtime.
##
## Why at runtime: in a fresh clone `.godot/imported/` does not exist (gitignored) and headless
## `--import` hangs in this environment, so a committed PNG cannot be `load()`ed and a .tres that
## references it fails to load. `build()` instead paints the atlas with `Image.create` + fills,
## wraps it in an `ImageTexture`, and adds a bool custom data layer `solid` (the layer WorldGrid
## reads, D-020). No asset import needed, so tests and the game work from a fresh checkout.
## `tools/make_placeholder_tiles.gd` writes the same atlas to a PNG as a reference for the art
## lane. Nothing at runtime reads that PNG.
##
## Atlas layout: one row of 16px tiles in TILES order, so tile i sits at atlas coords (i, 0) of
## the atlas source with id SOURCE_ID. Use atlas_coords()/tile_id_at() rather than the index.
## Real art replaces this whole script later (art lane); ascii maps only name tile ids.
## Reference it as `const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")`
## (D-017). Static only: never instantiated.
extends RefCounted

const WorldGrid := preload("res://scripts/core/world_grid.gd")

const TILE_SIZE: int = WorldGrid.TILE_SIZE
## Atlas source id inside the built TileSet.
const SOURCE_ID: int = 0
## Returned by atlas_coords() for an unknown tile id.
const NO_COORDS: Vector2i = Vector2i(-1, -1)

## PLACEHOLDER colors (not art direction). The home is warmer and richer than outdoors (spec 01
## §2D): honey floor, rose rug, walnut furniture. Outdoors is muted. Solid tiles are drawn with a
## darker 1px border so walls and obstacles read at a glance. `door` (teal) and `object` (bright
## yellow) are shared by both maps. Interactable props each have their own solid tile id in one
## bright gold/amber "press E here" family (world-m1, D-034), so the art lane can swap a bowl, a
## basket, a bed, a leash hook and a sign separately. `object` stays for fixtures and generic use.
## Each entry: id (used by map legends), area (house / outside / shared, for documentation and
## tests), color (#rrggbb), solid (WorldGrid blocks it).
const TILES: Array[Dictionary] = [
	# House (warm).
	{"id": "floor", "area": "house", "color": "#d9a66c", "solid": false},
	{"id": "rug", "area": "house", "color": "#b8475c", "solid": false},
	{"id": "doormat", "area": "house", "color": "#a86f35", "solid": false},
	{"id": "wall", "area": "house", "color": "#3d2a22", "solid": true},
	{"id": "window", "area": "house", "color": "#9fd3e6", "solid": true},
	{"id": "furniture", "area": "house", "color": "#7b5236", "solid": true},
	{"id": "counter", "area": "house", "color": "#9a5b3c", "solid": true},
	{"id": "table", "area": "house", "color": "#a8804f", "solid": true},
	{"id": "couch", "area": "house", "color": "#6e3a6b", "solid": true},
	{"id": "houseplant", "area": "house", "color": "#3f8f3a", "solid": true},
	# Shared.
	{"id": "door", "area": "shared", "color": "#3fa7a9", "solid": false},
	{"id": "object", "area": "shared", "color": "#ffd23f", "solid": true},
	# Interactable props ("press E here": bright gold/amber, each distinct).
	{"id": "food_bowl", "area": "house", "color": "#ff9f1c", "solid": true},
	{"id": "toy_basket", "area": "house", "color": "#ffe14d", "solid": true},
	{"id": "pet_bed", "area": "house", "color": "#ffbe3d", "solid": true},
	{"id": "leash_hook", "area": "house", "color": "#e6a800", "solid": true},
	{"id": "sign", "area": "outside", "color": "#fff27a", "solid": true},
	# Outside (muted).
	{"id": "grass", "area": "outside", "color": "#6f9a5a", "solid": false},
	{"id": "sidewalk", "area": "outside", "color": "#b4b4aa", "solid": false},
	{"id": "road", "area": "outside", "color": "#56565e", "solid": false},
	{"id": "crosswalk", "area": "outside", "color": "#d4cc94", "solid": false},
	{"id": "path", "area": "outside", "color": "#b39b6c", "solid": false},
	{"id": "porch", "area": "outside", "color": "#9c7a5a", "solid": false},
	{"id": "house_wall", "area": "outside", "color": "#8e8294", "solid": true},
	{"id": "tree", "area": "outside", "color": "#2f5a34", "solid": true},
	{"id": "fence", "area": "outside", "color": "#e8e2d0", "solid": true},
	{"id": "bench", "area": "outside", "color": "#6b4a2e", "solid": true},
	{"id": "plants", "area": "outside", "color": "#c45f8f", "solid": true},
	{"id": "water", "area": "outside", "color": "#4f7f9e", "solid": true},
]


## Every tile id in atlas order.
static func tile_ids() -> Array[String]:
	var out: Array[String] = []
	for tile in TILES:
		out.append(tile["id"])
	return out


static func has_tile(id: String) -> bool:
	return _index_of(id) >= 0


## Atlas coords of tile `id` in the SOURCE_ID atlas, or NO_COORDS if the id is unknown.
static func atlas_coords(id: String) -> Vector2i:
	var i: int = _index_of(id)
	return Vector2i(i, 0) if i >= 0 else NO_COORDS


## The tile id at `coords` (the inverse of atlas_coords), or "" if there is no tile there.
static func tile_id_at(coords: Vector2i) -> String:
	if coords.y != 0 or coords.x < 0 or coords.x >= TILES.size():
		return ""
	return TILES[coords.x]["id"]


## True if tile `id` blocks movement. Unknown ids are not solid.
static func is_solid(id: String) -> bool:
	var i: int = _index_of(id)
	return i >= 0 and TILES[i]["solid"]


## The placeholder color of tile `id` (magenta for an unknown id).
static func color_of(id: String) -> Color:
	var i: int = _index_of(id)
	return Color.html(TILES[i]["color"]) if i >= 0 else Color.MAGENTA


## The atlas image: one TILE_SIZE square per tile in TILES order, filled with its color.
## Solid tiles get a 1px border in a darker shade of their color.
static func make_atlas_image() -> Image:
	var image: Image = Image.create(TILE_SIZE * TILES.size(), TILE_SIZE, false, Image.FORMAT_RGBA8)
	for i in TILES.size():
		var color: Color = Color.html(TILES[i]["color"])
		var rect := Rect2i(i * TILE_SIZE, 0, TILE_SIZE, TILE_SIZE)
		if TILES[i]["solid"]:
			image.fill_rect(rect, color.darkened(0.35))
			image.fill_rect(rect.grow(-1), color)
		else:
			image.fill_rect(rect, color)
	return image


## A new TileSet: TILE_SIZE tiles, one atlas source (SOURCE_ID) holding every tile, and a bool
## custom data layer "solid" set from TILES. Built fresh each call (cheap), so nothing is cached
## across scenes.
static func build() -> TileSet:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_custom_data_layer()
	tile_set.set_custom_data_layer_name(0, WorldGrid.SOLID_LAYER)
	tile_set.set_custom_data_layer_type(0, TYPE_BOOL)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(make_atlas_image())
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_source(source, SOURCE_ID)
	for i in TILES.size():
		var coords := Vector2i(i, 0)
		source.create_tile(coords)
		source.get_tile_data(coords, 0).set_custom_data(WorldGrid.SOLID_LAYER, TILES[i]["solid"])
	return tile_set


static func _index_of(id: String) -> int:
	for i in TILES.size():
		if TILES[i]["id"] == id:
			return i
	return -1
