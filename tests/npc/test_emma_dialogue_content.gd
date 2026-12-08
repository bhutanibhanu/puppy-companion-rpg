## npc-m3 T8: Emma's own conversation, data/npcs/dialogue/emma.json (dialogue id npc.emma; design §5.3). The real file
## loads through the real wiring path (NpcMemoryWiring.get_db: the `npc` rules registered, both dialogue folders)
## and is driven through the UI-free DialogueRunner with a fresh NpcMemory, so every variant is reached the way
## production reaches it. Checks: zero load errors; every variant reachable and played to its end; the follow-up
## menu and the five tag-chosen replies; the check-in and recovery acknowledge the concern on entering (so each
## plays once); panels fit the dialogue box; and the wording rules (no tokens, no digits, no blame, nothing
## distressing on the declined path). Fresh GameState/Events instances only.
extends "res://tests/test_case.gd"

const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const ID := "npc.emma"
const ENCOUNTER := "emma_cooper"
const MAX_PANEL_CHARS: int = 110
const CONCERN := "puppy_overwhelmed"

const FIRST_MEETING := "Oh, hello! Is that your puppy? What a sweetheart."
const GENERIC := "Oh, hi again! Nice day for a walk."
const CHECK_IN := "Oh, hey. I'm so sorry about Cooper earlier. He got way too worked up."
const CHECK_IN_SECOND := "I'm keeping him closer from now on. We'll give your pup some room."
const RECOVERY := "There you two are! Thank you for giving Cooper room earlier."
const POSITIVE := "There's our little friend! Cooper, look who's here!"
const CALM := "Hi again! Thanks for letting the dogs take their time earlier."
const INTERVENTION := "Hey, you two! You noticed when it got to be too much, and you said something. Thank you."
const DECLINED := "Hey, it's you two again! Don't worry, I'll keep Cooper over here."
const OVERWHELMED_LATER := "Hi again. Cooper's calmer now, but I'm still keeping him close."
const GOODBYE := "Always nice to see you two. Enjoy the walk!"
const REPLY_PUSHED := "He's calmer now. He gets carried away when he's excited, so I'm keeping a closer eye on him."
const REPLY_GREETED := "He's great! He's been wagging all morning. He loves making new friends."
const REPLY_DECLINED := "He's doing great, just a bit bouncy, as usual. He's happy as long as he's out walking."
const REPLY_WATCHED := "He's doing great. He loved watching you two. He's a curious one."
const REPLY_DEFAULT := "He's doing great! Still a little excitable, but that's Cooper."

var _nodes: Array[Node] = []
var _cached_nodes: Dictionary = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


func _node(script: GDScript) -> Node:
	var node: Node = script.new()
	_nodes.append(node)
	return node


## {memory, db, state, wiring}: the real DB built by the real wiring, on a fresh memory.
func _world() -> Dictionary:
	var mem_state: Node = _node(GameStateScript)
	var events: Node = _node(EventsScript)
	var state: Node = _node(GameStateScript)
	var memory := NpcMemory.new(mem_state, events)
	var wiring: Node = NpcMemoryWiring.new()
	_nodes.append(wiring)
	wiring.set("memory", memory)
	var db: DialogueDB = wiring.call("get_db")
	return {"memory": memory, "db": db, "state": state, "mem_state": mem_state}


## Records the encounter exactly as the S7 mapping does.
func _record(world: Dictionary, outcome: String, tags: Array) -> void:
	var memory: NpcMemory = world["memory"]
	var interaction: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, outcome, tags, "emma")
	assert_true(memory.record_interaction("emma", interaction), "recorded %s" % outcome)


func _runner(world: Dictionary) -> DialogueRunner:
	var runner := DialogueRunner.new(world["db"], world["state"])
	assert_true(runner.start(ID), "start %s" % ID)
	return runner


func _first(runner: DialogueRunner) -> String:
	return str(runner.current().get("text", PackedStringArray())[0])


## Plays a fresh conversation to the menu; returns the opening panels' first line. Leaves the runner on the menu.
func _opening(world: Dictionary) -> Array:
	var runner: DialogueRunner = _runner(world)
	return [runner, _first(runner)]


# --- Loading ---------------------------------------------------------------------------------------------------------

