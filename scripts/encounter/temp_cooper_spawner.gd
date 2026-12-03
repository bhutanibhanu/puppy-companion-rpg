## TEMPORARY Cooper spawner (encounter-emma-cooper T9, design.md S5, §5.3). Spawns Cooper, Emma's
## dog, as an NPC-mode DogController that follows her, so the encounter has a dog to stage before
## the npc lane models him. This file is TEMPORARY: npc-m3 (S6) owns its removal, when Cooper
## becomes part of Emma's npc record and the npc lane spawns him itself. This file is the one
## place that knows Cooper's body and color (the encounter data's `dog` section: name,
## temperament, color). Static helper class, nothing to instance. Reference it as
## `const TempCooper := preload("res://scripts/encounter/temp_cooper_spawner.gd")` (D-017).
##
## It never reads or writes GameState: an NPC-mode dog never does either (DogController
## configure), and the spawner only touches the world, Emma and the grid.
##
## spawn(world, emma, db = null) -> Node
##   world  the world node; it needs an `Actors` child.
##   emma   a placed NpcActor (it has a grid and a mover).
##   db     an EncounterDB, or null for EncounterDB.load_default().
## Returns the DogController, or null after a push_error. One Cooper per world: when a live dog
## with npc_mode on and the data's dog name already sits under that world's Actors, that one is
## returned and nothing is spawned. Otherwise it instances res://scenes/actors/dog/dog.tscn
## named "Cooper", adds it under Actors, configures it from the data (name, temperament,
## Color.html of the color), and calls setup_follow(emma's mover, emma's grid, cell, Emma's
## facing). The cell is the first of the four neighbors of Emma's cell (WorldGrid.neighbors4
## order) that is not blocked and not a door or spawn cell (NpcActor.reserved_cells). With no
## such cell, or if setup_follow fails, the instance is freed at once (so it never stays on the
## grid) and the call errors and returns null. The dog keeps its default auto_tick, so it ticks
## itself. A CooperKeeper child (cooper_keeper.gd) is attached to him: when a failed scene swap is
## rolled back and his world re-enters the tree, it puts him back on the grid beside Emma as her
## bound follower (T20).
##
## find(world) -> Node: the existing Cooper under the world's Actors, or null.
##
## Lifetime: Cooper lives under the world's Actors, so he is freed with the world, and he
## vacates the grid first (GridMover releases on leaving the tree, D-020). The caller must keep a
## reference to the returned node (or find() it again): the controller owns its TrailFollow, and
## the follow binding dies with the node.
extends RefCounted

const Self := preload("res://scripts/encounter/temp_cooper_spawner.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const CooperKeeper := preload("res://scripts/encounter/cooper_keeper.gd")

const DOG_SCENE_PATH: String = "res://scenes/actors/dog/dog.tscn"
const NODE_NAME: String = "Cooper"
## Cooper's draw layer: above the y-sorted actors, so Emma's tall placeholder never hides him.
const VISIBLE_Z: int = 1


## Spawns Cooper beside Emma, or returns the one that exists (see the header).
static func spawn(world: Node, emma: Node, db: EncounterDB = null) -> Node:
	if world == null or not is_instance_valid(world) or world.get_node_or_null("Actors") == null:
		push_error("TempCooper.spawn: the world has no Actors node")
		return null
	var npc: NpcActor = emma as NpcActor
	if npc == null or not is_instance_valid(npc) or not npc.is_placed() or npc.get_grid() == null:
		push_error("TempCooper.spawn: Emma must be a placed NpcActor")
		return null
	var encounter: EncounterDB = db if db != null else EncounterDB.load_default()
	var dog_data: Dictionary = encounter.get_dog()
	if dog_data.is_empty():
		push_error("TempCooper.spawn: the encounter data has no valid dog section")
		return null
	var existing: Node = _find_dog(world, str(dog_data["name"]))
	if existing != null:
		return existing
	var grid: WorldGrid = npc.get_grid()
	var cell: Vector2i = _free_cell_beside(grid, npc.get_mover().cell, NpcActor.reserved_cells(world))
	if cell == WorldGrid.NO_CELL:
		push_error("TempCooper.spawn: no free cell beside Emma at %s" % [npc.get_mover().cell])
		return null
	var scene: PackedScene = load(DOG_SCENE_PATH) as PackedScene
	var dog: DogController = scene.instantiate() as DogController if scene != null else null
	if dog == null:
		push_error("TempCooper.spawn: cannot instance %s" % DOG_SCENE_PATH)
		return null
	dog.name = NODE_NAME
	# Emma's placeholder body is 16x32 and hides the cell above her, which is where the staging often puts
	# Cooper (owner playtest 1: "where is Cooper?"). Drawn one layer up he is always seen; the y-sort among
	# the other actors is unchanged. Real art can drop this (art pass).
	dog.z_index = VISIBLE_Z
	world.get_node("Actors").add_child(dog)
	dog.configure(str(dog_data["name"]), str(dog_data["temperament"]),
			Color.html(str(dog_data["color"])))
	if not dog.setup_follow(npc.get_mover(), grid, cell, npc.get_mover().facing):
		# free() (not queue_free): the dog must be off the grid and out of Actors now.
		dog.free()
		push_error("TempCooper.spawn: setup_follow failed at %s" % [cell])
		return null
	CooperKeeper.attach(dog, npc)  # puts him back on the grid after a rolled-back scene swap
	return dog


## The existing Cooper under the world's Actors, or null (see the header).
static func find(world: Node) -> Node:
	if world == null or not is_instance_valid(world):
		return null
	return _find_dog(world, "")


## A live NPC-mode DogController under Actors named `dog_name` (any name when empty).
static func _find_dog(world: Node, dog_name: String) -> Node:
	var actors: Node = world.get_node_or_null("Actors")
	if actors == null:
		return null
	for child: Node in actors.get_children():
		var dog: DogController = child as DogController
		if dog == null or dog.is_queued_for_deletion() or not dog.npc_mode:
			continue
		if dog_name.is_empty():
			if dog.dog_name == NODE_NAME or child.name == NODE_NAME:
				return dog
		elif dog.dog_name == dog_name:
			return dog
	return null


## The first neighbor of `from` (neighbors4 order) a dog may stand on, not in `avoid`.
static func _free_cell_beside(grid: WorldGrid, from: Vector2i, avoid: Array[Vector2i]) -> Vector2i:
	for cell: Vector2i in WorldGrid.neighbors4(from):
		if not grid.is_blocked(cell) and not cell in avoid:
			return cell
	return WorldGrid.NO_CELL
