## EndCard (day-flow T11): the two beats by real key events (a key-down and its key-up), wrapped lines that fit the
## 464-wide panel in the 480x270 layer for the worst authored lines (12-character name, every discovery), the quit and
## return callables (once each, a failed return keeps the card with a toast and no lock change), the `day_end` lock on
## every path (return, free, tree exit, never in the tree), the real PauseMenu not opening over it, Esc harmless, the
## missing-font path, and show() twice ignored. Fakes: a state with a lock log; a fresh UI facade for the toast. The
## autoloads stay idle (GameState is only touched in the two tests that need the real lock set, and is restored).
extends "res://tests/test_case.gd"

const EndCard := preload("res://scripts/day/end_card.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const PauseMenu := preload("res://scripts/menus/pause_menu.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const Env := preload("res://tests/opening/opening_env.gd")

const FRAME_BUDGET: int = 30
const LAYER_SIZE: Vector2 = Vector2(480.0, 270.0)
const NAME_12: String = "Wolfhoundian"
const TITLE: String = "Biscuit's first walk"
const LINES: Array[String] = [
	"You asked Emma questions before meeting Cooper.",
	"Biscuit settled down beside you once you got home.",
	"Biscuit and Cooper know each other a little now.",
	"Next time you could walk by the pond.",
]


## A state with the lock API and a log, shaped like GameState (the real shape the card uses).
class FakeLocks:
	extends RefCounted
	var pushes: Array = []
	var pops: Array = []
	var held: Dictionary = {}
	## When false, `get_input_lock_reasons` reports nothing (a core reset cleared the set).
	var report_held: bool = true

	func push_input_lock(reason: String) -> void:
		pushes.append(reason)
		held[reason] = true

	func pop_input_lock(reason: String) -> void:
		pops.append(reason)
		held.erase(reason)

	func get_input_lock_reasons() -> PackedStringArray:
		return PackedStringArray(held.keys()) if report_held else PackedStringArray()


## Counts calls; `result` is what a return callable gives.
class Calls:
	extends RefCounted
	var quits: int = 0
	var returns: int = 0
	var results: Array = [true]

	func quit() -> void:
		quits += 1

	func go_back() -> bool:
		returns += 1
		var at: int = mini(returns - 1, results.size() - 1)
		return results[at]


class Closed:
	extends RefCounted
	var count: int = 0
	var beats: Array[int] = []

	func on_closed() -> void:
		count += 1

	func on_beat(beat: int) -> void:
		beats.append(beat)


var _env: Env = Env.new()
var _extras: Array[Node] = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## A card in the tree, shown with `options` (state defaults to a fresh FakeLocks, returned in `options["_locks"]`).
func _make(options: Dictionary = {}, lines: Array[String] = LINES, title: String = TITLE) -> EndCard:
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	if not options.has("state"):
		options["state"] = FakeLocks.new()
	card.show(title, lines, options)
	return card


func _cleanup() -> void:
	for node: Node in _extras:
		if is_instance_valid(node):
			node.free()
	_extras.clear()
	await _frames(1)


func _row(card: EndCard) -> PackedStringArray:
	return card.get_list().get_row_texts()


func _add_ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "EndCardTestUI"
	_tree().root.add_child(ui)
	_extras.append(ui)
	return ui


# --- the two beats, by real key events ---

func test_beat_one_shows_the_title_the_four_lines_and_continue() -> void:
	var seen := Closed.new()
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	card.beat_changed.connect(seen.on_beat)
	var locks := FakeLocks.new()
	assert_true(card.show(TITLE, LINES, {"state": locks}))
	await _frames(3)
	assert_true(card.is_open())
	assert_eq(card.get_beat(), 1)
	assert_eq(card.get_title_label().text, TITLE)
	var labels: Array[Label] = card.get_line_labels()
	assert_eq(labels.size(), 4)
	for i: int in 4:
		assert_eq(labels[i].text, LINES[i])
		assert_true(labels[i].is_visible_in_tree())
	assert_eq(_row(card), PackedStringArray(["> Continue"]))
	assert_eq(seen.beats, [1] as Array[int])
	assert_eq(locks.pushes, ["day_end"])
	await _cleanup()


func test_enter_continues_to_beat_two_thanks_back_and_quit() -> void:
	var seen := Closed.new()
	var card: EndCard = _make()
	card.beat_changed.connect(seen.on_beat)
	await _frames(2)
	await _env.press(KEY_ENTER)
	assert_eq(card.get_beat(), 2)
	assert_eq(seen.beats, [2] as Array[int])
	assert_eq(card.get_title_label().text, "Thanks for playing")
	for label: Label in card.get_line_labels():
		assert_false(label.is_visible_in_tree(), "the four lines are gone on beat 2")
	assert_eq(_row(card), PackedStringArray(["> Back to the menu", "  Quit"]))
	assert_true(card.is_open())
	await _cleanup()


func test_the_real_keyboard_path_reaches_both_beats_too() -> void:
	var calls := Calls.new()
	var card: EndCard = _make({"quit": calls.quit})
	await _frames(2)
	await _env.press_real(KEY_ENTER)
	assert_eq(card.get_beat(), 2, "Enter through Input.parse_input_event")
	await _env.press_real(KEY_DOWN)
	assert_eq(_row(card), PackedStringArray(["  Back to the menu", "> Quit"]))
	await _env.press_real(KEY_ENTER)
	assert_eq(calls.quits, 1)
	await _cleanup()


func test_the_texts_come_from_the_data() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DayData.DEFAULT_PATH))
	raw["card"] = {"title": "T", "continue": "Go on", "thanks": "Bye now", "back": "Home", "quit": "Leave"}
	var data: DayData = DayData.from_data(raw, "<test>")
	assert_eq(data.get_errors().size(), 0)
	var card: EndCard = _make({"data": data})
	await _frames(2)
	assert_eq(_row(card), PackedStringArray(["> Go on"]))
	await _env.press(KEY_ENTER)
	assert_eq(card.get_title_label().text, "Bye now")
	assert_eq(_row(card), PackedStringArray(["> Home", "  Leave"]))
	await _cleanup()


