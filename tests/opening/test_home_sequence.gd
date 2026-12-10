## home-actions T1: HomeSequence, the pure step runner, against a fake driver.
extends "res://tests/test_case.gd"

const HomeSequence := preload("res://scripts/menus/home_sequence.gd")


## A driver that answers from a table: op -> ticks it needs (0 = done at start), or "block" -> true to refuse.
class FakeDriver:
	extends RefCounted
	var needs: Dictionary = {}
	var block_op: String = ""
	var block_in_progress: String = ""
	var started: Array[String] = []
	var progress: Dictionary = {}

	func start_step(step: Dictionary) -> int:
		var op: String = str(step.get("op"))
		started.append(op)
		if op == block_op:
			return HomeSequence.BLOCKED
		var n: int = int(needs.get(op, 0))
		progress[op] = 0
		return HomeSequence.DONE if n <= 0 else HomeSequence.RUNNING

	func step_running(step: Dictionary, _dt: float) -> int:
		var op: String = str(step.get("op"))
		if op == block_in_progress:
			return HomeSequence.BLOCKED
		progress[op] = int(progress.get(op, 0)) + 1
		return HomeSequence.DONE if int(progress[op]) >= int(needs.get(op, 0)) else HomeSequence.RUNNING


func _steps(ops: Array) -> Array:
	var out: Array = []
	for op: Variant in ops:
		out.append({"op": op} if op is String else op)
	return out


func test_steps_run_in_order_and_instant_steps_finish_in_one_tick() -> void:
	var d := FakeDriver.new()
	var seq := HomeSequence.new(_steps(["pose", "react", "hop"]), d)
	assert_eq(seq.tick(0.1), HomeSequence.DONE)
	assert_eq(d.started, ["pose", "react", "hop"] as Array[String])
	assert_true(seq.is_finished())


func test_a_timed_step_starts_on_one_tick_and_progresses_on_the_next() -> void:
	var d := FakeDriver.new()
	d.needs = {"walk": 2}
	var seq := HomeSequence.new(_steps(["walk", "mark"]), d)
	assert_eq(seq.tick(0.1), HomeSequence.RUNNING, "start only")
	assert_eq(int(d.progress["walk"]), 0)
	assert_eq(seq.tick(0.1), HomeSequence.RUNNING)
	assert_eq(seq.tick(0.1), HomeSequence.DONE)
	assert_eq(int(d.progress["walk"]), 2)


func test_a_wait_takes_exactly_the_ticks_that_sum_to_its_time() -> void:
	var d := FakeDriver.new()
	var seq := HomeSequence.new(_steps([{"op": "wait", "s": 0.5}]), d)
	var ticks: int = 0
	while seq.tick(0.1) == HomeSequence.RUNNING and ticks < 20:
		ticks += 1
	# the start tick plus five 0.1 s ticks: 0.1 * 5 = 0.5
	assert_eq(seq.get_state(), HomeSequence.DONE)
	assert_eq(ticks, 5)


func test_a_large_dt_cannot_skip_two_timed_steps_in_one_tick() -> void:
	var d := FakeDriver.new()
	d.needs = {"walk": 1, "bob": 1}
	var seq := HomeSequence.new(_steps(["walk", "bob", {"op": "wait", "s": 0.2}]), d, 1000.0)
	assert_eq(seq.tick(5.0), HomeSequence.RUNNING)  # walk starts
	assert_eq(seq.tick(5.0), HomeSequence.RUNNING)  # walk done, bob starts
	assert_eq(int(d.progress["bob"]), 0, "bob has not progressed yet")
	assert_eq(seq.tick(5.0), HomeSequence.RUNNING)  # bob done, the wait starts
	assert_eq(seq.tick(5.0), HomeSequence.DONE)


func test_marks_are_recorded_in_order() -> void:
	var seq := HomeSequence.new(_steps([{"op": "mark", "id": "a"}, "hop", {"op": "mark", "id": "b"}]), FakeDriver.new())
	seq.tick(0.1)
	assert_eq(Array(seq.get_marks()), ["a", "b"])


