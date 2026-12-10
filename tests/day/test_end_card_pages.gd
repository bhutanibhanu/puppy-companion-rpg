## The PAGED EndCard (reflection-m2 T8, design §4 and §5, R9d2 conditions 2 and 3). Complements tests/day/test_end_card.gd,
## whose legacy cases (a card that is never given pages) are all kept and still pass:
##  * set_pages: true only while open, on beat 1 and not yet paged, with 1 to 4 valid pages; otherwise false and the summary
##    lines stay readable; it pushes NO lock, emits NO `beat_changed` and emits `page_changed(0, count)`;
##  * reveal: line n fades in from n * 0.40 s over 0.20 s (a page of 4 is complete after 1.4 s, of 2 after 0.6 s), the first
##    activation completes the page and does not advance, nobody has to wait, a page change restarts it;
##  * input: two activations less than 0.15 s apart count once, Esc is inert, the Thanks entries are greyed and unusable
##    for 0.40 s, then visibly usable; mashing Continue cannot reach "Back to the menu" or "Quit";
##  * lifetime: `day_end` pushed once and popped once on every path including a free during a reveal or the Thanks guard;
##    nothing keeps running after close() (no tween or timer exists: the reveal is the card's own per-frame clock);
##  * the real interaction counts: P pages need P advances + 1 for a patient player and P skips + P advances + 1 for one who
##    skips every reveal (at most 5 and 9 for four pages).
## `tick(seconds)` stands in for elapsed time so no test depends on wall-clock speed.
extends "res://tests/test_case.gd"

const EndCard := preload("res://scripts/day/end_card.gd")
const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const Env := preload("res://tests/opening/opening_env.gd")

const TITLE: String = "Biscuit's first walk"
const SUMMARY: Array[String] = ["Summary one.", "Summary two.", "Summary three.", "Summary four."]
const NO_REVEAL: Dictionary = {"reveal_step": 0.0}

var _env: Env = Env.new()
var _extras: Array[Node] = []


class FakeLocks:
	extends RefCounted
	var pushes: Array = []
	var pops: Array = []
	var held: Dictionary = {}

	func push_input_lock(reason: String) -> void:
		pushes.append(reason)
		held[reason] = true

	func pop_input_lock(reason: String) -> void:
		pops.append(reason)
		held.erase(reason)

	func get_input_lock_reasons() -> PackedStringArray:
		return PackedStringArray(held.keys())


class Calls:
	extends RefCounted
	var quits: int = 0
	var returns: int = 0
	var beats: Array[int] = []
	var pages: Array[int] = []
	var ready: int = 0

	func quit() -> void:
		quits += 1

	func go_back() -> bool:
		returns += 1
		return true

	func on_beat(beat: int) -> void:
		beats.append(beat)

	func on_page(index: int, _count: int) -> void:
		pages.append(index)

	func on_ready() -> void:
		ready += 1


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _pages(count: int, lines_per_page: int = 3) -> Array:
	var out: Array = []
	for p: int in count:
		var lines: Array = []
		for l: int in lines_per_page:
			lines.append("Page %s line %s." % [["one", "two", "three", "four"][p], ["a", "b", "c", "d"][l]])
		out.append({"id": "p%d" % p, "title": "Title %s" % ["one", "two", "three", "four"][p], "lines": lines})
	return out


func _card(calls: Calls = null, locks: FakeLocks = null, extra: Dictionary = {}) -> EndCard:
	var card: EndCard = EndCard.new()
	_tree().root.add_child(card)
	_extras.append(card)
	var options: Dictionary = {"state": locks if locks != null else FakeLocks.new()}
	if calls != null:
		options["quit"] = calls.quit
		options["return_to_title"] = calls.go_back
		card.beat_changed.connect(calls.on_beat)
		card.page_changed.connect(calls.on_page)
		card.thanks_ready.connect(calls.on_ready)
	options.merge(extra)
	assert_true(card.show(TITLE, SUMMARY, options), "the card opens")
	# Time is made by tick() only, so no test depends on how fast the frames run: the frame clock is switched off the moment
	# set_pages has switched it on (page_changed(0) comes right after).
	card.page_changed.connect(func(_i: int, _n: int) -> void: card.set_process(false), CONNECT_ONE_SHOT)
	return card


