## encounter-emma-cooper T12: the EncounterController's staging (conversation -> Emma's walk,
## Cooper's setup, the blocked-staging fallback), with the REAL controllers through the shared
## fixture (tests/encounter/encounter_fixture.gd). Nothing is mocked. GameState is restored by
## EncounterFixture.dispose in every test. Every await has a frame or time budget.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")

const ENCOUNTER: String = "encounter"
const GREET: String = "A gradual greeting sounds good"
const WATCH: String = "Let's just watch from a distance"
const WATCH_HERE: String = "Let's watch from here"
const GOODBYE: String = "Let's say goodbye"
const STAGING_LINE: String = "Let's give them some room first. Come on, Cooper!"
const NO_ROOM_LINE: String = "Oh, there isn't much room around here for them to meet."
const BUDGET_S: float = 12.0


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _controller(f: Dictionary, extra: Dictionary = {}) -> EncounterController:
	var c: EncounterController = EncounterController.new()
	c.name = "TestEncounterController"
	_tree().root.add_child(c)
	var args: Dictionary = {
		"world": f["world"], "emma": f["emma"], "cooper": f["cooper"], "puppy": f["puppy"],
		"player": f["player"], "router": f["router"], "ui": f["ui"],
	}
	args.merge(extra, true)
	assert_true(c.setup(args), "the controller set up")
	return c


func _end(f: Dictionary, c: Node) -> void:
	if is_instance_valid(c):
		c.free()
	await EncounterFixture.dispose(f)


func _has_lock() -> bool:
	return GameState.get_input_lock_reasons().has(ENCOUNTER)


func _cell(actor: Node) -> Vector2i:
	return (actor.call("get_mover") as GridMover).cell


## A copy of the shipped encounter data with `staging` keys overridden.
func _db_with(staging: Dictionary) -> EncounterDB:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_ENCOUNTER))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_TUNING))
	for key: String in staging:
		tuning["staging"][key] = staging[key]
	var db: EncounterDB = EncounterDB.from_data(shipped, tuning)
	assert_eq(db.get_errors(), PackedStringArray(), "the modified data loads cleanly")
	return db


## Records every cell `mover` steps to (step_started), in order, plus a stamp of each start.
func _record(mover: GridMover, cells: Array[Vector2i], times: Array[int]) -> void:
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void:
		cells.append(to)
		times.append(Time.get_ticks_msec())
		if cells.size() > 1:
			pass
		assert_eq(WorldGrid.manhattan(from, to), 1, "every recorded step is one adjacent cell"))


## Presses E, picks `choice` in Emma's conversation and drives the UI until `done` (budgeted).
func _start(f: Dictionary, choice: String, extra_picks: Array[String], done: Callable) -> Array[String]:
	EncounterFixture.press_e(f)
	var picks: Array[String] = [choice]
	picks.append_array(extra_picks)
	return await EncounterFixture.drive_ui(self, f["ui"], picks, done, BUDGET_S)


func _phase(c: EncounterController, name: String) -> Callable:
	return func() -> bool: return c.get_phase_name() == name


## A static occupant registered on the grid (a Node2D in the world).
func _blocker(f: Dictionary, cell: Vector2i) -> Node2D:
	var node: Node2D = Node2D.new()
	node.name = "Blocker%d_%d" % [cell.x, cell.y]
	(f["world"] as Node).add_child(node)
	assert_true((f["grid"] as WorldGrid).occupy(node, cell), "blocker placed on %s" % [cell])
	return node


func _free_blocker(f: Dictionary, node: Node2D) -> void:
	if is_instance_valid(node):
		(f["grid"] as WorldGrid).vacate(node)
		node.free()


## Everything a finished, successful staging must leave behind.
func _assert_staged(f: Dictionary, c: EncounterController, label: String) -> void:
	var res: Dictionary = c.get_stage_result()
	assert_false(res.is_empty(), label + ": a stage record is kept")
	assert_eq(_cell(f["emma"]), res["emma_cell"], label + ": Emma stands on emma_cell")
	assert_eq(_cell(f["cooper"]), res["cooper_start"], label + ": Cooper stands on cooper_start")
	assert_true(f["cooper"].is_held(), label + ": Cooper is held")
	assert_true(WorldGrid.manhattan(_cell(f["puppy"]), _cell(f["cooper"])) >= 5,
			label + ": the dogs start at least observe_min apart")
	assert_false(_has_lock(), label + ": the encounter lock is popped")
	assert_false(c.holds_lock(), label + ": the controller no longer holds it")
	assert_false(f["puppy"].is_held(), label + ": the puppy is released")
	assert_true(f["puppy"].follow.is_bound(), label + ": the puppy is bound again")
	assert_true(f["puppy"].follow.get_leader() == f["player_mover"], label + ": ... to the player")
	assert_true(f["player_mover"].swap_partner == null, label + ": no swap partner")
	assert_true(c.is_no_swap(), label + ": the no-swap guard is on")
	assert_true(f["emma"].is_controlled(), label + ": Emma stays controlled")
	assert_true(c.get_session().get_history()["staged"], label + ": history.staged")


