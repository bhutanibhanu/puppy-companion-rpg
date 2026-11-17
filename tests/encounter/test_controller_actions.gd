## encounter-emma-cooper T14: the EncounterController's actions, with the REAL controllers through the
## shared fixture (tests/encounter/encounter_fixture.gd): Give them more room (Emma explains, then leads
## Cooper back with the steps interleaved so he never leaves his lead, and the separation LASTS), Ask
## Emma to hold Cooper, the overwhelm and the recovery menu, the brief contact, the safe retreat with the
## swap off, End from every state, and one full flow per outcome checked against the stat table.
## Nothing is mocked: the greeting is reached through the real staging (E on Emma, the real menu picks)
## and the player's real steps. GameState is restored by EncounterFixture.dispose. Every await has a
## frame or time budget.
##
## Geometry of the default fixture (the staging is deterministic): Emma ends on (16, 15) with the stage
## axis EAST, Cooper starts on (16, 14), the player stands on (13, 16) and the puppy on (12, 16), so
## walking EAST along row 16 brings the puppy into Cooper's approach zone and then the close zone.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

const ENCOUNTER: String = "encounter"
const GREET: String = "A gradual greeting sounds good"
const WATCH: String = "Let's just watch from a distance"
const CONTINUE: String = "Continue slowly"
const GIVE_ROOM: String = "Give them more room"
const ASK: String = "Ask Emma to hold Cooper"
const END: String = "End"
const TIER_0: Dictionary = {}
const TIER_1: Dictionary = {"stress": 60.0}
const TIER_2: Dictionary = {"stress": 60.0, "confidence": 30.0}
## Open ground with no fence between the dogs (the default geometry has one: see the wall test).
const OPEN: Dictionary = {"player_cell": Vector2i(8, 16), "puppy_cell": Vector2i(7, 16)}
const START_PLAYER: Vector2i = Vector2i(13, 16)
const START_PUPPY: Vector2i = Vector2i(12, 16)
const BUDGET_S: float = 12.0
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]
## The stat table of tuning.json, written out here on purpose (not read from the data file).
const TABLE: Dictionary = {
	"POSITIVE_GREETING": {"confidence": 4, "social_comfort": 5, "bond": 1, "energy": -4},
	"CALM_OBSERVATION": {"confidence": 2, "social_comfort": 1, "stress": -2},
	"SUCCESSFUL_INTERVENTION": {"bond": 4, "stress": -3, "confidence": 1},
	"OVERWHELMED": {"stress": 8, "confidence": -3, "social_comfort": -3},
	"OVERWHELMED_RECOVERED": {"stress": 3, "confidence": -1, "social_comfort": -1, "bond": 1},
}

# Per-frame sampling (see _sample_start).
var _sample_f: Dictionary = {}
var _sample_c: EncounterController = null
var _frames: int = 0
var _lead_max: int = 0
var _log: String = ""  # "E" Emma step started, "C" Cooper step started, in order
var _hooks: Array = []  # [mover, callable] pairs connected by _sample_start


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
	_sample_stop()
	if is_instance_valid(c):
		c.free()
	await EncounterFixture.dispose(f)


func _has_lock() -> bool:
	return GameState.get_input_lock_reasons().has(ENCOUNTER)


func _cell(actor: Node) -> Vector2i:
	return (actor.call("get_mover") as GridMover).cell


func _dist(a: Node, b: Node) -> int:
	return WorldGrid.manhattan(_cell(a), _cell(b))


func _phase(c: EncounterController, name: String) -> Callable:
	return func() -> bool: return c.get_phase_name() == name


func _menu_open(f: Dictionary) -> bool:
	return f["ui"].is_choice_open()


func _lead_reach() -> int:
	return int(EncounterDB.load_default().get_tuning("staging")["lead_reach"])


func _step_back_cells() -> int:
	return int(EncounterDB.load_default().get_tuning("staging")["step_back_cells"])


## E on Emma, the conversation, `choice`, then the staging, until the session reaches `phase`.
func _start(f: Dictionary, c: EncounterController, choice: String, phase: String) -> void:
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [choice] as Array[String],
			_phase(c, phase), BUDGET_S)
	assert_eq(left, [] as Array[String], "every pick used")
	assert_eq(c.get_phase_name(), phase, "the staging reached " + phase)


## A staged encounter with a puppy of `temperament` and `stats`. Returns {f, c}.
func _staged(stats: Dictionary, temperament: String = "curious", choice: String = GREET,
		options: Dictionary = {}) -> Dictionary:
	var build: Dictionary = {"dogs_tick": true}
	build.merge(options, true)
	var f: Dictionary = await EncounterFixture.build(self, build)
	assert_true(f["ok"], "fixture built")
	GameState.puppy.temperament_id = temperament
	for stat: String in stats:
		GameState.puppy.set_stat(stat, float(stats[stat]))
	var c: EncounterController = _controller(f)
	await _start(f, c, choice, "GREETING" if choice == GREET else "OBSERVING")
	return {"f": f, "c": c}


## Real player steps in `dir` until a menu is open (a checkpoint, once its beats ran). True when open.
func _walk_to_menu(f: Dictionary, c: EncounterController, dir: Vector2i = Vector2i.RIGHT, max_steps: int = 14) -> bool:
	for i: int in max_steps:
		if _menu_open(f):
			return true
		await EncounterFixture.step_player(f, dir)
		await EncounterFixture.wait_frames(self, 2)
		if c.is_busy():  # a checkpoint began: let its beats run
			await EncounterFixture.wait_until(self, func() -> bool: return _menu_open(f), 6.0)
	return _menu_open(f)


## Picks `label` in the open menu with the real key actions. True when it was on the menu.
func _pick(f: Dictionary, label: String) -> bool:
	await EncounterFixture.wait_frames(self, 2)  # the UI ignores input in the frame a menu opened
	var ui: Node = f["ui"]
	var index: int = ui.get_choice_options().find(label) if ui.is_choice_open() else -1
	if index < 0:
		return false
	for i: int in index:
		ui.handle_action(&"move_down")
	ui.handle_action(&"confirm")
	await EncounterFixture.wait_frames(self, 2)
	return true


