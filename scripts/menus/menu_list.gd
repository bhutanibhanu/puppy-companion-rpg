## MenuList (opening-flow T5): a keyboard list that supports disabled entries, in the dialogue
## panel's style. Used by the title screen and the pause menu.
##
## Keys, read in `_input` and marked handled so nothing underneath sees them (the same rule as the UI
## facade): `move_up` / `move_down` move the cursor to the previous / next ENABLED entry (wrapping;
## a disabled entry is skipped), `confirm` or `interact` emits `chosen(id)` for the entry under the
## cursor, `cancel` emits `cancelled` only when `allow_cancel` is true (otherwise it is left alone).
## A held key's echoes are consumed and do nothing. A disabled entry is never emitted. An
## all-disabled (or empty) list has no cursor and emits nothing, and does not crash.
## `active` false makes the list ignore every key (a screen on top of it owns the keyboard).
##
## The selection logic is `ListState` (pure, tested without a scene). The node only draws it.
## Reference it as `const MenuList := preload("res://scripts/menus/menu_list.gd")` (D-017).
extends PanelContainer

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const Self := preload("res://scripts/menus/menu_list.gd")

signal chosen(id: String)
signal cancelled
## The cursor moved to another entry (a real change by `move_up` / `move_down`; never at construction
## or from `select()`). `id` is the entry now under the cursor. Added by audio-m1 (menu_move sound).
signal moved(id: String)

## Allow `cancel` (Esc) to emit `cancelled`.
@export var allow_cancel: bool = false
## false = ignore every key.
var active: bool = true:
	set(value):
		active = value
		set_process_input(value)

var _state: ListState = ListState.new()
var _labels: Array[Label] = []
var _box: VBoxContainer = null


## Pure selection state: items {id, label, enabled}, a cursor index (-1 = none).
class ListState extends RefCounted:
	var items: Array[Dictionary] = []
	var cursor: int = -1

	## Replaces the items and puts the cursor on the first enabled one (or -1).
	func set_items(new_items: Array[Dictionary]) -> void:
		items = new_items.duplicate(true)
		cursor = _first_enabled()

	## Moves to the next (dir 1) or previous (dir -1) enabled item, wrapping. No enabled item: -1.
	func move(dir: int) -> void:
		if _first_enabled() == -1:
			cursor = -1
			return
		var n: int = items.size()
		var at: int = cursor if cursor != -1 else (n - 1 if dir > 0 else 0)
		for i: int in n:
			at = posmod(at + dir, n)
			if items[at]["enabled"]:
				cursor = at
				return

	## The id under the cursor, or "" when there is no enabled item under it.
	func confirm() -> String:
		if cursor < 0 or cursor >= items.size() or not items[cursor]["enabled"]:
			return ""
		return items[cursor]["id"]

	func select(id: String) -> bool:
		for i: int in items.size():
			if items[i]["id"] == id and items[i]["enabled"]:
				cursor = i
				return true
		return false

	func _first_enabled() -> int:
		for i: int in items.size():
			if items[i]["enabled"]:
				return i
		return -1


func _init() -> void:
	add_theme_stylebox_override("panel", MenuStyle.panel_style())
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process_input(active)
	_redraw()


## Sets the entries: [{"id": String, "label": String, "enabled": bool}, ...] (enabled defaults to true).
func set_items(items: Array[Dictionary]) -> void:
	var clean: Array[Dictionary] = []
	for item: Dictionary in items:
		clean.append({"id": String(item["id"]), "label": String(item["label"]), "enabled": typeof(item.get("enabled", true)) == TYPE_BOOL and item.get("enabled", true)})
	_state.set_items(clean)
	_redraw()


func get_items() -> Array[Dictionary]:
	return _state.items.duplicate(true)


## The id under the cursor ("" if none).
func get_current_id() -> String:
	return _state.confirm()


func get_cursor() -> int:
	return _state.cursor


func select(id: String) -> bool:
	var found: bool = _state.select(id)
	_redraw()
	return found


## Text of each drawn row (cursor prefix included), for tests and the screen-text scans.
func get_row_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for label: Label in _labels:
		out.append(label.text)
	return out


func _input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree():
		return
	var action: StringName = _action_of(event)
	if action == &"":
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if not event.is_pressed():
		return
	match action:
		&"move_up":
			_move_cursor(-1)
		&"move_down":
			_move_cursor(1)
		&"confirm", &"interact":
			var id: String = _state.confirm()
			if not id.is_empty():
				chosen.emit(id)
		&"cancel":
			cancelled.emit()


## Moves the cursor and emits `moved` only when it landed on a different entry.
func _move_cursor(dir: int) -> void:
	var before: int = _state.cursor
	_state.move(dir)
	_redraw()
	if _state.cursor != before and _state.cursor != -1:
		moved.emit(_state.confirm())


## The list's action for `event`, or &"" when the list ignores it (cancel only when allowed).
func _action_of(event: InputEvent) -> StringName:
	for action: StringName in [&"move_up", &"move_down", &"confirm", &"interact"]:
		if event.is_action(action):
			return action
	if allow_cancel and event.is_action(&"cancel"):
		return &"cancel"
	return &""


func _redraw() -> void:
	if _box == null:
		_box = VBoxContainer.new()
		_box.add_theme_constant_override("separation", 2)
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_box)
	for label: Label in _labels:
		_box.remove_child(label)
		label.queue_free()
	_labels.clear()
	for i: int in _state.items.size():
		var item: Dictionary = _state.items[i]
		var label := Label.new()
		var at_cursor: bool = i == _state.cursor
		label.text = (MenuStyle.CURSOR_PREFIX if at_cursor else MenuStyle.NO_CURSOR_PREFIX) + String(item["label"])
		var color: Color = MenuStyle.BODY_COLOR
		if not item["enabled"]:
			color = MenuStyle.DISABLED_COLOR
		elif at_cursor:
			color = MenuStyle.ACCENT_COLOR
		MenuStyle.style_label(label, color)
		_box.add_child(label)
		_labels.append(label)
