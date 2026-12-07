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

## The player chose New Game on the title (T8 shows the character screen).
signal new_game_requested
## The player chose Credits (T20 opens the art lane's panel).
signal credits_requested

var router: Node = null
var ui: Node = null
var quit: Callable = Callable()
var picker: Callable = Callable()

var _title_layer: CanvasLayer = null
var _title: TitleScreen = null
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
	_title.new_game_chosen.connect(func() -> void: new_game_requested.emit())
	_title.credits_chosen.connect(func() -> void: credits_requested.emit())
	_title.quit_chosen.connect(_quit)
	add_child(_title_layer)


## Hides the title (another screen takes over). The title keeps its state.
func hide_title() -> void:
	if get_title() == null:
		return
	_title.set_active(false)
	_title_layer.visible = false


func _quit() -> void:
	if quit.is_valid():
		quit.call()
	else:
		get_tree().quit()
