## T13: the first meeting end to end: the target on the held puppy, the real walk and E, the completion,
## the release of the hold this flow took (and only that), the cleanup on interruptions and scene changes,
## and the puppy staying visibly apart from the player. Real MENU boot, real keys, real dialogue director.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const FirstMeeting := preload("res://scripts/menus/first_meeting.gd")
const FirstSpawn := preload("res://scripts/menus/first_spawn.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const HomeCommit := preload("res://tests/opening/home_commit.gd")

const NO_LOCKS: PackedStringArray = []
const MET: String = "day1.met_puppy"


func _hold_to(env: Env, action: StringName, cell: Vector2i) -> bool:
	return await env.hold(action, func() -> bool: return env.player_cell() == cell)


## Walks east two cells and presses right once more: the held puppy is in front of the player.
func _face_the_puppy(env: Env) -> void:
	assert_true(await _hold_to(env, &"move_right", Vector2i(7, 5)), "two steps east: beside the puppy")
	assert_eq(env.puppy().get_mover().cell, Vector2i(8, 5), "the puppy is right there")
	Input.action_press(&"move_right")
	await env.frames(4)
	Input.action_release(&"move_right")
	await env.wait_until(func() -> bool: return not env.player.get_mover().is_moving())


## Presses E on the puppy and plays the meeting with option `option` (1 kneel, 2 call, 3 space). Returns every
## line shown, in order. The reaction line is the last.
func _meet(env: Env, option: int) -> PackedStringArray:
	var shown: PackedStringArray = []
	await env.press(KEY_E)
	assert_true(env.ui.is_dialogue_open(), "E on the puppy opened a dialogue")
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 20:
		var line: Dictionary = env.ui.get_current_line()
		if not line.is_empty() and (shown.is_empty() or shown[shown.size() - 1] != str(line.get("text"))):
			shown.append(str(line.get("text")))
		if env.ui.is_choice_open():
			await env.press([KEY_1, KEY_2, KEY_3][option - 1])
		else:
			await env.press(KEY_E)
		guard += 1
	await env.frames(2)
	await env.finish_home_action(shown)  # the ask only starts the run (home-actions); the result text and the commit follow
	return shown


func test_the_target_is_on_the_held_puppy_and_found_by_the_player() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "game started")
	var dog: DogController = env.puppy()
	var target: Interactable = FirstMeeting.find_on(dog)
	assert_true(target != null, "a FirstMeeting target is a child of the dog")
	assert_eq(target.dialogue_id, "puppy.first_meeting")
	assert_eq(target.get_cells(), [dog.get_mover().cell], "it follows the dog's cell")
	assert_true(dog.is_held(), "held")
	assert_true(env.main.get_opening().is_holding_puppy(), "the hold is the opening's own")
	var world: Node = env.router.get_world()
	assert_true(Interactable.find_at(world, dog.get_mover().cell) == target, "the facing rule finds it from the cell in front")
	await env.free_all()


func test_walking_into_the_held_puppy_only_turns_the_player_and_e_plays_the_meeting() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(1)
	assert_true(log["ok"])
	await _face_the_puppy(env)
	assert_eq(env.player_cell(), Vector2i(7, 5), "pressing into the held puppy did not swap places")
	assert_eq(env.facing(), Vector2i.RIGHT, "the player faces it")
	assert_eq(env.puppy().get_mover().cell, Vector2i(8, 5), "the puppy stayed")
	var shown: PackedStringArray = await _meet(env, 2)
	assert_true(shown.size() >= 3, "intro, the call, the reaction: %s" % [shown])
	assert_eq(GameState.get_flag(MET), true, "day1.met_puppy")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock left")
	await env.free_all()


func test_completion_releases_the_hold_the_flow_took_frees_the_target_and_keeps_the_puppy_apart() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var dog: DogController = env.puppy()
	var hidden: Callable = func() -> bool:
		return FirstSpawn.is_hidden_cell(dog.get_mover().cell, env.player_cell())
	assert_false(hidden.call(), "separate at placement")
	await _face_the_puppy(env)
	assert_false(hidden.call(), "separate when the meeting starts")
	await _meet(env, 1)
	assert_true(await env.wait_until(func() -> bool: return not dog.is_held()), "the hold was released")
	assert_false(env.main.get_opening().is_holding_puppy(), "the flow no longer claims it")
	assert_true(FirstMeeting.find_on(dog) == null, "the target is gone")
	assert_false(hidden.call(), "separate right after the release")
	assert_eq(dog.get_mover().cell, Vector2i(8, 5), "it stayed beside the player (within the leash)")
	await env.free_all()


