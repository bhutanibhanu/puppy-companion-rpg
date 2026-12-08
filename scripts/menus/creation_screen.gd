## CreationScreen (opening-flow T8, base of the character and puppy screens): a few choice rows, then a
## name row, driven by the keyboard alone. The subclass supplies the rows and what to do on confirm.
##
## Rows (each {"label": String, "text": Callable() -> String, "cycle": Callable(dir: int)}) come first,
## then the name row (a LineEdit with the default name as placeholder).
##  - Choice rows: `move_up` / `move_down` change row (wrapping, the name row included), `move_left` /
##    `move_right` cycle the row's value, `confirm` or `interact` go to the next row.
##  - Name row: the LineEdit has the keyboard. **Letters must reach it**, so only Enter, Esc and the
##    UP / DOWN arrow keys are handled here (never W, S or E, which are letters in a name). Enter
##    checks the name (NewGame rules) and either asks the subclass to finish or shows the reason and
##    stays. Up (arrow) goes back to the last choice row.
##  - Esc goes back one step (name row -> last choice row), and from the first row emits
##    `back_requested` (the title).
## Keys are read in `_input` and marked handled when used. A screen that is not `active` ignores all.
## Reference by `extends "res://scripts/menus/creation_screen.gd"` (D-017).
extends Control

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const NewGame := preload("res://scripts/menus/new_game.gd")
const Preview := preload("res://scripts/menus/preview.gd")

signal back_requested

var active: bool = true
var preview: Preview = null
## The name field starts with this (the typed name restored when the player comes back to this screen).
var initial_name: String = ""

var _rows: Array[Dictionary] = []
var _row: int = 0
var _default_name: String = ""
var _title_text: String = ""
var _row_labels: Array[Label] = []
var _name_edit: LineEdit = null
var _name_label: Label = null
var _error_label: Label = null
var _built: bool = false


func _init() -> void:
	# Fill the parent through anchors AND offsets (set_anchors_preset alone leaves a zero-size rect).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Subclasses call this once, before the screen enters the tree.
func _setup(title: String, rows: Array[Dictionary], default_name: String) -> void:
	_title_text = title
	_rows = rows
	_default_name = default_name


func _ready() -> void:
	_build()
	_refresh()


## Subclass hook: the typed name passed the rules. Store it, build the product, emit its signal.
## Return false (with a reason through `show_error`) to stay on the screen.
func _on_name_accepted(_name: String) -> bool:
	return true


## Subclass hook: redraw the preview after any change.
func _update_preview() -> void:
	pass


## The row under the cursor: 0..rows-1 are choice rows, `rows` is the name row.
func get_row() -> int:
	return _row


func is_name_active() -> bool:
	return _row == _rows.size()


func get_name_edit() -> LineEdit:
	return _name_edit


func get_error_text() -> String:
	return _error_label.text if _error_label != null else ""


## Every drawn row's text (cursor prefix included), name row last.
func get_row_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for label: Label in _row_labels:
		out.append(label.text)
	if _name_label != null:
		out.append(_name_label.text)
	return out


## Shows `reason` under the rows (empty clears it).
func show_error(reason: String) -> void:
	if _error_label != null:
		_error_label.text = reason


## Every Label, LineEdit placeholder and text on the screen (for the "no temperament, no stat" scans).
func get_all_text() -> String:
	var out: String = ""
	for node: Node in find_children("*", "Label", true, false):
		out += (node as Label).text + "\n"
	if _name_edit != null:
		out += _name_edit.placeholder_text + "\n" + _name_edit.text + "\n"
	return out


func set_active(value: bool) -> void:
	active = value
	if _name_edit != null:
		if value and is_name_active():
			_name_edit.grab_focus()
			_name_edit.edit()
		elif not value:
			_name_edit.release_focus()


func _input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree() or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if is_name_active():
		_input_name(key_event)
	else:
		_input_rows(key_event)


func _input_rows(event: InputEventKey) -> void:
	var action: StringName = &""
	for candidate: StringName in [&"move_up", &"move_down", &"move_left", &"move_right", &"confirm", &"interact", &"cancel"]:
		if event.is_action(candidate):
			action = candidate
			break
	if action == &"":
		return
	get_viewport().set_input_as_handled()
	if event.echo or not event.pressed:
		return
	match action:
		&"move_up":
			_go_to_row(posmod(_row - 1, _rows.size() + 1))
		&"move_down", &"confirm", &"interact":
			_go_to_row(posmod(_row + 1, _rows.size() + 1))
		&"move_left":
			_cycle(-1)
		&"move_right":
			_cycle(1)
		&"cancel":
			_back()


