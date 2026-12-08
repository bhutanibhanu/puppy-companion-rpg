## PauseMenu (opening-flow T16): Esc in play opens Resume, Settings, Credits, Quit. Settings (audio-m1 T9,
## the listed change of OQ-D30) opens the volume sliders. No Quit-to-title (the core has no
## teardown yet: docs/lanes/opening.md "Needs from other lanes").
##
## Pause SUSPENDS GAMEPLAY, not just input: while open `SceneTree.paused` is true, so NPC routes, the
## puppy's brain and timers (kneel cooldown, needs, Energy drain), movement tweens and every other
## pausable node stop. This node and its menu run with PROCESS_MODE_ALWAYS, and so must anything the
## menu opens on top (the Credits panel: the flow sets that, T20). On close the pause state is restored
## to what it was when the menu OPENED (not blindly false): after Credits, after Quit's callable, and
## when the menu node is freed while open.
## It also holds the input lock `pause` while open (popped exactly once, never another reason).
##
## It opens only when `enabled` (a game is running) and no input lock is held: a dialogue, a choice, the
## door gate, an encounter or the Credits panel keep Esc for themselves. Esc is read in `_unhandled_input`
## (gameplay key rule, D-021), and the UI facade does not consume `cancel` unless a choice allows it.
## Reference it as `const PauseMenu := preload("res://scripts/menus/pause_menu.gd")` (D-017).
extends Node

const MenuList := preload("res://scripts/menus/menu_list.gd")
const MenuStyle := preload("res://scripts/menus/menu_style.gd")

const LOCK_PAUSE: String = "pause"
const ID_RESUME: String = "resume"
const ID_SETTINGS: String = "settings"
const ID_CREDITS: String = "credits"
const ID_QUIT: String = "quit"

signal opened
signal closed
## Settings was chosen. The menu stays open and paused underneath (the volume panel opens over it).
signal settings_requested
## Credits was chosen. The menu stays open and paused underneath (T20 opens the art panel over it).
signal credits_requested

## A Callable that ends the game. Empty = get_tree().quit().
var quit: Callable = Callable()
## True while a game is running (the flow sets it). The menu never opens otherwise.
var enabled: bool = false

var _open: bool = false
var _was_paused: bool = false
var _layer: CanvasLayer = null
var _list: MenuList = null


func _init() -> void:
	name = "PauseMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	if _open:
		_teardown()


func is_open() -> bool:
	return _open


## The list while open (for tests), else null.
func get_list() -> MenuList:
	return _list if is_instance_valid(_list) else null


## True when Esc would open the menu now.
func can_open() -> bool:
	return enabled and not _open and not GameState.is_input_locked()


## Opens the menu (pausing the tree). False, nothing changed, when it cannot open now.
func open() -> bool:
	if not can_open():
		return false
	_open = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	GameState.push_input_lock(LOCK_PAUSE)
	var made: Dictionary = MenuStyle.make_layer("PauseLayer")
	_layer = made["layer"]
	var root: Control = made["root"]
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_list = MenuList.new()
	_list.name = "Menu"
	_list.allow_cancel = true
	center.add_child(_list)
	var items: Array[Dictionary] = [
		{"id": ID_RESUME, "label": "Resume", "enabled": true},
		{"id": ID_SETTINGS, "label": "Settings", "enabled": true},
		{"id": ID_CREDITS, "label": "Credits", "enabled": true},
		{"id": ID_QUIT, "label": "Quit", "enabled": true},
	]
	_list.set_items(items)
	_list.chosen.connect(_on_chosen)
	_list.cancelled.connect(close)
	add_child(_layer)
	opened.emit()
	return true


## Closes the menu: the layer goes, `pause` is popped once, the pause state is what it was before.
func close() -> void:
	if not _open:
		return
	_teardown()
	closed.emit()


## Gives the keyboard to the list (true) or to something on top of it, such as the Credits panel (false).
func set_list_active(value: bool) -> void:
	if get_list() != null:
		_list.active = value


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"cancel", false) and can_open():
		open()
		get_viewport().set_input_as_handled()


func _on_chosen(id: String) -> void:
	match id:
		ID_RESUME:
			close()
		ID_SETTINGS:
			settings_requested.emit()
		ID_CREDITS:
			credits_requested.emit()
		ID_QUIT:
			close()  # the pause state is restored first, so Quit never leaves the tree paused
			if quit.is_valid():
				quit.call()
			else:
				get_tree().quit()


func _teardown() -> void:
	_open = false
	if is_instance_valid(_layer):
		if _layer.get_parent() == self:
			remove_child(_layer)
		_layer.queue_free()
	_layer = null
	_list = null
	if GameState.get_input_lock_reasons().has(LOCK_PAUSE):
		GameState.pop_input_lock(LOCK_PAUSE)
	if is_inside_tree():
		get_tree().paused = _was_paused
