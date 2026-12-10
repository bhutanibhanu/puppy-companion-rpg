## FirstMeeting (opening-flow T13, D-086): the puppy's one-time interaction target for
## `puppy.first_meeting` (01 §3 step 5). Static helpers only.
## The target is an ordinary core Interactable named `FirstMeeting`, added at runtime as a child of the
## dog with `follow_owner_cell`, so E on the puppy (facing it from the adjacent cell, the unchanged
## facing rule) plays the dialogue. It exists only until the meeting is done: the opening frees it
## then, so E on the puppy afterwards reaches the puppy lane's own kneel (silent until
## `day1.met_puppy`, so the two never collide). The generic "E - Interact" cue (art) shows on it like
## on any Interactable. The dialogue id is data (data/dialogue/puppy.json), unchanged.
## Reference it as `const FirstMeeting := preload("res://scripts/menus/first_meeting.gd")` (D-017).
extends RefCounted

const Interactable := preload("res://scripts/core/interactable.gd")

const DIALOGUE_ID: String = "puppy.first_meeting"
## The RESULT dialogues of the meeting (home-actions): the one whose end completes it.
const RESULT_IDS: Array[String] = ["puppy.first_meeting_kneel", "puppy.first_meeting_call", "puppy.first_meeting_space"]
const NODE_NAME: String = "FirstMeeting"
const MET_FLAG: String = "day1.met_puppy"
## Played only if the dialogue data were missing (UI.play_dialogue requires non-empty fallback lines).
const FALLBACK_LINES: PackedStringArray = ["Your new puppy looks up at you."]


## The target, already a child of `dog` (which must have a GridMover child). `ui` null = the UI autoload.
static func attach_to(dog: Node, ui: Node = null) -> Interactable:
	var existing: Node = dog.get_node_or_null(NODE_NAME)
	if existing != null:
		return existing as Interactable
	var target := Interactable.new()
	target.name = NODE_NAME
	target.interaction_id = DIALOGUE_ID
	target.dialogue_id = DIALOGUE_ID
	target.lines = FALLBACK_LINES
	target.follow_owner_cell = true
	target.ui = ui
	dog.add_child(target)
	return target


## The target on `dog`, or null.
static func find_on(dog: Node) -> Interactable:
	if dog == null or not is_instance_valid(dog):
		return null
	return dog.get_node_or_null(NODE_NAME) as Interactable


## True once the first meeting happened (the flag the dialogue sets, a Bool true).
static func is_done(state: Object = null) -> bool:
	var source: Object = state if state != null else GameState
	var value: Variant = source.call("get_flag", MET_FLAG)
	return typeof(value) == TYPE_BOOL and value == true  # a String or an int never counts, and never errors


## Frees the target (idempotent). It leaves the group at once, so a find_at in the same frame misses it.
static func remove_from(dog: Node) -> void:
	var target: Interactable = find_on(dog)
	if target != null:
		dog.remove_child(target)
		target.queue_free()
