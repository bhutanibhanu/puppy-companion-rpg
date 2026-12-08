## Outing (day-flow T2): flags, snapshot, deltas, milestone phase and the monotonic rule, over a tiny
## fake state, wrong-typed flags, malformed snapshots, and one fresh (non-autoload) GameState instance.
extends "res://tests/test_case.gd"

const Outing := preload("res://scripts/day/outing.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")


## The smallest object the Outing functions accept.
class FakeState:
	extends RefCounted
	var flags: Dictionary = {}
	var completed: Dictionary = {}

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func is_encounter_completed(id: String) -> bool:
		return completed.get(id, false) == true


class FakePuppy:
	extends RefCounted
	var values: Dictionary = {}

	func get_stat(stat: String) -> float:
		return values.get(stat, 0.0)


func _state(flags: Dictionary = {}, completed: bool = false) -> FakeState:
	var s := FakeState.new()
	s.flags = flags.duplicate()
	if completed:
		s.completed[Outing.ENCOUNTER_ID] = true
	return s


func _started(extra: Dictionary = {}, completed: bool = false) -> FakeState:
	var flags: Dictionary = {Outing.WALK_STARTED_FLAG: true}
	flags.merge(extra)
	return _state(flags, completed)


func _puppy(bond: float = 10.0) -> FakePuppy:
	var p := FakePuppy.new()
	p.values = {"bond": bond, "confidence": 20.0, "social_comfort": 30.0, "energy": 40.0, "stress": 50.0}
	return p


# --- constants ---

func test_constants() -> void:
	assert_eq(Outing.WALK_STARTED_FLAG, "day1.walk_started")
	assert_eq(Outing.WALK_FINISHED_FLAG, "day1.walk_finished")
	assert_eq(Outing.SNAPSHOT_FLAG, "day1.outing_snapshot")
	assert_eq(Outing.PLAY_SECONDS_FLAG, "day1.play_seconds")
	assert_eq(Outing.ENCOUNTER_ID, "emma_cooper")
	assert_eq(Outing.ARRIVED_PARK_FLAG, "walk.arrived_park")
	assert_eq(Outing.DISCOVERED_PREFIX, "walk.discovered.")
	assert_eq(Outing.STATS, PuppyState.STATS)
	assert_eq(Outing.STATS.size(), 5)


# --- should_prompt ---

func test_should_prompt_true_only_for_house_after_first_exit() -> void:
	assert_true(Outing.should_prompt("house", _started()))


func test_should_prompt_false_for_every_other_scene() -> void:
	var s := _started()
	for scene: String in ["neighborhood", "park", "", "House", "house_2", "start"]:
		assert_false(Outing.should_prompt(scene, s), scene)


func test_should_prompt_false_without_walk_started() -> void:
	assert_false(Outing.should_prompt("house", _state()))
	assert_false(Outing.should_prompt("house", _state({Outing.WALK_STARTED_FLAG: false})))


func test_should_prompt_false_once_walk_finished() -> void:
	assert_false(Outing.should_prompt("house", _started({Outing.WALK_FINISHED_FLAG: true})))


func test_should_prompt_walk_finished_not_bool_true_does_not_block() -> void:
	# "not Bool true" means a String "true" or a missing flag does not count as finished.
	assert_true(Outing.should_prompt("house", _started({Outing.WALK_FINISHED_FLAG: "true"})))
	assert_true(Outing.should_prompt("house", _started({Outing.WALK_FINISHED_FLAG: false})))


func test_should_prompt_wrong_typed_started_is_not_true() -> void:
	for bad: Variant in ["true", 1, 1.0, null, [true], {}]:
		assert_false(Outing.should_prompt("house", _state({Outing.WALK_STARTED_FLAG: bad})), var_to_str(bad))


# --- take_snapshot / deltas ---

func test_take_snapshot_is_exactly_the_five_stats_as_floats() -> void:
	var snap: Dictionary = Outing.take_snapshot(_puppy())
	assert_eq(snap.size(), 5)
	for stat: String in PuppyState.STATS:
		assert_has(snap, stat)
		assert_eq(typeof(snap[stat]), TYPE_FLOAT, stat)
	assert_eq(snap["bond"], 10.0)
	assert_eq(snap["stress"], 50.0)


func test_take_snapshot_is_a_copy() -> void:
	var p := _puppy()
	var snap: Dictionary = Outing.take_snapshot(p)
	p.values["bond"] = 99.0
	assert_eq(snap["bond"], 10.0)


