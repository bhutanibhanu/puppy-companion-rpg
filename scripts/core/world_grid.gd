## The one authority for grid cells, tile solidity, and actor occupancy (DECISIONS D-002, D-020).
## Movement is pure grid with no physics: an actor may enter a cell only if
## `is_blocked(cell, actor)` is false. A blocked mover only turns to face the cell. It never
## pushes or displaces the occupant (D-012, spec 03 §6), and since each cell holds at most one
## occupant, characters never overlap.
##
## Ownership: a RefCounted, NOT an autoload (D-004). Each world scene creates one WorldGrid when
## it loads and hands it to its movers, followers and interactables, which keep a reference.
## It goes away with the scene, so occupancy never leaks between scenes.
##
## Coordinates: cells are Vector2i, world positions are Vector2 in the world scene's local space
## (the TileMapLayer is expected at the scene origin, unscaled). Tiles are TILE_SIZE (16) px
## (D-006). cell_to_world() gives the cell center, and world_to_cell() floors, so negative
## positions map correctly (world x = -1 is cell x = -1).
##
## Solidity sources (combined: a cell is solid if either says so):
##  - a TileMapLayer whose TileSet has a bool custom data layer named "solid". A cell is solid
##    if its tile has `solid == true`. Empty cells are not solid (the floor may sit on another
##    layer, and walls are always drawn as tiles). Read live, so changing a tile at runtime
##    takes effect immediately.
##  - an injected set of solid cells (set_solid_cells), for tests and scripted blockers.
## Bounds: an explicit Rect2i of valid cells (from_tile_layer defaults to the layer's used rect).
## Cells outside the bounds are blocked.
##
## Occupancy: at most one actor (any Object, usually a Node) per cell. Actors are tracked by
## instance id, so the grid never keeps an actor alive. An actor freed without vacate() stops
## blocking at once, and its entry is cleaned up the next time its cell is looked at. (Passing an
## already-freed object to a method here is a GDScript type error at the call site, so movers
## vacate() before they are freed, e.g. in _exit_tree.)
## Deterministic: no RNG, no physics, no scene tree needed.
## Reference it as `const WorldGrid := preload("res://scripts/core/world_grid.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/core/world_grid.gd")

const TILE_SIZE: int = 16
## Name of the TileSet custom data layer (type bool) that marks solid tiles.
const SOLID_LAYER: String = "solid"
## Returned by get_cell() for an actor that isn't registered. Check has_actor() first.
const NO_CELL: Vector2i = Vector2i(-2147483648, -2147483648)
## neighbors4() order: up, down, left, right. Fixed, so callers that pick "the first free
## neighbor" are deterministic.
const DIRECTIONS_4: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var _bounds: Rect2i = Rect2i()
var _solid_cells: Dictionary[Vector2i, bool] = {}
var _layer: TileMapLayer = null  # not owned; the world scene frees it
var _cell_by_id: Dictionary[int, Vector2i] = {}  # actor instance id -> cell
var _id_by_cell: Dictionary[Vector2i, int] = {}  # cell -> actor instance id


func _init(bounds: Rect2i = Rect2i()) -> void:
	_bounds = bounds


## A grid with the given bounds and injected solid cells (no scene tree needed).
static func from_cells(bounds: Rect2i, solid_cells: Array[Vector2i] = []) -> Self:
	var grid: Self = new(bounds)
	grid.set_solid_cells(solid_cells)
	return grid


## A grid reading solidity from `layer`. With no explicit `bounds` (an empty Rect2i), the bounds
## are the layer's used rect at this moment. A layer without a bool "solid" custom data layer
## logs an error and contributes no solid cells.
static func from_tile_layer(layer: TileMapLayer, bounds: Rect2i = Rect2i()) -> Self:
	var grid: Self = new(bounds if bounds.has_area() else layer.get_used_rect())
	grid._set_layer(layer)
	return grid


func get_bounds() -> Rect2i:
	return _bounds


## Replaces the injected solid cells. Layer solidity is unaffected.
func set_solid_cells(cells: Array[Vector2i]) -> void:
	_solid_cells.clear()
	for cell in cells:
		_solid_cells[cell] = true


# --- Cell math ---------------------------------------------------------------------------------

## The world position of the center of `cell`.
static func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * TILE_SIZE + Vector2(TILE_SIZE, TILE_SIZE) * 0.5


## The cell containing world position `pos` (floored, so negatives work).
static func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE_SIZE), floori(pos.y / TILE_SIZE))