func _continue(card: EndCard) -> void:
	card.get_list().chosen.emit("continue")


## One accepted activation: time passes past the debounce, then Continue.
func _activate(card: EndCard) -> void:
	card.tick(0.2)
	_continue(card)


func _cleanup() -> void:
	for node: Node in _extras:
		if is_instance_valid(node):
			node.free()
	_extras.clear()
	await _frames(1)


func _alphas(card: EndCard) -> Array[float]:
	var out: Array[float] = []
	for label: Label in card.get_line_labels():
		out.append(snappedf(label.modulate.a, 0.001))
	return out


# --- set_pages ------------------------------------------------------------------------------------------


func test_set_pages_swaps_the_content_in_place_without_a_lock_or_a_beat() -> void:
	var calls := Calls.new()
	var locks := FakeLocks.new()
	var card: EndCard = _card(calls, locks)
	assert_eq(calls.beats, [1] as Array[int], "show() emitted beat 1")
	assert_true(card.set_pages(_pages(3), NO_REVEAL))
	await _frames(2)
	assert_eq(calls.beats, [1] as Array[int], "set_pages emits no beat_changed")
	assert_eq(calls.pages, [0] as Array[int], "page_changed(0, 3)")
	assert_eq(locks.pushes, ["day_end"], "no second lock")
	assert_eq(card.get_beat(), 1, "still beat 1")
	assert_true(card.is_paged())
	assert_eq(card.get_page(), 0)
	assert_eq(card.get_page_count(), 3)
	assert_eq(card.get_title_label().text, "Title one", "the page title")
	var texts: Array[String] = []
	for label: Label in card.get_line_labels():
		texts.append(label.text)
	assert_eq(texts, ["Page one line a.", "Page one line b.", "Page one line c."] as Array[String])
	assert_eq(card.get_list().get_row_texts(), PackedStringArray(["> Continue"]), "one control")
	await _cleanup()


func test_set_pages_refuses_what_it_cannot_take_and_leaves_the_summary_readable() -> void:
	var calls := Calls.new()
	var locks := FakeLocks.new()
	var card: EndCard = _card(calls, locks)
	var long_lines: Array = ["a", "b", "c", "d", "e"]
	var bad: Array = [
		[],
		"not an array",
		[1],
		[{"title": "", "lines": ["x"]}],
		[{"title": "T"}],
		[{"title": "T", "lines": []}],
		[{"title": "T", "lines": long_lines}],
		[{"title": "T", "lines": ["x", ""]}],
		[{"title": "T", "lines": ["x", 3]}],
		[{"title": 5, "lines": ["x"]}],
		_pages(4) + _pages(1),
	]
	for candidate: Variant in bad:
		var as_array: Array = candidate if candidate is Array else []
		assert_false(card.set_pages(as_array), "refused: " + str(candidate).left(60))
	assert_false(card.is_paged(), "still unpaged")
	assert_eq(card.get_title_label().text, TITLE, "the card title stays")
	var texts: Array[String] = []
	for label: Label in card.get_line_labels():
		texts.append(label.text)
	assert_eq(texts, SUMMARY, "the four summary lines stay readable")
	assert_eq(calls.pages, [] as Array[int], "no page_changed")
	assert_eq(locks.pushes, ["day_end"])
	await _cleanup()


func test_set_pages_refuses_a_closed_card_beat_two_and_a_second_call() -> void:
	var fresh: EndCard = EndCard.new()
	_extras.append(fresh)
	assert_false(fresh.set_pages(_pages(2)), "never shown")
	var card: EndCard = _card()
	_continue(card)  # unpaged: straight to Thanks
	assert_eq(card.get_beat(), 2)
	assert_false(card.set_pages(_pages(2)), "on beat 2")
	var second: EndCard = _card()
	assert_true(second.set_pages(_pages(2), NO_REVEAL))
	assert_false(second.set_pages(_pages(3), NO_REVEAL), "already paged")
	assert_eq(second.get_page_count(), 2, "the first pages stay")
	var closed: EndCard = _card()
	closed.close()
	assert_false(closed.set_pages(_pages(2)), "closed")
	await _cleanup()


