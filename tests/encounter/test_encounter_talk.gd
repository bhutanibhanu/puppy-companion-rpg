## encounter-emma-cooper T10: Emma's dialogue data (data/encounters/emma_cooper/dialogue.json) and
## the EncounterTalk presenter. The shipped file loads with no DialogueDB errors, holds every
## required dialogue and terminal node id, uses the spec's intro wording, has no `effects` key, and
## every path through emma_cooper.conversation (decline, watch, greet; asking neither, one or both
## questions, each only once) is driven by scripted choices on a FRESH ui.gd instance (never the UI
## autoload) and returns a trail whose last node id is the decision. A fresh game_state.gd instance
## supplies the tokens and proves no flag is written. The UI pushes its input locks on the GameState
## autoload, so each test checks they are released. Every await has a frame or time budget.
extends "res://tests/test_case.gd"

const EncounterTalk := preload("res://scripts/encounter/encounter_talk.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const CONVERSATION: String = "emma_cooper.conversation"
const NO_ROOM: String = "emma_cooper.no_room"
const NO_LOCKS: PackedStringArray = []
const WAIT_MS: int = 4000
const MAX_STEPS: int = 80

const REQUIRED_IDS: Array[String] = [
	"emma_cooper.conversation", "emma_cooper.staging", "emma_cooper.no_room",
	"emma_cooper.give_room", "emma_cooper.ask_owner", "emma_cooper.overwhelmed",
	"emma_cooper.contact", "emma_cooper.walked_away",
	"emma_cooper.closing.POSITIVE_GREETING", "emma_cooper.closing.CALM_OBSERVATION",
	"emma_cooper.closing.SUCCESSFUL_INTERVENTION", "emma_cooper.closing.OVERWHELMED",
	"emma_cooper.closing.DECLINED",
]
const OUTCOMES: Array[String] = [
	"POSITIVE_GREETING", "CALM_OBSERVATION", "SUCCESSFUL_INTERVENTION", "OVERWHELMED", "DECLINED",
]
const INTRO_1: String = "Aww, is that your puppy? He's adorable!"
const INTRO_2: String = "This is Cooper. He loves meeting other dogs. Do you want them to say hi?"
const ASK_EXPERIENCE: String = "Has Cooper met puppies before?"
const ASK_EXCITED: String = "Why is Cooper so excited?"
const DECLINE: String = "No thanks, let's give them space"
const WATCH: String = "Let's just watch from a distance"
const GREET: String = "A gradual greeting sounds good"


# --- Helpers ---

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestUI"
	_tree().root.add_child(ui)
	return ui


func _state() -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	return gs


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await _tree().process_frame


## Starts coroutine `c` without waiting; the dict gets done/value when it returns.
func _start(c: Callable) -> Dictionary:
	var st: Dictionary = {"done": false, "value": null}
	var run := func() -> void:
		st["value"] = await c.call()
		st["done"] = true
	run.call()
	return st


## Waits for the next process frame (the UI ignores input in the frame a line or menu opened).
func _next_frame() -> void:
	var frame: int = Engine.get_process_frames()
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while Engine.get_process_frames() == frame and Time.get_ticks_msec() < deadline:
		await _tree().process_frame


## Plays `id` on `ui` and drives it: every line is dismissed with interact, and every menu is
## answered with the next text of `picks` (matched against the options on screen, so the test does
## not depend on the menu order). `menus` collects the option lists seen. Returns the play() dict.
func _drive(ui: UIScript, db: DialogueDB, gs: Node, id: String, picks: Array[String],
		menus: Array = []) -> Dictionary:
	var st: Dictionary = _start(EncounterTalk.play.bind(ui, db, id, gs))
	var queue: Array[String] = picks.duplicate()
	var steps: int = 0
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not st["done"] and steps < MAX_STEPS and Time.get_ticks_msec() < deadline:
		await _next_frame()
		steps += 1
		if st["done"]:
			break
		if ui.is_choice_open():
			var options: PackedStringArray = ui.get_choice_options()
			if menus.is_empty() or menus.back() != options:
				menus.append(options)
			if queue.is_empty():
				break
			var index: int = options.find(queue[0])
			if index < 0:
				break
			queue.pop_front()
			_pick(ui, index)
		elif ui.is_dialogue_open():
			ui.handle_action(&"interact")
	st["left"] = queue
	return st


## Picks option `index` the way a player can for any menu size: the cursor keys, then confirm
## (the number keys only reach options 1-4 and the conversation menu starts with five).
func _pick(ui: UIScript, index: int) -> void:
	for i: int in index:
		ui.handle_action(&"move_down")
	ui.handle_action(&"confirm")


func _finish(st: Dictionary) -> Array[String]:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not st["done"] and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	assert_true(st["done"], "play returned")
	var trail: Array[String] = []
	if st["value"] is Array:
		for node_id: Variant in st["value"]:
			trail.append(str(node_id))
	return trail


func _talk(id: String, picks: Array[String], menus: Array = []) -> Array[String]:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var before: Dictionary = gs.to_dict()
	var st: Dictionary = await _drive(ui, db, gs, id, picks, menus)
	var trail: Array[String] = await _finish(st)
	assert_eq(st["left"], [], "every scripted pick was used")
	assert_false(ui.is_dialogue_open(), "the dialogue closed")
	assert_false(ui.is_choice_open(), "no menu left open")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock held")
	assert_eq(gs.to_dict(), before, "nothing was written to the state")
	await _free(ui)
	gs.free()
	return trail


func _has_key(value: Variant, key: String) -> bool:
	if value is Dictionary:
		for k: Variant in value:
			if str(k) == key or _has_key(value[k], key):
				return true
	elif value is Array:
		for item: Variant in value:
			if _has_key(item, key):
				return true
	return false


func _texts(value: Variant, out: Array[String]) -> void:
	if value is Dictionary:
		for k: Variant in value:
			if str(k) == "text":
				if value[k] is String:
					out.append(value[k])
				elif value[k] is Array:
					for t: Variant in value[k]:
						out.append(str(t))
			else:
				_texts(value[k], out)
	elif value is Array:
		for item: Variant in value:
			_texts(item, out)


# --- Data ---

func test_shipped_file_loads_with_no_errors_and_every_required_dialogue() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	assert_eq(db.get_errors(), PackedStringArray())
	for id: String in REQUIRED_IDS:
		assert_true(db.has(id), "has " + id)
	for outcome: String in OUTCOMES:
		assert_true(db.has("emma_cooper.closing." + outcome), "closing for " + outcome)
	assert_eq(db.list_ids().size(), REQUIRED_IDS.size(), "no unexpected dialogue")


func test_missing_dialogue_file_reports_errors_and_never_crashes() -> void:
	var db: DialogueDB = DialogueDB.load_files(PackedStringArray(["res://data/encounters/emma_cooper/nope.json"]))
	assert_true(db.get_errors().size() > 0)
	assert_eq(db.list_ids().size(), 0)


func test_the_file_is_marked_draft_and_has_no_effects_anywhere() -> void:
	var text: String = FileAccess.get_file_as_string(EncounterTalk.DEFAULT_PATH)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "valid JSON")
	assert_true(str(parsed.get("_note", "")).contains("DRAFT"), "the file note marks every line a draft")
	assert_false(_has_key(parsed, "effects"), "no effects key anywhere")
	assert_false(_has_key(parsed, "if"), "no conditions either")
	var texts: Array[String] = []
	_texts(parsed, texts)
	assert_true(texts.size() > 20, "lines were collected")
	for t: String in texts:
		assert_false(t.is_empty(), "no empty line")
		assert_true(t.length() <= 100, "short panel: " + t)


