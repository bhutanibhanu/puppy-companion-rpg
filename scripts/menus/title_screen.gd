## TitleScreen (opening-flow T6): New Game, Continue (greyed), Settings, Credits, Quit. Keyboard only
## (MenuList). Settings (audio-m1 T9, the listed change of OQ-D30) opens the volume sliders through
## `OpeningFlow.open_settings`. Continue stays disabled: saving and Continue are deferred for this
## build (spec 07 §1).
## A full-rect Control: a dark backdrop and a centered column with the working title and the list. It
## sizes itself by anchors and containers, so it follows the viewport (D-037), never a fixed 480x270.
## Reference it as `const TitleScreen := preload("res://scripts/menus/title_screen.gd")` (D-017).
extends Control

const MenuList := preload("res://scripts/menus/menu_list.gd")
const MenuStyle := preload("res://scripts/menus/menu_style.gd")

const ID_NEW: String = "new_game"
const ID_CONTINUE: String = "continue"
const ID_SETTINGS: String = "settings"
const ID_CREDITS: String = "credits"
const ID_QUIT: String = "quit"
## The project's working title (spec 01: temporary).
const TITLE_TEXT: String = "Puppy Companion RPG"

signal new_game_chosen
signal settings_chosen
signal credits_chosen
signal quit_chosen

var list: MenuList = null


func _init() -> void:
	name = "TitleScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = MenuStyle.BACKDROP_COLOR
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 12)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	var title := Label.new()
	title.name = "Title"
	title.text = TITLE_TEXT
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.style_label(title, MenuStyle.ACCENT_COLOR)
	column.add_child(title)
	list = MenuList.new()
	list.name = "Menu"
	column.add_child(list)
	var items: Array[Dictionary] = [
		{"id": ID_NEW, "label": "New Game", "enabled": true},
		{"id": ID_CONTINUE, "label": "Continue", "enabled": false},
		{"id": ID_SETTINGS, "label": "Settings", "enabled": true},
		{"id": ID_CREDITS, "label": "Credits", "enabled": true},
		{"id": ID_QUIT, "label": "Quit", "enabled": true},
	]
	list.set_items(items)
	list.chosen.connect(_on_chosen)


## Gives the keyboard to the list (true) or takes it away while another screen is on top (false).
func set_active(value: bool) -> void:
	list.active = value


func _on_chosen(id: String) -> void:
	match id:
		ID_NEW:
			new_game_chosen.emit()
		ID_SETTINGS:
			settings_chosen.emit()
		ID_CREDITS:
			credits_chosen.emit()
		ID_QUIT:
			quit_chosen.emit()
