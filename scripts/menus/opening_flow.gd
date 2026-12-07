## OpeningFlow (opening-flow, D-083): the director of the real game's beginning. A Node, a child of
## Main, installed only in MENU mode (scripts/core/main.gd). It owns the screens and the sequence from
## the title to the front door (design.md §4.2). This file grows task by task:
##   T6  the title screen and its signals (this skeleton);
##   T8+ creation screens, begin_game, the first meeting, the gates, the pause menu.
##
## Injectables, all set before add_child (tests): `router` (null = the SceneRouter autoload, Main
## passes its own), `ui` (null = the UI autoload), `quit` (a Callable that ends the game, default
## `get_tree().quit()`; tests pass a recorder so the tree is never quit), `picker` (the temperament
## random source, `Callable(count) -> int`; default `default_picker`, a RandomNumberGenerator the node
## owns. The randomness lives HERE, in the node layer, never in NewGame (D-014, spec 08)).
## Reference it as `const OpeningFlow := preload("res://scripts/menus/opening_flow.gd")` (D-017).
extends Node

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const TitleScreen := preload("res://scripts/menus/title_screen.gd")
const CreationState := preload("res://scripts/menus/creation_state.gd")
const CharacterScreen := preload("res://scripts/menus/character_screen.gd")
const PuppyScreen := preload("res://scripts/menus/puppy_screen.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")

## The player chose New Game on the title (T8 shows the character screen).
signal new_game_requested
## The player chose Credits (T20 opens the art lane's panel).
signal credits_requested
## The character screen was confirmed (the profile NewGame built). The puppy screen follows.
signal character_chosen(profile: PlayerProfile)
## Both creation screens were confirmed: the profile, and the puppy with its temperament already
## drawn (once, by NewGame, through the picker). T12 starts the game from this.
signal creation_finished(profile: PlayerProfile, puppy: PuppyState)

var router: Node = null
var ui: Node = null
var quit: Callable = Callable()
var picker: Callable = Callable()

var _title_layer: CanvasLayer = null
var _title: TitleScreen = null
var _screen_layer: CanvasLayer = null
var _screen_root: Control = null
var _screen: Control = null
var _creation: CreationState = null
var _profile: PlayerProfile = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "OpeningFlow"
	_rng.randomize()


## The default temperament source: an index in 0..count-1 from this node's own generator.
func default_picker(count: int) -> int:
	return _rng.randi_range(0, maxi(count, 1) - 1)


## The picker in use: the injected one, else default_picker.
func get_picker() -> Callable:
	return picker if picker.is_valid() else default_picker


func get_title() -> TitleScreen:
	return _title if is_instance_valid(_title) else null


## Shows the title screen (and gives it the keyboard). Showing an open title does nothing.
func show_title() -> void:
	if get_title() != null:
		_title_layer.visible = true
		_title.set_active(true)
		return
	var made: Dictionary = MenuStyle.make_layer("TitleLayer")
	_title_layer = made["layer"]
	_title = TitleScreen.new()
	(made["root"] as Control).add_child(_title)
	_title.new_game_chosen.connect(_on_new_game_chosen)
	_title.credits_chosen.connect(func() -> void: credits_requested.emit())
	_title.quit_chosen.connect(_quit)
	add_child(_title_layer)


## Hides the title (another screen takes over). The title keeps its state.
func hide_title() -> void:
	if get_title() == null:
		return
	_title.set_active(false)
	_title_layer.visible = false


## The character screen on screen, or null.
func get_character_screen() -> CharacterScreen:
	return _screen as CharacterScreen if is_instance_valid(_screen) else null


## The screen on top (character or puppy), or null.
func get_screen() -> Control:
	return _screen if is_instance_valid(_screen) else null


func _on_new_game_chosen() -> void:
	new_game_requested.emit()
	_creation = CreationState.new()
	_profile = null
	hide_title()
	_show_character()


func _show_character() -> void:
	var screen := CharacterScreen.new(_creation)
	screen.back_requested.connect(_on_creation_back)
	screen.character_confirmed.connect(_on_character_confirmed)
	_set_screen(screen)


func _show_puppy() -> void:
	var screen := PuppyScreen.new(_creation)
	screen.picker = get_picker()
	screen.back_requested.connect(_show_character)
	screen.puppy_confirmed.connect(_on_puppy_confirmed)
	_set_screen(screen)


## Esc on the character screen returns to the title.
func _on_creation_back() -> void:
	_clear_screen()
	show_title()


func _on_character_confirmed(profile: PlayerProfile) -> void:
	_profile = profile
	character_chosen.emit(profile)
	_show_puppy()


func _on_puppy_confirmed(puppy: PuppyState) -> void:
	creation_finished.emit(_profile, puppy)


## Puts `screen` on the screen layer, freeing the previous one.
func _set_screen(screen: Control) -> void:
	_clear_screen()
	if _screen_layer == null:
		var made: Dictionary = MenuStyle.make_layer("ScreenLayer")
		_screen_layer = made["layer"]
		_screen_root = made["root"]
		add_child(_screen_layer)
	_screen = screen
	_screen_root.add_child(screen)
	if screen.has_method("set_active"):
		screen.call("set_active", true)


func _clear_screen() -> void:
	if is_instance_valid(_screen):
		_screen.get_parent().remove_child(_screen)
		_screen.queue_free()
	_screen = null


func _quit() -> void:
	if quit.is_valid():
		quit.call()
	else:
		get_tree().quit()
