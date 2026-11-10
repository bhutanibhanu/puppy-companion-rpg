## Resolves held movement keys to one direction: the most recently pressed key that is still
## held wins (DECISIONS D-021). Holding right then adding down walks down; releasing down walks
## right again. Opposite keys follow the same rule. Pure logic, no Input access, so it is
## testable headless. `player_controller.gd` feeds it from the move_* actions each frame.
## Reference it as `const DirectionInput := preload("res://scripts/core/direction_input.gd")` (D-017).
extends RefCounted

const WorldGrid := preload("res://scripts/core/world_grid.gd")

## Held directions, oldest press first.
var _held: Array[Vector2i] = []


## `dir` went down. A direction that is already held keeps its place (key repeat is not a new
## press). Non-unit directions are ignored.
func press(dir: Vector2i) -> void:
	if dir in WorldGrid.DIRECTIONS_4 and not dir in _held:
		_held.append(dir)


## `dir` went up. Releasing a direction that isn't held does nothing.
func release(dir: Vector2i) -> void:
	_held.erase(dir)


## press() if `held`, else release(). For polling: call it every frame for each direction.
func set_held(dir: Vector2i, held: bool) -> void:
	if held:
		press(dir)
	else:
		release(dir)


func clear() -> void:
	_held.clear()


## The direction to walk in, or Vector2i.ZERO if nothing is held.
func current() -> Vector2i:
	return _held.back() if not _held.is_empty() else Vector2i.ZERO
