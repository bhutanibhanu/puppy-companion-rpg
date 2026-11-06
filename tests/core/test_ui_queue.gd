## T11: the UI facade (scripts/core/ui.gd) and the dialogue box view: line queue and advance,
## dialogue_started/ended ids and order, the "dialogue"/"choice" input locks, awaited say() and
## choose(), choice mapping (1-4, arrows + confirm, cancel), input-event hygiene (consumed keys,
## echoes, same-frame guard), bubbles (no lock, follows its node, auto-hide, freed node,
## replace), toasts, the dialogue-lane seam (play_dialogue + handler), and the idle autoload.
## Every test uses a FRESH ui.gd instance under the tree root (never the UI autoload, which must
## stay idle), waits with a time budget (_wait_until), frees what it made and pops its locks.
extends "res://tests/test_case.gd"

const UIScript := preload("res://scripts/core/ui.gd")
const DialogueBox := preload("res://scripts/dialogue/dialogue_box.gd")
const DialogueBoxScene := preload("res://scenes/ui/dialogue_box.tscn")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const WAIT_MS: int = 2000
const ChoiceState := UIScript.ChoiceState
const DialogueQueue := UIScript.DialogueQueue

## Records every `_unhandled_input` action press it sees (to prove consumed keys don't leak).
const PROBE_SOURCE: String = """extends Node
var seen: Array = []
func _unhandled_input(event: InputEvent) -> void:
	for action in [&"interact", &"confirm", &"cancel", &"choice_1", &"choice_2", &"choice_3", &"choice_4", &"move_up", &"move_down"]:
		if event.is_action_pressed(action, true):
			seen.append(action)
"""


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestUI"
	_tree().root.add_child(ui)
	return ui


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await _tree().process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## Starts coroutine `c` without waiting. The returned state gets done = true and value = its
## result when it finishes.
func _start(c: Callable) -> Dictionary:
	var state: Dictionary = {"done": false, "value": null}
	var run := func() -> void:
		state["value"] = await c.call()
		state["done"] = true
	run.call()
	return state


