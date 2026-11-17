## npc-m2 T1-T3 (and later): NpcMemory record shape, normalization, the read API and the writers
## (design §3, §4). Every test injects fresh GameState / Events instances, so the autoloads are
## never touched. The read tests put records straight into `state.npcs`, including the shapes a
## JSON round trip or a hand-edited save could produce; the writer tests go through the API.
extends "res://tests/test_case.gd"

const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")


## The fresh Nodes this test made. They are never in the tree, so they are freed with the test.
var _nodes: Array[Node] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


func _make(npcs: Dictionary = {}) -> Array:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	state.npcs = npcs
	var memory: NpcMemory = NpcMemory.new(state, events)
	return [memory, state, events]


func _defaults() -> Dictionary:
	return {"met": false, "interactions": 0, "completed": [], "relationship": "stranger",
			"tags": [], "last_outcome": {}, "concerns": {}, "familiarity": {}}


func _full() -> Dictionary:
	return {
		"met": true,
		"interactions": 2,
		"completed": ["emma_cooper", "chat_2"],
		"relationship": "acquaintance",
		"tags": ["met_player", "learned_puppy_name", "puppy_became_overwhelmed"],
		"last_outcome": {"id": "overwhelmed", "tone": "stressful"},
		"concerns": {"puppy_overwhelmed": {"status": "open", "acknowledged": false}},
		"familiarity": {"emma": "met", "cooper": "unfamiliar"},
	}


# --- Constants ---

func test_constants() -> void:
	assert_eq(NpcMemory.TAG_LEARNED_PUPPY_NAME, "learned_puppy_name")
	assert_eq(NpcMemory.TAG_LEARNED_PLAYER_NAME, "learned_player_name")
	assert_eq(NpcMemory.TAG_MET_PLAYER, "met_player")
	assert_eq(NpcMemory.ID_PATTERN, "^[a-z][a-z0-9_]*$")
	assert_eq(NpcMemory.TONES, ["positive", "calm", "stressful"] as Array[String])
	assert_eq(NpcMemory.FAMILIARITY_LEVELS, ["unfamiliar", "met", "comfortable"] as Array[String])
	assert_eq(NpcMemory.CONCERN_STATUSES, ["open", "resolved"] as Array[String])
	assert_eq(NpcMemory.RELATIONSHIPS,
			["stranger", "acquaintance", "familiar", "friendly"] as Array[String])


# --- Defaults ---

func test_unknown_npc_gets_the_default_record_and_nothing_is_stored() -> void:
	var m := _make()
	assert_eq(m[0].get_record("emma"), _defaults())
	assert_eq(m[1].npcs, {}, "a read never creates a record")
	assert_eq(m[0].get_errors().size(), 0)


func test_default_record_field_types() -> void:
	var rec: Dictionary = _make()[0].get_record("emma")
	assert_eq(typeof(rec["met"]), TYPE_BOOL)
	assert_eq(typeof(rec["interactions"]), TYPE_INT)
	assert_eq(typeof(rec["completed"]), TYPE_ARRAY)
	assert_eq(typeof(rec["relationship"]), TYPE_STRING)
	assert_eq(typeof(rec["tags"]), TYPE_ARRAY)
	assert_eq(typeof(rec["last_outcome"]), TYPE_DICTIONARY)
	assert_eq(typeof(rec["concerns"]), TYPE_DICTIONARY)
	assert_eq(typeof(rec["familiarity"]), TYPE_DICTIONARY)


func test_unknown_npc_reads() -> void:
	var m: NpcMemory = _make()[0]
	assert_eq(m.has_met("emma"), false)
	assert_eq(m.get_relationship("emma"), "stranger")
	assert_eq(m.has_tag("emma", "met_player"), false)
	assert_eq(m.knows_puppy_name("emma"), false)
	assert_eq(m.knows_player_name("emma"), false)
	assert_eq(m.get_last_outcome("emma"), {})
	assert_eq(m.get_concerns("emma"), {})
	assert_eq(m.get_familiarity("emma", "cooper"), "unfamiliar")
	assert_eq(m.get_errors().size(), 0)


func test_other_npcs_do_not_leak_into_an_unknown_one() -> void:
	var m := _make({"emma": _full()})
	assert_eq(m[0].get_record("wilson"), _defaults())
	assert_eq(m[0].has_met("wilson"), false)


func test_default_instances_are_independent() -> void:
	var m: NpcMemory = _make()[0]
	var a: Dictionary = m.get_record("emma")
	a["tags"].append("x")
	a["concerns"]["c"] = 1
	assert_eq(m.get_record("emma"), _defaults(), "mutating a returned default changes nothing")


# --- Populated reads ---

func test_populated_record_round_trips() -> void:
	var m := _make({"emma": _full()})
	assert_eq(m[0].get_record("emma"), _full())


func test_populated_reads() -> void:
	var m: NpcMemory = _make({"emma": _full()})[0]
	assert_eq(m.has_met("emma"), true)
	assert_eq(m.get_relationship("emma"), "acquaintance")
	assert_eq(m.has_tag("emma", "met_player"), true)
	assert_eq(m.has_tag("emma", "puppy_became_overwhelmed"), true)
	assert_eq(m.has_tag("emma", "requested_more_space"), false)
	assert_eq(m.knows_puppy_name("emma"), true)
	assert_eq(m.knows_player_name("emma"), false)
	assert_eq(m.get_last_outcome("emma"), {"id": "overwhelmed", "tone": "stressful"})
	assert_eq(m.get_concerns("emma"),
			{"puppy_overwhelmed": {"status": "open", "acknowledged": false}})
	assert_eq(m.get_familiarity("emma", "emma"), "met")
	assert_eq(m.get_familiarity("emma", "cooper"), "unfamiliar")
	assert_eq(m.get_familiarity("emma", "rex"), "unfamiliar", "an absent subject")


func test_knows_names_are_the_two_learned_tags() -> void:
	var rec: Dictionary = _defaults()
	rec["tags"] = ["learned_player_name"]
	var m: NpcMemory = _make({"emma": rec})[0]
	assert_eq(m.knows_player_name("emma"), true)
	assert_eq(m.knows_puppy_name("emma"), false)
	rec = _defaults()
	rec["tags"] = ["learned_puppy_name"]
	m = _make({"emma": rec})[0]
	assert_eq(m.knows_puppy_name("emma"), true)
	assert_eq(m.knows_player_name("emma"), false)


func test_reads_are_per_npc() -> void:
	var other: Dictionary = _defaults()
	other["met"] = true
	var m: NpcMemory = _make({"emma": _full(), "wilson": other})[0]
	assert_eq(m.has_tag("wilson", "met_player"), false)
	assert_eq(m.get_relationship("wilson"), "stranger")
	assert_eq(m.has_met("wilson"), true)


# --- Normalization ---

func test_empty_stored_record_is_all_defaults() -> void:
	assert_eq(_make({"emma": {}})[0].get_record("emma"), _defaults())


func test_non_dictionary_stored_record_is_all_defaults() -> void:
	for junk: Variant in ["met", 5, 1.5, null, true, [1, 2], PackedStringArray(["a"])]:
		var m := _make({"emma": junk})
		assert_eq(m[0].get_record("emma"), _defaults(), "stored %s" % str(junk))
		assert_eq(m[1].npcs["emma"], junk, "the stored value is left alone")


func test_missing_fields_fall_back_one_by_one() -> void:
	var m: NpcMemory = _make({"emma": {"met": true, "interactions": 4}})[0]
	var rec: Dictionary = m.get_record("emma")
	var expected: Dictionary = _defaults()
	expected["met"] = true
	expected["interactions"] = 4
	assert_eq(rec, expected)


func test_wrong_typed_fields_fall_back_to_defaults() -> void:
	var raw: Dictionary = {
		"met": "yes",
		"interactions": "3",
		"completed": "emma_cooper",
		"relationship": 7,
		"tags": {"a": 1},
		"last_outcome": "overwhelmed",
		"concerns": ["x"],
		"familiarity": 3,
	}
	assert_eq(_make({"emma": raw})[0].get_record("emma"), _defaults())


func test_each_wrong_typed_field_alone() -> void:
	var bad: Dictionary = {"met": 1, "interactions": true, "completed": 5, "relationship": null,
			"tags": "t", "last_outcome": [], "concerns": 1.5, "familiarity": "met"}
	for key: String in bad:
		var raw: Dictionary = _full()
		raw[key] = bad[key]
		var rec: Dictionary = _make({"emma": raw})[0].get_record("emma")
		assert_eq(rec[key], _defaults()[key], "%s falls back" % key)
		for other: String in _full():
			if other != key:
				assert_eq(rec[other], _full()[other], "%s untouched by a bad %s" % [other, key])


func test_integral_floats_become_ints() -> void:
	var raw: Dictionary = _full()
	raw["interactions"] = 3.0
	var rec: Dictionary = _make({"emma": raw})[0].get_record("emma")
	assert_eq(rec["interactions"], 3)
	assert_eq(typeof(rec["interactions"]), TYPE_INT)


func test_non_integral_or_negative_interactions_fall_back() -> void:
	for value: Variant in [2.5, -1, -3.0, INF, NAN, "2"]:
		var raw: Dictionary = _full()
		raw["interactions"] = value
		assert_eq(_make({"emma": raw})[0].get_record("emma")["interactions"], 0,
				"interactions %s" % str(value))


func test_json_round_trip_record_reads_the_same() -> void:
	var original: Dictionary = _full()
	var parsed: Variant = JSON.parse_string(JSON.stringify(original))
	assert_eq(typeof(parsed["interactions"]), TYPE_FLOAT, "JSON made it a float")
	var m: NpcMemory = _make({"emma": parsed})[0]
	assert_eq(m.get_record("emma"), original)
	assert_eq(typeof(m.get_record("emma")["interactions"]), TYPE_INT)


func test_unknown_keys_are_kept_as_is() -> void:
	var raw: Dictionary = _full()
	raw["future_field"] = {"nested": [1, 2, {"a": "b"}]}
	raw["note"] = "keep me"
	raw["score"] = 2.0
	var rec: Dictionary = _make({"emma": raw})[0].get_record("emma")
	assert_eq(rec["future_field"], {"nested": [1, 2, {"a": "b"}]})
	assert_eq(rec["note"], "keep me")
	assert_eq(rec["score"], 2.0, "an unknown key is not normalized")
	assert_eq(rec["interactions"], 2)


func test_unknown_keys_are_deep_copied() -> void:
	var raw: Dictionary = _full()
	raw["future_field"] = {"list": [1, 2]}
	var m := _make({"emma": raw})
	var rec: Dictionary = m[0].get_record("emma")
	rec["future_field"]["list"].append(3)
	assert_eq(m[1].npcs["emma"]["future_field"], {"list": [1, 2]})


