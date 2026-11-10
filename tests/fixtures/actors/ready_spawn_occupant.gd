## Test fixture: claims the world's start spawn when this node enters the tree.
extends Node2D

const WorldGrid := preload("res://scripts/core/world_grid.gd")


func _ready() -> void:
	var world: Node = get_parent()
	var cell: Vector2i = world.call("get_marker_cell", "spawn:start")
	var grid: WorldGrid = world.call("get_grid")
	grid.occupy(self, cell)
