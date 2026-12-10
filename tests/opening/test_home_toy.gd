## home-actions T8: the toy slices on the PRODUCTION data and the REAL driver (`home_instant = false`). Ball: the sprite appears at the player's side, rolls cell by
## cell along a free line of at least three cells, the puppy walks after it on real steps until it is on the ball, the ball rolls two cells back, the puppy
## follows, the sprite is freed. Tug: the bone sprite sits beside the player, the puppy walks next to it, the bone nudges side to side while the puppy bobs, the
## puppy hops, the sprite is freed. Only then does the result text apply day1.played_with_puppy, the A-009 stat numbers and the facts home.toy.choice and
## home.toy.result = played, once. No free spot BLOCKS and writes nothing. Every wait has a budget.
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
## The cell north of the toy basket (2, 8): the player faces it from here.
const BASKET_FRONT: Vector2i = Vector2i(2, 7)
const WATCH_MS: int = 15000
## The sequence clock runs 4 times faster than production (steps and motions stay real); the captures judge the production pace.
const SCALE: float = 4.0
const PLAYED: String = "day1.played_with_puppy"


func _quick(env: Env) -> bool:
	env.home_instant = false
	env.home_tick_scale = SCALE
	return await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK)


func _to_the_basket(env: Env) -> void:
	var arrived: bool = await env.walk_to(BASKET_FRONT)
	if not arrived:
		arrived = await env.walk_to(BASKET_FRONT)  # the first test of a process pays the cold-start frames: one retry from where it stopped
	assert_true(arrived, "walked to the toy basket")
	await env.turn_toward(Vector2i.DOWN)


func _mid_stats() -> void:
	for stat: String in ["energy", "bond", "stress"]:
		GameState.puppy.set_stat(stat, 50.0)