## The four orthogonal neighbors of `cell` in DIRECTIONS_4 order (up, down, left, right).
## Includes out-of-bounds and blocked cells; filter with is_blocked().
static func neighbors4(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir in DIRECTIONS_4:
		out.append(cell + dir)
	return out


## Grid steps between two cells moving only orthogonally.
static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Grid distance counting diagonal steps as one (king-move distance).
static func chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


# --- Solidity and blocking ---------------------------------------------------------------------

func in_bounds(cell: Vector2i) -> bool:
	return _bounds.has_point(cell)


## True if the injected set or the layer marks `cell` solid. Ignores bounds and occupancy.
func is_solid(cell: Vector2i) -> bool:
	if _solid_cells.has(cell):
		return true
	if _layer == null or not is_instance_valid(_layer):
		return false
	var data: TileData = _layer.get_cell_tile_data(cell)
	return data != null and data.get_custom_data(SOLID_LAYER) == true


## True if `cell` is out of bounds, solid, or occupied by an actor other than `ignore_actor`.
## Movers pass themselves as `ignore_actor`.
func is_blocked(cell: Vector2i, ignore_actor: Object = null) -> bool:
	if not in_bounds(cell) or is_solid(cell):
		return true
	var occupant_id: int = _occupant_id(cell)
	return occupant_id != 0 and occupant_id != _id_of(ignore_actor)


# --- Occupancy ---------------------------------------------------------------------------------

## Registers `actor` on `cell`. Returns false (and changes nothing) if the cell is blocked for it
## (out of bounds, solid, or held by another actor), or if the actor already occupies a different
## cell (warns: use move_occupant). Occupying the actor's own current cell is a no-op true.
func occupy(actor: Object, cell: Vector2i) -> bool:
	var id: int = _id_of(actor)
	if id == 0:
		push_warning("WorldGrid.occupy: actor is null or freed")
		return false
	if _cell_by_id.has(id):
		if _cell_by_id[id] == cell:
			return true
		push_warning("WorldGrid.occupy: %s already occupies %s; use move_occupant" % [actor, _cell_by_id[id]])
		return false
	if is_blocked(cell, actor):
		return false
	_cell_by_id[id] = cell
	_id_by_cell[cell] = id
	return true


## Removes `actor` from the grid. Returns false if it wasn't registered (or is null/freed).
func vacate(actor: Object) -> bool:
	var id: int = _id_of(actor)
	if id == 0 or not _cell_by_id.has(id):
		return false
	_id_by_cell.erase(_cell_by_id[id])
	_cell_by_id.erase(id)
	return true


## Moves a registered `actor` to `to`. Returns false (and changes nothing) if the actor isn't
## registered or `to` is blocked for it. Never displaces another occupant. On success the old cell
## is free immediately, so a follower can step into it right away (GridMover reserves the target
## with this before its tween starts). Moving onto the actor's current cell is a no-op true.
## `to` need not be adjacent: teleports (spawns, leash snaps) use this too.
func move_occupant(actor: Object, to: Vector2i) -> bool:
	var id: int = _id_of(actor)
	if id == 0 or not _cell_by_id.has(id):
		return false
	var from: Vector2i = _cell_by_id[id]
	if from == to:
		return true
	if is_blocked(to, actor):
		return false
	_id_by_cell.erase(from)
	_cell_by_id[id] = to
	_id_by_cell[to] = id
	return true


## Exchanges the cells of two registered actors in one operation, so at no point do both hold
## the same cell or does either cell stand empty (foundation T10, D-024: a leader passing its own
## follower). Returns false (and changes nothing) if either actor isn't registered or they are
## the same actor. Both cells were held by these two actors, so neither can be solid or out of
## bounds. Nobody else is displaced: the caller decides whether a swap is allowed (GridMover only
## swaps with its `swap_partner`).
func swap_occupants(a: Object, b: Object) -> bool:
	var id_a: int = _id_of(a)
	var id_b: int = _id_of(b)
	if id_a == 0 or id_b == 0 or id_a == id_b or not _cell_by_id.has(id_a) or not _cell_by_id.has(id_b):
		return false
	var cell_a: Vector2i = _cell_by_id[id_a]
	var cell_b: Vector2i = _cell_by_id[id_b]
	_cell_by_id[id_a] = cell_b
	_cell_by_id[id_b] = cell_a
	_id_by_cell[cell_a] = id_b
	_id_by_cell[cell_b] = id_a
	return true


## The actor on `cell`, or null if the cell is free (or its occupant was freed).
func get_occupant(cell: Vector2i) -> Object:
	var id: int = _occupant_id(cell)
	return instance_from_id(id) if id != 0 else null


func has_actor(actor: Object) -> bool:
	return _cell_by_id.has(_id_of(actor))


## The cell `actor` occupies, or NO_CELL (with a warning) if it isn't registered.
func get_cell(actor: Object) -> Vector2i:
	var id: int = _id_of(actor)
	if not _cell_by_id.has(id):
		push_warning("WorldGrid.get_cell: %s is not on the grid" % [actor])
		return NO_CELL
	return _cell_by_id[id]


# --- Internals ---------------------------------------------------------------------------------

func _set_layer(layer: TileMapLayer) -> void:
	_layer = layer
	var tile_set: TileSet = layer.tile_set
	if tile_set == null:
		push_error("WorldGrid: TileMapLayer %s has no TileSet; no tiles are solid" % [layer])
		_layer = null
		return
	var index: int = tile_set.get_custom_data_layer_by_name(SOLID_LAYER)
	if index < 0 or tile_set.get_custom_data_layer_type(index) != TYPE_BOOL:
		push_error("WorldGrid: TileSet of %s has no bool \"%s\" custom data layer; no tiles are solid"
				% [layer, SOLID_LAYER])
		_layer = null
		return
	if tile_set.tile_size != Vector2i(TILE_SIZE, TILE_SIZE):
		push_warning("WorldGrid: TileSet of %s has tile size %s, expected %d" % [layer, tile_set.tile_size, TILE_SIZE])


## Instance id of a live actor, or 0 for null or a freed object.
func _id_of(actor: Object) -> int:
	return actor.get_instance_id() if is_instance_valid(actor) else 0


## Instance id of the live occupant of `cell`, or 0. Drops the entry if its actor was freed.
func _occupant_id(cell: Vector2i) -> int:
	var id: int = _id_by_cell.get(cell, 0)
	if id != 0 and instance_from_id(id) == null:
		_id_by_cell.erase(cell)
		_cell_by_id.erase(id)
		return 0
	return id
