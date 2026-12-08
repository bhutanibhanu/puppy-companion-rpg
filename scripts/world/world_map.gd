## Root script of a graybox world scene (scenes/world/house.tscn, neighborhood.tscn; foundation
## T8, DECISIONS D-020, D-022). Loads the scene's ASCII map, gives the `Tiles` TileMapLayer the
## runtime placeholder TileSet, fills it, and creates the scene's one WorldGrid over the full map
## rect, reading tile solidity live from that layer.
##
## Scene layout: `Tiles` (TileMapLayer at the origin, unscaled, as WorldGrid expects) and `Actors`
## (Node2D at the origin, y-sorted). Actors (player, puppy, NPCs) go under `Actors`. It sits at
## the origin unscaled, so an actor's `position` there is the world-root-local space that
## WorldGrid.cell_to_world() returns (D-021).
## Built in _ready, or earlier on first use of a getter, so a caller (SceneRouter, tests) can
## resolve spawns before adding the scene to the tree.
## No player, router, doors, camera or interactables here: those plug in on top (T9-T11).
extends Node2D

const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")

## The id SceneRouter knows this scene by (e.g. "house").
@export var scene_id: String = ""
## The ASCII map JSON this scene is built from.
@export_file("*.json") var map_path: String = ""

var _map: AsciiMap = null
var _grid: WorldGrid = null


func _ready() -> void:
	_ensure_built()


## The scene's WorldGrid (bounds = get_map_rect()). Hand it to movers, followers, interactables.
func get_grid() -> WorldGrid:
	_ensure_built()
	return _grid


## The parsed map (tile ids, solidity and markers by cell, without the scene tree).
func get_map() -> AsciiMap:
	_ensure_built()
	return _map


## All markers: name -> Array[Vector2i] in row-major order (see ascii_map.gd).
func get_markers() -> Dictionary:
	return get_map().get_markers()


## Cells marked `name` (e.g. "spawn:start", "door:front", "area:encounter"), row-major.
func get_marker_cells(name: String) -> Array[Vector2i]:
	return get_map().get_marker_cells(name)


## The first cell marked `name`, or WorldGrid.NO_CELL (with a warning).
func get_marker_cell(name: String) -> Vector2i:
	return get_map().get_marker_cell(name)


## The map in cells, from (0, 0). Equal to the grid bounds.
func get_map_rect() -> Rect2i:
	return get_map().get_rect()


## The map in pixels, in this scene's local space (for camera limits).
func get_map_pixel_rect() -> Rect2:
	var rect: Rect2i = get_map_rect()
	return Rect2(Vector2(rect.position * WorldGrid.TILE_SIZE), Vector2(rect.size * WorldGrid.TILE_SIZE))


func get_tile_layer() -> TileMapLayer:
	return get_node("Tiles") as TileMapLayer


func _ensure_built() -> void:
	if _map != null:
		return
	_map = AsciiMap.load_file(map_path)
	var layer: TileMapLayer = get_tile_layer()
	layer.tile_set = PlaceholderTileset.build()
	_map.apply_to(layer)
	TileVariants.apply(layer, _map)  # art-pass-1 T8 (D-061): art tiles when imported, else the placeholders stay
	_grid = WorldGrid.from_tile_layer(layer, _map.get_rect())
