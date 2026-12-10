## home-actions T5: the breakfast slice on the PRODUCTION data and the REAL driver (`home_instant = false`): the bowl is filled, the puppy walks over on
## real collision-respecting steps (never a placement jump), stands beside the bowl facing it, the bowl is empty, and only then the result text applies
## day1.fed_puppy, energy +10, bond +2 and the published fact home.fed.result = ate, once. The sequence works in MENU (the puppy is held by the opening's
## meeting and the run borrows that hold) and in QUICK (a free puppy: an owned hold). A boxed-in puppy BLOCKS and writes nothing. Every wait has a budget.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const HomeProps := preload("res://scripts/menus/home_props.gd")
const HomeSequences := preload("res://scripts/menus/home_sequences.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []
const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const WATCH_MS: int = 15000
## The sequence clock runs 4 times faster than production (steps and motions stay real); the captures judge the production pace.
const SCALE: float = 4.0
const FED: String = "day1.fed_puppy"


func _quick(env: Env) -> bool:
	env.home_instant = false
	env.home_tick_scale = SCALE
	return await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK)


func _to_the_bowl(env: Env) -> void:
	var arrived: bool = await env.walk_to(BOWL_FRONT)
	if not arrived:
		arrived = await env.walk_to(BOWL_FRONT)  # the first test of a process pays the cold-start frames: one retry from where it stopped
	assert_true(arrived, "walked to the bowl")
	await env.turn_toward(Vector2i.UP)


func _mid_stats() -> void:
	GameState.puppy.set_stat("energy", 50.0)
	GameState.puppy.set_stat("bond", 50.0)


## E on the bowl, "Fill the bowl", then the acknowledgement line. The run starts when that dialogue ends.
func _ask(env: Env) -> void:
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press(KEY_1 if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(1)


## Watches the run frame by frame until it commits (or ends otherwise). Returns the dog's cells, the facing at the end, and what the bowl showed.
func _watch(env: Env, actions: HomeActions) -> Dictionary:
	var probe := HomeProps.new()
	assert_true(probe.bind(env.router.get_world()), "the bowl props bind")
	var dog: DogController = env.puppy()
	var player: Node = env.player
	var out: Dictionary = {"cells": [dog.get_mover().cell] as Array[Vector2i], "player_cells": [player.get_mover().cell] as Array[Vector2i],
			"full_seen": false, "empty_at_end": false, "ok": false}
	var deadline: int = Time.get_ticks_msec() + WATCH_MS
	while actions.is_running() and actions.get_phase() == HomeActions.ACTING and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		var cell: Vector2i = dog.get_mover().cell
		if cell != (out["cells"] as Array[Vector2i])[-1]:
			(out["cells"] as Array[Vector2i]).append(cell)
		var pcell: Vector2i = player.get_mover().cell
		if pcell != (out["player_cells"] as Array[Vector2i])[-1]:
			(out["player_cells"] as Array[Vector2i]).append(pcell)
		if probe.is_bowl_full():
			out["full_seen"] = true
	out["ok"] = actions.get_phase() != HomeActions.ACTING
	out["end_cell"] = dog.get_mover().cell
	out["end_facing"] = dog.get_mover().facing
	out["player_end"] = player.get_mover().cell
	out["player_facing"] = player.get_mover().facing
	out["bowl_cell"] = probe.get_bowl_cell()
	out["empty_at_end"] = not probe.is_bowl_full()
	return out


func _assert_walked_on_real_steps(w: Dictionary, label: String) -> void:
	var cells: Array[Vector2i] = w["cells"]
	assert_true(cells.size() >= 2, "%s: the puppy moved" % label)
	for i: int in range(1, cells.size()):
		assert_eq(absi(cells[i].x - cells[i - 1].x) + absi(cells[i].y - cells[i - 1].y), 1,
				"%s: step %d from %s to %s is one cell (no placement jump)" % [label, i, cells[i - 1], cells[i]])


## The player does not stand in front of the bowl while it is shown (its sprite would hide the bowl and the puppy): one real step back, one real step
## home, and it faces the bowl again at the end.
func _assert_player_steps_back_and_returns(w: Dictionary, label: String) -> void:
	var cells: Array[Vector2i] = w["player_cells"]
	assert_eq(cells, [BOWL_FRONT, BOWL_FRONT + Vector2i.DOWN, BOWL_FRONT] as Array[Vector2i], "%s: the player stepped back and returned" % label)
	assert_eq(w["player_end"], BOWL_FRONT)
	assert_eq(w["player_facing"], Vector2i.UP, "%s: facing the bowl again" % label)
	assert_true(w["end_cell"] != BOWL_FRONT, "%s: the puppy did not take the player's place" % label)


func _assert_fed_beside_the_bowl(w: Dictionary, label: String) -> void:
	var end: Vector2i = w["end_cell"]
	var bowl: Vector2i = w["bowl_cell"]
	assert_eq(absi(end.x - bowl.x) + absi(end.y - bowl.y), 1, "%s: the puppy ends beside the bowl" % label)
	assert_eq(w["end_facing"], bowl - end, "%s: and faces it" % label)


func _finish(env: Env) -> PackedStringArray:
	var shown: PackedStringArray = []
	await env.finish_home_action(shown)
	await env.frames(2)
	return shown


# --- the real driver ---------------------------------------------------------------------------------------

func test_quick_mode_the_puppy_walks_to_the_filled_bowl_and_eats_once() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	var puppy: DogController = env.puppy()
	await _to_the_bowl(env)
	_mid_stats()
	var energy: float = GameState.puppy.get_stat("energy")
	var bond: float = GameState.puppy.get_stat("bond")
	assert_false(puppy.is_held(), "QUICK: a free puppy")
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING, "the run started after the acknowledgement")
	assert_true(GameState.get_input_lock_reasons().has("home_action"), "the player waits")
	assert_eq(GameState.get_flag(FED), null, "nothing is written before the sequence was shown")
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"], "the run left ACTING in time")
	assert_true(w["full_seen"], "the bowl was shown full")
	_assert_walked_on_real_steps(w, "QUICK")
	_assert_fed_beside_the_bowl(w, "QUICK")
	_assert_player_steps_back_and_returns(w, "QUICK")
	assert_true(w["empty_at_end"], "the bowl is empty again at the end")
	var shown: PackedStringArray = await _finish(env)
	assert_true(shown.size() >= 1, "the result text was shown: %s" % [shown])
	assert_has(shown[0], "eats until it is empty", "and says what the sprites showed")
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(FED), true)
	assert_eq(GameState.get_flag("home.fed.result"), "ate")
	assert_eq(GameState.puppy.get_stat("energy"), energy + 10.0, "energy +10")
	assert_eq(GameState.puppy.get_stat("bond"), bond + 2.0, "bond +2")
	assert_false(puppy.is_held(), "the hold was released")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
	# Once only: the second visit takes the already-fed line, starts no run and changes nothing.
	var started: int = actions.get_started_count()
	var stats: Dictionary = GameState.puppy.to_dict()
	var second: PackedStringArray = await env.talk(1)
	assert_true(second.size() >= 1)
	assert_has(second[0], "already had breakfast")
	assert_eq(actions.get_started_count(), started, "no second run")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	await env.free_all()


