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
## Signals: `beat_changed(beat)` (1 from show(), 2 on Continue), `closed` (once, when the return succeeded),
## `page_changed(index, count)` (reflection-m2: 0-based, from set_pages() and on every page advance).
##
## PAGES (reflection-m2 T8, additive; a card never given pages behaves exactly as above):
##   set_pages(pages, options := {}) -> bool   `pages` = [{id?, title, lines}] (1 to MAX_PAGES pages, each a non-empty title and
##     1 to MAX_PAGE_LINES non-empty lines). True only while the card is open, on beat 1 and not yet paged, with valid pages;
##     otherwise false and the summary lines stay readable. It swaps beat 1's content in place in the same frame, pushes NO
##     lock (`day_end` stays pushed once by show()), emits NO `beat_changed` (get_beat() is 1 on every page, 2 on Thanks) and
##     emits `page_changed(0, count)`. Each page shows its title, its lines, a dots marker ("O o o", never digits; hidden for
##     one page) and one entry "Continue"; the last page's Continue gives Thanks.
##   Reveal: line n of a page fades in from n * REVEAL_STEP over REVEAL_FADE seconds (options reveal_step / reveal_fade; a
##     reveal_step of 0 shows everything at once). The first activation during a reveal completes the page and does not
##     advance; a later, separate one advances. Nobody has to wait: the reveal is driven by the card's own per-frame clock
##     (`tick`), so there is no tween or timer to outlive the card (close(), tree exit and free end it).
##   Input: two accepted activations less than DEBOUNCE_SECONDS apart count once (MenuList already consumes key echo). On
##     entering Thanks the two entries are shown disabled for THANKS_GUARD_SECONDS and cannot be chosen, then become usable
##     (visible readiness, `thanks_ready`), so mashing Continue cannot pick "Back to the menu" or "Quit". Esc stays inert.
##   Real interaction counts: P pages, a patient player needs P advances + 1 (Back or Quit); one who skips every reveal needs
##     P skips + P advances + 1.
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
const MAX_PAGES: int = 4
const MAX_PAGE_LINES: int = 4
## Line n of a page starts fading in at n * REVEAL_STEP and takes REVEAL_FADE seconds (a page of 4 is complete after 1.4 s).
const REVEAL_STEP: float = 0.40
const REVEAL_FADE: float = 0.20
const DEBOUNCE_SECONDS: float = 0.15
const THANKS_GUARD_SECONDS: float = 0.40
## The page marker uses glyphs the shipped UI font (monogram) contains; "●" and "○" are NOT in it (QA round 1: a Web build has no system fallback).
const DOT_ON: String = "O"
const DOT_OFF: String = "o"

signal beat_changed(beat: int)
signal closed
signal page_changed(index: int, count: int)
## The Thanks entries became usable (after THANKS_GUARD_SECONDS on a paged card).
signal thanks_ready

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
var _column: VBoxContainer = null

var _paged: bool = false
var _pages: Array[Dictionary] = []
var _page: int = -1
var _reveal_step: float = REVEAL_STEP
var _reveal_fade: float = REVEAL_FADE
var _reveal_t: float = 0.0
var _revealing: bool = false
var _elapsed: float = 0.0
var _has_last_activation: bool = false
var _last_activation: float = 0.0
var _guard_left: float = 0.0
var _dots_label: Label = null


func _init() -> void:
	name = "EndCard"
	set_process(false)  # only a paged card runs a frame clock (set_pages turns it on)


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


## The 0-based page while paged and open on beat 1 or 2 (the last page's index stays on Thanks), else -1.
func get_page() -> int:
	return _page if _open and _paged else -1


func get_page_count() -> int:
	return _pages.size() if _open and _paged else 0


func is_paged() -> bool:
	return _open and _paged


## True while the current page's lines are still fading in.
func is_revealing() -> bool:
	return _open and _revealing


## The dots marker label (null while unpaged or closed).
func get_dots_label() -> Label:
	return _dots_label if _open and is_instance_valid(_dots_label) else null


## True once the Thanks entries are usable (always true on an unpaged card's beat 2).
func is_thanks_ready() -> bool:
	return _open and _beat == 2 and _guard_left <= 0.0


## The reveal schedule of a page of `count` lines: [{index, start, duration}] (line n starts at n * step).
static func reveal_schedule(count: int, step: float = REVEAL_STEP, fade: float = REVEAL_FADE) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in count:
		out.append({"index": i, "start": i * step, "duration": fade})
	return out


## Seconds until a page of `count` lines is fully shown.
static func reveal_total(count: int, step: float = REVEAL_STEP, fade: float = REVEAL_FADE) -> float:
	return 0.0 if count <= 0 or step <= 0.0 else (count - 1) * step + fade


## See the header. Additive: never changes the lock, `beat_changed` or the legacy lines when it returns false.
func set_pages(pages: Array, options: Dictionary = {}) -> bool:
	if not _open or _beat != 1 or _paged:
		return false
	var valid: Array[Dictionary] = _valid_pages(pages)
	if valid.is_empty():
		return false
	_pages = valid
	_paged = true
	_reveal_step = maxf(0.0, float(options.get("reveal_step", REVEAL_STEP)))
	_reveal_fade = maxf(0.0, float(options.get("reveal_fade", REVEAL_FADE)))
	_page = 0
	_show_page()
	set_process(true)
	page_changed.emit(0, _pages.size())
	return true