func test_tags_are_unique_strings_in_first_seen_order() -> void:
	var raw: Dictionary = _defaults()
	raw["tags"] = ["b", "a", "b", 5, null, "", "c", "a", {"x": 1}, ["d"]]
	assert_eq(_make({"emma": raw})[0].get_record("emma")["tags"], ["b", "a", "c"])


func test_completed_keeps_strings_only() -> void:
	var raw: Dictionary = _defaults()
	raw["completed"] = ["emma_cooper", 3, null, "", "chat_2", 1.0]
	assert_eq(_make({"emma": raw})[0].get_record("emma")["completed"], ["emma_cooper", "chat_2"])


func test_relationship_normalization() -> void:
	for value: String in ["stranger", "acquaintance", "familiar", "friendly"]:
		var raw: Dictionary = _defaults()
		raw["relationship"] = value
		assert_eq(_make({"emma": raw})[0].get_relationship("emma"), value, "stored %s" % value)
	for value: Variant in ["best_friend", "Friendly", "", " friendly", "enemy", 2, null, ["friendly"]]:
		var raw: Dictionary = _defaults()
		raw["relationship"] = value
		assert_eq(_make({"emma": raw})[0].get_relationship("emma"), "stranger",
				"stored %s" % str(value))


func test_reserved_relationships_are_readable_through_the_record_too() -> void:
	var raw: Dictionary = _full()
	raw["relationship"] = "friendly"
	assert_eq(_make({"emma": raw})[0].get_record("emma")["relationship"], "friendly")
	raw["relationship"] = "familiar"
	assert_eq(_make({"emma": raw})[0].get_record("emma")["relationship"], "familiar")


func test_last_outcome_normalization() -> void:
	for tone: String in ["positive", "calm", "stressful"]:
		var raw: Dictionary = _defaults()
		raw["last_outcome"] = {"id": "walked_on", "tone": tone}
		assert_eq(_make({"emma": raw})[0].get_last_outcome("emma"), {"id": "walked_on", "tone": tone})
	var bad_values: Array = [
		{}, {"id": "x"}, {"tone": "calm"}, {"id": "", "tone": "calm"}, {"id": 3, "tone": "calm"},
		{"id": "x", "tone": "angry"}, {"id": "x", "tone": 1}, {"id": null, "tone": null},
	]
	for value: Variant in bad_values:
		var raw: Dictionary = _defaults()
		raw["last_outcome"] = value
		assert_eq(_make({"emma": raw})[0].get_last_outcome("emma"), {}, "stored %s" % str(value))


func test_last_outcome_drops_extra_keys() -> void:
	var raw: Dictionary = _defaults()
	raw["last_outcome"] = {"id": "x", "tone": "calm", "extra": 1}
	assert_eq(_make({"emma": raw})[0].get_last_outcome("emma"), {"id": "x", "tone": "calm"})


func test_concerns_keep_only_well_formed_entries() -> void:
	var raw: Dictionary = _defaults()
	raw["concerns"] = {
		"open_one": {"status": "open", "acknowledged": false},
		"done_one": {"status": "resolved", "acknowledged": true},
		"bad_status": {"status": "pending", "acknowledged": false},
		"no_status": {"acknowledged": false},
		"no_ack": {"status": "open"},
		"str_ack": {"status": "open", "acknowledged": "yes"},
		"not_a_dict": "open",
		"Bad Key": {"status": "open", "acknowledged": false},
		"": {"status": "open", "acknowledged": false},
		"extra_keys": {"status": "open", "acknowledged": true, "note": "x"},
	}
	assert_eq(_make({"emma": raw})[0].get_concerns("emma"), {
		"open_one": {"status": "open", "acknowledged": false},
		"done_one": {"status": "resolved", "acknowledged": true},
		"extra_keys": {"status": "open", "acknowledged": true},
	})


func test_familiarity_keeps_valid_subjects_and_levels_only() -> void:
	var raw: Dictionary = _defaults()
	raw["familiarity"] = {"emma": "comfortable", "cooper": "met", "rex": "unfamiliar",
			"fido": "best_friends", "Bad Id": "met", "9lives": "met", "x": 3, "": "met"}
	var m: NpcMemory = _make({"emma": raw})[0]
	assert_eq(m.get_record("emma")["familiarity"],
			{"emma": "comfortable", "cooper": "met", "rex": "unfamiliar"})
	assert_eq(m.get_familiarity("emma", "emma"), "comfortable")
	assert_eq(m.get_familiarity("emma", "fido"), "unfamiliar")


func test_reads_use_normalized_values_for_a_junk_record() -> void:
	var raw: Dictionary = {"met": "true", "relationship": "boss", "tags": "met_player",
			"concerns": 4, "familiarity": [], "last_outcome": 1}
	var m: NpcMemory = _make({"emma": raw})[0]
	assert_eq(m.has_met("emma"), false)
	assert_eq(m.get_relationship("emma"), "stranger")
	assert_eq(m.has_tag("emma", "met_player"), false)
	assert_eq(m.get_concerns("emma"), {})
	assert_eq(m.get_last_outcome("emma"), {})
	assert_eq(m.get_familiarity("emma", "cooper"), "unfamiliar")


func test_normalize_record_is_static_and_pure() -> void:
	var raw: Dictionary = _full()
	raw["interactions"] = 2.0
	raw["tags"] = ["a", "a"]
	var before: Dictionary = raw.duplicate(true)
	var out: Dictionary = NpcMemory.normalize_record(raw)
	assert_eq(out["interactions"], 2)
	assert_eq(out["tags"], ["a"])
	assert_eq(raw, before, "the input is not modified")
	assert_eq(NpcMemory.normalize_record(null), _defaults())
	assert_eq(NpcMemory.normalize_record("x"), _defaults())


# --- Copy independence ---

func test_mutating_a_returned_copy_never_changes_state() -> void:
	var m := _make({"emma": _full()})
	var rec: Dictionary = m[0].get_record("emma")
	rec["met"] = false
	rec["interactions"] = 99
	rec["completed"].append("x")
	rec["tags"].append("x")
	rec["relationship"] = "friendly"
	rec["last_outcome"]["id"] = "changed"
	rec["concerns"]["puppy_overwhelmed"]["status"] = "resolved"
	rec["concerns"]["new_one"] = {"status": "open", "acknowledged": false}
	rec["familiarity"]["emma"] = "comfortable"
	assert_eq(m[1].npcs["emma"], _full(), "state.npcs is untouched")
	assert_eq(m[0].get_record("emma"), _full(), "and a fresh read is too")


func test_mutating_a_returned_sub_collection_never_changes_state() -> void:
	var m := _make({"emma": _full()})
	m[0].get_last_outcome("emma")["id"] = "changed"
	m[0].get_concerns("emma")["puppy_overwhelmed"]["acknowledged"] = true
	m[0].get_concerns("emma").clear()
	assert_eq(m[1].npcs["emma"], _full())
	assert_eq(m[0].get_last_outcome("emma"), {"id": "overwhelmed", "tone": "stressful"})
	assert_eq(m[0].get_concerns("emma").size(), 1)


func test_later_changes_to_state_never_change_a_copy_already_returned() -> void:
	var m := _make({"emma": _full()})
	var rec: Dictionary = m[0].get_record("emma")
	var concerns: Dictionary = m[0].get_concerns("emma")
	m[1].npcs["emma"]["met"] = false
	m[1].npcs["emma"]["interactions"] = 50
	m[1].npcs["emma"]["tags"].append("later")
	m[1].npcs["emma"]["completed"].clear()
	m[1].npcs["emma"]["last_outcome"]["tone"] = "calm"
	m[1].npcs["emma"]["concerns"]["puppy_overwhelmed"]["status"] = "resolved"
	m[1].npcs["emma"]["familiarity"]["emma"] = "comfortable"
	assert_eq(rec, _full())
	assert_eq(concerns, {"puppy_overwhelmed": {"status": "open", "acknowledged": false}})


func test_a_record_stored_after_the_first_read_is_seen_by_the_next_read() -> void:
	var m := _make()
	assert_eq(m[0].has_met("emma"), false)
	m[1].npcs["emma"] = _full()
	assert_eq(m[0].has_met("emma"), true, "memory reads live state, not a cache")


# --- Bad ids ---

func test_bad_ids_return_defaults_and_record_an_error() -> void:
	for bad: String in ["", "Bad Id", "1abc", "Emma", "_emma", "emma!", "em-ma", "emma\n", " emma"]:
		var m := _make({"emma": _full()})
		assert_eq(m[0].get_record(bad), _defaults(), "id \"%s\"" % bad.c_escape())
		var errors: PackedStringArray = m[0].get_errors()
		assert_eq(errors.size(), 1, "one error for \"%s\"" % bad.c_escape())
		assert_true(errors[0].begins_with("npc '%s': id: " % bad), errors[0])
		assert_eq(m[1].npcs, {"emma": _full()}, "nothing stored")


func test_bad_id_error_message_form() -> void:
	var m: NpcMemory = _make()[0]
	m.has_met("")
	m.has_met("Bad Id")
	m.has_met("1abc")
	var errors: PackedStringArray = m.get_errors()
	assert_eq(errors.size(), 3)
	assert_eq(errors[0], "npc '': id: must not be empty")
	assert_true(errors[1].begins_with("npc 'Bad Id': id: "), errors[1])
	assert_true(errors[1].contains("^[a-z][a-z0-9_]*$"), errors[1])
	assert_true(errors[2].begins_with("npc '1abc': id: "), errors[2])


func test_every_read_defaults_on_a_bad_id() -> void:
	var m: NpcMemory = _make({"": _full(), "Bad Id": _full(), "1abc": _full()})[0]
	for bad: String in ["", "Bad Id", "1abc"]:
		assert_eq(m.has_met(bad), false)
		assert_eq(m.get_relationship(bad), "stranger")
		assert_eq(m.has_tag(bad, "met_player"), false)
		assert_eq(m.knows_puppy_name(bad), false)
		assert_eq(m.knows_player_name(bad), false)
		assert_eq(m.get_last_outcome(bad), {})
		assert_eq(m.get_concerns(bad), {})
		assert_eq(m.get_familiarity(bad, "emma"), "unfamiliar")
	assert_eq(m.get_errors().size(), 24, "each read recorded its own error")


func test_bad_subject_returns_unfamiliar_and_records_an_error() -> void:
	var m: NpcMemory = _make({"emma": _full()})[0]
	assert_eq(m.get_familiarity("emma", "Bad Subject"), "unfamiliar")
	assert_eq(m.get_familiarity("emma", ""), "unfamiliar")
	var errors: PackedStringArray = m.get_errors()
	assert_eq(errors.size(), 2)
	assert_true(errors[0].begins_with("npc 'emma': subject: "), errors[0])
	assert_eq(errors[1], "npc 'emma': subject: must not be empty")


