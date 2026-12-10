## Mrs. Wilson's PRODUCTION path (reflection-m2 T5, design §3.4 and §7 item 7): the real `NpcMemoryWiring` DB, the real
## `DialogueRunner` with her real dialogue `npc.mrs_wilson`, her real petting rules and the real `NpcMemory`, then the
## real `ReflectionSources` and `ReflectionRules`. Nothing about her is written by hand.
## The clause "Mrs. Wilson was fine with that" is only true because her dialogue answers an avoided touch with "That's
## quite all right ... I'll just wave from here." If that line ever changes, `test_the_avoided_branch_reaches_her_wave`
## fails and the clause must be dropped from `wilson_result` (the line then says only "held back from being petted").
## Fresh GameState / Events instances (no autoload). Pattern: tests/npc/test_mrs_wilson_dialogue.gd.
extends "res://tests/test_case.gd"

const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const ClaimLint := preload("res://tests/day/claim_lint.gd")

const ID: String = "mrs_wilson"
const DIALOGUE: String = "npc.mrs_wilson"
const SLOW: String = "Sure. Please go slowly."
const SNIFF: String = "Could you let it sniff your hand first?"
const NO: String = "Sorry, not today. It's still settling in."
const WAVE: String = "I'll just wave from here."
const ALL_RIGHT: String = "That's quite all right. Some little ones like to take their time."
const NONE: String = "<none>"

var _nodes: Array = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Variant in _nodes:
			if is_instance_valid(n):
				(n as Node).free()


func _make(temperament: String, stress: float, confidence: float) -> Dictionary:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	state.puppy.name = "Biscuit"
	state.puppy.set_stat("stress", stress)
	state.puppy.set_stat("confidence", confidence)
	state.puppy.temperament_id = temperament
	var memory: NpcMemory = NpcMemory.new(state, events)
	var wiring: Node = NpcMemoryWiring.new()
	wiring.memory = memory
	wiring.state = state
	_nodes.append_array([state, events, wiring])
	return {"state": state, "memory": memory, "db": wiring.get_db(), "wiring": wiring}


## One talk to its end through the real runner; `picks` are choice texts in order (none: Esc at the menu).
func _talk(f: Dictionary, picks: Array[String]) -> Array[String]:
	var runner: DialogueRunner = DialogueRunner.new(f["db"], f["state"])
	assert_true(runner.start(DIALOGUE), "the dialogue starts")
	var heard: Array[String] = []
	var left: Array[String] = picks.duplicate()
	for _i: int in 40:
		if runner.is_finished():
			break
		var cur: Dictionary = runner.current()
		for panel: String in cur["text"]:
			heard.append(panel)
		if runner.is_choice():
			var texts: Array = (cur["choices"] as Array).map(func(c: Dictionary) -> String: return c["text"])
			if left.is_empty():
				runner.cancel()
				heard.append("<esc>")
			else:
				runner.choose(texts.find(left.pop_front()))
		else:
			runner.advance()
	f["memory"].record_met(ID)  # the wiring records `met` when the conversation ends
	return heard


## {line id: text} the real engine builds from this world's records.
func _lines(f: Dictionary, data: DayData) -> Dictionary:
	var sources: Dictionary = ReflectionSources.collect(f["state"], f["memory"], Fixtures.FakeDb.new(), f["state"].puppy, "bed", data)
	var out: Dictionary = {}
	for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
		for i: int in range(page["lines"].size()):
			out[page["explain"][i]["line"]] = page["lines"][i]
	return out


func _show(lines: Dictionary, id: String) -> String:
	return str(lines.get(id, NONE))


func test_the_avoided_branch_reaches_her_wave() -> void:
	for t: String in ["curious", "cautious", "playful"]:
		for pick: String in [SLOW, SNIFF]:
			var f: Dictionary = _make(t, 70.0, 20.0)
			var heard: Array[String] = _talk(f, [pick] as Array[String])
			assert_true(ALL_RIGHT in heard, "%s %s: she says it is quite all right: %s" % [t, pick, str(heard)])
			assert_true(WAVE in heard, "%s %s: she waves from where she is: %s" % [t, pick, str(heard)])
			assert_eq(f["memory"].get_last_outcome(ID), {"id": "puppy_avoided_petting", "tone": "calm"}, "the real outcome")


