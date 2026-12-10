## The reflection reads Mrs. Wilson's REAL npc-m4 records (coordination review R6, kept by R9d2 condition 3): the
## "familiar face" / "knows her a little" claims in her page (`wilson_result`, migrated from the old "changed" line
## index, see docs/features/reflection-m2/verification.md) need the puppy's recorded familiarity with her (at least
## `met`), never the player's `met` alone. Each case builds the record through the real NpcMemory and NpcPetting (no record or familiarity is written
## by hand), then reads it through the real ReflectionSources and ReflectionRules with the shipped day data.
## Esc (met only) and a polite decline leave the puppy unfamiliar: no familiarity claim. An avoided touch (`met`) and
## a comfortable petting (`comfortable`) make it. Fresh GameState / Events instances only (no autoload is touched).
extends "res://tests/test_case.gd"

const NpcPetting := preload("res://scripts/npc/npc_petting.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")

const ID: String = "mrs_wilson"
const FAMILIAR: String = "Pip enjoyed being petted, and Mrs. Wilson is a familiar face now."
const CLAIM_WORDS: Array[String] = ["familiar face", "knows her", "knows mrs"]


## An NpcDB-like stub: only `has(id)` is read by ReflectionSources.
class FakeDb extends RefCounted:
	func has(id: String) -> bool:
		return id == "mrs_wilson" or id == "emma"


var _nodes: Array = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Variant in _nodes:
			if is_instance_valid(n):
				(n as Node).free()


## Plays one case through the real memory and petting rules; `choice` "" means Esc (met, no answer).
## Returns [card lines, the record].
func _pages(choice: String, stress: float, confidence: float) -> Array:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	state.puppy.name = "Pip"
	state.puppy.set_stat("stress", stress)
	state.puppy.set_stat("confidence", confidence)
	state.puppy.temperament_id = "curious"
	var memory: NpcMemory = NpcMemory.new(state, events)
	assert_true(memory.record_met(ID), "the conversation ended (the wiring's met)")
	if not choice.is_empty():
		var petting: NpcPetting = NpcPetting.load_default()
		assert_eq(petting.get_errors(), PackedStringArray(), "the real petting rules load")
		var result: Dictionary = petting.perform(memory, state, ID, choice)
		assert_true(result.get("applied", false), "%s is recorded" % choice)
	var data: DayData = DayData.load_default()
	var sources: Dictionary = ReflectionSources.collect(state, memory, FakeDb.new(), state.puppy, "none", data)
	var by_line: Dictionary = {}
	for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
		for i: int in range(page["lines"].size()):
			by_line[page["explain"][i]["line"]] = page["lines"][i]
	return [by_line, memory.get_record(ID), ReflectionRules.build(sources, data)]


func _assert_no_familiarity_claim(by_line: Dictionary, summary: Array, label: String) -> void:
	assert_eq(summary.size(), 4, "%s: four summary lines" % label)
	var everything: Array = by_line.values() + summary
	for line: Variant in everything:
		var lower: String = str(line).to_lower()
		for word: String in CLAIM_WORDS:
			assert_false(lower.contains(word), "%s: no familiarity claim (%s): %s" % [label, word, line])
		assert_false(str(line).is_empty(), "%s: no empty line" % label)


func test_esc_met_only_makes_no_familiarity_claim() -> void:
	var out: Array = _pages("", 0.0, 50.0)
	assert_eq(out[1].get("familiarity", {}), {}, "Esc records no familiarity")
	_assert_no_familiarity_claim(out[0], out[2], "Esc")
	assert_eq(out[0].get("wilson_chose"), "You stopped to chat with Mrs. Wilson.", "the true, generic line names her")
	assert_false(out[0].has("wilson_result"), "Esc is not a refusal and not a petting: no result line")
	assert_false(out[0].has("still_out") and str(out[0]["still_out"]).contains("Mrs. Wilson"), "she was met")


func test_a_polite_decline_makes_no_familiarity_claim() -> void:
	var out: Array = _pages("decline", 0.0, 50.0)
	assert_eq(out[1]["last_outcome"]["id"], "declined_politely")
	assert_eq(out[1].get("familiarity", {}).get(ID, ""), "", "a decline leaves the puppy unfamiliar")
	_assert_no_familiarity_claim(out[0], out[2], "decline")
	assert_eq(out[0].get("wilson_chose"), "You told Mrs. Wilson that Pip wasn't ready for pets today.")
	assert_eq(out[0].get("wilson_result"), "Telling Mrs. Wilson not today was a fair choice, and nothing was pushed.")


func test_an_avoided_touch_is_familiar_at_met() -> void:
	var out: Array = _pages("approach_slowly", 90.0, 50.0)
	assert_eq(out[1]["last_outcome"]["id"], "puppy_avoided_petting")
	assert_eq(out[1]["familiarity"].get(ID), "met")
	assert_eq(out[0].get("wilson_result"), "Pip held back from being petted, and Mrs. Wilson was fine with that. Pip knows Mrs. Wilson a little now.")
	assert_false(str(out[0]["wilson_result"]).contains("enjoyed"), "an avoided touch is never an enjoyed one")


func test_a_comfortable_petting_is_familiar() -> void:
	for choice: String in ["approach_slowly", "sniff_first"]:
		var out: Array = _pages(choice, 0.0, 50.0)
		assert_eq(out[1]["familiarity"].get(ID), "comfortable", choice)
		assert_eq(out[0].get("wilson_result"), FAMILIAR, choice)