## Dismisses every line until the controller is free again (or `extra` is true), within the budget.
func _dismiss_until_free(f: Dictionary, c: EncounterController) -> void:
	await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
			func() -> bool: return not c.is_busy() and not _menu_open(f), BUDGET_S)


## After a pick that resumes movement: the menu is closed and the controller is free again.
func _resumed(f: Dictionary, c: EncounterController) -> bool:
	return await EncounterFixture.wait_until(self, func() -> bool:
		return not c.is_busy() and not _menu_open(f), 3.0)


## Ends the encounter with End from the open menu (or from Space), through to teardown.
func _finish(f: Dictionary, c: EncounterController) -> void:
	if not _menu_open(f):
		assert_true(c.request_menu(), "Space opened the menu to end the encounter")
		await EncounterFixture.wait_frames(self, 2)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [END] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	assert_eq(left, [] as Array[String], "End was used")
	assert_true(c.is_torn_down(), "the encounter ended")


## The player and the puppy are put back where they started (a teleport on purpose: with the swap off
## the player cannot walk back through the puppy that trails behind, and the walk back is not under
## test where this is used).
func _walk_back(f: Dictionary) -> void:
	assert_true(f["puppy"].get_mover().place(START_PUPPY), "the puppy stands back")  # first: it may trail on the player's start
	assert_true(f["player_mover"].place(START_PLAYER, Vector2i.RIGHT), "the player stands back")
	f["puppy"].follow.reset()
	await EncounterFixture.wait_frames(self, 3)


func _sample_start(f: Dictionary, c: EncounterController) -> void:
	_sample_stop()
	_sample_f = f
	_sample_c = c
	_frames = 0
	_lead_max = 0
	_log = ""
	var on_emma: Callable = func(_from: Vector2i, _to: Vector2i) -> void: _log += "E"
	var on_cooper: Callable = func(_from: Vector2i, _to: Vector2i) -> void: _log += "C"
	f["emma"].get_mover().step_started.connect(on_emma)
	f["cooper"].get_mover().step_started.connect(on_cooper)
	_hooks = [[f["emma"].get_mover(), on_emma], [f["cooper"].get_mover(), on_cooper]]
	if not _tree().process_frame.is_connected(_on_frame):
		_tree().process_frame.connect(_on_frame)


func _sample_stop() -> void:
	if _tree().process_frame.is_connected(_on_frame):
		_tree().process_frame.disconnect(_on_frame)
	for pair: Array in _hooks:
		if is_instance_valid(pair[0]) and pair[0].step_started.is_connected(pair[1]):
			pair[0].step_started.disconnect(pair[1])
	_hooks = []
	_sample_f = {}
	_sample_c = null


## Every frame: Cooper's distance to Emma (both movers' cells).
func _on_frame() -> void:
	var f: Dictionary = _sample_f
	if f.is_empty() or not is_instance_valid(f["cooper"]) or not is_instance_valid(f["emma"]):
		return
	_frames += 1
	_lead_max = maxi(_lead_max, _dist(f["cooper"], f["emma"]))


func _stats() -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = GameState.puppy.get_stat(stat)
	return out


## before + table delta, clamped to the stat's bounds.
func _expected(before: Dictionary, key: String) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = clampf(float(before[stat]) + float(TABLE[key].get(stat, 0)),
				GameState.puppy.get_min(stat), GameState.puppy.get_max(stat))
	return out


## Collects the controller's `completed` emissions.
func _watch_completed(c: EncounterController) -> Array:
	var seen: Array = []
	c.completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		seen.append([id, outcome, Array(tags)]))
	return seen


# --- 1. Give them more room ----------------------------------------------------------------------

func test_give_room_emma_explains_then_leads_cooper_back_and_it_lasts() -> void:
	var s: Dictionary = await _staged(TIER_0)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await _walk_to_menu(f, c), "the approach checkpoint opened")
	assert_true(f["ui"].get_choice_options().has(GIVE_ROOM), "Give them more room is offered (Emma has room)")
	var axis: Vector2i = c.get_stage_result()["axis"]
	var emma0: Vector2i = _cell(f["emma"])
	var cooper0: Vector2i = _cell(f["cooper"])
	var puppy0: Vector2i = _cell(f["puppy"])
	var heel: Vector2i = cooper0 - emma0
	var d0: int = WorldGrid.manhattan(puppy0, cooper0)
	_sample_start(f, c)
	assert_true(await _pick(f, GIVE_ROOM), "Give them more room was picked")
	# Emma explains first: her line is on screen and nobody has moved yet.
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return f["ui"].get_dialogue_id() == "emma_cooper.give_room", 2.0), "Emma's explanation is shown")
	assert_true("room" in str(f["ui"].get_current_line().get("text", "")), "... and it says what she does")
	assert_eq(_cell(f["emma"]), emma0, "Emma has not moved while she explains")
	assert_eq(_cell(f["cooper"]), cooper0, "Cooper has not moved while she explains")
	assert_eq(_log, "", "no step during the explanation")
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c), "movement resumed")
	# The movement: straight away from the puppy by step_back_cells, Cooper beside her at the same heel.
	var moved: int = WorldGrid.manhattan(_cell(f["emma"]), emma0)
	assert_eq(moved, _step_back_cells(), "Emma took step_back_cells steps")
	assert_eq(_cell(f["emma"]), emma0 + axis * moved, "... straight away from the puppy along the axis")
	assert_eq(_cell(f["cooper"]) - _cell(f["emma"]), heel, "Cooper stands at the same heel position")
	assert_true(_frames > 10, "the lead was sampled on many frames (%d)" % _frames)
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	assert_false(_log.contains("EE"), "Emma never took two steps before Cooper caught up: " + _log)
	assert_eq(_log.count("E"), moved, "one Emma step start per cell")
	assert_true(_log.count("C") >= moved, "Cooper stepped with every Emma step")
	var d1: int = _dist(f["puppy"], f["cooper"])
	assert_eq(d1, d0 + moved, "the puppy to Cooper distance grew by the cells moved")
	assert_true(f["emma"].is_controlled(), "Emma stays controlled")
	assert_true(f["cooper"].is_held(), "Cooper stays held")
	assert_eq(c.get_session().get_cooper_state(), "SETTLED", "Cooper settled")
	assert_eq(c.get_stage_result()["emma_cell"], _cell(f["emma"]), "the stored stage follows Emma")
	assert_false(c.holds_lock() or _has_lock(), "the lock is popped")
	assert_eq(c.get_phase_name(), "GREETING")
	# It LASTS: 3 s of waiting, in real time.
	var emma1: Vector2i = _cell(f["emma"])
	var cooper1: Vector2i = _cell(f["cooper"])
	var deadline: int = Time.get_ticks_msec() + 3000
	var min_d: int = d1
	while Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		min_d = mini(min_d, _dist(f["puppy"], f["cooper"]))
	assert_eq(min_d, d1, "the distance stayed for 3 s")
	assert_eq(_cell(f["emma"]), emma1, "Emma stayed")
	assert_eq(_cell(f["cooper"]), cooper1, "Cooper stayed")
	assert_true(f["emma"].is_controlled() and f["cooper"].is_held(), "still controlled and held")
	# ... and while the player walks away and the puppy follows.
	assert_true(await _walk_away(f, c, 3), "the player walked away")
	await EncounterFixture.wait_frames(self, 20)
	assert_eq(_cell(f["emma"]), emma1, "Emma stayed while the player walked away")
	assert_eq(_cell(f["cooper"]), cooper1, "Cooper stayed while the player walked away")
	assert_true(_dist(f["puppy"], f["cooper"]) > d0, "the gap is still greater than before")
	assert_true(f["puppy"].follow.is_bound(), "the puppy follows the player")
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead")
	# Walking toward them again closes the gap and the zone event fires again: a new checkpoint.
	var far: int = _dist(f["puppy"], f["cooper"])
	assert_true(await _walk_toward(f, c), "walking toward them again opened the checkpoint again")
	assert_eq(c.get_session().get_last_zone(), "approach", "the zone event fired again")
	assert_true(_dist(f["puppy"], f["cooper"]) < far, "the gap closed")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c))
	var before: Vector2i = _cell(f["player"])
	var away: Array[Vector2i] = _retreat_path(f["grid"], before, _cell(f["cooper"]), 1, f["player"])
	assert_false(away.is_empty(), "there is a cell to walk to")
	assert_true(await EncounterFixture.step_player(f, away[0] - before), "the player can walk normally")
	assert_true(_cell(f["player"]) != before, "... and did")
	await _end(f, c)


