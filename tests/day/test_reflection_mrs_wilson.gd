## The reflection reads Mrs. Wilson's REAL npc-m4 records (coordination review R6): the "familiar face" claim in the
## card's "changed" line needs the puppy's recorded familiarity with her (at least `met`), never the player's `met`
## alone. Each case builds the record through the real NpcMemory and NpcPetting (no record or familiarity is written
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
const FAMILIAR: String = "Pip has met Mrs. Wilson, and she is a familiar face now."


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
func _card(choice: String, stress: float, confidence: float) -> Array:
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
	return [ReflectionRules.build(sources, data), memory.get_record(ID)]


func _assert_no_familiarity_claim(lines: Array, label: String) -> void:
	assert_eq(lines.size(), 4, "%s: four lines" % label)
	for line: Variant in lines:
		assert_false(str(line).contains("familiar face"), "%s: no familiarity claim: %s" % [label, line])
		assert_false(str(line).is_empty(), "%s: no empty line" % label)


func test_esc_met_only_makes_no_familiarity_claim() -> void:
	var out: Array = _card("", 0.0, 50.0)
	assert_eq(out[1].get("familiarity", {}), {}, "Esc records no familiarity")
	_assert_no_familiarity_claim(out[0], "Esc")
	assert_eq(out[0][0], "You stopped to say hello to Mrs. Wilson on your walk.", "the true, generic line names her")


func test_a_polite_decline_makes_no_familiarity_claim() -> void:
	var out: Array = _card("decline", 0.0, 50.0)
	assert_eq(out[1]["last_outcome"]["id"], "declined_politely")
	assert_eq(out[1].get("familiarity", {}).get(ID, ""), "", "a decline leaves the puppy unfamiliar")
	_assert_no_familiarity_claim(out[0], "decline")


func test_an_avoided_touch_is_familiar_at_met() -> void:
	var out: Array = _card("approach_slowly", 90.0, 50.0)
	assert_eq(out[1]["last_outcome"]["id"], "puppy_avoided_petting")
	assert_eq(out[1]["familiarity"].get(ID), "met")
	assert_eq(out[0].size(), 4)
	assert_eq(out[0][2], FAMILIAR)


func test_a_comfortable_petting_is_familiar() -> void:
	for choice: String in ["approach_slowly", "sniff_first"]:
		var out: Array = _card(choice, 0.0, 50.0)
		assert_eq(out[1]["familiarity"].get(ID), "comfortable", choice)
		assert_eq(out[0][2], FAMILIAR, choice)
