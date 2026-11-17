## encounter-emma-cooper T13: the EncounterController's observing and greeting (zones, tier
## reactions, Cooper's surge inside his lead, the checkpoints, the Space menu, Q, the leave rule),
## with the REAL controllers through the shared fixture (tests/encounter/encounter_fixture.gd).
## Nothing is mocked: the greeting is reached through the real staging (E on Emma, the real menu
## pick) and the player's real steps. GameState is restored by EncounterFixture.dispose. Every await
## has a frame or time budget.
##
## Geometry of the default fixture (the staging is deterministic): Emma ends on (16, 15), Cooper
## starts on (16, 14), the player stands on (13, 16) and the puppy on (12, 16), so walking EAST along
## row 16 brings the puppy into Cooper's approach zone and then the close zone.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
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
const KEEP: String = "Keep watching"
const SAY_HI: String = "Go say hi after all"
const START_PLAYER: Vector2i = Vector2i(13, 16)
const START_PUPPY: Vector2i = Vector2i(12, 16)
const TIER_0: Dictionary = {}
const TIER_1: Dictionary = {"stress": 60.0}
const TIER_2: Dictionary = {"stress": 60.0, "confidence": 30.0}
const BUDGET_S: float = 12.0

# Per-frame sampling (see _sample_start).
var _sample_f: Dictionary = {}
var _sample_c: EncounterController = null
var _frames: int = 0
var _lead_max: int = 0
var _pre_puppy: Vector2i = Vector2i(-1, -1)
var _pre_cooper: Vector2i = Vector2i(-1, -1)
var _dialogue_frames: int = 0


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


func _phase(c: EncounterController, name: String) -> Callable:
	return func() -> bool: return c.get_phase_name() == name


func _menu_open(f: Dictionary) -> bool:
	return f["ui"].is_choice_open()


## E on Emma, the conversation, `choice`, then the staging, until the session reaches `phase`.
func _start(f: Dictionary, c: EncounterController, choice: String, phase: String) -> void:
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [choice] as Array[String],
			_phase(c, phase), BUDGET_S)
	assert_eq(left, [] as Array[String], "every pick used")
	assert_eq(c.get_phase_name(), phase, "the staging reached " + phase)


## A staged encounter with a puppy of `temperament` and `stats` (the controller reads the
## temperament at setup and the stats at the first approach). Returns {f, c}.
func _staged(stats: Dictionary, temperament: String, choice: String = GREET, extra: Dictionary = {}) -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	assert_true(f["ok"], "fixture built")
	GameState.puppy.temperament_id = temperament
	for stat: String in stats:
		GameState.puppy.set_stat(stat, float(stats[stat]))
	var c: EncounterController = _controller(f, extra)
	await _start(f, c, choice, "GREETING" if choice == GREET else "OBSERVING")
	return {"f": f, "c": c}


## Real player steps in `dir` until a menu is open (a checkpoint, once its beats ran). True when open.
func _walk_to_menu(f: Dictionary, c: EncounterController, dir: Vector2i = Vector2i.RIGHT, max_steps: int = 12) -> bool:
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


## The player and the puppy are put back where they started (the player "walked back"), and the
## puppy's trail is reset. A teleport on purpose: with the swap off the player cannot walk back
## through the puppy that trails behind, and the walk back is not what is under test.
func _walk_back(f: Dictionary) -> void:
	var facing: Vector2i = Vector2i.RIGHT
	assert_true(f["player_mover"].place(START_PLAYER, facing), "the player stands back")
	assert_true(f["puppy"].get_mover().place(START_PUPPY), "the puppy stands back")
	f["puppy"].follow.reset()
	await EncounterFixture.wait_frames(self, 3)


func _lead_reach() -> int:
	return int(EncounterDB.load_default().get_tuning("staging")["lead_reach"])


func _sample_start(f: Dictionary, c: EncounterController) -> void:
	_sample_f = f
	_sample_c = c
	_frames = 0
	_lead_max = 0
	_dialogue_frames = 0
	if not _tree().process_frame.is_connected(_on_frame):
		_tree().process_frame.connect(_on_frame)