## E on the basket, the toy `key` (1 tug, 2 ball), then the acknowledgement line. The run starts when that dialogue ends.
func _ask(env: Env, key: Key) -> void:
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press(key if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(1)


func _sprite(env: Env, name: String) -> Sprite2D:
	var actors: Node = env.router.get_world().get_node_or_null("Actors")
	return actors.get_node_or_null("Home" + name.capitalize()) as Sprite2D if actors != null else null


func _sprite_cell(sprite: Sprite2D) -> Vector2i:
	return WorldGrid.world_to_cell(sprite.position - HomeProps.FLOOR_OFFSET)


func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Watches the run frame by frame until it leaves ACTING. Records the dog's cells, the toy sprite's distinct cells in order, whether it nudged, the dog's
## distance to the sprite at each change of the dog's cell, and the sprite's cell the first time the dog stood on or beside it.
func _watch(env: Env, actions: HomeActions, toy: String) -> Dictionary:
	var dog: DogController = env.puppy()
	var out: Dictionary = {"dog_cells": [dog.get_mover().cell] as Array[Vector2i], "sprite_cells": [] as Array[Vector2i], "nudged": false, "sprite_seen": false,
			"player_cell": env.player.get_mover().cell, "gaps": [] as Array[int], "hopped": false}
	var deadline: int = Time.get_ticks_msec() + WATCH_MS
	while actions.is_running() and actions.get_phase() == HomeActions.ACTING and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		if actions.get_phase() != HomeActions.ACTING:
			break
		var sprite: Sprite2D = _sprite(env, toy)
		var cell: Vector2i = dog.get_mover().cell
		if cell != (out["dog_cells"] as Array[Vector2i])[-1]:
			(out["dog_cells"] as Array[Vector2i]).append(cell)
			if sprite != null:
				(out["gaps"] as Array[int]).append(_dist(cell, _sprite_cell(sprite)))
		if sprite != null:
			out["sprite_seen"] = true
			var sc: Vector2i = _sprite_cell(sprite)
			var cells: Array[Vector2i] = out["sprite_cells"]
			if cells.is_empty() or cells[-1] != sc:
				cells.append(sc)
			if sprite.offset != Vector2.ZERO:
				out["nudged"] = true
		if dog.is_lease_motion_running():
			out["hopped"] = true
	out["ok"] = actions.get_phase() != HomeActions.ACTING
	out["end_cell"] = dog.get_mover().cell
	out["sprite_after"] = _sprite(env, toy)
	return out


func _assert_walked_on_real_steps(w: Dictionary, label: String) -> void:
	var cells: Array[Vector2i] = w["dog_cells"]
	assert_true(cells.size() >= 2, "%s: the puppy moved" % label)
	for i: int in range(1, cells.size()):
		assert_eq(_dist(cells[i], cells[i - 1]), 1, "%s: step %d from %s to %s is one cell (no placement jump)" % [label, i, cells[i - 1], cells[i]])


func _finish(env: Env) -> PackedStringArray:
	var shown: PackedStringArray = []
	await env.finish_home_action(shown)
	await env.frames(2)
	return shown


# --- the ball ----------------------------------------------------------------------------------------------

func test_quick_mode_the_ball_rolls_the_puppy_follows_it_and_brings_it_back_once() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	var puppy: DogController = env.puppy()
	await _to_the_basket(env)
	_mid_stats()
	var bond: float = GameState.puppy.get_stat("bond")
	var energy: float = GameState.puppy.get_stat("energy")
	var stress: float = GameState.puppy.get_stat("stress")
	await _ask(env, KEY_2)
	assert_eq(actions.get_phase(), HomeActions.ACTING, "the run started after the acknowledgement")
	assert_eq(GameState.get_flag(PLAYED), null, "nothing is written before the sequence was shown")
	var w: Dictionary = await _watch(env, actions, "ball")
	assert_true(w["ok"], "the run left ACTING in time")
	assert_true(w["sprite_seen"], "the ball was shown")
	_assert_walked_on_real_steps(w, "ball")
	var cells: Array[Vector2i] = w["sprite_cells"]
	assert_true(cells.size() >= 4, "the ball moved cell by cell and came back: %s" % [cells])
	for i: int in range(1, cells.size()):
		assert_eq(_dist(cells[i], cells[i - 1]), 1, "ball step %d is one cell (no jump)" % i)
	var far: Vector2i = cells[0]
	for c: Vector2i in cells:
		if _dist(c, cells[0]) > _dist(far, cells[0]):
			far = c
	assert_true(_dist(far, cells[0]) >= 3, "it rolled at least three cells: %s" % [cells])
	assert_true(_dist(cells[-1], cells[0]) < _dist(far, cells[0]), "and rolled back toward the start: %s" % [cells])
	assert_true((w["gaps"] as Array[int]).min() == 0, "the puppy reached the ball: %s" % [w["gaps"]])
	assert_true(w["sprite_after"] == null, "the ball sprite was freed")
	var shown: PackedStringArray = await _finish(env)
	assert_true(shown.size() >= 1, "the result text was shown: %s" % [shown])
	assert_has(shown[0], "goes after the ball", "and says what the sprites showed")
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(PLAYED), true)
	assert_eq(GameState.get_flag("home.toy.choice"), "ball")
	assert_eq(GameState.get_flag("home.toy.result"), "played")
	assert_eq(GameState.puppy.get_stat("bond"), bond + 2.0, "bond +2")
	assert_eq(GameState.puppy.get_stat("energy"), energy - 6.0, "energy -6")
	assert_eq(GameState.puppy.get_stat("stress"), stress - 2.0, "stress -2")
	assert_false(puppy.is_held(), "the hold was released")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
	# Once only: the second visit takes the played line, starts no run and changes nothing.
	var started: int = actions.get_started_count()
	var stats: Dictionary = GameState.puppy.to_dict()
	var second: PackedStringArray = await env.talk(1)
	assert_true(second.size() >= 1)
	assert_has(second[0], "sprawled out", "the played line")
	assert_eq(actions.get_started_count(), started, "no second run")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	await env.free_all()


