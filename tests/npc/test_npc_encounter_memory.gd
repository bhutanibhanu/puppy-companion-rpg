## npc-m3 T6: S7, the encounter outcome and tags become ONE memory record for Emma (design §4, D-111):
## the mapping per outcome, both OVERWHELMED paths, the boundary tags, idempotence for every path (the signal
## path then the scene-entry sync, a re-entry, from_dict and a JSON round trip) and that nothing outside Emma's
## memory record is written. Fresh GameState and Events instances are injected; the autoloads are never touched.
## push_error lines from the unknown-outcome test are expected.
extends "res://tests/test_case.gd"

const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const ENCOUNTER: String = "emma_cooper"

var _nodes: Array[Node] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


func _make() -> Array:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	return [NpcMemory.new(state, events), state, events]


## What EncounterRules.complete stores when the encounter ends (outcome + the tags flag), without stat deltas.
func _complete(state: Node, outcome: String, tags: Array) -> void:
	assert_true(EncounterRules.complete(state, ENCOUNTER, outcome, NpcEncounterMemory.tags_flag(ENCOUNTER), tags, {}),
			"the encounter completes")


func _without_npcs(state: Node) -> Dictionary:
	var d: Dictionary = state.to_dict()
	d.erase("npcs")
	return d


# --- The mapping --------------------------------------------------------------------------------------------

func test_the_tags_flag_name_is_the_encounter_controllers() -> void:
	var controller: GDScript = load("res://scripts/encounter/encounter_controller.gd")
	assert_eq(NpcEncounterMemory.tags_flag(ENCOUNTER), controller.get("TAGS_FLAG"), "same flag the encounter writes")


func test_outcome_constants_match_the_encounter_rules() -> void:
	assert_eq(NpcEncounterMemory.OUTCOME_POSITIVE_GREETING, EncounterRules.OUTCOME_POSITIVE_GREETING)
	assert_eq(NpcEncounterMemory.OUTCOME_CALM_OBSERVATION, EncounterRules.OUTCOME_CALM_OBSERVATION)
	assert_eq(NpcEncounterMemory.OUTCOME_SUCCESSFUL_INTERVENTION, EncounterRules.OUTCOME_SUCCESSFUL_INTERVENTION)
	assert_eq(NpcEncounterMemory.OUTCOME_DECLINED, EncounterRules.OUTCOME_DECLINED)
	assert_eq(NpcEncounterMemory.OUTCOME_OVERWHELMED, EncounterRules.OUTCOME_OVERWHELMED)


func test_positive_greeting_is_positive_and_comfortable() -> void:
	var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "POSITIVE_GREETING", ["greeted"], "emma")
	assert_eq(i["event_id"], ENCOUNTER)
	assert_eq(i["outcome"], "POSITIVE_GREETING")
	assert_eq(i["tone"], "positive")
	assert_eq(i["familiarity"], {"emma": "comfortable", "cooper": "comfortable"})
	assert_false(i.has("concern"), "no concern")
	assert_false(i.has("resolves"), "nothing to resolve")


func test_calm_observation_and_intervention_are_calm_and_met() -> void:
	for outcome: String in ["CALM_OBSERVATION", "SUCCESSFUL_INTERVENTION"]:
		var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, outcome, [], "emma")
		assert_eq(i["tone"], "calm", outcome)
		assert_eq(i["familiarity"], {"emma": "met", "cooper": "met"}, outcome)
		assert_false(i.has("concern"), outcome + ": no concern")


func test_declined_is_calm_never_a_concern_and_changes_no_familiarity() -> void:
	for tags: Array in [[], ["declined_politely"], ["declined_politely", "stepped_back", "asked_owner"]]:
		var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "DECLINED", tags, "emma")
		assert_eq(i["tone"], "calm")
		assert_eq(i["familiarity"], {}, "unchanged")
		assert_false(i.has("concern"), "never a concern: %s" % [tags])
		assert_false(i.has("resolves"))


func test_overwhelmed_opens_a_concern_and_is_never_comfortable() -> void:
	var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "OVERWHELMED", ["pushed_past_discomfort"], "emma")
	assert_eq(i["tone"], "stressful")
	assert_eq(i["concern"], "puppy_overwhelmed")
	assert_eq(i["familiarity"], {"emma": "met", "cooper": "met"})
	assert_false(i.has("resolves"), "not recovered: stays open")


func test_overwhelmed_and_recovered_is_one_record_that_also_resolves() -> void:
	var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "OVERWHELMED",
			["pushed_past_discomfort", "recovered"], "emma")
	assert_eq(i["outcome"], "OVERWHELMED", "the actual outcome is kept")
	assert_eq(i["tone"], "stressful", "and the actual tone")
	assert_eq(i["concern"], "puppy_overwhelmed")
	assert_eq(i["resolves"], ["puppy_overwhelmed"])