func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _key(keycode: Key, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	event.echo = echo
	return event


func _probe() -> Node:
	var script := GDScript.new()
	script.source_code = PROBE_SOURCE
	script.reload()
	var probe: Node = Node.new()
	probe.set_script(script)
	probe.name = "InputProbe"
	_tree().root.add_child(probe)
	return probe


func _box(ui: UIScript) -> DialogueBox:
	return ui.get_dialogue_box() as DialogueBox


## Records Events.dialogue_started/ended and input_lock_changed into `log` until disconnected.
func _record(log: Array) -> Array[Callable]:
	var on_started := func(id: String) -> void: log.append("started:" + id)
	var on_ended := func(id: String) -> void: log.append("ended:" + id)
	var on_lock := func(locked: bool) -> void: log.append("lock:%s" % locked)
	Events.dialogue_started.connect(on_started)
	Events.dialogue_ended.connect(on_ended)
	Events.input_lock_changed.connect(on_lock)
	return [on_started, on_ended, on_lock]


func _unrecord(handlers: Array[Callable]) -> void:
	Events.dialogue_started.disconnect(handlers[0])
	Events.dialogue_ended.disconnect(handlers[1])
	Events.input_lock_changed.disconnect(handlers[2])


# --- Pure logic --------------------------------------------------------------------------------

func test_dialogue_queue_push_current_advance() -> void:
	var q: DialogueQueue = DialogueQueue.new()
	assert_true(q.is_empty())
	assert_eq(q.current(), {})
	assert_eq(q.advance(), {})
	var a: int = q.push("Sam", "one", "d")
	var b: int = q.push("Emma", "two")
	assert_true(b > a, "tokens increase")
	assert_eq(q.size(), 2)
	assert_eq(q.current(), {"speaker": "Sam", "text": "one", "id": "d", "token": a})
	assert_true(q.has(a) and q.has(b))
	assert_eq(q.advance()["text"], "one", "advance removes the current line")
	assert_false(q.has(a))
	assert_eq(q.current()["text"], "two")
	assert_eq(q.current()["id"], "")
	q.advance()
	assert_true(q.is_empty())


func test_choice_number_keys_map_to_existing_options_only() -> void:
	assert_eq(ChoiceState.number_index(&"choice_1", 3), 0)
	assert_eq(ChoiceState.number_index(&"choice_3", 3), 2)
	assert_eq(ChoiceState.number_index(&"choice_4", 3), -1, "no 4th option")
	assert_eq(ChoiceState.number_index(&"choice_4", 6), 3)
	assert_eq(ChoiceState.number_index(&"confirm", 3), -1, "not a number action")
	var c: ChoiceState = ChoiceState.new(PackedStringArray(["a", "b"]))
	assert_eq(c.apply(&"choice_2"), 1)
	assert_eq(c.apply(&"choice_3"), ChoiceState.PENDING, "out-of-range number is ignored")
	assert_true(c.handles(&"choice_3"), "but still consumed")


func test_choice_cursor_wraps_and_confirm_or_interact_pick_it() -> void:
	assert_eq(ChoiceState.move_cursor(0, -1, 3), 2)
	assert_eq(ChoiceState.move_cursor(2, 1, 3), 0)
	assert_eq(ChoiceState.move_cursor(0, 1, 0), 0)
	var c: ChoiceState = ChoiceState.new(PackedStringArray(["a", "b", "c"]))
	assert_eq(c.cursor, 0, "cursor starts on the first option")
	assert_eq(c.apply(&"move_down"), ChoiceState.PENDING)
	assert_eq(c.apply(&"move_down"), ChoiceState.PENDING)
	assert_eq(c.cursor, 2)
	assert_eq(c.apply(&"confirm"), 2)
	assert_eq(c.apply(&"move_up"), ChoiceState.PENDING)
	assert_eq(c.apply(&"interact"), 1)
	assert_eq(c.apply(&"observe"), ChoiceState.PENDING)
	assert_false(c.handles(&"observe"))


func test_choice_cancel_only_when_allowed() -> void:
	var strict: ChoiceState = ChoiceState.new(PackedStringArray(["a"]))
	assert_eq(strict.apply(&"cancel"), ChoiceState.PENDING)
	assert_false(strict.handles(&"cancel"), "not consumed: a pause menu may use it")
	var lax: ChoiceState = ChoiceState.new(PackedStringArray(["a"]), true)
	assert_eq(lax.apply(&"cancel"), -1)
	assert_true(lax.handles(&"cancel"))


func test_action_for_event_ignores_echoes() -> void:
	assert_eq(UIScript.action_for_event(_key(KEY_E)), &"interact")
	assert_eq(UIScript.action_for_event(_key(KEY_ENTER)), &"confirm")
	assert_eq(UIScript.action_for_event(_key(KEY_2)), &"choice_2")
	assert_eq(UIScript.action_for_event(_key(KEY_UP)), &"move_up")
	assert_eq(UIScript.action_for_event(_key(KEY_E, true)), &"", "echo")
	assert_eq(UIScript.action_for_event(_key(KEY_Q)), &"", "observe is not a UI action")


# --- Autoload and view -------------------------------------------------------------------------

func test_real_ui_autoload_is_idle_until_first_use() -> void:
	assert_eq(UI.get_script(), UIScript)
	assert_eq(UI.get_child_count(), 0, "no CanvasLayer, dialogue box or toast at boot")
	assert_false(UI.is_built())
	assert_false(UI.is_dialogue_open())
	assert_false(UI.is_choice_open())
	assert_eq(UI.get_current_line(), {})
	assert_false(UI.has_dialogue_handler())
	assert_eq(UI.get_dialogue_box(), null)


func test_dialogue_box_scene_instances_headless_and_shows_lines_and_choices() -> void:
	var layer := CanvasLayer.new()
	var box: DialogueBox = DialogueBoxScene.instantiate()
	layer.add_child(box)
	_tree().root.add_child(layer)
	await _frames(1)
	assert_false(box.is_line_visible(), "starts hidden")
	assert_false(box.is_choices_visible())
	var panel: Control = box.get_node("LinePanel")
	assert_eq(panel.size, Vector2(464, 72), "bottom panel: full width minus 8 px margins, 72 px tall")
	assert_eq(panel.position, Vector2(8, 192), "6 px above the bottom of the 480x270 view")
	box.show_line("Sam", "Hello there.")
	assert_true(box.is_line_visible())
	assert_eq(box.get_speaker_text(), "Sam")
	assert_true(box.is_speaker_visible())
	assert_eq(box.get_body_text(), "Hello there.")
	box.show_line("", "A quiet note.")
	assert_false(box.is_speaker_visible(), "no speaker, no name row")
	box.show_choices(PackedStringArray(["Yes", "No"]), 1)
	assert_true(box.is_choices_visible())
	assert_eq(box.get_option_texts(), PackedStringArray(["  1. Yes", "> 2. No"]))
	assert_eq(box.get_highlighted_index(), 1)
	box.set_cursor(0)
	assert_eq(box.get_option_texts(), PackedStringArray(["> 1. Yes", "  2. No"]))
	box.hide_choices()
	box.hide_line()
	assert_false(box.is_choices_visible())
	assert_eq(box.get_option_texts(), PackedStringArray())
	assert_false(box.is_line_visible())
	await _free(layer)


# --- Dialogue ----------------------------------------------------------------------------------

func test_say_locks_opens_panel_and_advance_closes_with_ended() -> void:
	var ui: UIScript = _ui()
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var state: Dictionary = _start(ui.say.bind("Sam", "Hello", "greet"))
	assert_true(ui.is_dialogue_open())
	assert_eq(ui.get_dialogue_id(), "greet")
	assert_has(GameState.get_input_lock_reasons(), UIScript.LOCK_DIALOGUE)
	assert_eq(ui.get_current_line(), {"speaker": "Sam", "text": "Hello", "id": "greet"})
	assert_true(_box(ui).is_line_visible())
	assert_eq(_box(ui).get_speaker_text(), "Sam")
	assert_eq(_box(ui).get_body_text(), "Hello")
	assert_true(ui.handle_action(&"interact"), "consumed in the frame it opened")
	assert_true(ui.is_dialogue_open(), "...but not advanced (same-frame guard)")
	assert_false(state["done"])
	await _frames(1)
	assert_false(ui.handle_action(&"observe"), "non-UI action not consumed")
	assert_true(ui.handle_action(&"confirm"), "confirm dismisses")
	assert_true(state["done"], "say() returned when its line was dismissed")
	assert_false(ui.is_dialogue_open())
	assert_false(GameState.is_input_locked(), "lock popped on close")
	assert_false(_box(ui).is_line_visible())
	assert_eq(ui.get_current_line(), {})
	assert_eq(log, ["lock:true", "started:greet", "lock:false", "ended:greet"],
			"lock pushed then started; lock popped then ended")
	assert_false(ui.advance(), "nothing to advance")
	_unrecord(handlers)
	await _free(ui)


func test_lines_said_while_open_queue_into_one_dialogue() -> void:
	var ui: UIScript = _ui()
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var first: Dictionary = _start(ui.say.bind("A", "one", "d1"))
	var second: Dictionary = _start(ui.say.bind("B", "two", "other"))
	assert_eq(ui.get_queue_size(), 2)
	assert_eq(ui.get_current_line()["text"], "one")
	await _frames(1)
	ui.advance()
	assert_true(first["done"])
	assert_false(second["done"])
	assert_eq(ui.get_current_line(), {"speaker": "B", "text": "two", "id": "other"})
	assert_eq(_box(ui).get_speaker_text(), "B")
	ui.advance()
	assert_true(second["done"])
	assert_eq(log, ["lock:true", "started:d1", "lock:false", "ended:d1"],
			"one dialogue, reported with the id of the line that opened it")
	_unrecord(handlers)
	await _free(ui)


func test_awaited_say_then_say_stays_one_dialogue() -> void:
	var ui: UIScript = _ui()
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var state: Dictionary = _start(func() -> Variant:
		await ui.say("A", "one", "seq")
		await ui.say("A", "two", "seq")
		return "finished")
	await _frames(1)
	ui.advance()
	assert_true(ui.is_dialogue_open(), "the awaiter queued the next line before the panel closed")
	assert_eq(ui.get_current_line()["text"], "two")
	assert_true(GameState.is_input_locked(), "no unlocked gap between lines")
	ui.advance()
	assert_eq(state["value"], "finished")
	assert_eq(log, ["lock:true", "started:seq", "lock:false", "ended:seq"])
	_unrecord(handlers)
	await _free(ui)


func test_say_lines_returns_after_the_last_line() -> void:
	var ui: UIScript = _ui()
	var state: Dictionary = _start(ui.say_lines.bind("Sign", PackedStringArray(["a", "b", "c"]), "sign"))
	var seen: Array = []
	for i: int in 3:
		await _frames(1)
		seen.append(ui.get_current_line().get("text"))
		assert_false(state["done"], "not done before line %d is dismissed" % (i + 1))
		ui.advance()
	assert_eq(seen, ["a", "b", "c"])
	assert_true(state["done"])
	assert_false(ui.is_dialogue_open())
	assert_false(GameState.is_input_locked())
	await _free(ui)


# --- Choice ------------------------------------------------------------------------------------

func test_choose_number_keys_pick_and_out_of_range_is_ignored() -> void:
	var ui: UIScript = _ui()
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var state: Dictionary = _start(ui.choose.bind(PackedStringArray(["Yes", "No", "Maybe"])))
	assert_true(ui.is_choice_open())
	assert_has(GameState.get_input_lock_reasons(), UIScript.LOCK_CHOICE)
	assert_true(_box(ui).is_choices_visible())
	assert_eq(ui.get_choice_options(), PackedStringArray(["Yes", "No", "Maybe"]))
	assert_eq(_box(ui).get_option_texts(), PackedStringArray(["> 1. Yes", "  2. No", "  3. Maybe"]))
	assert_true(ui.handle_action(&"choice_1"))
	assert_true(ui.is_choice_open(), "ignored in the frame it opened")
	await _frames(1)
	assert_true(ui.handle_action(&"choice_4"), "out-of-range number consumed")
	assert_true(ui.is_choice_open(), "...and ignored")
	assert_true(ui.handle_action(&"choice_2"))
	assert_true(state["done"])
	assert_eq(state["value"], 1)
	assert_false(ui.is_choice_open())
	assert_false(_box(ui).is_choices_visible())
	assert_false(GameState.is_input_locked())
	assert_eq(log, ["lock:true", "lock:false"], "a choice is not a dialogue: no started/ended")
	_unrecord(handlers)
	await _free(ui)


func test_choose_arrows_then_confirm_or_interact() -> void:
	var ui: UIScript = _ui()
	var options := PackedStringArray(["a", "b", "c"])
	var state: Dictionary = _start(ui.choose.bind(options))
	await _frames(1)
	ui.handle_action(&"move_down")
	ui.handle_action(&"move_down")
	assert_eq(ui.get_choice_cursor(), 2)
	assert_eq(_box(ui).get_highlighted_index(), 2, "the view follows the cursor")
	ui.handle_action(&"move_up")
	ui.handle_action(&"confirm")
	assert_eq(state["value"], 1)
	state = _start(ui.choose.bind(options))
	await _frames(1)
	ui.handle_action(&"move_up")
	assert_eq(ui.get_choice_cursor(), 2, "wraps from the first to the last")
	ui.handle_action(&"interact")
	assert_eq(state["value"], 2)
	assert_eq(ui.get_choice_cursor(), -1)
	await _free(ui)


func test_choose_cancel_returns_minus_one_only_when_allowed() -> void:
	var ui: UIScript = _ui()
	var options := PackedStringArray(["a", "b"])
	var strict: Dictionary = _start(ui.choose.bind(options))
	await _frames(1)
	assert_false(ui.handle_action(&"cancel"), "not allowed: not consumed")
	assert_true(ui.is_choice_open(), "not allowed: still open")
	ui.handle_action(&"choice_1")
	assert_eq(strict["value"], 0)
	var lax: Dictionary = _start(ui.choose.bind(options, true))
	await _frames(1)
	assert_true(ui.handle_action(&"cancel"))
	assert_eq(lax["value"], -1)
	assert_false(GameState.is_input_locked())
	await _free(ui)


func test_choose_empty_or_while_open_returns_minus_one_at_once() -> void:
	var ui: UIScript = _ui()
	var empty: int = await ui.choose(PackedStringArray())
	assert_eq(empty, -1)
	assert_false(ui.is_choice_open())
	assert_false(GameState.is_input_locked())
	assert_false(ui.is_built(), "nothing built for an empty choice")
	var first: Dictionary = _start(ui.choose.bind(PackedStringArray(["a"])))
	var second: Dictionary = _start(ui.choose.bind(PackedStringArray(["b"])))
	assert_true(second["done"])
	assert_eq(second["value"], -1, "a second choice is refused")
	assert_eq(ui.get_choice_options(), PackedStringArray(["a"]), "the first stays")
	await _frames(1)
	ui.handle_action(&"confirm")
	assert_eq(first["value"], 0)
	await _free(ui)


func test_choose_more_than_four_numbers_reach_four_arrows_reach_all() -> void:
	var ui: UIScript = _ui()
	var options := PackedStringArray(["a", "b", "c", "d", "e", "f"])
	var state: Dictionary = _start(ui.choose.bind(options))
	await _frames(1)
	var texts: PackedStringArray = _box(ui).get_option_texts()
	assert_eq(texts[3], "  4. d")
	assert_eq(texts[4], "     e", "no number key past 4")
	ui.handle_action(&"choice_4")
	assert_eq(state["value"], 3)
	state = _start(ui.choose.bind(options))
	await _frames(1)
	ui.handle_action(&"move_up")
	ui.handle_action(&"confirm")
	assert_eq(state["value"], 5, "arrows reach the 6th option")
	await _free(ui)


func test_question_line_with_choice_takes_input_first() -> void:
	var ui: UIScript = _ui()
	ui.say("Emma", "Want to say hi?", "q")
	var state: Dictionary = _start(ui.choose.bind(PackedStringArray(["Yes", "No"])))
	await _frames(1)
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray([UIScript.LOCK_DIALOGUE, UIScript.LOCK_CHOICE]))
	ui.handle_action(&"interact")
	assert_eq(state["value"], 0, "interact picked the option, it did not dismiss the line")
	assert_true(ui.is_dialogue_open())
	assert_true(GameState.is_input_locked(), "the dialogue lock is still held")
	ui.handle_action(&"interact")
	assert_false(ui.is_dialogue_open())
	assert_false(GameState.is_input_locked())
	await _free(ui)