func test_after_the_meeting_the_flow_claims_nothing_a_later_hold_is_left_alone() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	await _face_the_puppy(env)
	await _meet(env, 1)
	var dog: DogController = env.puppy()
	assert_true(await env.wait_until(func() -> bool: return not dog.is_held()))
	dog.hold()  # some other caller, later
	Events.dialogue_ended.emit("puppy.first_meeting")  # a stray repeat of the event
	assert_true(dog.is_held(), "the flow recorded no claim, so it released nothing")
	dog.release()
	await env.free_all()


func test_a_hold_that_was_not_the_flows_is_not_released_by_it() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0, Callable(), func() -> void:
		env.puppy().hold())  # held by someone else before the game begins
	assert_true(log["ok"])
	var dog: DogController = env.puppy()
	assert_true(dog.is_held())
	assert_false(env.main.get_opening().is_holding_puppy(), "the flow did not take this hold")
	await _face_the_puppy(env)
	await _meet(env, 3)
	# home-actions: a hold that is not the opening's is never borrowed, so the run is BLOCKED and writes nothing (the meeting can be retried).
	assert_eq(GameState.get_flag(MET), null, "nothing was written")
	assert_true(dog.is_held(), "the foreign hold is untouched")
	assert_true(FirstMeeting.find_on(dog) != null, "and the meeting is still on offer")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	dog.release()  # the other caller lets go; the meeting is retried
	await _meet(env, 3)
	assert_eq(GameState.get_flag(MET), true)
	await env.frames(3)
	assert_false(dog.is_held(), "the flow released nothing of its own: it never held the puppy")
	assert_true(FirstMeeting.find_on(dog) == null, "and the target is gone")
	await env.free_all()


func test_e_on_the_puppy_afterwards_reaches_the_kneel() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	env.puppy().ui = env.ui  # the kneel toast goes to the fresh UI
	await _face_the_puppy(env)
	await _meet(env, 1)
	var dog: DogController = env.puppy()
	assert_true(await env.wait_until(func() -> bool: return not dog.is_held()))
	await env.frames(3)
	assert_eq(dog.get_kneel_cooldown(), 0.0, "no kneel yet")
	await env.press(KEY_E)
	assert_true(dog.get_kneel_cooldown() > 0.0, "E on the puppy now kneels (no target in front any more)")
	assert_false(env.ui.is_dialogue_open(), "and does not replay the meeting")
	await env.free_all()


func test_each_option_gets_a_reaction_that_differs_by_temperament() -> void:
	var db: DialogueDB = DialogueDB.load_default()
	var temperaments: Array[String] = []
	for entry: Dictionary in ContentDB.load_default().list_temperaments():
		temperaments.append(entry["id"])
	assert_eq(temperaments.size(), 3)
	for option: int in 3:
		var finals: Array[String] = []
		for temperament: String in temperaments:
			var gs: Node = preload("res://scripts/core/game_state.gd").new()
			gs.puppy.name = "Biscuit"
			gs.puppy.temperament_id = temperament
			var runner := DialogueRunner.new(db, gs)
			assert_true(runner.start("puppy.first_meeting"))
			var guard: int = 0
			while not runner.is_choice() and guard < 10:
				runner.advance()
				guard += 1
			runner.choose(option)
			guard = 0
			while not runner.is_finished() and guard < 10:
				runner.advance()
				guard += 1
			# home-actions: the reaction is the RESULT's (played after the shown sequence), picked by the same temperament.
			var result := DialogueRunner.new(db, gs)
			assert_true(result.start("puppy.first_meeting_" + ["kneel", "call", "space"][option]))
			var last: String = " ".join(result.current().get("text", PackedStringArray()))
			finals.append(last)
			assert_eq(gs.get_flag(MET), null, "%s option %d: the result text alone writes nothing (round 3)" % [temperament, option])
			assert_true(HomeCommit.apply(gs, "meet_" + ["kneel", "call", "space"][option]), "the commit block's effects")
			assert_eq(gs.get_flag(MET), true, "%s option %d sets the flag" % [temperament, option])
			gs.free()
		assert_true(finals[0] != finals[1] and finals[1] != finals[2] and finals[0] != finals[2],
				"option %d: three different reactions: %s" % [option, finals])