# --- Esc is harmless ---

func test_esc_does_nothing_on_either_beat() -> void:
	var calls := Calls.new()
	var locks := FakeLocks.new()
	var card: EndCard = _make({"quit": calls.quit, "return_to_title": calls.go_back, "state": locks})
	await _frames(2)
	await _env.press(KEY_ESCAPE)
	assert_true(card.is_open())
	assert_eq(card.get_beat(), 1, "Esc on beat 1 stays on beat 1")
	await _env.press(KEY_ENTER)
	assert_eq(card.get_beat(), 2)
	await _env.press(KEY_ESCAPE)
	await _env.press_real(KEY_ESCAPE)
	assert_true(card.is_open())
	assert_eq(card.get_beat(), 2, "Esc on beat 2 does nothing")
	assert_eq(calls.quits, 0, "Esc never quits")
	assert_eq(calls.returns, 0, "Esc never goes back")
	assert_eq(locks.pops, [], "no lock change")
	await _cleanup()


# --- wrapping and fit ---

## The legacy four-line summary at its worst: per slot the longest authored text of any of its source lines with a
## 12-character name and every discovery named, cut to the summary's bound (DayData.SUMMARY_MAX_CHARS), so the
## unpaged card is never an overflowing transient (R9d2 condition 3).
func _worst_case_lines() -> Array[String]:
	var data: DayData = DayData.load_default()
	var found: Array[String] = []
	var longest_hint: String = ""
	for d: Dictionary in data.get_discoveries():
		found.append(str(d["name"]))
		if str(d["hint"]).length() > longest_hint.length():
			longest_hint = str(d["hint"])
	var found_text: String = ", ".join(found.slice(0, found.size() - 1)) + " and " + found[found.size() - 1]
	var out: Array[String] = []
	for slot: String in DayData.LEGACY_LINES:
		var best: String = ""
		for line: String in DayData.SUMMARY_SOURCES[slot]:
			for rule: Dictionary in data.get_rules(line):
				var text: String = str(rule["text"]).replace("{puppy}", NAME_12).replace("{found}", found_text).replace("{missing_hint}", longest_hint)
				text = text.replace("{prep}", "said hello to %s, filled its bowl, played with it, let it nap and took the leash" % NAME_12)
				text = text.replace("{emma_and_cooper}", "Emma and her dog").replace("{cooper}", "Emma's dog").replace("{checked}", "asked Emma about Cooper and watched for a while").replace("{unvisited}", "Emma and Cooper and Mrs. Wilson")
				if text.length() > best.length():
					best = text
		out.append(best.left(DayData.SUMMARY_MAX_CHARS))
	return out


