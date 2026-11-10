## A hand-designed tile map stored as data: a legend + rows of characters (foundation T8,
## DECISIONS D-022). Parses and validates the map, answers tile/solidity/marker queries without a
## scene tree, and fills a TileMapLayer with the placeholder tiles.
##
## File format (JSON, e.g. data/maps/house.json; top-level keys starting with "_" are comments):
##   {
##     "legend": { "<one char>": {"tile": "<tile id>", "marker": "<optional marker name>"}, ... },
##     "rows":   [ "#####", "#.S.#", ... ]
##   }
## Every row is one string, so the layout stays readable in diffs. Cell (x, y) is column x of
## row y, with (0, 0) top-left. Tile ids are the ones in placeholder_tileset.gd (TILES).
## A marker names what a cell is for: `spawn:<id>`, `door:<id>`, `object:<id>`, `area:<id>`.
## Several cells (and several legend chars) may share one marker name, e.g. every cell of an
## encounter area. Marker and char cell lists are in row-major order (top to bottom, then left
## to right), so `get_marker_cells(name)[0]` is deterministic.
##
## Validation: an object with a "legend" object and a non-empty "rows" array of strings, legend
## keys of exactly one character, each legend entry an object with a known "tile" id and an
## optional non-empty string "marker", rows all the same length, and every row character in the
## legend. Each violation is push_error'ed and kept in get_errors(), naming the map and the
## row/col (or legend char). A cell whose character is invalid gets no tile (empty, not solid).
## Reference it as `const AsciiMap := preload("res://scripts/world/ascii_map.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/world/ascii_map.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

## Returned by get_marker_cell() when the marker has no cells.
const NO_CELL: Vector2i = WorldGrid.NO_CELL

## Where the map came from (its path), used in error messages.
var source_name: String = ""

var _rows: PackedStringArray = []
var _width: int = 0
var _tile_by_char: Dictionary[String, String] = {}
var _marker_by_char: Dictionary[String, String] = {}
var _cells_by_char: Dictionary[String, Array] = {}  # char -> Array[Vector2i], row-major
var _cells_by_marker: Dictionary[String, Array] = {}  # marker name -> Array[Vector2i], row-major
var _errors: PackedStringArray = []


