## HomeProps (home-actions T3): the visible props of the home sequences, all from existing art.
##
## Two cell swaps on the house's art layer (`Tiles/Art`, the child layer TileVariants builds):
##   - the food bowl, `food_bowl` (empty) <-> `food_bowl_full`;
##   - the leash hook, `leash_hook` (leash hanging) <-> `leash_hook_empty` (leash taken).
## Both pieces serve the same logical ids as the ones they replace, and the logical `Tiles` layer (and so the grid)
## is never touched, so solidity at both cells is identical before and after. Without the art layer (art not
## imported, or a world without it) every setter returns false and changes nothing.
##
## And two loose sprites, the ball and the bone (existing draft PNGs, nearest filter, no scale or rotation), placed
## under the world's `Actors`. They move one cell at a time, only onto free cells (in bounds, not solid, not occupied),
## glide over STEP_S seconds driven by tick(dt) (so a paused tree freezes them), and are freed by free_sprites(),
## settle(), clear(), a different world being bound, and by the world itself leaving the tree.
##
## State comes back by outcome (`settle`): an uncommitted run restores the snapshot it took, a committed one shows
## the saved game's state (`apply_from_flags`: the hook is empty exactly while `day1.has_leash` is Bool true, the
## bowl is empty), and the ball and bone are always freed. `apply_from_flags` is idempotent.
##
## It reads flags through the object it is given (`get_flag(id, default)`), never GameState directly, and writes none.
## Reference it as `const HomeProps := preload("res://scripts/menus/home_props.gd")` (D-017).
extends RefCounted

const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const BOWL_MARKER: String = "object:food_bowl"
const HOOK_MARKER: String = "object:leash"
const PIECE_BOWL_EMPTY: String = "food_bowl"
const PIECE_BOWL_FULL: String = "food_bowl_full"
const PIECE_HOOK_HANGING: String = "leash_hook"
const PIECE_HOOK_EMPTY: String = "leash_hook_empty"
const HAS_LEASH_FLAG: String = "day1.has_leash"

const KIND_BALL: String = "ball"
const KIND_BONE: String = "bone"
const SPRITE_FILES: Dictionary = {
	"ball": "res://assets/props/prop_draft_ball.png",
	"bone": "res://assets/props/prop_draft_bone.png",
}
## Seconds a sprite takes to glide one cell.
const STEP_S: float = 0.12
## Seconds of one side of a tug nudge (a count is two sides, the same 0.3 s as a bob of the puppy).
const NUDGE_HALF_S: float = 0.15
## The sprite's centre sits this many pixels below its cell's centre (it lies on the floor).
const FLOOR_OFFSET: Vector2 = Vector2(0.0, 3.0)

var _world: Node = null
var _art: TileMapLayer = null
var _actors: Node2D = null
var _bowl_cell: Vector2i = Vector2i(-1, -1)
var _hook_cell: Vector2i = Vector2i(-1, -1)
var _sprites: Dictionary = {}  # kind -> Sprite2D
var _cells: Dictionary = {}  # kind -> Vector2i (the cell it is on or gliding to)
var _glide: Dictionary = {}  # kind -> {"from": Vector2, "to": Vector2, "t": float}
var _nudge: Dictionary = {}  # kind -> {"t": float, "total": float}


# --- Binding -----------------------------------------------------------------------------------

## Binds the house `world` (a WorldMap: get_tile_layer(), get_marker_cells(name), an `Actors` child, a grid). Frees the
## sprites of a previously bound, different world. Returns true when the props can be swapped (art layer and both
## marker cells found); the sprites need only the world's `Actors`.
func bind(world: Node) -> bool:
	if world != _world:
		free_sprites()
	_world = world
	_art = null
	_actors = null
	_bowl_cell = Vector2i(-1, -1)
	_hook_cell = Vector2i(-1, -1)
	if not is_instance_valid(world):
		_world = null
		return false
	_actors = world.get_node_or_null("Actors") as Node2D
	if not world.has_method("get_tile_layer") or not world.has_method("get_marker_cells"):
		return false
	var layer := world.call("get_tile_layer") as TileMapLayer
	if layer == null:
		return false
	_art = layer.get_node_or_null(TileVariants.ART_NAME) as TileMapLayer
	var bowls: Array = world.call("get_marker_cells", BOWL_MARKER)
	var hooks: Array = world.call("get_marker_cells", HOOK_MARKER)
	if _art == null or _art.tile_set == null or bowls.is_empty() or hooks.is_empty():
		_art = null
		return false
	_bowl_cell = bowls[0]
	_hook_cell = hooks[0]
	return true


