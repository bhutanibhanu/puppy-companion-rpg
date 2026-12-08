## The Credits panel (art-pass-1 T17): it shows the true attribution, Esc closes it and releases only its own
## input lock, it emits `closed` once, it reads keyboard only in the dialogue panel's style with Monogram 16, and its
## text (assets/credits/credits.txt) must agree with CREDITS.md on the CC BY group and the changes line, so the
## panel can never say something the credits file does not. Needs the import step (docs/lanes/art.md) for the font:
## without it exactly one test fails with one message and the rest stand down.
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const CreditsPanel := preload("res://assets/credits/credits_panel.gd")
const PanelScene := preload("res://assets/credits/credits_panel.tscn")
const UiFont := preload("res://assets/ui/ui_font.gd")
const UIScript := preload("res://scripts/core/ui.gd")

const CREDITS_MD: String = "res://CREDITS.md"
const CC_BY_URL: String = "https://creativecommons.org/licenses/by/4.0/"
const OTHER_LOCK: String = "t17_other_lock"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _imported() -> bool:
	return ImportCheck.is_imported(UiFont.FONT_PATH)


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _panel() -> CreditsPanel:
	var panel: CreditsPanel = PanelScene.instantiate()
	_tree().root.add_child(panel)
	return panel


func _key(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


## Table rows of CREDITS.md with the eight asset columns: {asset, author, source, licence, version, files, changes, shown}.
func _rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for line in FileAccess.get_file_as_string(CREDITS_MD).split("\n"):
		if not line.begins_with("| "):
			continue
		var cells: PackedStringArray = line.split("|")
		if cells.size() < 10:
			continue
		var c: Array = []
		for i in range(1, cells.size() - 1):
			c.append(cells[i].strip_edges())
		if c.size() != 8 or c[0] == "Asset" or str(c[0]).begins_with("---"):
			continue
		rows.append({"asset": c[0], "author": c[1], "source": c[2], "licence": c[3], "version": c[4], "files": c[5], "changes": c[6], "shown": c[7]})
	return rows


func _cc_by_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in _rows():
		if str(r["licence"]).begins_with("CC BY"):
			out.append(r)
	return out


## The line of credits.txt that starts with `prefix`, or "".
func _line(text: String, prefix: String) -> String:
	for line in text.split("\n"):
		if line.begins_with(prefix):
			return line
	return ""


## Reports a missing import once, naming the file and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports([UiFont.FONT_PATH])
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


# --- Content --------------------------------------------------------------------------------------

func test_the_text_names_the_frakassets_attribution_in_full() -> void:
	var text: String = FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH)
	assert_false(text.is_empty(), "credits.txt is readable")
	for needle in ["Free Pets Pack", "Frakassets", "https://frakassets.itch.io/free-pets-pack", "CC BY 4.0", CC_BY_URL, "Changes:"]:
		assert_has(text, needle)
	assert_has(text, "credit required")


func test_the_text_names_the_cc0_credits() -> void:
	var text: String = FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH)
	for needle in ["Kenney", "cyanowl", "Monogram", "Vinícius Menézio", "CC0 1.0"]:
		assert_has(text, needle)


## The CC BY group: every CC BY row of CREDITS.md names an author, a title, a source and a licence link,
## and the panel text must carry each of them.
func test_the_cc_by_group_in_credits_txt_matches_credits_md() -> void:
	var text: String = FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH)
	var rows: Array[Dictionary] = _cc_by_rows()
	assert_true(rows.size() >= 6, "the scan found the CC BY rows (%d)" % rows.size())
	for r in rows:
		var author_cell: String = r["author"]  # Frakassets, "Free Pets Pack"
		var author: String = author_cell.get_slice(",", 0).strip_edges()
		# The dog rows quote the pack title in the author cell; the discovery rows name it in the version cell.
		var title: String = author_cell.get_slice('"', 1) if '"' in author_cell else str(r["version"]).get_slice(",", 0).strip_edges()
		assert_false(title.is_empty(), "a pack title in " + author_cell)
		assert_has(text, author, "author " + author)
		assert_has(text, title, "title " + title)
		assert_has(text, str(r["source"]), "source " + str(r["source"]))
		assert_has(str(r["licence"]), CC_BY_URL, "the row's own licence link is the CC BY 4.0 one")
		assert_has(text, CC_BY_URL, "the panel text carries the licence link")
	# And the other way round: the panel names no CC BY work that CREDITS.md does not list.
	assert_eq(text.count("CC BY 4.0,"), 1, "one CC BY group in the text")