## Loads and validates the map JSON at `path`. Never fails: problems end up in get_errors().
static func load_file(path: String) -> Self:
	if not FileAccess.file_exists(path):
		var missing: Self = new()
		missing.source_name = path
		missing._error("file not found")
		return missing
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		var broken: Self = new()
		broken.source_name = path
		broken._error("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return broken
	return from_data(json.data, path)


## Builds and validates a map from already-parsed data (the JSON object described above).
static func from_data(data: Variant, name: String = "<data>") -> Self:
	var map: Self = new()
	map.source_name = name
	map._parse(data)
	return map


## Every validation message, in order. Empty when the map is valid.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func is_valid() -> bool:
	return _errors.is_empty()


## Width x height in cells.
func get_size() -> Vector2i:
	return Vector2i(_width, _rows.size())


## The map's cells as a rect from (0, 0). This is the WorldGrid bounds (cells outside it block).
func get_rect() -> Rect2i:
	return Rect2i(Vector2i.ZERO, get_size())


## The map rows as written in the file.
func get_rows() -> PackedStringArray:
	return _rows.duplicate()


func has_cell(cell: Vector2i) -> bool:
	return get_rect().has_point(cell) and cell.x < _rows[cell.y].length()


## The legend character at `cell`, or "" outside the map.
func get_char(cell: Vector2i) -> String:
	return _rows[cell.y][cell.x] if has_cell(cell) else ""


## The tile id at `cell`, or "" outside the map or for a character missing from the legend.
func get_tile_id(cell: Vector2i) -> String:
	return _tile_by_char.get(get_char(cell), "")


## True if the tile at `cell` is solid (per placeholder_tileset.gd). False outside the map.
func is_solid(cell: Vector2i) -> bool:
	return PlaceholderTileset.is_solid(get_tile_id(cell))


## True if `cell` is inside the map and holds a known, non-solid tile.
func is_walkable(cell: Vector2i) -> bool:
	var tile: String = get_tile_id(cell)
	return not tile.is_empty() and not PlaceholderTileset.is_solid(tile)


## The legend: char -> {"tile": id} or {"tile": id, "marker": name} (valid entries only).
func get_legend() -> Dictionary:
	var out: Dictionary = {}
	for ch: String in _tile_by_char:
		out[ch] = {"tile": _tile_by_char[ch]}
		if _marker_by_char.has(ch):
			out[ch]["marker"] = _marker_by_char[ch]
	return out


## Cells holding character `ch`, row-major. Empty if none.
func get_cells_by_char(ch: String) -> Array[Vector2i]:
	return _typed(_cells_by_char.get(ch, []))


## Cells marked `name`, row-major. Empty if none.
func get_marker_cells(name: String) -> Array[Vector2i]:
	return _typed(_cells_by_marker.get(name, []))


## The first (row-major) cell marked `name`, or NO_CELL with a warning if there is none.
## Convenient for single-cell markers such as spawns and doors.
func get_marker_cell(name: String) -> Vector2i:
	var cells: Array = _cells_by_marker.get(name, [])
	if cells.is_empty():
		push_warning("AsciiMap %s: no cell is marked \"%s\"" % [source_name, name])
		return NO_CELL
	return cells[0]


func has_marker(name: String) -> bool:
	return _cells_by_marker.has(name)


## All markers: name -> Array[Vector2i] (row-major). A copy, so callers can't change the map.
func get_markers() -> Dictionary:
	var out: Dictionary = {}
	for name: String in _cells_by_marker:
		out[name] = get_marker_cells(name)
	return out


## Clears `layer` and sets every map cell to its placeholder tile (source SOURCE_ID, atlas coords
## from PlaceholderTileset.atlas_coords). A layer without a TileSet gets a new placeholder one.
## Cells with an invalid character stay empty.
func apply_to(layer: TileMapLayer) -> void:
	if layer.tile_set == null:
		layer.tile_set = PlaceholderTileset.build()
	layer.clear()
	for y in _rows.size():
		for x in _rows[y].length():
			var tile: String = _tile_by_char.get(_rows[y][x], "")
			if not tile.is_empty():
				layer.set_cell(Vector2i(x, y), PlaceholderTileset.SOURCE_ID, PlaceholderTileset.atlas_coords(tile))


# --- Parsing -----------------------------------------------------------------------------------

func _parse(data: Variant) -> void:
	if not data is Dictionary:
		_error("the map is not a JSON object")
		return
	var legend: Variant = data.get("legend")
	var rows: Variant = data.get("rows")
	if not legend is Dictionary:
		_error("missing \"legend\" object")
	else:
		_parse_legend(legend)
	if not rows is Array or rows.is_empty():
		_error("missing or empty \"rows\" array")
		return
	for y in rows.size():
		if not rows[y] is String:
			_error("row %d is not a string" % y)
			_rows.append("")
		else:
			_rows.append(rows[y])
	_width = _rows[0].length()
	for y in _rows.size():
		var row: String = _rows[y]
		if row.length() != _width:
			_error("row %d has %d columns, expected %d (rows must be rectangular)" % [y, row.length(), _width])
		for x in row.length():
			var ch: String = row[x]
			if not _tile_by_char.has(ch):
				_error("row %d col %d: character \"%s\" is not in the legend" % [y, x, ch])
				continue
			var cell := Vector2i(x, y)
			_append(_cells_by_char, ch, cell)
			if _marker_by_char.has(ch):
				_append(_cells_by_marker, _marker_by_char[ch], cell)


func _parse_legend(legend: Dictionary) -> void:
	for key: Variant in legend:
		var ch: String = str(key)
		var entry: Variant = legend[key]
		if ch.length() != 1:
			_error("legend key \"%s\" must be exactly one character" % ch)
			continue
		if not entry is Dictionary:
			_error("legend \"%s\": entry is not an object" % ch)
			continue
		var tile: Variant = entry.get("tile")
		if not tile is String or not PlaceholderTileset.has_tile(tile):
			_error("legend \"%s\": unknown tile id %s (known: %s)" % [ch, JSON.stringify(tile),
					", ".join(PlaceholderTileset.tile_ids())])
			continue
		var marker: Variant = entry.get("marker")
		if marker != null and (not marker is String or marker.is_empty()):
			_error("legend \"%s\": marker must be a non-empty string" % ch)
			continue
		_tile_by_char[ch] = tile
		if marker != null:
			_marker_by_char[ch] = marker


static func _append(by_key: Dictionary, key: String, cell: Vector2i) -> void:
	if not by_key.has(key):
		by_key[key] = []
	by_key[key].append(cell)


static func _typed(cells: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(cells)
	return out


func _error(problem: String) -> void:
	var message: String = "AsciiMap %s: %s" % [source_name, problem]
	_errors.append(message)
	push_error(message)