func test_valid_ids_record_no_error() -> void:
	var m: NpcMemory = _make()[0]
	for ok: String in ["emma", "mrs_wilson", "a", "npc2", "a_1_b"]:
		m.get_record(ok)
	assert_eq(m.get_errors().size(), 0)


func test_get_errors_returns_a_copy() -> void:
	var m: NpcMemory = _make()[0]
	m.has_met("")
	var errors: PackedStringArray = m.get_errors()
	errors.append("junk")
	assert_eq(m.get_errors().size(), 1)


func test_is_valid_id() -> void:
	for ok: String in ["emma", "a", "a1", "a_b", "mrs_wilson2"]:
		assert_true(NpcMemory.is_valid_id(ok), ok)
	for bad: Variant in ["", "A", "1a", "_a", "a b", "a-b", "a\n", "é", 5, null, ["a"]]:
		assert_false(NpcMemory.is_valid_id(bad), str(bad))


# --- Injection ---

func test_injected_state_is_the_one_read() -> void:
	var a := _make({"emma": _full()})
	var b := _make()
	assert_eq(a[0].has_met("emma"), true)
	assert_eq(b[0].has_met("emma"), false)


func test_default_arguments_use_the_autoloads_without_changing_them() -> void:
	var saved: Dictionary = GameState.to_dict()
	var m: NpcMemory = NpcMemory.new()
	assert_eq(m.get_record("not_a_real_npc_t1"), _defaults())
	assert_eq(GameState.to_dict(), saved)
	assert_false(GameState.npcs.has("not_a_real_npc_t1"))


# --- T2: write path and record_met ---

## Connects a counter to `events.npc_event_recorded`. Each call is logged as
## {npc, tag, record}, where record is a snapshot of `state.npcs[npc]` at emit time (null when
## it was not readable yet).
func _watch(state: Node, events: Node) -> Array:
	var log: Array = []
	events.npc_event_recorded.connect(func(npc_id: String, tag: String) -> void:
		var seen: Variant = state.npcs[npc_id].duplicate(true) if state.npcs.has(npc_id) else null
		log.append({"npc": npc_id, "tag": tag, "record": seen}))
	return log


func test_record_met_first_call_stores_the_record_and_returns_true() -> void:
	var m := _make()
	assert_eq(m[0].record_met("emma"), true)
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["met"], true)
	assert_eq(rec["tags"], ["met_player"] as Array[String])
	assert_eq(rec["relationship"], "acquaintance")
	assert_eq(rec["interactions"], 0)
	assert_eq(rec["completed"], [] as Array[String])
	assert_eq(rec["last_outcome"], {})
	assert_eq(rec["concerns"], {})
	assert_eq(rec["familiarity"], {})
	assert_eq(m[0].has_met("emma"), true)
	assert_eq(m[0].get_errors().size(), 0)


func test_record_met_emits_met_player_once_after_the_record_is_readable() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_met("emma"))
	assert_eq(log.size(), 1)
	assert_eq(log[0]["npc"], "emma")
	assert_eq(log[0]["tag"], "met_player")
	assert_true(log[0]["record"] != null, "the record was already stored when the signal fired")
	assert_eq(log[0]["record"]["met"], true)
	assert_eq(log[0]["record"]["tags"], ["met_player"] as Array[String])
	assert_eq(log[0]["record"]["relationship"], "acquaintance")


func test_record_met_repeat_call_returns_false_changes_nothing_emits_nothing() -> void:
	var m := _make()
	m[0].record_met("emma")
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	assert_eq(m[0].record_met("emma"), false)
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	assert_eq(m[0].get_errors().size(), 0, "a repeat is a no-op, not an error")


func test_record_met_after_met_another_way_is_a_no_op() -> void:
	var stored := {"met": true, "interactions": 1, "completed": ["chat_1"],
			"relationship": "acquaintance", "tags": ["greeted"], "last_outcome": {},
			"concerns": {}, "familiarity": {}}
	var m := _make({"emma": stored.duplicate(true)})
	var log: Array = _watch(m[1], m[2])
	assert_eq(m[0].record_met("emma"), false)
	assert_eq(m[1].npcs, {"emma": stored})
	assert_eq(var_to_str(m[1].npcs["emma"]), var_to_str(stored))
	assert_eq(log.size(), 0)


func test_record_met_bad_id_writes_nothing_emits_nothing_and_names_the_field() -> void:
	var m := _make({"emma": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	for bad: String in ["", "Emma", "1emma", "emma\n", "a b"]:
		assert_eq(m[0].record_met(bad), false, bad)
	assert_eq(var_to_str(m[1].npcs), before, "state.npcs is byte-identical")
	assert_eq(log.size(), 0)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 5)
	assert_eq(errors[0], "npc '': id: must not be empty")
	assert_true(errors[1].begins_with("npc 'Emma': id: must match "), errors[1])


func test_record_met_never_touches_reserved_relationships() -> void:
	for relationship: String in ["friendly", "familiar"]:
		var stored := {"met": false, "relationship": relationship}
		var m := _make({"emma": stored})
		var log: Array = _watch(m[1], m[2])
		assert_eq(m[0].record_met("emma"), true, relationship)
		assert_eq(m[1].npcs["emma"]["relationship"], relationship)
		assert_eq(m[1].npcs["emma"]["met"], true)
		assert_eq(m[1].npcs["emma"]["tags"], ["met_player"] as Array[String])
		assert_eq(log.size(), 1)


func test_record_met_keeps_unknown_keys_and_other_fields() -> void:
	var m := _make({"emma": {"met": false, "future_field": {"a": [1, 2]},
			"familiarity": {"cooper": "met"}, "tags": ["greeted"]}})
	assert_true(m[0].record_met("emma"))
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["future_field"], {"a": [1, 2]})
	assert_eq(rec["familiarity"], {"cooper": "met"})
	assert_eq(rec["tags"], ["greeted", "met_player"] as Array[String])
	assert_eq(rec["interactions"], 0)


func test_record_met_with_met_player_tag_already_present_does_not_emit_it_again() -> void:
	var m := _make({"emma": {"met": false, "tags": ["met_player"]}})
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_met("emma"))
	assert_eq(m[1].npcs["emma"]["tags"], ["met_player"] as Array[String])
	assert_eq(m[1].npcs["emma"]["met"], true)
	assert_eq(log.size(), 0, "a tag already on the record is never emitted again")


func test_record_met_leaves_other_npcs_alone() -> void:
	var m := _make({"cooper": _full()})
	var before: String = var_to_str(m[1].npcs["cooper"])
	assert_true(m[0].record_met("emma"))
	assert_eq(var_to_str(m[1].npcs["cooper"]), before)
	assert_eq(m[1].npcs.size(), 2)


# --- T3: raise_familiarity ---

func test_raise_familiarity_absent_to_met() -> void:
	var m := _make()
	assert_eq(m[0].raise_familiarity("wilson", "emma", "met"), true)
	assert_eq(m[0].get_familiarity("wilson", "emma"), "met")
	assert_eq(m[1].npcs["wilson"]["familiarity"], {"emma": "met"})
	assert_eq(m[0].get_errors().size(), 0)


func test_raise_familiarity_creates_a_default_record_without_met() -> void:
	var m := _make()
	assert_true(m[0].raise_familiarity("wilson", "cooper", "met"))
	var expected: Dictionary = _defaults()
	expected["familiarity"] = {"cooper": "met"}
	assert_eq(m[1].npcs["wilson"], expected)
	assert_eq(m[0].has_met("wilson"), false)


func test_raise_familiarity_met_to_comfortable() -> void:
	var m := _make()
	assert_true(m[0].raise_familiarity("wilson", "emma", "met"))
	assert_true(m[0].raise_familiarity("wilson", "emma", "comfortable"))
	assert_eq(m[0].get_familiarity("wilson", "emma"), "comfortable")


func test_raise_familiarity_absent_straight_to_comfortable() -> void:
	var m := _make()
	assert_true(m[0].raise_familiarity("wilson", "emma", "comfortable"))
	assert_eq(m[0].get_familiarity("wilson", "emma"), "comfortable")


func test_raise_familiarity_equal_is_a_silent_no_op() -> void:
	for level: String in ["met", "comfortable"]:
		var m := _make({"wilson": {"familiarity": {"emma": level}, "future": 1}})
		var before: String = var_to_str(m[1].npcs)
		assert_eq(m[0].raise_familiarity("wilson", "emma", level), false, level)
		assert_eq(var_to_str(m[1].npcs), before, "state.npcs byte-identical for equal %s" % level)
		assert_eq(m[0].get_errors().size(), 0, "no error for the raise-only rule")


func test_raise_familiarity_lower_is_a_silent_no_op() -> void:
	var cases: Array = [["comfortable", "met"], ["comfortable", "unfamiliar"], ["met", "unfamiliar"]]
	for c: Array in cases:
		var m := _make({"wilson": {"familiarity": {"emma": c[0]}}})
		var before: String = var_to_str(m[1].npcs)
		assert_eq(m[0].raise_familiarity("wilson", "emma", c[1]), false, "%s -> %s" % c)
		assert_eq(var_to_str(m[1].npcs), before)
		assert_eq(m[0].get_familiarity("wilson", "emma"), c[0])
		assert_eq(m[0].get_errors().size(), 0)


func test_raise_familiarity_unfamiliar_for_an_absent_subject_is_equal_so_false() -> void:
	var m := _make()
	assert_eq(m[0].raise_familiarity("wilson", "emma", "unfamiliar"), false)
	assert_eq(m[1].npcs, {}, "no entry is created")
	var m2 := _make({"wilson": {"familiarity": {"cooper": "met"}}})
	var before: String = var_to_str(m2[1].npcs)
	assert_eq(m2[0].raise_familiarity("wilson", "emma", "unfamiliar"), false)
	assert_eq(var_to_str(m2[1].npcs), before)
	assert_eq(m2[0].get_errors().size(), 0)


