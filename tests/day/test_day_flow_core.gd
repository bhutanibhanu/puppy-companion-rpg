## DayFlow core (day-flow T8): the first exit and its once-only snapshot, the world-phase tracking through
## WorldPhase (each milestone, the monotonic rule, a skipped phase, an encounter before the park), the pause,
## the connection hygiene, the session serial and the source scan. Fakes for state, puppy, dog and encounter
## director; a fresh Events instance (not the autoload) as the bus, so nothing else in the tree reacts. One
## test uses the real autoload bus to prove the default wiring. No test touches the GameState autoload.
extends "res://tests/test_case.gd"

const DayFlow := preload("res://scripts/day/day_flow.gd")
const Outing := preload("res://scripts/day/outing.gd")
const WorldPhase := preload("res://scripts/npc/world_phase.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const NEIGHBORHOOD: String = "neighborhood"
const DAY_DIR: String = "res://scripts/day"


class FakeState:
	extends RefCounted
	const WORLD_PHASES: Array[String] = ["FIRST_EXIT", "EXPLORING", "LATER_WALK", "RETURN_HOME"]
	var flags: Dictionary = {}
	var completed: Dictionary = {}
	var world_phase: String = "FIRST_EXIT"
	var puppy: Object = null  # like GameState.puppy: the game's PuppyState
	var writes: Array = []

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		writes.append(id)
		flags[id] = value

	func is_encounter_completed(id: String) -> bool:
		return completed.get(id, false) == true


class FakePuppyState:
	extends RefCounted
	var values: Dictionary = {"stress": 10.0, "energy": 20.0, "confidence": 30.0, "social_comfort": 40.0, "bond": 50.0}

	func get_stat(stat: String) -> float:
		return values.get(stat, 0.0)


class FakeDog:
	extends Node
	var state: Object = null


class FakeDirector:
	extends RefCounted
	signal encounter_completed(encounter_id: String, outcome: String, tags: PackedStringArray)


## Records set_phase calls, then behaves like the real writer on the same state.
class SpyWorldPhase:
	extends RefCounted
	var calls: Array = []
	var inner: RefCounted = null

	func set_phase(phase: Variant) -> bool:
		calls.append(phase)
		return inner.call("set_phase", phase)


class Rig:
	extends RefCounted
	var flow: Node = null
	var events: Node = null
	var state: FakeState = null
	var puppy_state: FakePuppyState = null
	var dog: FakeDog = null
	var spy: SpyWorldPhase = null
	var phases: Array = []
	var started: Array = []

	func free_all() -> void:
		if flow != null and is_instance_valid(flow):
			if flow.is_inside_tree():
				flow.get_parent().remove_child(flow)
			flow.free()
		if dog != null and is_instance_valid(dog):
			dog.free()
		if events != null and is_instance_valid(events):
			events.free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A DayFlow wired to fakes and a fresh bus, already in the tree. `with_dog` false builds no puppy.
func _rig(with_dog: bool = true, enter: bool = true) -> Rig:
	var r := Rig.new()
	r.events = EventsScript.new()
	r.state = FakeState.new()
	r.puppy_state = FakePuppyState.new()
	if with_dog:
		r.dog = FakeDog.new()
		r.dog.state = r.puppy_state
	r.spy = SpyWorldPhase.new()
	r.spy.inner = WorldPhase.new(r.state, r.events)
	r.events.world_phase_changed.connect(func(p: String) -> void: r.phases.append(p))
	r.flow = DayFlow.new()
	r.flow.events = r.events
	r.flow.state = r.state
	r.flow.world_phase = r.spy
	r.flow.dog = r.dog
	r.flow.walk_started.connect(func() -> void: r.started.append(true))
	if enter:
		_tree().root.add_child(r.flow)
	return r


func _start_walk(r: Rig) -> void:
	r.events.scene_changed.emit(NEIGHBORHOOD)


# --- First exit ---------------------------------------------------------------------------------

func test_first_exit_sets_the_flag_and_writes_the_snapshot_once() -> void:
	var r := _rig()
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.WALK_STARTED_FLAG), true, "walk_started is set")
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), {"stress": 10.0, "energy": 20.0, "confidence": 30.0, "social_comfort": 40.0, "bond": 50.0}, "the snapshot is the five current stats")
	assert_eq(r.started.size(), 1, "walk_started is emitted once")
	r.free_all()