## Asserts every label of the open card is fully shown inside the panel, the panel inside the 480x270 layer.
func _assert_fits(card: EndCard, what: String) -> void:
	var panel: Control = card.get_panel()
	assert_true(panel != null, what + ": a panel")
	if panel == null:
		return
	var rect: Rect2 = panel.get_global_rect()
	assert_true(rect.size.x <= LAYER_SIZE.x, what + ": the panel is no wider than the layer (%s)" % rect.size)
	assert_true(rect.position.x >= 0.0 and rect.end.x <= LAYER_SIZE.x, what + ": the panel is inside the layer's width (%s)" % rect)
	assert_true(rect.position.y >= 0.0 and rect.end.y <= LAYER_SIZE.y, what + ": the panel is inside the layer's 270 height (%s)" % rect)
	var labels: Array[Label] = [card.get_title_label()]
	labels.append_array(card.get_line_labels())
	for label: Label in labels:
		if not label.is_visible_in_tree():
			continue  # beat 2 hides the lines
		var box: Rect2 = label.get_global_rect()
		assert_true(rect.encloses(box), what + ": \"%s\" is inside the panel (%s in %s)" % [label.text.left(20), box, rect])
		assert_eq(label.get_visible_line_count(), label.get_line_count(), what + ": no line is cut off")
		assert_false(label.clip_text, what + ": nothing is clipped")
		var needed: float = label.get_line_count() * float(label.get_line_height())
		assert_true(label.size.y >= needed, what + ": the label's wrapped height %s holds its %d lines (%s)" % [label.size.y, label.get_line_count(), needed])
	var list_rect: Rect2 = card.get_list().get_global_rect()
	assert_true(rect.encloses(list_rect), what + ": the menu is inside the panel")


func test_the_worst_authored_lines_wrap_and_fit_the_panel_and_the_layer() -> void:
	var worst: Array[String] = _worst_case_lines()
	assert_eq(worst.size(), 4)
	var card: EndCard = _make({}, worst, "%s's first walk" % NAME_12)
	await _frames(4)
	_assert_fits(card, "worst case, beat 1")
	var wrapped_any: bool = false
	for label: Label in card.get_line_labels():
		wrapped_any = wrapped_any or label.get_line_count() > 1
	assert_true(wrapped_any, "a long authored line really wraps")
	await _env.press(KEY_ENTER)
	await _frames(3)
	_assert_fits(card, "worst case, beat 2")
	await _cleanup()


func test_four_lines_at_the_design_limit_of_140_wide_characters_fit() -> void:
	var wide: String = ("mmmmmm wwwwww ".repeat(10)).left(140)
	assert_eq(wide.length(), 140)
	var card: EndCard = _make({}, [wide, wide, wide, wide], "%s's first walk" % NAME_12)
	await _frames(4)
	_assert_fits(card, "four 140-character lines")
	await _cleanup()


func test_a_line_longer_than_the_panel_wraps_instead_of_running_off() -> void:
	var long_line: String = "The walk went on and on, with so much to sniff and see along the way, from the front gardens to the quiet pond, and every step of it was shared."
	var card: EndCard = _make({}, [long_line, LINES[1], LINES[2], LINES[3]])
	await _frames(4)
	var first: Label = card.get_line_labels()[0]
	assert_true(first.get_line_count() >= 2, "the long line takes more than one row")
	assert_true(first.size.x <= card.get_panel().size.x, "and stays inside the panel's width")
	_assert_fits(card, "long line")
	await _cleanup()


# --- the callables ---

func test_quit_runs_the_injected_callable_once_even_when_activated_twice() -> void:
	var calls := Calls.new()
	var card: EndCard = _make({"quit": calls.quit})
	await _frames(2)
	await _env.press(KEY_ENTER)
	await _env.press(KEY_DOWN)
	await _env.press(KEY_ENTER)
	assert_eq(calls.quits, 1, "Quit ran the callable")
	await _env.press(KEY_ENTER)
	await _env.press(KEY_ENTER)
	assert_eq(calls.quits, 1, "a second activation does nothing")
	assert_true(card.is_open(), "the card itself stays (the game is ending)")
	await _cleanup()


func test_back_to_the_menu_success_frees_the_card_and_pops_the_lock_once() -> void:
	var calls := Calls.new()
	var locks := FakeLocks.new()
	var seen := Closed.new()
	var card: EndCard = _make({"return_to_title": calls.go_back, "state": locks})
	card.closed.connect(seen.on_closed)
	await _frames(2)
	await _env.press(KEY_ENTER)
	await _env.press(KEY_ENTER)  # "Back to the menu" is first
	assert_eq(calls.returns, 1, "the return callable ran once")
	assert_eq(seen.count, 1, "closed once")
	assert_eq(locks.pops, ["day_end"], "the lock was popped exactly once")
	await _frames(3)
	assert_false(is_instance_valid(card), "the card freed itself")
	assert_eq(locks.pops, ["day_end"], "and freeing it popped nothing more")
	assert_true(locks.held.is_empty())