func _sample_stop() -> void:
	if _tree().process_frame.is_connected(_on_frame):
		_tree().process_frame.disconnect(_on_frame)
	_sample_f = {}
	_sample_c = null


## Every frame: Cooper's distance to Emma, the dogs' cells at the last frame the controller was free,
## and whether a dialogue is on screen.
func _on_frame() -> void:
	var f: Dictionary = _sample_f
	if f.is_empty() or not is_instance_valid(f["cooper"]) or not is_instance_valid(f["emma"]) \
			or not is_instance_valid(f["puppy"]) or _sample_c == null or not is_instance_valid(_sample_c):
		return
	_frames += 1
	_lead_max = maxi(_lead_max, WorldGrid.manhattan(_cell(f["cooper"]), _cell(f["emma"])))
	if not _sample_c.is_busy():
		_pre_puppy = _cell(f["puppy"])
		_pre_cooper = _cell(f["cooper"])
	if is_instance_valid(f["ui"]) and f["ui"].is_dialogue_open():
		_dialogue_frames += 1


# --- 1. Each tier shows its emote and its move on the real dogs ---------------------------------

## Walks into the approach zone with a puppy of `stats` and `temperament`, and checks what both real
## dogs show at the first checkpoint.
func _check_tier(tier: int, stats: Dictionary, temperament: String, emote: String) -> void:
	var s: Dictionary = await _staged(stats, temperament)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var cooper_start: Vector2i = c.get_stage_result()["cooper_start"]
	_sample_start(f, c)
	var label: String = "tier %d %s" % [tier, temperament]
	assert_true(await _walk_to_menu(f, c), label + ": the checkpoint opened")
	var session: EncounterSession = c.get_session()
	assert_eq(session.get_tier(), tier, label + ": the tier was read on entering the approach zone")
	assert_eq(c.get_phase_name(), "CONTEXT_DECISION", label + ": the session paused at the checkpoint")
	assert_eq(c.get_zone(), "approach", label + ": in the approach zone")
	assert_eq(session.get_last_zone(), "approach")
	assert_true(c.holds_lock() and _has_lock(), label + ": movement is paused by the encounter lock")
	assert_eq(session.get_cooper_state(), "EXCITED", label + ": Cooper noticed the puppy")
	assert_eq(f["puppy"].get_emote_text(), emote, label + ": the puppy shows its emote")
	assert_eq(f["cooper"].get_emote_text(), "!", label + ": Cooper shows !")
	var puppy: Vector2i = _cell(f["puppy"])
	var cooper: Vector2i = _cell(f["cooper"])
	if tier == 2:
		assert_eq(WorldGrid.manhattan(puppy, _pre_puppy), 1, label + ": the puppy backed up one cell")
		assert_true(WorldGrid.manhattan(puppy, cooper_start) > WorldGrid.manhattan(_pre_puppy, cooper_start),
				label + ": ... away from Cooper")
	else:
		assert_eq(puppy, _pre_puppy, label + ": the puppy stays where it is")
	assert_true(cooper != cooper_start, label + ": Cooper moved")
	assert_true(WorldGrid.manhattan(cooper, puppy) < WorldGrid.manhattan(cooper_start, puppy),
			label + ": ... toward the puppy")
	assert_true(WorldGrid.manhattan(cooper, _cell(f["emma"])) <= _lead_reach(), label + ": inside his lead")
	assert_true(WorldGrid.manhattan(cooper, puppy) >= 3, label + ": the surge did not enter the close zone")
	assert_true(f["cooper"].is_held(), label + ": Cooper stays held")
	assert_false(f["puppy"].is_held(), label + ": the puppy is released again")
	assert_true(f["puppy"].follow.is_bound(), label + ": ... and follows the player")
	assert_true(f["player_mover"].swap_partner == null, label + ": no swap partner")
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([CONTINUE, GIVE_ROOM, ASK, END]),
			label + ": the checkpoint menu")
	assert_true(_lead_max <= _lead_reach(), label + ": Cooper never left his lead")
	await _finish(f, c)
	await _end(f, c)