func test_a_scene_change_to_the_house_is_not_an_exit() -> void:
	var r := _rig()
	r.events.scene_changed.emit(Outing.HOUSE_SCENE_ID)
	assert_eq(r.state.get_flag(Outing.WALK_STARTED_FLAG), null, "no flag")
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), null, "no snapshot")
	assert_eq(r.state.writes.size(), 0, "nothing written at all")
	r.free_all()


func test_a_second_exit_changes_neither_the_flag_nor_the_snapshot() -> void:
	var r := _rig()
	_start_walk(r)
	var first: Dictionary = r.state.get_flag(Outing.SNAPSHOT_FLAG)
	var writes: int = r.state.writes.size()
	r.puppy_state.values["stress"] = 99.0
	r.events.scene_changed.emit(Outing.HOUSE_SCENE_ID)
	r.events.scene_changed.emit("park")
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), first, "the snapshot is the first one")
	assert_eq(r.state.writes.size(), writes, "no further write of any flag")
	assert_eq(r.started.size(), 1, "walk_started is not emitted again")
	r.free_all()


func test_a_loaded_walk_that_already_started_is_not_snapshotted_again() -> void:
	var r := _rig()
	r.state.flags[Outing.WALK_STARTED_FLAG] = true
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), null, "the started flag is the first-exit marker")
	assert_eq(r.started.size(), 0, "nothing announced")
	r.free_all()


func test_no_puppy_at_the_exit_records_the_walk_without_a_snapshot() -> void:
	var r := _rig(false)
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.WALK_STARTED_FLAG), true, "the walk is recorded")
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), null, "but no snapshot")
	assert_eq(r.started.size(), 1, "and it still announces the walk")
	# A puppy that appears later does not get a late snapshot (the first exit is over).
	r.flow.dog = FakeDog.new()
	r.flow.dog.state = r.puppy_state
	r.events.scene_changed.emit("park")
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), null, "never retried")
	r.flow.dog.free()
	r.flow.dog = null
	r.free_all()


func test_a_freed_dog_or_one_without_a_state_gives_no_snapshot_and_no_crash() -> void:
	var freed := _rig()
	freed.dog.free()
	_start_walk(freed)
	assert_eq(freed.state.get_flag(Outing.WALK_STARTED_FLAG), true, "freed dog: walk recorded")
	assert_eq(freed.state.get_flag(Outing.SNAPSHOT_FLAG), null, "freed dog: no snapshot")
	freed.dog = null
	freed.free_all()
	var bare := _rig()
	bare.dog.state = null
	_start_walk(bare)
	assert_eq(bare.state.get_flag(Outing.WALK_STARTED_FLAG), true, "no state: walk recorded")
	assert_eq(bare.state.get_flag(Outing.SNAPSHOT_FLAG), null, "no state: no snapshot")
	bare.free_all()


func test_a_dog_without_its_own_state_reads_the_games_puppy_like_the_real_dog_does() -> void:
	# The real DogController.state is an injectable that is null in the game; the dog reads GameState.puppy.
	var r := _rig()
	r.dog.state = null
	r.state.puppy = r.puppy_state
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG), {"stress": 10.0, "energy": 20.0, "confidence": 30.0, "social_comfort": 40.0, "bond": 50.0}, "the snapshot came from the game's puppy")
	r.free_all()


func test_the_dogs_injected_state_wins_over_the_games_puppy() -> void:
	var r := _rig()
	var other := FakePuppyState.new()
	other.values["bond"] = 99.0
	r.state.puppy = other
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG)["bond"], 50.0, "the dog's own state is used first")
	r.free_all()


func test_the_puppy_getter_is_asked_each_time_and_wins_over_the_dog() -> void:
	var r := _rig()
	var replacement := FakeDog.new()
	var other := FakePuppyState.new()
	other.values["bond"] = 77.0
	replacement.state = other
	var asked: Array = [0]
	r.flow.puppy_getter = func() -> Node:
		asked[0] += 1
		return replacement
	_start_walk(r)
	assert_eq(asked[0], 1, "asked at the exit")
	assert_eq(r.state.get_flag(Outing.SNAPSHOT_FLAG)["bond"], 77.0, "the getter's puppy, not the fixed dog")
	replacement.free()
	r.free_all()


