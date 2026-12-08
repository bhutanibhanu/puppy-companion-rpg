## Shared scripted-flow helpers for the T20 integration tests (test_branches.gd, test_rollback.gd,
## test_cleanup.gd). A plain script, NOT a test (the runner only loads tests/**/test_*.gd). It
## drives the REAL controller through the real UI facade and real player steps, the same way the
## T14 tests do (tests/encounter/test_controller_actions.gd): E on Emma, the conversation picks,
## the staging, real steps toward Cooper until a checkpoint menu opens, menu picks with the key
## actions. Every helper takes the running test case `t` first (its assert_* record the failures)
## and every wait has a frame or time budget.
## Reference it as `const Flow := preload("res://tests/encounter/encounter_flow.gd")`.
##
## Geometry of the default fixture (the staging is deterministic): Emma ends on (16, 15) with the
## stage axis EAST, Cooper starts on (16, 14), the player stands on (13, 16) and the puppy on
## (12, 16), so walking EAST along row 16 brings the puppy into Cooper's approach zone and then the
## close zone.
extends RefCounted

const TestCase := preload("res://tests/test_case.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const CameraFocus := preload("res://scripts/world/camera_focus.gd")

const ID: String = "emma_cooper"
const FLAG: String = "encounter.emma_cooper.tags"
const ENCOUNTER: String = "encounter"
const DECLINE: String = "No thanks, let's give them space"
const GREET: String = "A gradual greeting sounds good"
const WATCH: String = "Let's just watch from a distance"
const WATCH_HERE: String = "Let's watch from here"
const GOODBYE: String = "Let's say goodbye"
const CONTINUE: String = "Continue slowly"
const GIVE_ROOM: String = "Give them more room"
const ASK: String = "Ask Emma to hold Cooper"
const END: String = "End"
const TIER_0: Dictionary = {}
const TIER_1: Dictionary = {"stress": 60.0}
const TIER_2: Dictionary = {"stress": 60.0, "confidence": 30.0}
## Open ground with no fence between the dogs.
const OPEN: Dictionary = {"player_cell": Vector2i(8, 16), "puppy_cell": Vector2i(7, 16)}
const START_PLAYER: Vector2i = Vector2i(13, 16)
const START_PUPPY: Vector2i = Vector2i(12, 16)
const BUDGET_S: float = 12.0
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]
## The stat table of tuning.json (design §6.4), written out on purpose, not read from the data file.
const TABLE: Dictionary = {
	"POSITIVE_GREETING": {"confidence": 4, "social_comfort": 5, "bond": 1, "energy": -4},
	"CALM_OBSERVATION": {"confidence": 2, "social_comfort": 1, "stress": -2},
	"SUCCESSFUL_INTERVENTION": {"bond": 4, "stress": -3, "confidence": 1},
	"OVERWHELMED": {"stress": 8, "confidence": -3, "social_comfort": -3},
	"OVERWHELMED_RECOVERED": {"stress": 3, "confidence": -1, "social_comfort": -1, "bond": 1},
	"DECLINED": {},
}


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


# --- Setup ---------------------------------------------------------------------------------------

## A real controller on the fixture's actors, added under the root, set up. `extra` overrides args.
static func controller(t: TestCase, f: Dictionary, extra: Dictionary = {}) -> EncounterController:
	var c: EncounterController = EncounterController.new()
	c.name = "TestFlowController"
	_tree().root.add_child(c)
	var args: Dictionary = {
		"world": f["world"], "emma": f["emma"], "cooper": f["cooper"], "puppy": f["puppy"],
		"player": f["player"], "router": f["router"], "ui": f["ui"],
	}
	args.merge(extra, true)
	t.assert_true(c.setup(args), "the controller set up")
	return c


## Frees the controller (when it still exists) and the fixture, restoring GameState.
static func end(f: Dictionary, c: Variant = null) -> void:
	if c != null and is_instance_valid(c):
		(c as Node).free()
	await EncounterFixture.dispose(f)


## The shipped data with one `staging` tuning value changed (e.g. {"observe_min": 60}: no stage).
static func db_with(t: TestCase, staging: Dictionary) -> EncounterDB:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_ENCOUNTER))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_TUNING))
	for key: String in staging:
		tuning["staging"][key] = staging[key]
	var db: EncounterDB = EncounterDB.from_data(shipped, tuning)
	t.assert_eq(db.get_errors(), PackedStringArray(), "the modified data loads cleanly")
	return db


