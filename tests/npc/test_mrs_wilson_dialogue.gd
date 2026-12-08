## npc-m4 T5 (design §5): Mrs. Wilson's dialogue `npc.mrs_wilson` through a REAL DialogueRunner on the wiring's DB. Every
## choice, in a comfortable and an uneasy state and for all three temperaments, plays to the end with the expected
## narration and reply; the scene records once and pays once; a repeat talk (any outcome) has no choice and changes
## nothing; Esc records nothing and the next talk asks again; content rules. Fresh GameState / Events (no autoload).
extends "res://tests/test_case.gd"

const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const ID: String = "mrs_wilson"
const DIALOGUE: String = "npc.mrs_wilson"
const FILE: String = "res://data/npcs/dialogue/mrs_wilson.json"
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
const ASK: String = "Oh, aren't you precious! May I pet your puppy?"
const ASK_AGAIN: String = "Oh, hello again! May I pet your puppy now?"
const SLOW: String = "Sure. Please go slowly."
const SNIFF: String = "Could you let it sniff your hand first?"
const NO: String = "Sorry, not today. It's still settling in."
const NOT_NOW: String = "Oh, of course. Another time, perhaps!"
const REPLY_SLOW: String = "Oh, what soft ears! Thank you for letting me go slowly."
const REPLY_SNIFF: String = "Oh, how lovely! Thank you for letting it say hello first."
const REPLY_AVOIDED: String = "That's quite all right. Some little ones like to take their time."
const REPLY_DECLINED: String = "Quite right. Little ones should get to decide."
const REPEAT_ENJOYED: String = "Hello again, you two! Thank you for letting me say hello earlier. Such soft ears!"
const REPEAT_AVOIDED: String = "Hello again! I'll just wave from here. Some little ones like to take their time."
const REPEAT_DECLINED: String = "Hello again, you two! Enjoy your walk."
## [temperament, comfortable] -> the first panel of the puppy's narration.
const NARRATION: Dictionary = {
	"curious/true": "Your puppy sniffs her hand all over, then leans in for a scratch behind the ears.",
	"cautious/true": "Your puppy watches her for a moment, then slowly leans in and lets her pet it.",
	"playful/true": "Your puppy wiggles up to her, tail wagging, and nudges her hand for more.",
	"curious/false": "Your puppy sniffs the air, then steps back and stays close to you instead.",
	"cautious/false": "Your puppy shrinks back against your leg. It would rather not be touched right now.",
	"playful/false": "Your puppy skips behind you, too unsure today to say hello up close.",
}

var _nodes: Array = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Variant in _nodes:
			if is_instance_valid(n):
				(n as Node).free()


## {state, memory, db}: the wiring's real DB on a fresh state with the given puppy.
func _make(temperament: String, stress: float, confidence: float) -> Dictionary:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	state.puppy.set_stat("stress", stress)
	state.puppy.set_stat("confidence", confidence)
	state.puppy.temperament_id = temperament
	var memory: NpcMemory = NpcMemory.new(state, events)
	var wiring: Node = NpcMemoryWiring.new()
	wiring.memory = memory
	wiring.state = state
	_nodes.append_array([state, events, wiring])
	var db: Object = wiring.get_db()
	assert_eq(wiring.get_errors(), PackedStringArray(), "the dialogue and petting rules load with no error")
	assert_true(db.has(DIALOGUE), "the DB has npc.mrs_wilson")
	return {"state": state, "memory": memory, "db": db}


## Plays one talk to its end. `picks` are choice TEXTS in order. Returns {lines, menus, left, finished}.
func _talk(f: Dictionary, picks: Array[String]) -> Dictionary:
	var runner: DialogueRunner = DialogueRunner.new(f["db"], f["state"])
	assert_true(runner.start(DIALOGUE))
	var seen: Dictionary = {"lines": [], "menus": [], "left": picks.duplicate(), "finished": false}
	for _i: int in 40:
		if runner.is_finished():
			seen["finished"] = true
			break
		var cur: Dictionary = runner.current()
		for panel: String in cur["text"]:
			seen["lines"].append(panel)
		if runner.is_choice():
			var texts: Array = (cur["choices"] as Array).map(func(c: Dictionary) -> String: return c["text"])
			seen["menus"].append(texts)
			if seen["left"].is_empty():
				assert_true(runner.cancel(), "the menu allows Esc")
				seen["lines"].append("<esc>")
			else:
				assert_true(runner.choose(texts.find(seen["left"].pop_front())))
		else:
			runner.advance()
	# the wiring records met when the conversation ends (Events.dialogue_ended); do the same here
	f["memory"].record_met(ID)
	return seen


func _bond(f: Dictionary) -> float:
	return f["state"].puppy.get_stat("bond")


func _conf(f: Dictionary) -> float:
	return f["state"].puppy.get_stat("confidence")


# --- the three choices x state x temperament ---------------------------------------------------------------------------