func test_through_the_real_game_each_temperament_shows_its_own_reaction() -> void:
	var finals: Array[String] = []
	for pick: int in 3:
		var env := Env.new()
		var log: Dictionary = await env.start_game(pick)
		assert_true(log["ok"], "pick %d started" % pick)
		await _face_the_puppy(env)
		var shown: PackedStringArray = await _meet(env, 2)
		assert_true(shown.size() >= 1)
		finals.append(shown[shown.size() - 1])
		assert_has(finals[pick], "Biscuit", "the reaction names the puppy")
		await env.free_all()
	assert_true(finals[0] != finals[1] and finals[1] != finals[2] and finals[0] != finals[2], "AC-2: %s" % [finals])


# --- Interruptions and scene changes -----------------------------------------------------------------

func test_leaving_the_house_before_the_meeting_gives_the_puppy_back() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var dog: DogController = env.puppy()
	assert_true(dog.is_held())
	# The door gate (T15) stops a walk out before the meeting, so something else swaps the scene.
	assert_true(await env.router.go_to("neighborhood", "from_house"), "the scene changed")
	await env.frames(3)
	assert_false(dog.is_held(), "the flow released its own hold on the scene change")
	assert_true(FirstMeeting.find_on(dog) == null, "and freed the target")
	assert_false(env.main.get_opening().is_holding_puppy())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_a_failed_swap_that_rolls_back_changes_nothing_about_the_meeting() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var dog: DogController = env.puppy()
	assert_false(await env.router.go_to("no_such_scene", "nowhere"), "the swap fails")
	await env.frames(2)
	assert_eq(env.scene_id(), "house")
	assert_true(dog.is_held(), "still held")
	assert_true(FirstMeeting.find_on(dog) != null, "the target is still there")
	assert_true(env.main.get_opening().is_holding_puppy())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_an_interrupted_dialogue_leaves_a_clean_retryable_state() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	await _face_the_puppy(env)
	await env.press(KEY_E)
	assert_true(env.ui.is_dialogue_open(), "the meeting opened")
	env.main.get_dialogue_director().queue_free()  # the director goes away mid-conversation
	await env.frames(4)
	await env.finish_dialogue(4)
	assert_eq(GameState.get_flag(MET), null, "no choice was made, so the meeting did not happen")
	assert_true(env.puppy().is_held(), "the puppy is still held for a retry")
	assert_true(FirstMeeting.find_on(env.puppy()) != null, "the target is still there")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock stuck")
	await env.free_all()


func test_the_dog_freed_mid_meeting_is_survived_without_an_error() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var opening: Node = env.main.get_opening()
	GameState.set_flag(MET, true)
	var dog: DogController = env.puppy()
	env.router.get_world().get_node("Actors").remove_child(dog)
	dog.free()
	await env.frames(2)
	Events.dialogue_ended.emit("puppy.first_meeting")  # must not touch the freed dog
	assert_false(opening.is_holding_puppy(), "no claim on a puppy that is gone")
	await env.free_all()


func test_main_freed_disconnects_the_flows_listeners() -> void:
	var env := Env.new()
	var before: int = Events.dialogue_ended.get_connections().size()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	assert_true(Events.dialogue_ended.get_connections().size() > before, "the flow listens while it lives")
	await env.free_all()
	assert_eq(Events.dialogue_ended.get_connections().size(), before, "and no listener is left behind")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)


func test_a_flag_that_is_not_a_bool_true_never_counts_as_met_and_never_errors() -> void:
	var saved: Dictionary = GameState.to_dict()
	for junk: Variant in ["true", 1, 1.0, "yes", [], {}, false]:
		GameState.set_flag(MET, junk)
		assert_false(FirstMeeting.is_done(), "%s is not a done meeting" % var_to_str(junk))
	GameState.set_flag(MET, true)
	assert_true(FirstMeeting.is_done())
	GameState.new_game()
	GameState.from_dict(saved)