func test_the_real_file_loads_with_zero_errors_through_the_real_rules() -> void:
	var w: Dictionary = _world()
	var db: DialogueDB = w["db"]
	assert_eq(db.get_errors(), PackedStringArray(), "no load errors")
	assert_true(db.has(ID), "npc.emma is in the DB")
	assert_true(db.get_source(ID).ends_with("data/npcs/dialogue/emma.json"), "from the NPC dialogue folder")
	assert_true(db.has("house.start") or db.list_ids().size() > 1, "and the other dialogue files are in the same DB")


func test_emmas_data_names_this_dialogue_and_keeps_a_neutral_fallback() -> void:
	var npc_db: NpcDB = NpcDB.load_default()
	var emma: Dictionary = npc_db.get_def("emma")
	assert_eq(emma["dialogue_id"], ID)
	assert_false(" ".join(emma["lines"]).contains("Lovely day"), "the placeholder line is gone")
	assert_false(emma["lines"].is_empty(), "a fallback line remains for a missing dialogue")


# --- Every variant ---------------------------------------------------------------------------------------------------

func test_the_first_meeting_is_the_default_and_has_no_menu() -> void:
	var w: Dictionary = _world()
	var runner: DialogueRunner = _runner(w)
	assert_eq(_first(runner), FIRST_MEETING)
	assert_eq(runner.current()["text"].size(), 2, "two panels")
	assert_true(runner.advance(), "it ends")
	assert_true(runner.is_finished(), "with no follow-up menu")


func test_an_ordinary_met_conversation_is_the_generic_hi_again() -> void:
	var w: Dictionary = _world()
	assert_true(w["memory"].record_met("emma"))
	var runner: DialogueRunner = _runner(w)
	assert_eq(_first(runner), GENERIC)
	assert_true(runner.advance())
	assert_true(runner.is_finished(), "one line, no menu")


func test_an_outcome_the_file_does_not_know_falls_to_the_generic_line() -> void:
	var w: Dictionary = _world()
	assert_true(w["memory"].record_interaction("emma", {"event_id": "x", "outcome": "SOMETHING_NEW", "tone": "calm"}))
	assert_eq(w["memory"].select_variant("emma")["variant"], "outcome")
	assert_eq(_first(_runner(w)), GENERIC, "never the first meeting")


func test_each_outcome_plays_its_own_opening_then_the_menu() -> void:
	var cases: Array = [
		["POSITIVE_GREETING", ["greeted"], POSITIVE],
		["CALM_OBSERVATION", ["watched_from_distance"], CALM],
		["SUCCESSFUL_INTERVENTION", ["noticed_discomfort"], INTERVENTION],
		["DECLINED", ["declined_politely", "stepped_back"], DECLINED],
	]
	for c: Array in cases:
		var w: Dictionary = _world()
		_record(w, c[0], c[1])
		var runner: DialogueRunner = _runner(w)
		assert_eq(_first(runner), c[2], "%s: its opening" % c[0])
		assert_true(runner.advance(), "%s: on to the menu" % c[0])
		assert_true(runner.is_choice(), "%s: the follow-up menu" % c[0])
		assert_eq(runner.current()["text"][0], "Anything you wanted to ask?", c[0])


func test_unrecovered_overwhelmed_checks_in_once_then_settles() -> void:
	var w: Dictionary = _world()
	_record(w, "OVERWHELMED", ["pushed_past_discomfort"])
	var memory: NpcMemory = w["memory"]
	assert_eq(memory.select_variant("emma")["variant"], "concern_open")
	var first: DialogueRunner = _runner(w)
	assert_eq(_first(first), CHECK_IN, "the check-in")
	assert_eq(memory.get_concerns("emma")[CONCERN], {"status": "open", "acknowledged": true}, "acknowledged on entering")
	assert_eq(memory.select_variant("emma")["variant"], "outcome", "so it does not play again")
	assert_eq(_first(_runner(w)), OVERWHELMED_LATER, "later visits: calmer, still close")


func test_the_check_in_ends_on_a_statement_not_an_unanswered_question() -> void:
	var w: Dictionary = _world()
	_record(w, "OVERWHELMED", ["pushed_past_discomfort"])
	var runner: DialogueRunner = _runner(w)
	var panels: PackedStringArray = runner.current().get("text", PackedStringArray())
	assert_eq(panels.size(), 2, "two panels")
	assert_eq(str(panels[0]), CHECK_IN)
	assert_eq(str(panels[1]), CHECK_IN_SECOND, "owner-approved wording (2026-12-08)")
	assert_false(str(panels[1]).contains("?"), "no question the player cannot answer")


