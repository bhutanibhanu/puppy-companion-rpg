## dialogue-m1 T4: DialogueDirector presents runner output through a FRESH ui.gd instance (never
## the UI autoload, which must stay idle) as one UI dialogue: handler registration and cleanup,
## unknown ids (placeholder lines), a branching conversation driven by ui.handle_action, a
## text-less choice keeping the previous line, cancel, re-entry, interruption (UI freed mid-line,
## director freed mid-choice) and a repeated interaction taking the flag variant.
## Each test uses a fresh game_state.gd instance for flags and stats. The UI pushes its locks on
## the GameState autoload, so every test checks they are released. Every await has a budget.
extends "res://tests/test_case.gd"

const UIScript := preload("res://scripts/core/ui.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const WAIT_MS: int = 2000
const ID: String = "t.talk"
const NO_LOCKS: PackedStringArray = []


# --- Helpers ---

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _fixture() -> DialogueDB:
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [
		{
			"id": ID,
			"start": "hello",
			"variants": [{"if": {"flag": "t.talked"}, "start": "again"}],
			"nodes": {
				"hello": {"speaker": "Mom", "text": ["Hi there.", "Can you help?"],
					"effects": [{"set_flag": "t.greeted"}], "next": "ask"},
				"ask": {"speaker": "Mom", "text": "Feed {puppy} or play?", "cancel_next": "later",
					"choices": [
						{"text": "Feed", "next": "fed", "effects": [{"stats": {"bond": 2}}]},
						{"text": "Play", "next": "played", "effects": [{"set_flag": "t.played"}]},
					]},
				"fed": {"speaker": "Mom", "text": "Yum.", "effects": [{"set_flag": "t.fed"}],
					"next": "menu"},
				"menu": {"choices": [
					{"text": "Pet", "once": true, "next": "menu", "effects": [{"set_flag": "t.petted"}]},
					{"text": "Done", "next": "bye"},
				]},
				"played": {"speaker": "Mom", "text": ["Fun!", "Tired now."], "next": "bye"},
				"later": {"speaker": "Mom", "text": "Maybe later.", "next": null},
				"bye": {"speaker": "Mom", "text": "Bye.", "effects": [{"set_flag": "t.talked"}]},
				"again": {"speaker": "Mom", "text": "Hello again."},
			},
		},
		{
			"id": "t.short",
			"start": "a",
			"nodes": {"a": {"speaker": "Sign", "text": "Welcome.", "effects": [{"set_flag": "t.short"}]}},
		},
	]}, "director_fixture.json")
	assert_eq(db.get_errors(), PackedStringArray(), "fixture validates")
	return db


func _state() -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	return gs


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestUI"
	_tree().root.add_child(ui)
	return ui


func _director(ui: UIScript, db: DialogueDB, gs: Node) -> DialogueDirector:
	var d: DialogueDirector = DialogueDirector.new()
	d.name = "TestDialogueDirector"
	d.ui = ui
	d.db = db
	d.state = gs
	_tree().root.add_child(d)
	return d


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await _tree().process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## Starts coroutine `c` without waiting; the state gets done/value when it returns.
func _start(c: Callable) -> Dictionary:
	var st: Dictionary = {"done": false, "value": null}
	var run := func() -> void:
		st["value"] = await c.call()
		st["done"] = true
	run.call()
	return st


## Presses `action` on the ui in a later process frame (the UI ignores input in the frame a line
## or menu opened). Waits for the frame COUNT to change: a test that starts inside the runner's
## _process gets process_frame in that same frame. Returns whether the ui used it.
func _press(ui: UIScript, action: StringName) -> bool:
	var frame: int = Engine.get_process_frames()
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while Engine.get_process_frames() == frame and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return ui.handle_action(action)


func _line(ui: UIScript) -> String:
	return ui.get_current_line().get("text", "")


func _record(log: Array) -> Array[Callable]:
	var on_started := func(id: String) -> void: log.append("started:" + id)
	var on_ended := func(id: String) -> void: log.append("ended:" + id)
	Events.dialogue_started.connect(on_started)
	Events.dialogue_ended.connect(on_ended)
	return [on_started, on_ended]


func _unrecord(handlers: Array[Callable]) -> void:
	Events.dialogue_started.disconnect(handlers[0])
	Events.dialogue_ended.disconnect(handlers[1])


# --- Tests ---

func test_registers_on_enter_and_clears_only_its_own_handler_on_exit() -> void:
	var ui: UIScript = _ui()
	var db: DialogueDB = _fixture()
	var a: DialogueDirector = _director(ui, db, null)
	assert_true(ui.has_dialogue_handler(), "registered on enter")
	assert_eq(a.get_db(), db)
	a.free()
	assert_false(ui.has_dialogue_handler(), "cleared on exit")
	a = _director(ui, db, null)
	var b: DialogueDirector = _director(ui, db, null)
	a.free()
	assert_true(ui.has_dialogue_handler(), "a newer director's handler stays")
	b.free()
	assert_false(ui.has_dialogue_handler(), "the newer one clears its own")
	assert_false(UI.has_dialogue_handler(), "the autoload is never touched")
	await _free(ui)