## The fixture with a puppy of `temperament` and `stats`, a controller, E on Emma and `choice`, until
## the session reaches the phase that follows the choice. Returns {f, c}.
static func staged(t: TestCase, stats: Dictionary, temperament: String = "curious", choice: String = GREET,
		options: Dictionary = {}) -> Dictionary:
	var build: Dictionary = {"dogs_tick": true}
	build.merge(options, true)
	var f: Dictionary = await EncounterFixture.build(t, build)
	t.assert_true(f["ok"], "fixture built")
	GameState.puppy.temperament_id = temperament
	for stat: String in stats:
		GameState.puppy.set_stat(stat, float(stats[stat]))
	var c: EncounterController = controller(t, f)
	await start(t, f, c, choice, "GREETING" if choice == GREET else "OBSERVING")
	return {"f": f, "c": c}


## E on Emma, the conversation, `choice`, then the staging, until the session reaches `phase`.
static func start(t: TestCase, f: Dictionary, c: EncounterController, choice: String, phase: String) -> void:
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(t, f["ui"], [choice] as Array[String],
			phase_is(c, phase), BUDGET_S)
	t.assert_eq(left, [] as Array[String], "every pick used")
	t.assert_eq(c.get_phase_name(), phase, "reached " + phase)


static func phase_is(c: EncounterController, name: String) -> Callable:
	return func() -> bool: return c.get_phase_name() == name


# --- Reading the world ---------------------------------------------------------------------------

static func cell(actor: Node) -> Vector2i:
	return (actor.call("get_mover") as GridMover).cell


static func menu_open(f: Dictionary) -> bool:
	return f["ui"].is_choice_open()


static func has_lock() -> bool:
	return GameState.get_input_lock_reasons().has(ENCOUNTER)


static func stats() -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = GameState.puppy.get_stat(stat)
	return out


## before + the table's delta for `key`, clamped to each stat's bounds.
static func expected_stats(before: Dictionary, key: String) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = clampf(float(before[stat]) + float(TABLE[key].get(stat, 0)),
				GameState.puppy.get_min(stat), GameState.puppy.get_max(stat))
	return out


## Collects the controller's `completed` emissions as [id, outcome, Array(tags)].
static func watch_completed(c: Node) -> Array:
	var seen: Array = []
	c.completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		seen.append([id, outcome, Array(tags)]))
	return seen


# --- Driving the real input ----------------------------------------------------------------------

## Real player steps in `dir` until a menu is open (a checkpoint, once its beats ran). True when open.
static func walk_to_menu(t: TestCase, f: Dictionary, c: EncounterController, dir: Vector2i = Vector2i.RIGHT,
		max_steps: int = 14) -> bool:
	for i: int in max_steps:
		if menu_open(f):
			return true
		await EncounterFixture.step_player(f, dir)
		await EncounterFixture.wait_frames(t, 2)
		if c.is_busy():  # a checkpoint began: let its beats run
			await EncounterFixture.wait_until(t, func() -> bool: return menu_open(f), 6.0)
	return menu_open(f)


## Picks `label` in the open menu with the real key actions. True when it was on the menu.
static func pick(t: TestCase, f: Dictionary, label: String) -> bool:
	await EncounterFixture.wait_frames(t, 2)  # the UI ignores input in the frame a menu opened
	var ui: Node = f["ui"]
	var index: int = ui.get_choice_options().find(label) if ui.is_choice_open() else -1
	if index < 0:
		return false
	for i: int in index:
		ui.handle_action(&"move_down")
	ui.handle_action(&"confirm")
	await EncounterFixture.wait_frames(t, 2)
	return true


## Dismisses every line until the controller is free again, within the budget.
static func dismiss_until_free(t: TestCase, f: Dictionary, c: EncounterController) -> void:
	await EncounterFixture.drive_ui(t, f["ui"], [] as Array[String],
			func() -> bool: return not c.is_busy() and not menu_open(f), BUDGET_S)


## After a pick that resumes movement: the menu is closed and the controller is free again.
static func resumed(t: TestCase, f: Dictionary, c: EncounterController) -> bool:
	return await EncounterFixture.wait_until(t, func() -> bool:
		return not c.is_busy() and not menu_open(f), 3.0)