func test_raise_familiarity_invalid_level_names_the_field_and_writes_nothing() -> void:
	var m := _make({"wilson": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	for bad: String in ["", "Met", "best_friends", "met ", "familiar", "friendly"]:
		assert_eq(m[0].raise_familiarity("wilson", "emma", bad), false, bad)
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 6)
	for e: String in errors:
		assert_true(e.begins_with("npc 'wilson': level: "), e)
	assert_true(errors[2].contains("best_friends"), errors[2])


func test_raise_familiarity_invalid_subject_names_the_field_and_writes_nothing() -> void:
	var m := _make({"wilson": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	for bad: String in ["Emma", "", "a b", "1emma", "emma\n", "_emma"]:
		assert_eq(m[0].raise_familiarity("wilson", bad, "comfortable"), false, bad.c_escape())
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 6)
	for e: String in errors:
		assert_true(e.begins_with("npc 'wilson': subject: "), e)
	assert_eq(errors[1], "npc 'wilson': subject: must not be empty")


func test_raise_familiarity_invalid_npc_id_names_the_field_and_writes_nothing() -> void:
	var m := _make({"wilson": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	for bad: String in ["", "Wilson", "1w", "w\n", "a b"]:
		assert_eq(m[0].raise_familiarity(bad, "emma", "met"), false, bad.c_escape())
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 5)
	assert_eq(errors[0], "npc '': id: must not be empty")
	assert_true(errors[1].begins_with("npc 'Wilson': id: must match "), errors[1])


func test_raise_familiarity_a_person_and_a_dog_keep_independent_levels() -> void:
	var m := _make()
	assert_true(m[0].raise_familiarity("wilson", "emma", "comfortable"))
	assert_true(m[0].raise_familiarity("wilson", "cooper", "met"))
	assert_eq(m[0].get_familiarity("wilson", "emma"), "comfortable")
	assert_eq(m[0].get_familiarity("wilson", "cooper"), "met")
	assert_true(m[0].raise_familiarity("wilson", "cooper", "comfortable"))
	assert_eq(m[0].get_familiarity("wilson", "emma"), "comfortable")
	assert_eq(m[1].npcs["wilson"]["familiarity"], {"emma": "comfortable", "cooper": "comfortable"})
	assert_false(m[0].raise_familiarity("wilson", "emma", "met"), "lower for one subject")
	assert_eq(m[0].get_familiarity("wilson", "cooper"), "comfortable")


func test_raise_familiarity_leaves_other_subjects_untouched() -> void:
	var m := _make({"wilson": {"familiarity": {"emma": "met", "cooper": "comfortable"}}})
	assert_true(m[0].raise_familiarity("wilson", "rex", "met"))
	assert_eq(m[1].npcs["wilson"]["familiarity"],
			{"emma": "met", "cooper": "comfortable", "rex": "met"})


func test_raise_familiarity_has_no_side_effects_and_emits_nothing() -> void:
	var stored: Dictionary = _full()
	var m := _make({"wilson": stored.duplicate(true)})
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].raise_familiarity("wilson", "cooper", "comfortable"))
	var expected: Dictionary = _full()
	expected["familiarity"] = {"emma": "met", "cooper": "comfortable"}
	assert_eq(m[1].npcs["wilson"], expected)
	var rec: Dictionary = m[1].npcs["wilson"]
	assert_eq(rec["met"], true)
	assert_eq(rec["relationship"], "acquaintance")
	assert_eq(rec["tags"], stored["tags"])
	assert_eq(rec["interactions"], 2)
	assert_eq(rec["completed"], stored["completed"])
	assert_eq(rec["last_outcome"], stored["last_outcome"])
	assert_eq(rec["concerns"], stored["concerns"])
	assert_eq(log.size(), 0, "no npc_event_recorded for familiarity")


func test_raise_familiarity_on_an_unmet_npc_does_not_set_met_or_relationship() -> void:
	var m := _make({"wilson": _defaults()})
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].raise_familiarity("wilson", "emma", "met"))
	assert_eq(m[0].has_met("wilson"), false)
	assert_eq(m[0].get_relationship("wilson"), "stranger")
	assert_eq(m[0].get_record("wilson")["tags"], [] as Array[String])
	assert_eq(m[0].get_record("wilson")["interactions"], 0)
	assert_eq(log.size(), 0)


func test_raise_familiarity_leaves_reserved_relationships_untouched() -> void:
	for relationship: String in ["friendly", "familiar"]:
		var m := _make({"wilson": {"met": true, "relationship": relationship}})
		assert_true(m[0].raise_familiarity("wilson", "emma", "comfortable"), relationship)
		assert_eq(m[1].npcs["wilson"]["relationship"], relationship)
		assert_eq(m[1].npcs["wilson"]["met"], true)


func test_raise_familiarity_keeps_unknown_keys() -> void:
	var m := _make({"wilson": {"future_field": {"a": [1, 2]}, "note": "keep", "score": 2.0}})
	assert_true(m[0].raise_familiarity("wilson", "emma", "met"))
	var rec: Dictionary = m[1].npcs["wilson"]
	assert_eq(rec["future_field"], {"a": [1, 2]})
	assert_eq(rec["note"], "keep")
	assert_eq(rec["score"], 2.0)
	assert_eq(rec["familiarity"], {"emma": "met"})


func test_raise_familiarity_leaves_other_npcs_alone() -> void:
	var m := _make({"cooper": _full()})
	var before: String = var_to_str(m[1].npcs["cooper"])
	assert_true(m[0].raise_familiarity("wilson", "emma", "met"))
	assert_eq(var_to_str(m[1].npcs["cooper"]), before)
	assert_eq(m[1].npcs.size(), 2)


func test_raise_familiarity_then_record_met_still_records_the_first_meeting() -> void:
	var m := _make()
	assert_true(m[0].raise_familiarity("wilson", "emma", "met"))
	assert_true(m[0].record_met("wilson"))
	assert_eq(m[1].npcs["wilson"]["familiarity"], {"emma": "met"})
	assert_true(m[0].raise_familiarity("wilson", "emma", "comfortable"))
	assert_eq(m[1].npcs["wilson"]["tags"], ["met_player"] as Array[String])
	assert_eq(m[1].npcs["wilson"]["relationship"], "acquaintance")


func test_raise_familiarity_in_helper_applies_the_rule_to_a_record_being_built() -> void:
	var record: Dictionary = NpcMemory.default_record()
	assert_eq(NpcMemory.raise_familiarity_in(record, "emma", "met"), true)
	assert_eq(NpcMemory.raise_familiarity_in(record, "emma", "met"), false)
	assert_eq(NpcMemory.raise_familiarity_in(record, "emma", "unfamiliar"), false)
	assert_eq(NpcMemory.raise_familiarity_in(record, "emma", "comfortable"), true)
	assert_eq(NpcMemory.raise_familiarity_in(record, "cooper", "unfamiliar"), false)
	assert_eq(record["familiarity"], {"emma": "comfortable"})
	var expected: Dictionary = NpcMemory.default_record()
	expected["familiarity"] = {"emma": "comfortable"}
	assert_eq(record, expected, "only familiarity changed")


# --- T4: record_interaction ---

func _ix(extra: Dictionary = {}) -> Dictionary:
	var d := {"event_id": "chat_1", "outcome": "chatted", "tone": "positive"}
	d.merge(extra, true)
	return d


## Calls record_interaction with a bad `interaction` and checks: false, state.npcs byte-identical,
## no signal, exactly one new error that mentions `field`.
func _assert_rejected(interaction: Dictionary, field: String, label: String) -> void:
	var m := _make({"emma": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	assert_eq(m[0].record_interaction("emma", interaction), false, label)
	assert_eq(var_to_str(m[1].npcs), before, label + ": state.npcs is byte-identical")
	assert_eq(log.size(), 0, label + ": nothing emitted")
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 1, label + ": one error")
	if errors.size() == 1:
		assert_true(errors[0].begins_with("npc 'emma': %s: " % field), label + ": " + errors[0])


func test_record_interaction_rejects_an_unknown_key_naming_it() -> void:
	_assert_rejected(_ix({"mood": "happy"}), "mood", "unknown key")
	_assert_rejected(_ix({"Tags": []}), "Tags", "wrong-case key")


func test_record_interaction_rejects_a_missing_empty_or_non_string_event_id() -> void:
	var missing := _ix()
	missing.erase("event_id")
	_assert_rejected(missing, "event_id", "missing event_id")
	_assert_rejected(_ix({"event_id": ""}), "event_id", "empty event_id")
	_assert_rejected(_ix({"event_id": 5}), "event_id", "int event_id")
	_assert_rejected(_ix({"event_id": null}), "event_id", "null event_id")
	_assert_rejected(_ix({"event_id": ["a"]}), "event_id", "array event_id")


func test_record_interaction_rejects_a_missing_empty_or_non_string_outcome() -> void:
	var missing := _ix()
	missing.erase("outcome")
	_assert_rejected(missing, "outcome", "missing outcome")
	_assert_rejected(_ix({"outcome": ""}), "outcome", "empty outcome")
	_assert_rejected(_ix({"outcome": 5}), "outcome", "int outcome")
	_assert_rejected(_ix({"outcome": null}), "outcome", "null outcome")


func test_record_interaction_rejects_a_bad_tone() -> void:
	var missing := _ix()
	missing.erase("tone")
	_assert_rejected(missing, "tone", "missing tone")
	_assert_rejected(_ix({"tone": ""}), "tone", "empty tone")
	_assert_rejected(_ix({"tone": "happy"}), "tone", "unknown tone")
	_assert_rejected(_ix({"tone": "Calm"}), "tone", "wrong-case tone")
	_assert_rejected(_ix({"tone": "STRESSFUL"}), "tone", "upper-case tone")
	_assert_rejected(_ix({"tone": 1}), "tone", "int tone")
	_assert_rejected(_ix({"tone": null}), "tone", "null tone")


func test_record_interaction_rejects_bad_tags() -> void:
	_assert_rejected(_ix({"tags": "greeted"}), "tags", "string tags")
	_assert_rejected(_ix({"tags": {"greeted": true}}), "tags", "dictionary tags")
	_assert_rejected(_ix({"tags": null}), "tags", "null tags")
	_assert_rejected(_ix({"tags": ["greeted", 5]}), "tags", "non-string item")
	_assert_rejected(_ix({"tags": ["greeted", null]}), "tags", "null item")
	_assert_rejected(_ix({"tags": ["Bad Tag"]}), "tags", "Bad Tag")
	_assert_rejected(_ix({"tags": ["greeted", "Greeted"]}), "tags", "upper-case tag")
	_assert_rejected(_ix({"tags": [""]}), "tags", "empty tag")
	_assert_rejected(_ix({"tags": ["1abc"]}), "tags", "leading digit tag")
	_assert_rejected(_ix({"tags": ["ok\n"]}), "tags", "trailing newline tag")


func test_record_interaction_rejects_bad_familiarity() -> void:
	_assert_rejected(_ix({"familiarity": "met"}), "familiarity", "string familiarity")
	_assert_rejected(_ix({"familiarity": ["emma"]}), "familiarity", "array familiarity")
	_assert_rejected(_ix({"familiarity": null}), "familiarity", "null familiarity")
	_assert_rejected(_ix({"familiarity": {"Emma": "met"}}), "familiarity", "bad subject")
	_assert_rejected(_ix({"familiarity": {"": "met"}}), "familiarity", "empty subject")
	_assert_rejected(_ix({"familiarity": {5: "met"}}), "familiarity", "non-string subject")
	_assert_rejected(_ix({"familiarity": {"emma": "best_friends"}}), "familiarity", "bad level")
	_assert_rejected(_ix({"familiarity": {"emma": "Met"}}), "familiarity", "wrong-case level")
	_assert_rejected(_ix({"familiarity": {"emma": 2}}), "familiarity", "int level")
	_assert_rejected(_ix({"familiarity": {"cooper": "met", "emma": "bogus"}}), "familiarity",
			"one bad entry rejects the whole call")


func test_record_interaction_rejects_a_malformed_concern() -> void:
	_assert_rejected(_ix({"concern": null}), "concern", "null concern")
	_assert_rejected(_ix({"concern": 5}), "concern", "int concern")
	_assert_rejected(_ix({"concern": "Bad Id"}), "concern", "Bad Id")
	_assert_rejected(_ix({"concern": []}), "concern", "array concern")
	_assert_rejected(_ix({"concern": {}}), "concern", "dictionary concern")
	_assert_rejected(_ix({"concern": true}), "concern", "bool concern")
	_assert_rejected(_ix({"concern": " "}), "concern", "blank concern")
	_assert_rejected(_ix({"concern": "ok\n"}), "concern", "trailing newline concern")


func test_record_interaction_omitted_or_empty_concern_is_valid() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix()), "omitted")
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "chat_2", "concern": ""})), "empty")
	assert_eq(m[0].get_errors().size(), 0)
	assert_eq(m[1].npcs["emma"]["interactions"], 2)