func test_boundary_tags_are_added_and_nothing_is_duplicated() -> void:
	var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "DECLINED",
			["declined_politely", "stepped_back", "declined_politely"], "emma")
	assert_eq(i["tags"], ["declined_politely", "stepped_back", "greeting_declined_politely", "requested_more_space"])
	var plain: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "CALM_OBSERVATION", ["watched_from_distance"], "emma")
	assert_eq(plain["tags"], ["watched_from_distance"], "no boundary tags without their source tags")


func test_invalid_tags_are_dropped_not_sent() -> void:
	var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "CALM_OBSERVATION",
			["watched_from_distance", "Bad Tag", 5, "", null, "ok_tag"], "emma")
	assert_eq(i["tags"], ["watched_from_distance", "ok_tag"])


func test_every_encounter_tag_is_accepted_by_memory() -> void:
	var vocabulary: Array[String] = EncounterDB.load_default().get_tags()
	assert_eq(vocabulary.size(), 13, "the 13 tags")
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var i: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "POSITIVE_GREETING", vocabulary, "emma")
	assert_true(memory.record_interaction("emma", i), "memory accepts all 13 tags plus the boundary ones")
	assert_eq(memory.get_errors(), PackedStringArray())
	for tag: String in vocabulary:
		assert_true(memory.has_tag("emma", tag), tag)
	assert_true(memory.has_tag("emma", "greeting_declined_politely"))
	assert_true(memory.has_tag("emma", "requested_more_space"))


func test_an_unknown_outcome_records_nothing() -> void:
	assert_eq(NpcEncounterMemory.interaction_for(ENCOUNTER, "MYSTERY", [], "emma"), {})
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	state.record_encounter(ENCOUNTER, "MYSTERY")
	assert_false(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), "sync writes nothing")
	assert_false(state.npcs.has("emma"), "no record created")


# --- sync: each outcome through the real memory ---------------------------------------------------------------

func test_sync_records_every_outcome_once_with_the_right_variant() -> void:
	var cases: Array = [
		["POSITIVE_GREETING", ["greeted"], "outcome", "comfortable"],
		["CALM_OBSERVATION", ["watched_from_distance"], "outcome", "met"],
		["SUCCESSFUL_INTERVENTION", ["noticed_discomfort"], "outcome", "met"],
		["DECLINED", ["declined_politely"], "outcome", "unfamiliar"],
		["OVERWHELMED", ["pushed_past_discomfort"], "concern_open", "met"],
		["OVERWHELMED", ["pushed_past_discomfort", "recovered"], "concern_resolved", "met"],
	]
	for c: Array in cases:
		var m: Array = _make()
		var memory: NpcMemory = m[0]
		var state: Node = m[1]
		var label: String = "%s %s" % [c[0], c[1]]
		_complete(state, c[0], c[1])
		assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), label + ": recorded")
		var record: Dictionary = memory.get_record("emma")
		assert_eq(record["interactions"], 1, label + ": one interaction")
		assert_eq(record["completed"], [ENCOUNTER], label)
		assert_true(record["met"], label + ": met")
		assert_eq(record["last_outcome"]["id"], c[0], label + ": the actual outcome")
		assert_eq(memory.select_variant("emma")["variant"], c[2], label + ": variant")
		assert_eq(memory.get_familiarity("emma", "emma"), c[3], label + ": emma familiarity")
		assert_eq(memory.get_errors(), PackedStringArray(), label)


func test_declined_never_opens_a_concern() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	_complete(state, "DECLINED", ["declined_politely", "stepped_back"])
	assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER))
	assert_eq(memory.get_concerns("emma"), {}, "no concern")
	assert_eq(memory.get_familiarity("emma", "emma"), "unfamiliar", "no progress")
	assert_eq(memory.get_familiarity("emma", "cooper"), "unfamiliar", "and none for Cooper")
	assert_true(memory.has_tag("emma", "greeting_declined_politely"))
	assert_true(memory.has_tag("emma", "requested_more_space"))


func test_recovered_overwhelmed_is_one_record_and_leaves_unrelated_concerns_alone() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	assert_true(memory.record_interaction("emma", {"event_id": "earlier", "outcome": "X", "tone": "stressful",
			"concern": "other_worry"}), "an unrelated open concern")
	_complete(state, "OVERWHELMED", ["pushed_past_discomfort", "recovered"])
	assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER))
	var record: Dictionary = memory.get_record("emma")
	assert_eq(record["interactions"], 2, "the earlier one plus exactly one for the encounter")
	assert_eq(record["concerns"]["puppy_overwhelmed"], {"status": "resolved", "acknowledged": false})
	assert_eq(record["concerns"]["other_worry"], {"status": "open", "acknowledged": false}, "untouched")


