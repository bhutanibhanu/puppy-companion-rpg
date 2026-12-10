## Layout of the longest supported PAGE (reflection-m2 T7, design §4 "Layout", R9d2 condition 2): the production font
## (`MenuStyle.font_theme`) at the 464-wide panel of the 480x270 layer. For each of the four pages the LONGEST rule of
## each of its line ids is taken from the shipped `data/day/day.json`, expanded with the worst names (a puppy named with
## twelve wide characters, every discovery found but the one with the longest hint, every home item, both scenes
## unvisited for the unvisited phrase) and shown as the page's lines under the page title and the navigation dots, with the
## card's own title/line labels and one-row menu. The panel must sit inside the layer with a margin, no label may be cut
## off or clipped, and the wrapped height of every logical line is measured (not counted as one row).
## A page that does not fit is shortened in the DATA, never clipped or scrolled. This test drives the existing EndCard
## (title, wrapped lines, one menu entry); the dots line stands in as a last line. T8 re-runs the same pages through the
## paged card (see test_end_card_pages.gd).
extends "res://tests/test_case.gd"

const EndCard := preload("res://scripts/day/end_card.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const Fixtures := preload("res://tests/day/reflection_fixtures.gd")

const LAYER_SIZE: Vector2 = Vector2(480.0, 270.0)
## Room kept clear above and below the panel inside the 270-pixel layer.
const MARGIN: float = 8.0
const WIDE_NAME: String = "WWWWWWWWWWWW"
const DOTS: String = "O o o o"

var _extras: Array[Node] = []


class FakeLocks:
	extends RefCounted
	var held: Dictionary = {}

	func push_input_lock(reason: String) -> void:
		held[reason] = true

	func pop_input_lock(reason: String) -> void:
		held.erase(reason)

	func get_input_lock_reasons() -> PackedStringArray:
		return PackedStringArray(held.keys())


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## The sources of a world full of the longest slots: the wide name, every home item, one of five discoveries missing (the
## one with the longest hint), Mrs. Wilson met, the encounter completed.
func _worst_sources(data: DayData, visited: bool) -> Dictionary:
	var w := Fixtures.new()
	w.state.puppy.name = WIDE_NAME
	w.set_home_facts(["met", "fed", "played", "rested", "leash"])
	var longest_hint: String = ""
	var skip_id: String = ""
	for entry: Dictionary in data.get_discoveries():
		if str(entry["hint"]).length() > longest_hint.length():
			longest_hint = str(entry["hint"])
			skip_id = str(entry["id"])
	var found: Array = []
	for entry: Dictionary in data.get_discoveries():
		if str(entry["id"]) != skip_id:
			found.append(entry["id"])
	w.find(found)
	w.arrive_at_park()
	if visited:
		w.record_encounter(Fixtures.scenario("asked_watched_then_greet"))
		w.talk_to_wilson("sniff_first", 0.0, 80.0)
	w.snapshot_and_move({"stress": 6.0, "social_comfort": -6.0, "confidence": -6.0})
	var sources: Dictionary = w.sources(data, "beside")
	w.free_all()
	return sources


## {line id: the longest expanded text over the rules}, across the two source variants.
func _longest_lines(data: DayData) -> Dictionary:
	var variants: Array[Dictionary] = [_worst_sources(data, true), _worst_sources(data, false)]
	var longest: Dictionary = {}
	for id: String in DayData.LINES:
		var best: String = ""
		for rule: Dictionary in data.get_rules(id):
			for sources: Dictionary in variants:
				var text: String = ReflectionRules.expand(str(rule["text"]), sources, data)
				if text.length() > best.length():
					best = text
		longest[id] = best
	return longest


func _page_lines(longest: Dictionary, page: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in page["lines"]:
		if not str(longest[id]).is_empty():
			out.append(longest[id])
	return out


func _check_page(page: Dictionary, lines: Array[String], title: String, data: DayData) -> void:
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	var shown: Array[String] = lines.duplicate()
	shown.append(DOTS)
	assert_true(card.show(title, shown, {"state": FakeLocks.new(), "data": data}), "the card opens for page " + page["id"])
	await _frames(4)
	var panel: Control = card.get_panel()
	assert_true(panel != null, "a panel for page " + page["id"])
	if panel == null:
		return
	var rect: Rect2 = panel.get_global_rect()
	var what: String = "page %s" % page["id"]
	assert_true(rect.position.x >= 0.0 and rect.end.x <= LAYER_SIZE.x, "%s: inside the layer's width (%s)" % [what, rect])
	assert_true(rect.position.y >= MARGIN and rect.end.y <= LAYER_SIZE.y - MARGIN, "%s: inside the 270-pixel layer with a %d-pixel margin (%s, height %s)" % [what, int(MARGIN), rect, rect.size.y])
	var labels: Array[Label] = [card.get_title_label()]
	labels.append_array(card.get_line_labels())
	var rows: int = 0
	for label: Label in labels:
		assert_true(rect.encloses(label.get_global_rect()), "%s: \"%s\" is inside the panel" % [what, label.text.left(24)])
		assert_eq(label.get_visible_line_count(), label.get_line_count(), "%s: no line is cut off" % what)
		assert_false(label.clip_text, "%s: nothing is clipped" % what)
		assert_true(label.size.y >= label.get_line_count() * float(label.get_line_height()), "%s: the wrapped height holds the rows" % what)
		rows += label.get_line_count()
	assert_true(rect.encloses(card.get_list().get_global_rect()), "%s: the menu is inside the panel" % what)
	print("LAYOUT %s: %d logical lines, %d wrapped rows, panel %s" % [what, lines.size(), rows, rect.size])
	_extras.erase(card)
	card.free()
	await _frames(1)


func test_the_longest_page_of_each_kind_fits_the_layer_with_a_margin() -> void:
	var data: DayData = DayData.load_default()
	var longest: Dictionary = _longest_lines(data)
	var sources: Dictionary = _worst_sources(data, true)
	var checked: int = 0
	for page: Dictionary in DayData.PAGES:
		var lines: Array[String] = _page_lines(longest, page)
		assert_true(lines.size() >= 2, "page %s has several lines in the worst case" % page["id"])
		var title: String = ReflectionRules.expand(data.get_page_title(page["id"]), sources, data)
		await _check_page(page, lines, title, data)
		checked += 1
	assert_eq(checked, 4, "all four pages")


func test_a_puppy_named_cooper_and_the_default_names_fit_too() -> void:
	# The same pages with the short names: nothing grows when the name is short, the design's other extreme is "Cooper".
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	w.state.puppy.name = "Cooper"
	w.record_encounter(Fixtures.scenario("overwhelmed_recovered_then_greet"))
	w.talk_to_wilson("approach_slowly", 70.0, 20.0)
	w.set_home_facts(["met", "fed", "played", "rested", "leash"])
	w.find(["hedgehog", "cat", "duckling", "frog"])
	w.arrive_at_park()
	w.snapshot_and_move({"stress": 6.0, "social_comfort": -6.0, "confidence": -6.0})
	for page: Dictionary in w.pages(data):
		var lines: Array[String] = []
		for text: String in page["lines"]:
			lines.append(text)
		await _check_page(page, lines, str(page["title"]), data)
	w.free_all()


func test_the_longest_lines_are_what_the_data_says_they_are() -> void:
	# Guards the test itself: the worst-case lines really are the long ones (a regression that shortened the search would
	# make the fit test pass vacuously).
	var data: DayData = DayData.load_default()
	var longest: Dictionary = _longest_lines(data)
	for id: String in ["emma_chose", "emma_result", "wilson_result", "walk", "changed", "home_did"]:
		assert_true(str(longest[id]).length() >= 60, "%s: a long worst case (%d characters)" % [id, str(longest[id]).length()])
	assert_true(str(longest["walk"]).contains(WIDE_NAME), "the wide name is in the worst case")
	assert_true(str(longest["home_did"]).contains("took the leash"), "every home item is in the worst case")


func test_every_card_text_is_shown_without_a_digit() -> void:
	var data: DayData = DayData.load_default()
	var longest: Dictionary = _longest_lines(data)
	for id: String in longest:
		for c: String in "0123456789":
			assert_false(str(longest[id]).contains(c), "%s: digit %s" % [id, c])
	assert_false(DOTS.contains("1"), "the dots marker is a marker, never digits")


func test_the_paged_card_fits_every_longest_page_with_the_dots_and_on_thanks() -> void:
	# T8: the same worst-case pages through the real paged card (set_pages): each page, its dots marker and the Thanks beat
	# stay inside the layer with the margin, with no label cut off or clipped.
	var data: DayData = DayData.load_default()
	var longest: Dictionary = _longest_lines(data)
	var sources: Dictionary = _worst_sources(data, true)
	var pages: Array = []
	for page: Dictionary in DayData.PAGES:
		pages.append({"id": page["id"], "title": ReflectionRules.expand(data.get_page_title(page["id"]), sources, data), "lines": _page_lines(longest, page)})
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	assert_true(card.show("Title", ["a", "b", "c", "d"], {"state": FakeLocks.new(), "data": data}))
	assert_true(card.set_pages(pages, {"reveal_step": 0.0}), "four worst-case pages are accepted")
	var tallest: float = 0.0
	for index: int in pages.size():
		await _frames(3)
		var panel: Control = card.get_panel()
		var rect: Rect2 = panel.get_global_rect()
		var what: String = "paged page %d (%s)" % [index, pages[index]["id"]]
		assert_eq(card.get_page(), index, what)
		assert_true(card.get_dots_label().visible, what + ": the dots are shown")
		assert_true(rect.position.y >= MARGIN and rect.end.y <= LAYER_SIZE.y - MARGIN, "%s: inside the layer with a margin (%s)" % [what, rect])
		assert_true(rect.encloses(card.get_dots_label().get_global_rect()), what + ": the dots are inside the panel")
		assert_true(rect.encloses(card.get_list().get_global_rect()), what + ": the menu is inside the panel")
		for label: Label in card.get_line_labels() + [card.get_title_label()]:
			assert_eq(label.get_visible_line_count(), label.get_line_count(), what + ": no line is cut off")
			assert_true(rect.encloses(label.get_global_rect()), what + ": a label is inside the panel")
		tallest = maxf(tallest, rect.size.y)
		card.tick(0.2)
		card.get_list().chosen.emit("continue")
	assert_eq(card.get_beat(), 2, "after the last page: Thanks")
	await _frames(3)
	var thanks: Rect2 = card.get_panel().get_global_rect()
	assert_true(thanks.position.y >= MARGIN and thanks.end.y <= LAYER_SIZE.y - MARGIN, "Thanks fits too (%s)" % thanks)
	print("LAYOUT paged: tallest page %s pixels" % tallest)
	assert_true(tallest <= LAYER_SIZE.y - 2.0 * MARGIN, "the tallest paged page fits the 270-pixel layer with the margin")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _extras:
			if is_instance_valid(node):
				node.free()