func test_deltas_is_current_minus_snapshot() -> void:
	var p := _puppy(10.0)
	var snap: Dictionary = Outing.take_snapshot(p)
	p.values["bond"] = 17.5
	p.values["stress"] = 45.0
	var d: Dictionary = Outing.deltas(snap, p)
	assert_eq(d.size(), 5)
	assert_eq(d["bond"], 7.5)
	assert_eq(d["stress"], -5.0)
	assert_eq(d["energy"], 0.0)
	assert_eq(d["confidence"], 0.0)
	assert_eq(d["social_comfort"], 0.0)


func test_deltas_accepts_an_int_snapshot_value() -> void:
	var snap: Dictionary = Outing.take_snapshot(_puppy())
	snap["bond"] = 4
	assert_eq(Outing.deltas(snap, _puppy(10.0))["bond"], 6.0)


func test_deltas_empty_for_a_snapshot_that_is_not_a_dictionary() -> void:
	for bad: Variant in [null, "x", 3, [1.0], true]:
		assert_eq(Outing.deltas(bad, _puppy()), {}, var_to_str(bad))


func test_deltas_empty_for_an_empty_snapshot() -> void:
	assert_eq(Outing.deltas({}, _puppy()), {})


func test_deltas_empty_for_a_snapshot_missing_a_stat() -> void:
	for stat: String in PuppyState.STATS:
		var snap: Dictionary = Outing.take_snapshot(_puppy())
		snap.erase(stat)
		assert_eq(Outing.deltas(snap, _puppy()), {}, "missing " + stat)


func test_deltas_empty_for_a_non_number_stat_value() -> void:
	for bad: Variant in ["12.0", null, true, [1.0]]:
		var snap: Dictionary = Outing.take_snapshot(_puppy())
		snap["energy"] = bad
		assert_eq(Outing.deltas(snap, _puppy()), {}, var_to_str(bad))


# --- milestone_phase ---

func test_phase_first_exit_by_default() -> void:
	assert_eq(Outing.milestone_phase(_state()), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_started()), "FIRST_EXIT")


func test_phase_exploring_on_a_discovery() -> void:
	assert_eq(Outing.milestone_phase(_started({"walk.discovered.hedgehog": true})), "EXPLORING")
	assert_eq(Outing.milestone_phase(_started({"walk.discovered.some_new_id": true})), "EXPLORING")


func test_phase_exploring_on_park_arrival() -> void:
	assert_eq(Outing.milestone_phase(_started({Outing.ARRIVED_PARK_FLAG: true})), "EXPLORING")


func test_phase_discovery_flag_must_be_bool_true_and_have_the_prefix() -> void:
	assert_eq(Outing.milestone_phase(_started({"walk.discovered.cat": "true"})), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_started({"walk.discovered.cat": 1})), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_started({"walk.discovered.cat": null})), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_started({"walk.discovered.cat": false})), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_started({"walk.discovered": true})), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_started({"puppy.discovered.cat": true})), "FIRST_EXIT")


func test_phase_park_flag_wrong_typed_is_not_arrival() -> void:
	for bad: Variant in ["true", 1, null]:
		assert_eq(Outing.milestone_phase(_started({Outing.ARRIVED_PARK_FLAG: bad})), "FIRST_EXIT", var_to_str(bad))


func test_phase_milestones_do_not_count_before_the_first_exit() -> void:
	var flags: Dictionary = {"walk.discovered.cat": true, Outing.ARRIVED_PARK_FLAG: true}
	assert_eq(Outing.milestone_phase(_state(flags, true)), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(_state({Outing.WALK_STARTED_FLAG: "true", "walk.discovered.cat": true}, true)), "FIRST_EXIT")


func test_phase_later_walk_once_the_encounter_is_completed() -> void:
	assert_eq(Outing.milestone_phase(_started({}, true)), "LATER_WALK")


func test_phase_later_walk_straight_from_first_exit() -> void:
	# No discovery and no park: the encounter alone skips EXPLORING.
	var s := _started({}, true)
	assert_eq(Outing.milestone_phase(_started()), "FIRST_EXIT")
	assert_eq(Outing.milestone_phase(s), "LATER_WALK")


func test_phase_later_walk_wins_over_exploring_flags() -> void:
	var flags: Dictionary = {"walk.discovered.cat": true, Outing.ARRIVED_PARK_FLAG: true}
	assert_eq(Outing.milestone_phase(_started(flags, true)), "LATER_WALK")


func test_phase_park_arrival_alone_is_not_later_walk() -> void:
	assert_eq(Outing.milestone_phase(_started({Outing.ARRIVED_PARK_FLAG: true})), "EXPLORING")


