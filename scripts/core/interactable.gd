## Something the player can face and press `interact` (E) on (foundation T11, DECISIONS D-025).
## A `Node`. Put it in a world scene (it finds its world as its nearest world_map ancestor) or
## as a child of an actor (an NPC) with `follow_owner_cell = true`.
##
## Cells (get_cells(), always live), first rule that applies:
##  1. `follow_owner_cell`: the parent actor's current grid cell, from its `GridMover` child
##     (its `cell`, which is the step target while it is mid-step) or else the world grid's
##     occupancy of the parent. No cell when the parent isn't on a grid. Facing an NPC after it
##     has moved targets it at its new cell.
##  2. `marker`: the world's map marker cells (e.g. "object:food_bowl", D-022).
##  3. `cells`: explicit cells.
##
## Flow: the player controller (who owns input, D-021) calls find_at(world, facing cell) on an
## `interact` press and emits `Events.interaction_requested(target)`. When the target is this
## node, interact() plays the placeholder `lines` through the UI facade:
## `UI.play_dialogue(dialogue_id, speaker, lines, interaction_id, self)`. That call is the
## dialogue-lane seam: when `dialogue_id` is set and the dialogue lane has registered a handler
## with `UI.set_dialogue_handler()`, the handler runs the dialogue for that id instead, so
## callers and scenes don't change when real dialogue data arrives (see ui.gd).
## A request that arrives while this interactable's dialogue is still running is ignored.
##
## Doors are not Interactables (they handle their own requests, T9), but find_at() also returns
## an interact-trigger door (group `doors`) on the cell, so "face + E" works the same for both.
## `ui` is the UI facade to talk to, injectable for tests; it falls back to the `UI` autoload.
## Reference it as `const Interactable := preload("res://scripts/core/interactable.gd")` (D-017).
extends Node

const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const GROUP: StringName = &"interactables"
const DOOR_GROUP: StringName = &"doors"

## Stable id of this interaction (e.g. "house.food_bowl"). Used as the dialogue id when
## `dialogue_id` is empty.
@export var interaction_id: String = ""
## Optional id of real dialogue the dialogue lane owns. Empty = placeholder `lines` only.
@export var dialogue_id: String = ""
## Placeholder speaker name shown on the panel.
@export var speaker: String = ""
## Placeholder lines, shown one per panel.
@export var lines: PackedStringArray = PackedStringArray()
## A map marker name whose cells are this interactable's cells (rule 2 in the header).
@export var marker: String = ""
## Explicit cells (rule 3 in the header).
@export var cells: Array[Vector2i] = []
## Take the cell from the parent actor (rule 1 in the header).
@export var follow_owner_cell: bool = false

## The UI facade (see the header). null = the `UI` autoload.
var ui: Node = null

var _busy: bool = false


func _enter_tree() -> void:
	add_to_group(GROUP)
	if not Events.interaction_requested.is_connected(_on_interaction_requested):
		Events.interaction_requested.connect(_on_interaction_requested)


func _exit_tree() -> void:
	if Events.interaction_requested.is_connected(_on_interaction_requested):
		Events.interaction_requested.disconnect(_on_interaction_requested)


## This interactable's cells now (see the header for the rules). A copy.
func get_cells() -> Array[Vector2i]:
	if follow_owner_cell:
		return _owner_cells()
	if not marker.is_empty():
		var world: Node = world_of(self)
		if world == null:
			return []
		var found: Array[Vector2i] = world.call("get_marker_cells", marker)
		return found.duplicate()
	return cells.duplicate()


func has_cell(cell: Vector2i) -> bool:
	return cell in get_cells()


## The id the UI reports in dialogue_started/ended: dialogue_id, or interaction_id if unset.
func get_dialogue_key() -> String:
	return dialogue_id if not dialogue_id.is_empty() else interaction_id


## True while this interactable's dialogue runs (requests are ignored meanwhile).
func is_busy() -> bool:
	return _busy


## Plays this interactable's dialogue through the UI facade. A coroutine; returns when it ends.
func interact() -> void:
	if _busy:
		return
	_busy = true
	await _ui().call("play_dialogue", dialogue_id, speaker, lines, interaction_id, self)
	_busy = false


## The world scene `node` belongs to: its nearest ancestor (or itself) that is a world_map root
## (has get_grid() and get_marker_cells()). null if none.
static func world_of(node: Node) -> Node:
	var n: Node = node
	while n != null:
		if n.has_method("get_grid") and n.has_method("get_marker_cells"):
			return n
		n = n.get_parent()
	return null


## The Interactable, or else the interact-trigger door, on `cell` inside `world` (nodes outside
## `world` are ignored). Deterministic: Interactables first, then doors, each in tree order.
## null when nothing is there or `world` is null.
static func find_at(world: Node, cell: Vector2i) -> Node:
	if world == null or not world.is_inside_tree():
		return null
	var tree: SceneTree = world.get_tree()
	for node: Node in tree.get_nodes_in_group(GROUP):
		if world.is_ancestor_of(node) and node.has_method("has_cell") and node.call("has_cell", cell):
			return node
	for node: Node in tree.get_nodes_in_group(DOOR_GROUP):
		if world.is_ancestor_of(node) and node.has_method("is_interact_trigger") \
				and node.call("is_interact_trigger") and cell in (node.get("cells") as Array):
			return node
	return null


func _owner_cells() -> Array[Vector2i]:
	var actor: Node = get_parent()
	if actor == null:
		return []
	var mover: GridMover = actor.get_node_or_null("GridMover") as GridMover
	if mover != null and mover.get_grid() != null:
		return [mover.cell]
	var world: Node = world_of(actor)
	if world != null:
		var grid: WorldGrid = world.call("get_grid")
		if grid != null and grid.has_actor(actor):
			return [grid.get_cell(actor)]
	return []


func _ui() -> Node:
	return ui if ui != null and is_instance_valid(ui) else UI


func _on_interaction_requested(target: Node) -> void:
	if target == self:
		interact()