func test_recovered_overwhelmed_says_thank_you_once_then_settles() -> void:
	var w: Dictionary = _world()
	_record(w, "OVERWHELMED", ["pushed_past_discomfort", "recovered"])
	var memory: NpcMemory = w["memory"]
	assert_eq(memory.select_variant("emma")["variant"], "concern_resolved")
	assert_eq(_first(_runner(w)), RECOVERY, "the recovery line")
	assert_eq(memory.get_concerns("emma")[CONCERN], {"status": "resolved", "acknowledged": true}, "acknowledged on entering")
	assert_eq(_first(_runner(w)), OVERWHELMED_LATER, "once: the next talk is the settled line")


func test_a_conversation_that_is_cancelled_still_acknowledged_the_concern() -> void:
	# The acknowledge is on entering the opening node, so leaving at the menu cannot replay the check-in.
	var w: Dictionary = _world()
	_record(w, "OVERWHELMED", ["pushed_past_discomfort"])
	var runner: DialogueRunner = _runner(w)
	assert_true(runner.advance(), "to the menu")
	assert_true(runner.cancel(), "Esc says goodbye")
	assert_eq(_first(runner), GOODBYE)
	assert_eq(_first(_runner(w)), OVERWHELMED_LATER, "a new talk starts from the settled line")


# --- The follow-up menu ----------------------------------------------------------------------------------------------

func _menu(world: Dictionary) -> DialogueRunner:
	var runner: DialogueRunner = _runner(world)
	assert_true(runner.advance(), "to the menu")
	assert_true(runner.is_choice(), "on the menu")
	return runner


func _reply_for(outcome: String, tags: Array) -> String:
	var w: Dictionary = _world()
	_record(w, outcome, tags)
	var runner: DialogueRunner = _menu(w)
	assert_true(runner.choose(0), "How's Cooper doing?")
	return _first(runner)


func test_the_menu_offers_two_choices_and_esc_says_goodbye() -> void:
	var w: Dictionary = _world()
	_record(w, "POSITIVE_GREETING", ["greeted"])
	var runner: DialogueRunner = _menu(w)
	var texts: Array = runner.current()["choices"].map(func(c: Dictionary) -> String: return c["text"])
	assert_eq(texts, ["How's Cooper doing?", "Just saying hi."])
	assert_true(runner.current()["cancel_allowed"], "Esc is allowed")
	assert_true(runner.cancel(), "Esc")
	assert_eq(_first(runner), GOODBYE, "Esc is the same as Just saying hi")
	assert_true(runner.advance())
	assert_true(runner.is_finished())
	var again: DialogueRunner = _menu(w)
	assert_true(again.choose(1), "Just saying hi.")
	assert_eq(_first(again), GOODBYE)


func test_each_reply_is_chosen_by_tag() -> void:
	assert_eq(_reply_for("OVERWHELMED", ["pushed_past_discomfort", "recovered"]), REPLY_PUSHED, "pushed_past_discomfort")
	assert_eq(_reply_for("POSITIVE_GREETING", ["greeted", "asked_questions"]), REPLY_GREETED, "greeted")
	assert_eq(_reply_for("DECLINED", ["declined_politely"]), REPLY_DECLINED, "declined_politely")
	assert_eq(_reply_for("CALM_OBSERVATION", ["watched_from_distance"]), REPLY_WATCHED, "watched_from_distance")
	assert_eq(_reply_for("SUCCESSFUL_INTERVENTION", ["noticed_discomfort"]), REPLY_DEFAULT, "no matching tag: the default")
	assert_eq(_reply_for("CALM_OBSERVATION", []), REPLY_DEFAULT, "no tags: the default")


func test_a_reply_ends_in_the_goodbye_and_the_conversation_finishes() -> void:
	var w: Dictionary = _world()
	_record(w, "CALM_OBSERVATION", ["watched_from_distance"])
	var runner: DialogueRunner = _menu(w)
	assert_true(runner.choose(0))
	assert_true(runner.advance(), "past the reply")
	assert_eq(_first(runner), GOODBYE)
	assert_true(runner.advance(), "past the goodbye")
	assert_true(runner.is_finished())


func test_replaying_the_conversation_records_nothing() -> void:
	var w: Dictionary = _world()
	_record(w, "POSITIVE_GREETING", ["greeted"])
	var before: Dictionary = w["mem_state"].npcs.duplicate(true)
	for i: int in 3:
		var runner: DialogueRunner = _menu(w)
		runner.choose(0)
		while not runner.is_finished():
			runner.advance()
	assert_eq(w["mem_state"].npcs, before, "talking changes neither her memory nor any stat")
	assert_eq(w["memory"].get_record("emma")["interactions"], 1)