func test_give_room_stops_early_when_the_room_runs_out_and_is_then_not_offered() -> void:
	var s: Dictionary = await _staged(TIER_0)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var axis: Vector2i = c.get_stage_result()["axis"]
	var emma0: Vector2i = _cell(f["emma"])
	# Take the SECOND cell behind Emma: she has room for one step only.
	var blocker: Node2D = Node2D.new()
	(f["world"] as Node).add_child(blocker)
	assert_true((f["grid"] as WorldGrid).occupy(blocker, emma0 + axis * 2), "the second cell behind Emma is taken")
	assert_true(c._has_room_behind(), "one cell of room is left")
	assert_true(await _walk_to_menu(f, c), "the checkpoint opened")
	_sample_start(f, c)
	assert_true(await _pick(f, GIVE_ROOM))
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	assert_eq(_cell(f["emma"]), emma0 + axis, "Emma took the one step that was free")
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	assert_false(c._has_room_behind(), "no room left behind her")
	# The next checkpoint no longer offers it.
	await _walk_back(f)
	assert_true(await _walk_to_menu(f, c), "a checkpoint opened again")
	assert_false(f["ui"].get_choice_options().has(GIVE_ROOM), "Give them more room is hidden at the room limit")
	assert_true(f["ui"].get_choice_options().has(END), "End is still there")
	await _finish(f, c)
	(f["grid"] as WorldGrid).vacate(blocker)
	blocker.free()
	await _end(f, c)


func test_give_room_from_the_space_menu_pushes_and_pops_its_own_lock() -> void:
	var s: Dictionary = await _staged(TIER_0)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var emma0: Vector2i = _cell(f["emma"])
	assert_false(_has_lock(), "no lock before Space")
	assert_true(c.request_menu(), "Space opened the menu")
	await EncounterFixture.wait_frames(self, 2)
	_sample_start(f, c)
	assert_true(await _pick(f, GIVE_ROOM), "Give them more room is on the Space menu")
	await EncounterFixture.wait_frames(self, 3)
	assert_true(c.holds_lock() and _has_lock(), "movement is paused while Emma leads Cooper back")
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	assert_eq(WorldGrid.manhattan(_cell(f["emma"]), emma0), _step_back_cells(), "Emma moved")
	assert_false(c.holds_lock() or _has_lock(), "the lock is popped afterwards")
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	await _end(f, c)


## Open ground north of the park (rows 5 to 12 are free around x 9 to 13). The staging puts Emma on (12, 8) with the
## stage axis NORTH and Cooper beside her, so the opposite side of the axis is free to walk to.
const NORTH: Dictionary = {"emma_cell": Vector2i(12, 11), "player_cell": Vector2i(11, 11),
		"puppy_cell": Vector2i(10, 11)}


## The player and the puppy walk around to the other side of Emma (a teleport on purpose: the walk itself is not under
## test): the puppy on `puppy_cell`, the player west of it.
func _move_pair(f: Dictionary, puppy_cell: Vector2i) -> void:
	var player_cell: Vector2i = puppy_cell + Vector2i.LEFT
	assert_true(f["puppy"].get_mover().place(puppy_cell), "the puppy stands on %s" % [puppy_cell])
	assert_true(f["player_mover"].place(player_cell, Vector2i.DOWN), "the player stands on %s" % [player_cell])
	f["puppy"].follow.reset()
	await EncounterFixture.wait_frames(self, 3)