func test_intro_uses_the_spec_wording() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var intro: Dictionary = db.get_dialogue(CONVERSATION)["nodes"]["intro"]
	assert_eq(intro["speaker"], "Emma")
	assert_eq(intro["text"], [INTRO_1, INTRO_2])
	var nodes: Dictionary = db.get_dialogue(CONVERSATION)["nodes"]
	assert_eq(nodes["ask_experience"]["text"],
		"He plays with my sister's dog all the time. Though he can be a bit much for smaller dogs.")
	assert_eq(nodes["ask_excited"]["text"],
		"He's just really excited! Sometimes I have to remind him to slow down.")
	assert_eq(db.get_dialogue("emma_cooper.staging")["nodes"]["line"]["text"],
		"Let's give them some room first. Come on, Cooper!")
	assert_eq(db.get_dialogue("emma_cooper.ask_owner")["nodes"]["line"]["text"], "Easy, Cooper. Slow down.")
	assert_eq(db.get_dialogue("emma_cooper.walked_away")["nodes"]["line"]["text"],
		"Bye for now! Come say hi again.")


func test_give_room_explains_what_emma_is_doing() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var line: String = db.get_dialogue("emma_cooper.give_room")["nodes"]["line"]["text"]
	assert_true(line.contains("room"), "the explanation names the room")
	assert_eq(line, "Let's give them a little more room. Come on, Cooper, this way.")


