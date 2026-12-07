## FirstSpawn (opening-flow T10, OQ-D22, R5): where the puppy stands when the game begins.
## The player's 16x32 picture covers the cell above their feet, so a puppy placed on
## `player_cell + UP` (where the puppy lane's own placement puts it, "behind" a player who faces
## down) cannot be seen. A pure rule, RefCounted, deterministic, no RNG: the puppy lane's code is not
## edited; the opening applies this with the public GridMover.place() after the first swap.
##
## Candidates, in order: three cells east, three west, two below, then one east, one west, one below.
## The first that is in bounds, not solid, not occupied by anyone else and not in `excluded` (door
## cells) wins. **Never the player's cell and never the cell above it**, whatever the facing, even
## when every other candidate is blocked (then NO_CELL).
## Reference it as `const FirstSpawn := preload("res://scripts/menus/first_spawn.gd")` (D-017).
extends RefCounted

const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NO_CELL: Vector2i = WorldGrid.NO_CELL
## Offsets from the player, in preference order. "Across the room" first (the first meeting walks to it),
## then close by. None is the player's cell or the cell above (UP).
const OFFSETS: Array[Vector2i] = [
	Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 2),
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1),
]


static func choose_cell(grid: WorldGrid, player_cell: Vector2i, excluded: Array[Vector2i], puppy: Object) -> Vector2i:
	for offset: Vector2i in OFFSETS:
		var cell: Vector2i = player_cell + offset
		if is_hidden_cell(cell, player_cell):
			continue
		if cell in excluded or grid.is_blocked(cell, puppy):
			continue
		return cell
	return NO_CELL


## True for the two cells the puppy must never start on: the player's own and the one above it.
static func is_hidden_cell(cell: Vector2i, player_cell: Vector2i) -> bool:
	return cell == player_cell or cell == player_cell + Vector2i.UP