func test_a_failed_return_keeps_the_card_with_a_toast_and_no_lock_change() -> void:
	var calls := Calls.new()
	calls.results = [false, false, true]
	var locks := FakeLocks.new()
	var ui: UIScript = _add_ui()
	var seen := Closed.new()
	var card: EndCard = _make({"return_to_title": calls.go_back, "state": locks, "ui": ui})
	card.closed.connect(seen.on_closed)
	await _frames(2)
	await _env.press(KEY_ENTER)
	assert_false(ui.is_toast_visible())
	await _env.press(KEY_ENTER)
	assert_eq(calls.returns, 1)
	assert_true(card.is_open(), "still up after a false")
	assert_eq(card.get_beat(), 2)
	assert_true(ui.is_toast_visible(), "a toast says it could not go back")
	assert_has(ui.get_toast_text().to_lower(), "could not go back")
	assert_eq(locks.pops, [], "no lock change")
	assert_eq(locks.pushes, ["day_end"])
	assert_eq(seen.count, 0)
	await _env.press(KEY_ENTER)  # allowed again
	assert_eq(calls.returns, 2, "each activation runs the callable once")
	assert_true(card.is_open())
	assert_eq(locks.pops, [])
	await _env.press(KEY_ENTER)  # the third attempt succeeds (the card frees itself during the press)
	assert_eq(calls.returns, 3)
	assert_eq(seen.count, 1)
	assert_eq(locks.pops, ["day_end"])
	await _cleanup()


func test_without_a_return_callable_back_to_the_menu_toasts_and_stays() -> void:
	var locks := FakeLocks.new()
	var ui: UIScript = _add_ui()
	var card: EndCard = _make({"state": locks, "ui": ui})
	await _frames(2)
	await _env.press(KEY_ENTER)
	await _env.press(KEY_ENTER)
	assert_true(card.is_open())
	assert_true(ui.is_toast_visible())
	assert_eq(locks.pops, [])
	await _cleanup()


func test_a_return_that_does_not_give_a_bool_true_counts_as_failed() -> void:
	var locks := FakeLocks.new()
	var ui: UIScript = _add_ui()
	var card: EndCard = _make({"state": locks, "ui": ui, "return_to_title": func() -> Variant: return 1})
	await _frames(2)
	await _env.press(KEY_ENTER)
	await _env.press(KEY_ENTER)
	assert_true(card.is_open())
	assert_eq(locks.pops, [])
	await _cleanup()


func test_a_return_that_cleared_the_lock_itself_makes_no_second_pop() -> void:
	# GameState.new_game() clears every lock: the card must not pop a lock that is already gone.
	var locks := FakeLocks.new()
	var go: Callable = func() -> bool:
		locks.held.clear()
		return true
	var card: EndCard = _make({"state": locks, "return_to_title": go})
	await _frames(2)
	await _env.press(KEY_ENTER)
	await _env.press(KEY_ENTER)
	assert_true(not is_instance_valid(card) or not card.is_open())
	assert_eq(locks.pops, [], "nothing left to pop")
	await _cleanup()


# --- the lock on every path ---

func test_queue_free_pops_the_lock_once() -> void:
	var locks := FakeLocks.new()
	var card: EndCard = _make({"state": locks})
	await _frames(2)
	assert_eq(locks.pushes, ["day_end"])
	card.queue_free()
	await _frames(3)
	assert_eq(locks.pops, ["day_end"])
	assert_true(locks.held.is_empty())


func test_leaving_the_tree_pops_the_lock_once_and_taking_the_layer_down() -> void:
	var locks := FakeLocks.new()
	var card: EndCard = _make({"state": locks})
	await _frames(2)
	_tree().root.remove_child(card)
	assert_false(card.is_open())
	assert_eq(card.get_beat(), 0)
	assert_eq(locks.pops, ["day_end"])
	card.free()
	assert_eq(locks.pops, ["day_end"], "freeing afterwards does not pop again")