func test_tier_0_non_playful_shows_a_question_mark_and_stays() -> void:
	await _check_tier(0, TIER_0, "curious", "?")


func test_tier_0_cautious_also_shows_a_question_mark() -> void:
	await _check_tier(0, TIER_0, "cautious", "?")


func test_tier_0_playful_shows_an_exclamation_mark_and_stays() -> void:
	await _check_tier(0, TIER_0, "playful", "!")


func test_tier_1_shows_dots_and_stays() -> void:
	await _check_tier(1, TIER_1, "curious", "...")


func test_tier_2_shows_dots_and_backs_up_one_cell() -> void:
	await _check_tier(2, TIER_2, "curious", "...")


func test_temperament_changes_only_the_tier_0_emote_never_the_tier() -> void:
	var seen: Array = []
	for temperament: String in ["curious", "cautious", "playful"]:
		var s: Dictionary = await _staged(TIER_1, temperament)
		var f: Dictionary = s["f"]
		var c: EncounterController = s["c"]
		_sample_start(f, c)
		assert_true(await _walk_to_menu(f, c), temperament + ": the checkpoint opened")
		seen.append([c.get_session().get_tier(), f["puppy"].get_emote_text(),
				c.get_session().get_cooper_state(), _cell(f["puppy"]) == _pre_puppy])
		await _finish(f, c)
		await _end(f, c)
	assert_eq(seen, [[1, "...", "EXCITED", true], [1, "...", "EXCITED", true], [1, "...", "EXCITED", true]],
			"the same stats give the same tier, emote and move for every temperament")


# --- 2. Zone events: once per entry, again on re-entry, a second checkpoint for the close zone ---

func test_zone_events_fire_once_per_entry_and_again_on_reentry() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	_sample_start(f, c)
	var session: EncounterSession = c.get_session()
	assert_true(await _walk_to_menu(f, c), "the first checkpoint opened (approach)")
	assert_eq(session.get_last_zone(), "approach")
	assert_true(await _pick(f, CONTINUE), "Continue was on the menu")
	assert_true(await _resumed(f, c), "movement resumed")
	assert_eq(c.get_phase_name(), "GREETING")
	assert_false(c.holds_lock(), "the lock is popped")
	assert_false(_has_lock(), "... and nobody holds it")
	await EncounterFixture.wait_frames(self, 30)  # standing in the zone: no second event
	assert_false(_menu_open(f), "no second checkpoint while the puppy stays in the zone")
	assert_eq(c.get_phase_name(), "GREETING")
	# Back out to the observation zone: a zone change with nothing visible, no pause.
	await _walk_back(f)
	assert_eq(c.get_zone(), "observation", "the puppy is back in the observation zone")
	assert_eq(session.get_last_zone(), "observation", "the session saw the zone change")
	assert_false(_menu_open(f), "leaving the zone pauses nothing")
	assert_eq(c.get_phase_name(), "GREETING")
	# Walking in again fires the zone event again: a new checkpoint.
	assert_true(await _walk_to_menu(f, c), "the checkpoint opened again on re-entry")
	assert_eq(session.get_last_zone(), "approach")
	assert_eq(session.get_cooper_state(), "EXCITED", "Cooper is still excited")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c))
	# Walking on into the close zone opens the second kind of checkpoint at once.
	assert_true(await _walk_to_menu(f, c), "the close zone opened a checkpoint")
	assert_eq(session.get_last_zone(), "close")
	assert_eq(c.get_zone(), "close")
	assert_true(WorldGrid.manhattan(_cell(f["puppy"]), _cell(f["cooper"])) >= 2, "the dogs are not in contact")
	assert_true(_lead_max <= _lead_reach(), "Cooper never left his lead")
	await _finish(f, c)
	await _end(f, c)


# --- 3. Cooper's lead is never exceeded, sampled every frame -------------------------------------

