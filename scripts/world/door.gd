## A door: one or more cells of a world scene that lead to another scene's spawn point
## (foundation T9, DECISIONS D-023). SceneRouter creates one per `doors` entry in
## data/scenes.json after a world loads, as a child of that world (so it is freed with it),
## with its cells from the entry's `door:<id>` map marker. Nothing else creates doors.
##
## Triggers (`trigger`, per door in data/scenes.json):
##  - "step": fires when `Events.player_moved(cell)` reports the player finished a step onto
##    one of `cells`. GridMover.place()/setup() don't emit player_moved, so arriving on a spawn
##    (always next to a door, never on one) never re-triggers a door.
##  - "interact": fires when `Events.interaction_requested(target)` is emitted with this door as
##    `target`. Note for T11: doors are in the group `DOOR_GROUP` ("doors") and expose
##    `cells` / `is_interact_trigger()`, so the interaction code can treat "facing a cell of an
##    interact-trigger door + E" like facing an Interactable and emit
##    `Events.interaction_requested(door)`. A step-trigger door ignores interaction_requested.
## A door never fires while input is locked (a dialogue, another transition) or while its
## router is transitioning. A player who finishes a step onto a step door under a lock (a step
## in progress finishes even when locked, D-021) just stands on it; stepping off and on fires.
##
## `router` is the SceneRouter instance that created the door, injected rather than read from
## the global autoload, so tests with a fresh router instance work. If it's unset the door
## falls back to the `SceneRouter` autoload.
## Reference it as `const Door := preload("res://scripts/world/door.gd")` (D-017).
extends Node

const TRIGGER_STEP: String = "step"
const TRIGGER_INTERACT: String = "interact"
const TRIGGERS: Array[String] = [TRIGGER_STEP, TRIGGER_INTERACT]
const DOOR_GROUP: StringName = &"doors"

## The map marker this door was built from (e.g. "door:front").
var marker: String = ""
## The door's cells in its world.
var cells: Array[Vector2i] = []
var to_scene: String = ""
var to_spawn: String = ""
## TRIGGER_STEP or TRIGGER_INTERACT.
var trigger: String = TRIGGER_STEP
## The router to call. Set by the router that creates the door (see the header).
var router: Node = null


func _enter_tree() -> void:
	add_to_group(DOOR_GROUP)
	if not Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.connect(_on_player_moved)
	if not Events.interaction_requested.is_connected(_on_interaction_requested):
		Events.interaction_requested.connect(_on_interaction_requested)


func _exit_tree() -> void:
	if Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.disconnect(_on_player_moved)
	if Events.interaction_requested.is_connected(_on_interaction_requested):
		Events.interaction_requested.disconnect(_on_interaction_requested)


func is_interact_trigger() -> bool:
	return trigger == TRIGGER_INTERACT


func has_cell(cell: Vector2i) -> bool:
	return cell in cells


## True when the door may fire now: input unlocked and its router idle.
func can_fire() -> bool:
	var r: Node = _router()
	return r != null and not GameState.is_input_locked() and not r.call("is_transitioning")


## Starts the transition to `to_scene` / `to_spawn` (not awaited: the router locks input before
## its first await, so the caller sees the lock at once). Returns false if the door can't fire.
func open() -> bool:
	if not can_fire():
		return false
	_router().call("go_to", to_scene, to_spawn)
	return true


func _router() -> Node:
	if router != null and is_instance_valid(router):
		return router
	return SceneRouter


func _on_player_moved(cell: Vector2i) -> void:
	if trigger == TRIGGER_STEP and has_cell(cell):
		open()


func _on_interaction_requested(target: Node) -> void:
	if trigger == TRIGGER_INTERACT and target == self:
		open()