func test_give_room_goes_away_from_the_puppy_after_the_player_walked_around() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious", GREET, NORTH)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await _walk_to_menu(f, c), "the approach checkpoint opened")
	var axis: Vector2i = c.get_stage_result()["axis"]
	assert_eq(axis, Vector2i.UP, "the staging axis points north (away from the first puppy position)")
	var emma0: Vector2i = _cell(f["emma"])
	# The pair walked around to the OTHER side of Emma: north of her, beyond the stored axis.
	await _move_pair(f, emma0 + axis * 3 + Vector2i.LEFT)
	assert_true(f["ui"].is_choice_open(), "the checkpoint menu is still open")
	assert_true(f["ui"].get_choice_options().has(GIVE_ROOM), "Give them more room is offered (the cells south are free)")
	var cooper0: Vector2i = _cell(f["cooper"])
	var puppy0: Vector2i = _cell(f["puppy"])
	var pc0: int = WorldGrid.manhattan(puppy0, cooper0)
	var pe0: int = WorldGrid.manhattan(puppy0, emma0)
	_sample_start(f, c)
	assert_true(await _pick(f, GIVE_ROOM), "Give them more room was picked")
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c), "movement resumed")
	var moved: int = WorldGrid.manhattan(_cell(f["emma"]), emma0)
	assert_eq(moved, _step_back_cells(), "Emma took step_back_cells steps")
	assert_eq(_cell(f["emma"]), emma0 - axis * moved, "Emma walked SOUTH, away from the puppy, not along the stored axis")
	assert_eq(_dist(f["puppy"], f["emma"]), pe0 + moved, "the puppy to Emma distance grew by the cells moved")
	var pc1: int = _dist(f["puppy"], f["cooper"])
	assert_true(pc1 > pc0, "the puppy to Cooper distance grew (%d to %d)" % [pc0, pc1])
	assert_true(_frames > 10, "the lead was sampled on many frames (%d)" % _frames)
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	assert_false(_log.contains("EE"), "Emma never took two steps before Cooper caught up: " + _log)
	assert_eq(_log.count("E"), moved, "one Emma step start per cell")
	assert_eq(c.get_stage_result()["emma_cell"], _cell(f["emma"]), "the stored stage follows Emma")
	assert_eq(c.get_stage_result()["axis"], -axis, "... and the direction she went")
	assert_true(_dist(f["cooper"], f["emma"]) <= _lead_reach(), "Cooper stands inside his lead")
	assert_true(f["emma"].is_controlled() and f["cooper"].is_held(), "Emma controlled, Cooper held")
	# It LASTS: 3 s of waiting, in real time, the lead sampled every frame.
	var emma1: Vector2i = _cell(f["emma"])
	var cooper1: Vector2i = _cell(f["cooper"])
	var deadline: int = Time.get_ticks_msec() + 3000
	var min_d: int = pc1
	while Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		min_d = mini(min_d, _dist(f["puppy"], f["cooper"]))
	assert_eq(min_d, pc1, "the gap persisted for 3 s")
	assert_eq(_cell(f["emma"]), emma1, "Emma stayed")
	assert_eq(_cell(f["cooper"]), cooper1, "Cooper stayed")
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	await _end(f, c)


func test_give_room_is_hidden_when_the_cells_away_from_the_puppy_are_blocked() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious", GREET, NORTH)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var axis: Vector2i = c.get_stage_result()["axis"]
	var emma0: Vector2i = _cell(f["emma"])
	assert_true(c._has_room_behind(), "with the puppy south of her there is room north (the stored axis)")
	await _move_pair(f, emma0 + axis * 3 + Vector2i.LEFT)  # the pair is north of Emma now: away from them is SOUTH
	# The cells along the stored axis are free; the cell south of Emma (away from the puppy) is taken.
	var grid: WorldGrid = f["grid"]
	assert_false(grid.is_blocked(emma0 + axis), "the stored-axis cell is free")
	var blocker: Node2D = Node2D.new()
	(f["world"] as Node).add_child(blocker)
	assert_true(grid.occupy(blocker, emma0 - axis), "the cell away from the puppy is taken")
	assert_false(c._has_room_behind(), "no room away from the puppy")
	assert_true(c.request_menu(), "Space opened the menu")
	await EncounterFixture.wait_frames(self, 3)
	assert_false(f["ui"].get_choice_options().has(GIVE_ROOM), "Give them more room is hidden")
	assert_true(f["ui"].get_choice_options().has(END), "End is still there")
	await _finish(f, c)
	grid.vacate(blocker)
	blocker.free()
	await _end(f, c)


# --- 2. Ask Emma ---------------------------------------------------------------------------------

func test_ask_emma_settles_cooper_drops_pressure_and_tags_asked_owner() -> void:
	var s: Dictionary = await _staged(TIER_1)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var session: EncounterSession = c.get_session()
	assert_true(await _walk_to_menu(f, c), "the approach checkpoint opened")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c))
	assert_eq(session.get_pressure(), 1, "Continue at tier 1 added pressure")
	assert_eq(session.get_cooper_state(), "PULLING", "Cooper pulls")
	assert_true(await _walk_to_menu(f, c), "the close checkpoint opened")
	assert_eq(f["cooper"].get_emote_text(), "!", "Cooper shows !")
	var cooper0: Vector2i = _cell(f["cooper"])
	var emma0: Vector2i = _cell(f["emma"])
	assert_true(await _pick(f, ASK), "Ask Emma was offered")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return f["ui"].get_dialogue_id() == "emma_cooper.ask_owner", 2.0), "Emma's line is shown")
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	assert_eq(session.get_cooper_state(), "SETTLED", "Cooper settled")
	assert_eq(session.get_pressure(), 0, "pressure dropped by 1")
	assert_eq(f["cooper"].get_emote_text(), "", "no emote")
	assert_eq(_cell(f["cooper"]), cooper0, "standing still, same cell")
	assert_eq(_cell(f["emma"]), emma0, "Emma did not move")
	assert_true(f["cooper"].is_held(), "Cooper is held")
	await EncounterFixture.wait_frames(self, 90)  # the repeated cues do not bring his ! back
	assert_eq(f["cooper"].get_emote_text(), "", "still no emote a moment later")
	assert_eq(_cell(f["cooper"]), cooper0, "still in the same cell")
	assert_false(c.holds_lock() or _has_lock(), "the lock is popped")
	# Q now reads him as settled.
	var lines: Array[String] = c.observe_lines()
	var db: EncounterDB = EncounterDB.load_default()
	var settled_line: String = ""
	for row: Dictionary in db.get_observations():
		if row["id"] == "cooper_settled":
			settled_line = str(row["line"])
	assert_true(lines.has(settled_line), "Q describes Cooper as settled: %s" % [lines])
	await _finish(f, c)
	assert_true(session.get_tags().has("asked_owner"), "the asked_owner tag: %s" % [session.get_tags()])
	assert_eq(session.get_outcome(), "SUCCESSFUL_INTERVENTION", "asking before the limit is an intervention")
	await _end(f, c)