func test_cooper_never_leaves_his_lead_over_a_whole_greeting() -> void:
	var s: Dictionary = await _staged(TIER_2, "curious")  # tier 2: retreat and surge
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var cooper_cells: Array[Vector2i] = []
	var cooper_steps: Array[Vector2i] = []
	f["cooper"].get_mover().step_started.connect(func(from: Vector2i, to: Vector2i) -> void:
		cooper_cells.append(to)
		cooper_steps.append(Vector2i(WorldGrid.manhattan(from, to), WorldGrid.manhattan(to, _cell(f["emma"])))))
	_sample_start(f, c)
	assert_true(await _walk_to_menu(f, c), "the approach checkpoint opened")
	assert_true(await _pick(f, CONTINUE))
	assert_true(await _resumed(f, c))
	assert_true(await _walk_to_menu(f, c), "the close checkpoint opened")
	assert_true(_frames > 20, "the lead was sampled on many frames (%d)" % _frames)
	assert_true(_lead_max <= _lead_reach(), "Cooper's distance to Emma never exceeded the lead (max %d)" % _lead_max)
	assert_false(cooper_cells.is_empty(), "Cooper took scripted steps")
	assert_true(cooper_cells.size() <= int(EncounterDB.load_default().get_tuning("timings")["cooper_surge_steps"]) * 2,
			"at most the surge steps per checkpoint")
	for step: Vector2i in cooper_steps:
		assert_eq(step.x, 1, "every step of Cooper is one adjacent cell")
		assert_true(step.y <= _lead_reach(), "every step of Cooper ends inside the lead")
	await _finish(f, c)
	await _end(f, c)


func test_cooper_step_refuses_a_cell_outside_the_lead() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var emma: Vector2i = _cell(f["emma"])
	var grid: WorldGrid = f["grid"]
	var edge: Vector2i = Vector2i(-1, -1)  # a free cell exactly at the lead with a free neighbor beyond it
	var beyond: Vector2i = Vector2i(-1, -1)
	for dx: int in range(-_lead_reach(), _lead_reach() + 1):
		for dy: int in range(-_lead_reach(), _lead_reach() + 1):
			var cell: Vector2i = emma + Vector2i(dx, dy)
			if WorldGrid.manhattan(cell, emma) != _lead_reach() or grid.is_blocked(cell, f["cooper"]):
				continue
			for dir: Vector2i in WorldGrid.DIRECTIONS_4:
				if edge.x < 0 and WorldGrid.manhattan(cell + dir, emma) == _lead_reach() + 1 \
						and not grid.is_blocked(cell + dir, f["cooper"]):
					edge = cell
					beyond = cell + dir
	assert_true(edge.x >= 0, "the fixture world has a cell at the lead with a free cell beyond it")
	assert_eq(WorldGrid.manhattan(edge, emma), _lead_reach(), "the edge cell is at the lead")
	assert_eq(WorldGrid.manhattan(beyond, emma), _lead_reach() + 1, "the next cell is outside it")
	assert_true(f["cooper"].is_held(), "Cooper is held after the staging")
	assert_true(f["cooper"].get_mover().place(edge), "Cooper stands at the edge of his lead")
	assert_false(c._cooper_step(beyond, "approach"), "a step that leaves the lead is refused")
	assert_eq(_cell(f["cooper"]), edge, "Cooper did not move")
	var inside: Vector2i = edge  # a step that ends inside the lead: from `beyond` back to the edge
	assert_true(f["cooper"].get_mover().place(beyond), "Cooper stands one cell beyond (test setup)")
	assert_true(c._cooper_step(inside, "approach"), "a step inside the lead is carried out")
	await EncounterFixture.wait_until(self, func() -> bool: return not f["cooper"].get_mover().is_moving(), 1.0)
	assert_eq(_cell(f["cooper"]), inside, "Cooper stepped inside")
	await _end(f, c)


# --- 4. The checkpoint menu and Space ------------------------------------------------------------