# --- Input events ------------------------------------------------------------------------------

func test_ui_keys_are_consumed_and_never_reach_unhandled_input() -> void:
	var ui: UIScript = _ui()
	var probe: Node = _probe()  # added after the UI: it is dispatched to first among siblings
	var root: Window = _tree().root
	var state: Dictionary = _start(ui.choose.bind(PackedStringArray(["a", "b", "c"])))
	await _frames(1)
	root.push_input(_key(KEY_DOWN))
	root.push_input(_key(KEY_2))
	assert_eq(state["value"], 1, "the number key picked option 2")
	assert_eq(probe.get("seen"), [], "the arrow and number keys reached no _unhandled_input")
	root.push_input(_key(KEY_2))
	assert_eq(probe.get("seen"), [&"choice_2"], "with nothing open the UI lets keys through")
	ui.say("A", "line")
	await _frames(1)
	root.push_input(_key(KEY_E, true))
	assert_true(ui.is_dialogue_open(), "a key echo does not advance")
	root.push_input(_key(KEY_ENTER))
	assert_false(ui.is_dialogue_open(), "Enter advances")
	assert_eq(probe.get("seen"), [&"choice_2"], "the echo and Enter were not leaked either")
	await _free(probe)
	await _free(ui)


func test_freeing_the_ui_pops_its_locks() -> void:
	var ui: UIScript = _ui()
	ui.say("A", "line")
	ui.choose(PackedStringArray(["a"]))
	assert_eq(GameState.get_input_lock_reasons().size(), 2)
	ui.free()
	assert_false(GameState.is_input_locked(), "a UI that is gone never leaves the player locked")


