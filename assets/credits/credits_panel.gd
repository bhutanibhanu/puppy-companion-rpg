## The Credits panel (art-pass-1 T17): the true attribution text in the dialogue panel's style, Monogram 16, read
## with the keyboard only. Built so opening-flow's menu can open it; this task builds no menu (docs/lanes/art.md,
## "Credits panel surface").
##
## Surface (the whole contract):
##   signal closed             emitted once each time the panel closes.
##   open()                    shows the panel from the top of the text and takes the input lock reason "credits"
##                             (`LOCK_REASON`). Opening an open panel does nothing.
##   close()                   hides it, releases that lock reason and emits `closed`. Closing a closed panel does nothing.
##   is_open(), get_text()     queries.
## Keys while open (read in `_input`, marked handled, so nothing underneath sees them): `cancel` (Esc) closes;
## `move_up` / `move_down` scroll a few lines. Everything else passes through (the lock already stops the player).
## It releases only the "credits" lock it took, never another reason, and releases it if freed while open.
## The text is `assets/credits/credits.txt`; `tests/art/test_credits_panel.gd` fails if it disagrees with CREDITS.md
## on the CC BY group or the changes line. Scene root: a `CanvasLayer` (layer 20: above the UI at 10, below the debug
## overlay at 50 and the fade at 100), so any scene can `add_child` it. Reference it as
## `const CreditsPanel := preload("res://assets/credits/credits_panel.gd")`, no `class_name` (D-017).
extends CanvasLayer

signal closed

const UiFont := preload("res://assets/ui/ui_font.gd")

const LOCK_REASON: String = "credits"
const TEXT_PATH: String = "res://assets/credits/credits.txt"
## Pixels one scroll key moves (three lines of Monogram 16).
const SCROLL_STEP: int = 39

var _open: bool = false
var _text: String = ""


func _ready() -> void:
	visible = false
	_text = FileAccess.get_file_as_string(TEXT_PATH)
	if _text.is_empty():
		push_error("CreditsPanel: %s is missing or empty" % TEXT_PATH)
	var font_theme: Theme = UiFont.theme()  # Monogram 16; null before the import step, the default font stays
	if font_theme != null:
		($Root as Control).theme = font_theme
	_body().text = _text


func _exit_tree() -> void:
	if _open:
		_release()


## Shows the panel from the top of the text and takes the "credits" input lock.
func open() -> void:
	if _open:
		return
	_open = true
	GameState.push_input_lock(LOCK_REASON)
	_scroll().scroll_vertical = 0
	visible = true


## Hides the panel, releases the "credits" lock and emits `closed`.
func close() -> void:
	if not _open:
		return
	_release()
	closed.emit()


func is_open() -> bool:
	return _open


func get_text() -> String:
	return _text


func _release() -> void:
	_open = false
	visible = false
	GameState.pop_input_lock(LOCK_REASON)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed(&"cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed(&"move_down", true):
		get_viewport().set_input_as_handled()
		_scroll().scroll_vertical += SCROLL_STEP
	elif event.is_action_pressed(&"move_up", true):
		get_viewport().set_input_as_handled()
		_scroll().scroll_vertical = maxi(_scroll().scroll_vertical - SCROLL_STEP, 0)


func _scroll() -> ScrollContainer:
	return $Root/Panel/Margin/VBox/Scroll as ScrollContainer


func _body() -> Label:
	return $Root/Panel/Margin/VBox/Scroll/Body as Label