func test_checkpoint_menu_offers_only_what_applies_and_continue_resumes() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	# No room behind Emma: Give them more room is not offered.
	var behind: Vector2i = _cell(f["emma"]) + (c.get_stage_result()["axis"] as Vector2i)
	var blocker: Node2D = Node2D.new()
	(f["world"] as Node).add_child(blocker)
	assert_true((f["grid"] as WorldGrid).occupy(blocker, behind), "the cell behind Emma is taken")
	assert_false(c._has_room_behind(), "no room behind Emma")
	assert_true(await _walk_to_menu(f, c), "the checkpoint opened")
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([CONTINUE, ASK, END]),
			"Continue, Ask Emma (Cooper is excited) and End, no Give them more room")
	assert_true(await _pick(f, CONTINUE), "Continue was offered")
	assert_true(await _resumed(f, c), "movement resumed")
	assert_eq(c.get_phase_name(), "GREETING", "back to GREETING")
	assert_false(c.holds_lock(), "the lock is popped")
	assert_false(_has_lock())
	assert_false(c.is_busy())
	var before: Vector2i = _cell(f["player_mover"].get_parent())
	assert_true(await EncounterFixture.step_player(f, Vector2i.DOWN), "the player can move again")
	assert_true(_cell(f["player_mover"].get_parent()) != before, "... and did")
	(f["grid"] as WorldGrid).vacate(blocker)
	blocker.free()
	await _end(f, c)


func test_space_in_observing_offers_keep_watching_say_hi_and_end() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious", WATCH)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(c.get_session().get_history()["staged"], "this watch was staged")
	assert_true(c.request_menu(), "Space opened a menu in OBSERVING")
	assert_true(c.is_busy(), "the controller is busy while it is open")
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([KEEP, SAY_HI, END]), "keep watching, say hi, end")
	assert_false(c.request_menu(), "Space again while the menu is open does nothing")
	assert_true(await _pick(f, KEEP))
	assert_true(await _resumed(f, c))
	assert_eq(c.get_phase_name(), "OBSERVING", "still OBSERVING")
	assert_false(_menu_open(f))
	assert_true(c.request_menu(), "Space works again")
	await EncounterFixture.wait_frames(self, 2)
	assert_true(await _pick(f, SAY_HI))
	assert_true(await _resumed(f, c))
	assert_eq(c.get_phase_name(), "GREETING", "go say hi after all -> GREETING")
	await _end(f, c)


func test_space_in_observing_without_a_stage_has_no_say_hi() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_ENCOUNTER))
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_TUNING))
	tuning["staging"]["observe_min"] = 60  # no stage can be found
	var c: EncounterController = _controller(f, {"db": EncounterDB.from_data(shipped, tuning)})
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, f["ui"], [WATCH, "Let's watch from here"] as Array[String],
			_phase(c, "OBSERVING"), BUDGET_S)
	assert_eq(c.get_phase_name(), "OBSERVING", "watch from here")
	assert_false(c.get_session().get_history()["staged"], "nothing was staged")
	assert_true(c.request_menu(), "Space opened a menu")
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([KEEP, END]), "no go say hi without a stage")
	await _end(f, c)


func test_space_in_greeting_offers_the_menu_without_continue() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(c.request_menu(), "Space opened a menu in GREETING")
	assert_eq(c.get_phase_name(), "CONTEXT_DECISION", "the session paused")
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(f["ui"].get_choice_options(), PackedStringArray([GIVE_ROOM, END]),
			"no Continue (not a checkpoint), no Ask Emma (Cooper is calm)")
	await _finish(f, c)
	assert_eq(c.get_session().get_outcome(), "CALM_OBSERVATION", "End without contact ends calmly")
	await _end(f, c)


func test_space_does_nothing_when_busy_or_in_other_states() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	assert_false(c.request_menu(), "AVAILABLE: Space does nothing")
	await _start(f, c, GREET, "GREETING")
	assert_true(await _walk_to_menu(f, c), "a checkpoint is open")
	assert_true(c.is_busy(), "the controller is busy")
	assert_false(c.request_menu(), "while a checkpoint menu is open Space does nothing")
	assert_eq(f["ui"].get_choice_options().size(), 4, "the menu is untouched")
	await _finish(f, c)
	assert_false(c.request_menu(), "after the end Space does nothing")
	assert_false(c.is_observing_allowed(), "... and observing is over")
	await _end(f, c)


