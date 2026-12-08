## EndCard (day-flow T11): the end-of-walk card, built in code on a CanvasLayer (MenuStyle.make_layer) like the
## opening lane's menu screens. This script only READS MenuStyle and MenuList (opening-owned, never edited here).
## Reference it as `const EndCard := preload("res://scripts/day/end_card.gd")` (D-017), no class_name.
##
## `show(title, lines, options)` opens it (once per instance; a second call while up, or after it closed, is ignored):
##   Beat 1  the title and the lines (four, each a wrapped Label: they never cut off), one entry "Continue".
##   Beat 2  "Thanks for playing" and two entries, "Back to the menu" then "Quit". Choosing Continue gives beat 2.
## The texts come from `options.data` (a DayData, `get_card()`: title / continue / thanks / back / quit; the shipped
## day.json by default). The card text is shown as given, so the caller expands `{puppy}` in the title.
##
## options (all optional):
##   data             DayData for the card texts (default DayData.load_default()).
##   quit             Callable() run by "Quit" (default get_tree().quit()). Runs at most once per card.
##   return_to_title  Callable() -> bool run by "Back to the menu" on every activation. `true`: the card frees itself
##                    (lock popped once). Anything else (false, an invalid Callable, a non-bool): the card stays up,
##                    a toast says it could not go back, no lock change, and it may be activated again.
##   ui               an object with `toast(text, secs)` (default the `UI` autoload).
##   state            an object with `push_input_lock(reason)` / `pop_input_lock(reason)` (default GameState).
##   font_theme       Callable() -> Theme or null (default MenuStyle.font_theme). Null leaves the default font.
##
## Locks: the card pushes `day_end` in show() and pops it exactly once on every path (return success, queue_free /
## free, tree exit). The pop is skipped when the lock is no longer held (a `GameState.new_game()` inside the return
## callable clears every lock), so a core reset can never make it warn or underflow. While `day_end` is held
## `PauseMenu.can_open()` is false, so Esc cannot open the pause menu over the card.
## Keys: the MenuList reads them in `_input` and marks them handled. Esc (cancel) is consumed and does nothing on both
## beats, so it never quits or goes back by accident. Nothing here uses timers or waits.
## `close()` (T17): takes the card down from outside (DayFlow.reset on a return to the title): the layer and the lock
## (popped once, guarded) go now and the node is queue_free'd, so it is safe from inside the card's own callback. It does
## not emit `closed`. Safe more than once.
## Signals: `beat_changed(beat)` (1 from show(), 2 on Continue), `closed` (once, when the return succeeded).
extends Node

const MenuList := preload("res://scripts/menus/menu_list.gd")
const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const DayData := preload("res://scripts/day/day_data.gd")

const LOCK_END: String = "day_end"
const ID_CONTINUE: String = "continue"
const ID_BACK: String = "back"
const ID_QUIT: String = "quit"
## The panel's width inside the 480-wide layer (8 px of room each side).
const PANEL_WIDTH: float = 464.0
## Shown when "Back to the menu" did not work (the card stays up).
const COULD_NOT_GO_BACK: String = "Could not go back to the menu just now. Please try again."
const TOAST_SECONDS: float = 3.0

signal beat_changed(beat: int)
signal closed

var _shown: bool = false
var _open: bool = false
var _beat: int = 0
var _data: DayData = null
var _quit: Callable = Callable()
var _return: Callable = Callable()
var _ui: Object = null
var _lock_owner: Object = null
var _lock_held: bool = false
var _quit_called: bool = false
var _returning: bool = false

var _layer: CanvasLayer = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _line_labels: Array[Label] = []
var _list: MenuList = null


func _init() -> void:
	name = "EndCard"


func _exit_tree() -> void:
	_close_down()


## Takes the card down from outside (see the header). Safe more than once and from inside the card's own callback.
func close() -> void:
	_close_down()
	if not is_queued_for_deletion():
		queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_lock()  # a card freed without ever being in the tree still gives its lock back


func is_open() -> bool:
	return _open


## 1 or 2 while open, else 0.
func get_beat() -> int:
	return _beat if _open else 0


func get_panel() -> PanelContainer:
	return _panel if _open and is_instance_valid(_panel) else null


func get_title_label() -> Label:
	return _title_label if _open and is_instance_valid(_title_label) else null


## The line labels (beat 1: one per line; beat 2: hidden).
func get_line_labels() -> Array[Label]:
	return _line_labels.duplicate() if _open else []


func get_list() -> MenuList:
	return _list if _open and is_instance_valid(_list) else null