## Runs the conversation with `choice` until `stop`; `seen` collects the dialogue texts on screen.
func _drive(f: Dictionary, choice: String, extra: Array[String], stop: Callable,
		seen: Array[String]) -> Array[String]:
	var ui: Node = f["ui"]
	var watcher: Callable = func() -> bool:
		if is_instance_valid(ui) and ui.is_dialogue_open():
			var text: String = str(ui.get_current_line().get("text", ""))
			if seen.is_empty() or seen[seen.size() - 1] != text:
				seen.append(text)
		return stop.call()
	return await _start(f, choice, extra, watcher)


func _menu_open(f: Dictionary) -> Callable:
	return func() -> bool:  # the no_room menu (not the conversation's own)
		return f["ui"].is_choice_open() and f["ui"].get_choice_options().has(WATCH_HERE)


# --- A successful staging ------------------------------------------------------------------------

func test_greet_stages_from_the_park_bench_with_no_teleport() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"step_time": 0.1, "dogs_tick": true})
	assert_true(f["ok"], "fixture built")
	var c: EncounterController = _controller(f)
	var emma_cells: Array[Vector2i] = []
	var emma_times: Array[int] = []
	_record(f["emma"].get_mover(), emma_cells, emma_times)
	var cooper_held: Array[bool] = []
	var covered: Array[bool] = []
	f["emma"].get_mover().step_started.connect(func(_from: Vector2i, _to: Vector2i) -> void:
		cooper_held.append(f["cooper"].is_held())
		covered.append(_has_lock() and f["puppy"].is_held()))
	var seen: Array[String] = []
	var start: Vector2i = _cell(f["emma"])
	var left: Array[String] = await _drive(f, GREET, [] as Array[String], _phase(c, "GREETING"), seen)
	assert_eq(left, [] as Array[String], "every pick used")
	assert_eq(c.get_phase_name(), "GREETING", "greet -> GREETING")
	assert_true(seen.has(STAGING_LINE), "the player saw Emma's staging line")
	_assert_staged(f, c, "greet")
	var path: Array = c.get_stage_result()["path"]
	assert_false(path.is_empty(), "this start needs a walk")
	assert_eq(emma_cells.size(), path.size(), "one step per path cell")
	for i: int in mini(emma_cells.size(), path.size()):
		assert_eq(emma_cells[i], path[i], "step %d went to the path cell" % i)
	var previous: Vector2i = start
	for cell: Vector2i in emma_cells:
		assert_eq(WorldGrid.manhattan(previous, cell), 1, "no jump from %s to %s" % [previous, cell])
		previous = cell
	for i: int in range(1, emma_times.size()):
		assert_true(emma_times[i] - emma_times[i - 1] >= 80, "her step time (0.1 s) was respected")
	assert_false(cooper_held.has(true), "Cooper stayed a bound follower while she walked")
	assert_false(covered.has(false), "the lock and the held puppy covered every step")
	await _end(f, c)


## Integration (playtest-1): the same staging at Emma's SHIPPED pace (data/npcs/emma.json, 0.30 s per
## tile, npc-m2 A-021), which the other tests speed up. Every mover runs at that pace here.
func test_greet_stages_at_emmas_shipped_pace() -> void:
	var pace: float = float(NpcDB.load_default().get_def("emma")["step_time_s"])
	assert_eq(pace, 0.30, "the shipped pace")
	var f: Dictionary = await EncounterFixture.build(self, {"step_time": pace, "dogs_tick": true})
	assert_true(f["ok"], "fixture built")
	var c: EncounterController = _controller(f)
	var emma_cells: Array[Vector2i] = []
	var emma_times: Array[int] = []
	_record(f["emma"].get_mover(), emma_cells, emma_times)
	var seen: Array[String] = []
	var left: Array[String] = await _drive(f, GREET, [] as Array[String], _phase(c, "GREETING"), seen)
	assert_eq(left, [] as Array[String], "every pick used")
	assert_eq(c.get_phase_name(), "GREETING", "greet -> GREETING at the slow pace")
	_assert_staged(f, c, "slow greet")
	assert_false(emma_cells.is_empty(), "this start needs a walk")
	for i: int in range(1, emma_times.size()):
		assert_true(emma_times[i] - emma_times[i - 1] >= 250, "her 0.30 s step time was respected")
	await _end(f, c)


