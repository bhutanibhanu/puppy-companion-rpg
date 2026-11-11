## npc-m1 T6 test fixture: occupies its world's spawn:test cell when it enters the tree, so a
## SceneRouter.go_to into that world fails the player's setup and rolls back (the content bug
## OQ-D13 is about). Pattern: tests/fixtures/actors/ready_spawn_occupant.gd.
extends Node2D

const WorldGrid := preload("res://scripts/core/world_grid.gd")


func _ready() -> void:
	var world: Node = get_parent()
	var cell: Vector2i = world.call("get_marker_cell", "spawn:test")
	var grid: WorldGrid = world.call("get_grid")
	grid.occupy(self, cell)