func test_unknown_id_returns_false_and_placeholder_lines_play() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	assert_false(await d.handle("nope", null))
	assert_false(ui.is_built(), "the UI was not touched")
	assert_false(d.is_running())
	var st: Dictionary = _start(ui.play_dialogue.bind("nope", "Bowl", PackedStringArray(["placeholder"]), "bowl"))
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()))
	assert_eq(ui.get_current_line(), {"speaker": "Bowl", "text": "placeholder", "id": "nope"})
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _free(d)
	await _free(ui)
	gs.free()


func test_branching_conversation_is_one_dialogue_with_effects() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(d.handle.bind(ID, null))
	assert_true(d.is_running())
	assert_eq(ui.get_current_line(), {"speaker": "Mom", "text": "Hi there.", "id": ID})
	assert_eq(ui.get_dialogue_id(), ID)
	assert_true(gs.get_flag("t.greeted"), "node effect applied on entry")
	assert_true(await _press(ui, &"interact"))
	assert_eq(_line(ui), "Can you help?")
	assert_false(ui.is_choice_open())
	assert_true(await _press(ui, &"interact"))
	assert_eq(_line(ui), "Feed Biscuit or play?", "the prompt stays on screen")
	assert_true(ui.is_choice_open())
	assert_eq(ui.get_choice_options(), PackedStringArray(["Feed", "Play"]))
	assert_true(await _press(ui, &"choice_2"))
	assert_false(ui.is_choice_open())
	assert_eq(_line(ui), "Fun!")
	assert_eq(ui.get_queue_size(), 1, "the prompt was dismissed after the next line queued")
	assert_true(gs.get_flag("t.played"), "choice effect applied")
	assert_eq(gs.puppy.get_stat("bond"), 50.0, "the other branch's effect did not apply")
	assert_true(await _press(ui, &"interact"))
	assert_eq(_line(ui), "Tired now.")
	assert_true(await _press(ui, &"interact"))
	assert_eq(_line(ui), "Bye.")
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]), "handle returned")
	assert_eq(st["value"], true)
	assert_false(d.is_running())
	assert_false(ui.is_dialogue_open())
	assert_true(gs.get_flag("t.talked"))
	assert_eq(log, ["started:" + ID, "ended:" + ID], "exactly one started/ended pair")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d)
	await _free(ui)
	gs.free()


func test_text_less_choice_keeps_the_previous_line_on_screen() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(ui.play_dialogue.bind(ID, "Mom", PackedStringArray(["fallback"]), "", null))
	assert_eq(_line(ui), "Hi there.")
	await _press(ui, &"interact")
	await _press(ui, &"interact")
	assert_true(await _press(ui, &"choice_1"))
	assert_eq(_line(ui), "Yum.")
	assert_eq(gs.puppy.get_stat("bond"), 52.0, "Feed: bond +2")
	assert_true(gs.get_flag("t.fed"))
	assert_false(ui.is_choice_open(), "the line before a text-less choice shows first")
	assert_true(await _press(ui, &"interact"))
	assert_true(ui.is_choice_open())
	assert_eq(ui.get_current_line(), {"speaker": "Mom", "text": "Yum.", "id": ID}, "previous line stays")
	assert_eq(ui.get_choice_options(), PackedStringArray(["Pet", "Done"]))
	assert_false(await _press(ui, &"cancel"), "no cancel_next: cancel is not used")
	assert_true(ui.is_choice_open())
	assert_true(await _press(ui, &"choice_1"))
	assert_true(gs.get_flag("t.petted"))
	assert_true(ui.is_choice_open(), "looped back to the menu")
	assert_eq(_line(ui), "Yum.", "a choice right after a choice keeps the prompt")
	assert_eq(ui.get_choice_options(), PackedStringArray(["Done"]), "the once choice is gone")
	assert_true(await _press(ui, &"choice_1"))
	assert_eq(_line(ui), "Bye.")
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_eq(log, ["started:" + ID, "ended:" + ID])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d)
	await _free(ui)
	gs.free()


func test_cancel_follows_cancel_next_and_applies_no_choice_effects() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(d.handle.bind(ID, null))
	await _press(ui, &"interact")
	await _press(ui, &"interact")
	assert_true(ui.is_choice_open())
	assert_true(await _press(ui, &"cancel"))
	assert_false(ui.is_choice_open())
	assert_eq(_line(ui), "Maybe later.")
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_eq(st["value"], true)
	assert_eq(gs.get_flag("t.played"), null)
	assert_eq(gs.puppy.get_stat("bond"), 50.0)
	assert_eq(gs.get_flag("t.talked"), null)
	assert_eq(log, ["started:" + ID, "ended:" + ID])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d)
	await _free(ui)
	gs.free()


