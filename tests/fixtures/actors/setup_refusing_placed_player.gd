## Test fixture: a real player mover whose next setup can refuse placement.
extends "res://scripts/core/player_controller.gd"

var refuse: bool = false
var setup_calls: int = 0


func setup(grid: WorldGrid, cell: Vector2i, facing: Vector2i = Vector2i.DOWN) -> bool:
	setup_calls += 1
	if refuse:
		return false
	return super.setup(grid, cell, facing)