# --- Phases -------------------------------------------------------------------------------------

func test_a_discovery_flag_moves_to_exploring_on_each_rechecking_signal() -> void:
	for signal_name: String in ["dialogue_started", "dialogue_ended", "scene_changed"]:
		var r := _rig()
		r.state.flags[Outing.WALK_STARTED_FLAG] = true
		r.state.flags["walk.discovered.cat"] = true
		assert_eq(r.state.world_phase, "FIRST_EXIT", "%s: before" % signal_name)
		r.events.get(signal_name).emit("x")
		assert_eq(r.state.world_phase, "EXPLORING", "%s: the discovery advances the phase" % signal_name)
		assert_eq(r.phases, ["EXPLORING"], "%s: world_phase_changed once" % signal_name)
		r.free_all()


func test_a_flag_written_after_dialogue_ended_moves_to_exploring_on_the_next_tick() -> void:
	# The real order of a discovery: its dialogue ends, THEN Discovery.interact writes the flag (no later signal).
	var r := _rig()
	_start_walk(r)
	r.events.dialogue_ended.emit("walk.discovery.cat")
	assert_eq(r.state.world_phase, "FIRST_EXIT", "the flag is not written yet when the dialogue ends")
	r.state.flags["walk.discovered.cat"] = true
	assert_eq(r.state.world_phase, "FIRST_EXIT", "and writing it alone changes nothing")
	r.flow._process(0.0)
	assert_eq(r.state.world_phase, "EXPLORING", "the next tick sees it")
	assert_eq(r.phases, ["EXPLORING"], "once")
	r.flow._process(0.0)
	assert_eq(r.phases, ["EXPLORING"], "and the recheck is not repeated")
	r.free_all()


func test_reset_drops_a_pending_phase_recheck() -> void:
	var r := _rig()
	_start_walk(r)
	r.events.dialogue_ended.emit("x")
	r.flow.reset()
	r.state.flags["walk.discovered.cat"] = true
	r.flow._process(0.0)
	assert_eq(r.state.world_phase, "FIRST_EXIT", "a recheck asked for by the old session does not run in the new one")
	r.free_all()


func test_the_park_flag_moves_to_exploring() -> void:
	var r := _rig()
	_start_walk(r)
	assert_eq(r.state.world_phase, "FIRST_EXIT", "the exit alone is not a milestone")
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	r.events.dialogue_ended.emit("park.arrived")
	assert_eq(r.state.world_phase, "EXPLORING", "the park")
	assert_eq(r.phases, ["EXPLORING"], "once")
	r.free_all()


func test_a_milestone_before_the_first_exit_changes_nothing() -> void:
	var r := _rig()
	r.state.flags["walk.discovered.cat"] = true
	r.state.completed[Outing.ENCOUNTER_ID] = true
	r.events.dialogue_ended.emit("x")
	r.events.dialogue_started.emit("x")
	assert_eq(r.state.world_phase, "FIRST_EXIT", "milestones count only after the first exit")
	assert_eq(r.spy.calls.size(), 0, "set_phase is never called")
	r.free_all()


func test_the_exit_scene_change_itself_rechecks_the_phase() -> void:
	# A discovery flag that is already set when the (first) exit happens: walk_started is written first,
	# then the same signal's re-check sees the milestone.
	var r := _rig()
	r.state.flags["walk.discovered.frog"] = true
	_start_walk(r)
	assert_eq(r.state.world_phase, "EXPLORING", "recorded at the exit and advanced in the same signal")
	r.free_all()


func test_the_encounter_completing_first_goes_straight_to_later_walk() -> void:
	var r := _rig()
	var director := FakeDirector.new()
	r.flow.encounter_director = director
	_start_walk(r)
	r.state.completed[Outing.ENCOUNTER_ID] = true
	director.encounter_completed.emit(Outing.ENCOUNTER_ID, "greeted", PackedStringArray())
	assert_eq(r.state.world_phase, "LATER_WALK", "no EXPLORING step in between")
	assert_eq(r.phases, ["LATER_WALK"], "one change, the skipped phase never fires")
	assert_eq(r.spy.calls, ["LATER_WALK"], "one set_phase call")
	r.free_all()


