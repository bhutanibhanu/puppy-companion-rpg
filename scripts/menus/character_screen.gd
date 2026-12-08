## CharacterScreen (opening-flow T8): the character (4 presets), the top and bottom clothing colors
## (8 palette colors) and the name. Keyboard only (CreationScreen). The picture is the Preview
## (a development placeholder until T21). Confirming emits `character_confirmed(profile)` with the
## PlayerProfile NewGame built, or stays with a reason when the choices or the name are refused.
## Reference it as `const CharacterScreen := preload("res://scripts/menus/character_screen.gd")`.
extends "res://scripts/menus/creation_screen.gd"

const CreationState := preload("res://scripts/menus/creation_state.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")

signal character_confirmed(profile: PlayerProfile)

var state: CreationState = null


func _init(creation: CreationState = null) -> void:
	super()  # the base fills the parent (anchors and offsets)
	name = "CharacterScreen"
	state = creation if creation != null else CreationState.new()
	initial_name = state.player_name
	var rows: Array[Dictionary] = [
		{"label": "Character", "text": func() -> String: return String(state.get_preset().get("label", "?")),
				"cycle": func(dir: int) -> void: state.cycle_preset(dir)},
		{"label": "Top", "text": func() -> String: return state.get_top_label(),
				"cycle": func(dir: int) -> void: state.cycle_top(dir)},
		{"label": "Bottom", "text": func() -> String: return state.get_bottom_label(),
				"cycle": func(dir: int) -> void: state.cycle_bottom(dir)},
	]
	_setup("Who are you?", rows, NewGame.DEFAULT_PLAYER_NAME)


func _update_preview() -> void:
	if preview != null:
		preview.show_character(String(state.get_preset().get("id", "")), state.get_top_color(), state.get_bottom_color(),
				String(state.get_preset().get("skin_color", "#808080")))


func _on_name_accepted(accepted_name: String) -> bool:
	state.player_name = accepted_name
	var profile: PlayerProfile = state.build_profile()
	if profile == null:
		show_error("That choice cannot be used.")
		return false
	character_confirmed.emit(profile)
	return true