## The changes line says what CREDITS.md says: redrawn ears, tail, body and outlines for the Retriever, unchanged
## recoloured frames for the placeholders. If CREDITS.md stopped saying "redrawn", the panel must stop saying it.
func test_the_changes_line_matches_what_credits_md_says_about_the_shipped_assets() -> void:
	var text: String = FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH)
	var changes: String = _line(text, "Changes:")
	assert_false(changes.is_empty(), "there is a Changes: line")
	var redrawn: bool = false
	var placeholders: bool = false
	for r in _cc_by_rows():
		var row_changes: String = str(r["changes"])
		if "Redrawn" in row_changes or "redrawn" in row_changes:
			redrawn = true
		if "Frames and outlines unchanged" in row_changes:
			placeholders = true
	assert_true(redrawn, "CREDITS.md says a CC BY asset is redrawn")
	assert_true(placeholders, "CREDITS.md says some CC BY frames are unchanged placeholders")
	for word in ["Retriever", "ears", "tail", "body", "outlines", "redrawn", "recoloured"]:
		assert_has(changes, word, "changes line: " + word)
	assert_has(changes, "unchanged", "the placeholder frames are said to be unchanged")
	assert_has(changes, "fallback dog", "the placeholder fallback dog is named")
	# The Corgi, the Beagle and Cooper are original project art (art-completion), credited as such.
	var original: String = text.substr(text.find("Original art"))
	for dog in ["Corgi", "Beagle", "Cooper"]:
		assert_false(dog in changes, "the original dog is not described as modified pack art: " + dog)
		assert_has(original, dog, "the original dog is in the Original art paragraph: " + dog)
	assert_has(changes, "sit and uneasy", "the new poses")
	# Every dog row of CREDITS.md that is not redrawn is a Shiba placeholder named in the line.
	var discovery_rows: int = 0
	for r in _cc_by_rows():
		var asset: String = str(r["asset"])
		if "redrawn" in asset:
			assert_has(asset, "Retriever", "only the Retriever is redrawn")
		elif str(r["changes"]).begins_with("None (unmodified"):
			discovery_rows += 1  # the discovery animals (world-m2): shown unmodified
		else:
			assert_true("PLACEHOLDER" in str(r["files"]) or "placeholder" in asset.to_lower(), "a non-redrawn CC BY asset is a placeholder or unmodified: " + asset)
	if discovery_rows > 0:
		assert_has(changes, "discovery animals", "the unmodified discovery animals are named")
		assert_has(changes, "unmodified", "and said to be unmodified")
		for animal in ["hedgehog", "cat", "duckling", "frog", "bunny"]:
			assert_has(changes, animal, "discovery animal " + animal)


func test_a_modified_cc0_group_is_named() -> void:
	var md: String = FileAccess.get_file_as_string(CREDITS_MD)
	var text: String = FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH)
	assert_has(md, "modification of CC0 art")
	assert_has(text, "colour grade", "the graded Kenney tiles are said to be graded")


func test_every_cc0_author_in_credits_md_appears_in_the_text() -> void:
	var text: String = FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH)
	var seen: Dictionary = {}
	for r in _rows():
		if str(r["licence"]).begins_with("CC0"):
			var author: String = str(r["author"])
			var name: String = author.get_slice(" ", 0).strip_edges().trim_suffix(",")
			seen[name] = true
	assert_true(seen.size() >= 3, "Kenney, cyanowl and Monogram's author are in CREDITS.md (%s)" % str(seen.keys()))
	for name: String in seen:
		assert_has(text, name, "CC0 author " + name)


# --- Behaviour ------------------------------------------------------------------------------------

func test_open_shows_the_panel_with_the_text_and_takes_the_credits_lock() -> void:
	var panel: CreditsPanel = _panel()
	assert_false(panel.visible, "hidden until opened")
	assert_false(panel.is_open())
	assert_false(GameState.get_input_lock_reasons().has("credits"), "no lock before open")
	panel.open()
	assert_true(panel.visible)
	assert_true(panel.is_open())
	assert_eq(GameState.get_input_lock_reasons().count("credits"), 1, "the lock reason is held once")
	assert_eq(panel.get_text(), FileAccess.get_file_as_string(CreditsPanel.TEXT_PATH))
	assert_eq((panel.get_node("Root/Panel/Margin/VBox/Scroll/Body") as Label).text, panel.get_text(), "the body label shows the text")
	panel.open()  # opening an open panel changes nothing
	assert_eq(GameState.get_input_lock_reasons().count("credits"), 1, "still held once")
	panel.close()
	panel.free()