# --- 3. Overwhelm and recovery -------------------------------------------------------------------

## Continue at approach checkpoints (the player is put back between them) until the limit is reached.
## Returns true when the RECOVERY menu is open.
func _overwhelm(f: Dictionary, c: EncounterController, continues: int) -> bool:
	for i: int in continues:
		if i > 0:
			await _walk_back(f)
		if not await _walk_to_menu(f, c):
			return false
		assert_true(await _pick(f, CONTINUE), "Continue was offered (%d)" % i)
		if i < continues - 1:
			assert_true(await _resumed(f, c), "movement resumed after Continue %d" % i)
	# The last Continue reached the limit: Emma steps in, then the recovery menu opens.
	await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
			func() -> bool: return _menu_open(f) or c.is_torn_down(), BUDGET_S)
	return _menu_open(f)


func _check_recovery(answer: String, expect_room: bool) -> void:
	var s: Dictionary = await _staged(TIER_1)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var session: EncounterSession = c.get_session()
	var completions: Array = _watch_completed(c)
	var limit: int = 3
	var axis: Vector2i = c.get_stage_result()["axis"]
	var emma0: Vector2i = _cell(f["emma"])
	_sample_start(f, c)
	var seen_line: Array[String] = []
	var watcher: Callable = func() -> void:
		var id: String = f["ui"].get_dialogue_id()
		if not id.is_empty() and not seen_line.has(id):
			seen_line.append(id)
	_tree().process_frame.connect(watcher)
	var opened: bool = await _overwhelm(f, c, limit)
	_tree().process_frame.disconnect(watcher)
	assert_true(opened, "the recovery menu opened")
	assert_true(seen_line.has("emma_cooper.overwhelmed"), "Emma's overwhelmed line was shown: %s" % [seen_line])
	assert_true(session.is_recovering(), "the session is recovering")
	assert_eq(session.get_history()["limit_reached"], true, "the limit was reached")
	# Emma and Cooper backed off with the lead held on every frame.
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	assert_false(_log.contains("EE"), "Emma's steps were interleaved with Cooper's: " + _log)
	assert_eq(WorldGrid.manhattan(_cell(f["emma"]), emma0), _step_back_cells(), "Emma stepped back")
	assert_eq(_cell(f["emma"]), emma0 + axis * _step_back_cells(), "... straight away from the puppy")
	assert_true(f["emma"].is_controlled() and f["cooper"].is_held(), "Emma controlled, Cooper held")
	# The puppy shows "..." and backed up one cell, and is released again.
	assert_eq(f["puppy"].get_emote_text(), "...", "the puppy shows ...")
	assert_false(f["puppy"].is_held(), "the puppy is released")
	assert_true(f["puppy"].follow.is_bound(), "... and follows the player")
	assert_true(f["player_mover"].swap_partner == null, "no swap partner")
	var options: PackedStringArray = f["ui"].get_choice_options()
	var room: bool = c._has_room_behind()
	var expected: PackedStringArray = PackedStringArray([GIVE_ROOM, ASK, END]) if room \
			else PackedStringArray([ASK, END])
	assert_eq(options, expected, "the recovery menu offers Give them more room only with room")
	if expect_room and not room:
		assert_true(room, "Emma still has room behind her after the overwhelm in this map")
		await _finish(f, c)
		await _end(f, c)
		return
	var emma_before: Vector2i = _cell(f["emma"])
	assert_true(await _pick(f, answer), "the recovery menu offered " + answer)
	if answer == END:
		await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
				func() -> bool: return c.is_torn_down(), BUDGET_S)
	else:
		await _dismiss_until_free(f, c)
	if answer != END:
		assert_true(await _resumed(f, c), "movement resumed after the recovery answer")
	assert_true(session.get_history()["recovered"], "recovered was recorded")
	assert_false(session.is_recovering(), "the escalation ended")
	assert_eq(session.get_pressure(), 0, "pressure reset")
	if answer == GIVE_ROOM:
		assert_true(_cell(f["emma"]) != emma_before, "Emma gave room again")
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead (max %d)" % _lead_max)
	if answer != END:
		await _finish(f, c)
	assert_true(c.is_torn_down(), "the encounter ended")
	assert_eq(session.get_outcome(), "OVERWHELMED", "the outcome is still OVERWHELMED")
	assert_true(session.get_tags().has("pushed_past_discomfort"), "tag pushed_past_discomfort")
	assert_true(session.get_tags().has("recovered"), "tag recovered")
	assert_eq(completions.size(), 1, "recorded once")
	await _end(f, c)


func test_overwhelm_then_give_room_records_recovered() -> void:
	await _check_recovery(GIVE_ROOM, true)


func test_overwhelm_then_ask_emma_records_recovered() -> void:
	await _check_recovery(ASK, false)


func test_overwhelm_then_end_records_recovered() -> void:
	await _check_recovery(END, false)


# --- 4. Contact ----------------------------------------------------------------------------------

## Walks to the close checkpoint with Continue at the approach checkpoint on the way.
func _to_close_checkpoint(f: Dictionary, c: EncounterController) -> void:
	assert_true(await _walk_toward(f, c), "the approach checkpoint opened")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c))
	assert_true(await _walk_toward(f, c, 1, 1), "the close checkpoint opened")
	assert_eq(c.get_session().get_last_zone(), "close")


