## T14: HomeProgress (pure) and the outing-goal line, played once, only after the leash is attached.
## Until T22 wires attach() in the flow, these tests call the puppy lane's Leash.attach() themselves.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const HomeProgress := preload("res://scripts/menus/home_progress.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const NO_LOCKS: PackedStringArray = []


func _state(meet: Variant, food: Variant, leash: Variant) -> Node:
	var gs: Node = GameStateScript.new()
	if meet != null:
		gs.set_flag("day1.met_puppy", meet)
	if food != null:
		gs.set_flag("day1.fed_puppy", food)
	if leash != null:
		gs.set_flag("day1.has_leash", leash)
	return gs


func test_missing_for_all_eight_combinations_in_order() -> void:
	for bits: int in 8:
		var meet: bool = bits & 1 != 0
		var food: bool = bits & 2 != 0
		var leash: bool = bits & 4 != 0
		var gs: Node = _state(meet if meet else null, food if food else null, leash if leash else null)
		var expected: Array[String] = []
		if not meet:
			expected.append("meet")
		if not food:
			expected.append("food")
		if not leash:
			expected.append("leash")
		assert_eq(HomeProgress.missing(gs), expected, "meet=%s food=%s leash=%s" % [meet, food, leash])
		assert_eq(HomeProgress.is_ready(gs), expected.is_empty())
		gs.free()


func test_only_a_bool_true_counts() -> void:
	for junk: Variant in ["true", 1, 1.0, "yes", [], {}, false, null]:
		var gs: Node = _state(junk, true, true)
		assert_eq(HomeProgress.missing(gs), ["meet"], "%s is not a done meeting" % var_to_str(junk))
		gs.free()


func test_goal_ready_needs_everything_and_the_attached_leash_and_no_earlier_goal() -> void:
	var gs: Node = _state(true, true, true)
	assert_false(HomeProgress.goal_ready(gs), "collected but not attached")
	assert_true(Leash.attach(gs))
	assert_true(HomeProgress.goal_ready(gs), "all done and attached")
	gs.set_flag("opening.goal_given", true)
	assert_false(HomeProgress.goal_ready(gs), "once given, never ready again")
	gs.free()
	var partial: Node = _state(true, null, true)
	Leash.attach(partial)
	assert_false(HomeProgress.goal_ready(partial), "food missing")
	partial.free()


func test_the_home_dialogue_ids() -> void:
	for id: String in ["house.food_bowl", "house.leash", "puppy.first_meeting"]:
		assert_true(HomeProgress.is_home_dialogue(id))
	for id: String in ["house.bed", "house.toy_basket", "opening.goal", "neighborhood.sign", ""]:
		assert_false(HomeProgress.is_home_dialogue(id), id)


func _goal_count(log: Array) -> int:
	return log.count("started:opening.goal")


var _recorders: Array[Callable] = []


func _record(_env: Env) -> Array:
	var log: Array = []
	var recorder: Callable = func(id: String) -> void: log.append("started:" + id)
	Events.dialogue_started.connect(recorder)
	_recorders.append(recorder)
	return log


func _unrecord() -> void:
	for recorder: Callable in _recorders:
		if Events.dialogue_started.is_connected(recorder):
			Events.dialogue_started.disconnect(recorder)
	_recorders.clear()


func test_the_goal_plays_once_when_the_last_requirement_is_done_and_names_the_park() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var seen: Array = _record(env)
	GameState.set_flag("day1.met_puppy", true)
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag("day1.has_leash", true)
	Events.dialogue_ended.emit("house.food_bowl")
	await env.frames(3)
	assert_eq(_goal_count(seen), 0, "not attached: the goal does not play")
	assert_true(Leash.attach(), "the puppy lane's helper attaches (the flow's own call comes in T22)")
	Events.dialogue_ended.emit("house.leash")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the goal opened")
	assert_eq(env.ui.get_dialogue_id(), "opening.goal")
	assert_has(str(env.ui.get_current_line().get("text")).to_lower() + " ", "biscuit")
	assert_true(await env.finish_dialogue())
	assert_eq(_goal_count(seen), 1)
	assert_eq(GameState.get_flag("opening.goal_given"), true)
	Events.dialogue_ended.emit("house.food_bowl")
	Events.dialogue_ended.emit("puppy.first_meeting")
	await env.frames(4)
	assert_eq(_goal_count(seen), 1, "a second completion never replays it")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord()
	await env.free_all()


func test_the_goal_text_names_the_walks_purpose() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	GameState.set_flag("day1.met_puppy", true)
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag("day1.has_leash", true)
	Leash.attach()
	Events.dialogue_ended.emit("house.leash")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	var panels: Array[String] = [str(env.ui.get_current_line().get("text"))]
	await env.press(KEY_E)
	panels.append(str(env.ui.get_current_line().get("text")))
	assert_has(" ".join(panels).to_lower(), "park", "the player can say what the walk is for (AC-4)")
	assert_true(await env.finish_dialogue())
	_unrecord()
	await env.free_all()


func test_nothing_plays_while_anything_is_missing() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var seen: Array = _record(env)
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag("day1.has_leash", true)
	Leash.attach()
	Events.dialogue_ended.emit("house.food_bowl")
	await env.frames(4)
	assert_eq(_goal_count(seen), 0, "the puppy has not been met")
	GameState.set_flag("day1.met_puppy", true)
	Events.dialogue_ended.emit("puppy.first_meeting")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "met -> the goal plays")
	assert_true(await env.finish_dialogue())
	assert_eq(_goal_count(seen), 1)
	_unrecord()
	await env.free_all()


func test_a_dialogue_that_stays_open_past_the_wait_does_not_burn_the_goal_line() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var seen: Array = _record(env)
	GameState.set_flag("day1.met_puppy", true)
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag("day1.has_leash", true)
	Leash.attach()
	env.ui.say("", "Something else is still being said.", "test.long")  # stays open until dismissed
	await env.frames(2)
	assert_true(env.ui.is_dialogue_open())
	Events.dialogue_ended.emit("house.leash")
	await env.frames(80)  # past the 60-frame wait
	assert_eq(GameState.get_flag("opening.goal_given"), null, "the line was not marked given while it could not play")
	assert_eq(_goal_count(seen), 0)
	assert_false(GameState.get_input_lock_reasons().has("opening_goal"), "its lock was released")
	assert_true(await env.finish_dialogue())
	Events.dialogue_ended.emit("house.food_bowl")  # the next home dialogue ends: it tries again and now plays
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the goal plays on the retry")
	assert_eq(env.ui.get_dialogue_id(), "opening.goal")
	assert_true(await env.finish_dialogue())
	assert_eq(_goal_count(seen), 1)
	assert_eq(GameState.get_flag("opening.goal_given"), true)
	_unrecord()
	await env.free_all()


func test_nothing_slips_in_between_the_ending_dialogue_and_the_goal_line() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	GameState.set_flag("day1.met_puppy", true)
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag("day1.has_leash", true)
	Leash.attach()
	Events.dialogue_ended.emit("house.leash")
	assert_has(GameState.get_input_lock_reasons(), "opening_goal", "held from the moment the goal is due")
	assert_false(env.main.get_opening().get_pause_menu().can_open(), "so Esc cannot open the pause menu in the gap")
	await env.press(KEY_ESCAPE)
	assert_false(env.tree().paused, "no pause in the gap")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_true(await env.finish_dialogue())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()