# --- Bubbles and toasts ------------------------------------------------------------------------

func test_bubble_follows_its_node_pushes_no_lock_and_auto_hides() -> void:
	var ui: UIScript = _ui()
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var npc := Node2D.new()
	npc.position = Vector2(100, 100)
	_tree().root.add_child(npc)
	ui.bubble(npc, "Hi there!", 0.15)
	var b: Control = ui.get_bubble(npc)
	assert_true(b != null, "bubble shown")
	assert_false(GameState.is_input_locked(), "non-blocking: no lock")
	assert_eq(log, [], "no lock change, no dialogue")
	assert_false(ui.is_dialogue_open())
	assert_false(ui.is_built(), "bubbles need no UI layer")
	assert_eq((b.get_child(0) as Label).text, "Hi there!")
	assert_eq(b.z_index, UIScript.BUBBLE_Z)
	assert_false(b.z_as_relative)
	var offset: Vector2 = b.global_position - npc.global_position
	assert_eq(b.global_position.y + b.size.y, npc.global_position.y + UIScript.BUBBLE_BOTTOM, "sits above the node")
	assert_true(absf(offset.x + b.size.x * 0.5) <= 0.5, "centered on the node")
	npc.position += Vector2(32, -16)
	await _frames(1)
	assert_eq(b.global_position - npc.global_position, offset, "moved with the node")
	assert_true(await _wait_until(func() -> bool: return ui.get_bubble(npc) == null), "auto-hid")
	await _frames(1)
	assert_false(is_instance_valid(b), "freed")
	_unrecord(handlers)
	await _free(npc)
	await _free(ui)