# --- the tug -----------------------------------------------------------------------------------------------

func test_menu_mode_the_tug_borrows_the_openings_hold_nudges_the_bone_and_gives_the_hold_back() -> void:
	var env := Env.new()
	env.home_instant = false
	env.home_tick_scale = SCALE
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var actions: HomeActions = env.main.get_home_actions()
	var opening: Node = env.main.get_opening()
	var puppy: DogController = env.puppy()
	assert_true(opening.is_holding_puppy() and puppy.is_held(), "the opening holds the puppy (the meeting is pending)")
	await _to_the_basket(env)
	_mid_stats()
	var bond: float = GameState.puppy.get_stat("bond")
	var energy: float = GameState.puppy.get_stat("energy")
	await _ask(env, KEY_1)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	var w: Dictionary = await _watch(env, actions, "bone")
	assert_true(w["ok"])
	assert_true(w["sprite_seen"], "the bone was shown")
	_assert_walked_on_real_steps(w, "tug")
	var cells: Array[Vector2i] = w["sprite_cells"]
	assert_eq(cells.size(), 1, "the bone stayed on one cell: %s" % [cells])
	assert_eq(_dist(cells[0], BASKET_FRONT), 1, "beside the player")
	assert_eq(_dist(w["end_cell"], cells[0]), 1, "the puppy ended beside the bone")
	assert_true(w["nudged"], "the bone nudged")
	assert_true(w["hopped"], "and the puppy moved with it")
	assert_true(w["sprite_after"] == null, "the bone sprite was freed")
	var shown: PackedStringArray = await _finish(env)
	assert_true(shown.size() >= 1)
	assert_has(shown[0], "pull on the bone toy")
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(PLAYED), true)
	assert_eq(GameState.get_flag("home.toy.choice"), "tug")
	assert_eq(GameState.get_flag("home.toy.result"), "played")
	assert_eq(GameState.puppy.get_stat("bond"), bond + 3.0, "bond +3")
	assert_eq(GameState.puppy.get_stat("energy"), energy - 8.0, "energy -8")
	assert_eq(GameState.get_flag("day1.met_puppy"), null, "playing is not meeting")
	assert_true(puppy.is_held() and opening.is_holding_puppy(), "the meeting is still pending and still holds the puppy")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


# --- blocked and cancelled ---------------------------------------------------------------------------------

## No free cell beside the player for the toy: the run is BLOCKED, the player is told, nothing is written and no sprite is left.
func test_no_free_cell_beside_the_player_blocks_both_toys_and_writes_nothing() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_basket(env)
	_mid_stats()
	var grid: WorldGrid = env.router.get_world().call("get_grid")
	var dog: DogController = env.puppy()
	var blockers: Array[Node] = []
	for d: Vector2i in WorldGrid.DIRECTIONS_4:
		var c: Vector2i = BASKET_FRONT + d
		if grid.in_bounds(c) and not grid.is_blocked(c, dog):
			var blocker := Node.new()
			if grid.occupy(blocker, c):
				blockers.append(blocker)
			else:
				blocker.free()  # the puppy itself stands there: that cell is taken for a toy too
	var stats: Dictionary = GameState.puppy.to_dict()
	var flags: Dictionary = GameState.flags.duplicate(true)
	flags.erase("home.request")
	for key: Key in [KEY_1, KEY_2]:
		await _ask(env, key)
		assert_true(await env.wait_until(func() -> bool: return actions.get_phase() == HomeActions.IDLE), "the run ended")
		assert_eq(actions.get_last_outcome(), "blocked")
		assert_true(env.ui.is_toast_visible() and env.ui.get_toast_text() == "Not right now.", "the player is told")
		assert_eq(GameState.get_flag(PLAYED), null, "nothing written")
		assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
		var after: Dictionary = GameState.flags.duplicate(true)
		after.erase("home.request")
		assert_eq(after, flags, "no flag changed")
		assert_true(_sprite(env, "ball") == null and _sprite(env, "bone") == null, "no toy sprite is left")
		assert_false(dog.is_held(), "the hold was released")
		assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
		await env.frames(30)  # the toast of the first run does not make the second look blocked by accident
	for blocker: Node in blockers:
		grid.vacate(blocker)
		blocker.free()
	await env.free_all()