func _input_name(event: InputEventKey) -> void:
	# Only Enter, Esc and the arrow keys: WASD and E are letters in a name.
	# The RELEASE of each of these is consumed as well: a key-up reaching the focused LineEdit (typically the
	# release of the arrow key that moved the focus here) makes it stop editing, and then typed letters are
	# ignored (found by the real-keyboard playthrough; a key-down-only test could not see it).
	var code: Key = event.physical_keycode
	var is_enter: bool = code == KEY_ENTER or code == KEY_KP_ENTER
	var is_esc: bool = code == KEY_ESCAPE
	var is_up: bool = code == KEY_UP
	var is_down: bool = code == KEY_DOWN
	if not (is_enter or is_esc or is_up or is_down):
		return
	get_viewport().set_input_as_handled()
	if event.echo or not event.pressed:
		return
	if is_enter:
		_submit_name()
	elif is_down:
		_go_to_row(0)  # the rows wrap: past the name row comes the first row
	else:
		_go_to_row(_rows.size() - 1 if not _rows.is_empty() else 0)


func _submit_name() -> void:
	var checked: Dictionary = NewGame.check_name(_name_edit.text, _default_name)
	if not checked["ok"]:
		show_error(checked["reason"])
		return
	show_error("")
	_on_name_accepted(checked["name"])


func _cycle(dir: int) -> void:
	if _row < _rows.size():
		(_rows[_row]["cycle"] as Callable).call(dir)
		_refresh()


func _go_to_row(row: int) -> void:
	_row = row
	show_error("")
	_refresh()
	if is_name_active():
		_name_edit.grab_focus()
		_name_edit.edit()  # focus alone is not editing: without this a keyboard-navigated field ignores typing
		_name_edit.caret_column = _name_edit.text.length()
	else:
		_name_edit.release_focus()


func _back() -> void:
	back_requested.emit()


func _build() -> void:
	if _built:
		return
	_built = true
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = MenuStyle.BACKDROP_COLOR
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(columns)
	preview = Preview.new()
	columns.add_child(preview)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var title := Label.new()
	title.text = _title_text
	MenuStyle.style_label(title, MenuStyle.ACCENT_COLOR)
	box.add_child(title)
	for i: int in _rows.size():
		var label := Label.new()
		MenuStyle.style_label(label)
		box.add_child(label)
		_row_labels.append(label)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_row)
	_name_label = Label.new()
	MenuStyle.style_label(_name_label)
	name_row.add_child(_name_label)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.placeholder_text = _default_name
	_name_edit.max_length = NewGame.MAX_NAME_LENGTH
	_name_edit.custom_minimum_size = Vector2(96, 0)
	if not MenuStyle.art_font_active():
		_name_edit.add_theme_font_size_override("font_size", MenuStyle.FONT_SIZE)
	_name_edit.add_theme_color_override("font_color", MenuStyle.BODY_COLOR)
	_name_edit.add_theme_color_override("font_placeholder_color", MenuStyle.DISABLED_COLOR)
	_name_edit.add_theme_color_override("caret_color", MenuStyle.ACCENT_COLOR)
	_name_edit.focus_mode = Control.FOCUS_ALL
	_name_edit.context_menu_enabled = false
	if not initial_name.is_empty():
		_name_edit.text = initial_name
	name_row.add_child(_name_edit)
	_error_label = Label.new()
	MenuStyle.style_label(_error_label, MenuStyle.ACCENT_COLOR)
	box.add_child(_error_label)
	var hint := Label.new()
	hint.text = "Up/Down: row   Left/Right: change\nEnter: next   Esc: back"
	MenuStyle.style_label(hint, MenuStyle.DISABLED_COLOR)
	box.add_child(hint)


func _refresh() -> void:
	for i: int in _rows.size():
		var at_cursor: bool = i == _row
		var text: String = String((_rows[i]["text"] as Callable).call())
		_row_labels[i].text = (MenuStyle.CURSOR_PREFIX if at_cursor else MenuStyle.NO_CURSOR_PREFIX) \
				+ "%s  < %s >" % [_rows[i]["label"], text]
		MenuStyle.style_label(_row_labels[i], MenuStyle.ACCENT_COLOR if at_cursor else MenuStyle.BODY_COLOR)
	var on_name: bool = is_name_active()
	_name_label.text = (MenuStyle.CURSOR_PREFIX if on_name else MenuStyle.NO_CURSOR_PREFIX) + "Name"
	MenuStyle.style_label(_name_label, MenuStyle.ACCENT_COLOR if on_name else MenuStyle.BODY_COLOR)
	_update_preview()
