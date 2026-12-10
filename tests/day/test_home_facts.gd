## HomeFacts (reflection-m2 T1): what the five home flags are read as, and what they are NOT. A fresh (non-autoload)
## GameState; no flag is ever written by the reader.
extends "res://tests/test_case.gd"

const HomeFacts := preload("res://scripts/day/home_facts.gd")
const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

var _nodes: Array[Node] = []


func _state() -> Node:
	var state: Node = GameStateScript.new()
	_nodes.append(state)
	return state


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


func test_a_fresh_game_records_nothing() -> void:
	var facts: Dictionary = HomeFacts.collect(_state())
	assert_eq(facts, {"met": false, "fed": false, "played": false, "rested": false, "leash": false})
	assert_false(HomeFacts.any(facts))


func test_each_flag_maps_to_its_fact() -> void:
	var table: Dictionary = {
		"day1.met_puppy": "met", "day1.fed_puppy": "fed", "day1.played_with_puppy": "played",
		"day1.puppy_rested": "rested", "day1.has_leash": "leash",
	}
	for flag: String in table:
		var state: Node = _state()
		state.set_flag(flag, true)
		var facts: Dictionary = HomeFacts.collect(state)
		for id: String in HomeFacts.IDS:
			assert_eq(facts[id], id == table[flag], "%s -> %s" % [flag, id])
		assert_true(HomeFacts.any(facts))


func test_only_the_bool_true_counts() -> void:
	var state: Node = _state()
	for bad: Variant in ["true", 1, 1.0, null, [], {}, "yes"]:
		state.set_flag("day1.fed_puppy", bad)
		assert_false(HomeFacts.collect(state)["fed"], "%s is not true" % str(bad))
	state.set_flag("day1.fed_puppy", true)
	assert_true(HomeFacts.collect(state)["fed"])


func test_the_leash_fact_is_collected_not_attached() -> void:
	var state: Node = _state()
	state.set_flag("leash.attached", true)  # the outdoor flag alone proves nothing here
	assert_false(HomeFacts.collect(state)["leash"], "attached without collected is not a home fact")
	state.set_flag("day1.has_leash", true)
	state.set_flag("leash.attached", false)
	assert_true(HomeFacts.collect(state)["leash"], "collected stays true after the finish sequence detaches it")


func test_reading_never_writes_a_flag() -> void:
	var state: Node = _state()
	var before: Dictionary = state.flags.duplicate(true)
	HomeFacts.collect(state)
	assert_eq(state.flags, before)


func test_the_sources_carry_the_facts_and_stay_complete_without_a_state_method() -> void:
	var state: Node = _state()
	state.set_flag("day1.met_puppy", true)
	var out: Dictionary = ReflectionSources.collect(state, null, null, state.puppy, "none", DayData.new())
	assert_eq(out["home_facts"], {"met": true, "fed": false, "played": false, "rested": false, "leash": false})
	var bare := RefCounted.new()
	assert_eq(HomeFacts.collect(bare), {"met": false, "fed": false, "played": false, "rested": false, "leash": false})


func test_any_reads_only_exact_bool_true_and_never_raises() -> void:
	for bad: Variant in ["true", 1, 1.0, null, [], {}, "met"]:
		assert_false(HomeFacts.any({"met": bad, "fed": bad}), str(bad))
	assert_false(HomeFacts.any({}))
	assert_true(HomeFacts.any({"rested": true}))


func test_the_source_names_no_other_writer() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/day/home_facts.gd")
	assert_false(text.contains("set_flag"), "HomeFacts reads only")
	assert_false(text.contains("leash.attached"), "the attach flag is not a source")