func test_watch_stages_into_observing() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	var left: Array[String] = await _drive(f, WATCH, [] as Array[String], _phase(c, "OBSERVING"),
			[] as Array[String])
	assert_eq(left, [] as Array[String])
	assert_eq(c.get_phase_name(), "OBSERVING", "watch -> OBSERVING")
	_assert_staged(f, c, "watch")
	assert_false(c.get_session().get_history()["watch_only"], "a staged watch is not watch-only")
	await _end(f, c)


func test_mid_leg_start_stages() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true,
			"emma_cell": Vector2i(8, 16), "player_cell": Vector2i(7, 16), "puppy_cell": Vector2i(6, 16)})
	assert_true(f["ok"], "fixture built")
	var c: EncounterController = _controller(f)
	await _drive(f, GREET, [] as Array[String], _phase(c, "GREETING"), [] as Array[String])
	assert_eq(c.get_phase_name(), "GREETING", "a mid-leg start stages")
	_assert_staged(f, c, "mid-leg")
	await _end(f, c)


func test_a_second_stage_while_one_runs_is_ignored() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"step_time": 0.05, "dogs_tick": true})
	var c: EncounterController = _controller(f)
	var cells: Array[Vector2i] = []
	var times: Array[int] = []
	_record(f["emma"].get_mover(), cells, times)
	var stop: Callable = func() -> bool:
		if c.is_staging() and not cells.is_empty():
			c._stage("watch")  # a second request in the middle of the walk
		return c.get_phase_name() == "GREETING"
	await _start(f, GREET, [] as Array[String], stop)
	assert_eq(c.get_phase_name(), "GREETING", "the first stage finished")
	assert_eq(cells.size(), c.get_stage_result()["path"].size(), "no second walk ran")
	await _end(f, c)


# --- Blocked walks -------------------------------------------------------------------------------

func test_blocked_first_cell_retries_then_replans_around_it() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	var first: Vector2i = c._find_stage([])["path"][0]
	var blocker: Node2D = _blocker(f, first)
	var cells: Array[Vector2i] = []
	var times: Array[int] = []
	_record(f["emma"].get_mover(), cells, times)
	var seen_at: Array[int] = []
	var seen: Array[String] = []
	var stop: Callable = func() -> bool:
		if seen_at.is_empty() and seen.has(STAGING_LINE) and not f["ui"].is_dialogue_open():
			seen_at.append(Time.get_ticks_msec())
		return c.get_phase_name() == "GREETING"
	await _drive(f, GREET, [] as Array[String], stop, seen)
	assert_eq(c.get_phase_name(), "GREETING", "the re-plan found a way around the blocker")
	_assert_staged(f, c, "re-planned")
	assert_false(cells.has(first), "Emma never stepped onto the blocked cell")
	assert_true(c.get_stage_result()["path"][0] != first, "the new path starts elsewhere")
	assert_false(seen_at.is_empty() or times.is_empty(), "the walk started")
	if not seen_at.is_empty() and not times.is_empty():
		assert_true(times[0] - seen_at[0] >= 550,
				"two retries 0.3 s apart came first (%d ms)" % (times[0] - seen_at[0]))
	_free_blocker(f, blocker)
	await _end(f, c)


