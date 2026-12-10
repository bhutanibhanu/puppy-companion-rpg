## home-actions T7: the first meeting on the PRODUCTION data and the REAL driver (`home_instant = false`, the sequence clock 4 times faster than production,
## steps and motions real). The held puppy SITS until the meeting; the three options only record a request; the player makes room and turns; the puppy
## comes over by temperament (approach, hesitation, retreat, contact, never a placement jump); the result writes day1.met_puppy, the stat numbers and the
## two facts once; the opening gives the puppy back at the RESULT's end. Every wait has a budget.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const HomeSequences := preload("res://scripts/menus/home_sequences.gd")
const FirstMeeting := preload("res://scripts/menus/first_meeting.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []
const WATCH_MS: int = 20000
const SCALE: float = 4.0
const CHOICES: Array[String] = ["kneel", "call", "space"]
const TEMPERAMENTS: Array[String] = ["default", "curious", "cautious", "playful"]


func _pick_of(temperament: String) -> int:
	var list: Array = ContentDB.load_default().list_temperaments()
	for i: int in list.size():
		if str(list[i]["id"]) == temperament:
			return i
	return -1


func _start(env: Env, temperament: String) -> Dictionary:
	env.home_instant = false
	env.home_tick_scale = SCALE
	var pick: int = _pick_of(temperament)
	assert_true(pick >= 0, "a pick for %s" % temperament)
	var log: Dictionary = await env.start_game(pick)
	assert_true(log["ok"], "the game started")
	assert_eq(GameState.puppy.temperament_id, temperament)
	return log


func _face_the_puppy(env: Env) -> void:
	var arrived: bool = await env.walk_to(Vector2i(7, 5))
	if not arrived:
		arrived = await env.walk_to(Vector2i(7, 5))  # the first test of a process pays the cold-start frames
	assert_true(arrived, "walked to the puppy")
	await env.turn_toward(Vector2i.RIGHT)


## E on the puppy, the intro, the menu option (1..3), the acknowledgement line; the run starts when that dialogue ends.
func _ask(env: Env, option: int) -> void:
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press([KEY_1, KEY_2, KEY_3][option - 1] if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(1)


func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Watches the run frame by frame until it leaves ACTING. Records the puppy's cells, the distance to the player at each new cell, the pose, the emotes and
## the final contact.
func _watch(env: Env, actions: HomeActions) -> Dictionary:
	var dog: DogController = env.puppy()
	var out: Dictionary = {"cells": [dog.get_mover().cell] as Array[Vector2i], "dists": [_dist(dog.get_mover().cell, env.player_cell())] as Array[int],
			"emotes": [] as Array[String], "poses": {}, "ok": false, "player_cells": [env.player_cell()] as Array[Vector2i]}
	var deadline: int = Time.get_ticks_msec() + WATCH_MS
	while actions.get_phase() == HomeActions.ACTING and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		if actions.get_phase() != HomeActions.ACTING:
			break
		var cell: Vector2i = dog.get_mover().cell
		if cell != (out["cells"] as Array[Vector2i])[-1]:
			(out["cells"] as Array[Vector2i]).append(cell)
		var pcell: Vector2i = env.player_cell()
		if pcell != (out["player_cells"] as Array[Vector2i])[-1]:
			(out["player_cells"] as Array[Vector2i]).append(pcell)
		(out["dists"] as Array[int]).append(_dist(cell, pcell))
		var emote: String = dog.get_emote_text()
		if emote != "" and not emote in (out["emotes"] as Array[String]):
			(out["emotes"] as Array[String]).append(emote)
		(out["poses"] as Dictionary)[dog.get_pose()] = true
	out["ok"] = actions.get_phase() != HomeActions.ACTING
	out["end_dog"] = dog.get_mover().cell
	out["end_player"] = env.player_cell()
	out["end_facing"] = dog.get_mover().facing
	out["end_pose"] = dog.get_pose()
	return out


func _assert_real_steps(w: Dictionary, label: String) -> void:
	var cells: Array[Vector2i] = w["cells"]
	for i: int in range(1, cells.size()):
		assert_eq(_dist(cells[i], cells[i - 1]), 1, "%s: dog step %d is one cell (no placement jump)" % [label, i])
	var pcells: Array[Vector2i] = w["player_cells"]
	for i: int in range(1, pcells.size()):
		assert_eq(_dist(pcells[i], pcells[i - 1]), 1, "%s: player step %d is one cell" % [label, i])


func _assert_contact(w: Dictionary, label: String) -> void:
	assert_eq(_dist(w["end_dog"], w["end_player"]), 1, "%s: the puppy ends adjacent to the player" % label)
	assert_eq(w["end_facing"], w["end_player"] - (w["end_dog"] as Vector2i), "%s: and faces the player" % label)


## The distances without the frames that repeat one (3,3,3,2,2,1 -> [3,2,1]): the shape of the approach.
func _shape(dists: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for d: int in dists:
		if out.is_empty() or out[-1] != d:
			out.append(d)
	return out


func _min_after_max(dists: Array[int]) -> bool:
	# The distance first grows (room made, a retreat, a far-side walk) and then falls to contact: approach exists.
	return dists.min() < dists.max() and dists[-1] == 1


func _finish(env: Env) -> PackedStringArray:
	var shown: PackedStringArray = []
	await env.finish_home_action(shown)
	await env.frames(2)
	return shown


## A whole meeting: the held puppy sits, the ask records, the run shows the beats, the result writes once and the opening gives the puppy back.
func _meeting(temperament: String, option: int, expected_result: String) -> Dictionary:
	var env := Env.new()
	await _start(env, temperament)
	var actions: HomeActions = env.main.get_home_actions()
	var opening: Node = env.main.get_opening()
	var dog: DogController = env.puppy()
	assert_true(dog.is_held() and opening.is_holding_puppy(), "the opening holds the puppy")
	assert_eq(dog.get_pose(), "sit", "the waiting puppy sits (the intro says so)")
	await _face_the_puppy(env)
	assert_eq(dog.get_pose(), "sit")
	GameState.puppy.set_stat("bond", 50.0)
	GameState.puppy.set_stat("confidence", 50.0)
	GameState.puppy.set_stat("stress", 50.0)
	var choice: String = CHOICES[option - 1]
	await _ask(env, option)
	assert_eq(actions.get_phase(), HomeActions.ACTING, "the run started after the acknowledgement")
	assert_eq(GameState.get_flag("day1.met_puppy"), null, "nothing is written before the sequence was shown")
	assert_true(dog.is_held() and opening.is_holding_puppy(), "still the opening's hold")
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"], "the run left ACTING in time")
	_assert_real_steps(w, choice + "/" + temperament)
	_assert_contact(w, choice + "/" + temperament)
	var shown: PackedStringArray = await _finish(env)
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag("day1.met_puppy"), true)
	assert_eq(GameState.get_flag("home.first_meeting.choice"), choice)
	assert_eq(GameState.get_flag("home.first_meeting.result"), expected_result)
	assert_true(shown.size() >= 1 and "Biscuit" in shown[0], "the result text was shown: %s" % [shown])
	assert_true(await env.wait_until(func() -> bool: return not dog.is_held()), "the opening gave the puppy back at the result's end")
	assert_false(opening.is_holding_puppy())
	assert_true(FirstMeeting.find_on(dog) == null, "the target is gone")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	w["shown"] = shown
	await env.free_all()
	return w


func test_kneel_with_a_cautious_puppy_hesitates_steps_back_then_comes_close() -> void:
	var w: Dictionary = await _meeting("cautious", 1, "hesitated_then_came")
	var dists: Array[int] = _shape(w["dists"])
	assert_true("..." in (w["emotes"] as Array[String]), "the uneasy beat showed (...): %s" % [w["emotes"]])
	# A real retreat: after the distance has been falling it rises again by one cell before contact.
	var best_fall_then_rise: bool = false
	for i: int in range(2, dists.size()):
		if dists[i] > dists[i - 1] and dists[i - 1] < dists[i - 2]:
			best_fall_then_rise = true
	assert_true(best_fall_then_rise, "the puppy stepped back after coming closer: %s" % [dists])
	assert_true(_min_after_max(dists), "and ended at contact: %s" % [dists])
	assert_true("<3" in (w["emotes"] as Array[String]), "the friendly response (heart) showed: %s" % [w["emotes"]])


func test_call_with_a_playful_puppy_hops_comes_over_and_sits_at_the_players_feet() -> void:
	var w: Dictionary = await _meeting("playful", 2, "came_over_with_hop")
	assert_true(_min_after_max(w["dists"]), "approach to contact: %s" % [_shape(w["dists"])])
	assert_true((w["poses"] as Dictionary).has("stand"), "it walked standing")
	assert_eq(w["end_pose"], "sit", "and sat at the player's feet")
	assert_true("<3" in (w["emotes"] as Array[String]), "heart: %s" % [w["emotes"]])


func test_space_with_a_curious_puppy_explores_the_far_side_and_comes_back() -> void:
	var w: Dictionary = await _meeting("curious", 3, "explored_then_came")
	var dists: Array[int] = _shape(w["dists"])
	assert_true(dists.max() >= 4, "it went well away first (the far side of the room): %s" % [dists])
	assert_true(_min_after_max(dists), "and came back to contact: %s" % [dists])


# --- the data ----------------------------------------------------------------------------------------------

func test_every_meeting_sequence_pairs_with_its_result_dialogue_and_differs_by_temperament() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file(), str(seqs.get_errors()))
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(seqs.validate_against(db), PackedStringArray())
	var ids: Array[String] = seqs.ids_for_ask("puppy.first_meeting")
	ids.sort()
	assert_eq(ids, ["meet_call", "meet_kneel", "meet_space"] as Array[String])
	for choice: String in CHOICES:
		var id: String = "meet_" + choice
		var rec: Dictionary = seqs.get_sequence(id)
		assert_eq(rec["result"], "puppy.first_meeting_" + choice)
		assert_eq(rec["done_flag"], "day1.met_puppy")
		var dialogue: Dictionary = db.get_dialogue(rec["result"])
		var shapes: Dictionary = {}
		for temperament: String in TEMPERAMENTS:
			var variant: Dictionary = seqs.variant_for(id, temperament)
			var start: String = temperament if temperament != "default" else "default"
			var first: Dictionary = dialogue["nodes"][start]
			assert_false(first.has("effects"), "%s/%s: the result node is text only (round 3): the effects live in the sequence data" % [choice, temperament])
			var effects: Array = seqs.effects_for(id, variant)
			assert_eq(effects[0], {"set_flag": "day1.met_puppy"}, "%s/%s: the commit sets the done flag first" % [choice, temperament])
			assert_true(effects[1].has("stats") and not (effects[1]["stats"] as Dictionary).is_empty(), "%s/%s: a stat gain follows" % [choice, temperament])
			assert_eq(variant["facts"].get("home.first_meeting.choice"), choice)
			assert_eq(variant["facts"].get("home.first_meeting.result"), variant["result_fact"], "%s/%s: the data result id equals the fact" % [choice, temperament])
			for fact: String in variant["facts"]:
				assert_true({"set_flag": fact, "value": variant["facts"][fact]} in effects, "%s/%s: %s is written by the commit" % [choice, temperament, fact])
			assert_false(str(first["text"]).is_empty())
			var ops: PackedStringArray = []
			for step: Dictionary in variant["steps"]:
				ops.append("%s:%s" % [step["op"], step.get("kind", step.get("to", step.get("toward", step.get("pose", ""))))])
			shapes[",".join(ops)] = temperament
		assert_eq(shapes.size(), 4, "%s: a different beat list per temperament: %s" % [choice, shapes.values()])


func test_the_ask_menu_has_the_three_labels_and_no_escape() -> void:
	var db: DialogueDB = DialogueDB.load_default()
	var ask: Dictionary = db.get_dialogue("puppy.first_meeting")["nodes"]["ask"]
	assert_eq((ask["choices"] as Array).map(func(c: Dictionary) -> String: return c["text"]), ["Stay still", "Call {puppy} over", "Give {puppy} some space"])
	assert_false(ask.has("cancel_next"), "the menu stays non-cancellable")