func test_four_pages_are_the_most_and_four_lines_a_page() -> void:
	var card: EndCard = _card()
	assert_true(card.set_pages(_pages(4, 4), NO_REVEAL), "four pages of four lines")
	assert_eq(card.get_line_labels().size(), 4)
	var five: EndCard = _card()
	assert_false(five.set_pages(_pages(4) + [{"title": "T", "lines": ["x"]}], NO_REVEAL), "a fifth page")
	await _cleanup()


# --- the dots marker -----------------------------------------------------------------------------------


func test_the_dots_marker_follows_the_page_and_is_never_digits() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(3), NO_REVEAL)
	var dots: Label = card.get_dots_label()
	assert_true(dots != null and dots.visible)
	assert_eq(dots.text, "O o o")
	_activate(card)
	assert_eq(dots.text, "o O o")
	_activate(card)
	assert_eq(dots.text, "o o O")
	for c: String in "0123456789":
		assert_false(dots.text.contains(c), "no digit")
	_activate(card)
	assert_eq(card.get_beat(), 2)
	assert_false(dots.visible, "no dots on Thanks")
	await _cleanup()


func test_one_page_has_no_dots() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(1), NO_REVEAL)
	assert_false(card.get_dots_label().visible)
	await _cleanup()


# --- the reveal ----------------------------------------------------------------------------------------


func test_the_reveal_schedule_is_exact() -> void:
	var four: Array[Dictionary] = EndCard.reveal_schedule(4)
	assert_eq(four.map(func(e: Dictionary) -> float: return snappedf(e["start"], 0.001)), [0.0, 0.4, 0.8, 1.2] as Array)
	assert_eq(four.map(func(e: Dictionary) -> float: return e["duration"]), [0.2, 0.2, 0.2, 0.2] as Array)
	assert_true(is_equal_approx(EndCard.reveal_total(4), 1.4), "a page of 4 is complete after 1.4 s")
	assert_true(is_equal_approx(EndCard.reveal_total(2), 0.6), "a page of 2 after 0.6 s")
	assert_eq(EndCard.reveal_total(0), 0.0)
	assert_eq(EndCard.reveal_total(3, 0.0), 0.0, "a step of 0 shows everything at once")


func test_lines_fade_in_one_after_another() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(2, 4))
	assert_true(card.is_revealing())
	assert_eq(_alphas(card), [0.0, 0.0, 0.0, 0.0] as Array[float], "nothing shown yet, the layout is already final")
	card.tick(0.1)
	assert_eq(_alphas(card), [0.5, 0.0, 0.0, 0.0] as Array[float], "line 0 half way")
	card.tick(0.1)
	assert_eq(_alphas(card), [1.0, 0.0, 0.0, 0.0] as Array[float], "line 0 done")
	card.tick(0.4)
	assert_eq(_alphas(card), [1.0, 1.0, 0.0, 0.0] as Array[float], "line 1 starts at 0.4 and is done at 0.6")
	card.tick(0.8)
	assert_eq(_alphas(card), [1.0, 1.0, 1.0, 1.0] as Array[float], "all shown after 1.4 s")
	assert_false(card.is_revealing())
	await _cleanup()


func test_the_first_activation_completes_the_page_and_a_later_one_advances() -> void:
	var calls := Calls.new()
	var card: EndCard = _card(calls)
	card.set_pages(_pages(2, 3))
	card.tick(0.3)
	_continue(card)
	assert_eq(card.get_page(), 0, "completing a reveal does not advance")
	assert_eq(_alphas(card), [1.0, 1.0, 1.0] as Array[float], "the whole page is shown")
	assert_false(card.is_revealing())
	_activate(card)
	assert_eq(card.get_page(), 1, "the next, separate activation advances")
	assert_true(card.is_revealing(), "the new page reveals again")
	assert_eq(_alphas(card), [0.0, 0.0, 0.0] as Array[float])
	assert_eq(calls.pages, [0, 1] as Array[int])
	await _cleanup()