func test_record_interaction_a_well_shaped_concern_passes_validation() -> void:
	# T4 validates the shape only. What a concern does (and when it is refused) is T5.
	var m := _make()
	var ok: bool = m[0].record_interaction("emma", _ix({
			"tone": "stressful", "concern": "puppy_overwhelmed"}))
	assert_true(ok)
	assert_eq(m[0].get_errors().size(), 0)


func test_record_interaction_rejects_an_invalid_npc_id() -> void:
	var m := _make({"emma": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	for bad: String in ["", "Emma", "1emma", "emma\n", "a b"]:
		assert_eq(m[0].record_interaction(bad, _ix()), false, bad)
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 5)
	assert_eq(errors[0], "npc '': id: must not be empty")
	assert_true(errors[1].begins_with("npc 'Emma': id: must match "), errors[1])


func test_record_interaction_rejection_on_an_unknown_npc_creates_no_record() -> void:
	var m := _make()
	assert_false(m[0].record_interaction("emma", _ix({"tone": "bogus"})))
	assert_eq(m[1].npcs, {})


func test_record_interaction_first_time_npc() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_eq(m[0].record_interaction("emma", _ix({"tags": ["greeted", "chatted_about_weather"]})),
			true)
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["met"], true)
	assert_eq(rec["interactions"], 1)
	assert_eq(rec["completed"], ["chat_1"] as Array[String])
	assert_eq(rec["relationship"], "acquaintance")
	assert_eq(rec["tags"], ["met_player", "greeted", "chatted_about_weather"] as Array[String])
	assert_eq(rec["last_outcome"], {"id": "chatted", "tone": "positive"})
	assert_eq(rec["concerns"], {})
	assert_eq(rec["familiarity"], {})
	assert_eq(m[0].get_errors().size(), 0)
	assert_eq(log.size(), 3)
	assert_eq(log[0]["tag"], "met_player")
	assert_eq(log[1]["tag"], "greeted")
	assert_eq(log[2]["tag"], "chatted_about_weather")


func test_record_interaction_signals_fire_after_the_record_is_stored() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	m[0].record_interaction("emma", _ix({"tags": ["greeted"]}))
	assert_eq(log.size(), 2)
	for entry: Dictionary in log:
		assert_eq(entry["npc"], "emma")
		assert_true(entry["record"] != null, "stored before the signal")
		assert_eq(entry["record"]["completed"], ["chat_1"] as Array[String])
		assert_eq(entry["record"]["tags"], ["met_player", "greeted"] as Array[String])
		assert_eq(entry["record"]["interactions"], 1)


func test_record_interaction_met_player_goes_first_even_when_listed_later() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({"tags": ["greeted", "met_player"]})))
	assert_eq(m[1].npcs["emma"]["tags"], ["met_player", "greeted"] as Array[String])
	assert_eq(log.size(), 2)
	assert_eq(log[0]["tag"], "met_player")
	assert_eq(log[1]["tag"], "greeted")


func test_record_interaction_without_tags_on_a_first_meeting_adds_only_met_player() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix()))
	assert_eq(m[1].npcs["emma"]["tags"], ["met_player"] as Array[String])
	assert_eq(log.size(), 1)


func test_record_interaction_repeat_npc_with_a_second_event() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix({"tags": ["greeted"]})))
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({
			"event_id": "chat_2", "outcome": "waved", "tone": "calm", "tags": ["waved_back"]})))
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["interactions"], 2)
	assert_eq(rec["completed"], ["chat_1", "chat_2"] as Array[String])
	assert_eq(rec["tags"], ["met_player", "greeted", "waved_back"] as Array[String])
	assert_eq(rec["last_outcome"], {"id": "waved", "tone": "calm"})
	assert_eq(log.size(), 1, "no second met_player")
	assert_eq(log[0]["tag"], "waved_back")


func test_record_interaction_replay_changes_nothing_and_does_not_raise_familiarity() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix({"tags": ["greeted"]})))
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	var replay := _ix({"outcome": "different", "tone": "stressful", "tags": ["brand_new"],
			"familiarity": {"cooper": "comfortable"}})
	assert_eq(m[0].record_interaction("emma", replay), false)
	assert_eq(var_to_str(m[1].npcs), before, "no count, no tag, no outcome, no familiarity")
	assert_eq(m[1].npcs["emma"]["interactions"], 1)
	assert_eq(m[1].npcs["emma"]["familiarity"], {})
	assert_eq(log.size(), 0)
	assert_eq(m[0].get_errors().size(), 0, "a replay is not an error")


func test_record_interaction_event_id_seen_by_stored_completed_is_a_replay() -> void:
	var m := _make({"emma": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	assert_eq(m[0].record_interaction("emma", _ix({"event_id": "emma_cooper",
			"familiarity": {"cooper": "comfortable"}})), false)
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)


func test_record_interaction_same_event_id_for_another_npc_is_new() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix()))
	assert_true(m[0].record_interaction("wilson", _ix()))
	assert_eq(m[1].npcs["wilson"]["interactions"], 1)


func test_record_interaction_calm_decline_with_only_the_boundary_tag() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({
			"outcome": "declined", "tone": "calm", "tags": ["greeting_declined_politely"]})))
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["relationship"], "acquaintance")
	assert_eq(rec["concerns"], {}, "a tag opens nothing")
	assert_eq(rec["tags"], ["met_player", "greeting_declined_politely"] as Array[String])
	assert_eq(rec["last_outcome"], {"id": "declined", "tone": "calm"})
	assert_eq(log.size(), 2)
	# Again on an NPC already acquainted: still acquaintance, still no concern.
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "chat_2", "outcome": "declined",
			"tone": "calm", "tags": ["greeting_declined_politely"]})))
	assert_eq(m[1].npcs["emma"]["relationship"], "acquaintance")
	assert_eq(m[1].npcs["emma"]["concerns"], {})
	assert_eq(log.size(), 2, "the boundary tag is already stored: no second signal")


func test_record_interaction_duplicate_tag_in_one_call_is_stored_and_emitted_once() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({"tags": ["greeted", "greeted", "waved"]})))
	assert_eq(m[1].npcs["emma"]["tags"], ["met_player", "greeted", "waved"] as Array[String])
	var emitted: Array = []
	for entry: Dictionary in log:
		emitted.append(entry["tag"])
	assert_eq(emitted, ["met_player", "greeted", "waved"])


func test_record_interaction_a_tag_already_stored_is_not_emitted_again() -> void:
	var m := _make({"emma": _full()})
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({
			"tags": ["learned_puppy_name", "fresh_tag", "met_player", "puppy_became_overwhelmed"]})))
	assert_eq(m[1].npcs["emma"]["tags"], ["met_player", "learned_puppy_name",
			"puppy_became_overwhelmed", "fresh_tag"] as Array[String])
	assert_eq(log.size(), 1)
	assert_eq(log[0]["tag"], "fresh_tag")


func test_record_interaction_met_npc_without_the_met_player_tag_does_not_gain_it() -> void:
	var stored := {"met": true, "interactions": 1, "completed": ["old"],
			"relationship": "acquaintance", "tags": ["greeted"], "last_outcome": {},
			"concerns": {}, "familiarity": {}}
	var m := _make({"emma": stored})
	assert_true(m[0].record_interaction("emma", _ix()))
	assert_eq(m[1].npcs["emma"]["tags"], ["greeted"] as Array[String])


func test_record_interaction_keeps_reserved_relationships() -> void:
	for relationship: String in ["familiar", "friendly"]:
		var rec := _full()
		rec["relationship"] = relationship
		var m := _make({"emma": rec})
		assert_true(m[0].record_interaction("emma", _ix({"event_id": "new_one", "tone": "stressful"})))
		assert_eq(m[1].npcs["emma"]["relationship"], relationship)
		assert_true(m[0].record_interaction("emma", _ix({"event_id": "new_two", "tone": "calm"})))
		assert_eq(m[1].npcs["emma"]["relationship"], relationship)


func test_record_interaction_moves_a_met_stranger_to_acquaintance() -> void:
	var rec := _full()
	rec["relationship"] = "stranger"
	var m := _make({"emma": rec})
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "new_one"})))
	assert_eq(m[1].npcs["emma"]["relationship"], "acquaintance")


func test_record_interaction_a_stressful_interaction_never_lowers_the_relationship() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix({"tone": "stressful"})))
	assert_eq(m[1].npcs["emma"]["relationship"], "acquaintance")
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "chat_2", "tone": "stressful"})))
	assert_eq(m[1].npcs["emma"]["relationship"], "acquaintance")


func test_record_interaction_familiarity_raise_equal_and_lower() -> void:
	var rec := _full()
	rec["familiarity"] = {"emma": "met", "cooper": "comfortable"}
	var m := _make({"wilson": rec})
	assert_true(m[0].record_interaction("wilson", _ix({"familiarity": {
			"emma": "comfortable",      # raise
			"cooper": "met",            # lower: no-op
			"rex": "unfamiliar",        # equal to absent: no-op, creates nothing
			"bella": "met"}})))         # new subject
	assert_eq(m[1].npcs["wilson"]["familiarity"],
			{"emma": "comfortable", "cooper": "comfortable", "bella": "met"})
	assert_true(m[0].record_interaction("wilson", _ix({"event_id": "chat_9",
			"familiarity": {"emma": "comfortable", "cooper": "comfortable"}})))
	assert_eq(m[1].npcs["wilson"]["familiarity"],
			{"emma": "comfortable", "cooper": "comfortable", "bella": "met"})
	assert_eq(m[0].get_errors().size(), 0, "equal or lower is a no-op, not an error")


