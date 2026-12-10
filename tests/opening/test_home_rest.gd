## home-actions T9: the rest slice on the PRODUCTION data and the REAL driver (`home_instant = false`). The player makes room (the only cell beside the bed is the one it
## stands on), the puppy walks to the free cell beside the bed on real steps (never onto the bed tile), turns through all four facings, sits, lies down
## (`get_pose() == "lie_down"`), gets up again, and only then does the result text apply day1.puppy_rested, energy +15, stress -5 and home.rest.result = rested, once.
## A bed with no free cell beside it BLOCKS and writes nothing; leaving the house mid-sleep clears the pose and writes nothing. Every wait has a budget.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const HomeSequences := preload("res://scripts/menus/home_sequences.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []
const BED: Vector2i = Vector2i(1, 8)
## The one cell beside the bed (the toy basket is east of it, the wall west): the player stands here, facing the bed.
const BED_SIDE: Vector2i = Vector2i(1, 7)
const WATCH_MS: int = 15000
const SCALE: float = 4.0
const RESTED: String = "day1.puppy_rested"


func _quick(env: Env) -> bool:
	env.home_instant = false
	env.home_tick_scale = SCALE
	return await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK)


func _to_the_bed(env: Env) -> void:
	var arrived: bool = await env.walk_to(BED_SIDE)
	if not arrived:
		arrived = await env.walk_to(BED_SIDE)  # the first test of a process pays the cold-start frames: one retry from where it stopped
	assert_true(arrived, "walked to the bed")
	await env.turn_toward(Vector2i.DOWN)


func _mid_stats() -> void:
	GameState.puppy.set_stat("energy", 40.0)
	GameState.puppy.set_stat("stress", 50.0)