## True while a world is bound and still alive and its art layer is usable.
func is_bound() -> bool:
	return _art != null and is_instance_valid(_art) and is_instance_valid(_world)


func get_bowl_cell() -> Vector2i:
	return _bowl_cell


func get_hook_cell() -> Vector2i:
	return _hook_cell


# --- Cell swaps --------------------------------------------------------------------------------

## Shows the bowl full or empty. False (nothing changed) when not bound.
func set_bowl_full(full: bool) -> bool:
	return _set_piece(_bowl_cell, PIECE_BOWL_FULL if full else PIECE_BOWL_EMPTY)


## Shows the hook with the leash taken (true) or hanging (false). False (nothing changed) when not bound.
func set_hook_taken(taken: bool) -> bool:
	return _set_piece(_hook_cell, PIECE_HOOK_EMPTY if taken else PIECE_HOOK_HANGING)


func is_bowl_full() -> bool:
	return _shows(_bowl_cell, PIECE_BOWL_FULL)


func is_hook_taken() -> bool:
	return _shows(_hook_cell, PIECE_HOOK_EMPTY)


func _set_piece(cell: Vector2i, piece: String) -> bool:
	if not is_bound():
		return false
	var ref: Dictionary = ArtTileset.tile_ref(piece)
	if ref.is_empty():
		return false
	_art.set_cell(cell, ref["source"], ref["coords"])
	return true


func _shows(cell: Vector2i, piece: String) -> bool:
	if not is_bound():
		return false
	var ref: Dictionary = ArtTileset.tile_ref(piece)
	return not ref.is_empty() and _art.get_cell_source_id(cell) == ref["source"] and _art.get_cell_atlas_coords(cell) == ref["coords"]


## What the two cells show now: {"bowl_full": bool, "hook_taken": bool}. Empty-looking when not bound.
func snapshot() -> Dictionary:
	return {"bowl_full": is_bowl_full(), "hook_taken": is_hook_taken()}


## Puts the cells back to exactly `snap` (from snapshot()). False when not bound or `snap` is not a snapshot.
func restore(snap: Dictionary) -> bool:
	if not is_bound() or not snap.get("bowl_full") is bool or not snap.get("hook_taken") is bool:
		return false
	set_bowl_full(snap["bowl_full"])
	set_hook_taken(snap["hook_taken"])
	return true


## The saved game's picture: hook empty exactly while `day1.has_leash` is Bool true, bowl empty. `state` needs
## get_flag(id, default). Idempotent. False when not bound.
func apply_from_flags(state: Object) -> bool:
	if not is_bound():
		return false
	var taken: bool = false
	if state != null and state.has_method("get_flag"):
		var value: Variant = state.call("get_flag", HAS_LEASH_FLAG, false)
		taken = value is bool and value
	set_bowl_full(false)
	set_hook_taken(taken)
	return true


## Ends a run by outcome: the ball and bone are always freed; an uncommitted run restores `snap`, a committed one
## shows the saved game's picture (`state`).
func settle(snap: Dictionary, committed: bool, state: Object) -> void:
	free_sprites()
	if committed:
		apply_from_flags(state)
	else:
		restore(snap)


# --- Ball and bone -----------------------------------------------------------------------------

## Puts the `kind` ("ball" or "bone") sprite on `cell` (replacing one already out). False, nothing changed, for an
## unknown kind, no `Actors`, a missing texture or a cell that is not free.
func show_sprite(kind: String, cell: Vector2i) -> bool:
	if not SPRITE_FILES.has(kind) or not _can_draw() or not _is_free(cell):
		return false
	var texture := load(SPRITE_FILES[kind]) as Texture2D
	if texture == null:
		return false
	_free_sprite(kind)
	var sprite := Sprite2D.new()
	sprite.name = "Home" + kind.capitalize()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = _spot(cell)
	_actors.add_child(sprite)
	_sprites[kind] = sprite
	_cells[kind] = cell
	return true


