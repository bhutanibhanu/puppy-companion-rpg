## Test double for tests/core/test_scene_router.gd (T15): a stand-in player whose setup() can be
## made to fail, to exercise SceneRouter.go_to's failed-setup path. Never used by the game.
extends Node2D

## While true, setup() refuses (returns false) like a player whose spawn cell is blocked.
var refuse: bool = true
var setup_calls: int = 0


func setup(_grid: RefCounted, _cell: Vector2i, _facing: Vector2i = Vector2i.DOWN) -> bool:
	setup_calls += 1
	return not refuse