## E on the bed, "Let {puppy} nap", then the acknowledgement line. The run starts when that dialogue ends.
func _ask(env: Env) -> void:
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press(KEY_1 if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(1)


func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _watch(env: Env, actions: HomeActions, player_start: Vector2i = BED_SIDE) -> Dictionary:
	var dog: DogController = env.puppy()
	var out: Dictionary = {"dog_cells": [dog.get_mover().cell] as Array[Vector2i], "player_cells": [player_start] as Array[Vector2i],
			"poses": {}, "facings": {}, "ok": false}
	var deadline: int = Time.get_ticks_msec() + WATCH_MS
	while actions.is_running() and actions.get_phase() == HomeActions.ACTING and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		if actions.get_phase() != HomeActions.ACTING:
			break
		var cell: Vector2i = dog.get_mover().cell
		if cell != (out["dog_cells"] as Array[Vector2i])[-1]:
			(out["dog_cells"] as Array[Vector2i]).append(cell)
		var pcell: Vector2i = env.player.get_mover().cell
		if pcell != (out["player_cells"] as Array[Vector2i])[-1]:
			(out["player_cells"] as Array[Vector2i]).append(pcell)
		(out["poses"] as Dictionary)[dog.get_pose()] = true
		if cell == BED_SIDE:
			(out["facings"] as Dictionary)[dog.get_mover().facing] = true
	out["ok"] = actions.get_phase() != HomeActions.ACTING
	out["end_cell"] = dog.get_mover().cell
	return out


func _finish(env: Env) -> PackedStringArray:
	var shown: PackedStringArray = []
	await env.finish_home_action(shown)
	await env.frames(2)
	return shown


func test_quick_mode_the_puppy_walks_to_the_bed_turns_lies_down_and_gets_up_once() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	var puppy: DogController = env.puppy()
	await _to_the_bed(env)
	_mid_stats()
	var energy: float = GameState.puppy.get_stat("energy")
	var stress: float = GameState.puppy.get_stat("stress")
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING, "the run started after the acknowledgement")
	assert_eq(GameState.get_flag(RESTED), null, "nothing is written before the sequence was shown")
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"], "the run left ACTING in time")
	var cells: Array[Vector2i] = w["dog_cells"]
	for i: int in range(1, cells.size()):
		assert_eq(_dist(cells[i], cells[i - 1]), 1, "step %d from %s to %s is one cell (no placement jump)" % [i, cells[i - 1], cells[i]])
		assert_true(cells[i] != BED, "the puppy never stood on the bed tile")
	assert_eq(w["end_cell"], BED_SIDE, "the puppy ended on the free cell beside the bed")
	assert_true((w["player_cells"] as Array[Vector2i]).size() >= 2 and _dist((w["player_cells"] as Array[Vector2i])[1], BED_SIDE) == 1, "the player stepped aside to make room: %s" % [w["player_cells"]])
	assert_eq((w["facings"] as Dictionary).size(), 4, "it turned through all four facings: %s" % [(w["facings"] as Dictionary).keys()])
	assert_true((w["poses"] as Dictionary).has("sit") and (w["poses"] as Dictionary).has("lie_down"), "it sat and lay down: %s" % [(w["poses"] as Dictionary).keys()])
	assert_eq(puppy.get_pose(), "stand", "and stood up again at the end")
	var shown: PackedStringArray = await _finish(env)
	assert_true(shown.size() >= 1, "the result text was shown: %s" % [shown])
	assert_has(shown[0], "turns around, lies down and falls asleep")
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(RESTED), true)
	assert_eq(GameState.get_flag("home.rest.result"), "rested")
	assert_eq(GameState.puppy.get_stat("energy"), energy + 15.0, "energy +15")
	assert_eq(GameState.puppy.get_stat("stress"), stress - 5.0, "stress -5")
	assert_false(puppy.is_held(), "the hold was released")
	assert_eq(puppy.get_pose(), "stand", "no leased pose is left")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
	# Once only: the puppy now stands on the only cell beside the bed, so a second E is not possible; the ask dialogue itself takes the rested line
	# (and records no request), which is what the player would get, and no run starts.
	var started: int = actions.get_started_count()
	var stats: Dictionary = GameState.puppy.to_dict()
	var again := DialogueRunner.new(DialogueDB.load_default(), GameState)
	assert_true(again.start("house.bed"))
	assert_has(" ".join(again.current()["text"]), "good nap")
	assert_eq(GameState.get_flag("home.request"), null, "the rested line records no new request")
	assert_eq(actions.get_started_count(), started, "no second run")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	await env.free_all()


func test_menu_mode_resting_before_the_meeting_borrows_the_openings_hold_and_gives_it_back() -> void:
	var env := Env.new()
	env.home_instant = false
	env.home_tick_scale = SCALE
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var actions: HomeActions = env.main.get_home_actions()
	var opening: Node = env.main.get_opening()
	var puppy: DogController = env.puppy()
	assert_true(opening.is_holding_puppy() and puppy.is_held(), "the opening holds the puppy (the meeting is pending)")
	await _to_the_bed(env)
	_mid_stats()
	await _ask(env)
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"])
	assert_eq(w["end_cell"], BED_SIDE)
	await _finish(env)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(RESTED), true)
	assert_eq(GameState.get_flag("day1.met_puppy"), null, "resting is not meeting")
	assert_true(puppy.is_held() and opening.is_holding_puppy(), "the meeting is still pending and still holds the puppy")
	assert_eq(puppy.get_pose(), "sit", "the opening's own waiting pose is back (the lease pose is gone)")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