func test_record_interaction_preserves_unknown_record_keys() -> void:
	var rec := _full()
	rec["future_field"] = {"a": [1, 2]}
	rec["note"] = "keep"
	var m := _make({"emma": rec})
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "new_one"})))
	var stored: Dictionary = m[1].npcs["emma"]
	assert_eq(stored["future_field"], {"a": [1, 2]})
	assert_eq(stored["note"], "keep")
	assert_eq(stored["interactions"], 3)


func test_record_interaction_normalizes_a_json_style_record() -> void:
	var m := _make({"emma": {"met": true, "interactions": 2.0, "completed": ["a"],
			"relationship": "acquaintance", "tags": ["met_player"]}})
	assert_true(m[0].record_interaction("emma", _ix()))
	var stored: Dictionary = m[1].npcs["emma"]
	assert_eq(stored["interactions"], 3)
	assert_eq(typeof(stored["interactions"]), TYPE_INT)
	assert_eq(stored["completed"], ["a", "chat_1"] as Array[String])


func test_record_interaction_leaves_other_npcs_alone() -> void:
	var m := _make({"cooper": _full()})
	var before: String = var_to_str(m[1].npcs["cooper"])
	assert_true(m[0].record_interaction("wilson", _ix()))
	assert_eq(var_to_str(m[1].npcs["cooper"]), before)


func test_record_interaction_does_not_mutate_the_caller_dictionary() -> void:
	var m := _make()
	var tags: Array = ["greeted"]
	var familiarity := {"emma": "met"}
	var interaction := _ix({"tags": tags, "familiarity": familiarity})
	var before: String = var_to_str(interaction)
	assert_true(m[0].record_interaction("wilson", interaction))
	assert_eq(var_to_str(interaction), before)
	m[1].npcs["wilson"]["tags"].append("later")
	m[1].npcs["wilson"]["familiarity"]["emma"] = "comfortable"
	assert_eq(tags, ["greeted"])
	assert_eq(familiarity, {"emma": "met"})


func test_record_met_after_record_interaction_returns_false() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix()))
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	assert_eq(m[0].record_met("emma"), false)
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)


# --- T5: concerns, boundary rules, acknowledge ---

const OPEN := {"status": "open", "acknowledged": false}
const RESOLVED := {"status": "resolved", "acknowledged": false}


## A stressful interaction that files `concern` (default "puppy_overwhelmed").
func _stress(event_id: String, concern: String = "puppy_overwhelmed") -> Dictionary:
	return _ix({"event_id": event_id, "tone": "stressful", "outcome": "overwhelmed",
			"concern": concern})


func test_constants_t5() -> void:
	assert_eq(NpcMemory.BOUNDARY_TAGS,
			["greeting_declined_politely", "requested_more_space"] as Array[String])


func test_concern_stressful_with_a_concern_opens_it() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _stress("e1")))
	assert_eq(m[1].npcs["emma"]["concerns"], {"puppy_overwhelmed": OPEN})
	assert_eq(m[0].get_concerns("emma"), {"puppy_overwhelmed": OPEN})
	assert_eq(m[1].npcs["emma"]["relationship"], "acquaintance")
	assert_eq(m[1].npcs["emma"]["last_outcome"], {"id": "overwhelmed", "tone": "stressful"})
	assert_eq(m[0].get_errors().size(), 0)
	assert_eq(log.size(), 1, "only met_player: a concern is not a tag")


func test_concern_reopen_after_resolve_resets_to_open_unacknowledged() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _stress("e1")))
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"})))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], RESOLVED)
	assert_true(m[0].record_interaction("emma", _stress("e3")))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], OPEN)


func test_concern_reopen_after_resolved_and_acknowledged_resets() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "positive"}))
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"],
			{"status": "resolved", "acknowledged": true})
	assert_true(m[0].record_interaction("emma", _stress("e3")))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], OPEN)


func test_concern_reopen_while_open_and_acknowledged_resets_acknowledged() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_true(m[0].record_interaction("emma", _stress("e2")))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], OPEN)


func test_concern_calm_resolves_every_open_concern() -> void:
	var m := _make({"emma": _full()})
	m[1].npcs["emma"]["concerns"]["second_worry"] = OPEN.duplicate()
	assert_true(m[0].record_interaction("emma", _ix({"tone": "calm"})))
	assert_eq(m[0].get_concerns("emma"),
			{"puppy_overwhelmed": RESOLVED, "second_worry": RESOLVED})


func test_concern_positive_resolves_every_open_concern() -> void:
	var m := _make({"emma": _full()})
	m[1].npcs["emma"]["concerns"]["second_worry"] = OPEN.duplicate()
	assert_true(m[0].record_interaction("emma", _ix({"tone": "positive"})))
	assert_eq(m[0].get_concerns("emma"),
			{"puppy_overwhelmed": RESOLVED, "second_worry": RESOLVED})


func test_concern_open_and_acknowledged_resolves_unacknowledged() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	m[0].acknowledge("emma", "puppy_overwhelmed")
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"})))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], RESOLVED,
			"a new recovery line is due")


func test_concern_already_resolved_ones_stay_exactly_as_they_are() -> void:
	var m := _make({"emma": _full()})
	m[1].npcs["emma"]["concerns"] = {
		"old_acked": {"status": "resolved", "acknowledged": true},
		"old_unacked": {"status": "resolved", "acknowledged": false},
		"live": {"status": "open", "acknowledged": true},
	}
	assert_true(m[0].record_interaction("emma", _ix({"tone": "calm"})))
	assert_eq(m[0].get_concerns("emma"), {
		"old_acked": {"status": "resolved", "acknowledged": true},
		"old_unacked": RESOLVED,
		"live": RESOLVED,
	})


func test_concern_stressful_without_a_concern_resolves_nothing() -> void:
	var m := _make({"emma": _full()})
	m[1].npcs["emma"]["concerns"]["done_one"] = {"status": "resolved", "acknowledged": true}
	assert_true(m[0].record_interaction("emma", _ix({"tone": "stressful", "outcome": "spooked"})))
	assert_eq(m[0].get_concerns("emma"), {
		"puppy_overwhelmed": OPEN,
		"done_one": {"status": "resolved", "acknowledged": true},
	})
	assert_eq(m[1].npcs["emma"]["last_outcome"], {"id": "spooked", "tone": "stressful"})
	assert_eq(m[1].npcs["emma"]["interactions"], 3)
	# An explicit empty concern behaves the same.
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "x2", "tone": "stressful",
			"concern": ""})))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], OPEN)


func test_concern_rejected_with_tone_calm_or_positive() -> void:
	_assert_rejected(_ix({"tone": "calm", "concern": "puppy_overwhelmed"}), "concern",
			"concern with calm")
	_assert_rejected(_ix({"tone": "positive", "concern": "puppy_overwhelmed"}), "concern",
			"concern with positive")


func test_concern_rejected_when_the_id_is_a_boundary_tag() -> void:
	for tag: String in NpcMemory.BOUNDARY_TAGS:
		_assert_rejected(_ix({"tone": "stressful", "concern": tag}), "concern",
				"boundary concern " + tag)
	# Naming the rule.
	var m := _make()
	assert_false(m[0].record_interaction("emma", _ix({"tone": "stressful",
			"concern": "requested_more_space"})))
	assert_true(m[0].get_errors()[0].contains("boundary"), m[0].get_errors()[0])
	assert_eq(m[1].npcs, {}, "nothing created")


func test_concern_tone_rule_error_names_the_rule() -> void:
	var m := _make()
	assert_false(m[0].record_interaction("emma", _ix({"tone": "calm",
			"concern": "puppy_overwhelmed"})))
	assert_true(m[0].get_errors()[0].contains("stressful"), m[0].get_errors()[0])


func test_concern_rejection_leaves_existing_concerns_alone() -> void:
	var m := _make({"emma": _full()})
	var before: String = var_to_str(m[1].npcs)
	assert_false(m[0].record_interaction("emma", _ix({"tone": "calm",
			"concern": "other_worry"})))
	assert_eq(var_to_str(m[1].npcs), before, "the open concern was not resolved either")


func test_concern_boundary_tag_alone_with_calm_opens_nothing_and_keeps_relationship() -> void:
	for start: String in ["acquaintance", "friendly"]:
		var seed := _full()
		seed["relationship"] = start
		seed["concerns"] = {}
		var m := _make({"emma": seed})
		for tag: String in NpcMemory.BOUNDARY_TAGS:
			assert_true(m[0].record_interaction("emma", _ix({"event_id": "d_" + tag,
					"tone": "calm", "outcome": "declined", "tags": [tag]})), tag)
		assert_eq(m[0].get_concerns("emma"), {})
		assert_eq(m[0].get_relationship("emma"), start, "never lowered")
		assert_true(m[0].has_tag("emma", "greeting_declined_politely"))
		assert_true(m[0].has_tag("emma", "requested_more_space"))
		assert_eq(m[0].get_errors().size(), 0)


func test_concern_boundary_tag_with_stressful_and_no_concern_opens_nothing() -> void:
	for start: String in ["stranger", "acquaintance", "friendly"]:
		var seed := _full()
		seed["relationship"] = start
		seed["concerns"] = {}
		var m := _make({"emma": seed})
		assert_true(m[0].record_interaction("emma", _ix({"tone": "stressful",
				"outcome": "wanted_space", "tags": ["requested_more_space"]})), start)
		assert_eq(m[0].get_concerns("emma"), {}, start)
		var expected: String = "acquaintance" if start == "stranger" else start
		assert_eq(m[0].get_relationship("emma"), expected, start)


func test_concern_mixed_case_stores_the_open_concern_and_both_tags() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({
			"tone": "stressful", "outcome": "overwhelmed", "concern": "puppy_overwhelmed",
			"tags": ["puppy_became_overwhelmed", "requested_more_space"]})))
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["concerns"], {"puppy_overwhelmed": OPEN})
	assert_eq(rec["tags"], ["met_player", "puppy_became_overwhelmed", "requested_more_space"]
			as Array[String])
	assert_eq(rec["relationship"], "acquaintance")
	assert_eq(m[0].get_errors().size(), 0)
	assert_eq(log.size(), 3)
	assert_eq(log[0]["tag"], "met_player")
	assert_eq(log[1]["tag"], "puppy_became_overwhelmed")
	assert_eq(log[2]["tag"], "requested_more_space")
	for entry: Dictionary in log:
		assert_eq(entry["record"]["concerns"], {"puppy_overwhelmed": OPEN},
				"concern is stored before any signal")