func test_a_card_freed_without_ever_being_in_the_tree_still_gives_its_lock_back() -> void:
	var locks := FakeLocks.new()
	var card: EndCard = EndCard.new()
	card.show(TITLE, LINES, {"state": locks})
	assert_eq(locks.pushes, ["day_end"])
	card.free()
	assert_eq(locks.pops, ["day_end"])


func test_the_card_holds_day_end_on_the_real_game_state_and_releases_it() -> void:
	var saved: Dictionary = GameState.to_dict()
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	card.show(TITLE, LINES, {})  # the default state is the GameState autoload
	assert_has(GameState.get_input_lock_reasons(), "day_end")
	assert_true(GameState.is_input_locked())
	card.free()
	assert_false(GameState.get_input_lock_reasons().has("day_end"))
	assert_false(GameState.is_input_locked())
	GameState.new_game()
	GameState.from_dict(saved)
	await _cleanup()


func test_the_pause_menu_does_not_open_over_the_card() -> void:
	var saved: Dictionary = GameState.to_dict()
	var pause: PauseMenu = PauseMenu.new()
	pause.enabled = true
	_tree().root.add_child(pause)
	_extras.append(pause)
	assert_true(pause.can_open(), "it can open when nothing holds input")
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	card.show(TITLE, LINES, {})
	await _frames(2)
	assert_has(GameState.get_input_lock_reasons(), "day_end")
	assert_false(pause.can_open(), "the lock keeps the pause menu closed")
	await _env.press(KEY_ESCAPE)
	assert_false(pause.is_open(), "Esc on beat 1 opens nothing")
	await _env.press(KEY_ENTER)
	await _env.press(KEY_ESCAPE)
	assert_false(pause.is_open(), "Esc on beat 2 opens nothing")
	assert_false(_tree().paused)
	card.free()
	assert_true(pause.can_open(), "and it can open again once the card is gone")
	GameState.new_game()
	GameState.from_dict(saved)
	await _cleanup()


# --- the font ---

func test_the_card_still_shows_and_fits_with_the_default_font() -> void:
	var before: int = MenuStyle._art_font
	MenuStyle._art_font = 0  # as in a checkout without the font import
	var card: EndCard = _make({"font_theme": func() -> Variant: return null}, _worst_case_lines(), "%s's first walk" % NAME_12)
	await _frames(4)
	assert_true(card.is_open())
	var root: Control = card.get_panel().get_parent().get_parent() as Control
	assert_true(root.theme == null, "no font theme on the card")
	assert_eq(card.get_title_label().get_theme_font_size("font_size"), MenuStyle.FONT_SIZE, "the 10 px fallback size")
	assert_eq(_row(card), PackedStringArray(["> Continue"]))
	_assert_fits(card, "default font, beat 1")
	await _env.press(KEY_ENTER)
	await _frames(3)
	assert_eq(card.get_beat(), 2)
	_assert_fits(card, "default font, beat 2")
	await _cleanup()
	MenuStyle._art_font = before


# --- show once ---

func test_a_second_show_while_up_is_ignored() -> void:
	var locks := FakeLocks.new()
	var seen := Closed.new()
	var card: EndCard = _make({"state": locks})
	card.beat_changed.connect(seen.on_beat)
	await _frames(2)
	assert_false(card.show("Another title", ["a", "b", "c", "d"], {"state": locks}))
	await _frames(2)
	assert_eq(card.get_title_label().text, TITLE, "the first content stays")
	assert_eq(card.get_line_labels().size(), 4)
	assert_eq(card.get_line_labels()[0].text, LINES[0])
	assert_eq(locks.pushes, ["day_end"], "one lock push")
	assert_eq(seen.beats, [] as Array[int], "no second beat 1")
	await _env.press(KEY_ENTER)
	assert_false(card.show("Third", LINES, {"state": locks}), "also ignored on beat 2")
	assert_eq(card.get_beat(), 2)
	await _cleanup()


func test_show_after_it_closed_stays_closed() -> void:
	var locks := FakeLocks.new()
	var calls := Calls.new()
	var card: EndCard = _make({"state": locks, "return_to_title": calls.go_back})
	await _frames(2)
	card.get_list().chosen.emit("continue")
	card.get_list().chosen.emit("back")  # closes it; the node is freed at the end of the frame
	assert_false(card.is_open())
	assert_false(card.show(TITLE, LINES, {"state": locks}), "a closed card is not reopened")
	assert_eq(locks.pushes, ["day_end"])
	assert_eq(locks.pops, ["day_end"])
	await _cleanup()