func test_bubble_on_a_stepping_grid_actor_stays_above_it() -> void:
	var ui: UIScript = _ui()
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 8, 8))
	var npc := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.05
	npc.add_child(mover)
	_tree().root.add_child(npc)
	mover.setup(grid, Vector2i(2, 2))
	ui.bubble(npc, "Morning!", 1.0)
	var b: Control = ui.get_bubble(npc)
	var offset: Vector2 = b.global_position - npc.global_position
	assert_true(mover.try_step(Vector2i.RIGHT))
	var drift: Array = []
	while mover.is_moving():
		await _tree().process_frame
		drift.append(b.global_position - npc.global_position - offset)
	for d: Vector2 in drift:
		assert_eq(d, Vector2.ZERO, "anchored every frame of the step")
	assert_eq(npc.position, WorldGrid.cell_to_world(Vector2i(3, 2)))
	await _free(npc)
	await _free(ui)


func test_bubble_on_a_freed_node_disappears_without_errors() -> void:
	var ui: UIScript = _ui()
	var npc := Node2D.new()
	_tree().root.add_child(npc)
	ui.bubble(npc, "Bye", 0.05)
	var b: Control = ui.get_bubble(npc)
	npc.free()
	assert_false(is_instance_valid(b), "bubble freed with its node")
	await _frames(1)
	var other := Node2D.new()
	_tree().root.add_child(other)
	ui.bubble(other, "Still fine", 0.05)
	assert_true(ui.get_bubble(other) != null, "bubbles keep working after a freed node")
	await _wait_until(func() -> bool: return ui.get_bubble(other) == null)
	await _free(other)
	await _free(ui)