func test_handle_while_running_warns_and_starts_nothing() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(d.handle.bind(ID, null))
	assert_true(await d.handle("t.short", null), "re-entry returns true")
	assert_true(await d.handle("nope", null), "re-entry returns true even for an unknown id")
	assert_eq(ui.get_queue_size(), 1, "nothing queued")
	assert_eq(gs.get_flag("t.short"), null, "no second conversation")
	assert_eq(_line(ui), "Hi there.")
	await _press(ui, &"interact")
	await _press(ui, &"interact")
	await _press(ui, &"cancel")
	await _press(ui, &"interact")
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_eq(log, ["started:" + ID, "ended:" + ID])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d)
	await _free(ui)
	gs.free()


func test_ui_freed_mid_line_ends_cleanly_and_a_new_pair_runs() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	var st: Dictionary = _start(d.handle.bind(ID, null))
	await _press(ui, &"interact")
	assert_eq(_line(ui), "Can you help?")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(["dialogue"]))
	await _free(ui)
	assert_true(await _wait_until(func() -> bool: return st["done"]), "handle returned")
	assert_eq(st["value"], true)
	assert_false(d.is_running())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	assert_true(gs.get_flag("t.greeted"), "applied effects stay")
	assert_eq(gs.get_flag("t.talked"), null, "nothing else applied")
	await _frames(2)
	await _free(d)
	# A fresh pair runs a dialogue cleanly.
	var ui2: UIScript = _ui()
	var d2: DialogueDirector = _director(ui2, _fixture(), gs)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st2: Dictionary = _start(ui2.play_dialogue.bind("t.short", "Sign", PackedStringArray(["x"]), "", null))
	assert_eq(ui2.get_current_line(), {"speaker": "Sign", "text": "Welcome.", "id": "t.short"})
	assert_true(await _press(ui2, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st2["done"]))
	assert_true(gs.get_flag("t.short"))
	assert_eq(log, ["started:t.short", "ended:t.short"])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d2)
	await _free(ui2)
	gs.free()


func test_director_freed_mid_choice_closes_what_it_opened() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var db: DialogueDB = _fixture()
	var d: DialogueDirector = _director(ui, db, gs)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(ui.play_dialogue.bind(ID, "Mom", PackedStringArray(["fallback"]), "", null))
	await _press(ui, &"interact")
	await _press(ui, &"interact")
	assert_true(ui.is_choice_open())
	assert_eq(GameState.get_input_lock_reasons().size(), 2, "dialogue + choice")
	await _frames(1)  # past the frame the menu opened in
	await _free(d)
	assert_true(await _wait_until(func() -> bool: return st["done"]), "play_dialogue returned")
	assert_false(ui.has_dialogue_handler())
	assert_false(ui.is_choice_open())
	assert_false(ui.is_dialogue_open())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	assert_eq(log, ["started:" + ID, "ended:" + ID])
	assert_true(gs.get_flag("t.greeted"), "applied effects stay")
	assert_eq(gs.get_flag("t.played"), null, "the menu was closed without applying a choice")
	assert_eq(gs.get_flag("t.fed"), null)
	assert_eq(gs.puppy.get_stat("bond"), 50.0)
	# A new director on the same ui runs cleanly.
	log.clear()
	var d2: DialogueDirector = _director(ui, db, gs)
	var st2: Dictionary = _start(d2.handle.bind("t.short", null))
	assert_eq(_line(ui), "Welcome.")
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st2["done"]))
	assert_eq(st2["value"], true)
	assert_eq(log, ["started:t.short", "ended:t.short"])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d2)
	await _free(ui)
	gs.free()


func test_repeated_interaction_takes_the_flag_variant() -> void:
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var d: DialogueDirector = _director(ui, _fixture(), gs)
	var st: Dictionary = _start(ui.play_dialogue.bind(ID, "Mom", PackedStringArray(["fallback"]), "", null))
	await _press(ui, &"interact")
	await _press(ui, &"interact")
	await _press(ui, &"choice_2")
	await _press(ui, &"interact")
	await _press(ui, &"interact")
	assert_eq(_line(ui), "Bye.")
	await _press(ui, &"interact")
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_true(gs.get_flag("t.talked"))
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	st = _start(ui.play_dialogue.bind(ID, "Mom", PackedStringArray(["fallback"]), "", null))
	assert_eq(ui.get_current_line(), {"speaker": "Mom", "text": "Hello again.", "id": ID})
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_eq(log, ["started:" + ID, "ended:" + ID])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _free(d)
	await _free(ui)
	gs.free()