func test_the_decision_nodes_are_distinct_end_nodes_after_a_reply() -> void:
	var nodes: Dictionary = EncounterTalk.load_default_db().get_dialogue(CONVERSATION)["nodes"]
	for result: String in ["decide_decline", "decide_watch", "decide_greet"]:
		assert_true(nodes.has(result), result)
		assert_false(nodes[result].has("next"), result + " ends the dialogue")
		assert_false(nodes[result].has("choices"), result + " is not a menu")
	for pair: Array in [["reply_decline", "decide_decline"], ["reply_watch", "decide_watch"],
			["reply_greet", "decide_greet"]]:
		assert_eq(nodes[pair[0]]["speaker"], "Emma")
		assert_eq(nodes[pair[0]]["next"], pair[1], "Emma replies before the end node")
	var decline: String = nodes["reply_decline"]["text"]
	assert_eq(decline, "Of course! He'll be right here if you change your mind.")


# --- Conversation paths ---

func test_decline_with_no_questions() -> void:
	var menus: Array = []
	var trail: Array[String] = await _talk(CONVERSATION, [DECLINE], menus)
	assert_eq(trail, ["intro", "menu", "reply_decline", "decide_decline"] as Array[String])
	assert_eq(menus.size(), 1)
	assert_eq(menus[0], PackedStringArray([ASK_EXPERIENCE, ASK_EXCITED, DECLINE, WATCH, GREET]))


func test_watch_with_no_questions() -> void:
	var trail: Array[String] = await _talk(CONVERSATION, [WATCH])
	assert_eq(trail.back(), "decide_watch")
	assert_eq(trail, ["intro", "menu", "reply_watch", "decide_watch"] as Array[String])


func test_greet_with_no_questions() -> void:
	var trail: Array[String] = await _talk(CONVERSATION, [GREET])
	assert_eq(trail.back(), "decide_greet")
	assert_eq(trail, ["intro", "menu", "reply_greet", "decide_greet"] as Array[String])


func test_asking_one_question_then_each_decision() -> void:
	var trail: Array[String] = await _talk(CONVERSATION, [ASK_EXPERIENCE, WATCH])
	assert_eq(trail, ["intro", "menu", "ask_experience", "menu", "reply_watch", "decide_watch"] as Array[String])
	trail = await _talk(CONVERSATION, [ASK_EXCITED, DECLINE])
	assert_eq(trail, ["intro", "menu", "ask_excited", "menu", "reply_decline", "decide_decline"] as Array[String])


func test_asking_both_questions_then_a_gradual_greeting() -> void:
	var menus: Array = []
	var trail: Array[String] = await _talk(CONVERSATION, [ASK_EXCITED, ASK_EXPERIENCE, GREET], menus)
	assert_eq(trail, ["intro", "menu", "ask_excited", "menu", "ask_experience", "menu",
		"reply_greet", "decide_greet"] as Array[String])
	assert_eq(menus.size(), 3)
	assert_eq(menus[1], PackedStringArray([ASK_EXPERIENCE, DECLINE, WATCH, GREET]), "an asked question is gone")
	assert_eq(menus[2], PackedStringArray([DECLINE, WATCH, GREET]), "both questions are gone")


func test_a_question_can_be_asked_only_once() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	# Asking the same question twice: the second pick finds no such option, so the driver stops.
	var st: Dictionary = await _drive(ui, db, gs, CONVERSATION, [ASK_EXPERIENCE, ASK_EXPERIENCE])
	assert_eq(st["left"], [ASK_EXPERIENCE] as Array[String], "the second ask was not offered")
	assert_true(ui.is_choice_open(), "the menu is still open")
	assert_false(ui.get_choice_options().has(ASK_EXPERIENCE))
	assert_eq(ui.get_choice_options().size(), 4)
	# Finish it so the coroutine returns and the locks go away.
	_pick(ui, ui.get_choice_options().find(DECLINE))
	var trail: Array[String] = await _finish(await _drive_rest(ui, st))
	assert_eq(trail.back(), "decide_decline")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _free(ui)
	gs.free()


## Dismisses lines until play() returns (a menu stops it).
func _drive_rest(ui: UIScript, st: Dictionary) -> Dictionary:
	var steps: int = 0
	while not st["done"] and steps < MAX_STEPS:
		await _next_frame()
		steps += 1
		if not st["done"] and ui.is_dialogue_open() and not ui.is_choice_open():
			ui.handle_action(&"interact")
	return st


