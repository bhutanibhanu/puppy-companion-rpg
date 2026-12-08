## An NPC's companion dog (npc-m3 T3, S6; design §3; DECISIONS D-110). Replaces the encounter lane's
## TEMPORARY Cooper spawner: the NPC lane now spawns, binds and exposes the dog, from the `companion`
## object of the NPC's data (data/npcs/emma.json: name, temperament, color; NpcDB validates it). Static
## helper class, nothing to instance. Reference it as
## `const NpcCompanion := preload("res://scripts/npc/npc_companion.gd")` (D-017).
##
## It never reads or writes GameState: an NPC-mode DogController never does either (DogController
## configure), and the spawner only touches the world, the owner and the grid.
##
## spawn(world, owner, companion) -> Node
##   world      the world node; it needs an `Actors` child.
##   owner      a placed NpcActor (it has a grid and a mover).
##   companion  the def's normalized `companion` Dictionary {name, temperament, color}.
## Returns the DogController, or null after a push_error. One companion per world: when a live NPC-mode
## dog with the companion's name already sits under that world's Actors, that one is returned (and the
## owner is told) and nothing is spawned. Otherwise it instances res://scenes/actors/dog/dog.tscn named
## after the companion, adds it under Actors, configures it (name, temperament, Color.html of the color)
## and calls setup_follow(owner's mover, owner's grid, cell, owner's facing): he is the owner's bound
## follower, which is his whole routine. The cell is the first of the four neighbors of the owner's cell
## (WorldGrid.neighbors4 order) that is not blocked and not a door or spawn cell
## (NpcActor.reserved_cells). With no such cell, or if setup_follow fails, the instance is freed at once
## (so it never stays on the grid) and the call errors and returns null. The dog keeps its default
## auto_tick, so it ticks itself. On success the owner is told (`owner.set_companion(dog)`), and a
## CompanionKeeper child is attached to him (see companion_keeper.gd): when a failed scene swap is rolled
## back and his world re-enters the tree, it puts him back on the grid beside the owner as her follower.
##
## find(world, dog_name = "") -> Node: a live NPC-mode DogController under the world's Actors named
## `dog_name` (any when empty), or null.
##
## Lifetime: the dog lives under the world's Actors, so he is freed with the world, and he vacates the grid
## first (GridMover releases on leaving the tree, D-020). The owner keeps only a reference
## (NpcActor.get_companion(), null once he is freed), and never owns him.
extends RefCounted

const Self := preload("res://scripts/npc/npc_companion.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const CompanionKeeper := preload("res://scripts/npc/companion_keeper.gd")

const DOG_SCENE_PATH: String = "res://scenes/actors/dog/dog.tscn"
## The companion's draw layer: above the y-sorted actors, so a 16x32 owner never hides him (owner playtest 1:
## "where is Cooper?"). Real art can drop this (art pass).
const VISIBLE_Z: int = 1


## Spawns the companion beside `owner`, or returns the one that exists (see the header).
static func spawn(world: Node, owner: Node, companion: Dictionary) -> Node:
	if world == null or not is_instance_valid(world) or world.get_node_or_null("Actors") == null:
		push_error("NpcCompanion.spawn: the world has no Actors node")
		return null
	var npc: NpcActor = owner as NpcActor
	if npc == null or not is_instance_valid(npc) or not npc.is_placed() or npc.get_grid() == null:
		push_error("NpcCompanion.spawn: the owner must be a placed NpcActor")
		return null
	if not _valid(companion):
		push_error("NpcCompanion.spawn: npc '%s' has no valid companion {name, temperament, color}" % npc.get_npc_id())
		return null
	var dog_name: String = str(companion["name"])
	var existing: Node = find(world, dog_name)
	if existing != null:
		npc.set_companion(existing)
		return existing
	var grid: WorldGrid = npc.get_grid()
	var cell: Vector2i = _free_cell_beside(grid, npc.get_mover().cell, NpcActor.reserved_cells(world))
	if cell == WorldGrid.NO_CELL:
		push_error("NpcCompanion.spawn: no free cell beside npc '%s' at %s" % [npc.get_npc_id(), npc.get_mover().cell])
		return null
	var scene: PackedScene = load(DOG_SCENE_PATH) as PackedScene
	var dog: DogController = scene.instantiate() as DogController if scene != null else null
	if dog == null:
		push_error("NpcCompanion.spawn: cannot instance %s" % DOG_SCENE_PATH)
		return null
	dog.name = dog_name.validate_node_name()
	dog.z_index = VISIBLE_Z
	world.get_node("Actors").add_child(dog)
	dog.configure(dog_name, str(companion["temperament"]), Color.html(str(companion["color"])))
	if not dog.setup_follow(npc.get_mover(), grid, cell, npc.get_mover().facing):
		# free() (not queue_free): the dog must be off the grid and out of Actors now.
		dog.free()
		push_error("NpcCompanion.spawn: setup_follow failed at %s" % [cell])
		return null
	CompanionKeeper.attach(dog, npc)  # puts him back on the grid after a rolled-back scene swap
	npc.set_companion(dog)
	return dog


## A live NPC-mode DogController under the world's Actors named `dog_name` (any name when empty), or null.
static func find(world: Node, dog_name: String = "") -> Node:
	if world == null or not is_instance_valid(world):
		return null
	var actors: Node = world.get_node_or_null("Actors")
	if actors == null:
		return null
	for child: Node in actors.get_children():
		var dog: DogController = child as DogController
		if dog == null or dog.is_queued_for_deletion() or not dog.npc_mode:
			continue
		if dog_name.is_empty() or dog.dog_name == dog_name:
			return dog
	return null


## True when `companion` has a non-empty name, a non-empty temperament and a "#rrggbb" color.
static func _valid(companion: Dictionary) -> bool:
	for key: String in ["name", "temperament", "color"]:
		if not companion.get(key) is String or str(companion[key]).strip_edges().is_empty():
			return false
	return Color.html_is_valid(str(companion["color"]))


## The first neighbor of `from` (neighbors4 order) a dog may stand on, not in `avoid`.
static func _free_cell_beside(grid: WorldGrid, from: Vector2i, avoid: Array[Vector2i]) -> Vector2i:
	for cell: Vector2i in WorldGrid.neighbors4(from):
		if not grid.is_blocked(cell) and not cell in avoid:
			return cell
	return WorldGrid.NO_CELL