func test_slow_and_sniff_play_through_for_every_temperament_comfortable() -> void:
	for t: String in TEMPERAMENTS:
		for c: Array in [[SLOW, REPLY_SLOW, "petted_slowly"], [SNIFF, REPLY_SNIFF, "petted_after_sniff"]]:
			var f: Dictionary = _make(t, 0.0, 50.0)
			var seen: Dictionary = _talk(f, [c[0]] as Array[String])
			assert_true(seen["finished"], "%s %s: ends" % [t, c[0]])
			assert_eq(seen["lines"][0], ASK)
			assert_eq(seen["lines"][1], NARRATION["%s/true" % t], "%s: narration in its style" % t)
			assert_eq(seen["lines"][2], c[1], "%s %s: her reply" % [t, c[0]])
			assert_eq(f["memory"].get_last_outcome(ID), {"id": c[2], "tone": "positive"})
			assert_eq(_bond(f), 51.0, "%s: +1 Bond once" % t)
			assert_eq(_conf(f), 51.0, "%s: +1 Confidence once" % t)
			assert_eq(f["memory"].get_concerns(ID), {})


func test_slow_and_sniff_when_the_puppy_is_uneasy_respect_it() -> void:
	for t: String in TEMPERAMENTS:
		for pick: String in [SLOW, SNIFF]:
			var f: Dictionary = _make(t, 70.0, 20.0)
			var seen: Dictionary = _talk(f, [pick] as Array[String])
			assert_true(seen["finished"], "%s %s: ends" % [t, pick])
			assert_eq(seen["lines"][1], NARRATION["%s/false" % t])
			assert_eq(seen["lines"][2], REPLY_AVOIDED, "she is kind about it")
			assert_eq(f["memory"].get_last_outcome(ID), {"id": "puppy_avoided_petting", "tone": "calm"})
			assert_true(f["memory"].has_tag(ID, "puppy_avoided_petting"))
			assert_eq(_bond(f), 50.0, "no reward")
			assert_eq(_conf(f), 20.0, "no stat change")
			assert_eq(f["memory"].get_concerns(ID), {}, "never a concern")


func test_decline_is_respected_for_every_temperament_and_state() -> void:
	for t: String in TEMPERAMENTS:
		for s: Array in [[0.0, 90.0], [80.0, 5.0]]:
			var f: Dictionary = _make(t, s[0], s[1])
			var before: Dictionary = f["state"].puppy.to_dict()
			var seen: Dictionary = _talk(f, [NO] as Array[String])
			assert_true(seen["finished"])
			assert_eq(seen["lines"], [ASK, REPLY_DECLINED, "Enjoy your walk, you two!"])
			assert_eq(f["memory"].get_last_outcome(ID), {"id": "declined_politely", "tone": "calm"})
			assert_true(f["memory"].has_tag(ID, "petting_declined_politely"))
			assert_eq(f["state"].puppy.to_dict(), before, "declining changes no stat")


func test_the_boundaries_of_comfort_through_the_dialogue() -> void:
	var cases: Array = [[SLOW, 49.0, 40.0, "petted_slowly"], [SLOW, 50.0, 90.0, "puppy_avoided_petting"],
			[SLOW, 0.0, 39.0, "puppy_avoided_petting"], [SNIFF, 0.0, 30.0, "petted_after_sniff"],
			[SNIFF, 0.0, 29.0, "puppy_avoided_petting"]]
	for c: Array in cases:
		var f: Dictionary = _make("cautious", c[1], c[2])
		_talk(f, [c[0]] as Array[String])
		assert_eq(f["memory"].get_last_outcome(ID)["id"], c[3], "%s at %s/%s" % [c[0], c[1], c[2]])


# --- repeat talks ----------------------------------------------------------------------------------------------------------

func test_a_repeat_talk_has_no_question_no_effect_and_the_remembered_line() -> void:
	var cases: Array = [[SLOW, 0.0, 50.0, REPEAT_ENJOYED], [SNIFF, 0.0, 50.0, REPEAT_ENJOYED],
			[SLOW, 80.0, 50.0, REPEAT_AVOIDED], [NO, 0.0, 50.0, REPEAT_DECLINED]]
	for c: Array in cases:
		var f: Dictionary = _make("playful", c[1], c[2])
		_talk(f, [c[0]] as Array[String])
		var after: Dictionary = f["state"].puppy.to_dict()
		var record: Dictionary = f["memory"].get_record(ID)
		for round_i: int in 2:
			var again: Dictionary = _talk(f, [] as Array[String])
			assert_true(again["finished"])
			assert_eq(again["lines"], [c[3]], "%s repeat %d: one remembered line" % [c[0], round_i])
			assert_eq(again["menus"], [], "she does not ask again")
		assert_eq(f["state"].puppy.to_dict(), after, "a repeat talk changes no stat")
		assert_eq(f["memory"].get_record(ID), record, "nor the record")
		assert_eq(f["memory"].get_record(ID)["interactions"], 1, "exactly one completed interaction")


