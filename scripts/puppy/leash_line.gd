## The outdoor leash line (puppy-m2 T15, design.md §4.9, owner decision PD-4 Option A). A code-built
## Node2D child of the player's puppy (DogController builds it in _ready, no .tscn edit), named
## `LeashLine`. It draws ONE thin dark line from the puppy's body centre (local (0, 0)) to the
## player's actor, converted into the puppy's local space, and redraws it every frame while visible.
##
## It decides nothing and moves nothing. Whether it shows, and where the player is, both come from
## its parent (`is_leash_line_visible()` and `get_leash_anchor()` on DogController):
##  - visible only while the leash is attached (Leash.is_attached), the puppy is the player's, is
##    placed on a grid, the router's scene is outdoors, `leash_line_enabled` is on, and a player
##    endpoint exists. A HELD puppy keeps the line (the endpoint never comes from follow.get_leader()).
##  - hidden: `visible = false`, no redraw, no work beyond that one check per frame.
##
## It has no collision, no grid presence and no input. It never touches facing, Body, PoseCue,
## occupancy, the trail or any stat: following is unchanged (the leash adds a line, not a rule).
## art may restyle it, or switch it off with `leash_line_enabled = false` on the dog (do not set its
## `visible` yourself: the dog drives it).
extends Node2D

const Self := preload("res://scripts/puppy/leash_line.gd")

## The node's name, a published interface (docs/lanes/puppy.md).
const NODE_NAME: String = "LeashLine"
## A thin dark line (graybox): 1 px wide.
const COLOR: Color = Color(0.18, 0.12, 0.08, 0.9)
const WIDTH: float = 1.0

var _end: Vector2 = Vector2.ZERO


func _ready() -> void:
	visible = false


func _process(_delta: float) -> void:
	refresh()


## Re-reads the parent dog: hides the line, or shows it with its endpoint in this node's local space
## and queues a redraw. Safe with no parent or a parent that is not a dog (the line stays hidden).
func refresh() -> void:
	var dog: Node = get_parent()
	if dog == null or not dog.has_method("is_leash_line_visible") or not dog.call("is_leash_line_visible"):
		if visible:
			visible = false
		return
	var anchor: Node2D = dog.call("get_leash_anchor") as Node2D
	if anchor == null or not anchor.is_inside_tree() or not is_inside_tree():
		if visible:
			visible = false
		return
	_end = to_local(anchor.global_position)
	visible = true
	queue_redraw()


## Where the line ends, in this node's local space (the player's position as of the last refresh).
func get_end() -> Vector2:
	return _end


func _draw() -> void:
	draw_line(Vector2.ZERO, _end, COLOR, WIDTH)