## Moves the `kind` sprite to the ADJACENT free `cell` (one glide of STEP_S). False, nothing changed, when it is not
## out, the cell is not adjacent or not free, or it is still gliding.
func move_sprite(kind: String, cell: Vector2i) -> bool:
	if not has_sprite(kind) or _glide.has(kind) or not _is_free(cell):
		return false
	if WorldGrid.manhattan(_cells[kind], cell) != 1:
		return false
	var sprite: Sprite2D = _sprites[kind]
	_glide[kind] = {"from": sprite.position, "to": _spot(cell), "t": 0.0}
	_cells[kind] = cell
	return true


## Nudges the `kind` sprite one pixel side to side `count` times (1 to 6; the sprite's `offset`, so its cell and position do not change). False, nothing
## started, when it is not out or is gliding. Ends by itself and puts the offset back (`is_nudging`).
func nudge_sprite(kind: String, count: int) -> bool:
	if not has_sprite(kind) or _glide.has(kind):
		return false
	_nudge[kind] = {"t": 0.0, "total": float(clampi(count, 1, 6)) * 2.0 * NUDGE_HALF_S}
	return true


func is_nudging(kind: String) -> bool:
	return has_sprite(kind) and _nudge.has(kind)


## Advances every glide and nudge by `dt` seconds (the owner calls it from its own tick, so a paused tree freezes them).
func tick(dt: float) -> void:
	for kind: String in _nudge.keys():
		var shown: Variant = _sprites.get(kind)
		if not is_instance_valid(shown):
			_forget(kind)
			continue
		var n: Dictionary = _nudge[kind]
		n["t"] = float(n["t"]) + maxf(dt, 0.0)
		if float(n["t"]) >= float(n["total"]):
			(shown as Sprite2D).offset = Vector2.ZERO
			_nudge.erase(kind)
		else:
			(shown as Sprite2D).offset = Vector2(1.0 if int(float(n["t"]) / NUDGE_HALF_S) % 2 == 0 else -1.0, 0.0)
	for kind: String in _glide.keys():
		var sprite: Variant = _sprites.get(kind)
		if not is_instance_valid(sprite):
			_forget(kind)
			continue
		var g: Dictionary = _glide[kind]
		g["t"] = minf(float(g["t"]) + maxf(dt, 0.0), STEP_S)
		(sprite as Sprite2D).position = (g["from"] as Vector2).lerp(g["to"], float(g["t"]) / STEP_S)
		if float(g["t"]) >= STEP_S:
			_glide.erase(kind)


## True while the `kind` sprite exists in the tree.
func has_sprite(kind: String) -> bool:
	var sprite: Variant = _sprites.get(kind)
	if sprite == null:
		return false
	if not is_instance_valid(sprite) or not (sprite as Node).is_inside_tree():
		_forget(kind)
		return false
	return true


func is_gliding(kind: String) -> bool:
	return has_sprite(kind) and _glide.has(kind)


## The cell the sprite is on (or gliding to); (-1, -1) when it is not out.
func get_sprite_cell(kind: String) -> Vector2i:
	return _cells[kind] if has_sprite(kind) else Vector2i(-1, -1)


func get_sprite(kind: String) -> Sprite2D:
	return _sprites[kind] if has_sprite(kind) else null


## Frees one sprite (a no-op when it is not out).
func free_sprite(kind: String) -> void:
	_free_sprite(kind)


## Frees the ball and the bone.
func free_sprites() -> void:
	for kind: String in _sprites.keys():
		_free_sprite(kind)


## Frees the sprites and forgets the world.
func clear() -> void:
	free_sprites()
	_world = null
	_art = null
	_actors = null


func _free_sprite(kind: String) -> void:
	var sprite: Variant = _sprites.get(kind)
	_forget(kind)
	if is_instance_valid(sprite):
		var node: Sprite2D = sprite
		if node.is_inside_tree():
			node.get_parent().remove_child(node)
		node.free()


func _forget(kind: String) -> void:
	_sprites.erase(kind)
	_cells.erase(kind)
	_glide.erase(kind)
	_nudge.erase(kind)


func _can_draw() -> bool:
	return _actors != null and is_instance_valid(_actors) and _actors.is_inside_tree() and _grid() != null


func _grid() -> WorldGrid:
	if is_instance_valid(_world) and _world.has_method("get_grid"):
		return _world.call("get_grid") as WorldGrid
	return null


func _is_free(cell: Vector2i) -> bool:
	var grid: WorldGrid = _grid()
	return grid != null and grid.in_bounds(cell) and not grid.is_blocked(cell)


func _spot(cell: Vector2i) -> Vector2:
	return WorldGrid.cell_to_world(cell) + FLOOR_OFFSET