## The frame clock of a paged card (also callable by a test with a made-up delta): the reveal fade, the Thanks guard and the
## debounce clock. Nothing runs on an unpaged or closed card.
func tick(delta: float) -> void:
	if not _open or not _paged:
		return
	_elapsed += maxf(delta, 0.0)
	if _revealing:
		_reveal_t += maxf(delta, 0.0)
		_apply_reveal()
	if _guard_left > 0.0:
		_guard_left -= maxf(delta, 0.0)
		if _guard_left <= 0.0:
			_guard_left = 0.0
			_enable_thanks()


func _process(delta: float) -> void:
	tick(delta)


## The pages copied and normalised, or [] when any is invalid.
func _valid_pages(pages: Array) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if pages.is_empty() or pages.size() > MAX_PAGES:
		return none
	var out: Array[Dictionary] = []
	for entry: Variant in pages:
		if not entry is Dictionary:
			return none
		var title: Variant = (entry as Dictionary).get("title")
		var lines: Variant = (entry as Dictionary).get("lines")
		if not title is String or (title as String).strip_edges().is_empty() or not lines is Array:
			return none
		if (lines as Array).is_empty() or (lines as Array).size() > MAX_PAGE_LINES:
			return none
		var plain: Array[String] = []
		for line: Variant in lines:
			if not line is String or (line as String).strip_edges().is_empty():
				return none
			plain.append(line)
		out.append({"id": str((entry as Dictionary).get("id", "")), "title": title, "lines": plain})
	return out


## Builds the current page's title, lines and dots in place and starts its reveal.
func _show_page() -> void:
	var page: Dictionary = _pages[_page]
	_title_label.text = page["title"]
	for label: Label in _line_labels:
		if is_instance_valid(label):
			_column.remove_child(label)
			label.queue_free()
	_line_labels.clear()
	var lines: Array = page["lines"]
	for i: int in lines.size():
		var label: Label = _wrapped_label("Line%d" % (i + 1), lines[i], MenuStyle.BODY_COLOR)
		_column.add_child(label)
		_column.move_child(label, 1 + i)
		_line_labels.append(label)
	if _dots_label == null:
		_dots_label = _wrapped_label("Dots", "", MenuStyle.ACCENT_COLOR)
		_dots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_dots_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_column.add_child(_dots_label)
	_column.move_child(_dots_label, 1 + lines.size())
	var dots: Array[String] = []
	for i: int in _pages.size():
		dots.append(DOT_ON if i == _page else DOT_OFF)
	_dots_label.text = " ".join(dots)
	_dots_label.visible = _pages.size() > 1
	_reveal_t = 0.0
	_revealing = _reveal_step > 0.0
	_apply_reveal()


func _apply_reveal() -> void:
	if not _revealing:
		for label: Label in _line_labels:
			label.modulate.a = 1.0
		return
	var done: bool = true
	for i: int in _line_labels.size():
		var alpha: float = 1.0
		if _reveal_fade > 0.0:
			alpha = clampf((_reveal_t + 0.000001 - i * _reveal_step) / _reveal_fade, 0.0, 1.0)  # epsilon: 1.4 s is complete
		else:
			alpha = 1.0 if _reveal_t >= i * _reveal_step else 0.0
		_line_labels[i].modulate.a = alpha
		if alpha < 1.0:
			done = false
	if done:
		_revealing = false


func _complete_reveal() -> void:
	_revealing = false
	_apply_reveal()


## One Continue activation on a paged card: debounced; the first one during a reveal completes the page.
func _activate_paged() -> void:
	if _has_last_activation and _elapsed - _last_activation < DEBOUNCE_SECONDS:
		return
	_has_last_activation = true
	_last_activation = _elapsed
	if _revealing:
		_complete_reveal()
		return
	if _page < _pages.size() - 1:
		_page += 1
		_show_page()
		page_changed.emit(_page, _pages.size())
	else:
		_show_beat_two()


func _enable_thanks() -> void:
	if not _open or _beat != 2:
		return
	var card: Dictionary = _data.get_card()
	_list.set_items(_items([
		{"id": ID_BACK, "label": str(card["back"])},
		{"id": ID_QUIT, "label": str(card["quit"])},
	]))
	thanks_ready.emit()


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
	_column = column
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
				if _paged:
					_activate_paged()
				else:
					_show_beat_two()
		ID_QUIT:
			if _beat == 2 and _guard_left <= 0.0:
				_do_quit()
		ID_BACK:
			if _beat == 2 and _guard_left <= 0.0:
				_do_return()


func _on_cancelled() -> void:
	pass  # Esc does nothing: it never quits and never goes back


func _show_beat_two() -> void:
	var card: Dictionary = _data.get_card()
	_beat = 2
	_title_label.text = str(card["thanks"])
	for label: Label in _line_labels:
		label.visible = false
	if _paged:
		# Visible readiness: the entries are greyed and cannot be chosen until the guard has run out (see the header).
		_revealing = false
		if is_instance_valid(_dots_label):
			_dots_label.visible = false
		_guard_left = THANKS_GUARD_SECONDS
		var disabled: Array[Dictionary] = []
		for entry: Dictionary in [{"id": ID_BACK, "label": str(card["back"])}, {"id": ID_QUIT, "label": str(card["quit"])}]:
			disabled.append({"id": entry["id"], "label": entry["label"], "enabled": false})
		_list.set_items(disabled)
	else:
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
	_revealing = false
	_guard_left = 0.0
	set_process(false)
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