func test_second_bubble_on_the_same_node_replaces_the_first() -> void:
	var ui: UIScript = _ui()
	var npc := Node2D.new()
	_tree().root.add_child(npc)
	ui.bubble(npc, "one", 1.0)
	var first: Control = ui.get_bubble(npc)
	ui.bubble(npc, "two", 1.0)
	var second: Control = ui.get_bubble(npc)
	assert_true(second != first)
	assert_eq((second.get_child(0) as Label).text, "two")
	var bubbles: int = 0
	for child: Node in npc.get_children():
		if child is Control:
			bubbles += 1
	assert_eq(bubbles, 1, "only one bubble on the node")
	await _free(npc)
	await _free(ui)


func test_toast_shows_and_auto_hides_without_a_lock() -> void:
	var ui: UIScript = _ui()
	ui.toast("Saved (placeholder)", 0.05)
	assert_true(ui.is_toast_visible())
	assert_eq(ui.get_toast_text(), "Saved (placeholder)")
	assert_false(GameState.is_input_locked())
	assert_true(await _wait_until(func() -> bool: return not ui.is_toast_visible()), "auto-hid")
	assert_eq(ui.get_toast_text(), "")
	await _free(ui)


# --- Dialogue-lane seam ------------------------------------------------------------------------

func test_play_dialogue_without_handler_plays_the_placeholder_lines() -> void:
	var ui: UIScript = _ui()
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var state: Dictionary = _start(ui.play_dialogue.bind("", "Sign", PackedStringArray(["x"]), "neighborhood.sign"))
	assert_eq(ui.get_current_line(), {"speaker": "Sign", "text": "x", "id": "neighborhood.sign"})
	await _frames(1)
	ui.advance()
	assert_true(state["done"])
	assert_eq(log, ["lock:true", "started:neighborhood.sign", "lock:false", "ended:neighborhood.sign"])
	_unrecord(handlers)
	await _free(ui)