# --- OBSERVING: reactions without a pause, and cues that last -----------------------------------

## Walks east (real steps) until the puppy is in `zone`, with no menu allowed to open.
func _walk_into_zone(f: Dictionary, c: EncounterController, zone: String) -> bool:
	for i: int in 12:
		if c.get_zone() == zone:
			return true
		await EncounterFixture.step_player(f, Vector2i.RIGHT)
		await EncounterFixture.wait_frames(self, 2)
	return c.get_zone() == zone


func _check_observing_reaction(stats: Dictionary, temperament: String, emote: String) -> void:
	var s: Dictionary = await _staged(stats, temperament, WATCH)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var cooper_start: Vector2i = _cell(f["cooper"])
	assert_eq(f["cooper"].get_emote_text(), "", "calm Cooper shows nothing")
	_sample_start(f, c)
	assert_true(await _walk_into_zone(f, c, "approach"), "the puppy reached the approach zone")
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(c.get_phase_name(), "OBSERVING", "watching never pauses")
	assert_false(_menu_open(f), "no checkpoint menu while watching")
	assert_false(c.is_busy())
	assert_false(_has_lock(), "no lock")
	assert_eq(c.get_session().get_cooper_state(), "EXCITED", "Cooper noticed the puppy")
	assert_eq(f["puppy"].get_emote_text(), emote, "the puppy shows its tier cue")
	assert_eq(f["cooper"].get_emote_text(), "!", "Cooper shows !")
	assert_eq(_cell(f["cooper"]), cooper_start, "Cooper did not surge: the reaction is the emotes only")
	assert_false(f["puppy"].is_held(), "the puppy was not held to back up")
	assert_eq(c.get_session().get_tier(), 1 if stats == TIER_1 else (2 if stats == TIER_2 else 0))
	# The cues last: sampled every frame for a few seconds (react_s is 1.2 s, repeats every 1 s).
	var gaps: Array[int] = [0, 0]
	var deadline: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		if f["puppy"].get_emote_text() != emote:
			gaps[0] += 1
		if f["cooper"].get_emote_text() != "!":
			gaps[1] += 1
	assert_eq(gaps, [0, 0], "both emotes stayed on while the state lasted")
	assert_true(_lead_max <= _lead_reach(), "Cooper stayed inside his lead")
	await _end(f, c)


func test_observing_reaction_tier_0_shows_emotes_without_pausing() -> void:
	await _check_observing_reaction(TIER_0, "curious", "?")


func test_observing_reaction_tier_2_does_not_back_up_in_observing() -> void:
	await _check_observing_reaction(TIER_2, "curious", "...")


# --- 5. The leave rule ---------------------------------------------------------------------------

func test_walking_beyond_leave_radius_ends_politely_with_walked_away() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var completions: Array = []
	c.completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		completions.append([id, outcome, Array(tags)]))
	_sample_start(f, c)
	var radius: int = int(EncounterDB.load_default().get_tuning("leave_radius"))
	var emma: Vector2i = _cell(f["emma"])
	# Straight south along the staged retreat path (column 13), the puppy trailing behind.
	var steps: int = 0
	while steps < 14 and not c.get_session().is_resolved() and not c.is_torn_down():
		assert_true(WorldGrid.manhattan(_cell(f["player"]), emma) <= radius or c.get_session().is_resolved(),
				"inside the radius until the encounter resolved")
		await EncounterFixture.step_player(f, Vector2i.DOWN)
		await EncounterFixture.wait_frames(self, 2)
		steps += 1
	assert_true(c.get_session().is_resolved(), "walking away resolved the encounter")
	assert_true(WorldGrid.manhattan(_cell(f["player"]), emma) > radius, "the player stood beyond leave_radius")
	var bubble: Control = f["ui"].get_bubble(f["emma"])
	assert_true(bubble != null, "Emma said goodbye in a bubble")
	await EncounterFixture.wait_until(self, func() -> bool: return c.is_torn_down(), 4.0)
	assert_true(c.is_torn_down(), "the encounter tore down")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_eq(c.get_session().get_outcome(), "CALM_OBSERVATION", "walking away from a calm state")
	assert_true(c.get_session().get_history()["walked_away"], "the walked_away fact")
	assert_eq(completions.size(), 1, "recorded once")
	assert_eq(completions[0][1], "CALM_OBSERVATION")
	assert_true((completions[0][2] as Array).has("walked_away"), "the walked_away tag")
	assert_true(GameState.is_encounter_completed("emma_cooper"), "the record is in place")
	assert_eq(_dialogue_frames, 0, "no modal closing dialogue opened")
	assert_false(f["ui"].is_dialogue_open(), "no dialogue is open")
	assert_false(_has_lock(), "no lock is held")
	await _end(f, c)