func test_phase_return_home_when_walk_finished() -> void:
	assert_eq(Outing.milestone_phase(_started({Outing.WALK_FINISHED_FLAG: true})), "RETURN_HOME")
	assert_eq(Outing.milestone_phase(_started({Outing.WALK_FINISHED_FLAG: true}, true)), "RETURN_HOME")


func test_phase_return_home_regardless_of_walk_started() -> void:
	assert_eq(Outing.milestone_phase(_state({Outing.WALK_FINISHED_FLAG: true})), "RETURN_HOME")


func test_phase_walk_finished_wrong_typed_is_not_return_home() -> void:
	for bad: Variant in ["true", 1, null]:
		assert_eq(Outing.milestone_phase(_started({Outing.WALK_FINISHED_FLAG: bad})), "FIRST_EXIT", var_to_str(bad))


func test_phase_encounter_completed_requires_the_encounter_id() -> void:
	var s := _started()
	s.completed["some_other_encounter"] = true
	assert_eq(Outing.milestone_phase(s), "FIRST_EXIT")


func test_phase_is_always_a_known_world_phase() -> void:
	var cases: Array = [_state(), _started(), _started({}, true), _started({Outing.WALK_FINISHED_FLAG: true})]
	for s: FakeState in cases:
		assert_has(GameStateScript.WORLD_PHASES, Outing.milestone_phase(s))


# --- advances ---

func test_advances_true_only_for_a_strictly_later_phase() -> void:
	var order: Array[String] = GameStateScript.WORLD_PHASES
	for i: int in order.size():
		for j: int in order.size():
			assert_eq(Outing.advances(order[i], order[j]), j > i, "%s -> %s" % [order[i], order[j]])


func test_advances_false_for_same_and_earlier() -> void:
	assert_false(Outing.advances("EXPLORING", "EXPLORING"))
	assert_false(Outing.advances("RETURN_HOME", "FIRST_EXIT"))
	assert_false(Outing.advances("LATER_WALK", "EXPLORING"))


func test_advances_true_may_skip_a_phase() -> void:
	assert_true(Outing.advances("FIRST_EXIT", "LATER_WALK"))
	assert_true(Outing.advances("FIRST_EXIT", "RETURN_HOME"))


func test_advances_false_for_unknown_phases() -> void:
	assert_false(Outing.advances("FIRST_EXIT", "NOPE"))
	assert_false(Outing.advances("NOPE", "RETURN_HOME"))
	assert_false(Outing.advances("", "EXPLORING"))
	assert_false(Outing.advances("NOPE", "NOPE"))
	assert_false(Outing.advances("exploring", "LATER_WALK"))


# --- the real GameState API (a fresh instance, never the autoload) ---

func test_works_against_a_fresh_game_state() -> void:
	var gs: Node = GameStateScript.new()
	assert_eq(Outing.milestone_phase(gs), "FIRST_EXIT")
	assert_false(Outing.should_prompt("house", gs))

	gs.set_flag(Outing.WALK_STARTED_FLAG, true)
	assert_true(Outing.should_prompt("house", gs))
	assert_false(Outing.should_prompt("neighborhood", gs))
	assert_eq(Outing.milestone_phase(gs), "FIRST_EXIT")

	gs.set_flag("walk.discovered.duckling", true)
	assert_eq(Outing.milestone_phase(gs), "EXPLORING")

	gs.record_encounter(Outing.ENCOUNTER_ID, "greeted")
	assert_eq(Outing.milestone_phase(gs), "LATER_WALK")

	gs.set_flag(Outing.WALK_FINISHED_FLAG, true)
	assert_eq(Outing.milestone_phase(gs), "RETURN_HOME")
	assert_false(Outing.should_prompt("house", gs))

	# A fresh state's wrong-typed flag is not true either.
	var other: Node = GameStateScript.new()
	other.set_flag(Outing.WALK_STARTED_FLAG, "true")
	assert_false(Outing.should_prompt("house", other))
	gs.free()
	other.free()


func test_snapshot_and_deltas_against_a_real_puppy_state() -> void:
	var gs: Node = GameStateScript.new()
	var snap: Dictionary = Outing.take_snapshot(gs.puppy)
	assert_eq(snap.size(), 5)
	gs.puppy.set_stat("bond", gs.puppy.get_stat("bond") + 3.0)
	assert_eq(Outing.deltas(snap, gs.puppy)["bond"], 3.0)
	gs.free()
