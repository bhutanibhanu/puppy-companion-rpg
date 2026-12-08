## Keeps an NPC's companion on the grid (npc-m3 T4, S6; moved from the encounter lane's CooperKeeper, which
## encounter-emma-cooper T20 wrote for design §5.7 and §10; DECISIONS D-059, D-110). It is a Node that
## NpcCompanion.spawn adds as a child of the companion dog, named "CompanionKeeper", and it goes away with him.
## Reference it as `const CompanionKeeper := preload("res://scripts/npc/companion_keeper.gd")` (D-017).
##
## Why: a failed scene swap is rolled back by the SceneRouter, which re-adds the old world. The NPC owner
## re-registers herself on the grid (D-038), but a plain DogController under that world comes back OFF the
## grid (his GridMover released it when the world was detached). The companion would then stand in the world
## without a cell. This helper puts him back beside her as her bound follower.
##
## static attach(dog, owner) -> CompanionKeeper: adds one keeper under `dog` and returns it. `dog` is the
## companion (a DogController in the tree, placed on the owner's grid) and `owner` is the placed NpcActor he
## follows. It remembers both and the owner's grid. A second call on the same dog returns the keeper that
## exists. Returns null (with a push_error) when an argument is invalid or not placed.
##
## Behavior: when the dog re-enters the tree and his mover has no grid, one frame later (the owner has
## re-registered herself in her own _enter_tree by then; it waits up to RETRY_FRAMES more frames while she is
## not placed yet) the keeper does this, only while the dog and the owner are valid and in the tree and the
## owner is placed on the grid it remembered:
##   1. releases any hold on the dog (a hold may put him back on the grid by itself),
##   2. when he is still off the grid: picks NpcActor.nearest_free_cell(grid, the owner's cell, the world's
##      reserved door and spawn cells, the dog) and calls dog.setup_follow(owner's mover, grid, cell, owner's
##      facing), so he is again her bound follower on the trail.
## Nothing free within range: push_error naming the dog, and the message is kept in get_errors().
## Idempotent: when his mover already has a grid it does nothing. It never errors because the owner or the dog
## was freed meanwhile, and it never touches GameState, the player or the puppy.
extends Node

const Self := preload("res://scripts/npc/companion_keeper.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NODE_NAME: String = "CompanionKeeper"
## Extra process frames to wait for the owner to be placed again (she may be deferred a frame).
const RETRY_FRAMES: int = 10

var _dog: DogController = null
var _owner: NpcActor = null
var _grid: WorldGrid = null
var _armed: bool = false  # the first entry (the spawn) is over: later entries are re-entries
var _pending: bool = false
var _errors: PackedStringArray = []


## Adds a keeper under the companion (see the header).
static func attach(dog: Node, owner: Node) -> Node:
	var existing: Node = dog.get_node_or_null(NODE_NAME) if dog != null and is_instance_valid(dog) else null
	if existing != null:
		return existing
	var companion: DogController = dog as DogController
	var npc: NpcActor = owner as NpcActor
	if companion == null or not is_instance_valid(companion) or not companion.is_inside_tree() \
			or npc == null or not is_instance_valid(npc) or not npc.is_placed():
		push_error("CompanionKeeper.attach: needs the companion in the tree and the owner placed")
		return null
	var keeper: Node = Self.new()
	keeper.name = NODE_NAME
	keeper.set("_dog", companion)
	keeper.set("_owner", npc)
	keeper.set("_grid", npc.get_grid())
	companion.add_child(keeper)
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


## Waits for the owner (bounded), then puts the companion back on the grid beside her (see the header).
func _restore() -> void:
	for i: int in RETRY_FRAMES + 1:
		if not _valid():
			_pending = false
			return
		if _dog.get_mover().get_grid() != null:
			_pending = false
			return  # already on a grid: nothing to do (idempotent)
		if _owner.is_placed() and _owner.get_grid() == _grid:
			break
		if i == RETRY_FRAMES:
			_pending = false
			return  # the owner never came back: her own error says so
		await get_tree().process_frame
	_pending = false
	if not _valid() or _dog.get_mover().get_grid() != null:
		return
	if _dog.is_held():
		_dog.release()
		if _dog.get_mover().get_grid() != null:
			return
	var owner_mover := _owner.get_mover()
	var world: Node = Interactable.world_of(_dog)
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	var cell: Vector2i = NpcActor.nearest_free_cell(_grid, owner_mover.cell, avoid, _dog)
	if cell == WorldGrid.NO_CELL or not _dog.setup_follow(owner_mover, _grid, cell, owner_mover.facing):
		var message: String = "CompanionKeeper: %s re-entered the tree but no cell near its owner at %s is free; it stays off the grid" % [
				_dog.dog_name, owner_mover.cell]
		_errors.append(message)
		push_error(message)


## The dog and the owner are alive, in the tree, and the owner's world is the world the dog is in.
func _valid() -> bool:
	if not is_instance_valid(_dog) or not is_instance_valid(_owner) or not _dog.is_inside_tree() \
			or not _owner.is_inside_tree() or _dog.is_queued_for_deletion() or _owner.is_queued_for_deletion():
		return false
	var world: Node = Interactable.world_of(_dog)
	return world != null and world == Interactable.world_of(_owner) and world.call("get_grid") == _grid
