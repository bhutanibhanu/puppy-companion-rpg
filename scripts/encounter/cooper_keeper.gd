## TEMPORARY helper that keeps Cooper on the grid (encounter-emma-cooper T20; design §5.7, §10).
## It is a Node that TempCooper.spawn adds as a child of Cooper, named "CooperKeeper", and it goes
## away with him (npc-m3 owns removing both when Cooper joins Emma's npc record). Reference it as
## `const CooperKeeper := preload("res://scripts/encounter/cooper_keeper.gd")` (D-017).
##
## Why: a failed scene swap is rolled back by the SceneRouter, which re-adds the old world. Emma
## re-registers herself on the grid (D-038), but a plain DogController under that world comes back
## OFF the grid (his GridMover released it when the world was detached). Cooper would then stand
## in the world without a cell. This helper puts him back beside Emma as her bound follower.
##
## static attach(dog, emma) -> CooperKeeper: adds one keeper under `dog` and returns it. `dog` is
## Cooper (a DogController in the tree, placed on Emma's grid) and `emma` is the placed NpcActor
## he follows. It remembers both and Emma's grid. A second call on the same dog returns the keeper
## that exists. Returns null (with a push_error) when an argument is invalid or not placed.
##
## Behavior: when Cooper re-enters the tree and his mover has no grid, one frame later (Emma has
## re-registered herself in her own _enter_tree by then; it waits up to RETRY_FRAMES more frames
## while she is not placed yet) the keeper does this, only while Cooper and Emma are valid and in
## the tree and Emma is placed on the grid it remembered:
##   1. releases any hold on Cooper (a hold may put him back on the grid by itself),
##   2. when he is still off the grid: picks NpcActor.nearest_free_cell(grid, Emma's cell, the
##      world's reserved door and spawn cells, Cooper) and calls
##      dog.setup_follow(Emma's mover, grid, cell, Emma's facing), so he is again her bound
##      follower on the trail.
## Nothing free within range: push_error naming Cooper, and the message is kept in get_errors().
## Idempotent: when his mover already has a grid it does nothing. It never errors because Emma or
## Cooper was freed meanwhile, and it never touches GameState, the player or the puppy.
extends Node

const Self := preload("res://scripts/encounter/cooper_keeper.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NODE_NAME: String = "CooperKeeper"
## Extra process frames to wait for Emma to be placed again (she may be deferred a frame).
const RETRY_FRAMES: int = 10

var _dog: DogController = null
var _emma: NpcActor = null
var _grid: WorldGrid = null
var _armed: bool = false  # the first entry (the spawn) is over: later entries are re-entries
var _pending: bool = false
var _errors: PackedStringArray = []


## Adds a keeper under Cooper (see the header).
static func attach(dog: Node, emma: Node) -> Node:
	var existing: Node = dog.get_node_or_null(NODE_NAME) if dog != null and is_instance_valid(dog) else null
	if existing != null:
		return existing
	var cooper: DogController = dog as DogController
	var npc: NpcActor = emma as NpcActor
	if cooper == null or not is_instance_valid(cooper) or not cooper.is_inside_tree() \
			or npc == null or not is_instance_valid(npc) or not npc.is_placed():
		push_error("CooperKeeper.attach: needs Cooper in the tree and Emma placed")
		return null
	var keeper: Node = Self.new()
	keeper.name = NODE_NAME
	keeper.set("_dog", cooper)
	keeper.set("_emma", npc)
	keeper.set("_grid", npc.get_grid())
	cooper.add_child(keeper)
	keeper.set("_armed", true)
	return keeper


## Every problem so far (also push_error'ed).
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func _enter_tree() -> void:
	if not _armed or _pending:
		return
	_pending = true
	_restore.call_deferred()


## Waits for Emma (bounded), then puts Cooper back on the grid beside her (see the header).
func _restore() -> void:
	for i: int in RETRY_FRAMES + 1:
		if not _valid():
			_pending = false
			return
		if _dog.get_mover().get_grid() != null:
			_pending = false
			return  # already on a grid: nothing to do (idempotent)
		if _emma.is_placed() and _emma.get_grid() == _grid:
			break
		if i == RETRY_FRAMES:
			_pending = false
			return  # Emma never came back: her own error says so
		await get_tree().process_frame
	_pending = false
	if not _valid() or _dog.get_mover().get_grid() != null:
		return
	if _dog.is_held():
		_dog.release()
		if _dog.get_mover().get_grid() != null:
			return
	var emma_mover := _emma.get_mover()
	var world: Node = Interactable.world_of(_dog)
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	var cell: Vector2i = NpcActor.nearest_free_cell(_grid, emma_mover.cell, avoid, _dog)
	if cell == WorldGrid.NO_CELL or not _dog.setup_follow(emma_mover, _grid, cell, emma_mover.facing):
		var message: String = "CooperKeeper: Cooper re-entered the tree but no cell near Emma at %s is free; he stays off the grid" % [
				emma_mover.cell]
		_errors.append(message)
		push_error(message)


## Cooper and Emma are alive, in the tree, and Emma's world is the world Cooper is in.
func _valid() -> bool:
	if not is_instance_valid(_dog) or not is_instance_valid(_emma) or not _dog.is_inside_tree() \
			or not _emma.is_inside_tree() or _dog.is_queued_for_deletion() or _emma.is_queued_for_deletion():
		return false
	var world: Node = Interactable.world_of(_dog)
	return world != null and world == Interactable.world_of(_emma) and world.call("get_grid") == _grid