# --- sync: idempotence ------------------------------------------------------------------------------------------

func test_sync_does_nothing_before_the_encounter_is_completed() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	assert_false(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER))
	assert_false(state.npcs.has("emma"), "a sync never creates a record on its own")
	assert_false(NpcEncounterMemory.sync(null, state, "emma", ENCOUNTER), "no memory")
	assert_false(NpcEncounterMemory.sync(memory, null, "emma", ENCOUNTER), "no state")


func test_a_second_sync_and_a_re_entry_change_nothing_and_emit_nothing() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	var events: Node = m[2]
	var seen: Array = []
	events.npc_event_recorded.connect(func(id: String, tag: String) -> void: seen.append([id, tag]))
	_complete(state, "POSITIVE_GREETING", ["greeted", "asked_questions"])
	assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), "the signal path")
	var after_first: Dictionary = state.npcs["emma"].duplicate(true)
	var emitted: int = seen.size()
	for i: int in 3:
		assert_false(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), "scene-entry sync %d" % i)
	assert_eq(state.npcs["emma"], after_first, "the record is unchanged")
	assert_eq(seen.size(), emitted, "no signal on a repeat")
	assert_eq(memory.get_errors(), PackedStringArray(), "a skipped repeat is not an error")


func test_a_replay_straight_through_memory_is_rejected_too() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	_complete(state, "CALM_OBSERVATION", ["watched_from_distance"])
	NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER)
	var again: Dictionary = NpcEncounterMemory.interaction_for(ENCOUNTER, "CALM_OBSERVATION", ["watched_from_distance"], "emma")
	assert_false(memory.record_interaction("emma", again), "npc-m2 treats the same event_id as a replay")
	assert_eq(memory.get_record("emma")["interactions"], 1)


func test_a_restored_state_is_not_recorded_twice() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	_complete(state, "OVERWHELMED", ["pushed_past_discomfort", "recovered"])
	assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER))
	var saved: Dictionary = state.to_dict()
	var through_json: Variant = JSON.parse_string(JSON.stringify(saved))
	assert_true(through_json is Dictionary, "the save survives JSON")
	var m2: Array = _make()
	var memory2: NpcMemory = m2[0]
	var state2: Node = m2[1]
	state2.from_dict(through_json)
	assert_false(NpcEncounterMemory.sync(memory2, state2, "emma", ENCOUNTER), "already in the restored record")
	var record: Dictionary = memory2.get_record("emma")
	assert_eq(record["interactions"], 1)
	assert_eq(memory2.select_variant("emma")["variant"], "concern_resolved", "the variant survives the round trip")


func test_a_missed_signal_is_healed_by_the_scene_entry_sync() -> void:
	# The state was restored with a completed encounter and no memory for it (a save from before this lane).
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	_complete(state, "SUCCESSFUL_INTERVENTION", ["noticed_discomfort", "stepped_back"])
	assert_false(state.npcs.has("emma"), "nothing recorded yet")
	assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), "the entry sync records it")
	assert_eq(memory.get_record("emma")["last_outcome"]["id"], "SUCCESSFUL_INTERVENTION")
	assert_false(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), "and only once")


func test_missing_tags_flag_still_records_the_outcome() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var state: Node = m[1]
	state.record_encounter(ENCOUNTER, "CALM_OBSERVATION")
	assert_true(NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER), "no flag: recorded with no tags")
	assert_eq(memory.get_record("emma")["interactions"], 1)
	assert_false(memory.has_tag("emma", "greeted"), "no encounter tags were invented")


# --- Nothing else is written -------------------------------------------------------------------------------------

func test_sync_never_writes_encounters_flags_or_stats() -> void:
	for outcome: String in ["POSITIVE_GREETING", "DECLINED", "OVERWHELMED"]:
		var m: Array = _make()
		var memory: NpcMemory = m[0]
		var state: Node = m[1]
		_complete(state, outcome, ["recovered"] if outcome == "OVERWHELMED" else [])
		var before: Dictionary = _without_npcs(state)
		NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER)
		NpcEncounterMemory.sync(memory, state, "emma", ENCOUNTER)
		assert_eq(_without_npcs(state), before, outcome + ": only npcs['emma'] changed")
		assert_eq(state.npcs.keys(), ["emma"], outcome + ": one NPC record")