func test_contact_at_tier_0_brings_the_dogs_next_to_each_other_once() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious", GREET, OPEN)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	_sample_start(f, c)
	await _to_close_checkpoint(f, c)
	var before: int = _dist(f["puppy"], f["cooper"])
	assert_true(before >= 2, "the dogs are not in contact before Continue")
	assert_true(await _pick(f, CONTINUE), "Continue was offered")
	# Emma's contact line shows after the dogs came together.
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return f["ui"].get_dialogue_id() == "emma_cooper.contact", 4.0), "Emma's contact line is shown")
	assert_true(_dist(f["puppy"], f["cooper"]) <= 1, "the dogs stand next to each other")
	assert_true(_dist(f["puppy"], f["cooper"]) < before, "... closer than at the checkpoint")
	assert_eq(f["cooper"].get_emote_text(), "!", "Cooper is excited")
	assert_eq(f["puppy"].get_emote_text(), "?", "the puppy shows its tier-0 emote")
	assert_true(f["puppy"].is_held() and f["cooper"].is_held(), "both are held for the beat")
	assert_true(_lead_max <= _lead_reach(), "Cooper stayed inside his lead (max %d)" % _lead_max)
	assert_eq(c.get_session().get_cooper_state(), "GREETING")
	await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	assert_true(c.is_torn_down(), "the encounter completed")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_eq(c.get_session().get_outcome(), "POSITIVE_GREETING")
	assert_eq(completions.size(), 1, "exactly one `completed` signal")
	assert_true(GameState.is_encounter_completed("emma_cooper"), "a single record")
	assert_eq(completions[0][1], "POSITIVE_GREETING")
	assert_true((completions[0][2] as Array).has("greeted"), "tag greeted")
	assert_false(f["puppy"].is_held() or f["cooper"].is_held(), "teardown released both dogs")
	assert_false(_has_lock(), "no lock is held")
	await _end(f, c)


func test_contact_that_cannot_physically_happen_is_not_played_and_the_player_can_still_end() -> void:
	# The default geometry: a fence cell stands between the dogs and Emma blocks the gap, so there is
	# no cell next to Cooper that the puppy can reach inside his lead. The controller's dry run says so
	# (`contact_possible` false), so Continue plays no contact line, resolves nothing, adds no `greeted`
	# tag, and movement resumes, exactly like tier 2. End then records CALM_OBSERVATION.
	var s: Dictionary = await _staged(TIER_0)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	_sample_start(f, c)
	assert_true(await _walk_to_menu(f, c), "the approach checkpoint opened")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c))
	assert_true(await _walk_to_menu(f, c), "the close checkpoint opened")
	assert_eq(c.get_session().get_last_zone(), "close")
	assert_false(c._contact_possible(), "the dry run: the puppy cannot reach a cell next to Cooper")
	var before: int = _dist(f["puppy"], f["cooper"])
	var cooper0: Vector2i = _cell(f["cooper"])
	var puppy0: Vector2i = _cell(f["puppy"])
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c), "movement resumed")
	await EncounterFixture.wait_frames(self, 30)
	assert_false(c.get_session().is_resolved(), "nothing resolved")
	assert_false(c.get_session().get_history()["contact"], "no contact in the history")
	assert_false(c.get_session().get_tags().has("greeted"), "no greeted tag")
	assert_true(f["ui"].get_dialogue_id() != "emma_cooper.contact", "no contact line")
	assert_eq(_cell(f["cooper"]), cooper0, "Cooper did not move")
	assert_eq(_cell(f["puppy"]), puppy0, "the puppy was not walked anywhere")
	assert_true(_dist(f["puppy"], f["cooper"]) >= before, "the dogs are never closer than before")
	assert_true(_lead_max <= _lead_reach(), "Cooper stayed inside his lead (max %d)" % _lead_max)
	assert_eq(completions.size(), 0, "no POSITIVE_GREETING record")
	assert_false(GameState.is_encounter_completed("emma_cooper"), "not recorded yet")
	await _finish(f, c)
	assert_eq(c.get_session().get_outcome(), "CALM_OBSERVATION", "End records a calm observation")
	assert_eq(completions.size(), 1, "recorded once")
	assert_eq(completions[0][1], "CALM_OBSERVATION")
	assert_false((completions[0][2] as Array).has("greeted"), "no greeted tag recorded")
	await _end(f, c)


func test_contact_possible_dry_run_is_true_on_open_ground_and_changes_nothing() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious", GREET, OPEN)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	await _to_close_checkpoint(f, c)
	var cells: Array[Vector2i] = [_cell(f["puppy"]), _cell(f["cooper"]), _cell(f["emma"])]
	assert_true(c._contact_possible(), "open ground: contact is possible")
	assert_eq([_cell(f["puppy"]), _cell(f["cooper"]), _cell(f["emma"])], cells, "the dry run moved nobody")
	assert_false(f["puppy"].is_held(), "...and held nobody")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return f["ui"].get_dialogue_id() == "emma_cooper.contact", 4.0), "the contact line is shown")
	assert_true(_dist(f["puppy"], f["cooper"]) <= 1, "the dogs stand next to each other")
	await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	assert_eq(c.get_session().get_outcome(), "POSITIVE_GREETING")
	assert_true(c.get_session().get_tags().has("greeted"), "tag greeted")
	await _end(f, c)