## Opens beat 1. Ignored (false) when it was already shown. Takes the lock `day_end`.
func show(title: String, lines: Array[String], options: Dictionary = {}) -> bool:
	if _shown:
		return false
	_shown = true
	_open = true
	_data = options.get("data", null) as DayData
	if _data == null:
		_data = DayData.load_default()
	var quit_option: Variant = options.get("quit", null)
	_quit = quit_option if quit_option is Callable else Callable()
	var return_option: Variant = options.get("return_to_title", null)
	_return = return_option if return_option is Callable else Callable()
	var ui_option: Variant = options.get("ui", null)
	_ui = ui_option if ui_option is Object and is_instance_valid(ui_option) else null
	var state_option: Variant = options.get("state", null)
	_lock_owner = state_option if state_option is Object and is_instance_valid(state_option) \
			and state_option.has_method("push_input_lock") else GameState
	_lock_held = true
	_lock_owner.call("push_input_lock", LOCK_END)
	_build(title, lines, options.get("font_theme", null))
	_beat = 1
	beat_changed.emit(1)
	return true


func _build(title: String, lines: Array[String], font_source: Variant) -> void:
	var made: Dictionary = MenuStyle.make_layer("EndCardLayer")
	_layer = made["layer"]
	var root: Control = made["root"]
	if font_source is Callable and (font_source as Callable).is_valid():
		var theme: Variant = (font_source as Callable).call()
		root.theme = theme if theme is Theme else null
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_panel)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	_title_label = _wrapped_label("Title", title, MenuStyle.ACCENT_COLOR)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title_label)
	for i: int in lines.size():
		var label: Label = _wrapped_label("Line%d" % (i + 1), lines[i], MenuStyle.BODY_COLOR)
		column.add_child(label)
		_line_labels.append(label)
	_list = MenuList.new()
	_list.name = "Menu"
	_list.allow_cancel = true  # Esc is consumed by the list and ignored here (`_on_cancelled`)
	column.add_child(_list)
	_list.set_items(_items([{"id": ID_CONTINUE, "label": str(_data.get_card()["continue"])}]))
	_list.chosen.connect(_on_chosen)
	_list.cancelled.connect(_on_cancelled)
	add_child(_layer)


func _wrapped_label(label_name: String, text: String, color: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.style_label(label, color)
	return label


func _items(entries: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in entries:
		out.append({"id": entry["id"], "label": entry["label"], "enabled": true})
	return out


func _on_chosen(id: String) -> void:
	if not _open:
		return
	match id:
		ID_CONTINUE:
			if _beat == 1:
				_show_beat_two()
		ID_QUIT:
			if _beat == 2:
				_do_quit()
		ID_BACK:
			if _beat == 2:
				_do_return()


func _on_cancelled() -> void:
	pass  # Esc does nothing: it never quits and never goes back


func _show_beat_two() -> void:
	var card: Dictionary = _data.get_card()
	_beat = 2
	_title_label.text = str(card["thanks"])
	for label: Label in _line_labels:
		label.visible = false
	_list.set_items(_items([
		{"id": ID_BACK, "label": str(card["back"])},
		{"id": ID_QUIT, "label": str(card["quit"])},
	]))
	beat_changed.emit(2)


func _do_quit() -> void:
	if _quit_called:
		return
	_quit_called = true
	if _quit.is_valid():
		_quit.call()
	else:
		get_tree().quit()


func _do_return() -> void:
	if _returning:
		return
	_returning = true
	var ok: bool = false
	if _return.is_valid():
		var result: Variant = _return.call()
		ok = typeof(result) == TYPE_BOOL and result
	_returning = false
	if not _open:
		return  # the callable already closed the card (it freed it): nothing more to do
	if ok:
		_finish()
	else:
		_toast_failure()


func _toast_failure() -> void:
	var target: Object = _ui if _ui != null and is_instance_valid(_ui) else UI
	if target != null and target.has_method("toast"):
		target.call("toast", COULD_NOT_GO_BACK, TOAST_SECONDS)


## Return succeeded: the card frees itself.
func _finish() -> void:
	_close_down()
	closed.emit()
	queue_free()


## Takes the card down (layer, lock, state). Safe to run more than once.
func _close_down() -> void:
	if not _open:
		_release_lock()
		return
	_open = false
	_beat = 0
	if is_instance_valid(_layer):
		if _layer.get_parent() == self:
			remove_child(_layer)
		_layer.queue_free()
	_layer = null
	_release_lock()


## Pops `day_end` exactly once, on the object that took it, and only if it is still held there.
func _release_lock() -> void:
	if not _lock_held:
		return
	_lock_held = false
	var owner_obj: Object = _lock_owner
	_lock_owner = null
	if owner_obj == null or not is_instance_valid(owner_obj):
		return
	if owner_obj.has_method("get_input_lock_reasons") \
			and not (owner_obj.call("get_input_lock_reasons") as PackedStringArray).has(LOCK_END):
		return  # a core reset already cleared it
	owner_obj.call("pop_input_lock", LOCK_END)
