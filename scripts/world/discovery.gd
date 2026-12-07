## A discovery on the walk (world-m2 T5, design §2, D-070): an Interactable that plays its
## dialogue and records that the player has seen it. It does nothing else. Still an Interactable,
## so `get_cells()`, `has_cell()`, `find_at()` and `get_dialogue_key()` behave as the base class
## (`scripts/core/interactable.gd`) and the scene adds its groups (this script joins none).
##
## Contract:
##  - `discovery_id` (e.g. "hedgehog") names the flag: flag_name() = "walk.discovered." + id.
##    is_discovered() is true only when that flag's value is exactly `true`.
##  - interact() (a coroutine): ignored while busy. It notes whether the flag was unset, plays the
##    dialogue through the base class (`await super.interact()`, the usual UI seam, data dialogue
##    or placeholder `lines`), and only then, if it was the first visit AND the flag is still
##    unset (re-checked after the await), sets it to `true`. So the flag is unset while the
##    dialogue plays and true only after play_dialogue returns. A repeat visit plays the dialogue
##    again and writes nothing.
##  - An empty `discovery_id` writes no flag and records one error (push_error, also kept in
##    get_errors()) the first time it is used. The dialogue still plays. Never crashes.
##  - `state` is the object that holds the flags (get_flag / set_flag), injectable for tests;
##    null = the `GameState` autoload.
##  - That is ALL the behaviour. The puppy side (notice, reaction, reward) belongs to the puppy
##    lane. This node looks up no puppy, makes no reaction call, changes no stat, emits no signal
##    and touches no router or persistent actor.
## Reference it by path (no class_name, D-017).
extends "res://scripts/core/interactable.gd"

const FLAG_PREFIX: String = "walk.discovered."

## Which discovery this is (e.g. "hedgehog"). Names the flag (see the header).
@export var discovery_id: String = ""

## Holds the flags (get_flag / set_flag). null = the `GameState` autoload.
var state: Object = null

var _errors: PackedStringArray = PackedStringArray()


## "walk.discovered.<discovery_id>".
func flag_name() -> String:
	return FLAG_PREFIX + discovery_id


## True only when the flag's value is exactly `true`.
func is_discovered() -> bool:
	var value: Variant = _state().call("get_flag", flag_name(), false)
	return typeof(value) == TYPE_BOOL and value == true


## The errors this node has reported (an empty `discovery_id`, once). A copy.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func interact() -> void:
	if is_busy():
		return
	var valid: bool = not discovery_id.is_empty()
	if not valid:
		_report_empty_id()
	var first: bool = valid and not is_discovered()
	await super.interact()
	if first and not is_discovered():
		_state().call("set_flag", flag_name(), true)


func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


func _report_empty_id() -> void:
	if not _errors.is_empty():
		return
	var msg: String = "Discovery '%s': empty discovery_id, no flag will be set" % interaction_id
	_errors.append(msg)
	push_error(msg)
