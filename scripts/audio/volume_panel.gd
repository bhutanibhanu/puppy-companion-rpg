## VolumePanel (audio-m1 T9): the Settings screen with the two volume sliders. Keyboard only, in the menus' own
## style (`MenuStyle`). The title's Settings and the pause menu's Settings both open it through
## `OpeningFlow.open_settings(source)`.
##
## Rows: Music, Sound effects, Back. Each slider row reads `Music            [#######---]  7`. The level is an
## integer 0 to 10 (0 is off), see `AudioLevels`.
## Keys, read in `_input` and marked handled (so the list underneath, which the flow made inactive, and the
## player never see them): `move_up` / `move_down` change the row (a `menu_move` sound), `move_left` /
## `move_right` change the level of the row by one (on the Sound effects row that plays `menu_move`, so the
## slider is audible; on the Music row the music itself is the feedback), `cancel` closes (`menu_back`),
## `confirm` / `interact` on Back closes (`menu_back`). A held key's echoes do nothing.
## A change goes through `audio.set_level(channel, level)`: the bus changes at once and the level is saved to
## `user://settings.cfg` (this is a settings file, not a save game: spec 07 §1 still defers saving the game).
##
## Input lock: it takes the reason `settings` when it opens and releases exactly that reason when it closes
## or is freed while open (never another reason, so over the pause menu `pause` stays held). It runs
## PROCESS_MODE_ALWAYS because it opens over the paused tree (D-088).
##
## `audio` is anything with `get_level(channel) -> int`, `set_level(channel, level) -> int` and
## `play_menu_sound(id) -> bool` (the AudioDirector). Null: the panel opens and shows nothing it can change.
## Reference it as `const VolumePanel := preload("res://scripts/audio/volume_panel.gd")` (D-017).
extends Node

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const AudioLevels := preload("res://scripts/audio/audio_levels.gd")

const LOCK_REASON: String = "settings"
## Above the title and the pause menu (MenuStyle.MENU_LAYER, 12), below the Credits panel (20).
const LAYER: int = MenuStyle.MENU_LAYER + 1
const ROW_MUSIC: int = 0
const ROW_SFX: int = 1
const ROW_BACK: int = 2
const ROW_LABELS: Array[String] = ["Music", "Sound effects", "Back"]
const LABEL_WIDTH: int = 15

signal closed

## The AudioDirector (or a stand-in). Set before `open()`.
var audio: Node = null

var _open: bool = false
var _row: int = ROW_MUSIC
var _layer: CanvasLayer = null
var _labels: Array[Label] = []


func _init() -> void:
	name = "VolumePanel"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	if _open:
		_release()


func is_open() -> bool:
	return _open


## The row under the cursor: ROW_MUSIC, ROW_SFX or ROW_BACK.
func get_row() -> int:
	return _row


## The text of each drawn row (cursor prefix included), for tests and screen-text scans.
func get_row_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for label: Label in _labels:
		out.append(label.text)
	return out


## Shows the panel with the cursor on Music and takes the `settings` input lock. False when already open.
func open() -> bool:
	if _open:
		return false
	_open = true
	_row = ROW_MUSIC
	GameState.push_input_lock(LOCK_REASON)
	var made: Dictionary = MenuStyle.make_layer("SettingsLayer")
	_layer = made["layer"]
	# One above the menus' layer: the title (an opaque backdrop on MENU_LAYER) must not cover this panel, and
	# layers with the same index have no guaranteed order (found in a movie-mode capture).
	_layer.layer = LAYER
	var root: Control = made["root"]
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.75)  # stronger than the pause menu's: over the title the menu behind must recede
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "Settings"
	MenuStyle.style_label(heading, MenuStyle.ACCENT_COLOR)
	column.add_child(heading)
	for i: int in ROW_LABELS.size():
		var label := Label.new()
		MenuStyle.style_label(label)
		column.add_child(label)
		_labels.append(label)
	var hint := Label.new()
	hint.text = "Left / Right: change    Esc: back"
	MenuStyle.style_label(hint, MenuStyle.DISABLED_COLOR)
	column.add_child(hint)
	add_child(_layer)
	_redraw()
	return true


## Closes the panel: the layer goes, the `settings` lock is released once, `closed` is emitted.
func close() -> void:
	if not _open:
		return
	_release()
	closed.emit()


func _release() -> void:
	_open = false
	if is_instance_valid(_layer):
		remove_child(_layer)
		_layer.queue_free()
	_layer = null
	_labels.clear()
	GameState.pop_input_lock(LOCK_REASON)


func _input(event: InputEvent) -> void:
	if not _open:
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
			_move_row(-1)
		&"move_down":
			_move_row(1)
		&"move_left":
			_change(-1)
		&"move_right":
			_change(1)
		&"confirm", &"interact":
			if _row == ROW_BACK:
				_sound("menu_back")
				close()
		&"cancel":
			_sound("menu_back")
			close()


func _action_of(event: InputEvent) -> StringName:
	for action: StringName in [&"move_up", &"move_down", &"move_left", &"move_right", &"confirm", &"interact", &"cancel"]:
		if event.is_action(action):
			return action
	return &""


func _move_row(dir: int) -> void:
	_row = posmod(_row + dir, ROW_LABELS.size())
	_sound("menu_move")
	_redraw()


## Moves the level of the slider row under the cursor by `delta`. Nothing on Back, nothing past 0 or 10.
func _change(delta: int) -> void:
	var channel: String = _channel_of(_row)
	if channel == "" or audio == null:
		return
	var before: int = audio.get_level(channel)
	var after: int = audio.set_level(channel, before + delta)
	if after != before and _row == ROW_SFX:
		_sound("menu_move")  # the Sound effects slider is heard at its new level
	_redraw()


func _channel_of(row: int) -> String:
	match row:
		ROW_MUSIC:
			return AudioLevels.CHANNEL_MUSIC
		ROW_SFX:
			return AudioLevels.CHANNEL_SFX
	return ""


func _sound(id: String) -> void:
	if audio != null and audio.has_method("play_menu_sound"):
		audio.play_menu_sound(id)


## `[#######---]` for a level 0 to 10.
static func bar(level: int) -> String:
	var n: int = clampi(level, AudioLevels.MIN_LEVEL, AudioLevels.MAX_LEVEL)
	return "[" + "#".repeat(n) + "-".repeat(AudioLevels.MAX_LEVEL - n) + "]"


func _redraw() -> void:
	for i: int in _labels.size():
		var at_cursor: bool = i == _row
		var text: String = MenuStyle.CURSOR_PREFIX if at_cursor else MenuStyle.NO_CURSOR_PREFIX
		var channel: String = _channel_of(i)
		if channel == "":
			text += ROW_LABELS[i]
		else:
			var level: int = audio.get_level(channel) if audio != null else 0
			text += "%s %s %2d" % [ROW_LABELS[i].rpad(LABEL_WIDTH), bar(level), level]
		_labels[i].text = text
		_labels[i].add_theme_color_override("font_color", MenuStyle.ACCENT_COLOR if at_cursor else MenuStyle.BODY_COLOR)