func test_esc_records_nothing_and_the_next_talk_asks_again() -> void:
	var f: Dictionary = _make("curious", 0.0, 50.0)
	var before: Dictionary = f["state"].puppy.to_dict()
	var first: Dictionary = _talk(f, [] as Array[String])
	assert_eq(first["lines"], [ASK, "<esc>", NOT_NOW])
	assert_eq(f["memory"].get_record(ID)["interactions"], 0, "nothing recorded")
	assert_eq(f["memory"].get_record(ID)["completed"], [])
	assert_eq(f["state"].puppy.to_dict(), before, "no stat")
	assert_true(f["memory"].has_met(ID), "she has met them")
	var second: Dictionary = _talk(f, [SLOW] as Array[String])
	assert_eq(second["lines"][0], ASK_AGAIN, "asks again, no failure framing")
	assert_eq(f["memory"].get_last_outcome(ID)["id"], "petted_slowly")
	assert_eq(_bond(f), 51.0)
	# and Esc again after the answer is just the remembered line
	assert_eq(_talk(f, [] as Array[String])["lines"], [REPEAT_ENJOYED])


func test_a_decline_after_a_retry_still_counts_once() -> void:
	var f: Dictionary = _make("cautious", 0.0, 50.0)
	_talk(f, [] as Array[String])
	_talk(f, [NO] as Array[String])
	assert_eq(f["memory"].get_record(ID)["interactions"], 1)
	assert_eq(_talk(f, [] as Array[String])["lines"], [REPEAT_DECLINED], "she does not re-ask after a decline")


func test_the_retry_menu_offers_the_same_three_choices() -> void:
	var f: Dictionary = _make("curious", 0.0, 50.0)
	_talk(f, [] as Array[String])
	var again: Dictionary = _talk(f, [] as Array[String])
	assert_eq(again["menus"], [[SLOW, SNIFF, NO]])


# --- content rules ----------------------------------------------------------------------------------------------------------

func test_content_rules() -> void:
	var raw: String = FileAccess.get_file_as_string(FILE)
	var parsed: Variant = JSON.parse_string(raw)
	assert_true(parsed is Dictionary)
	assert_eq(parsed.get("_provisional"), true, "marked provisional for the design team")
	var dialogue: Dictionary = parsed["dialogues"][0]
	var spoken: String = JSON.stringify(dialogue["nodes"]).to_lower()  # not the _note comment, which names the tokens
	assert_false(spoken.contains("{puppy}") or spoken.contains("{player}"), "no learned-name token")
	for banned: String in ["fail", "wrong", "bad dog", "score", "points", "safe", "dangerous"]:
		assert_false(spoken.contains(banned + " "), "no '%s'" % banned)
	assert_eq(dialogue["id"], DIALOGUE)
	# every node is reachable from a start or a variant
	var reachable: Dictionary = {}
	var queue: Array = [dialogue["start"]]
	for v: Dictionary in dialogue["variants"]:
		queue.append(v["start"])
	while not queue.is_empty():
		var id: String = queue.pop_back()
		if reachable.has(id):
			continue
		reachable[id] = true
		var node: Dictionary = dialogue["nodes"][id]
		for key: String in ["next", "cancel_next"]:
			var nxt: Variant = node.get(key)
			if nxt is String:
				queue.append(nxt)
			elif nxt is Array:
				for e: Dictionary in nxt:
					if e.get("to") is String:
						queue.append(e["to"])
		for choice: Dictionary in node.get("choices", []):
			if choice.get("next") is String:
				queue.append(choice["next"])
	for id: String in dialogue["nodes"]:
		assert_true(reachable.has(id), "node %s is reachable" % id)
	# each repeat node is effect-free and choice-free; only the three choices carry the one effect
	for id: String in ["repeat_enjoyed", "repeat_avoided", "repeat_declined"]:
		var node: Dictionary = dialogue["nodes"][id]
		assert_false(node.has("effects") or node.has("choices"), "%s has no effect and no choice" % id)
	var effects: int = 0
	for id: String in dialogue["nodes"]:
		var node: Dictionary = dialogue["nodes"][id]
		assert_false(node.has("effects"), "%s: no node-level effect" % id)
		for choice: Dictionary in node.get("choices", []):
			assert_eq((choice["effects"] as Array).size(), 1)
			assert_true((choice["effects"][0] as Dictionary).has("npc_petting"))
			effects += 1
	assert_eq(effects, 6, "three choices on each of the two question nodes")


func test_emma_still_loads_beside_her() -> void:
	var f: Dictionary = _make("curious", 0.0, 50.0)
	assert_true(f["db"].has("npc.emma"), "Emma's dialogue is in the same DB")
	assert_eq(f["db"].get_errors(), PackedStringArray())