# --- 6. No swap ----------------------------------------------------------------------------------

func test_stepping_into_the_idle_puppy_only_turns() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_eq(_cell(f["player"]), START_PLAYER)
	assert_eq(_cell(f["puppy"]), START_PUPPY)
	await EncounterFixture.step_player(f, Vector2i.LEFT)  # the puppy stands directly west
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(_cell(f["player"]), START_PLAYER, "the player did not move")
	assert_eq(_cell(f["puppy"]), START_PUPPY, "the puppy was not swapped")
	assert_eq(f["player_mover"].facing, Vector2i.LEFT, "the player only turned")
	assert_true(f["player_mover"].swap_partner == null, "no swap partner")
	await _end(f, c)


# --- 7. Q ----------------------------------------------------------------------------------------

func _row_line(db: EncounterDB, id: String) -> String:
	for row: Dictionary in db.get_observations():
		if row["id"] == id:
			return str(row["line"])
	return ""


func test_q_before_the_decision_sets_observed_first_and_costs_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	var before: Dictionary = GameState.to_dict()
	var locks: Array = Array(GameState.get_input_lock_reasons())
	assert_false(c.get_session().get_history()["observed_before_decision"])
	assert_true(c.is_observing_allowed(), "Emma and Cooper are near the player")
	var lines: Array[String] = c.observe_lines()
	assert_false(lines.is_empty(), "Q returned lines")
	assert_true(c.get_session().get_history()["observed_before_decision"], "observed before the decision")
	assert_eq(GameState.to_dict(), before, "Q changed no stat and no record")
	assert_eq(Array(GameState.get_input_lock_reasons()), locks, "Q took no lock")
	await _end(f, c)


func test_q_before_talking_describes_the_idle_dogs_not_only_the_distance() -> void:
	# T24: Emma, Cooper and the puppy are near and idle, nobody has talked yet. A dog that stands still
	# and is not mid-step reads "still", so Cooper's calm row matches and its line is in the toast.
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var db: EncounterDB = EncounterDB.load_default()
	assert_false(f["cooper"].is_held(), "Cooper is not held before the talk")
	assert_false(f["cooper"].get_mover().is_moving(), "Cooper is not mid-step")
	assert_eq(f["cooper"].get_emote_text(), "", "Cooper shows no emote")
	var before: Dictionary = GameState.to_dict()
	var locks: Array = Array(GameState.get_input_lock_reasons())
	var lines: Array[String] = c.observe_lines()
	assert_true(c.get_session().get_history()["observed_before_decision"], "observed before the decision")
	assert_true(lines.has(_row_line(db, "cooper_calm")), "Cooper's line (no emote, still): %s" % [lines])
	assert_true(lines.has(str(db.get_distance_phrases()[c.get_zone()])), "the distance phrase: %s" % [lines])
	assert_true(lines.size() >= 2, "more than the distance alone: %s" % [lines])
	assert_eq(GameState.to_dict(), before, "Q changed no stat")
	assert_eq(Array(GameState.get_input_lock_reasons()), locks, "Q took no lock")
	# The puppy shows its curious "?" (tier 0): its line joins, because emote and move match its row.
	assert_true(f["puppy"].react("curious"), "the puppy shows an emote")
	assert_eq(f["puppy"].get_emote_text(), "?", "the puppy shows ?")
	var with_puppy: Array[String] = c.observe_lines()
	assert_true(with_puppy.has(_row_line(db, "puppy_tier0_default")), "the puppy's line: %s" % [with_puppy])
	assert_true(with_puppy.has(_row_line(db, "cooper_calm")), "Cooper's line: %s" % [with_puppy])
	assert_eq(with_puppy.size(), 3, "the puppy line, Cooper's line and the distance")
	assert_eq(with_puppy[0], _row_line(db, "puppy_tier0_default"), "the puppy line comes first")
	# Cooper shows an emote that no calm row names: his line is not shown (the cue rule is unchanged).
	assert_true(f["cooper"].react("excited"), "Cooper shows !")
	var excited: Array[String] = c.observe_lines()
	assert_false(excited.has(_row_line(db, "cooper_calm")), "no line for a cue that is not shown: %s" % [excited])
	await _end(f, c)


