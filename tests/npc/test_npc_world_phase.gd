## npc-m2 T7: the world-phase setter (design §7). Every test injects fresh GameState / Events
## instances, so the autoloads are never touched (one test asserts the autoload's phase is
## unchanged). Rejected inputs push_error on purpose; those lines are expected output.
extends "res://tests/test_case.gd"

const WorldPhase := preload("res://scripts/npc/world_phase.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

## The fresh Nodes this test made. They are never in the tree, so they are freed with the test.
var _nodes: Array[Node] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


## Returns [setter, state, events, log]. `log` collects {phase, seen} per emitted signal, where
## `seen` is `state.world_phase` at emit time.
func _make(start: String = "FIRST_EXIT") -> Array:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	state.world_phase = start
	var log: Array = []
	events.world_phase_changed.connect(func(phase: String) -> void:
		log.append({"phase": phase, "seen": state.world_phase}))
	return [WorldPhase.new(state, events), state, events, log]


func test_change_to_each_of_the_four_phases() -> void:
	for target: String in GameStateScript.WORLD_PHASES:
		var start: String = "EXPLORING" if target != "EXPLORING" else "LATER_WALK"
		var m := _make(start)
		assert_eq(m[0].set_phase(target), true, target)
		assert_eq(m[1].world_phase, target, target)
		assert_eq(m[3], [{"phase": target, "seen": target}], target)
		assert_eq(m[0].get_errors(), PackedStringArray(), target)


func test_signal_fires_exactly_once_with_payload_and_after_the_change() -> void:
	var m := _make("FIRST_EXIT")
	assert_true(m[0].set_phase("RETURN_HOME"))
	assert_eq(m[3].size(), 1)
	assert_eq(m[3][0]["phase"], "RETURN_HOME")
	assert_eq(m[3][0]["seen"], "RETURN_HOME", "the handler sees the already-updated state")


func test_same_phase_is_silent() -> void:
	for phase: String in GameStateScript.WORLD_PHASES:
		var m := _make(phase)
		assert_eq(m[0].set_phase(phase), false, phase)
		assert_eq(m[1].world_phase, phase, phase)
		assert_eq(m[3].size(), 0, phase)
		assert_eq(m[0].get_errors(), PackedStringArray(), phase)


func test_default_phase_again_is_silent() -> void:
	var m := _make(GameStateScript.DEFAULT_WORLD_PHASE)
	assert_eq(m[0].set_phase("FIRST_EXIT"), false)
	assert_eq(m[3].size(), 0)


func _assert_rejected(input: Variant, label: String) -> void:
	var m := _make("EXPLORING")
	assert_eq(m[0].set_phase(input), false, label)
	assert_eq(m[1].world_phase, "EXPLORING", label)
	assert_eq(m[3].size(), 0, label)
	var errors: PackedStringArray = m[0].get_errors()
	assert_eq(errors.size(), 1, label)
	if errors.size() == 1:
		assert_true(errors[0].begins_with("world phase: "), label + ": " + errors[0])


func test_unknown_string_is_rejected() -> void:
	_assert_rejected("NOPE", "NOPE")


func test_empty_string_is_rejected() -> void:
	_assert_rejected("", "empty")


func test_wrong_case_is_rejected() -> void:
	_assert_rejected("exploring", "lowercase")
	_assert_rejected("Exploring", "title case")


func test_non_strings_are_rejected() -> void:
	_assert_rejected(3, "int")
	_assert_rejected(null, "null")
	_assert_rejected(["EXPLORING"], "array")
	_assert_rejected({"phase": "LATER_WALK"}, "dictionary")
	_assert_rejected(true, "bool")
	_assert_rejected(1.5, "float")


func test_string_name_is_rejected_not_converted() -> void:
	_assert_rejected(&"LATER_WALK", "StringName")


func test_a_rejected_call_does_not_block_a_later_valid_one() -> void:
	var m := _make("FIRST_EXIT")
	assert_eq(m[0].set_phase("NOPE"), false)
	assert_eq(m[0].set_phase("LATER_WALK"), true)
	assert_eq(m[1].world_phase, "LATER_WALK")
	assert_eq(m[3].size(), 1)
	assert_eq(m[0].get_errors().size(), 1, "the error stays recorded")


func test_get_errors_returns_a_copy() -> void:
	var m := _make()
	m[0].set_phase("NOPE")
	var errors: PackedStringArray = m[0].get_errors()
	errors.append("tampered")
	assert_eq(m[0].get_errors().size(), 1)


func test_moving_backwards_is_allowed() -> void:
	var m := _make("RETURN_HOME")
	assert_eq(m[0].set_phase("FIRST_EXIT"), true)
	assert_eq(m[1].world_phase, "FIRST_EXIT")
	assert_eq(m[3].size(), 1)


func test_any_phase_may_follow_any_other() -> void:
	for from: String in GameStateScript.WORLD_PHASES:
		for to: String in GameStateScript.WORLD_PHASES:
			if from == to:
				continue
			var m := _make(from)
			assert_eq(m[0].set_phase(to), true, "%s -> %s" % [from, to])
			assert_eq(m[1].world_phase, to, "%s -> %s" % [from, to])
			assert_eq(m[3].size(), 1, "%s -> %s" % [from, to])


func test_two_consecutive_changes_emit_two_signals() -> void:
	var m := _make("FIRST_EXIT")
	assert_true(m[0].set_phase("EXPLORING"))
	assert_true(m[0].set_phase("LATER_WALK"))
	assert_eq(m[3], [
		{"phase": "EXPLORING", "seen": "EXPLORING"},
		{"phase": "LATER_WALK", "seen": "LATER_WALK"}])


func test_a_repeat_after_a_change_is_silent() -> void:
	var m := _make("FIRST_EXIT")
	assert_true(m[0].set_phase("EXPLORING"))
	assert_false(m[0].set_phase("EXPLORING"))
	assert_eq(m[3].size(), 1)


func test_only_world_phase_changes() -> void:
	var m := _make("FIRST_EXIT")
	m[1].npcs = {"emma": {"met": true}}
	m[1].flags = {"x": true}
	m[0].set_phase("EXPLORING")
	assert_eq(m[1].npcs, {"emma": {"met": true}})
	assert_eq(m[1].flags, {"x": true})


func test_the_autoload_phase_is_untouched() -> void:
	var before: String = GameState.world_phase
	var m := _make("FIRST_EXIT")
	m[0].set_phase("RETURN_HOME")
	m[0].set_phase("NOPE")
	assert_eq(GameState.world_phase, before)