func test_an_encounter_before_the_park_keeps_later_walk_when_the_park_comes() -> void:
	var r := _rig()
	var director := FakeDirector.new()
	r.flow.encounter_director = director
	_start_walk(r)
	r.state.completed[Outing.ENCOUNTER_ID] = true
	director.encounter_completed.emit(Outing.ENCOUNTER_ID, "greeted", PackedStringArray())
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	r.state.flags["walk.discovered.cat"] = true
	r.events.dialogue_ended.emit("park.arrived")
	r.events.scene_changed.emit("park")
	assert_eq(r.state.world_phase, "LATER_WALK", "never lowered to EXPLORING")
	assert_eq(r.phases, ["LATER_WALK"], "no second signal")
	assert_eq(r.spy.calls.size(), 1, "set_phase is not called for a non-advance")
	r.free_all()


func test_the_park_then_the_encounter_walks_up_one_phase_at_a_time() -> void:
	var r := _rig()
	var director := FakeDirector.new()
	r.flow.encounter_director = director
	_start_walk(r)
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	r.events.dialogue_started.emit("park.arrived")
	r.state.completed[Outing.ENCOUNTER_ID] = true
	director.encounter_completed.emit(Outing.ENCOUNTER_ID, "declined", PackedStringArray())
	assert_eq(r.phases, ["EXPLORING", "LATER_WALK"], "in order, once each")
	r.free_all()


func test_repeated_rechecks_call_set_phase_once_per_change() -> void:
	var r := _rig()
	_start_walk(r)
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	for i in 5:
		r.events.dialogue_started.emit("x")
		r.events.dialogue_ended.emit("x")
		r.events.scene_changed.emit("park")
	assert_eq(r.spy.calls, ["EXPLORING"], "one call")
	assert_eq(r.phases, ["EXPLORING"], "one signal")
	r.free_all()


func test_the_phase_never_lowers() -> void:
	var r := _rig()
	_start_walk(r)
	r.state.world_phase = "RETURN_HOME"
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	r.events.dialogue_ended.emit("x")
	assert_eq(r.state.world_phase, "RETURN_HOME", "a later phase is kept")
	assert_eq(r.spy.calls.size(), 0, "no set_phase call for a step back")
	assert_false(r.flow.refresh_phase(), "refresh_phase reports no change")
	r.free_all()


func test_refresh_phase_reports_a_change() -> void:
	var r := _rig()
	_start_walk(r)
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	assert_true(r.flow.refresh_phase(), "advanced")
	assert_false(r.flow.refresh_phase(), "then no change")
	r.free_all()


func test_a_fresh_game_state_and_the_real_writer_end_to_end() -> void:
	# A fresh GameState instance (not the autoload), the real WorldPhase built lazily by DayFlow.
	var gs: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	var seen: Array = []
	events.world_phase_changed.connect(func(p: String) -> void: seen.append(p))
	var flow: Node = DayFlow.new()
	flow.events = events
	flow.state = gs
	var dog := FakeDog.new()
	dog.state = gs.puppy
	flow.dog = dog
	_tree().root.add_child(flow)
	events.scene_changed.emit(NEIGHBORHOOD)
	assert_eq(gs.get_flag(Outing.WALK_STARTED_FLAG), true, "walk started on the fresh state")
	assert_eq((gs.get_flag(Outing.SNAPSHOT_FLAG) as Dictionary).size(), 5, "snapshot of the real PuppyState")
	gs.set_flag(Outing.ARRIVED_PARK_FLAG, true)
	events.dialogue_ended.emit("x")
	assert_eq(gs.world_phase, "EXPLORING", "the real WorldPhase wrote it")
	assert_eq(seen, ["EXPLORING"], "and emitted once")
	_tree().root.remove_child(flow)
	flow.free()
	dog.free()
	events.free()
	gs.free()


# --- Connections --------------------------------------------------------------------------------

