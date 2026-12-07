## Dialogue box view (foundation T11, DECISIONS D-025): PRESENTATION ONLY (spec 01 §4). It shows
## what the UI facade (scripts/core/ui.gd) tells it and reads no input, no queue and no state.
## The dialogue lane may restyle or replace this scene (portraits, focused encounter views)
## as long as it keeps these methods.
##
## Script on the root of scenes/ui/dialogue_box.tscn, a full-rect Control (mouse ignore):
##  - LinePanel: the bottom panel (480x270 viewport: full width minus 8 px margins, 72 px tall)
##    with a Speaker label, a Body label (autowrap, at most 3 lines) and an advance hint
##    (a small triangle drawn in code, so it never depends on a font glyph).
##  - ChoicePanel: a small panel just above the bottom-right corner of LinePanel, one label per
##    option ("1. Yes"); the highlighted option is prefixed with "> " in the accent color.
## Both start hidden. Placeholder look: soft dark plum panels with a 1 px light warm border,
## Monogram at 16 px (art-pass-1 T16; the engine's default font at 10 px before), warm yellow speaker names and cursor.
## Child nodes are looked up by path on use (not @onready), so it works before entering the tree.
## Reference it as `const DialogueBox := preload("res://scripts/dialogue/dialogue_box.gd")`.
extends Control

const TEXT_COLOR: Color = Color(0.96, 0.94, 0.9, 1.0)
const ACCENT_COLOR: Color = Color(1.0, 0.84, 0.45, 1.0)
## art-pass-1 T16 (the Monogram 16 trial): was 10. The font itself comes from the theme `ui.gd` sets on this box.
const FONT_SIZE: int = 16
## Options 1-4 show their number key.
const NUMBERED_OPTIONS: int = 4
const CURSOR_PREFIX: String = "> "
const NO_CURSOR_PREFIX: String = "  "
## The line panel's height and its distance from the screen edge when it is anchored to the top (T19).
const LINE_PANEL_HEIGHT: float = 72.0
const TOP_MARGIN: float = 6.0

var _options: PackedStringArray = PackedStringArray()
var _cursor: int = -1
var _top_anchored: bool = false


func _ready() -> void:
	_hint().draw.connect(_draw_hint)


## Moves the line panel to the top of the screen (and the choice panel just below it, at the right) or back to the bottom.
## Additive (art-pass-1 T19, the PD-1 trial: the UI shows a dialogue about something in the lower half of the view at the
## top, so the panel does not cover it). The panel keeps its size, margins and text.
func set_top_anchored(on: bool) -> void:
	_top_anchored = on
	var line: Control = _line_panel()
	var choice: Control = _choice_panel()
	if on:
		line.anchor_top = 0.0
		line.anchor_bottom = 0.0
		line.offset_top = TOP_MARGIN
		line.offset_bottom = TOP_MARGIN + LINE_PANEL_HEIGHT
		line.grow_vertical = Control.GROW_DIRECTION_END
		choice.anchor_top = 0.0
		choice.anchor_bottom = 0.0
		choice.offset_top = TOP_MARGIN + LINE_PANEL_HEIGHT + 4.0
		choice.offset_bottom = choice.offset_top
		choice.grow_vertical = Control.GROW_DIRECTION_END
	else:
		line.anchor_top = 1.0
		line.anchor_bottom = 1.0
		line.offset_top = -78.0
		line.offset_bottom = -6.0
		line.grow_vertical = Control.GROW_DIRECTION_BEGIN
		choice.anchor_top = 1.0
		choice.anchor_bottom = 1.0
		choice.offset_top = -82.0
		choice.offset_bottom = -82.0
		choice.grow_vertical = Control.GROW_DIRECTION_BEGIN


func is_top_anchored() -> bool:
	return _top_anchored


## Shows one line. An empty `speaker` hides the name row.
func show_line(speaker: String, text: String) -> void:
	_speaker().text = speaker
	_speaker().visible = not speaker.is_empty()
	_body().text = text
	_line_panel().visible = true


func hide_line() -> void:
	_line_panel().visible = false
	_speaker().text = ""
	_body().text = ""


## Shows `options` with option `cursor` (0-based) highlighted.
func show_choices(options: PackedStringArray, cursor: int) -> void:
	_clear_options()
	_options = options.duplicate()
	for i: int in _options.size():
		var label := Label.new()
		label.name = "Option%d" % (i + 1)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		_option_list().add_child(label)
	_choice_panel().visible = true
	set_cursor(cursor)


## Moves the highlight to option `cursor` (0-based).
func set_cursor(cursor: int) -> void:
	_cursor = cursor
	var list: VBoxContainer = _option_list()
	for i: int in list.get_child_count():
		var label: Label = list.get_child(i) as Label
		var number: String = "%d. " % (i + 1) if i < NUMBERED_OPTIONS else "   "
		label.text = (CURSOR_PREFIX if i == cursor else NO_CURSOR_PREFIX) + number + _options[i]
		label.add_theme_color_override("font_color", ACCENT_COLOR if i == cursor else TEXT_COLOR)


func hide_choices() -> void:
	_choice_panel().visible = false
	_clear_options()
	_options = PackedStringArray()
	_cursor = -1


# --- Queries (tests, debug) ---

func is_line_visible() -> bool:
	return _line_panel().visible


func is_choices_visible() -> bool:
	return _choice_panel().visible


func get_speaker_text() -> String:
	return _speaker().text


func is_speaker_visible() -> bool:
	return _speaker().visible


func get_body_text() -> String:
	return _body().text


## The option labels as shown (cursor prefix, number, text).
func get_option_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for child: Node in _option_list().get_children():
		out.append((child as Label).text)
	return out


func get_highlighted_index() -> int:
	return _cursor


# --- Internals ---

func _line_panel() -> Control:
	return $LinePanel


func _speaker() -> Label:
	return $LinePanel/Margin/VBox/Speaker


func _body() -> Label:
	return $LinePanel/Margin/VBox/Body


func _hint() -> Control:
	return $LinePanel/Hint


func _choice_panel() -> Control:
	return $ChoicePanel


func _option_list() -> VBoxContainer:
	return $ChoicePanel/Margin/Options


func _clear_options() -> void:
	var list: VBoxContainer = _option_list()
	for child: Node in list.get_children():
		list.remove_child(child)
		child.free()


func _draw_hint() -> void:
	var hint: Control = _hint()
	var s: Vector2 = hint.size
	hint.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x * 0.5, s.y)]), ACCENT_COLOR)