func test_blocked_walk_and_blocked_replan_falls_back_to_the_no_room_menu() -> void:
	# Cooper is parked away from Emma's neighbors (the leader swaps with an idle follower, so a
	# neighbor Cooper would be a way out). Every other free neighbor of Emma holds a blocker.
	var f: Dictionary = await EncounterFixture.build(self, {"cooper_cell": Vector2i(14, 18)})
	var c: EncounterController = _controller(f)
	var emma_start: Vector2i = _cell(f["emma"])
	var blockers: Array[Node2D] = []
	for dir: Vector2i in WorldGrid.DIRECTIONS_4:
		var cell: Vector2i = emma_start + dir
		if not (f["grid"] as WorldGrid).is_blocked(cell):
			blockers.append(_blocker(f, cell))
	assert_false(blockers.is_empty(), "something to block")
	var cooper_start: Vector2i = _cell(f["cooper"])
	var seen: Array[String] = []
	await _drive(f, GREET, [] as Array[String], _menu_open(f), seen)
	assert_true(f["ui"].is_choice_open(), "the no_room menu opened")
	assert_true(seen.has(NO_ROOM_LINE), "Emma said there is no room")
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([WATCH_HERE, GOODBYE]), "only watch here and goodbye")
	assert_eq(c.get_phase_name(), "SETUP")
	assert_eq(_cell(f["emma"]), emma_start, "Emma never moved")
	assert_eq(_cell(f["cooper"]), cooper_start, "Cooper never moved")
	assert_false(f["cooper"].is_held(), "Cooper is released")
	assert_false(f["puppy"].is_held(), "the puppy is released")
	assert_true(f["puppy"].follow.is_bound(), "the puppy follows the player again")
	assert_false(_has_lock(), "the lock is popped")
	assert_false(c.holds_lock())
	assert_true(f["emma"].is_controlled(), "Emma stays controlled")
	assert_true(c.is_no_swap(), "no-swap stays on")
	assert_true(f["player_mover"].swap_partner == null, "no swap partner")
	assert_true(c.get_stage_result().is_empty(), "nothing recorded")
	assert_false(c.get_session().get_history()["staged"], "history.staged is false")
	for node: Node2D in blockers:
		_free_blocker(f, node)
	await _end(f, c)


func test_cooper_blocked_from_his_start_cell_aborts_to_the_fallback() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	var stage: Dictionary = c._find_stage([])
	var blocker: Node2D = _blocker(f, stage["cooper_start"])
	var seen: Array[String] = []
	await _drive(f, GREET, [] as Array[String], _menu_open(f), seen)
	assert_true(f["ui"].is_choice_open(), "the no_room menu opened")
	assert_true(seen.has(STAGING_LINE), "the walk had started")
	assert_true(seen.has(NO_ROOM_LINE), "then Emma said there is no room")
	assert_eq(c.get_phase_name(), "SETUP")
	assert_eq(_cell(f["emma"]), stage["emma_cell"], "Emma stands where she walked")
	assert_true(f["emma"].is_controlled(), "she stays controlled")
	assert_false(f["cooper"].is_held(), "Cooper is released")
	assert_false(f["puppy"].is_held(), "the puppy is released")
	assert_true(f["puppy"].follow.is_bound(), "the puppy follows the player again")
	assert_false(_has_lock(), "the lock is popped")
	assert_true(c.get_stage_result().is_empty(), "nothing recorded")
	assert_true(c.is_no_swap(), "no-swap stays on")
	assert_true(f["player_mover"].swap_partner == null, "no swap partner")
	_free_blocker(f, blocker)
	await _end(f, c)


func test_start_check_failure_aborts() -> void:
	# Cooper reaches his start cell, but the (held) puppy is snapped closer than observe_min while
	# Emma walks: the distance check fails and the stage is abandoned.
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	var placed: Array[bool] = [false]
	f["emma"].get_mover().step_finished.connect(func(cell: Vector2i) -> void:
		if placed[0] or c._last_found.is_empty() or cell != c._last_found["emma_cell"]:
			return
		var start: Vector2i = c._last_found["cooper_start"]
		for offset: Vector2i in [Vector2i(-2, 0), Vector2i(-1, 1), Vector2i(0, 2), Vector2i(0, -2),
				Vector2i(2, 0), Vector2i(-1, -1)]:
			if f["puppy"].get_mover().place(start + offset):
				placed[0] = true
				return)
	var seen: Array[String] = []
	await _drive(f, GREET, [] as Array[String], _menu_open(f), seen)
	assert_true(placed[0], "the held puppy was moved next to Cooper's start cell")
	assert_true(f["ui"].is_choice_open(), "ended on the no_room menu")
	assert_true(seen.has(NO_ROOM_LINE), "Emma said there is no room")
	assert_eq(c.get_phase_name(), "SETUP")
	assert_false(f["cooper"].is_held(), "Cooper released")
	assert_false(f["puppy"].is_held(), "puppy released")
	assert_false(_has_lock(), "lock popped")
	assert_true(c.get_stage_result().is_empty(), "nothing recorded")
	await _end(f, c)


# --- No stage at all -----------------------------------------------------------------------------