func test_play_dialogue_defers_to_a_registered_handler_for_its_dialogue_id() -> void:
	var ui: UIScript = _ui()
	var calls: Array = []
	var source := Node.new()
	var handled := func(id: String, from: Node) -> bool:
		calls.append([id, from])
		await _tree().process_frame
		return id == "real"
	ui.set_dialogue_handler(handled)
	assert_true(ui.has_dialogue_handler())
	var state: Dictionary = _start(ui.play_dialogue.bind("real", "Bowl", PackedStringArray(["fallback"]), "bowl", source))
	assert_true(await _wait_until(func() -> bool: return state["done"]), "handler ran")
	assert_eq(calls, [["real", source]])
	assert_false(ui.is_dialogue_open(), "handled: no placeholder lines")
	state = _start(ui.play_dialogue.bind("unknown", "Bowl", PackedStringArray(["fallback"]), "bowl"))
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()), "not handled: fallback")
	assert_eq(ui.get_current_line(), {"speaker": "Bowl", "text": "fallback", "id": "unknown"})
	await _frames(1)
	ui.advance()
	assert_true(state["done"])
	calls.clear()
	ui.play_dialogue("", "Bowl", PackedStringArray(["no id"]), "bowl")
	assert_eq(calls, [], "no dialogue_id: the handler is not asked")
	assert_eq(ui.get_dialogue_id(), "bowl")
	await _frames(1)
	ui.advance()
	ui.clear_dialogue_handler()
	assert_false(ui.has_dialogue_handler())
	source.free()
	await _free(ui)
