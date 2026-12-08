## npc-m3 T2: the `resolves` extension to NpcMemory.record_interaction (design §4, D-111): one interaction
## that opens a concern and closes it in the same single store, so a recovered, stressful encounter is ONE
## record, the actual outcome is kept, and unrelated concerns are never touched.
extends "res://tests/test_case.gd"

const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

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


func _stressful(event_id: String = "e1", extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"event_id": event_id, "outcome": "OVERWHELMED", "tone": "stressful",
			"concern": "puppy_overwhelmed", "tags": ["pushed_past_discomfort", "recovered"]}
	d.merge(extra, true)
	return d


func test_opened_and_resolved_in_one_record() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	assert_true(memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]})))
	var record: Dictionary = memory.get_record("emma")
	assert_eq(record["concerns"], {"puppy_overwhelmed": {"status": "resolved", "acknowledged": false}})
	assert_eq(record["interactions"], 1, "one interaction, not two")
	assert_eq(record["last_outcome"], {"id": "OVERWHELMED", "tone": "stressful"}, "the actual outcome is kept")
	assert_eq(record["completed"], ["e1"])
	assert_eq(memory.select_variant("emma"), {"variant": "concern_resolved", "concern": "puppy_overwhelmed"})
	assert_eq(memory.get_errors(), PackedStringArray())


func test_the_recovery_is_due_once_and_then_the_outcome_variant_shows() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]}))
	assert_true(memory.acknowledge("emma", "puppy_overwhelmed"))
	assert_eq(memory.select_variant("emma"), {"variant": "outcome", "outcome": "OVERWHELMED", "tone": "stressful"})


func test_without_resolves_the_concern_stays_open() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful())
	assert_eq(memory.get_concerns("emma"), {"puppy_overwhelmed": {"status": "open", "acknowledged": false}})
	assert_eq(memory.select_variant("emma")["variant"], "concern_open")


func test_an_empty_resolves_changes_nothing() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful("e1", {"resolves": []}))
	assert_eq(memory.get_concerns("emma"), {"puppy_overwhelmed": {"status": "open", "acknowledged": false}})


func test_resolving_an_already_open_concern_leaves_the_others_alone() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful("e1"))
	memory.record_interaction("emma", {"event_id": "e2", "outcome": "BARKED", "tone": "stressful",
			"concern": "other_worry"})
	# A stressful record that names only the first concern: the second stays open.
	assert_true(memory.record_interaction("emma", {"event_id": "e3", "outcome": "X", "tone": "stressful",
			"resolves": ["puppy_overwhelmed"]}))
	var concerns: Dictionary = memory.get_concerns("emma")
	assert_eq(concerns["puppy_overwhelmed"], {"status": "resolved", "acknowledged": false})
	assert_eq(concerns["other_worry"], {"status": "open", "acknowledged": false})


func test_an_unrelated_open_concern_survives_a_recovered_record() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", {"event_id": "e0", "outcome": "BARKED", "tone": "stressful",
			"concern": "other_worry"})
	assert_true(memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]})))
	var concerns: Dictionary = memory.get_concerns("emma")
	assert_eq(concerns["other_worry"], {"status": "open", "acknowledged": false}, "not resolved by the recovered record")
	assert_eq(concerns["puppy_overwhelmed"]["status"], "resolved")
	assert_eq(memory.get_record("emma")["interactions"], 2)


func test_naming_a_concern_that_is_not_open_rejects_the_whole_call() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var emitted: Array = []
	m[2].npc_event_recorded.connect(func(npc: String, tag: String) -> void: emitted.append([npc, tag]))
	var before: Dictionary = memory.get_record("emma")
	# unknown concern
	assert_false(memory.record_interaction("emma", _stressful("e1", {"resolves": ["nope"]})))
	assert_eq(memory.get_record("emma"), before, "nothing written")
	assert_eq(emitted, [], "no tag signal")
	assert_true(memory.get_errors()[0].contains("resolves"), "the reason names the field")
	# an own concern that is named next to a foreign unknown one
	assert_false(memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed", "nope"]})))
	assert_eq(memory.get_record("emma"), before)
	# already resolved: not open any more
	memory.record_interaction("emma", _stressful("e2", {"resolves": ["puppy_overwhelmed"]}))
	var after: Dictionary = memory.get_record("emma")
	assert_false(memory.record_interaction("emma", {"event_id": "e3", "outcome": "X", "tone": "calm",
			"resolves": ["puppy_overwhelmed"]}), "a resolved concern is not open")
	assert_eq(memory.get_record("emma"), after)


func test_bad_shapes_are_rejected() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	for bad: Variant in ["puppy_overwhelmed", {"a": 1}, [3], ["Not_Snake"], [""]]:
		assert_false(memory.record_interaction("emma", _stressful("e1", {"resolves": bad})), "rejects %s" % [bad])
	assert_eq(memory.get_record("emma"), NpcMemory.default_record())


func test_a_calm_tone_may_name_an_open_concern() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful("e1"))
	assert_true(memory.record_interaction("emma", {"event_id": "e2", "outcome": "CHAT", "tone": "calm",
			"resolves": ["puppy_overwhelmed"]}))
	assert_eq(memory.get_concerns("emma")["puppy_overwhelmed"], {"status": "resolved", "acknowledged": false})


func test_a_replay_is_a_no_op() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]}))
	memory.acknowledge("emma", "puppy_overwhelmed")
	var before: Dictionary = memory.get_record("emma")
	assert_false(memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]})))
	assert_eq(memory.get_record("emma"), before, "the acknowledged concern is not reset by a replay")
	assert_eq(memory.get_record("emma")["interactions"], 1)


func test_tags_and_signals_are_those_of_the_one_interaction() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	var emitted: Array = []
	m[2].npc_event_recorded.connect(func(npc: String, tag: String) -> void: emitted.append(tag))
	memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]}))
	assert_eq(emitted, ["met_player", "pushed_past_discomfort", "recovered"])
	assert_eq(memory.get_relationship("emma"), "acquaintance")


func test_a_json_round_trip_keeps_the_resolved_concern() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	memory.record_interaction("emma", _stressful("e1", {"resolves": ["puppy_overwhelmed"]}))
	var json := JSON.new()
	assert_eq(json.parse(JSON.stringify(m[1].npcs)), OK)
	var restored: Array = _make()
	restored[1].npcs = json.data
	var again: NpcMemory = restored[0]
	assert_eq(again.select_variant("emma"), {"variant": "concern_resolved", "concern": "puppy_overwhelmed"})
	assert_eq(again.get_record("emma")["interactions"], 1)


func test_boundary_tags_are_still_never_a_concern() -> void:
	var m: Array = _make()
	var memory: NpcMemory = m[0]
	assert_false(memory.record_interaction("emma", {"event_id": "e1", "outcome": "X", "tone": "stressful",
			"concern": "requested_more_space", "resolves": ["requested_more_space"]}))
	assert_eq(memory.get_record("emma"), NpcMemory.default_record())