func test_contact_that_fails_at_execution_time_is_reverted_and_never_recorded() -> void:
	# The dry run says possible, then (the test seam) the puppy is moved far away just before the beat
	# starts, so the planned steps cannot bring the dogs together. The queued `resolve` must not run.
	var s: Dictionary = await _staged(TIER_0, "curious", GREET, OPEN)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	var before: Dictionary = _stats()
	await _to_close_checkpoint(f, c)
	assert_true(c._contact_possible(), "the dry run says the contact is possible")
	var fired: Array[int] = [0]
	var blockers: Array[Node] = []
	var grid: WorldGrid = f["puppy"].get_mover().get_grid()
	# Occupants fill every free cell around Cooper (a stand-in for a passer-by who stepped into the
	# route after the dry run), so neither dog can step and nobody can come together.
	c._contact_test_hook = func() -> void:
		fired[0] += 1
		var center: Vector2i = _cell(f["cooper"])
		for dx: int in range(-2, 3):
			for dy: int in range(-2, 3):
				var blocker: Node = Node.new()
				if grid.occupy(blocker, center + Vector2i(dx, dy)):
					blockers.append(blocker)
				else:
					blocker.free()
	var puppy0: Vector2i = _cell(f["puppy"])
	var cooper0: Vector2i = _cell(f["cooper"])
	assert_true(await _pick(f, CONTINUE))
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return fired[0] > 0, 3.0),
			"the beat started (the hook ran)")
	assert_true(await _resumed(f, c), "movement is free again")
	assert_eq(fired[0], 1, "the hook ran once")
	await EncounterFixture.wait_frames(self, 20)
	assert_true(blockers.size() > 0, "the hook put occupants in the way")
	assert_true(_dist(f["puppy"], f["cooper"]) > 1, "the dogs are apart")
	assert_eq(_cell(f["cooper"]), cooper0, "Cooper could not step")
	assert_eq(_cell(f["puppy"]), puppy0, "the puppy could not step")
	assert_true(f["ui"].get_dialogue_id() != "emma_cooper.contact", "no contact line")
	assert_false(c.is_torn_down(), "the encounter is still on")
	assert_eq(completions.size(), 0, "no `completed` signal")
	assert_false(GameState.is_encounter_completed("emma_cooper"), "nothing recorded")
	assert_eq(GameState.get_flag(EncounterController.TAGS_FLAG), null, "no tags flag")
	assert_eq(_stats(), before, "the stats did not change")
	var session: EncounterSession = c.get_session()
	assert_eq(session.get_state(), EncounterSession.GREETING, "the session is back in GREETING")
	assert_false(session.get_history()["contact"], "no contact in the history")
	assert_false(session.is_resolved(), "not resolved")
	assert_eq(session.get_outcome(), "", "no outcome")
	assert_false(_has_lock(), "the encounter lock was popped")
	assert_false(f["puppy"].is_held(), "the puppy is free again")
	# The player can still End: a calm observation, recorded once, without `greeted`.
	await _finish(f, c)
	assert_eq(session.get_outcome(), "CALM_OBSERVATION", "End records a calm observation")
	assert_false(session.get_tags().has("greeted"), "no greeted tag")
	assert_eq(completions.size(), 1, "recorded once")
	assert_eq(completions[0][1], "CALM_OBSERVATION")
	assert_false((completions[0][2] as Array).has("greeted"), "no greeted tag recorded")
	for blocker: Node in blockers:
		grid.vacate(blocker)
		blocker.free()
	await _end(f, c)


func test_contact_at_tier_1_needs_pressure_0_and_a_settled_cooper() -> void:
	var s: Dictionary = await _staged(TIER_1, "curious", GREET, OPEN)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await _walk_toward(f, c), "the approach checkpoint opened")
	assert_true(await _pick(f, ASK), "Ask Emma")
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	assert_eq(c.get_session().get_cooper_state(), "SETTLED")
	assert_eq(c.get_session().get_pressure(), 0)
	assert_true(await _walk_toward(f, c, 1, 1), "the close checkpoint opened")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return f["ui"].get_dialogue_id() == "emma_cooper.contact", 4.0), "contact played")
	assert_true(_dist(f["puppy"], f["cooper"]) <= 1, "the dogs stand next to each other")
	await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	assert_eq(c.get_session().get_outcome(), "POSITIVE_GREETING")
	await _end(f, c)


func test_contact_never_happens_at_tier_2_even_when_cooper_is_settled() -> void:
	var s: Dictionary = await _staged(TIER_2, "curious", GREET, OPEN)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await _walk_toward(f, c), "the approach checkpoint opened")
	assert_true(await _pick(f, ASK), "Ask Emma")
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	assert_eq(c.get_session().get_cooper_state(), "SETTLED")
	assert_true(await _walk_toward(f, c, 1, 1), "the close checkpoint opened")
	var before: int = _dist(f["puppy"], f["cooper"])  # after the tier-2 puppy backed up
	var cooper0: Vector2i = _cell(f["cooper"])
	assert_true(await _pick(f, CONTINUE))
	await EncounterFixture.wait_frames(self, 30)
	assert_false(c.get_session().is_resolved(), "nothing resolved")
	assert_false(c.get_session().get_history()["contact"], "no contact in the history")
	assert_true(f["ui"].get_dialogue_id() != "emma_cooper.contact", "no contact line")
	assert_eq(_cell(f["cooper"]), cooper0, "Cooper did not move")
	assert_true(_dist(f["puppy"], f["cooper"]) >= before, "the dogs are never closer than before")
	await _end(f, c)


# --- 5. Safe retreat and End ---------------------------------------------------------------------

## A path (BFS over free cells; the puppy, Emma and Cooper occupy theirs) from `from` to the nearest
## cell for which `goal.call(cell)` is true, as the cells to step to. [] when there is none or `from` is one.
func _path_to(grid: WorldGrid, from: Vector2i, goal: Callable, player: Object) -> Array[Vector2i]:
	var parent: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if goal.call(cell):
			var path: Array[Vector2i] = []
			var at: Vector2i = cell
			while at != from:
				path.push_front(at)
				at = parent[at]
			return path
		for next: Vector2i in WorldGrid.neighbors4(cell):
			if parent.has(next) or grid.is_blocked(next, player):
				continue
			parent[next] = cell
			queue.append(next)
	return []


## A path to a cell at least `gain` cells farther from `away_from` than `from` is.
func _retreat_path(grid: WorldGrid, from: Vector2i, away_from: Vector2i, gain: int, player: Object) -> Array[Vector2i]:
	var goal: int = WorldGrid.manhattan(from, away_from) + gain
	return _path_to(grid, from, func(cell: Vector2i) -> bool: return WorldGrid.manhattan(cell, away_from) >= goal, player)


## Real steps away from Cooper along a planned path (`gain` cells farther). The puppy that trails the
## player may enter the approach zone on the way: the checkpoint that opens then is answered with
## Continue (tier 0: no pressure). True when every step started.
func _walk_away(f: Dictionary, c: EncounterController, gain: int) -> bool:
	var path: Array[Vector2i] = _retreat_path(f["grid"], _cell(f["player"]), _cell(f["cooper"]), gain, f["player"])
	if path.is_empty():
		return false
	for cell: Vector2i in path:
		if _menu_open(f) or c.is_busy():
			await EncounterFixture.wait_until(self, func() -> bool: return _menu_open(f), 6.0)
			assert_true(await _pick(f, CONTINUE), "a checkpoint on the way was answered with Continue")
			assert_true(await _resumed(f, c), "movement resumed")
		if not await EncounterFixture.step_player(f, cell - _cell(f["player"])):
			return false
		await EncounterFixture.wait_frames(self, 2)
	if _menu_open(f) or c.is_busy():
		await EncounterFixture.wait_until(self, func() -> bool: return _menu_open(f), 6.0)
		assert_true(await _pick(f, CONTINUE), "a checkpoint at the end was answered with Continue")
		assert_true(await _resumed(f, c), "movement resumed")
	return true