func test_nobody_has_to_wait_for_a_reveal() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(2, 4))
	_continue(card)  # at t = 0: skips straight to a complete page
	assert_eq(_alphas(card), [1.0, 1.0, 1.0, 1.0] as Array[float])
	await _cleanup()


func test_a_reveal_step_of_zero_shows_everything_at_once() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(2, 4), NO_REVEAL)
	assert_false(card.is_revealing())
	assert_eq(_alphas(card), [1.0, 1.0, 1.0, 1.0] as Array[float])
	await _cleanup()


# --- input -----------------------------------------------------------------------------------------------


func test_two_activations_less_than_015_seconds_apart_count_once() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(3), NO_REVEAL)
	_continue(card)
	assert_eq(card.get_page(), 1)
	_continue(card)
	assert_eq(card.get_page(), 1, "the same instant: ignored")
	card.tick(0.14)
	_continue(card)
	assert_eq(card.get_page(), 1, "0.14 s later: still one activation")
	card.tick(0.02)
	_continue(card)
	assert_eq(card.get_page(), 2, "0.16 s after the accepted one: a new activation")
	await _cleanup()


func test_a_held_key_cannot_page_through_the_card() -> void:
	# MenuList consumes key echo; a held Enter produces one press and many echoes, which must do nothing.
	var card: EndCard = _card()
	card.set_pages(_pages(3), NO_REVEAL)
	await _frames(2)
	var press := InputEventKey.new()
	press.keycode = KEY_ENTER
	press.physical_keycode = KEY_ENTER
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	for i: int in 5:
		var echo := InputEventKey.new()
		echo.keycode = KEY_ENTER
		echo.physical_keycode = KEY_ENTER
		echo.pressed = true
		echo.echo = true
		Input.parse_input_event(echo)
		await _frames(1)
	var release := InputEventKey.new()
	release.keycode = KEY_ENTER
	release.physical_keycode = KEY_ENTER
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)
	assert_true(card.get_page() <= 1, "at most one advance from one press (%d)" % card.get_page())
	assert_eq(card.get_beat(), 1, "never reached Thanks")
	await _cleanup()


func test_esc_is_inert_on_every_page_and_on_thanks() -> void:
	var card: EndCard = _card()
	card.set_pages(_pages(2), NO_REVEAL)
	await _frames(2)
	await _env.press(KEY_ESCAPE)
	assert_eq(card.get_page(), 0)
	assert_eq(card.get_beat(), 1)
	_activate(card)
	await _env.press(KEY_ESCAPE)
	assert_eq(card.get_page(), 1)
	_activate(card)
	assert_eq(card.get_beat(), 2)
	await _env.press(KEY_ESCAPE)
	assert_eq(card.get_beat(), 2)
	assert_true(card.is_open())
	await _cleanup()


func test_the_real_enter_key_walks_the_pages() -> void:
	var calls := Calls.new()
	var card: EndCard = _card(calls)
	card.set_pages(_pages(2), NO_REVEAL)
	await _frames(2)
	card.tick(0.2)
	await _env.press(KEY_ENTER)
	assert_eq(card.get_page(), 1, "Enter advances")
	card.tick(0.2)
	await _env.press(KEY_ENTER)
	assert_eq(card.get_beat(), 2, "Enter on the last page gives Thanks")
	assert_eq(calls.beats, [1, 2] as Array[int])
	await _cleanup()


# --- Thanks guard and readiness ----------------------------------------------------------------------------


