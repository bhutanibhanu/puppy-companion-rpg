## PuppyScreen (opening-flow T9): the breed (3), its fur (2) and the name. Keyboard only
## (CreationScreen). **Nothing here offers, shows or hints at a temperament** (spec 08): the
## temperament is drawn once, by NewGame, through `picker`, only when the name is confirmed and the
## puppy is built. Browsing the choices, Esc and back never draw. The picture is the Preview (a
## development placeholder until T21).
## `picker` is the random source (`Callable(count) -> int`). OpeningFlow sets it before the player can
## confirm. Confirming emits `puppy_confirmed(puppy)`.
## Reference it as `const PuppyScreen := preload("res://scripts/menus/puppy_screen.gd")` (D-017).
extends "res://scripts/menus/creation_screen.gd"

const CreationState := preload("res://scripts/menus/creation_state.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

signal puppy_confirmed(puppy: PuppyState)

var state: CreationState = null
## The temperament random source (see NewGame). Set by OpeningFlow.
var picker: Callable = Callable()


func _init(creation: CreationState = null) -> void:
	super()  # the base fills the parent (anchors and offsets)
	name = "PuppyScreen"
	state = creation if creation != null else CreationState.new()
	initial_name = state.puppy_name
	var rows: Array[Dictionary] = [
		{"label": "Breed", "text": func() -> String: return String(state.get_breed().get("label", "?")),
				"cycle": func(dir: int) -> void: state.cycle_breed(dir)},
		{"label": "Fur", "text": func() -> String: return String(state.get_fur().get("label", "?")),
				"cycle": func(dir: int) -> void: state.cycle_fur(dir)},
	]
	_setup("Meet your puppy", rows, NewGame.DEFAULT_PUPPY_NAME)


func _update_preview() -> void:
	if preview != null:
		preview.show_puppy(String(state.get_fur().get("color", "#808080")), String(state.get_breed().get("id", "")))


func _on_name_accepted(accepted_name: String) -> bool:
	state.puppy_name = accepted_name
	var puppy: PuppyState = state.build_puppy(picker)
	if puppy == null:
		show_error("That choice cannot be used.")
		return false
	puppy_confirmed.emit(puppy)
	return true