func test_the_avoided_branch_renders_the_fine_with_that_clause_from_the_real_records() -> void:
	var data: DayData = DayData.load_default()
	var f: Dictionary = _make("cautious", 70.0, 20.0)
	_talk(f, [SLOW] as Array[String])
	var lines: Dictionary = _lines(f, data)
	assert_eq(_show(lines, "wilson_chose"), "You asked Mrs. Wilson to go slowly.")
	assert_eq(_show(lines, "wilson_result"), "Biscuit held back from being petted, and Mrs. Wilson was fine with that. Biscuit knows Mrs. Wilson a little now.")
	assert_eq(_show(lines, "wilson_next"), "Letting Biscuit sniff Mrs. Wilson's hand first may make it easier, and waving hello is fine too.")
	var g: Dictionary = _make("playful", 70.0, 20.0)
	_talk(g, [SNIFF] as Array[String])
	var sniff_lines: Dictionary = _lines(g, data)
	assert_eq(_show(sniff_lines, "wilson_chose"), "You let Biscuit sniff Mrs. Wilson's hand first.")
	assert_eq(_show(sniff_lines, "wilson_next"), "Going at Biscuit's own pace with Mrs. Wilson is fine, and waving hello is too.")


func test_the_comfortable_branch_through_the_real_dialogue() -> void:
	var data: DayData = DayData.load_default()
	var cases: Array = [
		[SLOW, "You asked Mrs. Wilson to go slowly.", "Letting Biscuit sniff Mrs. Wilson's hand first is another way to say hello."],
		[SNIFF, "You let Biscuit sniff Mrs. Wilson's hand first.", "Asking Mrs. Wilson to go slowly is another way to say hello."],
	]
	for c: Array in cases:
		var f: Dictionary = _make("curious", 0.0, 50.0)
		_talk(f, [c[0]] as Array[String])
		var lines: Dictionary = _lines(f, data)
		assert_eq(_show(lines, "wilson_chose"), c[1])
		assert_eq(_show(lines, "wilson_result"), "Biscuit enjoyed being petted, and Mrs. Wilson is a familiar face now.")
		assert_eq(_show(lines, "wilson_next"), c[2])


func test_declining_is_respected_through_the_real_dialogue() -> void:
	var data: DayData = DayData.load_default()
	for state: Array in [[0.0, 90.0], [80.0, 5.0]]:
		var f: Dictionary = _make("playful", state[0], state[1])
		_talk(f, [NO] as Array[String])
		var lines: Dictionary = _lines(f, data)
		assert_eq(_show(lines, "wilson_chose"), "You told Mrs. Wilson that Biscuit wasn't ready for pets today.")
		assert_eq(_show(lines, "wilson_result"), "Telling Mrs. Wilson not today was a fair choice, and nothing was pushed.")
		assert_eq(_show(lines, "wilson_next"), "Another time, you could let Biscuit sniff Mrs. Wilson's hand first and go on only if it wants to.")
		for text: String in lines.values():
			assert_false(text.contains("familiar") or text.contains("knows Mrs. Wilson"), "a polite decline makes no familiarity claim: " + text)


func test_esc_is_only_a_chat() -> void:
	var data: DayData = DayData.load_default()
	var f: Dictionary = _make("cautious", 0.0, 50.0)
	var heard: Array[String] = _talk(f, [] as Array[String])
	assert_true("<esc>" in heard, "Esc at her question")
	var lines: Dictionary = _lines(f, data)
	assert_eq(_show(lines, "wilson_chose"), "You stopped to chat with Mrs. Wilson.")
	assert_eq(_show(lines, "wilson_result"), NONE, "nothing was decided, so no result")
	assert_eq(_show(lines, "wilson_next"), "If you chat again, you can answer Mrs. Wilson's question about petting Biscuit.")


func test_a_repeat_talk_does_not_change_the_page() -> void:
	var data: DayData = DayData.load_default()
	var f: Dictionary = _make("cautious", 70.0, 20.0)
	_talk(f, [SLOW] as Array[String])
	var first: Dictionary = _lines(f, data)
	_talk(f, [] as Array[String])
	_talk(f, [] as Array[String])
	assert_eq(_lines(f, data), first, "the second and third hello add nothing")


func test_she_is_silent_when_the_puppy_never_met_her() -> void:
	var data: DayData = DayData.load_default()
	var f: Dictionary = _make("curious", 0.0, 50.0)
	var lines: Dictionary = _lines(f, data)
	for id: String in ["wilson_chose", "wilson_result", "wilson_next"]:
		assert_eq(_show(lines, id), NONE, id)


func test_every_production_outcome_passes_the_linter() -> void:
	var data: DayData = DayData.load_default()
	var cases: Array = [[SLOW, 0.0, 50.0], [SNIFF, 0.0, 50.0], [SLOW, 70.0, 20.0], [SNIFF, 70.0, 20.0], [NO, 0.0, 90.0]]
	for c: Array in cases:
		var f: Dictionary = _make("cautious", c[1], c[2])
		_talk(f, [c[0]] as Array[String])
		var sources: Dictionary = ReflectionSources.collect(f["state"], f["memory"], Fixtures.FakeDb.new(), f["state"].puppy, "bed", data)
		assert_eq(ClaimLint.lint_pages(sources, data), [] as Array[String], "%s at %s/%s" % [c[0], c[1], c[2]])