func test_concern_mixed_case_on_a_met_npc_emits_exactly_the_two_tags_in_order() -> void:
	var seed := _full()
	seed["concerns"] = {}
	seed["tags"] = ["met_player"]
	var m := _make({"emma": seed})
	var log: Array = _watch(m[1], m[2])
	assert_true(m[0].record_interaction("emma", _ix({
			"tone": "stressful", "concern": "puppy_overwhelmed",
			"tags": ["puppy_became_overwhelmed", "requested_more_space"]})))
	assert_eq(log.size(), 2)
	assert_eq(log[0]["tag"], "puppy_became_overwhelmed")
	assert_eq(log[1]["tag"], "requested_more_space")
	assert_eq(m[0].get_concerns("emma"), {"puppy_overwhelmed": OPEN})
	assert_eq(m[0].get_relationship("emma"), "acquaintance")


func test_concern_a_replayed_event_changes_no_concern() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"})))
	var before: String = var_to_str(m[1].npcs)
	assert_false(m[0].record_interaction("emma", _stress("e1")), "replay")
	assert_false(m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"})))
	assert_eq(var_to_str(m[1].npcs), before)


func test_concern_does_not_touch_other_npcs() -> void:
	var m := _make({"wilson": _full()})
	m[0].record_interaction("emma", _stress("e1"))
	assert_eq(m[0].get_concerns("wilson"), {"puppy_overwhelmed": OPEN})
	m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"}))
	assert_eq(m[0].get_concerns("wilson"), {"puppy_overwhelmed": OPEN}, "wilson's is still open")


# --- acknowledge ---

func test_acknowledge_an_open_concern() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	m[0].record_interaction("emma", _stress("e1"))
	var log_size: int = log.size()
	var before: Dictionary = m[1].npcs["emma"].duplicate(true)
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	var rec: Dictionary = m[1].npcs["emma"]
	assert_eq(rec["concerns"], {"puppy_overwhelmed": {"status": "open", "acknowledged": true}})
	for key: String in ["met", "relationship", "tags", "interactions", "completed",
			"last_outcome", "familiarity"]:
		assert_eq(rec[key], before[key], key)
	assert_eq(log.size(), log_size, "no signal")
	assert_eq(m[0].get_errors().size(), 0)


func test_acknowledge_a_resolved_concern_keeps_the_status() -> void:
	var m := _make()
	var log: Array = _watch(m[1], m[2])
	m[0].record_interaction("emma", _stress("e1"))
	m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"}))
	var log_size: int = log.size()
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(m[1].npcs["emma"]["concerns"],
			{"puppy_overwhelmed": {"status": "resolved", "acknowledged": true}})
	assert_eq(log.size(), log_size)
	assert_eq(m[1].npcs["emma"]["interactions"], 2)
	assert_eq(m[1].npcs["emma"]["last_outcome"], {"id": "chatted", "tone": "calm"})


func test_acknowledge_twice_returns_false_with_an_error_and_changes_nothing() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	var before: String = var_to_str(m[1].npcs)
	assert_false(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(var_to_str(m[1].npcs), before)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 1)
	assert_true(errors[0].begins_with("npc 'emma': concern: "), errors[0])
	assert_true(errors[0].contains("already acknowledged"), errors[0])


func test_acknowledge_an_unknown_concern_returns_false_with_an_error() -> void:
	var m := _make({"emma": _full()})
	var before: String = var_to_str(m[1].npcs)
	assert_false(m[0].acknowledge("emma", "no_such_concern"))
	assert_eq(var_to_str(m[1].npcs), before)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 1)
	assert_true(errors[0].begins_with("npc 'emma': concern: "), errors[0])
	assert_true(errors[0].contains("unknown"), errors[0])


func test_acknowledge_an_unknown_npc_is_false_and_creates_no_entry() -> void:
	var m := _make()
	assert_false(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(m[1].npcs, {}, "no entry created")
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 1)
	assert_true(errors[0].begins_with("npc 'emma': concern: "), errors[0])


func test_acknowledge_invalid_ids_are_rejected() -> void:
	var m := _make({"emma": _full()})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	assert_false(m[0].acknowledge("Emma", "puppy_overwhelmed"))
	assert_false(m[0].acknowledge("", "puppy_overwhelmed"))
	assert_false(m[0].acknowledge("emma", "Puppy Overwhelmed"))
	assert_false(m[0].acknowledge("emma", ""))
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 4)
	assert_true(errors[0].begins_with("npc 'Emma': id: "), errors[0])
	assert_true(errors[2].begins_with("npc 'emma': concern: "), errors[2])
	assert_true(errors[3].begins_with("npc 'emma': concern: "), errors[3])


func test_acknowledge_keeps_unknown_keys_and_other_npcs() -> void:
	var seed := _full()
	seed["future_key"] = {"x": 1}
	var m := _make({"emma": seed, "wilson": _full()})
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(m[1].npcs["emma"]["future_key"], {"x": 1})
	assert_eq(m[1].npcs["wilson"], _full())


func test_two_concerns_resolve_together_and_acknowledge_one_at_a_time() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1", "puppy_overwhelmed"))
	m[0].record_interaction("emma", _stress("e2", "puppy_scared_of_dog"))
	assert_eq(m[0].get_concerns("emma"),
			{"puppy_overwhelmed": OPEN, "puppy_scared_of_dog": OPEN})
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"],
			{"status": "open", "acknowledged": true})
	assert_eq(m[0].get_concerns("emma")["puppy_scared_of_dog"], OPEN)
	# Calm resolves both; the acknowledged one comes back unacknowledged.
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e3", "tone": "calm"})))
	assert_eq(m[0].get_concerns("emma"),
			{"puppy_overwhelmed": RESOLVED, "puppy_scared_of_dog": RESOLVED})
	assert_true(m[0].acknowledge("emma", "puppy_scared_of_dog"))
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], RESOLVED)
	assert_eq(m[0].get_concerns("emma")["puppy_scared_of_dog"],
			{"status": "resolved", "acknowledged": true})
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_false(m[0].acknowledge("emma", "puppy_overwhelmed"))


func test_a_new_stressful_concern_leaves_the_other_concerns_state_alone() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1", "puppy_overwhelmed"))
	m[0].acknowledge("emma", "puppy_overwhelmed")
	m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "calm"}))
	m[0].acknowledge("emma", "puppy_overwhelmed")
	# puppy_overwhelmed is resolved + acknowledged. A different concern opens.
	assert_true(m[0].record_interaction("emma", _stress("e3", "puppy_scared_of_dog")))
	assert_eq(m[0].get_concerns("emma"), {
		"puppy_overwhelmed": {"status": "resolved", "acknowledged": true},
		"puppy_scared_of_dog": OPEN,
	})
	# And a third while the second is open and acknowledged.
	m[0].acknowledge("emma", "puppy_scared_of_dog")
	assert_true(m[0].record_interaction("emma", _stress("e4", "puppy_hid")))
	assert_eq(m[0].get_concerns("emma")["puppy_scared_of_dog"],
			{"status": "open", "acknowledged": true})
	assert_eq(m[0].get_concerns("emma")["puppy_hid"], OPEN)
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"],
			{"status": "resolved", "acknowledged": true})


# --- T6: select_variant ---

func _variant(m: Array, id: String = "emma") -> Dictionary:
	return m[0].select_variant(id)


func test_variants_constants() -> void:
	assert_eq(NpcMemory.VARIANTS, ["concern_open", "concern_resolved", "outcome", "met",
			"first_meeting"] as Array[String])
	assert_eq(NpcMemory.VARIANT_CONCERN_OPEN, "concern_open")
	assert_eq(NpcMemory.VARIANT_CONCERN_RESOLVED, "concern_resolved")
	assert_eq(NpcMemory.VARIANT_OUTCOME, "outcome")
	assert_eq(NpcMemory.VARIANT_MET, "met")
	assert_eq(NpcMemory.VARIANT_FIRST_MEETING, "first_meeting")


func test_variant_first_meeting_for_an_unknown_npc() -> void:
	var m := _make()
	assert_eq(_variant(m), {"variant": "first_meeting"})
	assert_eq(m[1].npcs, {}, "a read creates nothing")
	assert_eq(m[0].get_errors().size(), 0)


func test_variant_first_meeting_for_a_stored_record_that_never_met() -> void:
	var m := _make({"emma": {"met": false}})
	assert_eq(_variant(m), {"variant": "first_meeting"})


func test_variant_met_for_a_met_record_without_an_outcome() -> void:
	var m := _make({"emma": {"met": true, "relationship": "acquaintance"}})
	assert_eq(_variant(m), {"variant": "met"})


func test_variant_met_after_record_met_only() -> void:
	var m := _make()
	assert_true(m[0].record_met("emma"))
	assert_eq(_variant(m), {"variant": "met"})


func test_variant_met_when_last_outcome_has_an_unknown_tone_or_is_empty() -> void:
	var m := _make({
		"emma": {"met": true, "last_outcome": {"id": "chatted", "tone": "ecstatic"}},
		"bo": {"met": true, "last_outcome": {}},
	})
	assert_eq(_variant(m), {"variant": "met"})
	assert_eq(_variant(m, "bo"), {"variant": "met"})


func test_variant_outcome_from_a_stored_record() -> void:
	var m := _make({"emma": {"met": true,
			"last_outcome": {"id": "chatted", "tone": "calm"}}})
	assert_eq(_variant(m), {"variant": "outcome", "outcome": "chatted", "tone": "calm"})


func test_variant_concern_open_from_a_stored_record() -> void:
	var m := _make({"emma": {"met": true,
			"last_outcome": {"id": "overwhelmed", "tone": "stressful"},
			"concerns": {"puppy_overwhelmed": {"status": "open", "acknowledged": false}}}})
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_overwhelmed"})


func test_variant_concern_resolved_from_a_stored_record() -> void:
	var m := _make({"emma": {"met": true,
			"last_outcome": {"id": "chatted", "tone": "calm"},
			"concerns": {"puppy_overwhelmed": {"status": "resolved", "acknowledged": false}}}})
	assert_eq(_variant(m), {"variant": "concern_resolved", "concern": "puppy_overwhelmed"})


func test_variant_acknowledged_concerns_fall_through_to_outcome() -> void:
	var m := _make({"emma": {"met": true,
			"last_outcome": {"id": "chatted", "tone": "calm"},
			"concerns": {"a_open": {"status": "open", "acknowledged": true},
					"b_done": {"status": "resolved", "acknowledged": true}}}})
	assert_eq(_variant(m), {"variant": "outcome", "outcome": "chatted", "tone": "calm"})


