## The Monogram 16 trial in the UI (art-pass-1 T16): dialogue line, choices, speech bubble and toast all use Monogram
## at the integer size 16 with antialiasing, hinting and subpixel positioning off (the font's import settings); a
## dog's bubble sits just above its 16x16 head and a person's stays above the head; the 464x72 panel still holds
## speaker plus three lines and four choices; and every real dialogue string fits three lines (the T15 numbers, kept
## as a regression check). Needs the import step (docs/lanes/art.md): without it exactly one test fails with one
## message and the rest stand down. Every test uses a FRESH ui.gd (never the UI autoload).
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const UiFont := preload("res://assets/ui/ui_font.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const DialogueBox := preload("res://scripts/dialogue/dialogue_box.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")

const DATA_FILES: Array[String] = [
	"res://data/dialogue/house.json", "res://data/dialogue/neighborhood.json", "res://data/dialogue/puppy.json",
	"res://data/encounters/emma_cooper/dialogue.json", "res://data/npcs/emma.json",
]
## A long, player-chosen name: the real name is typed in play (the data says {puppy}).
const LONG_NAME: String = "Maximilian12"
const TEXT_WIDTH: float = 440.0  # 464 panel - 8 - 16 margins
const PANEL_CONTENT_H: float = 64.0  # 72 - 4 - 4


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _imported() -> bool:
	return ImportCheck.is_imported(UiFont.FONT_PATH)


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestUI"
	_tree().root.add_child(ui)
	return ui


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## True when the label draws with Monogram at 16 through its theme chain.
func _is_monogram_16(label: Label) -> bool:
	var font: Font = label.get_theme_font("font")
	return font != null and font.resource_path == UiFont.FONT_PATH and label.get_theme_font_size("font_size") == 16


func _lines_needed(text: String, font: Font) -> int:
	var p := TextParagraph.new()
	p.add_string(text, font, 16)
	p.width = TEXT_WIDTH
	return p.get_line_count()


func _collect(v: Variant, into: Array) -> void:
	if v is Dictionary:
		for k in v:
			if k == "text" or k == "lines":
				var t: Variant = v[k]
				if t is String:
					into.append(t)
				elif t is Array:
					for part in t:
						if part is String:
							into.append(part)
			else:
				_collect(v[k], into)
	elif v is Array:
		for e in v:
			_collect(e, into)


## Reports a missing import once, naming the file and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports([UiFont.FONT_PATH])
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


func test_the_font_is_monogram_with_the_pixel_flags_off() -> void:
	if not _imported():
		return
	var font: FontFile = UiFont.font() as FontFile
	assert_true(font != null, "Monogram loads")
	assert_eq(font.resource_path, UiFont.FONT_PATH)
	assert_eq(font.antialiasing, TextServer.FONT_ANTIALIASING_NONE, "antialiasing off")
	assert_eq(font.hinting, TextServer.HINTING_NONE, "hinting off")
	assert_eq(font.subpixel_positioning, TextServer.SUBPIXEL_POSITIONING_DISABLED, "subpixel positioning off")
	assert_eq(UiFont.SIZE, 16, "the integer size")
	assert_eq(UIScript.FONT_SIZE, 16, "ui.gd uses the same size")
	assert_eq(DialogueBox.FONT_SIZE, 16, "the dialogue box choice labels use it too")
	var theme: Theme = UiFont.theme()
	assert_true(theme != null)
	assert_eq(theme.default_font, font as Font)
	assert_eq(theme.default_font_size, 16)


func test_bubble_and_toast_use_monogram_16() -> void:
	if not _imported():
		return
	var ui: UIScript = _ui()
	var node := Node2D.new()
	_tree().root.add_child(node)
	ui.bubble(node, "Hi there!", 5.0)
	var bubble: Control = ui.get_bubble(node)
	assert_true(_is_monogram_16(bubble.get_child(0) as Label), "bubble text")
	ui.toast("Saved", 5.0)
	var toast: Control = ui.get_node("UILayer/Toast")
	assert_true(_is_monogram_16(toast.get_child(0) as Label), "toast text")
	node.free()
	ui.free()


func test_dialogue_line_and_choices_use_monogram_16() -> void:
	if not _imported():
		return
	var ui: UIScript = _ui()
	ui.call("_ensure_built")
	var box: DialogueBox = ui.get_dialogue_box() as DialogueBox
	box.show_line("Emma", "Oh, hi there! Lovely day for a walk.")
	box.show_choices(PackedStringArray(["Yes", "No", "Maybe", "Later"]), 0)
	await _frames(2)
	assert_true(_is_monogram_16(box.get_node("LinePanel/Margin/VBox/Speaker") as Label), "speaker")
	assert_true(_is_monogram_16(box.get_node("LinePanel/Margin/VBox/Body") as Label), "body")
	var options: VBoxContainer = box.get_node("ChoicePanel/Margin/Options")
	assert_eq(options.get_child_count(), 4)
	for option in options.get_children():
		assert_true(_is_monogram_16(option as Label), option.name)
	ui.free()


func test_a_node_without_a_visual_keeps_the_old_bubble_height() -> void:
	var plain := Node2D.new()
	assert_eq(UIScript.bubble_bottom_of(plain), UIScript.BUBBLE_BOTTOM)
	plain.free()
	assert_eq(UIScript.bubble_bottom_of(null), UIScript.BUBBLE_BOTTOM)
	assert_eq(UIScript.BUBBLE_BOTTOM, -27.0, "the constant itself is unchanged")


func test_a_person_keeps_the_bubble_above_the_head_and_a_dog_gets_it_just_above_the_dog() -> void:
	var player: Node = PlayerScene.instantiate()
	var dog: Node = DogScene.instantiate()
	assert_eq(UIScript.bubble_bottom_of(player), -27.0, "a 16x32 person: head top at -24, three pixels of air, as before")
	assert_eq(UIScript.bubble_bottom_of(dog), -11.0, "a 16x16 dog: head top at -8, three pixels of air, not one tile high")
	player.free()
	dog.free()


func test_a_dog_bubble_is_placed_by_its_own_picture_and_follows_it() -> void:
	if not _imported():
		return
	var ui: UIScript = _ui()
	var dog: Node2D = DogScene.instantiate()
	dog.position = Vector2(100, 100)
	_tree().root.add_child(dog)
	ui.bubble(dog, "Woof", 5.0)
	var b: Control = ui.get_bubble(dog)
	assert_eq(b.global_position.y + b.size.y, dog.global_position.y - 11.0, "its bottom is 11 px above the dog's origin (3 px above the head)")
	assert_true(b.size.y <= 16.0, "a one-line bubble is at most 16 px tall with Monogram 16 (%s)" % b.size)
	dog.free()
	ui.free()


## T15 measured Emma's greeting at 246 px on one line (480 px screen): a bubble now wraps at 176 px and keeps its
## bottom edge where it was, however many lines it has.
func test_a_long_bubble_wraps_at_176_px_and_keeps_its_bottom_edge() -> void:
	if not _imported():
		return
	var ui: UIScript = _ui()
	var node := Node2D.new()
	node.position = Vector2(100, 100)
	_tree().root.add_child(node)
	ui.bubble(node, "Hi!", 5.0)
	var short: Control = ui.get_bubble(node)
	assert_eq(short.size.y, 16.0, "one line, 13 px of text and 3 of margin")
	assert_true(short.size.x < UIScript.BUBBLE_MAX_WIDTH, "a short bubble is not stretched")
	assert_eq(short.position.y + short.size.y, UIScript.BUBBLE_BOTTOM, "bottom edge, one line")
	ui.bubble(node, "Aww, is that your puppy? He's adorable!", 5.0)
	var emma: Control = ui.get_bubble(node)
	assert_eq(emma.size.x, UIScript.BUBBLE_MAX_WIDTH, "wrapped at the limit")
	assert_eq(emma.size.y, 32.0, "two lines")
	assert_eq(emma.position.y + emma.size.y, UIScript.BUBBLE_BOTTOM, "bottom edge, two lines")
	assert_eq(emma.position.x + emma.size.x * 0.5, 0.0, "still centred on the node")
	ui.bubble(node, "word ".repeat(30).strip_edges(), 5.0)
	var long: Control = ui.get_bubble(node)
	assert_eq(long.size.x, UIScript.BUBBLE_MAX_WIDTH)
	assert_true(long.size.y > 32.0, "more lines, taller")
	assert_eq(long.position.y + long.size.y, UIScript.BUBBLE_BOTTOM, "bottom edge, many lines")
	node.free()
	ui.free()


func test_the_panel_holds_speaker_plus_three_lines_and_four_choices() -> void:
	if not _imported():
		return
	var ui: UIScript = _ui()
	ui.call("_ensure_built")
	var box: DialogueBox = ui.get_dialogue_box() as DialogueBox
	var three_lines: String = "word ".repeat(38).strip_edges()  # 189 characters: three lines of at most 73
	box.show_line("Emma", three_lines)
	box.show_choices(PackedStringArray(["Yes", "No", "Maybe", "Later"]), 0)
	await _frames(3)
	var body: Label = box.get_node("LinePanel/Margin/VBox/Body") as Label
	assert_eq(body.get_line_count(), 3, "three wrapped lines")
	assert_eq(body.get_visible_line_count(), 3, "all three are visible")
	var panel: Control = box.get_node("LinePanel")
	assert_eq(panel.size.y, 72.0, "the panel is still 72 px tall")
	var stack: Control = box.get_node("LinePanel/Margin/VBox")
	assert_true(stack.get_combined_minimum_size().y <= PANEL_CONTENT_H, "speaker + 3 lines need %.0f of %.0f px" % [stack.get_combined_minimum_size().y, PANEL_CONTENT_H])
	var choices: Control = box.get_node("ChoicePanel")
	assert_true(choices.get_combined_minimum_size().y <= 70.0, "four choices stay small (%.0f px)" % choices.get_combined_minimum_size().y)
	assert_true(choices.get_global_rect().position.y >= 0.0, "the choice panel stays on screen")
	assert_false(choices.get_global_rect().intersects(panel.get_global_rect()), "the choice panel sits above the line panel")
	ui.free()


func test_every_real_dialogue_string_fits_three_lines_even_with_a_long_puppy_name() -> void:
	if not _imported():
		return
	var font: Font = UiFont.font()
	var texts: Array = []
	for path in DATA_FILES:
		_collect(JSON.parse_string(FileAccess.get_file_as_string(path)), texts)
	assert_true(texts.size() > 80, "the scan found the real data (%d strings)" % texts.size())
	var most: int = 0
	for t: String in texts:
		var n: int = _lines_needed(t.replace("{puppy}", LONG_NAME), font)
		most = maxi(most, n)
		assert_true(n <= 3, "%d lines: %s" % [n, t.left(70)])
	assert_true(most >= 2, "the longest lines wrap (the check is not vacuous)")


func test_the_dialogue_box_keeps_its_method_set_and_size() -> void:
	var box: Control = (load("res://scenes/ui/dialogue_box.tscn") as PackedScene).instantiate()
	for method in ["show_line", "hide_line", "show_choices", "set_cursor", "hide_choices", "is_line_visible", "is_choices_visible",
			"get_speaker_text", "get_body_text", "get_option_texts", "get_highlighted_index"]:
		assert_true(box.has_method(method), method)
	assert_eq(box.get_node("LinePanel").offset_bottom - box.get_node("LinePanel").offset_top, 72.0, "464x72 panel unchanged")
	assert_eq(box.get_node("LinePanel").offset_left, 8.0)
	assert_eq(box.get_node("LinePanel").offset_right, -8.0)
	box.free()


## QA: the encounter's observe toast is one long line (up to about 820 px in Monogram 16 on a 480 px view), so the
## toast wraps inside the view; a later short toast goes back to one line.
func test_a_long_toast_wraps_inside_the_view_and_a_short_one_stays_on_one_line() -> void:
	if not _imported():
		return
	var ui: UIScript = _ui()
	var long_text: String = "Biscuit sniffs at Cooper and Cooper wags his tail right back at Biscuit, they are about three steps away from you now."
	assert_true(long_text.length() >= 110)
	ui.toast(long_text, 5.0)
	await _frames(2)
	var toast: Control = ui.get_node("UILayer/Toast")
	var rect: Rect2 = toast.get_global_rect()
	assert_true(rect.size.x <= UIScript.TOAST_MAX_WIDTH, "no wider than %s (%s)" % [UIScript.TOAST_MAX_WIDTH, rect.size.x])
	assert_true(rect.position.x >= 0.0 and rect.end.x <= 480.0, "inside the 480 px view: %s" % rect)
	assert_true(rect.size.y > 16.0, "it wrapped to more than one line (%s px tall)" % rect.size.y)
	assert_eq((toast.get_child(0) as Label).get_line_count() > 1, true)
	ui.toast("Saved", 5.0)
	await _frames(2)
	rect = toast.get_global_rect()
	assert_eq(rect.size.y, 16.0, "a short toast is one line again")
	assert_true(rect.size.x < 100.0, "and narrow (%s)" % rect.size.x)
	ui.free()