## Leaving the house mid-play frees the toy sprite and writes nothing.
func test_leaving_the_house_mid_play_frees_the_toy_and_writes_nothing() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_basket(env)
	_mid_stats()
	var stats: Dictionary = GameState.puppy.to_dict()
	await _ask(env, KEY_2)
	assert_true(await env.wait_until(func() -> bool: return _sprite(env, "ball") != null), "the ball was shown")
	assert_true(await env.router.go_to("neighborhood", "from_house"), "the scene changed")
	await env.frames(4)
	assert_eq(actions.get_phase(), HomeActions.IDLE, "the run ended")
	assert_eq(GameState.get_flag(PLAYED), null, "nothing written")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	assert_true(await env.router.go_to("house", "from_outside"), "back in the house")
	assert_true(_sprite(env, "ball") == null, "no ball is left in the house")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


# --- the data ----------------------------------------------------------------------------------------------

func test_the_production_sequences_and_dialogues_agree_for_every_variant() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file(), str(seqs.get_errors()))
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(seqs.validate_against(db), PackedStringArray(), "the sequence file matches the dialogues")
	var rows: Array = [["toy_tug", "house.toy_tug_played", "tug", {"bond": 3.0, "energy": -8.0}],
			["toy_ball", "house.toy_ball_played", "ball", {"bond": 2.0, "energy": -6.0, "stress": -2.0}]]
	for row: Array in rows:
		assert_true(seqs.has_sequence(row[0]))
		var rec: Dictionary = seqs.get_sequence(row[0])
		assert_eq(rec["ask"], "house.toy_basket")
		assert_eq(rec["result"], row[1])
		assert_eq(rec["done_flag"], PLAYED)
		var nodes: Dictionary = db.get_dialogue(row[1])["nodes"]
		var first: Dictionary = nodes[db.get_dialogue(row[1])["start"]]
		assert_false(first.has("effects"), "%s: the result's first node is text only (round 3): the effects live in the sequence data" % row[0])
		for temperament: String in ["default", "curious", "cautious", "playful"]:
			var variant: Dictionary = seqs.variant_for(row[0], temperament)
			assert_eq(variant["facts"], {"home.toy.choice": row[2], "home.toy.result": "played"}, "%s %s: the facts it publishes" % [row[0], temperament])
			var effects: Array = seqs.effects_for(row[0], variant)
			assert_eq(effects[0], {"set_flag": PLAYED}, "%s %s: the commit sets the done flag first" % [row[0], temperament])
			for fact: String in variant["facts"]:
				assert_true({"set_flag": fact, "value": variant["facts"][fact]} in effects, "%s %s: %s is written by the commit" % [row[0], temperament, fact])
			assert_eq(variant["stats"], row[3], "%s %s: the A-009 numbers" % [row[0], temperament])
			assert_true(HomeSequences.declared_cost(variant["steps"]) <= 6.0, "%s %s: the declared cost leaves time to walk" % [row[0], temperament])


func test_the_temperament_variants_differ_in_what_the_sprites_can_show() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file())
	for id: String in ["toy_tug", "toy_ball"]:
		var shapes: Dictionary = {}
		for temperament: String in ["default", "curious", "cautious", "playful"]:
			var ops: PackedStringArray = []
			for step: Dictionary in seqs.variant_for(id, temperament)["steps"]:
				ops.append("%s:%s" % [step["op"], step.get("kind", step.get("action", step.get("count", "")))])
			shapes[",".join(ops)] = temperament
		assert_eq(shapes.size(), 4, "%s: four different sequences: %s" % [id, shapes.values()])
