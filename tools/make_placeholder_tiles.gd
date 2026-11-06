## OPTIONAL headless tool (foundation T8, DECISIONS D-022): writes the placeholder tile atlas to a
## PNG as a reference for the art lane. The game never reads this PNG: world scenes build their
## TileSet at runtime from the same table (scripts/world/placeholder_tileset.gd), because an
## un-imported PNG can't be load()ed from a fresh clone.
##   godot --headless --path . -s tools/make_placeholder_tiles.gd [-- <output path>]
## Default output: res://assets/tiles/placeholder_tiles.png. One row of 16px tiles in
## PlaceholderTileset.TILES order (tile i at x = 16 * i). Re-run after changing the table: a test
## fails while the committed PNG is stale.
extends SceneTree

const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")

const DEFAULT_PATH: String = "res://assets/tiles/placeholder_tiles.png"


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = args[0] if not args.is_empty() else DEFAULT_PATH
	var err: Error = PlaceholderTileset.make_atlas_image().save_png(path)
	if err != OK:
		push_error("make_placeholder_tiles: could not write %s (error %d)" % [path, err])
	else:
		print("make_placeholder_tiles: wrote %d tiles to %s: %s" % [PlaceholderTileset.TILES.size(), path,
				", ".join(PlaceholderTileset.tile_ids())])
	quit(0 if err == OK else 1)