func test_menu_mode_feeding_before_the_meeting_borrows_the_openings_hold_and_gives_it_back() -> void:
	var env := Env.new()
	env.home_instant = false
	env.home_tick_scale = SCALE
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var actions: HomeActions = env.main.get_home_actions()
	var opening: Node = env.main.get_opening()
	var puppy: DogController = env.puppy()
	assert_true(opening.is_holding_puppy() and puppy.is_held(), "the opening holds the puppy (the meeting is pending)")
	await _to_the_bowl(env)
	_mid_stats()
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"])
	_assert_walked_on_real_steps(w, "MENU")
	_assert_fed_beside_the_bowl(w, "MENU")
	_assert_player_steps_back_and_returns(w, "MENU")
	assert_true(w["full_seen"] and w["empty_at_end"], "full, then empty")
	await _finish(env)
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(FED), true)
	assert_eq(GameState.get_flag("day1.met_puppy"), null, "feeding is not meeting: nothing else was claimed")
	assert_true(puppy.is_held() and opening.is_holding_puppy(), "the meeting is still pending and still holds the puppy")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


## When the cell behind the player is taken, the step back is skipped: the player stays in front of the bowl and the run still commits.
func test_a_taken_cell_behind_the_player_skips_the_step_back_and_still_feeds() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_bowl(env)
	_mid_stats()
	var grid: WorldGrid = env.router.get_world().call("get_grid")
	var blocker := Node.new()
	var behind: Vector2i = BOWL_FRONT + Vector2i.DOWN
	assert_true(grid.occupy(blocker, behind), "the cell behind the player is taken")
	await _ask(env)
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"])
	assert_eq(w["player_cells"], [BOWL_FRONT] as Array[Vector2i], "the player did not move")
	_assert_fed_beside_the_bowl(w, "behind taken")
	await _finish(env)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(FED), true)
	grid.vacate(blocker)
	blocker.free()
	await env.free_all()