func test_q_after_the_decision_does_not_set_observed_first() -> void:
	var s: Dictionary = await _staged(TIER_0, "curious")
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var before: Dictionary = GameState.to_dict()
	var lines: Array[String] = c.observe_lines()
	assert_false(lines.is_empty(), "Q returned lines")
	assert_false(c.get_session().get_history()["observed_before_decision"], "too late: no fact")
	assert_eq(GameState.to_dict(), before, "no stat changed")
	assert_false(_has_lock(), "no lock taken")
	assert_eq(c.get_phase_name(), "GREETING", "the session did not move")
	# The calm Cooper beside Emma: the cue table's calm row and the distance in words.
	var db: EncounterDB = EncounterDB.load_default()
	assert_true(lines.has(_row_line(db, "cooper_calm")), "Cooper's calm line")
	assert_true(lines.has(str(db.get_distance_phrases()["observation"])), "the distance phrase")
	await _end(f, c)


func _check_q(stats: Dictionary, temperament: String, puppy_row: String) -> void:
	var s: Dictionary = await _staged(stats, temperament)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await _walk_to_menu(f, c), "the checkpoint opened")
	var db: EncounterDB = EncounterDB.load_default()
	var before: Dictionary = GameState.to_dict()
	var locks: Array = Array(GameState.get_input_lock_reasons())
	var emote: String = f["puppy"].get_emote_text()
	var lines: Array[String] = c.observe_lines()
	assert_true(lines.has(_row_line(db, puppy_row)), "the puppy line matches what it shows (%s, %s): %s" % [
			puppy_row, emote, lines])
	assert_true(lines.has(_row_line(db, "cooper_excited")), "Cooper's line matches his ! and his step: %s" % [lines])
	assert_true(lines.has(str(db.get_distance_phrases()["approach"])), "the distance in words")
	assert_eq(lines.size(), 3, "the puppy line, Cooper's line and the distance")
	assert_eq(GameState.to_dict(), before, "Q changed no stat")
	assert_eq(Array(GameState.get_input_lock_reasons()), locks, "Q took no lock")
	assert_eq(f["puppy"].get_emote_text(), emote, "Q changed no emote")
	await _finish(f, c)
	await _end(f, c)


func test_q_matches_a_tier_0_curious_puppy() -> void:
	await _check_q(TIER_0, "curious", "puppy_tier0_default")


func test_q_matches_a_tier_0_playful_puppy() -> void:
	await _check_q(TIER_0, "playful", "puppy_tier0_playful")


func test_q_matches_a_tier_1_puppy() -> void:
	await _check_q(TIER_1, "curious", "puppy_tier1")


func test_q_matches_a_tier_2_puppy_that_backed_up() -> void:
	await _check_q(TIER_2, "curious", "puppy_tier2")


func test_is_observing_allowed_depends_on_the_distance_to_both() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = _controller(f)
	assert_true(c.is_observing_allowed(), "near both")
	assert_false(c.is_observing_allowed(1), "not within one cell")
	assert_eq(c.get_zone(), "approach", "the dogs are 3 cells apart in the fixture")
	c.teardown("cancelled")
	assert_false(c.is_observing_allowed(), "torn down")
	assert_eq(c.get_zone(), "")
	await _end(f, c)