func test_the_director_signal_is_connected_whenever_it_is_set() -> void:
	# Set before the node is in the tree.
	var early := _rig(true, false)
	var director_a := FakeDirector.new()
	early.flow.encounter_director = director_a
	_tree().root.add_child(early.flow)
	_start_walk(early)
	early.state.completed[Outing.ENCOUNTER_ID] = true
	director_a.encounter_completed.emit(Outing.ENCOUNTER_ID, "greeted", PackedStringArray())
	assert_eq(early.state.world_phase, "LATER_WALK", "a director set before entering the tree is heard")
	early.free_all()
	# Replaced while in the tree: the old one is dropped.
	var late := _rig()
	var old := FakeDirector.new()
	var fresh := FakeDirector.new()
	late.flow.encounter_director = old
	late.flow.encounter_director = fresh
	assert_eq(old.encounter_completed.get_connections().size(), 0, "the old director is disconnected")
	assert_eq(fresh.encounter_completed.get_connections().size(), 1, "the new one is connected once")
	late.free_all()


func test_connections_are_made_once_and_dropped_on_exit() -> void:
	var r := _rig()
	var director := FakeDirector.new()
	r.flow.encounter_director = director
	assert_eq(r.events.scene_changed.get_connections().size(), 1, "scene_changed: one connection")
	assert_eq(r.events.dialogue_started.get_connections().size(), 1, "dialogue_started: one")
	assert_eq(r.events.dialogue_ended.get_connections().size(), 1, "dialogue_ended: one")
	assert_eq(director.encounter_completed.get_connections().size(), 1, "encounter_completed: one")
	_tree().root.remove_child(r.flow)
	assert_eq(r.events.scene_changed.get_connections().size(), 0, "scene_changed dropped on exit")
	assert_eq(r.events.dialogue_started.get_connections().size(), 0, "dialogue_started dropped")
	assert_eq(r.events.dialogue_ended.get_connections().size(), 0, "dialogue_ended dropped")
	assert_eq(director.encounter_completed.get_connections().size(), 0, "encounter_completed dropped")
	_start_walk(r)
	assert_eq(r.state.get_flag(Outing.WALK_STARTED_FLAG), null, "an exited node hears nothing")
	# Re-entering connects once again, never twice.
	_tree().root.add_child(r.flow)
	_tree().root.remove_child(r.flow)
	_tree().root.add_child(r.flow)
	assert_eq(r.events.scene_changed.get_connections().size(), 1, "one connection after re-entry")
	assert_eq(director.encounter_completed.get_connections().size(), 1, "the director again, once")
	r.free_all()


func test_the_default_bus_is_the_events_autoload() -> void:
	var before: int = Events.scene_changed.get_connections().size()
	var state := FakeState.new()
	var flow: Node = DayFlow.new()
	flow.state = state
	flow.world_phase = SpyWorldPhase.new()  # never reached: this test emits only a house scene
	_tree().root.add_child(flow)
	assert_eq(Events.scene_changed.get_connections().size(), before + 1, "connected to the autoload bus")
	assert_eq(Events.dialogue_ended.is_connected(flow._on_dialogue_ended), true, "dialogue_ended too")
	Events.scene_changed.emit(Outing.HOUSE_SCENE_ID)  # the house: no first exit, no phase move
	assert_eq(state.writes.size(), 0, "heard the real bus, and a house entry writes nothing")
	_tree().root.remove_child(flow)
	assert_eq(Events.scene_changed.get_connections().size(), before, "disconnected on exit")
	assert_eq(Events.dialogue_ended.is_connected(flow._on_dialogue_ended), false, "dialogue_ended dropped")
	flow.free()


# --- Pause and session --------------------------------------------------------------------------

func test_a_paused_tree_advances_nothing_of_its_own() -> void:
	var r := _rig()
	r.flow.reset()
	await _tree().process_frame
	await _tree().process_frame
	var running: float = r.flow.get_session_seconds()
	assert_true(running > 0.0, "the session clock ticks while the tree runs (%s)" % running)
	r.flow.reset()
	var serial: int = r.flow.get_session_serial()
	_tree().paused = true
	for i in 6:
		await _tree().process_frame
	var paused_seconds: float = r.flow.get_session_seconds()
	_tree().paused = false
	assert_eq(paused_seconds, 0.0, "no tick reached the node while paused")
	assert_eq(r.flow.get_session_serial(), serial, "the serial is untouched")
	assert_eq(r.state.writes.size(), 0, "no flag was written")
	assert_eq(r.spy.calls.size(), 0, "no phase was set")
	await _tree().process_frame
	await _tree().process_frame
	assert_true(r.flow.get_session_seconds() > 0.0, "and it ticks again once unpaused")
	r.free_all()