## The player may stand on the other free cell beside the bowl (the side): the puppy takes the front cell, which the player does not occupy.
func test_the_player_beside_the_bowl_works_too_and_the_puppy_takes_the_front() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	var side: Vector2i = Vector2i(9, 1)
	var arrived: bool = await env.walk_to(side)
	if not arrived:
		arrived = await env.walk_to(side)
	assert_true(arrived, "walked to the cell beside the bowl")
	await env.turn_toward(Vector2i.RIGHT)
	_mid_stats()
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"])
	_assert_fed_beside_the_bowl(w, "side")
	assert_eq(w["end_cell"], BOWL_FRONT, "the puppy took the front cell")
	assert_eq(w["player_end"], side, "the player is back where it stood")
	await _finish(env)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(FED), true)
	await env.free_all()


## The puppy cannot reach any cell beside the bowl: the run is BLOCKED, the player is told, nothing is written and the bowl is back as it was.
func test_a_boxed_in_puppy_blocks_the_feeding_and_writes_nothing() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_bowl(env)
	_mid_stats()
	var probe := HomeProps.new()
	assert_true(probe.bind(env.router.get_world()))
	var grid: WorldGrid = env.router.get_world().call("get_grid")
	var dog: DogController = env.puppy()
	var blockers: Array[Node] = []
	# The cell behind the player too: the step back frees the bowl's front cell for the puppy, so a boxed-in puppy needs the player to stay put.
	var cells: Array[Vector2i] = [BOWL_FRONT + Vector2i.DOWN]
	for d: Vector2i in WorldGrid.DIRECTIONS_4:
		cells.append(probe.get_bowl_cell() + d)
	for c: Vector2i in cells:
		if grid.in_bounds(c) and not grid.is_blocked(c, dog):
			var blocker := Node.new()
			assert_true(grid.occupy(blocker, c), "boxed in at %s" % c)
			blockers.append(blocker)
	var stats: Dictionary = GameState.puppy.to_dict()
	var flags: Dictionary = GameState.flags.duplicate(true)
	flags.erase("home.request")
	await _ask(env)
	assert_true(await env.wait_until(func() -> bool: return actions.get_phase() == HomeActions.IDLE), "the run ended")
	assert_eq(actions.get_last_outcome(), "blocked")
	assert_true(env.ui.is_toast_visible() and env.ui.get_toast_text() == "Not right now.", "the player is told")
	assert_eq(GameState.get_flag(FED), null, "nothing written")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	var after: Dictionary = GameState.flags.duplicate(true)
	after.erase("home.request")
	assert_eq(after, flags, "no flag changed")
	assert_false(probe.is_bowl_full(), "the bowl is restored: still empty")
	assert_false(dog.is_held(), "the hold was released")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	for blocker: Node in blockers:
		grid.vacate(blocker)
		blocker.free()
	await env.free_all()


# --- the data ----------------------------------------------------------------------------------------------

func test_the_production_sequences_and_dialogues_agree_for_every_variant() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file(), str(seqs.get_errors()))
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(seqs.validate_against(db), PackedStringArray(), "the sequence file matches the dialogues")
	assert_true(seqs.has_sequence("feed"))
	var rec: Dictionary = seqs.get_sequence("feed")
	assert_eq(rec["ask"], "house.food_bowl")
	assert_eq(rec["result"], "house.food_bowl_ate")
	assert_eq(rec["done_flag"], FED)
	var first: Dictionary = db.get_dialogue("house.food_bowl_ate")["nodes"][db.get_dialogue("house.food_bowl_ate")["start"]]
	assert_false(first.has("effects"), "the result's first node is text only (round 3): the effects live in the sequence data")
	for temperament: String in ["default", "curious", "cautious", "playful"]:
		var variant: Dictionary = seqs.variant_for("feed", temperament)
		assert_eq(variant["facts"], {"home.fed.result": "ate"}, "%s: the facts it publishes" % temperament)
		var effects: Array = seqs.effects_for("feed", variant)
		assert_eq(effects[0], {"set_flag": FED}, "%s: the commit sets the done flag first" % temperament)
		for fact: String in variant["facts"]:
			assert_true({"set_flag": fact, "value": variant["facts"][fact]} in effects, "%s: %s is written by the commit" % [temperament, fact])
		assert_eq(variant["stats"], {"energy": 10.0, "bond": 2.0}, "%s: the breakfast numbers" % temperament)


func test_the_temperament_variants_differ_in_what_the_sprites_can_show() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file())
	var shapes: Dictionary = {}
	for temperament: String in ["default", "curious", "cautious", "playful"]:
		var ops: PackedStringArray = []
		for step: Dictionary in seqs.variant_for("feed", temperament)["steps"]:
			ops.append("%s:%s" % [step["op"], step.get("kind", step.get("state", step.get("count", "")))])
		shapes[",".join(ops)] = temperament
	assert_eq(shapes.size(), 4, "four different sequences: %s" % [shapes.values()])