# --- Wording rules ---------------------------------------------------------------------------------------------------

## Every node reachable from `start_id` in npc.emma, in discovery order.
func _reachable(start_id: String) -> Array[String]:
	var nodes: Dictionary = w_nodes()
	var seen: Array[String] = []
	var todo: Array[String] = [start_id]
	while not todo.is_empty():
		var id: String = todo.pop_back()
		if seen.has(id) or not nodes.has(id):
			continue
		seen.append(id)
		var node: Dictionary = nodes[id]
		var next: Variant = node.get("next")
		if next is String:
			todo.append(next)
		elif next is Array:
			for entry: Variant in next:
				if entry is Dictionary and entry.get("to") is String:
					todo.append(entry["to"])
		for choice: Variant in node.get("choices", []):
			if choice is Dictionary and choice.get("next") is String:
				todo.append(choice["next"])
		if node.get("cancel_next") is String:
			todo.append(node["cancel_next"])
	return seen


func w_nodes() -> Dictionary:
	if _cached_nodes.is_empty():
		var db: DialogueDB = _world()["db"]
		_cached_nodes = db.get_dialogue(ID)["nodes"]
	return _cached_nodes


## Every panel and choice text in the given nodes.
func _texts(ids: Array[String]) -> Array[String]:
	var nodes: Dictionary = w_nodes()
	var out: Array[String] = []
	for id: String in ids:
		var node: Dictionary = nodes[id]
		var text: Variant = node.get("text")
		if text is String:
			out.append(text)
		elif text is Array:
			for panel: Variant in text:
				out.append(str(panel))
		for choice: Variant in node.get("choices", []):
			out.append(str(choice["text"]))
	return out


func test_panels_fit_the_dialogue_box() -> void:
	var all: Array[String] = []
	for id: String in w_nodes().keys():
		all.append(id)
	for text: String in _texts(all):
		assert_true(text.length() <= MAX_PANEL_CHARS, "%d chars: %s" % [text.length(), text])


func test_no_tokens_numbers_or_blame_anywhere() -> void:
	var all: Array[String] = []
	for id: String in w_nodes().keys():
		all.append(id)
	var banned: Array[String] = ["{puppy}", "{player}", "{", "}", "fault", "should have", "shouldn't have", "your mistake",
			"fail", "wrong", "bad dog", "bad puppy", "irresponsible", "careless", "safe", "unsafe"]
	var digits := RegEx.new()
	digits.compile("[0-9]")
	for text: String in _texts(all):
		assert_true(digits.search(text) == null, "no digit or rating: %s" % text)
		var lower: String = text.to_lower()
		for word: String in banned:
			assert_false(lower.contains(word), "'%s' in: %s" % [word, text])


func test_the_declined_path_has_no_distress_wording() -> void:
	var path: Array[String] = _reachable("outcome_declined")
	for required: String in ["outcome_declined", "menu", "cooper_declined", "goodbye"]:
		assert_true(path.has(required), "the declined path reaches %s" % required)
	var distress: Array[String] = ["sorry", "worked up", "overwhelm", "scared", "stress", "upset", "too much", "frighten",
			"panic", "distress", "calmer", "settle", "slow him down"]
	for text: String in _texts(["outcome_declined", "menu", "cooper_declined", "goodbye"]):
		var lower: String = text.to_lower()
		for word: String in distress:
			assert_false(lower.contains(word), "'%s' on the declined path: %s" % [word, text])
	assert_false(path.has("check_in") or path.has("recovery") or path.has("outcome_overwhelmed"), "never the distress nodes")


func test_only_the_overwhelmed_openings_mention_distress() -> void:
	var nodes: Dictionary = w_nodes()
	var calm_openings: Array[String] = ["outcome_positive", "outcome_calm", "outcome_declined", "generic", "first_meeting"]
	for id: String in calm_openings:
		for text: String in _texts([id]):
			var lower: String = text.to_lower()
			for word: String in ["sorry", "worked up", "overwhelm", "too much"]:
				assert_false(lower.contains(word), "'%s' in the calm opening %s" % [word, id])
	assert_true(nodes.has("check_in") and nodes.has("recovery"), "the overwhelmed openings exist")