## Ends the encounter with End from the open menu (or from Space), through to teardown.
static func finish(t: TestCase, f: Dictionary, c: EncounterController) -> void:
	if not menu_open(f):
		t.assert_true(c.request_menu(), "Space opened the menu to end the encounter")
		await EncounterFixture.wait_frames(t, 2)
	var left: Array[String] = await EncounterFixture.drive_ui(t, f["ui"], [END] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	t.assert_eq(left, [] as Array[String], "End was used")
	t.assert_true(c.is_torn_down(), "the encounter ended")


## The player and the puppy are put back where they started (a teleport on purpose: with the swap
## off the player cannot walk back through the puppy that trails behind).
static func walk_back(t: TestCase, f: Dictionary) -> void:
	t.assert_true(f["puppy"].get_mover().place(START_PUPPY), "the puppy stands back")
	t.assert_true(f["player_mover"].place(START_PLAYER, Vector2i.RIGHT), "the player stands back")
	f["puppy"].follow.reset()
	await EncounterFixture.wait_frames(t, 3)


## Continue at approach checkpoints (the player is put back between them) until the limit is
## reached. Returns true when the RECOVERY menu is open.
static func overwhelm(t: TestCase, f: Dictionary, c: EncounterController, continues: int) -> bool:
	for i: int in continues:
		if i > 0:
			await walk_back(t, f)
		if not await walk_to_menu(t, f, c):
			return false
		t.assert_true(await pick(t, f, CONTINUE), "Continue was offered (%d)" % i)
		if i < continues - 1:
			t.assert_true(await resumed(t, f, c), "movement resumed after Continue %d" % i)
	await EncounterFixture.drive_ui(t, f["ui"], [] as Array[String],
			func() -> bool: return menu_open(f) or c.is_torn_down(), BUDGET_S)
	return menu_open(f)


## A path (BFS over free cells) from `from` to the nearest cell for which `goal.call(cell)` is true.
static func path_to(grid: WorldGrid, from: Vector2i, goal: Callable, player: Object) -> Array[Vector2i]:
	var parent: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var at_cell: Vector2i = queue[head]
		head += 1
		if goal.call(at_cell):
			var path: Array[Vector2i] = []
			var at: Vector2i = at_cell
			while at != from:
				path.push_front(at)
				at = parent[at]
			return path
		for next: Vector2i in WorldGrid.neighbors4(at_cell):
			if parent.has(next) or grid.is_blocked(next, player):
				continue
			parent[next] = at_cell
			queue.append(next)
	return []


## Real steps toward Cooper, planned again before every step, until a menu opens. The player aims
## for a cell `min_d` to `max_d` from Cooper (so the trailing puppy is in the zone wanted).
static func walk_toward(t: TestCase, f: Dictionary, c: EncounterController, min_d: int = 2, max_d: int = 3,
		max_steps: int = 30) -> bool:
	for i: int in max_steps:
		if menu_open(f):
			return true
		var cooper: Vector2i = cell(f["cooper"])
		var path: Array[Vector2i] = path_to(f["grid"], cell(f["player"]), func(at: Vector2i) -> bool:
			var d: int = WorldGrid.manhattan(at, cooper)
			return d >= min_d and d <= max_d, f["player"])
		if path.is_empty():
			break
		await EncounterFixture.step_player(f, path[0] - cell(f["player"]))
		await EncounterFixture.wait_frames(t, 2)
		if c.is_busy():
			await EncounterFixture.wait_until(t, func() -> bool: return menu_open(f), 6.0)
	return menu_open(f)


## The greeting at tier 0 up to the contact: Continue at the approach checkpoint and at the close one,
## through to the teardown. Build the fixture with OPEN (open ground): on the default geometry a fence
## and Emma keep the puppy from reaching Cooper, so there is no contact there (T25).
static func greet_to_contact(t: TestCase, f: Dictionary, c: EncounterController) -> void:
	t.assert_true(await walk_toward(t, f, c), "the approach checkpoint opened")
	t.assert_true(await pick(t, f, CONTINUE), "Continue at the approach")
	t.assert_true(await resumed(t, f, c), "movement resumed")
	t.assert_true(await walk_toward(t, f, c, 1, 1), "the close checkpoint opened")
	t.assert_true(await pick(t, f, CONTINUE), "Continue at the close checkpoint")
	await EncounterFixture.drive_ui(t, f["ui"], [] as Array[String],
			func() -> bool: return c.is_torn_down(), BUDGET_S)
	t.assert_true(c.is_torn_down(), "the contact resolved the encounter")


# --- Restoration checks --------------------------------------------------------------------------------

## Emma's routine runs again: ticked, she leaves her cell (the cooldown and the dwell pass), and she
## is not stuck interacting.
static func assert_routine_runs(t: TestCase, f: Dictionary, label: String) -> void:
	var emma: Node = f["emma"]
	var start: Vector2i = cell(emma)
	var moved: bool = false
	for i: int in 400:
		emma.tick(0.5)
		await EncounterFixture.wait_frames(t, 1)
		if cell(emma) != start:
			moved = true
			break
	t.assert_true(moved, label + ": Emma's routine walked her away from her cell")
	t.assert_false(emma.get_interactable().is_busy(), label + ": she is not interacting")


# --- Camera and restoration ------------------------------------------------------------------------

## The router camera follows the player at zoom 1 with no focus anchor under the player.
static func camera_on_player(f: Dictionary) -> bool:
	var camera: Node = f["router"].get_camera()
	# The scene's own zoom (1 outdoors; the house carries the PD-1 trial's 2, art-pass-1 T19), never a focus zoom.
	var z: float = float(f["router"].get_scene_zoom(f["router"].get_current_scene_id()))
	return camera.get_target() == f["player"] and camera.zoom == Vector2(z, z) \
			and f["player"].get_node_or_null(CameraFocus.ANCHOR_NAME) == null