## Real steps toward Cooper, planned again before every step (the puppy trails and moves too), until a
## menu opens. The player aims for a cell `min_d` to `max_d` from Cooper, so the puppy that trails one
## cell behind is in the approach zone (2 to 3) or the close zone (1 to 1).
func _walk_toward(f: Dictionary, c: EncounterController, min_d: int = 2, max_d: int = 3, max_steps: int = 30) -> bool:
	for i: int in max_steps:
		if _menu_open(f):
			return true
		var cooper: Vector2i = _cell(f["cooper"])
		var path: Array[Vector2i] = _path_to(f["grid"], _cell(f["player"]), func(cell: Vector2i) -> bool:
			var d: int = WorldGrid.manhattan(cell, cooper)
			return d >= min_d and d <= max_d, f["player"])
		if path.is_empty():
			break
		await EncounterFixture.step_player(f, path[0] - _cell(f["player"]))
		await EncounterFixture.wait_frames(self, 2)
		if c.is_busy():
			await EncounterFixture.wait_until(self, func() -> bool: return _menu_open(f), 6.0)
	return _menu_open(f)


func test_the_player_can_back_away_with_the_puppy_directly_behind() -> void:
	var s: Dictionary = await _staged(TIER_0)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_eq(_cell(f["puppy"]), START_PUPPY, "the puppy is directly behind the player")
	assert_true(f["player_mover"].swap_partner == null, "the swap is off")
	var start: int = WorldGrid.manhattan(_cell(f["player"]), _cell(f["cooper"]))
	var path: Array[Vector2i] = _retreat_path(f["grid"], _cell(f["player"]), _cell(f["cooper"]), 2, f["player"])
	assert_false(path.is_empty(), "a way exists that ends 2+ cells farther from Cooper")
	assert_true(path.size() <= 10, "... in a bounded number of moves (%d)" % path.size())
	assert_false(path.has(START_PUPPY), "... not through the puppy")
	for cell: Vector2i in path:
		var dir: Vector2i = cell - _cell(f["player"])
		assert_true(await EncounterFixture.step_player(f, dir), "a real step to %s" % [cell])
		await EncounterFixture.wait_frames(self, 1)
		if c.is_busy() or c.is_torn_down():
			break
		assert_eq(_cell(f["player"]), cell, "the player stands on %s" % [cell])
	assert_true(WorldGrid.manhattan(_cell(f["player"]), _cell(f["cooper"])) >= start + 2,
			"the player is 2+ cells farther from Cooper")
	await _end(f, c)


func _check_end(from_state: String) -> void:
	var s: Dictionary = await _staged(TIER_0, "curious", WATCH if from_state == "OBSERVING" else GREET)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_eq(c.get_phase_name(), "OBSERVING" if from_state == "OBSERVING" else "GREETING")
	if from_state == "CHECKPOINT":
		assert_true(await _walk_to_menu(f, c), "a checkpoint is open")
	await _finish(f, c)
	assert_true(c.get_session().is_resolved(), "End resolved the encounter from " + from_state)
	assert_eq(c.get_session().get_outcome(), "CALM_OBSERVATION")
	assert_false(c.holds_lock() or _has_lock(), "no lock is held")
	assert_false(c.is_busy() and not c.is_torn_down(), "the controller is consistent")
	assert_eq(c.get_teardown_reason(), "completed")
	await _end(f, c)


func test_end_works_from_observing() -> void:
	await _check_end("OBSERVING")


func test_end_works_from_greeting_via_space() -> void:
	await _check_end("GREETING")


func test_end_works_from_a_checkpoint_menu() -> void:
	await _check_end("CHECKPOINT")


# --- 6. A whole flow per outcome, from E on Emma to the stats ------------------------------------

func _check_flow(key: String, outcome: String, completions: Array, before: Dictionary) -> void:
	assert_eq(completions.size(), 1, key + ": recorded once")
	assert_eq(completions[0][1], outcome, key + ": the outcome")
	assert_eq(_stats(), _expected(before, outcome if key != "OVERWHELMED" else "OVERWHELMED_RECOVERED"),
			key + ": the stats changed by exactly the table, once")
	assert_true(GameState.is_encounter_completed("emma_cooper"), key + ": the record is in place")


func test_flow_positive_greeting() -> void:
	# Open ground, so the puppy can really reach Cooper (the default geometry has a fence: no contact).
	var s: Dictionary = await _staged(TIER_0, "curious", GREET, OPEN)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	var before: Dictionary = _stats()
	await _to_close_checkpoint(f, c)
	assert_true(await _pick(f, CONTINUE))
	await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	assert_true(c.is_torn_down())
	await _check_flow("POSITIVE_GREETING", "POSITIVE_GREETING", completions, before)
	await _end(f, c)


func test_flow_successful_intervention_via_give_room_before_the_limit() -> void:
	var s: Dictionary = await _staged(TIER_1)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	var before: Dictionary = _stats()
	assert_true(await _walk_to_menu(f, c))
	assert_true(await _pick(f, GIVE_ROOM))
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	assert_false(c.get_session().get_history()["limit_reached"], "before the limit")
	await _finish(f, c)
	assert_true(c.get_session().get_tags().has("stepped_back"), "tag stepped_back")
	await _check_flow("SUCCESSFUL_INTERVENTION", "SUCCESSFUL_INTERVENTION", completions, before)
	await _end(f, c)


func test_flow_overwhelmed_and_recovered() -> void:
	var s: Dictionary = await _staged(TIER_1)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	var before: Dictionary = _stats()
	assert_true(await _overwhelm(f, c, 3), "the recovery menu opened")
	assert_true(await _pick(f, ASK))
	await _dismiss_until_free(f, c)
	assert_true(await _resumed(f, c))
	await _finish(f, c)
	await _check_flow("OVERWHELMED", "OVERWHELMED", completions, before)
	await _end(f, c)


func test_flow_calm_observation_via_end() -> void:
	var s: Dictionary = await _staged(TIER_0)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = _watch_completed(c)
	var before: Dictionary = _stats()
	await _finish(f, c)
	await _check_flow("CALM_OBSERVATION", "CALM_OBSERVATION", completions, before)
	await _end(f, c)