func test_a_refused_start_is_blocked_once_and_the_sequence_is_inert() -> void:
	var d := FakeDriver.new()
	d.block_op = "walk"
	var seq := HomeSequence.new(_steps(["pose", "walk", "hop"]), d)
	assert_eq(seq.tick(0.1), HomeSequence.BLOCKED)
	var started: int = d.started.size()
	assert_eq(seq.tick(0.1), HomeSequence.BLOCKED)
	assert_eq(d.started.size(), started, "no further driver call after BLOCKED")
	assert_false(d.started.has("hop"))


func test_a_blocked_step_in_progress_blocks_the_sequence() -> void:
	var d := FakeDriver.new()
	d.needs = {"walk": 5}
	d.block_in_progress = "walk"
	var seq := HomeSequence.new(_steps(["walk", "hop"]), d)
	seq.tick(0.1)
	assert_eq(seq.tick(0.1), HomeSequence.BLOCKED)
	assert_false(d.started.has("hop"))


func test_cancel_ends_the_run_with_no_done_and_it_stays_inert() -> void:
	var d := FakeDriver.new()
	d.needs = {"walk": 3}
	var seq := HomeSequence.new(_steps(["walk", "hop"]), d)
	seq.tick(0.1)
	seq.cancel()
	assert_eq(seq.get_state(), HomeSequence.CANCELLED)
	assert_eq(seq.tick(0.1), HomeSequence.CANCELLED)
	assert_false(d.started.has("hop"))
	seq.cancel()  # idempotent
	assert_eq(seq.get_state(), HomeSequence.CANCELLED)


func test_cancel_after_done_or_blocked_changes_nothing() -> void:
	var done := HomeSequence.new(_steps(["hop"]), FakeDriver.new())
	done.tick(0.1)
	done.cancel()
	assert_eq(done.get_state(), HomeSequence.DONE)
	var d := FakeDriver.new()
	d.block_op = "hop"
	var blocked := HomeSequence.new(_steps(["hop"]), d)
	blocked.tick(0.1)
	blocked.cancel()
	assert_eq(blocked.get_state(), HomeSequence.BLOCKED)


func test_the_cap_turns_a_stuck_step_into_blocked() -> void:
	var d := FakeDriver.new()
	d.needs = {"walk": 100000}
	var seq := HomeSequence.new(_steps(["walk"]), d, 1.0)
	var state: int = HomeSequence.RUNNING
	var ticks: int = 0
	while state == HomeSequence.RUNNING and ticks < 100:
		state = seq.tick(0.25)
		ticks += 1
	assert_eq(state, HomeSequence.BLOCKED)
	assert_true(ticks <= 6, "blocked just after the cap")


func test_identical_inputs_give_identical_runs() -> void:
	var trace_a: Array = _trace()
	var trace_b: Array = _trace()
	assert_eq(trace_a, trace_b)


func _trace() -> Array:
	var d := FakeDriver.new()
	d.needs = {"walk": 3, "bob": 2}
	var seq := HomeSequence.new(_steps(["walk", {"op": "wait", "s": 0.3}, "bob", {"op": "mark", "id": "x"}]), d)
	var out: Array = []
	for i in 30:
		out.append([seq.tick(0.1), seq.get_index()])
		if seq.is_finished():
			break
	return out


func test_an_empty_sequence_is_done_at_once_and_a_missing_driver_blocks() -> void:
	assert_eq(HomeSequence.new([], FakeDriver.new()).get_state(), HomeSequence.DONE)
	assert_eq(HomeSequence.new(_steps(["hop"]), null).tick(0.1), HomeSequence.BLOCKED)
	var no_methods := RefCounted.new()
	assert_eq(HomeSequence.new(_steps(["hop"]), no_methods).tick(0.1), HomeSequence.BLOCKED)