func test_cancel_closes_emits_closed_once_and_releases_only_its_own_lock() -> void:
	GameState.push_input_lock(OTHER_LOCK)
	var panel: CreditsPanel = _panel()
	var closed_count: Array = [0]
	panel.closed.connect(func() -> void: closed_count[0] += 1)
	panel.open()
	assert_true(GameState.get_input_lock_reasons().has("credits"))
	panel._input(_key(&"cancel"))
	assert_false(panel.is_open(), "Esc closes")
	assert_false(panel.visible)
	assert_eq(closed_count[0], 1, "closed emitted once")
	assert_false(GameState.get_input_lock_reasons().has("credits"), "its lock is released")
	assert_true(GameState.get_input_lock_reasons().has(OTHER_LOCK), "no other lock is popped")
	panel._input(_key(&"cancel"))  # a second Esc with the panel closed does nothing
	panel.close()
	assert_eq(closed_count[0], 1, "still once")
	GameState.pop_input_lock(OTHER_LOCK)
	assert_false(GameState.is_input_locked(), "nothing is left locked")
	panel.free()


func test_a_closed_panel_ignores_keys() -> void:
	var panel: CreditsPanel = _panel()
	panel._input(_key(&"cancel"))
	panel._input(_key(&"move_down"))
	assert_false(panel.is_open())
	assert_false(GameState.is_input_locked())
	panel.free()


func test_freeing_an_open_panel_releases_its_lock() -> void:
	var panel: CreditsPanel = _panel()
	panel.open()
	assert_true(GameState.get_input_lock_reasons().has("credits"))
	panel.free()
	assert_false(GameState.get_input_lock_reasons().has("credits"), "a freed panel never leaves the player locked")


func test_the_arrow_keys_scroll_the_text_and_open_starts_at_the_top() -> void:
	if not _imported():
		return
	var panel: CreditsPanel = _panel()
	panel.open()
	await _frames(3)
	var scroll: ScrollContainer = panel.get_node("Root/Panel/Margin/VBox/Scroll")
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	assert_true(bar.max_value > scroll.size.y, "the text is longer than the panel and scrolls (%s of %s)" % [bar.max_value, scroll.size.y])
	assert_eq(scroll.scroll_vertical, 0, "starts at the top")
	panel._input(_key(&"move_down"))
	assert_eq(scroll.scroll_vertical, CreditsPanel.SCROLL_STEP, "one Down moves one step")
	panel._input(_key(&"move_up"))
	assert_eq(scroll.scroll_vertical, 0, "one Up moves back")
	panel._input(_key(&"move_up"))
	assert_eq(scroll.scroll_vertical, 0, "never above the top")
	panel._input(_key(&"move_down"))
	panel.close()
	panel.open()
	assert_eq(scroll.scroll_vertical, 0, "reopening starts at the top")
	panel.close()
	panel.free()


func test_the_panel_is_keyboard_only() -> void:
	var panel: CreditsPanel = _panel()
	var stack: Array = [panel]
	var controls: int = 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		assert_false(n is BaseButton, "no button: " + str(n.name))
		if n is Control:
			controls += 1
			assert_eq((n as Control).focus_mode, Control.FOCUS_NONE, "no focus target: " + str(n.name))
			if not (n is ScrollContainer):
				assert_eq((n as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "ignores the mouse: " + str(n.name))
		stack.append_array(n.get_children())
	assert_true(controls >= 6, "the scan saw the panel's controls")
	panel.free()


func test_it_sits_above_the_ui_and_below_the_fade() -> void:
	var panel: CreditsPanel = _panel()
	assert_eq(panel.layer, 20)
	assert_true(panel.layer > UIScript.UI_LAYER, "above the dialogue UI")
	assert_true(panel.layer < 50, "below the debug overlay and the fade")
	panel.free()


func test_style_is_the_dialogue_panel_style_in_monogram_16() -> void:
	if not _imported():
		return
	var panel: CreditsPanel = _panel()
	var box: StyleBoxFlat = panel.get_node("Root/Panel").get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color, UIScript.PANEL_COLOR, "the dialogue panel's background")
	assert_eq(box.border_color, UIScript.BORDER_COLOR, "and border")
	assert_eq(box.border_width_left, 1)
	assert_false(box.anti_aliasing)
	for path in ["Title", "Scroll/Body", "Hint"]:
		var label: Label = panel.get_node("Root/Panel/Margin/VBox/" + path) as Label
		var font: Font = label.get_theme_font("font")
		assert_true(font != null and font.resource_path == UiFont.FONT_PATH, "Monogram on " + path)
		assert_eq(label.get_theme_font_size("font_size"), 16, "size 16 on " + path)
	panel.free()