func test_thanks_is_greyed_and_unusable_until_the_guard_runs_out() -> void:
	var calls := Calls.new()
	var card: EndCard = _card(calls)
	card.set_pages(_pages(1), NO_REVEAL)
	_activate(card)
	assert_eq(card.get_beat(), 2)
	assert_false(card.is_thanks_ready(), "not ready on entry")
	for item: Dictionary in card.get_list().get_items():
		assert_false(item["enabled"], "%s is greyed" % item["id"])
	card.get_list().chosen.emit("back")
	card.get_list().chosen.emit("quit")
	assert_eq(calls.returns, 0, "Back ignored during the guard")
	assert_eq(calls.quits, 0, "Quit ignored during the guard")
	await _env.press(KEY_ENTER)
	assert_eq(calls.returns, 0, "a real Enter during the guard picks nothing")
	card.tick(0.39)
	assert_false(card.is_thanks_ready(), "0.39 s: still guarded")
	assert_eq(calls.ready, 0)
	card.tick(0.02)
	assert_true(card.is_thanks_ready(), "0.41 s: ready")
	assert_eq(calls.ready, 1, "thanks_ready once")
	for item: Dictionary in card.get_list().get_items():
		assert_true(item["enabled"], "%s is usable" % item["id"])
	assert_eq(card.get_list().get_current_id(), "back", "the cursor starts on Back to the menu")
	await _cleanup()


func test_after_the_guard_back_and_quit_work_once() -> void:
	var calls := Calls.new()
	var locks := FakeLocks.new()
	var card: EndCard = _card(calls, locks)
	card.set_pages(_pages(1), NO_REVEAL)
	_activate(card)
	card.tick(0.5)
	card.get_list().chosen.emit("quit")
	card.get_list().chosen.emit("quit")
	assert_eq(calls.quits, 1, "Quit once")
	card.get_list().chosen.emit("back")
	assert_eq(calls.returns, 1, "Back to the menu once")
	assert_eq(locks.pops, ["day_end"], "the lock popped once")
	await _cleanup()


func test_mashing_continue_cannot_reach_back_or_quit() -> void:
	var calls := Calls.new()
	var card: EndCard = _card(calls)
	card.set_pages(_pages(3), NO_REVEAL)
	for i: int in 40:
		_continue(card)
		card.tick(0.02)  # 40 presses 0.02 s apart: the debounce and the guard hold
	assert_eq(calls.returns, 0, "never Back")
	assert_eq(calls.quits, 0, "never Quit")
	assert_true(card.get_beat() == 1 or not card.is_thanks_ready() or calls.returns == 0)
	await _cleanup()


func test_an_unpaged_card_keeps_its_old_behaviour() -> void:
	var calls := Calls.new()
	var card: EndCard = _card(calls)
	_continue(card)
	assert_eq(card.get_beat(), 2)
	for item: Dictionary in card.get_list().get_items():
		assert_true(item["enabled"], "no guard on a card that was never paged")
	assert_true(card.is_thanks_ready())
	card.get_list().chosen.emit("back")
	assert_eq(calls.returns, 1)
	await _cleanup()


# --- lifetime and locks ------------------------------------------------------------------------------------


func test_a_free_during_a_reveal_pops_the_lock_once_and_leaves_nothing_running() -> void:
	var locks := FakeLocks.new()
	var card: EndCard = _card(null, locks)
	card.set_pages(_pages(2, 4))
	card.tick(0.5)
	assert_true(card.is_revealing())
	card.free()
	_extras.clear()
	await _frames(2)
	assert_eq(locks.pushes, ["day_end"])
	assert_eq(locks.pops, ["day_end"], "popped exactly once")


func test_close_during_a_reveal_and_during_the_guard_is_clean_and_idempotent() -> void:
	var locks := FakeLocks.new()
	var card: EndCard = _card(null, locks)
	card.set_pages(_pages(2, 4))
	card.tick(0.2)
	card.close()
	card.close()
	assert_false(card.is_open())
	assert_false(card.is_revealing())
	assert_false(card.is_processing(), "no frame clock left running")
	card.tick(5.0)  # a stray tick after close does nothing and raises nothing
	assert_eq(locks.pops, ["day_end"])
	await _frames(2)
	assert_false(is_instance_valid(card), "freed by close()")
	_extras.clear()
	var locks2 := FakeLocks.new()
	var second: EndCard = _card(null, locks2)
	second.set_pages(_pages(1), NO_REVEAL)
	_activate(second)  # Thanks, in the guard
	second.close()
	second.tick(5.0)
	assert_eq(locks2.pops, ["day_end"], "closing in the guard pops once")
	await _cleanup()