func _no_stage_setup(f: Dictionary, choice: String) -> EncounterController:
	var c: EncounterController = _controller(f, {"db": _db_with({"observe_min": 60})})
	var seen: Array[String] = []
	await _drive(f, choice, [] as Array[String], _menu_open(f), seen)
	assert_true(seen.has(NO_ROOM_LINE), "Emma said there is no room")
	return c


func test_no_stage_moves_nothing_and_offers_watch_here_or_goodbye() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var cells: Dictionary = {}
	for key: String in ["emma", "cooper", "puppy"]:
		cells[key] = _cell(f[key])
	var player_cell: Vector2i = f["player_mover"].cell
	var c: EncounterController = await _no_stage_setup(f, GREET)
	assert_true(f["ui"].is_choice_open(), "the menu is open")
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([WATCH_HERE, GOODBYE]), "no contact offered")
	for key: String in ["emma", "cooper", "puppy"]:
		assert_eq(_cell(f[key]), cells[key], key + " did not move")
	assert_eq(f["player_mover"].cell, player_cell, "the player did not move")
	assert_false(f["puppy"].is_held(), "the puppy was never held")
	assert_false(f["cooper"].is_held(), "Cooper was never held")
	assert_false(_has_lock(), "no lock was needed")
	assert_true(c.is_no_swap(), "the no-swap guard is on")
	assert_eq(c.get_phase_name(), "SETUP")
	await _end(f, c)


func test_no_stage_watch_here_observes_with_no_swap_still_on() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = await _no_stage_setup(f, GREET)
	await EncounterFixture.drive_ui(self, f["ui"], [WATCH_HERE] as Array[String], _phase(c, "OBSERVING"))
	assert_eq(c.get_phase_name(), "OBSERVING", "watch here -> OBSERVING")
	var history: Dictionary = c.get_session().get_history()
	assert_true(history["watch_only"], "history.watch_only")
	assert_false(history["staged"], "never staged")
	assert_true(c.is_no_swap(), "no-swap stays on")
	assert_true(f["player_mover"].swap_partner == null, "no swap partner")
	assert_false(_has_lock(), "no lock")
	assert_false(c._has_room_behind(), "no stage, no room behind")
	await EncounterFixture.drive_ui(self, f["ui"], [], func() -> bool: return not f["ui"].is_dialogue_open())
	await _end(f, c)


func test_no_stage_goodbye_resolves() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var cells: Dictionary = {}
	for key: String in ["emma", "cooper", "puppy"]:
		cells[key] = _cell(f[key])
	var c: EncounterController = await _no_stage_setup(f, WATCH)
	await EncounterFixture.drive_ui(self, f["ui"], [GOODBYE] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	assert_true(c.get_session().is_resolved(), "goodbye resolved the encounter")
	assert_true(c.get_session().get_state() in [EncounterSession.RESOLUTION, EncounterSession.COMPLETE],
			"the session reached its end")
	assert_true(c.get_session().get_history()["ended"], "history.ended")
	for key: String in ["emma", "cooper", "puppy"]:
		assert_eq(_cell(f[key]), cells[key], key + " never moved for a stage")
	await _end(f, c)


# --- _has_room_behind ----------------------------------------------------------------------------

func test_has_room_behind_follows_emmas_current_cell() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	assert_false(c._has_room_behind(), "no stage yet")
	await _drive(f, GREET, [] as Array[String], _phase(c, "GREETING"), [] as Array[String])
	assert_eq(c.get_phase_name(), "GREETING")
	var res: Dictionary = c.get_stage_result()
	var axis: Vector2i = res["axis"]
	var here: Vector2i = _cell(f["emma"])
	assert_true(c._has_room_behind(), "free cells behind the stage cell")
	var blocker: Node2D = _blocker(f, here + axis)
	assert_false(c._has_room_behind(), "an occupied cell behind her: no room")
	_free_blocker(f, blocker)
	assert_true(c._has_room_behind(), "free again")
	# After she steps back one cell, 'behind' is measured from where she stands now.
	assert_true(f["emma"].control_step(axis), "Emma stepped back")
	await EncounterFixture.settle(f)
	assert_eq(_cell(f["emma"]), here + axis)
	assert_true(c._has_room_behind(), "the cell behind her new cell is free")
	var farther: Node2D = _blocker(f, here + axis * 2)
	assert_false(c._has_room_behind(), "blocked behind her new cell")
	_free_blocker(f, farther)
	await _end(f, c)