func test_variant_acknowledged_concerns_without_an_outcome_fall_to_met() -> void:
	var m := _make({"emma": {"met": true,
			"concerns": {"a_open": {"status": "open", "acknowledged": true}}}})
	assert_eq(_variant(m), {"variant": "met"})


func test_variant_worked_example_end_to_end() -> void:
	var m := _make()
	# 1. First meeting.
	assert_eq(_variant(m), {"variant": "first_meeting"})
	# 2. A stressful interaction with a concern.
	assert_true(m[0].record_interaction("emma", _stress("e1", "puppy_overwhelmed")))
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_overwhelmed"})
	assert_eq(m[0].get_relationship("emma"), "acquaintance")
	# 3. The check-in is delivered: the stressful outcome takes over.
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(_variant(m),
			{"variant": "outcome", "outcome": "overwhelmed", "tone": "stressful"})
	# 4. A calm meeting resolves the concern, due exactly once (repeated reads agree).
	assert_true(m[0].record_interaction("emma",
			_ix({"event_id": "e2", "outcome": "calm_chat", "tone": "calm"})))
	var due := {"variant": "concern_resolved", "concern": "puppy_overwhelmed"}
	assert_eq(_variant(m), due)
	assert_eq(_variant(m), due)
	# 5. The recovery is delivered: the calm outcome stays.
	assert_true(m[0].acknowledge("emma", "puppy_overwhelmed"))
	var calm := {"variant": "outcome", "outcome": "calm_chat", "tone": "calm"}
	assert_eq(_variant(m), calm)
	assert_eq(_variant(m), calm)


func test_variant_stressful_without_a_concern_gives_the_outcome() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e1", "tone": "stressful",
			"outcome": "overwhelmed"})))
	assert_eq(_variant(m),
			{"variant": "outcome", "outcome": "overwhelmed", "tone": "stressful"})


func test_variant_mixed_distress_and_space_gives_concern_open() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e1", "tone": "stressful",
			"outcome": "overwhelmed", "concern": "puppy_overwhelmed",
			"tags": ["puppy_became_overwhelmed", "requested_more_space"]})))
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_overwhelmed"})


func test_variant_a_boundary_alone_gives_outcome_not_a_concern() -> void:
	var m := _make()
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e1", "tone": "calm",
			"outcome": "declined", "tags": ["greeting_declined_politely"]})))
	assert_eq(_variant(m), {"variant": "outcome", "outcome": "declined", "tone": "calm"})


func test_variant_a_positive_interaction_supersedes_an_earlier_stressful_one() -> void:
	var m := _make()
	m[0].record_interaction("emma", _ix({"event_id": "e1", "tone": "stressful",
			"outcome": "overwhelmed"}))
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "positive",
			"outcome": "petted"})))
	assert_eq(_variant(m), {"variant": "outcome", "outcome": "petted", "tone": "positive"})


func test_variant_positive_resolves_then_acknowledged_gives_the_positive_outcome() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	m[0].acknowledge("emma", "puppy_overwhelmed")
	m[0].record_interaction("emma", _ix({"event_id": "e2", "tone": "positive",
			"outcome": "petted"}))
	assert_eq(_variant(m), {"variant": "concern_resolved", "concern": "puppy_overwhelmed"})
	m[0].acknowledge("emma", "puppy_overwhelmed")
	assert_eq(_variant(m), {"variant": "outcome", "outcome": "petted", "tone": "positive"})


func test_variant_sorted_id_tie_break_for_open_concerns() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1", "puppy_scared_of_dog"))
	m[0].record_interaction("emma", _stress("e2", "puppy_hid"))
	m[0].record_interaction("emma", _stress("e3", "puppy_overwhelmed"))
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_hid"})
	m[0].acknowledge("emma", "puppy_hid")
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_overwhelmed"})
	m[0].acknowledge("emma", "puppy_overwhelmed")
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_scared_of_dog"})


func test_variant_sorted_id_tie_break_for_resolved_concerns() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1", "puppy_scared_of_dog"))
	m[0].record_interaction("emma", _stress("e2", "puppy_hid"))
	m[0].record_interaction("emma", _ix({"event_id": "e3", "tone": "calm"}))
	assert_eq(_variant(m), {"variant": "concern_resolved", "concern": "puppy_hid"})
	m[0].acknowledge("emma", "puppy_hid")
	assert_eq(_variant(m), {"variant": "concern_resolved", "concern": "puppy_scared_of_dog"})
	m[0].acknowledge("emma", "puppy_scared_of_dog")
	assert_eq(_variant(m)["variant"], "outcome")


func test_variant_open_takes_priority_over_resolved() -> void:
	var m := _make({"emma": {"met": true,
			"last_outcome": {"id": "overwhelmed", "tone": "stressful"},
			"concerns": {
				"a_resolved": {"status": "resolved", "acknowledged": false},
				"z_open": {"status": "open", "acknowledged": false}}}})
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "z_open"})


func test_variant_never_writes_or_emits() -> void:
	var m := _make({"emma": {"met": true, "tags": ["met_player"],
			"extra_key": 7,
			"last_outcome": {"id": "overwhelmed", "tone": "stressful"},
			"concerns": {"puppy_overwhelmed": {"status": "open", "acknowledged": false}}}})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	_variant(m)
	_variant(m, "bo")  # an unknown NPC: still no entry
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)
	assert_false(m[1].npcs.has("bo"))


func test_variant_is_deterministic() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1", "puppy_scared_of_dog"))
	m[0].record_interaction("emma", _stress("e2", "puppy_hid"))
	var first: Dictionary = _variant(m)
	for i in 5:
		assert_eq(_variant(m), first)


func test_variant_returned_dictionary_is_independent() -> void:
	var m := _make()
	m[0].record_interaction("emma", _stress("e1"))
	var got: Dictionary = _variant(m)
	got["concern"] = "tampered"
	assert_eq(_variant(m), {"variant": "concern_open", "concern": "puppy_overwhelmed"})
	assert_eq(m[0].get_concerns("emma")["puppy_overwhelmed"], OPEN)


func test_variant_invalid_id_is_first_meeting_with_an_error() -> void:
	var m := _make({"emma": {"met": true}})
	var log: Array = _watch(m[1], m[2])
	var before: String = var_to_str(m[1].npcs)
	for bad: String in ["", "Emma", "emma smith", "1emma"]:
		assert_eq(m[0].select_variant(bad), {"variant": "first_meeting"})
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 4)
	assert_true(errors[0].contains("id"), errors[0])
	assert_true(errors[1].contains("Emma"), errors[1])
	assert_eq(var_to_str(m[1].npcs), before)
	assert_eq(log.size(), 0)


# --- QA fix F2: the interactions count is bounded by MAX_INTERACTIONS ---

const INT64_MAX: int = 9223372036854775807


func test_max_interactions_is_one_million() -> void:
	assert_eq(NpcMemory.MAX_INTERACTIONS, 1000000)


func test_interactions_at_the_maximum_integer_read_as_the_bound() -> void:
	var raw: Dictionary = _full()
	raw["interactions"] = INT64_MAX
	var rec: Dictionary = _make({"emma": raw})[0].get_record("emma")
	assert_eq(rec["interactions"], NpcMemory.MAX_INTERACTIONS)
	assert_eq(typeof(rec["interactions"]), TYPE_INT)


func test_recording_on_the_maximum_integer_saturates_and_records_normally() -> void:
	var raw: Dictionary = _defaults()
	raw["interactions"] = INT64_MAX
	var m := _make({"emma": raw})
	var log: Array = _watch(m[1], m[2])
	var ok: bool = m[0].record_interaction("emma", _ix({"event_id": "sat_1", "outcome": "waved",
			"tone": "calm", "tags": ["saw_puppy"], "familiarity": {"cooper": "met"}}))
	assert_true(ok)
	var stored: Dictionary = m[1].npcs["emma"]
	assert_eq(stored["interactions"], NpcMemory.MAX_INTERACTIONS, "stored count saturates")
	assert_true(stored["interactions"] >= 0, "never negative")
	assert_eq(stored["completed"], ["sat_1"])
	assert_eq(stored["last_outcome"], {"id": "waved", "tone": "calm"})
	assert_eq(stored["tags"], ["met_player", "saw_puppy"])
	assert_true(stored["met"])
	assert_eq(stored["relationship"], "acquaintance")
	assert_eq(stored["familiarity"], {"cooper": "met"})
	assert_eq(log.size(), 2, "one signal per new tag")
	assert_eq(m[0].get_record("emma")["interactions"], NpcMemory.MAX_INTERACTIONS)


func test_huge_integral_floats_clamp_to_the_bound() -> void:
	for value: float in [1e30, 1.0e15, 9.0e15, 1.0e300]:
		var raw: Dictionary = _full()
		raw["interactions"] = value
		var rec: Dictionary = _make({"emma": raw})[0].get_record("emma")
		assert_eq(rec["interactions"], NpcMemory.MAX_INTERACTIONS, "float %s" % str(value))
		assert_eq(typeof(rec["interactions"]), TYPE_INT)


func test_huge_negative_and_non_finite_floats_still_read_zero() -> void:
	for value: float in [-1e30, -INF, INF, NAN]:
		var raw: Dictionary = _full()
		raw["interactions"] = value
		assert_eq(_make({"emma": raw})[0].get_record("emma")["interactions"], 0,
				"interactions %s" % str(value))


func test_count_just_below_the_bound_increments_by_one() -> void:
	var raw: Dictionary = _defaults()
	raw["interactions"] = NpcMemory.MAX_INTERACTIONS - 1
	var m := _make({"emma": raw})
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "last_1"})))
	assert_eq(m[1].npcs["emma"]["interactions"], NpcMemory.MAX_INTERACTIONS)
	assert_true(m[0].record_interaction("emma", _ix({"event_id": "last_2"})))
	assert_eq(m[1].npcs["emma"]["interactions"], NpcMemory.MAX_INTERACTIONS, "stays at the bound")
	assert_eq(m[1].npcs["emma"]["completed"], ["last_1", "last_2"])


func test_a_count_one_above_the_bound_reads_as_the_bound() -> void:
	var raw: Dictionary = _full()
	raw["interactions"] = NpcMemory.MAX_INTERACTIONS + 1
	assert_eq(_make({"emma": raw})[0].get_record("emma")["interactions"],
			NpcMemory.MAX_INTERACTIONS)
	raw["interactions"] = float(NpcMemory.MAX_INTERACTIONS + 1)
	assert_eq(_make({"emma": raw})[0].get_record("emma")["interactions"],
			NpcMemory.MAX_INTERACTIONS)
	raw["interactions"] = NpcMemory.MAX_INTERACTIONS
	assert_eq(_make({"emma": raw})[0].get_record("emma")["interactions"],
			NpcMemory.MAX_INTERACTIONS, "the bound itself is kept")