func test_leaving_the_tree_mid_reveal_pops_the_lock_once() -> void:
	var locks := FakeLocks.new()
	var card: EndCard = _card(null, locks)
	card.set_pages(_pages(2, 4))
	card.tick(0.3)
	_tree().root.remove_child(card)
	assert_eq(locks.pops, ["day_end"])
	card.free()
	_extras.clear()
	assert_eq(locks.pops, ["day_end"], "freeing it afterwards pops nothing more")


func test_no_extra_lock_signal_or_stale_state_over_a_whole_card() -> void:
	var calls := Calls.new()
	var locks := FakeLocks.new()
	var card: EndCard = _card(calls, locks)
	card.set_pages(_pages(3), NO_REVEAL)
	for i: int in 3:
		_activate(card)
	card.tick(0.5)
	card.get_list().chosen.emit("back")
	assert_eq(locks.pushes, ["day_end"], "one push")
	assert_eq(locks.pops, ["day_end"], "one pop")
	assert_eq(calls.beats, [1, 2] as Array[int], "beat_changed once per beat")
	assert_eq(calls.pages, [0, 1, 2] as Array[int], "page_changed once per page")
	await _frames(3)
	assert_false(is_instance_valid(card), "the card freed itself on Back")
	_extras.clear()


# --- the real interaction counts ----------------------------------------------------------------------------


func test_a_patient_player_needs_pages_plus_one_activations() -> void:
	for pages: int in [2, 3, 4]:
		var calls := Calls.new()
		var card: EndCard = _card(calls)
		card.set_pages(_pages(pages, 2))
		var activations: int = 0
		for p: int in pages:
			card.tick(EndCard.reveal_total(2) + 0.2)  # the player reads the whole page
			assert_false(card.is_revealing(), "the reveal finished by itself")
			_continue(card)
			activations += 1
		assert_eq(card.get_beat(), 2, "%d pages: on Thanks after %d activations" % [pages, activations])
		card.tick(0.5)
		card.get_list().chosen.emit("back")
		activations += 1
		assert_eq(calls.returns, 1)
		assert_eq(activations, pages + 1, "P advances + 1")
		assert_true(activations <= 5, "at most 5 for four pages")
		await _frames(1)
		_extras.clear()


func test_a_player_who_skips_every_reveal_needs_at_most_nine() -> void:
	for pages: int in [2, 3, 4]:
		var calls := Calls.new()
		var card: EndCard = _card(calls)
		card.set_pages(_pages(pages, 4))
		var activations: int = 0
		for p: int in pages:
			card.tick(0.2)
			_continue(card)  # skip the reveal
			activations += 1
			assert_false(card.is_revealing())
			card.tick(0.2)
			_continue(card)  # advance
			activations += 1
		assert_eq(card.get_beat(), 2)
		card.tick(0.5)
		card.get_list().chosen.emit("back")
		activations += 1
		assert_eq(activations, pages * 2 + 1, "P skips + P advances + 1")
		assert_true(activations <= 9, "at most 9 for four pages")
		await _frames(1)
		_extras.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _extras:
			if is_instance_valid(node):
				node.free()


## QA round 1: the page marker must be drawable by the PRODUCTION font itself (the Web build has no system font to fall back to).
func test_the_page_marker_glyphs_exist_in_the_production_font() -> void:
	var theme: Theme = MenuStyle.font_theme()
	assert_true(theme != null and theme.default_font != null, "the production font theme loads")
	if theme == null or theme.default_font == null:
		return
	for glyph: String in [EndCard.DOT_ON, EndCard.DOT_OFF, " "]:
		for i: int in glyph.length():
			assert_true(theme.default_font.has_char(glyph.unicode_at(i)), "the production font has the marker glyph U+%04X" % glyph.unicode_at(i))