## The player has no cell to step to and nothing else is free beside the bed: the run is BLOCKED, the player is told, nothing is written and no pose is left.
func test_no_free_cell_beside_the_bed_blocks_the_rest_and_writes_nothing() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_bed(env)
	_mid_stats()
	var grid: WorldGrid = env.router.get_world().call("get_grid")
	var dog: DogController = env.puppy()
	var blockers: Array[Node] = []
	for around: Vector2i in [BED_SIDE + Vector2i.UP, BED_SIDE + Vector2i.RIGHT, BED_SIDE + Vector2i.LEFT]:
		if grid.in_bounds(around) and not grid.is_blocked(around, dog):
			var blocker := Node.new()
			if grid.occupy(blocker, around):
				blockers.append(blocker)
			else:
				blocker.free()  # the puppy itself stands there: taken too
	var stats: Dictionary = GameState.puppy.to_dict()
	var flags: Dictionary = GameState.flags.duplicate(true)
	flags.erase("home.request")
	await _ask(env)
	assert_true(await env.wait_until(func() -> bool: return actions.get_phase() == HomeActions.IDLE), "the run ended")
	assert_eq(actions.get_last_outcome(), "blocked")
	assert_true(env.ui.is_toast_visible() and env.ui.get_toast_text() == "Not right now.", "the player is told")
	assert_eq(GameState.get_flag(RESTED), null, "nothing written")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	var after: Dictionary = GameState.flags.duplicate(true)
	after.erase("home.request")
	assert_eq(after, flags, "no flag changed")
	assert_eq(dog.get_pose(), "stand", "no pose is left")
	assert_false(dog.is_held(), "the hold was released")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	for blocker: Node in blockers:
		grid.vacate(blocker)
		blocker.free()
	await env.free_all()


## Leaving the house while the puppy sleeps ends the run with nothing written and no pose left on the puppy.
func test_leaving_the_house_mid_sleep_clears_the_pose_and_writes_nothing() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	var puppy: DogController = env.puppy()
	await _to_the_bed(env)
	_mid_stats()
	var stats: Dictionary = GameState.puppy.to_dict()
	await _ask(env)
	assert_true(await env.wait_until(func() -> bool: return puppy.get_pose() == "lie_down"), "the puppy lay down")
	assert_true(await env.router.go_to("neighborhood", "from_house"), "the scene changed")
	await env.frames(4)
	assert_eq(actions.get_phase(), HomeActions.IDLE, "the run ended")
	assert_eq(puppy.get_pose(), "stand", "the leased pose is gone")
	assert_eq(GameState.get_flag(RESTED), null, "nothing written")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_the_production_sequence_and_dialogues_agree_for_every_variant() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file(), str(seqs.get_errors()))
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(seqs.validate_against(db), PackedStringArray(), "the sequence file matches the dialogues")
	var rec: Dictionary = seqs.get_sequence("rest")
	assert_eq(rec["ask"], "house.bed")
	assert_eq(rec["result"], "house.bed_rested")
	assert_eq(rec["done_flag"], RESTED)
	var first: Dictionary = db.get_dialogue("house.bed_rested")["nodes"][db.get_dialogue("house.bed_rested")["start"]]
	assert_false(first.has("effects"), "the result's first node is text only (round 3): the effects live in the sequence data")
	var shapes: Dictionary = {}
	for temperament: String in ["default", "curious", "cautious", "playful"]:
		var variant: Dictionary = seqs.variant_for("rest", temperament)
		assert_eq(variant["facts"], {"home.rest.result": "rested"})
		var effects: Array = seqs.effects_for("rest", variant)
		assert_eq(effects[0], {"set_flag": RESTED}, "%s: the commit sets the done flag first" % temperament)
		for fact: String in variant["facts"]:
			assert_true({"set_flag": fact, "value": variant["facts"][fact]} in effects, "%s: %s is written by the commit" % [temperament, fact])
		assert_true(HomeSequences.declared_cost(variant["steps"]) <= 6.0, "%s: the declared cost leaves time to walk" % temperament)
		var ops: PackedStringArray = []
		for step: Dictionary in variant["steps"]:
			ops.append("%s:%s" % [step["op"], step.get("kind", step.get("pose", step.get("s", "")))])
		shapes[",".join(ops)] = temperament
		assert_eq(variant["stats"], {"energy": 15.0, "stress": -5.0}, "%s: the nap's numbers" % temperament)
	assert_eq(shapes.size(), 4, "four different sequences: %s" % [shapes.values()])
