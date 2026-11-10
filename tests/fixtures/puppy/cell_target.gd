## Test fixture (puppy-m1 T6, tests/puppy/test_dog_reactions.gd): an Interactable-like
## interaction target. get_cells() returns `cells_out`. Never used by the game.
extends Node

var cells_out: Array[Vector2i] = []


func get_cells() -> Array[Vector2i]:
	return cells_out