func test_the_menu_prompt_stays_on_screen_and_lines_carry_the_speaker() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var st: Dictionary = _start(EncounterTalk.play.bind(ui, db, CONVERSATION, gs))
	assert_eq(ui.get_current_line(), {"speaker": "Emma", "text": INTRO_1, "id": CONVERSATION})
	assert_eq(ui.get_dialogue_id(), CONVERSATION)
	await _next_frame()
	ui.handle_action(&"interact")
	assert_eq(ui.get_current_line(), {"speaker": "Emma", "text": INTRO_2, "id": CONVERSATION})
	assert_false(ui.is_choice_open())
	await _next_frame()
	ui.handle_action(&"interact")
	assert_true(ui.is_choice_open(), "the menu opens after the second panel")
	assert_eq(ui.get_current_line()["text"], INTRO_2, "the prompt stays on screen under the menu")
	await _next_frame()
	_pick(ui, ui.get_choice_options().find(DECLINE))
	assert_eq(ui.get_current_line()["text"], "Of course! He'll be right here if you change your mind.")
	assert_eq(ui.get_current_line()["speaker"], "Emma")
	await _drive_rest(ui, st)
	await _finish(st)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _free(ui)
	gs.free()


func test_esc_on_a_menu_that_does_not_allow_cancel_does_nothing() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var st: Dictionary = _start(EncounterTalk.play.bind(ui, db, CONVERSATION, gs))
	await _next_frame()
	ui.handle_action(&"interact")
	await _next_frame()
	ui.handle_action(&"interact")
	assert_true(ui.is_choice_open())
	await _next_frame()
	assert_false(ui.handle_action(&"cancel"), "Esc is not used on this menu")
	assert_true(ui.is_choice_open(), "the menu is still open")
	assert_false(st["done"], "the talk goes on")
	assert_eq(ui.get_choice_options().size(), 5)
	await _next_frame()
	_pick(ui, ui.get_choice_options().find(WATCH))
	await _drive_rest(ui, st)
	var trail: Array[String] = await _finish(st)
	assert_eq(trail.back(), "decide_watch")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _free(ui)
	gs.free()


func test_no_room_ends_at_watch_here_or_goodbye() -> void:
	var menus: Array = []
	var trail: Array[String] = await _talk(NO_ROOM, ["Let's watch from here"], menus)
	assert_eq(trail, ["menu", "watch_here"] as Array[String])
	assert_eq(menus[0], PackedStringArray(["Let's watch from here", "Let's say goodbye"]))
	trail = await _talk(NO_ROOM, ["Let's say goodbye"])
	assert_eq(trail, ["menu", "goodbye"] as Array[String])


func test_single_line_dialogues_and_closings_play_and_return_their_node() -> void:
	var ids: Array[String] = ["emma_cooper.staging", "emma_cooper.give_room", "emma_cooper.ask_owner",
		"emma_cooper.overwhelmed", "emma_cooper.contact", "emma_cooper.walked_away"]
	for outcome: String in OUTCOMES:
		ids.append("emma_cooper.closing." + outcome)
	for id: String in ids:
		var trail: Array[String] = await _talk(id, [])
		assert_eq(trail, ["line"] as Array[String], id)


func test_tokens_are_replaced_in_the_lines_shown() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var st: Dictionary = _start(EncounterTalk.play.bind(ui, db, "emma_cooper.contact", gs))
	assert_eq(ui.get_current_line()["text"], "Oh, look at them! Cooper and Biscuit are meeting.")
	await _drive_rest(ui, st)
	await _finish(st)
	await _free(ui)
	gs.free()


func test_unknown_id_returns_empty_without_touching_the_ui() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var trail: Array[String] = await EncounterTalk.play(ui, db, "emma_cooper.nope", gs)
	assert_eq(trail, [] as Array[String])
	assert_false(ui.is_built(), "the UI was not touched")
	trail = await EncounterTalk.play(ui, null, CONVERSATION, gs)
	assert_eq(trail, [] as Array[String], "a null db returns []")
	trail = await EncounterTalk.play(null, db, CONVERSATION, gs)
	assert_eq(trail, [] as Array[String], "a null ui returns []")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _free(ui)
	gs.free()


func test_ui_freed_mid_talk_ends_the_talk_with_the_trail_so_far() -> void:
	var db: DialogueDB = EncounterTalk.load_default_db()
	var ui: UIScript = _ui()
	var gs: Node = _state()
	var st: Dictionary = _start(EncounterTalk.play.bind(ui, db, CONVERSATION, gs))
	await _next_frame()
	ui.handle_action(&"interact")
	await _free(ui)
	var trail: Array[String] = await _finish(st)
	assert_eq(trail, ["intro"] as Array[String])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	gs.free()