## The documented coroutine pattern from day_flow.gd's header.
func _wait_then_log(flow: Node, log: Array) -> void:
	var serial: int = flow.get_session_serial()
	await _tree().process_frame
	if not flow._is_current(serial):
		return
	log.append("ran")


func test_reset_changes_the_serial_so_a_captured_coroutine_does_nothing() -> void:
	var r := _rig()
	var before: int = r.flow.get_session_serial()
	var log: Array = []
	_wait_then_log(r.flow, log)
	r.flow.reset()
	await _tree().process_frame
	await _tree().process_frame
	assert_true(r.flow.get_session_serial() != before, "reset changed the serial")
	assert_eq(log, [], "the coroutine captured before reset did nothing")
	_wait_then_log(r.flow, log)
	await _tree().process_frame
	await _tree().process_frame
	assert_eq(log, ["ran"], "a coroutine captured after reset still runs")
	r.free_all()


func test_reset_clears_session_state_but_not_game_flags_or_phase() -> void:
	var r := _rig()
	_start_walk(r)
	r.state.flags[Outing.ARRIVED_PARK_FLAG] = true
	r.flow.refresh_phase()
	await _tree().process_frame
	await _tree().process_frame
	r.flow.reset()
	assert_eq(r.flow.get_session_seconds(), 0.0, "the clock restarts")
	assert_eq(r.state.get_flag(Outing.WALK_STARTED_FLAG), true, "flags are GameState's, untouched")
	assert_eq(r.state.world_phase, "EXPLORING", "and so is the phase")
	r.free_all()


func test_the_serial_changes_when_the_tree_exits() -> void:
	var r := _rig()
	var before: int = r.flow.get_session_serial()
	_tree().root.remove_child(r.flow)
	assert_true(r.flow.get_session_serial() != before, "a coroutine resuming after the exit does nothing")
	r.free_all()


# --- Source scan --------------------------------------------------------------------------------

func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var path := dir.path_join(name)
		if da.current_is_dir():
			if not name.begins_with("."):
				out.append_array(_gd_files(path))
		elif name.ends_with(".gd"):
			out.append(path)
		name = da.get_next()
	da.list_dir_end()
	return out


## Non-comment lines (a line whose first non-space character is `#` is a comment).
func _code_lines(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if not line.strip_edges().begins_with("#"):
			out.append(line)
	return out


func test_day_scripts_never_assign_the_world_phase() -> void:
	var files := _gd_files(DAY_DIR)
	assert_true(files.size() >= 6, "the scan found the day scripts (%d)" % files.size())
	assert_has(files, "res://scripts/day/day_flow.gd", "the scan includes day_flow.gd")
	var assign := RegEx.create_from_string("\\.world_phase\\s*(\\+|-)?=(?!=)")
	var set_call := RegEx.create_from_string("set\\(\\s*[\"']world_phase[\"']")
	for path in files:
		for line in _code_lines(path):
			assert_true(assign.search(line) == null, "%s assigns a .world_phase: %s" % [path, line.strip_edges()])
			assert_true(set_call.search(line) == null, "%s sets world_phase by name: %s" % [path, line.strip_edges()])


func test_day_flow_writes_the_phase_only_through_set_phase() -> void:
	var calls := 0
	for line in _code_lines("res://scripts/day/day_flow.gd"):
		if line.contains("set_phase"):
			calls += 1
	assert_eq(calls, 1, "exactly one set_phase call site in day_flow.gd")


func test_day_scripts_use_no_timer_or_bare_frame_wait() -> void:
	for path in _gd_files(DAY_DIR):
		for line in _code_lines(path):
			assert_false(line.contains("create_timer"), "%s uses create_timer: %s" % [path, line.strip_edges()])
			assert_false(line.contains("process_frame"), "%s awaits process_frame: %s" % [path, line.strip_edges()])
